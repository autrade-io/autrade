# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Offline tests for autrade-prices.py: agreement rule, outlier, disagreement
keeps the price stale, USDC depeg refused. Uses fake sources; no network.
Run: python3 test_prices.py (from any folder)."""
import importlib.util, json, os, sys, time
spec = importlib.util.spec_from_file_location("p", os.path.join(os.path.dirname(os.path.abspath(__file__)), "autrade-prices.py"))
p = importlib.util.module_from_spec(spec); spec.loader.exec_module(p)
assert p.agreed([3000, 3010]) is not None
assert p.agreed([3000]) is None
assert p.agreed([3000, 3100]) is None            # >1% apart
assert abs(p.agreed([3000, 3005, 3500]) - 3005) < 1e-9   # outlier ignored
# full poll with fake sources
p.SOURCES = [("a", lambda: {"ETH": 3000.0, "USDC": 1.0}), ("b", lambda: {"ETH": 3006.0, "USDC": 0.9999}),
             ("c", lambda: (_ for _ in ()).throw(OSError("down")))]
p.poll_once(); assert p._latest["ETH"]["last_price"].startswith("3003"), p._latest
assert p._status["sources"]["c"].startswith("error")
# disagreement keeps the old price (goes stale)
old = p._latest["ETH"]["last_updated_timestamp"]
p.SOURCES = [("a", lambda: {"ETH": 3000.0, "USDC": 1.0}), ("b", lambda: {"ETH": 3300.0, "USDC": 1.0})]
time.sleep(1.1); p.poll_once(); assert p._latest["ETH"]["last_updated_timestamp"] == old and p._status["last_error"]
# depeg refused
p._latest.clear(); p.SOURCES = [("a", lambda: {"ETH": 3000.0, "USDC": 0.95}), ("b", lambda: {"ETH": 3001.0, "USDC": 0.95})]
p.poll_once(); assert not p._latest and "outside" in p._status["last_error"]
print("prices tests: all passed")
