# AuTrade bug report service

Takes a bug report or a suggestion from the web app's Report a bug window and
forwards it by email to the developers (default `dev@autrade.io`). It holds
no funds, no keys and no user data, and keeps no copy once the mail is sent.

**Status:** tested locally (`npm test`, no dependencies). Not deployed.

## What the app sends

`POST /v1/report` with a JSON body:

| Field | |
|---|---|
| `type` | `bug_report` or `suggestion` |
| `text` | what happened, up to 4000 characters |
| `email` | optional, for an answer; becomes the mail's `Reply-To` |
| `meta` | only `app_version`, `build`, `commit`, `platform`, `browser`, `language`, `screen`, `timestamp`; anything else is dropped |
| `screenshot_png_base64` | optional PNG, up to 2 MB |

The app sends no wallet name, address, balance, key or log. Screens marked
sensitive (the recovery phrase) are never captured.

## What the service does

- Refuses text that looks like a recovery phrase (12 to 24 words) or a
  private key, so it never reaches a mailbox (`looks_secret`).
- Accepts only the allowed origins (`AUTRADE_REPORT_ORIGINS`) and JSON.
- Rate limits, in memory only: 5 reports an hour and 20 a day per client
  (IPv6 counted by /64), 300 a day in all, 4 at a time. Over the limit:
  `429 rate_limited` or `503 busy`.
- Logs nothing about a report or its sender: no IP address, no text. A
  failed send logs only the error code.
- Answers `200 {ok, id}`; errors are `{error, message}` with codes
  `bad_type`, `empty_text`, `text_too_long`, `bad_email`, `bad_screenshot`,
  `screenshot_too_large`, `looks_secret`, `rate_limited`, `busy`,
  `send_failed`.

## Settings

See the top of `src/server.js`. It listens on 127.0.0.1 only, on port 8789
by default (`AUTRADE_REPORT_PORT`; the AU relay uses 8787 and the AU sale
8788, so all three can run on one machine); put a TLS
reverse proxy (Caddy or nginx) in front, at for example
`https://report.autrade.io`, and set `AUTRADE_REPORT_TRUST_PROXY=1` so the
rate limit sees the client rather than the proxy.

The web app is pointed at it at build time:

```sh
flutter build web ... --dart-define=AUTRADE_REPORT_URL=https://report.autrade.io/v1/report
```

Without that setting the app's Report button says reports cannot be sent
from this build yet and gives the email address instead.

## How the mail leaves the server

Two sender modes, chosen with `AUTRADE_REPORT_SENDER`:

- `spool` (default): writes each report as an `.eml` file into
  `AUTRADE_REPORT_SPOOL`. For set-up and tests; nothing is mailed.
- `sendmail`: pipes the message to a sendmail-compatible program. The
  simplest is `msmtp` (`apt install msmtp msmtp-mta`) with an SMTP relay
  account, for example a free transactional mail service, authorised for
  `autrade.io` with SPF and DKIM records in Cloudflare so the mail is not
  marked as spam. Sending straight from the VPS on port 25 is not
  recommended: mail from a VPS address without DKIM is often rejected.

Alternative with no SMTP account: a Cloudflare Email Worker with a
`send_email` binding can send to an address that is already verified in
Email Routing (the one `dev@autrade.io` forwards to). The Worker would take
the same JSON, run the same checks and limits, and send the mail. That needs
no server and no password, but moves this code to Cloudflare.

## Run locally

```sh
npm test
AUTRADE_REPORT_ORIGINS=http://localhost:8080 npm start
```
