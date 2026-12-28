#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade market maker bot setup for Ubuntu 26.04.
# Usage: sudo bash autrade-bot-setup.sh
# Put next to this script: kdf (engine with the AuTrade fee key), autrade-prices.py,
# autrade-bot, autrade-bot-guard.py, bot.json, guard.json, coins-eth-usdc.json.
# It creates a new bot wallet on this server, installs everything, and does NOT
# start quoting. Quoting starts only with: sudo autrade-bot start
# Safe to run again: it keeps the wallet and your edits to /etc/autrade-bot/bot.json.
set -euo pipefail

NETID=7979
RPCPORT=7784
KDF_SHA256="6a933b7abd403188646b89d45ee7ca3e4b1114b98ac9136ed779194ccb056cf6"
SVC=autrade-bot
ETC=/etc/autrade-bot
DATA=/var/lib/autrade-bot
OPT=/opt/autrade-bot
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# say TEXT: prints a step heading ("==> TEXT") so the person can follow the run.
say()  { printf '\n==> %s\n' "$*"; }
# fail TEXT: prints "STOPPED: TEXT" to stderr and ends the script with exit 1.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "Run with sudo: sudo bash autrade-bot-setup.sh"
. /etc/os-release; [ "${ID:-}" = ubuntu ] || fail "This script is for Ubuntu."
for f in kdf autrade-prices.py autrade-bot autrade-bot-guard.py bot.json guard.json coins-eth-usdc.json; do
  [ -f "$HERE/$f" ] || fail "Missing $f next to this script."
done
GOT="$(sha256sum "$HERE/kdf" | cut -d' ' -f1)"
[ "$GOT" = "$KDF_SHA256" ] || fail "The engine file does not match. Expected $KDF_SHA256, got $GOT."
say "Engine file checked: sha256 $GOT"

ADMIN="${SUDO_USER:-ubuntu}"
AK="$(getent passwd "$ADMIN" | cut -d: -f6)/.ssh/authorized_keys"
grep -Eq '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+|sk-ssh-ed25519@openssh.com) ' "$AK" 2>/dev/null \
  || fail "No SSH key in $AK. Add your key and log in with it first."

# SSH: keys only (same rule as the seed servers; no change if already set)
if [ ! -f /etc/ssh/sshd_config.d/00-autrade.conf ]; then
  say "Turning off password and root login for SSH"
  printf 'PasswordAuthentication no\nKbdInteractiveAuthentication no\nPermitRootLogin no\nPubkeyAuthentication yes\n' \
    > /etc/ssh/sshd_config.d/00-autrade.conf
  sshd -t || fail "SSH settings check failed."
  systemctl reload ssh 2>/dev/null || systemctl restart ssh
fi

say "Installing packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get -y -q install ufw python3 curl ca-certificates iproute2

# Firewall: the bot opens no port. Keep existing rules (a seed server already has its own).
if ! grep -q "Status: active" <<<"$(ufw status)"; then
  say "Firewall: only SSH open"
  ufw default deny incoming >/dev/null; ufw default allow outgoing >/dev/null
  ufw allow 22/tcp comment 'SSH' >/dev/null; ufw --force enable >/dev/null
fi

say "Service user and folders"
id "$SVC" >/dev/null 2>&1 || useradd --system --home-dir "$DATA" --shell /usr/sbin/nologin "$SVC"
install -d -m 0750 -o root -g "$SVC" "$ETC"
install -d -m 0750 -o "$SVC" -g "$SVC" "$DATA" "$DATA/db"
install -d -m 0755 "$OPT/bin"
install -m 0755 "$HERE/kdf" "$OPT/bin/kdf"
install -m 0755 "$HERE/autrade-prices.py" "$OPT/autrade-prices.py"
install -m 0750 -o root -g root "$HERE/autrade-bot" /usr/local/sbin/autrade-bot
install -m 0640 -o root -g "$SVC" "$HERE/coins-eth-usdc.json" "$ETC/coins-eth-usdc.json"
[ -f "$ETC/bot.json" ] || install -m 0640 -o root -g "$SVC" "$HERE/bot.json" "$ETC/bot.json"
install -m 0750 -o root -g root "$HERE/autrade-bot-guard.py" /usr/local/sbin/autrade-bot-guard
[ -f "$ETC/guard.json" ] || install -m 0640 -o root -g "$SVC" "$HERE/guard.json" "$ETC/guard.json"
# bot.json from before Dec 24: add the cost floor (sell at least 2% over the
# average buy price). Keeps every other edit.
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
PY

if [ ! -f "$ETC/kdf.json" ]; then
  say "Creating a new bot wallet (its key stays only on this server)"
  ETC="$ETC" DATA="$DATA" NETID="$NETID" RPCPORT="$RPCPORT" python3 -I - <<'PY'
# Writes /etc/autrade-bot/kdf.json once (O_EXCL: never overwrites a wallet).
# The bot wallet is a new random secp256k1 private key k, 0 < k < N (the
# curve order), given to the engine as passphrase "0x" + 64 hex digits; that
# is single-address mode, so the same address opens in MetaMask from the key.
# The key and the RPC password exist only in this file (mode 0640, root and
# the bot user) and are never printed.
import json, os, re, secrets, string
N = 0xFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFFEBAAEDCE6AF48A03BBFD25E8CD0364141
while True:
    k = int.from_bytes(secrets.token_bytes(32), "big")
    if 0 < k < N: break
def rpc_password():
    """A random 40-character RPC password that meets the engine's rules:
    lower and upper case, a digit, a special character, no character three
    times in a row, and not containing the word "password"."""
    a = string.ascii_letters + string.digits + "-_.~!"
    while True:
        p = "".join(secrets.choice(a) for _ in range(40))
        if (re.search("[a-z]", p) and re.search("[A-Z]", p) and re.search("[0-9]", p)
                and re.search("[^A-Za-z0-9]", p) and not re.search(r"(.)\1\1", p) and "password" not in p.lower()):
            return p
etc = os.environ["ETC"]
coins = json.load(open(etc + "/coins-eth-usdc.json"))
conf = {
    "gui": "autrade-bot",
    "netid": int(os.environ["NETID"]),
    "seednodes": ["seed1.autrade.io", "seed2.autrade.io"],
    "rpcip": "127.0.0.1",
    "rpcport": int(os.environ["RPCPORT"]),
    "rpc_password": rpc_password(),
    "passphrase": "0x" + format(k, "064x"),
    "dbdir": os.environ["DATA"] + "/db",
    "coins": coins,
}
fd = os.open(etc + "/kdf.json", os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o640)
with os.fdopen(fd, "w") as f: json.dump(conf, f, indent=2)
PY
  chown root:"$SVC" "$ETC/kdf.json"; chmod 0640 "$ETC/kdf.json"
else
  say "Keeping the existing bot wallet"
fi

say "Installing services"
HARDEN='NoNewPrivileges=true
ProtectSystem=strict
ProtectHome=true
PrivateTmp=true
PrivateDevices=true
ProtectKernelTunables=true
ProtectKernelModules=true
ProtectControlGroups=true
RestrictSUIDSGID=true
LockPersonality=true
CapabilityBoundingSet='
cat > /etc/systemd/system/autrade-prices.service <<U
[Unit]
Description=AuTrade price feed for the bot (127.0.0.1:8079)
After=network-online.target
Wants=network-online.target
[Service]
User=$SVC
ExecStart=/usr/bin/python3 -I $OPT/autrade-prices.py
Restart=always
RestartSec=10
$HARDEN
[Install]
WantedBy=multi-user.target
U
cat > /etc/systemd/system/autrade-bot-engine.service <<U
[Unit]
Description=AuTrade bot engine (netid $NETID, RPC 127.0.0.1:$RPCPORT)
After=network-online.target autrade-prices.service
Wants=network-online.target
[Service]
User=$SVC
WorkingDirectory=$DATA
Environment=MM_CONF_PATH=$ETC/kdf.json
ExecStart=$OPT/bin/kdf
Restart=always
RestartSec=10
LimitNOFILE=65536
ReadWritePaths=$DATA
$HARDEN
[Install]
WantedBy=multi-user.target
U
cat > /etc/systemd/system/autrade-bot-autostart.service <<U
[Unit]
Description=Start AuTrade bot quoting after boot (only if turned on)
After=autrade-bot-engine.service autrade-prices.service
Requires=autrade-bot-engine.service
[Service]
Type=oneshot
ExecStartPre=/bin/sleep 30
ExecStart=/usr/local/sbin/autrade-bot start
[Install]
WantedBy=multi-user.target
U
# The guard: every 5 minutes it sizes the offers for gas, keeps ETH for gas
# and sends one alert when no offer can be posted (see autrade-bot-guard).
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
systemctl enable --now autrade-bot-guard.timer >/dev/null 2>&1
systemctl enable --now autrade-prices.service autrade-bot-engine.service >/dev/null 2>&1
systemctl restart autrade-prices.service autrade-bot-engine.service

say "Waiting for the engine"
for _ in $(seq 1 30); do
  /usr/local/sbin/autrade-bot status >/dev/null 2>&1 && break; sleep 2
done
sleep 20

echo
echo "================ SEND THIS PART TO CLAUDE ================"
echo "engine sha256:  $(sha256sum "$OPT/bin/kdf" | cut -d' ' -f1)"
echo "engine:         $(systemctl is-active autrade-bot-engine.service)"
echo "price feed:     $(systemctl is-active autrade-prices.service) $(curl -s http://127.0.0.1:8079/status || true)"
echo "seed links:     $(journalctl -u autrade-bot-engine -n 300 --no-pager -o cat | grep -c 'to the relays list' || true) seed connections in the log"
/usr/local/sbin/autrade-bot address || true
echo "quoting:        OFF (starts only with: sudo autrade-bot start)"
echo "=========================================================="
echo "Never send /etc/autrade-bot/kdf.json or the output of 'autrade-bot backup'."
