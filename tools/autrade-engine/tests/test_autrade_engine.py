# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Tests for autrade-engine. They run a fake engine (fake_kdf.py) on a free
local port; no network, no money. Set AUTRADE_TEST_REAL_KDF to the path of
the real engine file to also run the wallet test against it.

    python3 -I -m unittest discover -s tools/autrade-engine/tests
"""
import hashlib
import io
import json
import os
import re
import socket
import stat
import subprocess
import sys
import tempfile
import time
import unittest
from contextlib import redirect_stdout, redirect_stderr
from importlib.machinery import SourceFileLoader

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPT = os.path.join(ROOT, "autrade-engine")
FAKE = os.path.join(ROOT, "tests", "fake_kdf.py")
ae = SourceFileLoader("autrade_engine", SCRIPT).load_module()
TEST_WORDS = "abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon abandon about"


def free_port():
    s = socket.socket()
    s.bind(("127.0.0.1", 0))
    p = s.getsockname()[1]
    s.close()
    return p


def run(*args, stdin=""):
    """Runs the script as a person would and returns (code, stdout, stderr)."""
    r = subprocess.run([sys.executable, "-I", SCRIPT, *args], input=stdin, capture_output=True, text=True, env=os.environ.copy(), timeout=120)
    return r.returncode, r.stdout, r.stderr


class Base(unittest.TestCase):
    def setUp(self):
        self.tmp = tempfile.TemporaryDirectory()
        self.home = os.path.join(self.tmp.name, "engine")
        self.bin = os.path.join(self.tmp.name, "kdf")
        with open(self.bin, "w") as f:
            f.write(f"#!/bin/sh\nexec {sys.executable} -I {FAKE}\n")
        os.chmod(self.bin, 0o755)
        self.env = {k: os.environ.get(k) for k in ("AUTRADE_ENGINE_HOME", "AUTRADE_KDF_BIN", "AUTRADE_KDF_SHA256")}
        os.environ["AUTRADE_ENGINE_HOME"] = self.home
        os.environ["AUTRADE_KDF_BIN"] = self.bin
        with open(self.bin, "rb") as f:
            os.environ["AUTRADE_KDF_SHA256"] = hashlib.sha256(f.read()).hexdigest()
        self.port = free_port()

    def tearDown(self):
        conf = os.path.join(self.home, "kdf.json")
        if os.path.exists(conf):
            run("stop")
        for k, v in self.env.items():
            if v is None:
                os.environ.pop(k, None)
            else:
                os.environ[k] = v
        self.tmp.cleanup()

    def conf(self):
        with open(os.path.join(self.home, "kdf.json")) as f:
            return json.load(f)

    def requests(self):
        p = os.path.join(self.home, "requests.jsonl")
        if not os.path.exists(p):
            return []
        with open(p) as f:
            return [json.loads(l) for l in f]


class InitTests(Base):
    def test_init_makes_a_private_hd_wallet_on_autrades_network(self):
        code, out, _ = run("init", f"--port={self.port}")
        self.assertEqual(code, 0, out)
        self.assertEqual(stat.S_IMODE(os.stat(self.home).st_mode), 0o700)
        for f in ("kdf.json", "userpass"):
            self.assertEqual(stat.S_IMODE(os.stat(os.path.join(self.home, f)).st_mode), 0o600, f)
        c = self.conf()
        self.assertEqual(c["netid"], 7979)
        self.assertEqual(c["seednodes"], ["seed1.autrade.io", "seed2.autrade.io"])
        self.assertEqual(c["rpcip"], "127.0.0.1")
        self.assertEqual(c["rpcport"], self.port)
        self.assertTrue(c["enable_hd"])
        self.assertNotIn("passphrase", c)
        self.assertEqual([x["coin"] for x in c["coins"]], ["ETH", "USDC-ERC20"])
        with open(os.path.join(self.home, "userpass")) as f:
            self.assertEqual(f.read().strip(), c["rpc_password"])
        self.assertNotEqual(c["rpc_password"], c["wallet_password"])
        self.assertIn("backup", out)

    def test_passwords_meet_the_engines_rules(self):
        for _ in range(200):
            p = ae.random_secret()
            self.assertEqual(len(p), 40)
            self.assertTrue(re.search("[a-z]", p) and re.search("[A-Z]", p) and re.search("[0-9]", p) and re.search("[^A-Za-z0-9]", p))
            self.assertIsNone(re.search(r"(.)\1\1", p))

    def test_init_never_overwrites_a_wallet(self):
        run("init", f"--port={self.port}")
        with open(os.path.join(self.home, "kdf.json")) as f:
            before = f.read()
        code, _, err = run("init")
        self.assertEqual(code, 1)
        self.assertIn("already exists", err)
        with open(os.path.join(self.home, "kdf.json")) as f:
            self.assertEqual(f.read(), before)

    def test_restore_checks_the_words_and_keeps_them_out_of_view(self):
        with redirect_stdout(io.StringIO()), redirect_stderr(io.StringIO()):
            with self.assertRaises(ae.Stop):
                ae.cmd_init(["--restore"], read_words=lambda: "only three words")
        self.assertFalse(os.path.exists(os.path.join(self.home, "kdf.json")))
        out = io.StringIO()
        with redirect_stdout(out):
            ae.cmd_init(["--restore", f"--port={self.port}"], read_words=lambda: "  " + TEST_WORDS.replace(" ", "   ") + "\n")
        self.assertEqual(self.conf()["passphrase"], TEST_WORDS)
        self.assertNotIn("abandon", out.getvalue())

    def test_bad_port_is_refused(self):
        code, _, err = run("init", "--port=80")
        self.assertEqual(code, 1)
        self.assertIn("port", err)


class EngineTests(Base):
    def test_start_refuses_an_engine_file_that_does_not_match(self):
        run("init", f"--port={self.port}")
        os.environ["AUTRADE_KDF_SHA256"] = "0" * 64
        code, _, err = run("start")
        self.assertEqual(code, 1)
        self.assertIn("does not match", err)
        os.environ.pop("AUTRADE_KDF_SHA256")
        code, _, err = run("start")
        self.assertIn(ae.KDF_SHA256, err, "without an override the pinned SHA-256 is the one checked")

    def test_start_connects_eth_and_usdc_in_hd_mode_with_autrades_nodes(self):
        run("init", f"--port={self.port}")
        code, out, err = run("start")
        self.assertEqual(code, 0, err)
        self.assertIn("0x1111111111111111111111111111111111111111", out)
        req = [r for r in self.requests() if r["method"] == "task::enable_eth::init"][0]["params"]
        self.assertEqual(req["ticker"], "ETH")
        self.assertEqual([n["url"] for n in req["nodes"]], ["https://ethereum-rpc.publicnode.com", "https://eth.drpc.org", "https://1rpc.io/eth"])
        self.assertEqual(req["swap_contract_address"], ae.SWAP_CONTRACT)
        self.assertEqual(req["erc20_tokens_requests"], [{"ticker": "USDC-ERC20", "required_confirmations": 3}])
        self.assertEqual(req["priv_key_policy"], {"type": "ContextPrivKey"})
        self.assertEqual(req["required_confirmations"], 3)
        self.assertNotIn("userpass", json.dumps(self.requests()))
        code, out, _ = run("start")
        self.assertIn("already running", out)
        self.assertEqual(len([r for r in self.requests() if r["method"] == "task::enable_eth::init"]), 1, "coins are connected once")

    def test_status_address_stop(self):
        run("init", f"--port={self.port}")
        run("start")
        code, out, _ = run("status")
        self.assertEqual(code, 0)
        self.assertIn("fake-kdf", out)
        self.assertIn("ETH          0.5", out)
        code, out, _ = run("address")
        self.assertIn("deposit address: 0x1111", out)
        code, out, _ = run("stop")
        self.assertIn("Engine stopped", out)
        code, out, _ = run("status")
        self.assertEqual(code, 1)
        self.assertIn("not running", out)

    def test_backup_shows_the_words_only_after_yes(self):
        run("init", f"--port={self.port}")
        run("start", "--no-coins")
        code, out, _ = run("backup", stdin="no\n")
        self.assertNotIn("legal winner", out)
        code, out, _ = run("backup", stdin="YES\n")
        self.assertIn("legal winner thank year", out)

    def test_a_restored_wallet_leaves_kdf_json_after_the_first_start(self):
        with redirect_stdout(io.StringIO()):
            ae.cmd_init(["--restore", f"--port={self.port}"], read_words=lambda: TEST_WORDS)
        code, out, err = run("start", "--no-coins")
        self.assertEqual(code, 0, err)
        self.assertNotIn("passphrase", self.conf())
        self.assertEqual(stat.S_IMODE(os.stat(os.path.join(self.home, "kdf.json")).st_mode), 0o600)
        code, out, _ = run("backup", stdin="YES\n")
        self.assertIn(TEST_WORDS, out)

    def test_mcp_config_keeps_trading_off(self):
        run("init", f"--port={self.port}")
        code, out, _ = run("mcp-config")
        env = json.loads(out)["mcpServers"]["autrade"]["env"]
        self.assertEqual(env["AUTRADE_MCP_TRADING"], "off")
        self.assertEqual(env["AUTRADE_KDF_USERPASS_FILE"], os.path.join(self.home, "userpass"))
        self.assertEqual(env["AUTRADE_KDF_RPC_URL"], f"http://127.0.0.1:{self.port}")
        self.assertNotIn(self.conf()["rpc_password"], out)

    def test_commands_need_init_first(self):
        for cmd in ("start", "status", "backup", "mcp-config"):
            code, _, err = run(cmd)
            self.assertEqual(code, 1, cmd)
            self.assertIn("init", err)


@unittest.skipUnless(os.environ.get("AUTRADE_TEST_REAL_KDF"), "set AUTRADE_TEST_REAL_KDF to the real engine file")
class RealEngineTests(Base):
    """The real engine, with no network and no money: a new wallet keeps its
    words across a restart, and a restored wallet gives back the same words."""

    def setUp(self):
        super().setUp()
        os.environ["AUTRADE_KDF_BIN"] = os.environ["AUTRADE_TEST_REAL_KDF"]
        os.environ.pop("AUTRADE_KDF_SHA256", None)

    def words(self):
        out = run("backup", stdin="YES\n")[1]
        return out.strip().splitlines()[-1].split(":")[-1].strip()

    def test_new_wallet_keeps_its_words(self):
        run("init", f"--port={self.port}")
        self.assertEqual(run("start", "--no-coins")[0], 0)
        w = self.words()
        self.assertEqual(len(w.split()), 12)
        run("stop")
        run("start", "--no-coins")
        self.assertEqual(self.words(), w)

    def test_restored_wallet(self):
        with redirect_stdout(io.StringIO()):
            ae.cmd_init(["--restore", f"--port={self.port}"], read_words=lambda: TEST_WORDS)
        run("start", "--no-coins")
        self.assertNotIn("passphrase", self.conf())
        run("stop")
        run("start", "--no-coins")
        self.assertEqual(self.words(), TEST_WORDS)


class FileTests(unittest.TestCase):
    def test_no_hebrew_in_code_or_file_names(self):
        for d, _, files in os.walk(ROOT):
            if "__pycache__" in d:
                continue
            for f in files:
                p = os.path.join(d, f)
                self.assertIsNone(re.search("[\u0590-\u05ff]", p), p)
                self.assertIsNone(re.search("[\u0590-\u05ff]", open(p, encoding="utf-8", errors="ignore").read()), p)

    def test_engine_hash_is_the_one_the_bot_uses(self):
        bot = os.path.join(ROOT, "..", "..", "servers", "bot", "autrade-bot-setup.sh")
        if os.path.exists(bot):
            self.assertIn(ae.KDF_SHA256, open(bot).read())


if __name__ == "__main__":
    unittest.main()
