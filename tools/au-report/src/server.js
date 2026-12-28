#!/usr/bin/env node
// Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
// AuTrade bug report service. Settings come from the environment:
//   AUTRADE_REPORT_PORT     port on 127.0.0.1 (default 8789; the AU relay uses 8787 and the AU sale 8788); put a TLS
//                           reverse proxy such as Caddy or nginx in front
//   AUTRADE_REPORT_TO       recipient (default dev@autrade.io)
//   AUTRADE_REPORT_FROM     sender header (default reports@autrade.io)
//   AUTRADE_REPORT_ORIGINS  comma-separated allowed origins
//                           (default https://autrade.io)
//   AUTRADE_REPORT_SENDER   "spool" (default) or "sendmail"
//   AUTRADE_REPORT_SPOOL    folder for spool mode (default ./spool)
//   AUTRADE_REPORT_SENDMAIL sendmail program (default /usr/sbin/sendmail)
//   AUTRADE_REPORT_TRUST_PROXY=1 to read X-Forwarded-For from the proxy
import { createServer } from "node:http";
import { createHandler } from "./app.js";
import { spoolSender, sendmailSender } from "./senders.js";

const env = process.env;
const mode = env.AUTRADE_REPORT_SENDER ?? "spool";
const send =
  mode === "sendmail"
    ? sendmailSender(env.AUTRADE_REPORT_SENDMAIL)
    : spoolSender(env.AUTRADE_REPORT_SPOOL ?? "./spool");
const handler = createHandler({
  send,
  to: env.AUTRADE_REPORT_TO ?? "dev@autrade.io",
  from: env.AUTRADE_REPORT_FROM ?? "AuTrade reports <reports@autrade.io>",
  allowedOrigins: (env.AUTRADE_REPORT_ORIGINS ?? "https://autrade.io").split(",").map((s) => s.trim()).filter(Boolean),
  trustProxy: env.AUTRADE_REPORT_TRUST_PROXY === "1"
});
const port = Number(env.AUTRADE_REPORT_PORT ?? 8789);
const server = createServer({ requestTimeout: 30_000, headersTimeout: 10_000 }, handler);
server.listen(port, "127.0.0.1", () => console.log(`report service on 127.0.0.1:${port}, sender ${mode}`));
