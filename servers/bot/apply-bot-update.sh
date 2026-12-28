#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade bot update for btc1 (Dec 24): new engine (cost floor: never below
# the average buy price plus 2%), bot CLI, and the guard (offer sizes for
# gas, ETH kept for gas, one alert when out of funds).
# Usage: cd ~/bot-update && sudo bash apply-bot-update.sh
# It does NOT start quoting. Quoting starts only with: sudo autrade-bot start
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ETC=/etc/autrade-bot
OPT=/opt/autrade-bot
DATA=/var/lib/autrade-bot
SVC=autrade-bot
BK="/root/bot-backup-$(date -u +%Y%m%d-%H%M)"

# fail TEXT: prints "STOPPED: TEXT" and ends with exit 1.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "Run with sudo: sudo bash apply-bot-update.sh"
[ -f "$ETC/kdf.json" ] || fail "No bot on this server ($ETC/kdf.json is missing)."
(cd "$HERE" && sha256sum -c --quiet SHA256SUMS.txt) || fail "A file does not match SHA256SUMS.txt. Nothing was changed."
echo "==> Files checked"

install -d -m 0700 "$BK"
cp -a "$OPT/bin/kdf" /usr/local/sbin/autrade-bot "$ETC/bot.json" "$BK/"
[ -f /usr/local/sbin/autrade-btc1-status ] && cp -a /usr/local/sbin/autrade-btc1-status "$BK/"
echo "==> Old files saved in $BK"

systemctl stop autrade-bot-engine
install -m 0755 "$HERE/kdf" "$OPT/bin/kdf"
install -m 0750 -o root -g root "$HERE/autrade-bot" /usr/local/sbin/autrade-bot
install -m 0750 -o root -g root "$HERE/autrade-bot-guard.py" /usr/local/sbin/autrade-bot-guard
[ -f "$ETC/guard.json" ] || install -m 0640 -o root -g "$SVC" "$HERE/guard.json" "$ETC/guard.json"
[ -f /usr/local/sbin/autrade-btc1-status ] && install -m 0755 "$HERE/autrade-btc1-status" /usr/local/sbin/autrade-btc1-status

# bot.json: add the cost floor (1.02) to each pair; every other edit stays.
python3 -I - "$ETC/bot.json" <<'PY'
import json, os, sys
p = sys.argv[1]; b = json.load(open(p)); changed = False
for c in b.get("cfg", {}).values():
    if "min_profit_over_cost" not in c:
        c["min_profit_over_cost"] = "1.02"; changed = True
if changed:
    st = os.stat(p)
    with open(p, "w") as f: json.dump(b, f, indent=2); f.write("\n")
    os.chown(p, st.st_uid, st.st_gid); os.chmod(p, st.st_mode & 0o777)
print("==> bot.json:", "cost floor added" if changed else "cost floor already set")
PY

cat > /etc/systemd/system/autrade-bot-guard.service <<U
[Unit]
Description=AuTrade bot guard (offer sizes, gas reserve, out-of-funds alert)
After=autrade-bot-engine.service autrade-prices.service
[Service]
Type=oneshot
ExecStart=/usr/local/sbin/autrade-bot-guard
ReadWritePaths=$DATA
NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
U
cat > /etc/systemd/system/autrade-bot-guard.timer <<U
[Unit]
Description=Run the AuTrade bot guard every 5 minutes
[Timer]
OnBootSec=5min
OnUnitActiveSec=5min
[Install]
WantedBy=timers.target
U
systemctl daemon-reload
systemctl start autrade-bot-engine
systemctl enable --now autrade-bot-guard.timer >/dev/null 2>&1

# Wait for the engine, then run the guard once (quoting is off, so it only
# records "stopped").
for _ in $(seq 1 60); do
  /usr/local/sbin/autrade-bot status >/dev/null 2>&1 && break; sleep 2
done
/usr/local/sbin/autrade-bot-guard >/dev/null 2>&1 || true

echo
echo "================ SEND THIS PART TO CLAUDE ================"
echo "engine sha256: $(sha256sum "$OPT/bin/kdf" | cut -d' ' -f1)"
echo "engine:        $(systemctl is-active autrade-bot-engine)"
echo "guard timer:   $(systemctl is-active autrade-bot-guard.timer)"
echo "cost floor:    $(python3 -I -c 'import json,sys;print(sorted({c.get("min_profit_over_cost") for c in json.load(open(sys.argv[1]))["cfg"].values()}))' "$ETC/bot.json")"
/usr/local/sbin/autrade-bot status 2>/dev/null | grep -E '^(guard|open orders)' -A1 | head -4 || true
echo "quoting:       OFF (starts only with: sudo autrade-bot start)"
echo "=========================================================="
