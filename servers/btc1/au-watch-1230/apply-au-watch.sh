#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade btc1 (Dec 30): install the AU node watch.
# It checks the AurumCoin node every 5 minutes (read only) and mails an
# alert, through the report service, when the node stops answering, falls
# behind the network or has no peers, and a second mail when it is OK again.
# It never restarts the node.
# Usage: sudo bash apply-au-watch.sh install | test-mail | status | undo
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-}"
CONF=/etc/autrade-au-watch.json
BIN=/usr/local/sbin/autrade-au-watch
UNITS=/etc/systemd/system

# fail TEXT: prints "STOPPED: TEXT" and ends with exit 1.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "Run with sudo."
case "$MODE" in install|test-mail|status|undo) ;; *) fail "Use: sudo bash apply-au-watch.sh install|test-mail|status|undo" ;; esac
(cd "$HERE" && sha256sum -c --quiet SHA256SUMS.txt) || fail "A file does not match SHA256SUMS.txt. Nothing was changed."

case "$MODE" in
  install)
    [ -f /etc/autrade-btc1/au-rpc.secret ] || fail "/etc/autrade-btc1/au-rpc.secret is missing."
    port="$(sed -n 's/^rpcport=//p' /etc/aurumcoin/aurumcoin.conf | head -1)"
    [ -n "$port" ] || fail "No rpcport in /etc/aurumcoin/aurumcoin.conf."
    echo "==> Tests"
    python3 -I "$HERE/test_au_watch.py" "$HERE/autrade-au-watch"
    install -m 0755 -o root -g root "$HERE/autrade-au-watch" "$BIN"
    if [ ! -f "$CONF" ]; then
      printf '{\n  "rpc_port": %s\n}\n' "$port" > "$CONF"; chmod 0644 "$CONF"
      echo "==> Settings: $CONF (AU RPC port $port; the rest are the defaults in $BIN)"
    else
      echo "==> Settings kept: $CONF"
    fi
    install -m 0644 "$HERE/autrade-au-watch.service" "$HERE/autrade-au-watch.timer" "$UNITS/"
    systemctl daemon-reload
    systemctl enable --now autrade-au-watch.timer >/dev/null
    echo "==> First check now:"
    systemctl start autrade-au-watch.service || true
    journalctl -u autrade-au-watch.service -n 3 --no-pager -o cat
    echo "==> Installed. It checks every 5 minutes."
    ;;
  test-mail)
    [ -x "$BIN" ] || fail "Install first: sudo bash apply-au-watch.sh install"
    python3 -I "$BIN" --test-mail
    echo "==> A mail titled \"AU node watch: test mail\" should arrive in a minute or two."
    ;;
  status)
    systemctl list-timers autrade-au-watch.timer --no-pager | head -3
    journalctl -u autrade-au-watch.service -n 6 --no-pager -o short-iso | grep -v -e 'Starting' -e 'Finished' -e 'Deactivated' || true
    ;;
  undo)
    systemctl disable --now autrade-au-watch.timer >/dev/null 2>&1 || true
    rm -f "$UNITS/autrade-au-watch.service" "$UNITS/autrade-au-watch.timer" "$BIN" "$CONF"
    systemctl daemon-reload
    rm -rf /var/lib/private/autrade-au-watch /var/lib/autrade-au-watch
    echo "==> AU node watch removed. The node itself was not touched."
    ;;
esac
