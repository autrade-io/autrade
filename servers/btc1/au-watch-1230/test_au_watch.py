#!/usr/bin/env python3
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Tests for autrade-au-watch with a fake AU node and a fake report service.
Usage: python3 -I test_au_watch.py path/to/autrade-au-watch"""
import http.server
import importlib.machinery
import importlib.util
import json
import os
import sys
import tempfile
import threading
import time

path = sys.argv[1] if len(sys.argv) > 1 else os.path.join(os.path.dirname(os.path.abspath(__file__)), "autrade-au-watch")
loader = importlib.machinery.SourceFileLoader("auwatch", path)
spec = importlib.util.spec_from_loader("auwatch", loader)
w = importlib.util.module_from_spec(spec)
loader.exec_module(w)

FAILS = []
COUNT = [0]


def ok(cond, name):
    COUNT[0] += 1
    print(("  ok   " if cond else "  FAIL ") + name)
    if not cond:
        FAILS.append(name)


NODE = {"blocks": 100, "headers": 100, "peers": [{"synced_headers": 100, "startingheight": 100, "subver": "/Aurum:32.1.0/"}], "hang": 0}
SENT = []
REPORT_STATUS = [200]


class Node(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        req = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        if NODE["hang"]:
            time.sleep(NODE["hang"])
        res = {"getblockchaininfo": {"blocks": NODE["blocks"], "headers": NODE["headers"]},
               "getpeerinfo": NODE["peers"]}[req["method"]]
        out = json.dumps({"result": res, "error": None}).encode()
        try:
            self.send_response(200); self.end_headers(); self.wfile.write(out)
        except BrokenPipeError:  # the watch gave up waiting, as it should
            pass


class Report(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_POST(self):
        body = json.loads(self.rfile.read(int(self.headers["Content-Length"])))
        self.send_response(REPORT_STATUS[0]); self.end_headers(); self.wfile.write(b"{}")
        if REPORT_STATUS[0] == 200:
            SENT.append(body)


class Ref(http.server.BaseHTTPRequestHandler):
    def log_message(self, *a):
        pass

    def do_GET(self):
        self.send_response(200); self.end_headers(); self.wfile.write(str(REF[0]).encode())


REF = [100]
servers = []
for h in (Node, Report, Ref):
    s = http.server.ThreadingHTTPServer(("127.0.0.1", 0), h)
    threading.Thread(target=s.serve_forever, daemon=True).start()
    servers.append(s)
node_port, rep_port, ref_port = (s.server_address[1] for s in servers)

tmp = tempfile.mkdtemp()
cfg_file = os.path.join(tmp, "watch.json")
json.dump({"rpc_port": node_port, "rpc_timeout": 2, "alert_url": f"http://127.0.0.1:{rep_port}/v1/report",
           "reference_urls": [f"http://127.0.0.1:{ref_port}/api/getblockcount"]}, open(cfg_file, "w"))
w.CONFIG = cfg_file
w.STATE_DIR = tmp
os.environ["AUTRADE_AU_RPC_PW"] = "x"
cfg = w.load_config()

print("conditions")
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "ok", "all sources agree -> ok")
NODE["headers"] = 101
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "behind", "own headers ahead of blocks -> behind")
NODE["headers"] = 100; NODE["peers"] = [{"synced_headers": 101, "startingheight": 100, "subver": "/Aurum:32.1.0/"}]
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "behind", "a peer sent a newer header -> behind")
NODE["peers"] = [{"synced_headers": -1, "startingheight": 100, "subver": "/Aurum:32.1.0/"}, {"synced_headers": -1, "startingheight": 100, "subver": "/Aurum:32.1.0/"},
                 {"synced_headers": -1, "startingheight": 9999999, "subver": "/Aurum:32.1.0/"}]
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "ok", "one peer claiming a huge height does not count (median)")
NODE["peers"] = [{"synced_headers": 100, "startingheight": 101, "subver": "/Aurum:32.1.0/"}, {"synced_headers": 100, "startingheight": 101, "subver": "/Aurum:32.1.0/"}]
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "behind", "most peers started higher -> behind")
NODE["peers"] = [{"synced_headers": 100, "startingheight": 100, "subver": "/Aurum:32.1.0/"}]; REF[0] = 102
k, d = w.condition(w.observe(cfg, "x"), cfg)
ok(k == "behind" and "102" in d and "2 behind" in d, "reference explorer ahead -> behind, with the numbers")
REF[0] = "not a number"
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "ok", "a reference that gives no number is ignored")
REF[0] = 100; NODE["peers"] = [{"synced_headers": -1, "startingheight": 930000, "subver": "/Satoshi:29.0.0/"}] * 10
k, d = w.condition(w.observe(cfg, "x"), cfg)
ok(k == "no_au_peers" and "10 connections" in d, "only Bitcoin peers -> no_au_peers")
NODE["peers"] = [{"synced_headers": 200, "startingheight": 200, "subver": "/Satoshi:29.0.0/"},
                 {"synced_headers": 100, "startingheight": 100, "subver": "/Aurum:32.1.0/"}]
k, d = w.condition(w.observe(cfg, "x"), cfg)
ok(k == "ok" and "1 AurumCoin peers of 2" in d, "a Bitcoin peer's heights are not counted")
s, m = w.evaluate({}, "no_au_peers", "y", 0, cfg)
s, m = w.evaluate(s, "no_au_peers", "y", 20 * 60, cfg)
ok(m is not None and "no AurumCoin peers" in m[0], "mail after 20 minutes with no AurumCoin peers")
REF[0] = 100; NODE["peers"] = []
ok(w.condition(w.observe(cfg, "x"), cfg)[0] == "no_peers", "no connections -> no_peers")
NODE["peers"] = [{"synced_headers": 100, "startingheight": 100, "subver": "/Aurum:32.1.0/"}]; NODE["hang"] = 3
t0 = time.time(); k, d = w.condition(w.observe(cfg, "x"), cfg)
ok(k == "no_answer" and time.time() - t0 < 2.9 + 15, "a node that hangs -> no_answer (" + d + ")")
NODE["hang"] = 0
ok(w.condition({"answer": True, "height": 100, "headers": 100, "peers": 3, "peers_headers": None,
                "peers_start_median": None, "references": [None]}, cfg)[0] == "ok", "no other source -> ok")

print("alert timing")
s, m = w.evaluate({}, "no_answer", "x", 1000, cfg)
ok(m is None and s["problem"] == "no_answer", "no mail at the first sign of a problem")
s, m = w.evaluate(s, "no_answer", "x", 1000 + 9 * 60, cfg)
ok(m is None, "no mail at 9 minutes without an answer")
s, m = w.evaluate(s, "no_answer", "x", 1000 + 10 * 60, cfg)
ok(m is not None and "not answering" in m[0], "mail at 10 minutes without an answer")
s["alerted"] = True
s, m = w.evaluate(s, "behind", "y", 1000 + 30 * 60, cfg)
ok(m is None, "no second mail while the same problem goes on")
s, m = w.evaluate(s, "ok", "block 101, 3 peers", 1000 + 40 * 60, cfg)
ok(m is not None and "OK again" in m[0] and "40 minutes" in m[1], "one OK mail when it is over")
ok(s["problem"] is None and not s["alerted"], "state cleared after the OK mail")
s, m = w.evaluate(s, "ok", "z", 1000 + 45 * 60, cfg)
ok(m is None, "no mail while all is OK")
s, m = w.evaluate({}, "behind", "y", 0, cfg)
s, m = w.evaluate(s, "behind", "y", 19 * 60, cfg)
ok(m is None, "no mail at 19 minutes behind")
s, m = w.evaluate(s, "behind", "y", 20 * 60, cfg)
ok(m is not None and "behind" in m[0], "mail at 20 minutes behind")
s, m = w.evaluate({}, "behind", "y", 0, cfg)
s, m = w.evaluate(s, "ok", "z", 5 * 60, cfg)
ok(m is None, "a short problem with no alert sends no OK mail")

print("full runs")
open(os.path.join(tmp, "state.json"), "w").write("{}")
NODE["hang"] = 3
w.main([])
st = json.load(open(os.path.join(tmp, "state.json")))
ok(st["problem"] == "no_answer" and not SENT, "first run of a hang: state saved, nothing sent")
st["since"] -= 11 * 60; json.dump(st, open(os.path.join(tmp, "state.json"), "w"))
w.main([])
ok(len(SENT) == 1 and "not answering" in SENT[0]["text"], "a hang over 10 minutes sends one alert")
ok(SENT and SENT[0]["type"] == "bug_report" and "@" not in json.dumps(SENT[0]), "alert names no mail address")
w.main([])
ok(len(SENT) == 1, "no repeat alert on the next run")
NODE["hang"] = 0; REPORT_STATUS[0] = 500
w.main([])
st = json.load(open(os.path.join(tmp, "state.json")))
ok(len(SENT) == 1 and st["problem"] == "no_answer" and st["alerted"], "OK mail that failed keeps the problem open")
REPORT_STATUS[0] = 200
w.main([])
st = json.load(open(os.path.join(tmp, "state.json")))
ok(len(SENT) == 2 and "OK again" in SENT[1]["text"] and st["problem"] is None, "OK mail sent on the retry")
w.main(["--test-mail"])
ok(len(SENT) == 3 and "test mail" in SENT[2]["text"], "--test-mail sends one mail")

print((f"ALL {COUNT[0]} TESTS PASSED" if not FAILS else f"{len(FAILS)} FAILED: " + ", ".join(FAILS)))
sys.exit(1 if FAILS else 0)
