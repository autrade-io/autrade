#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade seed node setup for Ubuntu 26.04 (a small VPS).
# Usage:  sudo bash autrade-seed-setup.sh seed1     (the first seed)
#         sudo bash autrade-seed-setup.sh seed2     (connects to seed1)
# Put the engine binary "kdf" in the same folder as this script first.
# Safe to run again: it keeps the existing identity and settings.
# It never prints passwords or passphrases.

set -euo pipefail

ROLE="${1:-}"
DOMAIN_BASE="autrade.io"
NETID=7979
P2P_TCP=39692
P2P_WSS=39702
KDF_SHA256="c542d212cb20c0bdf128b9fc1744c2ae02907ae388fc1e2cc3f2661495673085"

SVC_USER="autrade"
ETC_DIR="/etc/autrade"
TLS_DIR="$ETC_DIR/tls"
DATA_DIR="/var/lib/autrade-seed"
BIN_DIR="/opt/autrade/bin"
CONF="$ETC_DIR/seed.json"
UNIT="/etc/systemd/system/autrade-seed.service"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

# say TEXT: prints a step heading ("==> TEXT") so the person can follow the run.
say()  { printf '\n==> %s\n' "$*"; }
# fail TEXT: prints "STOPPED: TEXT" to stderr and ends the script with exit 1.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

# ---------- 0. checks before changing anything ----------
case "$ROLE" in
  seed1|seed2) ;;
  *) fail "Give the role: seed1 or seed2. Example: sudo bash autrade-seed-setup.sh seed1" ;;
esac
HOST="$ROLE.$DOMAIN_BASE"

[ "$(id -u)" -eq 0 ] || fail "Run with sudo: sudo bash autrade-seed-setup.sh $ROLE"
. /etc/os-release
[ "${ID:-}" = "ubuntu" ] || fail "This script is for Ubuntu (found: ${PRETTY_NAME:-unknown})."
say "System: $PRETTY_NAME, role $ROLE ($HOST)"

ADMIN_USER="${SUDO_USER:-ubuntu}"
AUTH_KEYS="$(getent passwd "$ADMIN_USER" | cut -d: -f6)/.ssh/authorized_keys"
if ! grep -Eq '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+|sk-ssh-ed25519@openssh.com) ' "$AUTH_KEYS" 2>/dev/null; then
  fail "No SSH key found in $AUTH_KEYS. Add your public key first (step 3 in the guide), log in with it in a new window, then run this again."
fi
say "SSH key found for user $ADMIN_USER"

[ -f "$SCRIPT_DIR/kdf" ] || fail "The engine file 'kdf' is not next to this script ($SCRIPT_DIR). Copy it with scp first."
GOT_SHA="$(sha256sum "$SCRIPT_DIR/kdf" | cut -d' ' -f1)"
[ "$GOT_SHA" = "$KDF_SHA256" ] || fail "The engine file does not match. Expected $KDF_SHA256, got $GOT_SHA. Copy it again."
say "Engine file checked: sha256 $GOT_SHA"

MYIP="$(ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
[ -n "$MYIP" ] || fail "Could not find this server's IPv4 address."
say "Server IPv4: $MYIP"

# ---------- 1. SSH: keys only, no root login ----------
say "Turning off password and root login for SSH"
cat > /etc/ssh/sshd_config.d/00-autrade.conf <<'SSHD'
# AuTrade: key login only. This file is read first, so it wins over later files.
PasswordAuthentication no
KbdInteractiveAuthentication no
PermitRootLogin no
PubkeyAuthentication yes
SSHD
sshd -t || fail "SSH settings check failed; nothing was restarted."
systemctl reload ssh 2>/dev/null || systemctl restart ssh
passwd -l root >/dev/null 2>&1 || true

# ---------- 2. packages ----------
say "Installing updates, firewall and certificate tool"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get -y -q install ufw certbot ca-certificates openssl python3 iproute2 unattended-upgrades

# ---------- 3. firewall ----------
say "Firewall: only SSH and the two network ports are open"
ufw --force reset >/dev/null
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow 22/tcp comment 'SSH' >/dev/null
ufw allow ${P2P_TCP}/tcp comment 'AuTrade P2P TCP' >/dev/null
ufw allow ${P2P_WSS}/tcp comment 'AuTrade P2P WSS (browsers)' >/dev/null
ufw --force enable >/dev/null

# ---------- 3b. log limits ----------
say "Limiting how long logs with IP addresses are kept"
# Log limits (Dec 25): logs that hold IP addresses are kept at most 30 days
# (system log) or 4 weeks (text logs). See logs-1225/apply-logs.sh.
install -d /etc/systemd/journald.conf.d
JCAP=500M; [ "$(df -BG --output=size / | tail -1 | tr -dc 0-9)" -ge 200 ] && JCAP=2G
cat > /etc/systemd/journald.conf.d/00-autrade.conf <<JRN
# AuTrade: keep the system log at most 30 days, one file per day.
[Journal]
MaxRetentionSec=30day
MaxFileSec=1day
SystemMaxUse=$JCAP
JRN
systemctl restart systemd-journald
python3 -I - /etc/logrotate.d/rsyslog /etc/logrotate.d/ufw /etc/logrotate.d/btmp /etc/logrotate.d/wtmp <<'PY'
# Weekly files with 3 old ones kept (at most 4 weeks); no size rules.
import os, re, sys
for p in sys.argv[1:]:
    if not os.path.isfile(p):
        continue
    t = open(p).read(); o = t
    t = re.sub(r"(?m)^(\s*)(daily|weekly|monthly|yearly)\s*$", r"\1weekly", t)
    t = re.sub(r"(?m)^(\s*)rotate\s+\d+\s*$", r"\1rotate 3", t)
    t = re.sub(r"(?m)^\s*(minsize|maxsize|size)\s+\S+\s*\n", "", t)
    if not re.search(r"(?m)^\s*rotate\s+\d+", t):
        t = t.replace("{", "{\n\trotate 3", 1)
    if not re.search(r"(?m)^\s*(daily|weekly|monthly|yearly)\s*$", t):
        t = t.replace("{", "{\n\tweekly", 1)
    if t != o:
        open(p, "w").write(t)
PY

# ---------- 4. service user and folders ----------
say "Creating service user '$SVC_USER' (no login)"
id "$SVC_USER" >/dev/null 2>&1 || useradd --system --home-dir "$DATA_DIR" --shell /usr/sbin/nologin "$SVC_USER"
install -d -m 0750 -o root -g "$SVC_USER" "$ETC_DIR" "$TLS_DIR"
install -d -m 0750 -o "$SVC_USER" -g "$SVC_USER" "$DATA_DIR" "$DATA_DIR/db"
install -d -m 0755 -o root -g root "$BIN_DIR"
install -m 0755 -o root -g root "$SCRIPT_DIR/kdf" "$BIN_DIR/kdf"
echo "$KDF_SHA256  $BIN_DIR/kdf" > "$BIN_DIR/kdf.sha256"

# ---------- 5. TLS certificate (Let's Encrypt) ----------
say "Checking that $HOST points to this server"
DNS_IP="$(getent ahostsv4 "$HOST" | awk 'NR==1{print $1}')"
[ -n "$DNS_IP" ] || fail "$HOST has no DNS record yet. Add the A record in Cloudflare (DNS only), wait a few minutes, run again."
[ "$DNS_IP" = "$MYIP" ] || fail "$HOST points to $DNS_IP, but this server is $MYIP. Fix the A record in Cloudflare (DNS only, grey cloud), wait a few minutes, run again."

cat > "$ETC_DIR/cert-deploy.sh" <<DEPLOY
#!/usr/bin/env bash
# Copies the Let's Encrypt certificate where the engine can read it, then restarts it.
set -euo pipefail
LIVE="/etc/letsencrypt/live/$HOST"
install -m 0640 -o root -g $SVC_USER "\$LIVE/fullchain.pem" "$TLS_DIR/cert.pem"
openssl pkcs8 -topk8 -nocrypt -in "\$LIVE/privkey.pem" -out "$TLS_DIR/key.pem.tmp"
chown root:$SVC_USER "$TLS_DIR/key.pem.tmp"; chmod 0640 "$TLS_DIR/key.pem.tmp"
mv "$TLS_DIR/key.pem.tmp" "$TLS_DIR/key.pem"
systemctl try-restart autrade-seed.service || true
DEPLOY
chmod 0700 "$ETC_DIR/cert-deploy.sh"

if [ ! -f "/etc/letsencrypt/live/$HOST/fullchain.pem" ]; then
  say "Getting a certificate for $HOST. Let's Encrypt will ask you to agree to its terms: that answer is yours."
  certbot certonly --standalone -d "$HOST" \
    --key-type rsa --rsa-key-size 2048 \
    --register-unsafely-without-email \
    --pre-hook "ufw allow 80/tcp comment 'Lets Encrypt check'" \
    --post-hook "ufw delete allow 80/tcp" \
    --deploy-hook "$ETC_DIR/cert-deploy.sh"
else
  say "Certificate for $HOST already exists"
fi
[ -f "/etc/letsencrypt/live/$HOST/fullchain.pem" ] || fail "No certificate was issued. Nothing else was started."
"$ETC_DIR/cert-deploy.sh"

# ---------- 6. engine settings (secrets stay on this server) ----------
if [ ! -f "$CONF" ]; then
  say "Creating the seed settings and a new identity (kept only on this server)"
  ROLE="$ROLE" MYIP="$MYIP" CONF="$CONF" NETID="$NETID" TLS_DIR="$TLS_DIR" DATA_DIR="$DATA_DIR" DOMAIN_BASE="$DOMAIN_BASE" python3 -I - <<'PY'
# Writes the seed's settings once: netid, seed role, its public IP (so the
# engine never asks outside services for it), the TLS files for WSS, a new
# random passphrase that gives the seed a lasting identity, and no coins.
# Secrets stay in this file on the server (mode 0640) and are never printed.
import json, os, re, secrets, string
def rpc_password():
    """A random 40-character RPC password that meets the engine's rules:
    lower and upper case, a digit, a special character, no character three
    times in a row, and not containing the word "password"."""
    alphabet = string.ascii_letters + string.digits + "-_.~!"
    while True:
        p = "".join(secrets.choice(alphabet) for _ in range(40))
        if (re.search(r"[a-z]", p) and re.search(r"[A-Z]", p) and re.search(r"[0-9]", p)
                and re.search(r"[^A-Za-z0-9]", p) and not re.search(r"(.)\1\1", p)
                and "password" not in p.lower()):
            return p
role = os.environ["ROLE"]
conf = {
    "gui": "autrade-seed",
    "netid": int(os.environ["NETID"]),
    "i_am_seed": True,
    "myipaddr": os.environ["MYIP"],
    "wss_certs": {
        "server_priv_key": os.environ["TLS_DIR"] + "/key.pem",
        "certificate": os.environ["TLS_DIR"] + "/cert.pem",
    },
    "rpcip": "127.0.0.1",
    "rpcport": 7783,
    "rpc_password": rpc_password(),
    "passphrase": secrets.token_hex(32),
    "dbdir": os.environ["DATA_DIR"] + "/db",
    "coins": [],
}
if role == "seed1":
    conf["is_bootstrap_node"] = True
    conf["seednodes"] = []
else:
    conf["seednodes"] = ["seed1." + os.environ["DOMAIN_BASE"]]
path = os.environ["CONF"]
fd = os.open(path, os.O_WRONLY | os.O_CREAT | os.O_EXCL, 0o640)
with os.fdopen(fd, "w") as f:
    json.dump(conf, f, indent=2)
PY
  chown root:"$SVC_USER" "$CONF"; chmod 0640 "$CONF"
else
  say "Keeping the existing settings and identity in $CONF"
  python3 -I - "$CONF" "$MYIP" <<'PY'
import json, sys
path, ip = sys.argv[1], sys.argv[2]
c = json.load(open(path))
if c.get("myipaddr") != ip:
    c["myipaddr"] = ip
    json.dump(c, open(path, "w"), indent=2)
PY
fi

# ---------- 7. service ----------
say "Installing the service (starts on boot, restarts if it stops)"
cat > "$UNIT" <<UNITFILE
[Unit]
Description=AuTrade seed node ($HOST, netid $NETID)
Wants=network-online.target
After=network-online.target

[Service]
User=$SVC_USER
Group=$SVC_USER
WorkingDirectory=$DATA_DIR
Environment=MM_CONF_PATH=$CONF
ExecStart=$BIN_DIR/kdf
Restart=always
RestartSec=10
LimitNOFILE=65536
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
ReadWritePaths=$DATA_DIR
CapabilityBoundingSet=

[Install]
WantedBy=multi-user.target
UNITFILE
systemctl daemon-reload
systemctl enable autrade-seed.service >/dev/null 2>&1
systemctl restart autrade-seed.service

# ---------- 8. check and summary ----------
say "Waiting for the network ports to open"
for _ in $(seq 1 30); do
  LISTEN="$(ss -ltn)"
  if grep -q ":$P2P_TCP " <<<"$LISTEN" && grep -q ":$P2P_WSS " <<<"$LISTEN"; then break; fi
  sleep 2
done

echo
echo "================ SEND THIS PART TO CLAUDE ================"
echo "role:            $ROLE ($HOST)"
echo "server ip:       $MYIP"
echo "dns points to:   $DNS_IP"
echo "system:          $PRETTY_NAME"
echo "engine sha256:   $(sha256sum "$BIN_DIR/kdf" | cut -d' ' -f1)"
echo "service:         $(systemctl is-active autrade-seed.service)"
LISTEN="$(ss -ltn)"
echo "port $P2P_TCP:     $(grep -q ":$P2P_TCP " <<<"$LISTEN" && echo listening || echo NOT listening)"
echo "port $P2P_WSS:     $(grep -q ":$P2P_WSS " <<<"$LISTEN" && echo listening || echo NOT listening)"
echo "rpc 7783:        $(grep -Eq '127\.0\.0\.1:7783 ' <<<"$LISTEN" && echo 'local only' || (grep -q ':7783 ' <<<"$LISTEN" && echo 'OPEN - check' || echo 'not listening'))"
echo "ssh password:    $(sshd -T 2>/dev/null | awk '/^passwordauthentication/{print $2}')"
echo "ssh root login:  $(sshd -T 2>/dev/null | awk '/^permitrootlogin/{print $2}')"
echo "certificate:     $(openssl x509 -in "$TLS_DIR/cert.pem" -noout -subject -enddate 2>/dev/null | tr '\n' ' ')"
echo "firewall:"
ufw status | sed -n '1,20p'
echo "last engine log lines:"
journalctl -u autrade-seed.service -n 25 --no-pager -o cat 2>/dev/null \
  | grep -viE 'passphrase|rpc_password|password' | tail -n 25
echo "=========================================================="
echo "Do not send anything from $CONF: it holds the server's secrets."
