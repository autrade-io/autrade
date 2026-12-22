# AuTrade bug report Worker

The service behind the web app's Report a bug window, as a Cloudflare
Worker. It checks a report and emails it to the developers through
Cloudflare's `send_email` binding. It stores nothing: no copy of a report,
no client address, no request logs (`observability` is off). Same rules as
the server version in [`../au-report`](../au-report/).

**Status:** tested locally (`npm test`, no dependencies). Deployed by the
project owner from their own Cloudflare account.

## Rules

- `POST /v1/report`, JSON only, from the allowed origins (`ALLOWED_ORIGINS`).
- Types `bug_report` and `suggestion`; text up to 4000 characters; optional
  email for `Reply-To`; only the listed `meta` keys; optional PNG screenshot
  up to 2 MB.
- Text that looks like a recovery phrase (12 to 24 words) or a private key is
  refused (`looks_secret`) and never mailed.
- Rate limits (Cloudflare rate limiting binding, per location): 3 reports a
  minute per client network (IPv6 by /64) and 30 a minute in all. The client
  address is only the limit's key and is not stored.
- `GET /v1/health` answers `{ok, configured}`.

## Mail

The recipient is `REPORT_TO`, a secret set at deploy time, not in the code.
On the Workers Free plan it must be a verified destination address in Email
Routing: the address `dev@autrade.io` forwards to. The sender is
`REPORT_FROM` (`reports@autrade.io`). The Worker first uses the structured
`env.EMAIL.send()`; if the domain is not set up for Email Sending it falls
back to the Email Routing path with a raw MIME message.

## Deploy

Needs Node.js 22 or newer.

```sh
npx wrangler@4 login
npx wrangler@4 deploy
npx wrangler@4 secret put REPORT_TO
```

The route `report.autrade.io` is a Workers custom domain: Cloudflare creates
its DNS record and certificate. The web app sends to
`https://report.autrade.io/v1/report` by default
(`--dart-define=AUTRADE_REPORT_URL=...` changes it).
