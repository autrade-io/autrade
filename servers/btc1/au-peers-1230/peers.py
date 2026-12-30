# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Reads getpeerinfo JSON on stdin and prints how many peers the AurumCoin
node has, how many are AurumCoin nodes (user agent /Aurum:...), and one line
per peer (address, user agent, headers). Part of apply-au-peers.sh."""
import json
import sys

try:
    peers = json.load(sys.stdin)["result"]
except Exception:  # noqa: BLE001 - no answer or not JSON
    print("    the node did not answer")
    sys.exit(0)
au = [p for p in peers if str(p.get("subver", "")).lower().startswith("/aurum:")]
print(f"    {len(peers)} peers, {len(au)} of them AurumCoin nodes")
for p in peers:
    print(f"      {p.get('addr')}  {p.get('subver')}  headers {p.get('synced_headers')}")
