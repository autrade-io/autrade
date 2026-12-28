// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { clientIp } from "../src/server.js";

const req = (sock, realIp) => ({ socket: { remoteAddress: sock }, headers: realIp === undefined ? {} : { "x-real-ip": realIp } });

test("without trustProxy the socket address is used", () => {
  assert.equal(clientIp(req("127.0.0.1", "203.0.113.7"), false), "127.0.0.1");
});
test("behind a local proxy X-Real-IP is used", () => {
  assert.equal(clientIp(req("127.0.0.1", "203.0.113.7"), true), "203.0.113.7");
  assert.equal(clientIp(req("::1", "2001:db8::1"), true), "2001:db8::1");
  assert.equal(clientIp(req("::ffff:127.0.0.1", " 198.51.100.2 "), true), "198.51.100.2");
});
test("a header from a remote caller is ignored", () => {
  assert.equal(clientIp(req("198.51.100.9", "203.0.113.7"), true), "198.51.100.9");
});
test("a missing or malformed header falls back to the socket", () => {
  assert.equal(clientIp(req("127.0.0.1"), true), "127.0.0.1");
  assert.equal(clientIp(req("127.0.0.1", "evil, 1.2.3.4"), true), "127.0.0.1");
  assert.equal(clientIp(req("127.0.0.1", "not an ip"), true), "127.0.0.1");
});
