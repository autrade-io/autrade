# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""TEST ONLY: a stand-in for the swap engine. Reads MM_CONF_PATH like the real
engine, answers a few RPC methods on 127.0.0.1, and appends every request
(without the password) to requests.jsonl next to kdf.json."""
import json
import os
import sys
import threading
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer

conf_path = os.environ["MM_CONF_PATH"]
conf = json.load(open(conf_path))
log_path = os.path.join(os.path.dirname(conf_path), "requests.jsonl")
state = {"wallet_stored": os.path.exists(os.path.join(conf["dbdir"], "wallet")), "enabled": []}
WORDS = conf.get("passphrase") or "legal winner thank year wave sausage worth useful legal winner thank yellow"
if conf.get("passphrase"):
    open(os.path.join(conf["dbdir"], "wallet"), "w").write("stored")
    state["wallet_stored"] = True
ADDR = "0x1111111111111111111111111111111111111111"


def answer(req):
    m = req.get("method")
    if m == "version":
        return {"result": "fake-kdf", "datetime": "2026-12-30"}
    if m == "stop":
        threading.Timer(0.2, lambda: os._exit(0)).start()
        return {"result": "success"}
    if m == "get_wallet_names":
        return {"mmrpc": "2.0", "result": {"wallet_names": [conf["wallet_name"]]}}
    if m == "get_mnemonic":
        if req["params"].get("password") != conf["wallet_password"]:
            return {"mmrpc": "2.0", "error": "wrong password"}
        return {"mmrpc": "2.0", "result": {"format": "plaintext", "mnemonic": WORDS}}
    if m == "get_enabled_coins":
        return {"mmrpc": "2.0", "result": {"coins": [{"ticker": t} for t in state["enabled"]]}}
    if m == "task::enable_eth::init":
        state["enabled"] = ["ETH", "USDC-ERC20"]
        return {"mmrpc": "2.0", "result": {"task_id": 1}}
    if m == "task::enable_eth::status":
        return {"mmrpc": "2.0", "result": {"status": "Ok", "details": {"ticker": "ETH", "wallet_balance": {"wallet_type": "HD", "accounts": [{"account_index": 0, "addresses": [{"address": ADDR, "balance": {"ETH": {"spendable": "0", "unspendable": "0"}}}]}]}}}}
    if m == "task::account_balance::init":
        state["last_coin"] = req["params"]["coin"]
        return {"mmrpc": "2.0", "result": {"task_id": 2}}
    if m == "task::account_balance::status":
        c = state.get("last_coin", "ETH")
        return {"mmrpc": "2.0", "result": {"status": "Ok", "details": {"account_index": 0, "total_balance": {c: {"spendable": "0.5", "unspendable": "0"}}, "addresses": [{"address": ADDR}]}}}
    if m == "active_swaps":
        return {"uuids": []}
    return {"error": f"No such method: {m}"}


class H(BaseHTTPRequestHandler):
    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        ok = req.pop("userpass", None) == conf["rpc_password"]
        with open(log_path, "a") as f:
            f.write(json.dumps(req) + "\n")
        out = answer(req) if ok else {"error": "Userpass is invalid!"}
        body = json.dumps(out).encode()
        self.send_response(200 if ok else 401)
        self.send_header("Content-Type", "application/json")
        self.end_headers()
        self.wfile.write(body)

    def log_message(self, *a):
        pass


if conf["rpcip"] != "127.0.0.1":
    sys.exit("refusing a non-local RPC address")
ThreadingHTTPServer(("127.0.0.1", conf["rpcport"]), H).serve_forever()
