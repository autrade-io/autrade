# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Offline tests for autrade-bot-guard.py: offer sizes from gas, the ETH gas
reserve, pausing when gas is too high, out-of-funds alert sent once, no
needless restarts, and the start/stop flag. Fake engine, prices and gas; no
network, no money.
Run: python3 test_guard.py (from any folder)."""
import importlib.util, json, os, sys, tempfile

HERE = os.path.dirname(os.path.abspath(__file__))
tmp = tempfile.mkdtemp()
os.environ.update(AUTRADE_BOT_ETC=tmp, AUTRADE_BOT_STATE=os.path.join(tmp, "state.json"),
                  AUTRADE_BOT_WANT=os.path.join(tmp, "quoting"))
spec = importlib.util.spec_from_file_location("g", os.path.join(HERE, "autrade-bot-guard.py"))
g = importlib.util.module_from_spec(spec); spec.loader.exec_module(g)

BOT = json.load(open(os.path.join(HERE, "bot.json")))
G = dict(g.DEFAULTS)
GWEI = 10**9
checks = 0


def ok(cond, what):
    """Counts one check and stops the run with a message when cond is false."""
    global checks
    checks += 1
    if not cond:
        sys.exit("FAILED: " + what)


# gas 1 gwei, 150k gas, ETH $3000: $0.45 a swap -> 2 x 0.45 / 1% = $90 smallest offer
p = g.plan(BOT, G, eth_bal=0.2, usdc_bal=300, eth_usd=3000, usdc_usd=1, gas_price_wei=1 * GWEI)
ok(p["state"] == "quoting", "both sides quote with enough funds")
ok(abs(p["gas_usd"] - 0.45) < 1e-9, "gas per swap in USD")
eth_cfg = p["config"]["cfg"]["ETH/USDC-ERC20"]; usdc_cfg = p["config"]["cfg"]["USDC-ERC20/ETH"]
ok(eth_cfg["min_volume"] == {"usd": "90"}, "smallest offer covers gas twice: %s" % eth_cfg["min_volume"])
ok(usdc_cfg["min_volume"] == {"usd": "90"}, "same smallest offer on the USDC side")
# markup pays gas at least fee_cover times at the smallest offer
ok(90 * 0.01 >= 2 * 0.45, "1% of the smallest offer pays gas twice")
# ETH side keeps 4 swaps of gas: 0.0006 ETH; offers at most 0.9 x (0.2 - 0.0006) x 3000 -> capped at $200
ok(eth_cfg["max_volume"] == {"usd": "200"}, "ETH side capped by bot.json max")
ok(abs(p["reserve_eth"] - 0.0006) < 1e-12, "ETH kept for gas")
# never below bot.json's own minimum ($50) when gas is cheap
p = g.plan(BOT, G, 0.2, 300, 3000, 1, int(0.1 * GWEI))
ok(p["config"]["cfg"]["ETH/USDC-ERC20"]["min_volume"] == {"usd": "50"}, "bot.json minimum kept when gas is cheap")

# small ETH balance: ETH side offers only what is left after the gas reserve
p = g.plan(BOT, G, eth_bal=0.04, usdc_bal=300, eth_usd=3000, usdc_usd=1, gas_price_wei=1 * GWEI)
top = int(p["config"]["cfg"]["ETH/USDC-ERC20"]["max_volume"]["usd"])
ok(top <= (0.04 - 0.0006) * 3000 * 0.9 + 1e-9 and top >= 90, "ETH offer leaves the gas reserve: %d" % top)
ok(top < 0.04 * 3000, "ETH offer below the balance, so the engine never sells it all")

# ETH sold out: only gas left -> ETH side stops, USDC side still quotes (it has gas)
p = g.plan(BOT, G, eth_bal=0.01, usdc_bal=300, eth_usd=3000, usdc_usd=1, gas_price_wei=1 * GWEI)
ok(p["state"] == "one_side", "one side when ETH is down to the reserve")
ok(not p["config"]["cfg"]["ETH/USDC-ERC20"]["enable"] and p["config"]["cfg"]["USDC-ERC20/ETH"]["enable"], "USDC side keeps quoting")
ok("sell USDC-ERC20" in p["summary"], "summary names the side that quotes")

# no ETH at all: the USDC side can't pay gas either -> out of funds
p = g.plan(BOT, G, eth_bal=0.0, usdc_bal=300, eth_usd=3000, usdc_usd=1, gas_price_wei=1 * GWEI)
ok(p["state"] == "out_of_funds" and p["config"] is None, "no ETH for gas = out of funds")
p = g.plan(BOT, G, eth_bal=0.001, usdc_bal=20, eth_usd=3000, usdc_usd=1, gas_price_wei=1 * GWEI)
ok(p["state"] == "out_of_funds", "both sides below the smallest offer = out of funds")

# gas so high that even a $200 offer can't pay it twice -> paused, not out of funds
p = g.plan(BOT, G, eth_bal=1, usdc_bal=1000, eth_usd=3000, usdc_usd=1, gas_price_wei=5 * GWEI)
ok(p["state"] == "paused_fees" and p["config"] is None, "paused when gas is too high: %s" % p["state"])
ok("network fees" in p["summary"], "pause reason in the summary")

# alert: once per event
new = {"state": "out_of_funds"}
ok(g.needs_alert({}, new), "first time out of funds -> alert")
ok(not g.needs_alert({"alerted": True}, new), "no second alert while still out of funds")
ok(not g.needs_alert({}, {"state": "paused_fees"}), "no alert for high gas")
txt = g.alert_text({"summary": "x"}, "0x1111111111111111111111111111111111111111")
ok("@" not in txt, "alert text has no mail address")
ok("0x1111111111111111111111111111111111111111" in txt, "alert names the deposit address")

# same_offers: small max drift is ignored, a changed minimum is not
a = g.plan(BOT, G, 0.05, 300, 3000, 1, 1 * GWEI)["config"]
b = g.plan(BOT, G, 0.051, 300, 3000, 1, 1 * GWEI)["config"]
ok(g.same_offers(a, b), "2% change in the ETH offer: no restart")
c = g.plan(BOT, G, 0.05, 300, 3000, 1, int(1.6 * GWEI))["config"]
ok(not g.same_offers(a, c), "new smallest offer: restart")
ok(g.same_offers(None, None) and not g.same_offers(a, None), "None handling")


# ---- full passes with a fake engine and fake network
class FakeEngine:
    def __init__(self, path):
        """Ignores the config path; records the calls made."""
        self.calls = []
    def balance(self, coin):
        """The test balance of coin and a fixed address."""
        return BAL[coin], "0x1111111111111111111111111111111111111111"
    def enable_coins(self, nodes):
        """Records that coins were enabled."""
        self.calls.append("enable")
    def stop_bot(self):
        """Records a stop and marks the bot stopped."""
        CALLS.append("stop"); RUNNING[0] = False
    def start_bot(self, config):
        """Records a start; answers running when the bot already runs."""
        CALLS.append("start")
        if RUNNING[0]:
            return "running"
        RUNNING[0] = True
        return "started"


SENT = []
CALLS = []
RUNNING = [False]
BAL = {"ETH": 0.2, "USDC-ERC20": 300.0}
g.Engine = FakeEngine
g.prices = lambda: (3000.0, 1.0)
g.gas_price = lambda nodes: 1 * GWEI
g.http_json = lambda url, body=None, timeout=20: SENT.append((url, body)) or {"ok": True}
json.dump(BOT, open(os.path.join(tmp, "bot.json"), "w"))
json.dump({"alert_url": "https://report.example/v1/report"}, open(os.path.join(tmp, "guard.json"), "w"))
json.dump({}, open(os.path.join(tmp, "kdf.json"), "w"))
want = os.environ["AUTRADE_BOT_WANT"]

out = g.run()
ok(out.startswith("stopped") and CALLS == [], "no start flag: does nothing")
open(want, "w").close()
out = g.run()
ok(CALLS == ["start"] and out.startswith("quoting"), "start flag: starts the bot (%s, %s)" % (CALLS, out))
CALLS.clear(); g.run()
ok(CALLS == ["start"], "same offers next pass: no restart (%s)" % CALLS)
BAL["ETH"] = 0.0; BAL["USDC-ERC20"] = 10.0
CALLS.clear(); out = g.run()
ok("stop" in CALLS and out.startswith("OUT OF FUNDS"), "out of funds: stops the bot")
ok(len(SENT) == 1 and SENT[0][1]["type"] == "bug_report" and "out of funds" in SENT[0][1]["text"], "one alert sent")
ok("@" not in json.dumps(SENT[0][1]), "nothing in the alert names a mail address")
g.run(); g.run()
ok(len(SENT) == 1, "no repeat alert while still out of funds")
BAL["ETH"] = 0.2; BAL["USDC-ERC20"] = 300.0
CALLS.clear(); out = g.run()
ok(CALLS == ["start"] and out.startswith("quoting"), "funds back: quotes again by itself")
ok(json.load(open(os.environ["AUTRADE_BOT_STATE"]))["alerted"] is False, "alert re-armed after recovery")
BAL["ETH"] = 0.0
g.run()
ok(len(SENT) == 2, "a new event sends a new alert")
os.remove(want)
CALLS.clear(); out = g.run()
ok(out.startswith("stopped") and CALLS == [], "stop flag removed: stays stopped, no actions")
# missing gas price: change nothing
open(want, "w").close(); BAL["ETH"] = 0.2
g.gas_price = lambda nodes: None
CALLS.clear(); out = g.run()
ok(CALLS == [] and "gas price" in out, "no gas price: no change (%s)" % out)

print(f"guard tests: all {checks} checks passed")
