// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
import { test } from "node:test";
import assert from "node:assert/strict";
import { mkdtemp, readdir, readFile } from "node:fs/promises";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { createServer } from "node:http";
import { parseReport, buildMessage } from "../src/report.js";
import { clientKey, WindowLimit } from "../src/limits.js";
import { createHandler } from "../src/app.js";
import { spoolSender } from "../src/senders.js";

const PNG = Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), Buffer.alloc(16)]).toString("base64");

test("a valid report is accepted and secrets are refused", () => {
  const r = parseReport({ type: "bug_report", text: "Swap button does nothing", email: "a@example.com", meta: { app_version: "0.1.0", secret: "x" }, screenshot_png_base64: PNG });
  assert.equal(r.type, "bug_report");
  assert.deepEqual(r.meta, { app_version: "0.1.0" });
  assert.ok(r.screenshot);
  const seed = Array(12).fill("abandon").join(" ");
  assert.throws(() => parseReport({ type: "bug_report", text: `my words ${seed}` }), { code: "looks_secret" });
  assert.throws(() => parseReport({ type: "bug_report", text: "key " + "ab".repeat(32) }), { code: "looks_secret" });
  assert.throws(() => parseReport({ type: "support", text: "x" }), { code: "bad_type" });
  assert.throws(() => parseReport({ type: "suggestion", text: "  " }), { code: "empty_text" });
  assert.throws(() => parseReport({ type: "suggestion", text: "x", email: "not-an-email" }), { code: "bad_email" });
  assert.throws(() => parseReport({ type: "suggestion", text: "x", screenshot_png_base64: Buffer.from("GIF89a....").toString("base64") }), { code: "bad_screenshot" });
});

test("the message goes to the set recipient with the screenshot attached", () => {
  const r = parseReport({ type: "suggestion", text: "Add dark gold\nsecond line", email: "a@example.com", screenshot_png_base64: PNG });
  const m = buildMessage(r, { to: "dev@autrade.io", from: "AuTrade reports <reports@autrade.io>", id: "abc", now: new Date(0) });
  assert.match(m, /^From: AuTrade reports <reports@autrade.io>\r\nTo: dev@autrade.io\r\nReply-To: a@example.com\r\n/);
  assert.match(m, /Subject: \[AuTrade Suggestion\] Add dark gold\r\n/);
  assert.match(m, /filename="screenshot.png"/);
  const textPart = m.split("Content-Transfer-Encoding: base64\r\n\r\n")[1].split("\r\n--")[0];
  assert.match(Buffer.from(textPart.replace(/\r\n/g, ""), "base64").toString("utf8"), /second line/);
});

test("IPv6 clients are counted by /64 and limits hold", () => {
  assert.equal(clientKey("2001:db8:1:2:aaaa::1"), clientKey("2001:db8:1:2:bbbb::9"));
  assert.notEqual(clientKey("2001:db8:1:2::1"), clientKey("2001:db8:1:3::1"));
  assert.equal(clientKey("::ffff:192.0.2.1"), "192.0.2.1");
  let t = 0;
  const l = new WindowLimit({ max: 2, windowMs: 1000, now: () => t });
  assert.ok(l.take("a") && l.take("a"));
  assert.equal(l.take("a"), false);
  t = 1000;
  assert.ok(l.take("a"));
});

async function withServer(opts, fn) {
  const server = createServer(createHandler(opts));
  await new Promise((r) => server.listen(0, "127.0.0.1", r));
  const base = `http://127.0.0.1:${server.address().port}`;
  try { await fn(base); } finally { server.close(); }
}

const post = (base, body, origin = "https://autrade.io") =>
  fetch(`${base}/v1/report`, { method: "POST", headers: { "Content-Type": "application/json", Origin: origin }, body: JSON.stringify(body) });

test("end to end: spooled, rate limited, wrong origin refused", async () => {
  const dir = await mkdtemp(join(tmpdir(), "report-"));
  await withServer({ send: spoolSender(dir), perClientPerHour: 2 }, async (base) => {
    const ok = await post(base, { type: "bug_report", text: "Order book cut off" });
    assert.equal(ok.status, 200);
    assert.equal(ok.headers.get("access-control-allow-origin"), "https://autrade.io");
    const files = await readdir(dir);
    assert.equal(files.length, 1);
    assert.match(await readFile(join(dir, files[0]), "utf8"), /To: dev@autrade.io/);
    assert.equal((await post(base, { type: "bug_report", text: "x" }, "https://evil.example")).status, 403);
    assert.equal((await post(base, { type: "bug_report", text: "y" })).status, 200);
    assert.equal((await post(base, { type: "bug_report", text: "z" })).status, 429);
  });
});

test("a failed send says so and logs no report text", async () => {
  const logged = [];
  const orig = console.error;
  console.error = (...a) => logged.push(a.join(" "));
  try {
    await withServer({ send: async () => { throw Object.assign(new Error("x"), { code: "ECONNREFUSED" }); } }, async (base) => {
      const r = await post(base, { type: "bug_report", text: "private words here" });
      assert.equal(r.status, 502);
    });
  } finally { console.error = orig; }
  assert.equal(logged.join("\n").includes("private words"), false);
});
