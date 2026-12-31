# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
"""Checks the open-order lines of `autrade-bot status`: the engine gives exact
fractions with about 100 digits, and the status shows them shortened."""
import json
import os
import re
import subprocess
import sys
import unittest

HERE = os.path.dirname(os.path.abspath(__file__))


def orders_snippet():
    """The Python that `autrade-bot status` runs on the engine's my_orders answer."""
    src = open(os.path.join(HERE, "autrade-bot")).read()
    part = src.split('rpc \'{"method":"my_orders"}\' | python3 -I -c \'', 1)[1]
    return part.split("'\n", 1)[0]


def run(answer):
    out = subprocess.run([sys.executable, "-I", "-c", orders_snippet()],
                         input=json.dumps(answer), capture_output=True, text=True, check=True)
    return out.stdout


class StatusFormat(unittest.TestCase):
    def test_long_volume_is_shortened(self):
        vol = "0.01287345678912345678912345678912345678912345678912345678912345678912345678912345678912345678"
        out = run({"result": {"maker_orders": {"a": {"max_base_vol": vol, "base": "ETH",
                                                     "price": "2994.570000000000000000000001", "rel": "USDC-ERC20"}}}})
        self.assertEqual(out.strip(), "sell 0.01287345 ETH at 2994.57 USDC-ERC20")

    def test_whole_and_small_numbers(self):
        out = run({"result": {"maker_orders": {"b": {"max_base_vol": "5", "base": "USDC-ERC20",
                                                     "price": "0.0003", "rel": "ETH"}}}})
        self.assertEqual(out.strip(), "sell 5 USDC-ERC20 at 0.0003 ETH")

    def test_never_rounds_up(self):
        out = run({"result": {"maker_orders": {"c": {"max_base_vol": "0.123456789999", "base": "ETH",
                                                     "price": "1", "rel": "USDC-ERC20"}}}})
        self.assertIn("sell 0.12345678 ETH", out)

    def test_no_orders(self):
        self.assertEqual(run({"result": {"maker_orders": {}}}).strip(), "none")


if __name__ == "__main__":
    unittest.main()
