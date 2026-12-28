// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// AuTrade bug report Worker: takes a report from the web app's Report a bug
// window and emails it to the developers through Cloudflare's send_email
// binding. It stores nothing and logs nothing about a report or its sender.
//
// Bindings and settings (see wrangler.jsonc):
//   EMAIL            send_email binding
//   PER_CLIENT       rate limit binding, keyed by the client's network
//   ALL_CLIENTS      rate limit binding, one shared key
//   REPORT_TO        recipient: a verified destination address in Email
//                    Routing (set in the dashboard, not in the code)
//   REPORT_FROM      sender, an address on autrade.io
//   ALLOWED_ORIGINS  comma-separated origins allowed to send

export const MAX_TEXT = 4000;
export const MAX_EMAIL = 254;
export const MAX_SCREENSHOT_BYTES = 2 * 1024 * 1024;
export const MAX_BODY_BYTES = 3 * 1024 * 1024;
export const TYPES = { bug_report: "Bug report", suggestion: "Suggestion" };
const META_KEYS = ["app_version", "build", "commit", "platform", "browser", "language", "screen", "timestamp"];
const PNG = [137, 80, 78, 71, 13, 10, 26, 10];
const EMAIL_RE = /^[^\s@<>"',;]{1,64}@[^\s@<>"',;]{1,189}\.[a-z]{2,24}$/i;
// Twelve or more lowercase words in a row look like a recovery phrase.
const SEED_RE = /\b(?:[a-z]{3,8}\s+){11,23}[a-z]{3,8}\b/;
// 64 hex characters, or a WIF or extended private key, look like a key.
const KEY_RE = /\b(?:[0-9a-f]{64}|[5KL][1-9A-HJ-NP-Za-km-z]{50,51}|xprv[1-9A-HJ-NP-Za-km-z]{100,})\b/i;

/** A report the Worker refuses, with a fixed code and a message for the user. */
export class ReportError extends Error {
  /**
   * @param {string} code Fixed error code such as empty_text.
   * @param {string} message Text shown to the user.
   */
  constructor(code, message) {
    super(message);
    this.code = code;
  }
}

/** Removes control characters (keeps tab and line breaks) and cuts to max characters. */
const clean = (s, max) =>
  String(s ?? "")
    .replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f\u007f]/g, "")
    .slice(0, max);

/**
 * Checks the JSON body and returns the report, or throws ReportError.
 * @param {object} body type, text, optional email, meta and screenshot_png_base64.
 * @returns {{type: string, text: string, email: string|null, meta: object, screenshot: string|null}}
 *   screenshot stays base64 text here.
 * @throws {ReportError} bad_request, bad_type, empty_text, text_too_long,
 *   looks_secret, bad_email, bad_screenshot or screenshot_too_large.
 */
export function parseReport(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new ReportError("bad_request", "Send a JSON object.");
  const type = body.type;
  if (!Object.hasOwn(TYPES, type)) throw new ReportError("bad_type", "type must be bug_report or suggestion.");
  const text = clean(body.text, MAX_TEXT + 1).trim();
  if (!text) throw new ReportError("empty_text", "Write what happened.");
  if (text.length > MAX_TEXT) throw new ReportError("text_too_long", `At most ${MAX_TEXT} characters.`);
  if (SEED_RE.test(text.toLowerCase()) || KEY_RE.test(text)) {
    throw new ReportError("looks_secret", "The text looks like a recovery phrase or a private key. Remove it: nobody needs it to fix a bug.");
  }
  let email = null;
  if (body.email != null && body.email !== "") {
    email = clean(body.email, MAX_EMAIL + 1).trim();
    if (email.length > MAX_EMAIL || !EMAIL_RE.test(email)) throw new ReportError("bad_email", "The email address is not valid.");
  }
  const meta = {};
  if (body.meta && typeof body.meta === "object" && !Array.isArray(body.meta)) {
    for (const k of META_KEYS) if (body.meta[k] != null) meta[k] = clean(body.meta[k], 200);
  }
  let screenshot = null;
  const shot = body.screenshot_png_base64;
  if (shot != null && shot !== "") {
    if (typeof shot !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(shot)) throw new ReportError("bad_screenshot", "The screenshot must be a base64 PNG.");
    if (Math.floor((shot.length * 3) / 4) > MAX_SCREENSHOT_BYTES + 2) throw new ReportError("screenshot_too_large", "The screenshot is too large.");
    const head = atob(shot.slice(0, 12));
    if (head.length < 8 || PNG.some((b, i) => head.charCodeAt(i) !== b)) throw new ReportError("bad_screenshot", "The screenshot must be a PNG.");
    screenshot = shot;
  }
  return { type, text, email, meta, screenshot };
}

/**
 * The client's network for the rate limit: IPv4 as is, IPv6 by its /64.
 * @param {string} address The CF-Connecting-IP value.
 * @returns {string} The key, or "unknown" when there is no address.
 */
export function clientKey(address) {
  if (typeof address !== "string" || address === "") return "unknown";
  const a = address.trim().toLowerCase();
  if (!a.includes(":")) return a;
  const [head, tail = ""] = a.split("::");
  const h = head ? head.split(":") : [];
  const t = tail ? tail.split(":") : [];
  const groups = a.includes("::") ? [...h, ...Array(Math.max(0, 8 - h.length - t.length)).fill("0"), ...t] : h;
  return groups.slice(0, 4).map((g) => g.replace(/^0+(?=.)/, "")).join(":") + "::/64";
}

/**
 * Base64 to bytes.
 * @param {string} b64
 * @returns {Uint8Array}
 * @throws {DOMException} When the text is not valid base64.
 */
export function base64ToBytes(b64) {
  const bin = atob(b64);
  const out = new Uint8Array(bin.length);
  for (let i = 0; i < bin.length; i++) out[i] = bin.charCodeAt(i);
  return out;
}

/**
 * The email for a report, in the shape env.EMAIL.send() takes. The
 * screenshot goes as bytes: a string given as attachment content is sent as
 * text, which made the attached PNG unreadable.
 * @param {object} report Result of parseReport.
 * @param {object} opts to, from and id (the report id, also in the text).
 * @returns {object} Message for env.EMAIL.send().
 */
export function buildEmail(report, { to, from, id }) {
  const firstLine = report.text.split("\n")[0].slice(0, 70);
  const lines = [
    TYPES[report.type],
    "",
    report.text,
    "",
    "----",
    `Reply to: ${report.email ?? "(no email given)"}`,
    ...Object.entries(report.meta).map(([k, v]) => `${k}: ${v}`),
    `report id: ${id}`
  ];
  return {
    from: { email: from, name: "AuTrade reports" },
    to,
    ...(report.email ? { replyTo: report.email } : {}),
    subject: `[AuTrade ${TYPES[report.type]}] ${firstLine}`,
    text: lines.join("\n"),
    ...(report.screenshot
      ? { attachments: [{ content: base64ToBytes(report.screenshot), filename: "screenshot.png", type: "image/png", disposition: "attachment" }] }
      : {})
  };
}

/** Bytes -> base64, in 32 KiB steps so large screenshots do not overflow the call stack. */
const bytesToBase64 = (bytes) => {
  let bin = "";
  for (let i = 0; i < bytes.length; i += 0x8000) bin += String.fromCharCode(...bytes.subarray(i, i + 0x8000));
  return btoa(bin);
};
/** UTF-8 text -> base64. */
const utf8b64 = (text) => bytesToBase64(new TextEncoder().encode(text));
/** Base64 in 76-character lines with CRLF, for MIME bodies. */
const wrap76 = (b64) => b64.replace(/.{1,76}/g, "$&\r\n");
/** Leaves plain ASCII as is; otherwise encodes as an RFC 2047 UTF-8 word. */
const encodeHeader = (s) => (/^[\x20-\x7e]*$/.test(s) ? s : `=?UTF-8?B?${utf8b64(s)}?=`);

/**
 * The same email as raw MIME (RFC 5322), for the older Email Routing send
 * path, which needs no Email Sending set-up on the domain.
 * @param {object} mail Result of buildEmail.
 * @param {object} opts id and now.
 * @returns {string} The full message with CRLF line ends.
 */
export function buildMime(mail, { id, now = new Date() }) {
  const boundary = `autrade-${id}`;
  const headers = [
    `From: "${mail.from.name}" <${mail.from.email}>`,
    `To: ${mail.to}`,
    ...(mail.replyTo ? [`Reply-To: ${mail.replyTo}`] : []),
    `Subject: ${encodeHeader(mail.subject)}`,
    `Date: ${now.toUTCString()}`,
    `Message-ID: <${id}@autrade.io>`,
    "MIME-Version: 1.0",
    `Content-Type: multipart/mixed; boundary="${boundary}"`
  ];
  const parts = [`--${boundary}`, "Content-Type: text/plain; charset=utf-8", "Content-Transfer-Encoding: base64", "", wrap76(utf8b64(mail.text))];
  for (const a of mail.attachments ?? []) {
    const b64 = typeof a.content === "string" ? a.content : bytesToBase64(a.content);
    parts.push(`--${boundary}`, `Content-Type: ${a.type}; name="${a.filename}"`, `Content-Disposition: attachment; filename="${a.filename}"`, "Content-Transfer-Encoding: base64", "", wrap76(b64));
  }
  parts.push(`--${boundary}--`, "");
  return headers.join("\r\n") + "\r\n\r\n" + parts.join("\r\n");
}

// Errors that mean the domain is not set up for Email Sending; the Email
// Routing path can still deliver to a verified destination address.
const ROUTING_FALLBACK = new Set(["E_SENDER_DOMAIN_NOT_CONFIGURED", "E_SENDER_DOMAIN_NOT_AVAILABLE", "E_EMAIL_SENDING_NOT_READY"]);

/**
 * Sends the email with the send_email binding. When the domain is not set up
 * for Email Sending, sends it again as raw MIME through Email Routing.
 * @param {object} env Worker bindings (EMAIL, and EmailMessageClass in tests).
 * @param {object} mail Result of buildEmail.
 * @param {string} id Report id.
 * @returns {Promise<void>}
 * @throws Any other send error.
 */
async function sendReport(env, mail, id) {
  try {
    await env.EMAIL.send(mail);
  } catch (e) {
    if (!ROUTING_FALLBACK.has(e?.code)) throw e;
    const EmailMessage = env.EmailMessageClass ?? (await import("cloudflare:email")).EmailMessage;
    await env.EMAIL.send(new EmailMessage(mail.from.email, mail.to, buildMime(mail, { id })));
  }
}

/**
 * CORS headers for an allowed origin.
 * @param {string|null} origin The request's Origin header.
 * @param {object} env Worker settings (ALLOWED_ORIGINS).
 * @returns {{ok: boolean, headers: object}} ok is false for an origin that is
 *   not allowed; a request with no Origin header is ok without headers.
 */
function corsHeaders(origin, env) {
  const allowed = String(env.ALLOWED_ORIGINS ?? "https://autrade.io").split(",").map((s) => s.trim()).filter(Boolean);
  if (!origin || !allowed.includes(origin)) return { ok: !origin, headers: {} };
  return {
    ok: true,
    headers: {
      "Access-Control-Allow-Origin": origin,
      Vary: "Origin",
      "Access-Control-Allow-Methods": "POST, OPTIONS",
      "Access-Control-Allow-Headers": "Content-Type",
      "Access-Control-Max-Age": "600"
    }
  };
}

/** A JSON Response that must not be cached. */
const json = (status, body, headers = {}) =>
  new Response(JSON.stringify(body), { status, headers: { "Content-Type": "application/json", "Cache-Control": "no-store", ...headers } });

export default {
  /**
   * Worker entry. Routes: GET /v1/health, POST /v1/report. Checks origin,
   * type and size, rate limits by client network and overall, checks the
   * report and sends it by email.
   * @param {Request} request
   * @param {object} env Bindings and settings listed at the top of this file.
   * @returns {Promise<Response>}
   * Security: nothing is stored; the client address is only a rate-limit key.
   */
  async fetch(request, env) {
    const url = new URL(request.url);
    const origin = request.headers.get("Origin");
    const cors = corsHeaders(origin, env);
    if (request.method === "OPTIONS") return new Response(null, { status: cors.ok ? 204 : 403, headers: cors.headers });
    if (request.method === "GET" && url.pathname === "/v1/health") return json(200, { ok: true, configured: Boolean(env.REPORT_TO && env.EMAIL) }, cors.headers);
    if (url.pathname !== "/v1/report") return json(404, { error: "not_found" }, cors.headers);
    if (request.method !== "POST") return json(405, { error: "method_not_allowed" }, cors.headers);
    if (!cors.ok) return json(403, { error: "origin_not_allowed" });
    if (!String(request.headers.get("Content-Type") ?? "").startsWith("application/json")) return json(415, { error: "json_only" }, cors.headers);
    const declared = Number(request.headers.get("Content-Length") ?? 0);
    if (declared > MAX_BODY_BYTES) return json(413, { error: "too_large" }, cors.headers);
    if (!env.REPORT_TO || !env.EMAIL) return json(503, { error: "not_configured", message: "The report service is not set up yet." }, cors.headers);

    // The client's address is used only as a rate-limit key, never stored
    // or logged by this code.
    const key = clientKey(request.headers.get("CF-Connecting-IP"));
    if (env.PER_CLIENT && !(await env.PER_CLIENT.limit({ key })).success) {
      return json(429, { error: "rate_limited", message: "Too many reports from this connection. Try again later." }, cors.headers);
    }
    if (env.ALL_CLIENTS && !(await env.ALL_CLIENTS.limit({ key: "all" })).success) {
      return json(503, { error: "busy", message: "The report service is busy. Try again later." }, cors.headers);
    }

    let raw;
    try {
      raw = await request.text();
    } catch {
      return json(400, { error: "bad_request" }, cors.headers);
    }
    if (raw.length > MAX_BODY_BYTES) return json(413, { error: "too_large" }, cors.headers);
    let report;
    try {
      report = parseReport(JSON.parse(raw));
    } catch (e) {
      if (e instanceof ReportError) return json(400, { error: e.code, message: e.message }, cors.headers);
      return json(400, { error: "bad_json" }, cors.headers);
    }
    const id = crypto.randomUUID();
    try {
      await sendReport(env, buildEmail(report, { to: env.REPORT_TO, from: env.REPORT_FROM ?? "reports@autrade.io", id }), id);
    } catch (e) {
      // No report content and no client address in the log.
      console.error(`report: send failed (${e?.code ?? e?.name ?? "error"})`);
      return json(502, { error: "send_failed", message: "The report could not be sent. Try again later." }, cors.headers);
    }
    return json(200, { ok: true, id }, cors.headers);
  }
};
