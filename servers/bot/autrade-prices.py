#!/usr/bin/env python3
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""AuTrade price feed for the market maker bot.

Serves ETH and USDC prices in the format the swap engine's bot reads,
on 127.0.0.1 only. Prices come from Binance, Coinbase and CoinGecko.
A price is published only when at least two sources agree within
MAX_SPREAD; otherwise the last price grows old and the bot stops quoting.
Standard library only.
"""
import json, os, statistics, sys, threading, time, urllib.request
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

LISTEN = os.environ.get("AUTRADE_PRICES_LISTEN", "127.0.0.1")
PORT = int(os.environ.get("AUTRADE_PRICES_PORT", "8079"))
POLL_SECONDS = 15
MAX_SPREAD = 0.01          # sources must agree within 1%
USDC_BAND = (0.98, 1.02)   # USDC must stay near 1 USD
TIMEOUT = 8
UA = {"User-Agent": "autrade-prices/1.0", "Accept": "application/json"}

_lock = threading.Lock()
_latest = {}               # ticker -> engine record


def get_json(url):
    """Fetch a URL and parse its body as JSON.

    Args:
        url: the https address to read.
    Returns:
        The parsed JSON value.
    Raises:
        urllib.error.URLError, socket.timeout or ValueError when the source
        is down, slow (TIMEOUT seconds) or answers something that is not JSON.
        Callers treat any exception as "this source has no price now".
    """
    req = urllib.request.Request(url, headers=UA)
    with urllib.request.urlopen(req, timeout=TIMEOUT) as r:
        return json.loads(r.read().decode())


def source_binance():
    """ETH and USDC prices from Binance, in USDT.

    Returns:
        {"ETH": float, "USDC": float}. USDT stands in for USD here; the USDC
        band check in poll_once() refuses the price if either drifts.
    Raises:
        Any network or format error (see get_json); KeyError if a symbol is missing.
    """
    d = get_json('https://api.binance.com/api/v3/ticker/price?symbols=%5B%22ETHUSDT%22,%22USDCUSDT%22%5D')
    p = {x["symbol"]: float(x["price"]) for x in d}
    return {"ETH": p["ETHUSDT"], "USDC": p["USDCUSDT"]}


def source_coinbase():
    """ETH and USDC spot prices in USD from Coinbase.

    Returns:
        {"ETH": float, "USDC": float}.
    Raises:
        Any network or format error (see get_json).
    """
    eth = float(get_json("https://api.coinbase.com/v2/prices/ETH-USD/spot")["data"]["amount"])
    usdc = float(get_json("https://api.coinbase.com/v2/prices/USDC-USD/spot")["data"]["amount"])
    return {"ETH": eth, "USDC": usdc}


def source_coingecko():
    """ETH and USDC prices in USD from CoinGecko's public API.

    Returns:
        {"ETH": float, "USDC": float}.
    Raises:
        Any network or format error (see get_json); CoinGecko also rate-limits.
    """
    d = get_json("https://api.coingecko.com/api/v3/simple/price?ids=ethereum,usd-coin&vs_currencies=usd")
    return {"ETH": float(d["ethereum"]["usd"]), "USDC": float(d["usd-coin"]["usd"])}


SOURCES = [("binance", source_binance), ("coinbase", source_coinbase), ("coingecko", source_coingecko)]


def agreed(values):
    """Median of the values, if at least two lie within MAX_SPREAD of it.

    Args:
        values: prices for one coin from the sources that answered.
    Returns:
        The median as a float, or None when fewer than two sources answered
        or no two of them are within MAX_SPREAD (1%) of the median. One wrong
        or manipulated source therefore cannot move the published price.
    """
    if len(values) < 2:
        return None
    med = statistics.median(values)
    close = [v for v in values if abs(v - med) / med <= MAX_SPREAD]
    return med if len(close) >= 2 else None


def record(ticker, price, now):
    """Build one price entry in the format the swap engine's bot reads.

    Args:
        ticker: "ETH" or "USDC".
        price: the agreed USD price.
        now: unix time of the poll, used for the freshness fields.
    Returns:
        A dict matching the engine's TickerInfos. The engine rejects a price
        whose last_updated_timestamp is older than price_elapsed_validity
        (bot.json), so a feed that stops agreeing makes the bot stop quoting.
    """
    # Engine format (coins/lp_price.rs TickerInfos). The engine only accepts
    # known provider names, so a price agreed between sources is labelled
    # "coingecko"; the real sources are listed in /status.
    return {
        "ticker": ticker,
        "last_price": f"{price:.8f}",
        "last_updated": time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now)),
        "last_updated_timestamp": int(now),
        "volume24h": "0",
        "price_provider": "coingecko",
        "volume_provider": "coingecko",
        "sparkline_7d": None,
        "sparkline_provider": "coingecko",
        "change_24h": "0",
        "change_24h_provider": "coingecko",
    }


_status = {"last_ok": None, "last_error": None, "sources": {}}


def poll_once():
    """Ask every source once and publish a price only if it is safe.

    Publishes ETH and USDC into _latest when at least two sources agree
    within MAX_SPREAD and USDC lies inside USDC_BAND. Otherwise it keeps the
    old entry (which then ages out in the engine) and writes the reason to
    _status["last_error"]. Per-source results go to _status["sources"].
    Returns:
        None. Never raises for a failing source; one failing source is fine.
    """
    got = {}
    for name, fn in SOURCES:
        try:
            got[name] = fn()
            _status["sources"][name] = "ok"
        except Exception as e:  # network, rate limit, format
            _status["sources"][name] = f"error: {type(e).__name__}"
    now = time.time()
    eth = agreed([v["ETH"] for v in got.values()])
    usdc = agreed([v["USDC"] for v in got.values()])
    if eth is None or usdc is None:
        _status["last_error"] = f"{time.strftime('%H:%M:%S')} sources disagree or too few answered: {sorted(got)}"
        return
    if not (USDC_BAND[0] <= usdc <= USDC_BAND[1]):
        _status["last_error"] = f"{time.strftime('%H:%M:%S')} USDC at {usdc:.4f}, outside {USDC_BAND}: not publishing"
        return
    with _lock:
        _latest["ETH"] = record("ETH", eth, now)
        _latest["USDC"] = record("USDC", usdc, now)
    _status["last_ok"] = time.strftime("%Y-%m-%dT%H:%M:%SZ", time.gmtime(now))
    _status["eth"] = round(eth, 2)
    _status["usdc"] = round(usdc, 4)


def poller():
    """Run poll_once() every POLL_SECONDS forever (background thread).

    Any unexpected error is recorded in _status and the loop goes on.
    """
    while True:
        try:
            poll_once()
        except Exception as e:
            _status["last_error"] = f"poll failed: {type(e).__name__}"
        time.sleep(POLL_SECONDS)


class Handler(BaseHTTPRequestHandler):
    """HTTP endpoints on 127.0.0.1 only (not reachable from outside the server).

    GET /prices  the engine-format entries (503 until the first agreed price)
    GET /status  which sources answered and the last error, for people
    Anything else answers 404. No request is logged.
    """

    def do_GET(self):
        """Answer /prices, /status or 404 with a JSON body."""
        if self.path.startswith("/prices"):
            with _lock:
                body = json.dumps(_latest).encode()
            code = 200 if _latest else 503
        elif self.path.startswith("/status"):
            body = json.dumps(_status).encode()
            code = 200
        else:
            body, code = b"{}", 404
        self.send_response(code)
        self.send_header("Content-Type", "application/json")
        self.send_header("Content-Length", str(len(body)))
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *args):
        """Turn off the default per-request log line (no request logs)."""
        pass


if __name__ == "__main__":
    if "--once" in sys.argv:
        poll_once()
        print(json.dumps({"status": _status, "prices": _latest}, indent=2))
        sys.exit(0 if _latest else 1)
    threading.Thread(target=poller, daemon=True).start()
    ThreadingHTTPServer((LISTEN, PORT), Handler).serve_forever()
