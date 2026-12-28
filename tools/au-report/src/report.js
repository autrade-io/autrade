// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// Checks a report from the app and turns it into an email.

export const MAX_TEXT = 4000;
export const MAX_EMAIL = 254;
export const MAX_SCREENSHOT_BYTES = 2 * 1024 * 1024;
export const TYPES = { bug_report: "Bug report", suggestion: "Suggestion" };
const META_KEYS = ["app_version", "build", "commit", "platform", "browser", "language", "screen", "timestamp"];
const PNG = Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]);
const EMAIL_RE = /^[^\s@<>"',;]{1,64}@[^\s@<>"',;]{1,189}\.[a-z]{2,24}$/i;
// Twelve or more lowercase words in a row look like a recovery phrase.
const SEED_RE = /\b(?:[a-z]{3,8}\s+){11,23}[a-z]{3,8}\b/;
// 64 hex characters, or a WIF / extended key, look like a private key.
const KEY_RE = /\b(?:[0-9a-f]{64}|[5KL][1-9A-HJ-NP-Za-km-z]{50,51}|xprv[1-9A-HJ-NP-Za-km-z]{100,})\b/i;

/** A report the service refuses, with a fixed code and a message for the user. */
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
 * @param {object} body type (bug_report or suggestion), text, optional email,
 *   meta (only known keys are kept) and screenshot_png_base64.
 * @returns {{type: string, text: string, email: string|null, meta: object, screenshot: Buffer|null}}
 * @throws {ReportError} bad_request, bad_type, empty_text, text_too_long,
 *   looks_secret (text looks like a recovery phrase or private key), bad_email,
 *   bad_screenshot or screenshot_too_large.
 */
export function parseReport(body) {
  if (!body || typeof body !== "object" || Array.isArray(body)) throw new ReportError("bad_request", "Send a JSON object.");
  const type = body.type;
  if (!Object.hasOwn(TYPES, type)) throw new ReportError("bad_type", "type must be bug_report or suggestion.");
  const text = clean(body.text, MAX_TEXT + 1).trim();
  if (!text) throw new ReportError("empty_text", "Write what happened.");
  if (text.length > MAX_TEXT) throw new ReportError("text_too_long", `At most ${MAX_TEXT} characters.`);
  // Refuse anything that looks like a recovery phrase or a private key, so
  // it never reaches a mailbox.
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
  if (body.screenshot_png_base64 != null && body.screenshot_png_base64 !== "") {
    if (typeof body.screenshot_png_base64 !== "string" || !/^[A-Za-z0-9+/]+={0,2}$/.test(body.screenshot_png_base64)) {
      throw new ReportError("bad_screenshot", "The screenshot must be a base64 PNG.");
    }
    const bytes = Buffer.from(body.screenshot_png_base64, "base64");
    if (bytes.length > MAX_SCREENSHOT_BYTES) throw new ReportError("screenshot_too_large", "The screenshot is too large.");
    if (bytes.length < 8 || !bytes.subarray(0, 8).equals(PNG)) throw new ReportError("bad_screenshot", "The screenshot must be a PNG.");
    screenshot = bytes;
  }
  return { type, text, email, meta, screenshot };
}

/** Base64 in 76-character lines with CRLF, for MIME bodies. */
const b64lines = (buf) => buf.toString("base64").replace(/.{1,76}/g, "$&\r\n");
/** Leaves plain ASCII as is; otherwise encodes as an RFC 2047 UTF-8 word. */
const encodeHeader = (s) => (/^[\x20-\x7e]*$/.test(s) ? s : `=?UTF-8?B?${Buffer.from(s, "utf8").toString("base64")}?=`);

/**
 * Builds a MIME message (RFC 5322) for the report.
 * The report text goes in a base64 text part; the screenshot, if any, as a PNG attachment.
 * @param {object} report Result of parseReport.
 * @param {object} opts to, from, now and id (also the boundary and Message-ID).
 * @returns {string} The full message with CRLF line ends.
 */
export function buildMessage(report, { to, from, now = new Date(), id }) {
  const boundary = `autrade-${id}`;
  const subject = `[AuTrade ${TYPES[report.type]}] ${report.text.split("\n")[0].slice(0, 70)}`;
  const lines = [
    `${TYPES[report.type]}`,
    "",
    report.text,
    "",
    "----",
    `Reply to: ${report.email ?? "(no email given)"}`,
    ...Object.entries(report.meta).map(([k, v]) => `${k}: ${v}`),
    `report id: ${id}`
  ];
  const headers = [
    `From: ${from}`,
    `To: ${to}`,
    ...(report.email ? [`Reply-To: ${report.email}`] : []),
    `Subject: ${encodeHeader(subject)}`,
    `Date: ${now.toUTCString()}`,
    `Message-ID: <${id}@report.autrade.io>`,
    "MIME-Version: 1.0",
    `Content-Type: multipart/mixed; boundary="${boundary}"`
  ];
  const parts = [
    `--${boundary}`,
    "Content-Type: text/plain; charset=utf-8",
    "Content-Transfer-Encoding: base64",
    "",
    b64lines(Buffer.from(lines.join("\n"), "utf8"))
  ];
  if (report.screenshot) {
    parts.push(
      `--${boundary}`,
      'Content-Type: image/png; name="screenshot.png"',
      'Content-Disposition: attachment; filename="screenshot.png"',
      "Content-Transfer-Encoding: base64",
      "",
      b64lines(report.screenshot)
    );
  }
  parts.push(`--${boundary}--`, "");
  return headers.join("\r\n") + "\r\n\r\n" + parts.join("\r\n");
}
