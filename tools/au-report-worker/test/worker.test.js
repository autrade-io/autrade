import { test } from "node:test";
import assert from "node:assert/strict";
import worker, { parseReport, clientKey, buildEmail, buildMime } from "../src/index.js";

const PNG = Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), Buffer.alloc(16)]).toString("base64");

function env({ allow = true, sent = [], fail = false } = {}) {
  return {
    REPORT_TO: "inbox@example.com",
    REPORT_FROM: "reports@autrade.io",
    ALLOWED_ORIGINS: "https://autrade.io,http://localhost:8080",
    EMAIL: { send: async (m) => { if (fail) throw Object.assign(new Error("x"), { code: "E_RATE_LIMIT_EXCEEDED" }); sent.push(m); return { messageId: "1" }; } },
    PER_CLIENT: { limit: async () => ({ success: allow }) },
    ALL_CLIENTS: { limit: async () => ({ success: true }) }
  };
}

const post = (body, origin = "https://autrade.io") =>
  new Request("https://report.autrade.io/v1/report", {
    method: "POST",
    headers: { "Content-Type": "application/json", Origin: origin, "CF-Connecting-IP": "2001:db8:1:2::5" },
    body: JSON.stringify(body)
  });

test("checks: types, secrets, email and screenshot", () => {
  assert.equal(parseReport({ type: "bug_report", text: "Swap stuck", screenshot_png_base64: PNG }).screenshot, PNG);
  assert.throws(() => parseReport({ type: "bug_report", text: Array(12).fill("abandon").join(" ") }), { code: "looks_secret" });
  assert.throws(() => parseReport({ type: "bug_report", text: "ab".repeat(32) }), { code: "looks_secret" });
  assert.throws(() => parseReport({ type: "support", text: "x" }), { code: "bad_type" });
  assert.throws(() => parseReport({ type: "suggestion", text: "x", email: "nope" }), { code: "bad_email" });
  assert.throws(() => parseReport({ type: "suggestion", text: "x", screenshot_png_base64: btoa("GIF89a.....") }), { code: "bad_screenshot" });
  const big = "A".repeat(Math.ceil((2 * 1024 * 1024 * 4) / 3) + 100);
  assert.throws(() => parseReport({ type: "suggestion", text: "x", screenshot_png_base64: big }), { code: "screenshot_too_large" });
  assert.equal(clientKey("2001:db8:1:2:aaaa::1"), clientKey("2001:db8:1:2:bbbb::2"));
});

test("a report is emailed to the set recipient with the screenshot", async () => {
  const sent = [];
  const res = await worker.fetch(post({ type: "suggestion", text: "Add a dark gold theme", email: "a@example.com", meta: { app_version: "0.1.0", wallet: "x" }, screenshot_png_base64: PNG }), env({ sent }));
  assert.equal(res.status, 200);
  assert.equal(res.headers.get("Access-Control-Allow-Origin"), "https://autrade.io");
  assert.equal(sent.length, 1);
  assert.equal(sent[0].to, "inbox@example.com");
  assert.equal(sent[0].replyTo, "a@example.com");
  assert.match(sent[0].subject, /^\[AuTrade Suggestion\] Add a dark gold theme$/);
  assert.equal(sent[0].attachments[0].filename, "screenshot.png");
  assert.equal(sent[0].text.includes("wallet"), false);
});

test("wrong origin, rate limit, preflight and send failure", async () => {
  assert.equal((await worker.fetch(post({ type: "bug_report", text: "x" }, "https://evil.example"), env())).status, 403);
  assert.equal((await worker.fetch(post({ type: "bug_report", text: "x" }), env({ allow: false }))).status, 429);
  const pre = await worker.fetch(new Request("https://report.autrade.io/v1/report", { method: "OPTIONS", headers: { Origin: "http://localhost:8080" } }), env());
  assert.equal(pre.status, 204);
  assert.equal(pre.headers.get("Access-Control-Allow-Origin"), "http://localhost:8080");
  const logged = [];
  const orig = console.error;
  console.error = (...a) => logged.push(a.join(" "));
  try {
    const r = await worker.fetch(post({ type: "bug_report", text: "private words" }), env({ fail: true }));
    assert.equal(r.status, 502);
  } finally { console.error = orig; }
  assert.equal(logged.join(" ").includes("private words"), false);
  const missing = env();
  delete missing.REPORT_TO;
  assert.equal((await worker.fetch(post({ type: "bug_report", text: "x" }), missing)).status, 503);
});

test("the email for a report has only what the app sent", () => {
  const r = parseReport({ type: "bug_report", text: "Line one\nLine two", meta: { language: "he" } });
  const m = buildEmail(r, { to: "t@example.com", from: "reports@autrade.io", id: "abc" });
  assert.equal(m.attachments, undefined);
  assert.equal(m.replyTo, undefined);
  assert.match(m.text, /language: he/);
  assert.match(m.text, /report id: abc/);
});

test("falls back to the Email Routing path when Email Sending is not set up", async () => {
  const sent = [];
  class FakeMessage { constructor(from, to, raw) { Object.assign(this, { from, to, raw }); } }
  const e = env();
  e.EmailMessageClass = FakeMessage;
  let first = true;
  e.EMAIL = { send: async (m) => { if (first) { first = false; throw Object.assign(new Error("x"), { code: "E_SENDER_DOMAIN_NOT_CONFIGURED" }); } sent.push(m); } };
  const res = await worker.fetch(post({ type: "bug_report", text: "Gold mark looks pink", screenshot_png_base64: PNG }), e);
  assert.equal(res.status, 200);
  assert.ok(sent[0] instanceof FakeMessage);
  assert.equal(sent[0].to, "inbox@example.com");
  assert.match(sent[0].raw, /^From: "AuTrade reports" <reports@autrade.io>\r\nTo: inbox@example.com\r\n/);
  assert.match(sent[0].raw, /Message-ID: <[^>]+@autrade.io>/);
  assert.match(sent[0].raw, /filename="screenshot.png"/);
  const mime = buildMime(buildEmail(parseReport({ type: "suggestion", text: "\u05e9\u05dc\u05d5\u05dd" }), { to: "t@example.com", from: "r@autrade.io", id: "x" }), { id: "x" });
  const body = mime.split("Content-Transfer-Encoding: base64\r\n\r\n")[1].split("\r\n--")[0].replace(/\r\n/g, "");
  assert.match(Buffer.from(body, "base64").toString("utf8"), /\u05e9\u05dc\u05d5\u05dd/);
});
