#!/usr/bin/env python3
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""AuTrade bot guard: keeps the market maker bot inside its rules.

Runs every 5 minutes (autrade-bot-guard.timer) and once on each
`autrade-bot start`. It never sends money and never signs anything; it only
reads balances and prices and tells the engine which offers to post.

Rules it applies, on top of the engine's own price rules:
  1. Network fees: the smallest offer is large enough that the bot's markup
     (spread in bot.json, 1.01 = 1%) pays at least `fee_cover` times the
     Ethereum gas of one swap. When even the largest allowed offer can't do
     that (gas is high), the bot posts nothing until gas comes down.
  2. ETH for gas: the ETH side never offers the ETH the bot needs to pay gas
     for `eth_reserve_swaps` swaps, so the USDC side can always finish.
  3. Funds: a side whose funds can't cover the smallest offer posts nothing.
     When no side can post an offer, it sends ONE alert (through the report
     service, whose recipient is set only in that service) and sends no more
     until the bot can quote again.

Quoting is on only while /run/autrade-bot/quoting exists: `autrade-bot start`
creates it and `autrade-bot stop` removes it. /run is cleared at boot, so
after a reboot the bot quotes again only if autostart is on.

Usage: autrade-bot-guard [--dry-run]   (as root; prints one summary line)
Files: /etc/autrade-bot/{kdf.json,bot.json,guard.json} (read),
       /var/lib/autrade-bot/guard-state.json (written).
"""
import fcntl
import json
import math
import os
import statistics
import sys
import time
import urllib.request

ETC = os.environ.get("AUTRADE_BOT_ETC", "/etc/autrade-bot")
STATE = os.environ.get("AUTRADE_BOT_STATE", "/var/lib/autrade-bot/guard-state.json")
WANT = os.environ.get("AUTRADE_BOT_WANT", "/run/autrade-bot/quoting")
PRICES_URL = "http://127.0.0.1:8079/prices"
UA = {"User-Agent": "autrade-bot-guard/1.0", "Content-Type": "application/json"}

DEFAULTS = {
    "gas_units_per_swap": 150000,   # both of the bot's transactions in one swap
    "fee_cover": 2,                 # markup must pay gas this many times
    "eth_reserve_swaps": 4,         # ETH kept for the gas of this many swaps
    "min_step_usd": 5,              # offer sizes are rounded up to this step
    "eth_rpc": ["https://ethereum-rpc.publicnode.com", "https://eth.drpc.org", "https://1rpc.io/eth"],
    "alert_url": "",                # empty: no alert is sent, status only
}


# ---------------------------------------------------------------- decisions

def plan(bot, guard, eth_bal, usdc_bal, eth_usd, usdc_usd, gas_price_wei):
    """Decide which offers the bot may post now. Pure function, no I/O.

    Args:
        bot: bot.json as a dict (price_urls, bot_refresh_rate, cfg by pair).
        guard: guard settings (DEFAULTS merged with guard.json).
        eth_bal, usdc_bal: the bot's spendable balances in ETH and USDC.
        eth_usd, usdc_usd: prices from the bot's own price feed.
        gas_price_wei: current Ethereum gas price in wei.
    Returns:
        dict with
          state: "quoting", "one_side", "paused_fees" or "out_of_funds"
          config: the bot.json to start the engine's bot with, or None
                  when no offer can be posted
          summary: one line for the status commands
          gas_usd, min_usd, reserve_eth: the numbers behind the decision
    """
    gas_eth = guard["gas_units_per_swap"] * gas_price_wei / 1e18
    gas_usd = gas_eth * eth_usd
    reserve_eth = guard["eth_reserve_swaps"] * gas_eth
    cfg_out = {}
    sides = []
    fee_blocked = False
    min_usd_shown = 0
    for name, c in bot["cfg"].items():
        c = dict(c)
        markup = float(c["spread"]) - 1
        cfg_min = float(c["min_volume"]["usd"])
        cfg_max = float(c["max_volume"]["usd"])
        step = guard["min_step_usd"]
        need = max(cfg_min, guard["fee_cover"] * gas_usd / markup) if markup > 0 else math.inf
        need = math.ceil(need / step) * step if math.isfinite(need) else need
        min_usd_shown = max(min_usd_shown, need if math.isfinite(need) else 0)
        if c["base"] == "ETH":
            # Never offer the gas reserve. 0.9 leaves room for the price to
            # move until the next check without the engine selling it all.
            avail = max(0.0, (eth_bal - reserve_eth) * eth_usd * 0.9)
        else:
            # The USDC side pays gas in ETH: it needs one swap's gas at least.
            avail = usdc_bal * usdc_usd if eth_bal >= gas_eth else 0.0
        top = min(cfg_max, math.floor(avail))
        if need > cfg_max:
            fee_blocked = True
            c["enable"] = False
        elif avail >= need:
            c["enable"] = bool(c.get("enable", True))
            c["min_volume"] = {"usd": str(int(need))}
            c["max_volume"] = {"usd": str(int(top))}
        else:
            c["enable"] = False
        cfg_out[name] = c
        if c["enable"]:
            sides.append(c["base"])
    if sides:
        state = "quoting" if len(sides) == len(cfg_out) else "one_side"
        config = dict(bot, cfg=cfg_out)
    else:
        state = "paused_fees" if fee_blocked else "out_of_funds"
        config = None
    words = {
        "quoting": "quoting both sides",
        "one_side": "quoting only " + ", ".join("sell " + s for s in sides),
        "paused_fees": "paused: network fees are too high for the largest offer",
        "out_of_funds": "OUT OF FUNDS: no offer can be posted",
    }
    summary = (f"{words[state]} | ETH {eth_bal:.6f}, USDC {usdc_bal:.2f} | gas per swap ${gas_usd:.2f}, "
               f"smallest offer ${min_usd_shown:.0f}, ETH kept for gas {reserve_eth:.6f}")
    return {"state": state, "config": config, "summary": summary,
            "gas_usd": gas_usd, "min_usd": min_usd_shown, "reserve_eth": reserve_eth}


def same_offers(a, b):
    """True when two bot configs post practically the same offers.

    The largest ETH offer follows the balance and the price, so it changes a
    little on every pass. Restarting the engine's bot for that would cancel
    and repost offers every 5 minutes, so a change under 10% is ignored.
    Args:
        a, b: configs from plan() (or None).
    Returns:
        bool.
    """
    if a is None or b is None:
        return a is b
    if a.get("cfg", {}).keys() != b.get("cfg", {}).keys():
        return False
    for name in a["cfg"]:
        x, y = a["cfg"][name], b["cfg"][name]
        if bool(x.get("enable")) != bool(y.get("enable")):
            return False
        if not x.get("enable"):
            continue
        if x["min_volume"] != y["min_volume"] or x["spread"] != y["spread"]:
            return False
        mx, my = float(x["max_volume"]["usd"]), float(y["max_volume"]["usd"])
        if abs(mx - my) > 0.1 * max(mx, my):
            return False
    return True


def needs_alert(prev_state, new):
    """True only when the bot has just become unable to post any offer.

    Args:
        prev_state: the saved state dict (may be empty).
        new: plan() result.
    Returns:
        bool. One alert per event: no repeat while it stays out of funds.
    """
    return new["state"] == "out_of_funds" and not prev_state.get("alerted")


def alert_text(new, address):
    """The alert message (plain text, no secrets).

    Args:
        new: plan() result.
        address: the bot's public ETH/USDC deposit address.
    Returns:
        str for the report service.
    """
    return ("AuTrade market maker bot on btc1 can no longer post any offer: it is out of funds.\n"
            f"{new['summary']}\n"
            f"Deposit address (ETH and USDC): {address}\n"
            "It starts quoting again by itself once funds arrive. Check: sudo autrade-bot status")


# ---------------------------------------------------------------- I/O

def http_json(url, body=None, timeout=20):
    """GET (body None) or POST JSON; returns the decoded JSON answer."""
    data = None if body is None else json.dumps(body).encode()
    req = urllib.request.Request(url, data=data, headers=UA)
    with urllib.request.urlopen(req, timeout=timeout) as r:
        return json.loads(r.read().decode())


class Engine:
    """The local swap engine's RPC (127.0.0.1 only). Password from kdf.json."""

    def __init__(self, conf_path):
        """Reads the engine's RPC port and password from conf_path."""
        conf = json.load(open(conf_path))
        self.url = f"http://127.0.0.1:{conf['rpcport']}/"
        self.userpass = conf["rpc_password"]

    def call(self, req):
        """Sends one request; returns the engine's JSON (errors included)."""
        req = dict(req, userpass=self.userpass)
        r = urllib.request.Request(self.url, data=json.dumps(req).encode(), headers=UA)
        try:
            with urllib.request.urlopen(r, timeout=120) as resp:
                return json.loads(resp.read().decode())
        except urllib.error.HTTPError as e:
            try:
                return json.loads(e.read().decode())
            except ValueError:
                return {"error": f"http {e.code}"}
        except Exception as e:  # engine down or restarting
            return {"error": f"engine not reachable: {type(e).__name__}"}

    def balance(self, coin):
        """Spendable balance of coin as float, or None when not connected."""
        d = self.call({"method": "my_balance", "coin": coin})
        if "balance" not in d:
            return None, None
        return float(d["balance"]), d.get("address")

    def enable_coins(self, rpc_nodes):
        """Connects ETH and USDC (same settings as `autrade-bot start`)."""
        self.call({"mmrpc": "2.0", "method": "enable_eth_with_tokens", "params": {
            "ticker": "ETH", "nodes": [{"url": u} for u in rpc_nodes],
            "swap_contract_address": "0x61EEC68Cf64d1b31e41EA713356De2563fB6D3F1",
            "fallback_swap_contract": "0x24ABE4c71FC658C91313b6552cd40cD808b3Ea80",
            "required_confirmations": 3,
            "erc20_tokens_requests": [{"ticker": "USDC-ERC20", "required_confirmations": 3}],
            "get_balances": True}})

    def stop_bot(self):
        """Stops the engine's bot and cancels its orders. Idempotent."""
        self.call({"mmrpc": "2.0", "method": "stop_simple_market_maker_bot", "params": {}})
        self.call({"method": "cancel_all_orders", "cancel_by": {"type": "All"}})

    def start_bot(self, config):
        """Starts the engine's bot. Returns "started", "running" or an error text."""
        d = self.call({"mmrpc": "2.0", "method": "start_simple_market_maker_bot", "params": config})
        if "result" in d:
            return "started"
        if "AlreadyStarted" in json.dumps(d):
            return "running"
        return json.dumps(d)[:300]


def gas_price(rpc_nodes):
    """Median eth_gasPrice (wei) of the nodes that answer; None if none do."""
    got = []
    for u in rpc_nodes:
        try:
            d = http_json(u, {"jsonrpc": "2.0", "id": 1, "method": "eth_gasPrice", "params": []}, timeout=10)
            got.append(int(d["result"], 16))
        except Exception:
            continue
    return statistics.median(got) if got else None


def prices():
    """ETH and USDC USD prices from the bot's own price feed, or None."""
    try:
        d = http_json(PRICES_URL, timeout=5)
        return float(d["ETH"]["last_price"]), float(d["USDC"]["last_price"])
    except Exception:
        return None


def load_state():
    """The guard's saved state, or an empty one."""
    try:
        return json.load(open(STATE))
    except Exception:
        return {}


def save_state(s):
    """Saves the guard's state; a temporary file and a rename keep it whole."""
    tmp = STATE + ".tmp"
    with open(tmp, "w") as f:
        json.dump(s, f, indent=2)
    os.chmod(tmp, 0o644)
    os.replace(tmp, STATE)


def run(dry_run=False):
    """One guard pass. Returns the summary line it saved."""
    bot = json.load(open(os.path.join(ETC, "bot.json")))
    guard = dict(DEFAULTS)
    try:
        guard.update(json.load(open(os.path.join(ETC, "guard.json"))))
    except FileNotFoundError:
        pass
    prev = load_state()
    now = time.strftime("%Y-%m-%d %H:%M UTC", time.gmtime())
    eng = Engine(os.path.join(ETC, "kdf.json"))

    if not os.path.exists(WANT):
        s = dict(prev, state="stopped", summary="stopped (quoting starts with: sudo autrade-bot start)",
                 alerted=False, effective=None, checked=now)
        if not dry_run:
            save_state(s)
        return s["summary"]

    eth, addr = eng.balance("ETH")
    if eth is None:
        eng.enable_coins(guard["eth_rpc"])
        eth, addr = eng.balance("ETH")
    usdc, _ = eng.balance("USDC-ERC20")
    p = prices()
    gp = gas_price(guard["eth_rpc"])
    if eth is None or usdc is None or p is None or gp is None:
        # Not enough to decide: change nothing. The engine itself stops
        # quoting when its price gets old.
        missing = [n for n, v in (("balances", None if eth is None or usdc is None else 1),
                                  ("prices", p), ("gas price", gp)) if v is None]
        s = dict(prev, checked=now, summary=f"no change: could not read {', '.join(missing)}")
        if not dry_run:
            save_state(s)
        return s["summary"]

    new = plan(bot, guard, eth, usdc, p[0], p[1], gp)
    s = dict(prev, state=new["state"], summary=new["summary"], checked=now)
    if dry_run:
        return new["summary"] + (" | would start with: " + json.dumps(new["config"]["cfg"]) if new["config"] else "")

    if new["config"] is None:
        eng.stop_bot()
        s["effective"] = None
    else:
        result = eng.start_bot(new["config"])
        if result == "running" and not same_offers(prev.get("effective"), new["config"]):
            eng.stop_bot()
            result = eng.start_bot(new["config"])
        if result == "started":
            s["effective"] = new["config"]
        elif result == "running":
            s["effective"] = prev.get("effective")
        else:
            s["summary"] += f" | engine refused to start: {result}"

    if needs_alert(prev, new):
        if guard.get("alert_url"):
            try:
                http_json(guard["alert_url"], {"type": "bug_report", "text": alert_text(new, addr),
                                                "meta": {"platform": "btc1 bot guard", "timestamp": now}})
                s["alerted"] = True
            except Exception as e:  # retried on the next pass
                s["summary"] += f" | alert not sent yet ({type(e).__name__})"
        else:
            s["alerted"] = True
            s["summary"] += " | no alert_url set: status only"
    elif new["state"] != "out_of_funds":
        s["alerted"] = False
    save_state(s)
    return s["summary"]


if __name__ == "__main__":
    if os.geteuid() != 0 and "AUTRADE_BOT_ETC" not in os.environ:
        sys.exit("Run as root (the timer does this).")
    # One pass at a time: the timer and `autrade-bot start` may meet.
    with open(STATE + ".lock", "w") as lock:
        fcntl.flock(lock, fcntl.LOCK_EX)
        print(run(dry_run="--dry-run" in sys.argv))
