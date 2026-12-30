#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade btc1 setup for Ubuntu 26.04 (a dedicated server with two disks in RAID1).
#
# Installs, each in its own system user with a locked-down systemd service:
#   - Bitcoin Core (txindex, no wallet, RPC on 127.0.0.1 only)
#   - Fulcrum, our private Bitcoin Electrum server (SSL 50002 and WSS 50004)
#   - nginx with one Let's Encrypt certificate for all names
#   - optional: AurumCoin node (no wallet, txindex, RPC on 127.0.0.1 only),
#     the AU discount relay and the eIquidus AU explorer with MongoDB
#   - optional: the ETH/USDC market maker bot (installed, not quoting)
#
# Usage:  edit btc1-settings.conf, then:  sudo bash autrade-btc1-setup.sh
# Safe to run again: it keeps keys, passwords and chain data.
# It never prints passwords, private keys or passphrases.
# Downloads are checked with the projects' own signatures before use.

set -euo pipefail

BITCOIN_VERSION="32.1"
BITCOIN_MIN_SIGS=3
FULCRUM_VERSION="2.1.4"
# Calin Culianu, Fulcrum's author (key ID 21810A542031C02C, published at
# github.com/Electron-Cash/keys-n-hashes pubkeys/calinkey.txt).
FULCRUM_SIGNER_FPR="D465135F97D0047E18E99DC321810A542031C02C"
NODE_MAJOR="24"
MIN_FREE_GB=1300

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ETC=/etc/autrade-btc1
WORK=/var/tmp/autrade-btc1
ACME_ROOT=/var/www/acme
CERT_NAME=autrade-btc1

# say TEXT: prints a step heading ("==> TEXT") so the person can follow the run.
say()  { printf '\n==> %s\n' "$*"; }
# note TEXT: prints an indented detail line under the current step.
note() { printf '    %s\n' "$*"; }
# fail TEXT: prints "STOPPED: TEXT" to stderr and ends the script with exit 1.
#   Every check calls this before changing anything it cannot undo.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }
# gen_pw: prints a new random 40-character password (letters and digits, from
#   Python's secrets module). Used for RPC and database passwords that stay
#   on this server; callers never print it.
gen_pw() { python3 -I -c 'import secrets,string;a=string.ascii_letters+string.digits;print("".join(secrets.choice(a) for _ in range(40)))'; }
# as_user USER COMMAND...: runs COMMAND as the service user USER, with that
#   user's own HOME, so tools like git and npm do not touch /root.
as_user() { local u="$1"; shift; runuser -u "$u" -- env HOME="$(getent passwd "$u" | cut -d: -f6)" "$@"; }

# ---------- 0. checks before changing anything ----------
[ "$(id -u)" -eq 0 ] || fail "Run with sudo: sudo bash autrade-btc1-setup.sh"
. /etc/os-release
[ "${ID:-}" = "ubuntu" ] || fail "This script is for Ubuntu (found: ${PRETTY_NAME:-unknown})."
CODENAME="${VERSION_CODENAME:-}"
[ "$(uname -m)" = "x86_64" ] || fail "This script is for x86_64 servers."
say "System: $PRETTY_NAME"

[ -f "$HERE/btc1-settings.conf" ] || fail "btc1-settings.conf is not next to this script."
# shellcheck disable=SC1091
. "$HERE/btc1-settings.conf"
: "${ELECTRUM_HOST:?}" "${AU_RPC_PORT:=21080}" "${AU_P2P_PORT:=11080}" "${AU_PUBLIC_P2P:=0}" "${INSTALL_BOT:=1}"
[ -n "${AU_BINARY:-}" ] && [ -z "${AU_SOURCE:-}" ] && AU_SOURCE="file"
AU_SOURCE="${AU_SOURCE:-none}"
: "${AU_DOWNLOAD_BASE:=https://www.aurumcoin-au.com/dl}"
AU_DOWNLOAD_BASE="${AU_DOWNLOAD_BASE%/}"
case "$AU_DOWNLOAD_BASE" in https://*) ;; *) fail "AU_DOWNLOAD_BASE must start with https://" ;; esac
: "${AU_VERSION:=32.1.0}" "${AU_TAG_COMMIT:=3d5bf164b87ec2ed6a7b35fbd4c4459a7a229306}" "${AU_RELEASE_FPR:=8BC8253358BD3BB646757A84B051CC2E2F859675}"
AU_RELEASE_FPR="${AU_RELEASE_FPR// /}"; AU_RELEASE_FPR="${AU_RELEASE_FPR^^}"
case "$AU_SOURCE" in
  release|build|file) AU_ENABLED=1 ;;
  none) AU_ENABLED=0 ;;
  *) fail "AU_SOURCE must be release, build, file or none (found: $AU_SOURCE)." ;;
esac

ADMIN_USER="${SUDO_USER:-ubuntu}"
AUTH_KEYS="$(getent passwd "$ADMIN_USER" | cut -d: -f6)/.ssh/authorized_keys"
grep -Eq '^(ssh-ed25519|ssh-rsa|ecdsa-sha2-[a-z0-9-]+|sk-ssh-ed25519@openssh.com) ' "$AUTH_KEYS" 2>/dev/null \
  || fail "No SSH key found in $AUTH_KEYS. Log in with your autrade_btc1 key first, then run this again."
say "SSH key found for user $ADMIN_USER"

MYIP="$(ip -4 -o route get 1.1.1.1 2>/dev/null | sed -n 's/.* src \([0-9.]*\).*/\1/p')"
[ -n "$MYIP" ] || fail "Could not find this server's IPv4 address."
say "Server IPv4: $MYIP"

HOSTS=("$ELECTRUM_HOST")
[ -n "${BTC1_HOST:-}" ] && HOSTS+=("$BTC1_HOST")
if [ "$AU_ENABLED" = 1 ]; then
  [ -n "${EXPLORER_HOST:-}" ] && [ -n "${RELAY_HOST:-}" ] || fail "Set EXPLORER_HOST and RELAY_HOST in btc1-settings.conf."
  HOSTS+=("$EXPLORER_HOST" "$RELAY_HOST")
fi
# public_a NAME
#   Asks public DNS (DNS over HTTPS: Cloudflare, then Google) for the A
#   records of NAME, so /etc/hosts and local caches do not count. Let's
#   Encrypt and the app see only public DNS.
#   Output: one IPv4 address per line (none if NAME has no A record).
#   Returns 1 if neither DNS service could be reached.
public_a() {
  local h="$1" url out
  for url in "https://cloudflare-dns.com/dns-query?name=$h&type=A" "https://dns.google/resolve?name=$h&type=A"; do
    out="$(curl -fsS --max-time 10 -H 'accept: application/dns-json' "$url" 2>/dev/null)" || continue
    printf '%s' "$out" | python3 -I -c 'import json,sys
d=json.load(sys.stdin)
for a in d.get("Answer",[]):
    if a.get("type")==1: print(a["data"])' && return 0
  done
  return 1
}
for h in "${HOSTS[@]}"; do
  ips="$(public_a "$h")" || fail "Could not ask public DNS about $h (no internet?). Try again in a minute."
  [ -n "$ips" ] || fail "$h has no public DNS record yet. Add an A record in Cloudflare (DNS only, grey cloud), wait a few minutes, run again."
  while read -r ip_of; do
    [ "$ip_of" = "$MYIP" ] || fail "In public DNS $h points to $ip_of, but this server is $MYIP. Fix the A record (DNS only, grey cloud), wait a few minutes, run again."
  done <<<"$ips"
done
say "DNS checked: ${HOSTS[*]} -> $MYIP"

if [ "$AU_SOURCE" = file ]; then
  [ -f "${AU_BINARY:-}" ] || fail "AU_BINARY ($AU_BINARY) does not exist. Copy the AurumCoin daemon to this server first."
  [ -n "${AU_BINARY_SHA256:-}" ] || fail "Set AU_BINARY_SHA256 in btc1-settings.conf to the sha256 from the place you got the AurumCoin daemon."
  got="$(sha256sum "$AU_BINARY" | cut -d' ' -f1)"
  [ "$got" = "${AU_BINARY_SHA256,,}" ] || fail "The AurumCoin daemon does not match. Expected $AU_BINARY_SHA256, got $got."
  say "AurumCoin daemon checked: sha256 $got"
fi
if [ "$AU_ENABLED" = 1 ]; then
  [ -f "$HERE/au-relay.tar.gz" ] || fail "au-relay.tar.gz is not next to this script."
  [ -f "$HERE/explorer-img/logo.png" ] || fail "The explorer-img folder is not next to this script."
  [ -f "$HERE/explorer-update/custom.js" ] || fail "The explorer-update folder is not next to this script."
  [ -f "$HERE/explorer-update-1225/explorer-1225.patch" ] || fail "The explorer-update-1225 folder is not next to this script."
  [ -f "$HERE/explorer-api-1225/explorer-api-settings.js" ] || fail "The explorer-api-1225 folder is not next to this script."
  note "AurumCoin node $AU_VERSION from: $AU_SOURCE"
else
  note "AU_SOURCE is none: the AurumCoin node, relay and explorer are skipped this time."
fi
if [ "$INSTALL_BOT" = 1 ]; then
  [ -f "$HERE/bot/autrade-bot-setup.sh" ] || fail "The bot folder is not next to this script."
fi

mem_gb=$(( $(awk '/MemTotal/{print $2}' /proc/meminfo) / 1024 / 1024 ))
[ "$mem_gb" -ge 15 ] || fail "This server has ${mem_gb}GB of memory; btc1 needs at least 16GB."
install -d /var/lib
free_gb=$(( $(df --output=avail -k /var/lib | tail -1) / 1024 / 1024 ))
[ "$free_gb" -ge "$MIN_FREE_GB" ] || fail "Only ${free_gb}GB free under /var/lib; Bitcoin needs about ${MIN_FREE_GB}GB. Reinstall with one '/' partition on the RAID that takes all the space (see the guide)."
say "Memory ${mem_gb}GB, free disk under /var/lib ${free_gb}GB"
if [ -r /proc/mdstat ] && grep -q '^md' /proc/mdstat; then
  note "Software RAID: $(grep -c '^md' /proc/mdstat) array(s). $(grep -o '\[[U_]*\]' /proc/mdstat | tr '\n' ' ')"
else
  note "No software RAID found. That works, but one failed disk would stop the server."
fi

# ---------- 1. SSH: keys only, no root login ----------
say "SSH: key login only, no root login"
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
say "Installing updates and packages"
export DEBIAN_FRONTEND=noninteractive
apt-get update -q
apt-get -y -q -o Dpkg::Options::=--force-confdef -o Dpkg::Options::=--force-confold upgrade
apt-get -y -q install ufw nginx certbot gnupg git curl ca-certificates openssl python3 \
  iproute2 xz-utils unattended-upgrades jq nftables
if [ -f /var/run/reboot-required ]; then
  fail "Updates need a restart first. Run: sudo reboot   Then log in again and run this script again (nothing is lost)."
fi

# ---------- 3. firewall ----------
say "Firewall: SSH, web (80/443) and Electrum (50002/50004) only"
ufw --force reset >/dev/null
ufw default deny incoming >/dev/null
ufw default allow outgoing >/dev/null
ufw allow 22/tcp comment 'SSH' >/dev/null
ufw allow 80/tcp comment 'HTTP: certificate checks and redirect' >/dev/null
ufw allow 443/tcp comment 'HTTPS: explorer and relay' >/dev/null
ufw allow 50002/tcp comment 'Electrum SSL (Fulcrum)' >/dev/null
ufw allow 50004/tcp comment 'Electrum WSS for browsers (Fulcrum)' >/dev/null
if [ "$AU_ENABLED" = 1 ] && [ "$AU_PUBLIC_P2P" = 1 ]; then
  ufw allow "${AU_P2P_PORT}/tcp" comment 'AurumCoin P2P' >/dev/null
fi
ufw --force enable >/dev/null

# ---------- 4. users and folders ----------
say "Service users"
# mkuser USER HOME: creates a system user with no login shell (if missing)
#   and its home folder, mode 0750, owned by that user.
mkuser() { id "$1" >/dev/null 2>&1 || useradd --system --home-dir "$2" --shell /usr/sbin/nologin "$1"; install -d -m 0750 -o "$1" -g "$1" "$2"; }
mkuser bitcoin /var/lib/bitcoind
mkuser fulcrum /var/lib/fulcrum
install -d -m 0755 "$ETC" "$WORK" "$ACME_ROOT"
if [ "$AU_ENABLED" = 1 ]; then
  mkuser aurumcoin /var/lib/aurumcoin
  mkuser au-relay /var/lib/au-relay
  mkuser explorer /var/lib/explorer
fi

# ---------- 5. Bitcoin Core: download and check signatures ----------
BTC_DIR="/opt/bitcoin-$BITCOIN_VERSION"
if [ ! -x "$BTC_DIR/bin/bitcoind" ]; then
  say "Downloading Bitcoin Core $BITCOIN_VERSION and checking it"
  d="$WORK/bitcoin"; rm -rf "${d:?}"; mkdir -p "$d"; cd "$d"
  base="https://bitcoincore.org/bin/bitcoin-core-$BITCOIN_VERSION"
  tarball="bitcoin-$BITCOIN_VERSION-x86_64-linux-gnu.tar.gz"
  curl -fsSLO "$base/$tarball"; curl -fsSLO "$base/SHA256SUMS"; curl -fsSLO "$base/SHA256SUMS.asc"
  git clone -q --depth 1 https://github.com/bitcoin-core/guix.sigs guix.sigs
  export GNUPGHOME="$d/gnupg"; install -d -m 0700 "$GNUPGHOME"
  gpg -q --import guix.sigs/builder-keys/*.gpg 2>/dev/null || true
  sigs="$({ gpg --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null || true; } | awk '/^\[GNUPG:\] VALIDSIG/{print $NF}' | sort -u | wc -l)"
  unset GNUPGHOME
  [ "$sigs" -ge "$BITCOIN_MIN_SIGS" ] || fail "Bitcoin Core: only $sigs good builder signatures (need $BITCOIN_MIN_SIGS). Nothing was installed."
  grep -q "^$tarball: OK$" <<<"$(sha256sum --ignore-missing -c SHA256SUMS 2>/dev/null)" || fail "Bitcoin Core download does not match SHA256SUMS. Nothing was installed."
  note "Bitcoin Core checked: $sigs builder signatures, sha256 OK"
  tar -xzf "$tarball"
  install -d "$BTC_DIR"; cp -a "bitcoin-$BITCOIN_VERSION/." "$BTC_DIR/"
  chown -R root:root "$BTC_DIR"
  cd /; rm -rf "${d:?}"
fi
ln -sfn "$BTC_DIR" /opt/bitcoin

# ---------- 6. Bitcoin Core settings and service ----------
install -d -m 0750 -o root -g bitcoin /etc/bitcoin
if [ ! -f /etc/bitcoin/bitcoin.conf ]; then
  say "Bitcoin Core settings (RPC password made here, kept only on this server)"
  FULCRUM_RPC_PW="$(gen_pw)"
  RPCAUTH="$(PW="$FULCRUM_RPC_PW" python3 -I -c 'import hmac,hashlib,os,secrets;s=secrets.token_hex(16);print("fulcrum:"+s+"$"+hmac.new(s.encode(),os.environ["PW"].encode(),hashlib.sha256).hexdigest())')"
  umask 027
  cat > /etc/bitcoin/bitcoin.conf <<CONF
# AuTrade btc1. Full node with a transaction index for Fulcrum. No wallet.
server=1
txindex=1
disablewallet=1
# Connects out only; no inbound Bitcoin peers (port 8333 stays closed).
listen=0
maxconnections=40
rpcbind=127.0.0.1
rpcallowip=127.0.0.1
rpcport=8332
rpcauth=$RPCAUTH
rpcworkqueue=256
rpcthreads=8
zmqpubhashblock=tcp://127.0.0.1:8433
dbcache=6000
CONF
  umask 022
  chown root:bitcoin /etc/bitcoin/bitcoin.conf; chmod 0640 /etc/bitcoin/bitcoin.conf
  install -d -m 0750 -o root -g fulcrum /etc/fulcrum
  printf 'FULCRUM_RPC_PW=%s\n' "$FULCRUM_RPC_PW" > /etc/fulcrum/rpc.secret; chmod 0600 /etc/fulcrum/rpc.secret
  unset FULCRUM_RPC_PW
fi

cat > /etc/systemd/system/bitcoind.service <<'UNIT'
[Unit]
Description=Bitcoin Core (AuTrade btc1)
After=network-online.target
Wants=network-online.target

[Service]
User=bitcoin
Group=bitcoin
ExecStart=/opt/bitcoin/bin/bitcoind -conf=/etc/bitcoin/bitcoin.conf -datadir=/var/lib/bitcoind -printtoconsole=0
Restart=on-failure
RestartSec=30
TimeoutStopSec=600
LimitNOFILE=65536
UMask=0027
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/lib/bitcoind
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK
RestrictSUIDSGID=yes
LockPersonality=yes
MemoryDenyWriteExecute=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT

# ---------- 7. Fulcrum: download and check signature ----------
FUL_DIR="/opt/fulcrum-$FULCRUM_VERSION"
if [ ! -x "$FUL_DIR/Fulcrum" ]; then
  say "Downloading Fulcrum $FULCRUM_VERSION and checking it"
  d="$WORK/fulcrum"; rm -rf "${d:?}"; mkdir -p "$d"; cd "$d"
  base="https://github.com/cculianu/Fulcrum/releases/download/v$FULCRUM_VERSION"
  tarball="Fulcrum-$FULCRUM_VERSION-x86_64-linux.tar.gz"
  sums="Fulcrum-$FULCRUM_VERSION-shasums.txt"
  curl -fsSLO "$base/$tarball"; curl -fsSLO "$base/$sums"; curl -fsSLO "$base/$sums.asc"
  curl -fsSL -o calinkey.txt https://raw.githubusercontent.com/Electron-Cash/keys-n-hashes/master/pubkeys/calinkey.txt
  export GNUPGHOME="$d/gnupg"; install -d -m 0700 "$GNUPGHOME"
  gpg -q --import calinkey.txt 2>/dev/null || true
  signer="$({ gpg --status-fd 1 --verify "$sums.asc" "$sums" 2>/dev/null || true; } | awk '/^\[GNUPG:\] VALIDSIG/{print $NF; exit}')"
  unset GNUPGHOME
  [ "$signer" = "$FULCRUM_SIGNER_FPR" ] || fail "Fulcrum: signature not from the expected key (got '${signer:-none}'). Send me this line. Nothing was installed."
  grep -E "^[0-9a-f]{64} [ *]$tarball\$" "$sums" | sed 's/ \*/  /' | sha256sum -c --status || fail "Fulcrum download does not match its signed hashes. Nothing was installed."
  note "Fulcrum checked: signed by its author, sha256 OK"
  tar -xzf "$tarball"
  install -d "$FUL_DIR"; cp -a "Fulcrum-$FULCRUM_VERSION-x86_64-linux/." "$FUL_DIR/"
  chown -R root:root "$FUL_DIR"
  cd /; rm -rf "${d:?}"
fi
ln -sfn "$FUL_DIR" /opt/fulcrum
[ -x /opt/fulcrum/Fulcrum ] || fail "Fulcrum binary not found after unpacking."

# ---------- 8. nginx (port 80 first) and one certificate for all names ----------
say "nginx and the Let's Encrypt certificate"
rm -f /etc/nginx/sites-enabled/default
# Hide the nginx version. Ubuntu's nginx.conf may already set server_tokens;
# a second line would fail, so change that line, or add one only if it is missing.
if grep -Eq '^[[:space:]]*server_tokens[[:space:]]' /etc/nginx/nginx.conf; then
  sed -i -E 's/^([[:space:]]*)server_tokens[[:space:]].*/\1server_tokens off;/' /etc/nginx/nginx.conf
  NGX_TOKENS=""
else
  NGX_TOKENS="server_tokens off;"
fi
cat > /etc/nginx/conf.d/00-autrade.conf <<NGX
$NGX_TOKENS
limit_req_zone \$binary_remote_addr zone=autrade_relay:10m rate=5r/s;
limit_req_zone \$binary_remote_addr zone=autrade_explorer:10m rate=10r/s;
NGX
cat > /etc/nginx/conf.d/02-autrade-limit-log.conf <<'NGX'
# AuTrade: requests blocked for going too fast are not written to the error
# log (they would carry the visitor's IP and the requested address).
limit_req_log_level warn;
NGX
cat > /etc/nginx/conf.d/01-autrade-explorer-api.conf <<'NGX'
# AuTrade explorer API limits per IP: /api/ goes to the AU node, /ext/ to the
# explorer database. The explorer's own pages use /ext/ a few times a minute.
limit_req_zone $binary_remote_addr zone=autrade_explorer_api:10m rate=1r/s;
limit_req_zone $binary_remote_addr zone=autrade_explorer_ext:10m rate=3r/s;
NGX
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
# No nginx access log (Dec 25): it would record visitors' IPs and the
# addresses they look up. The error log stays (14 days).
if grep -Eq '^[[:space:]]*access_log[[:space:]]' /etc/nginx/nginx.conf; then
  sed -i -E 's/^([[:space:]]*)access_log[[:space:]][^;]*;/\1access_log off;/' /etc/nginx/nginx.conf
else
  echo "access_log off;" > /etc/nginx/conf.d/00-autrade-access-log.conf
fi
cat > /etc/nginx/sites-available/autrade-http <<NGX
server {
  listen 80 default_server;
  listen [::]:80 default_server;
  server_name _;
  location ^~ /.well-known/acme-challenge/ { root $ACME_ROOT; }
  location / { return 301 https://\$host\$request_uri; }
}
NGX
ln -sfn /etc/nginx/sites-available/autrade-http /etc/nginx/sites-enabled/autrade-http
nginx -t -q 2>/dev/null || { nginx -t; fail "nginx settings check failed (the lines above say why)."; }
systemctl enable --now nginx >/dev/null; systemctl reload nginx

cat > "$ETC/cert-deploy.sh" <<DEPLOY
#!/usr/bin/env bash
# Copies the certificate where Fulcrum can read it, then restarts Fulcrum and reloads nginx.
set -euo pipefail
LIVE="/etc/letsencrypt/live/$CERT_NAME"
install -d -m 0750 -o root -g fulcrum /etc/fulcrum/tls
install -m 0640 -o root -g fulcrum "\$LIVE/fullchain.pem" /etc/fulcrum/tls/fullchain.pem
install -m 0640 -o root -g fulcrum "\$LIVE/privkey.pem" /etc/fulcrum/tls/privkey.pem
# Fulcrum may not be installed yet on the first run.
if systemctl cat fulcrum.service >/dev/null 2>&1; then systemctl try-restart fulcrum.service || true; fi
systemctl reload nginx || true
DEPLOY
chmod 0700 "$ETC/cert-deploy.sh"

DOMAIN_ARGS=(); for h in "${HOSTS[@]}"; do DOMAIN_ARGS+=(-d "$h"); done
have_all=1
if [ -f "/etc/letsencrypt/live/$CERT_NAME/cert.pem" ]; then
  for h in "${HOSTS[@]}"; do
    grep -q "DNS:$h\b" <<<"$(openssl x509 -in "/etc/letsencrypt/live/$CERT_NAME/cert.pem" -noout -ext subjectAltName 2>/dev/null)" || have_all=0
  done
else
  have_all=0
fi
if [ "$have_all" = 0 ]; then
  say "Getting a certificate for: ${HOSTS[*]}. Let's Encrypt will ask you to agree to its terms: that answer is yours."
  certbot certonly --webroot -w "$ACME_ROOT" --cert-name "$CERT_NAME" "${DOMAIN_ARGS[@]}" \
    --key-type rsa --rsa-key-size 2048 --register-unsafely-without-email \
    --deploy-hook "$ETC/cert-deploy.sh"
else
  say "Certificate already covers ${HOSTS[*]}"
fi
[ -f "/etc/letsencrypt/live/$CERT_NAME/fullchain.pem" ] || fail "No certificate was issued."
id fulcrum >/dev/null
"$ETC/cert-deploy.sh"

# ---------- 9. Fulcrum settings and service ----------
if [ ! -f /etc/fulcrum/fulcrum.conf ]; then
  say "Fulcrum settings (private server: no peering, not announced)"
  # shellcheck disable=SC1091
  . /etc/fulcrum/rpc.secret
  umask 027
  cat > /etc/fulcrum/fulcrum.conf <<CONF
# AuTrade btc1: private Electrum server for the AuTrade app. Not announced.
datadir = /var/lib/fulcrum/db
bitcoind = 127.0.0.1:8332
rpcuser = fulcrum
rpcpassword = $FULCRUM_RPC_PW
# Local only, for the bot on this server:
tcp = 127.0.0.1:50001
# Public, for the app:
ssl = 0.0.0.0:50002
wss = 0.0.0.0:50004
cert = /etc/fulcrum/tls/fullchain.pem
key = /etc/fulcrum/tls/privkey.pem
hostname = $ELECTRUM_HOST
peering = false
announce = false
anon_logs = true
tls_disallow_deprecated = true
db_mem = 4096
max_clients_per_ip = 12
CONF
  umask 022
  chown root:fulcrum /etc/fulcrum/fulcrum.conf; chmod 0640 /etc/fulcrum/fulcrum.conf
  unset FULCRUM_RPC_PW
fi
install -d -m 0750 -o fulcrum -g fulcrum /var/lib/fulcrum/db

cat > /etc/systemd/system/fulcrum.service <<'UNIT'
[Unit]
Description=Fulcrum Electrum server (AuTrade btc1)
After=bitcoind.service network-online.target
Wants=bitcoind.service

[Service]
User=fulcrum
Group=fulcrum
ExecStart=/opt/fulcrum/Fulcrum /etc/fulcrum/fulcrum.conf
Restart=on-failure
RestartSec=60
TimeoutStopSec=900
LimitNOFILE=65536
UMask=0027
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/lib/fulcrum
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable bitcoind.service fulcrum.service >/dev/null
systemctl restart bitcoind.service
# "Started" is not enough: wait until Bitcoin Core answers RPC.
btc_ok=0
for _ in $(seq 1 60); do
  if runuser -u bitcoin -- /opt/bitcoin/bin/bitcoin-cli -conf=/etc/bitcoin/bitcoin.conf -datadir=/var/lib/bitcoind -rpcwait -rpcwaittimeout=5 getblockcount >/dev/null 2>&1; then btc_ok=1; break; fi
  systemctl is-failed --quiet bitcoind.service && break
  sleep 5
done
if [ "$btc_ok" != 1 ]; then
  journalctl -u bitcoind -n 15 --no-pager -o cat || true
  fail "Bitcoin Core did not start answering. Send me the lines above."
fi
note "Bitcoin Core answers RPC"
systemctl restart fulcrum.service
say "Bitcoin Core and Fulcrum started. The first sync takes several days on these disks."

# ---------- 10. Node.js (official build, signature checked) ----------
# install_node
#   Installs the latest official Node.js NODE_MAJOR build into /opt/node, for
#   the relay and the explorer. SHASUMS256.txt is checked against its detached
#   signature (.sig) with the Node.js release team's keyring, then the tarball
#   against SHASUMS256.txt. Stops the script if either check fails.
#   Skips the download if /opt/node already works and has node:sqlite.
install_node() {
  if [ -x /opt/node/bin/node ] && /opt/node/bin/node -e 'require("node:sqlite")' 2>/dev/null; then return; fi
  say "Downloading Node.js $NODE_MAJOR (official build) and checking it"
  local d="$WORK/node"; rm -rf "${d:?}"; mkdir -p "$d"; cd "$d"
  local base="https://nodejs.org/dist/latest-v$NODE_MAJOR.x"
  curl -fsSLO "$base/SHASUMS256.txt"; curl -fsSLO "$base/SHASUMS256.txt.sig"
  curl -fsSL -o nodejs-keyring.kbx https://github.com/nodejs/release-keys/raw/HEAD/gpg-only-active-keys/pubring.kbx
  gpgv --keyring="$d/nodejs-keyring.kbx" SHASUMS256.txt.sig SHASUMS256.txt >/dev/null 2>&1 \
    || fail "Node.js: the release signature did not verify. Nothing was installed."
  local f; f="$(awk '/node-v[0-9.]+-linux-x64\.tar\.xz$/{print $2; exit}' SHASUMS256.txt)"
  [ -n "$f" ] || fail "Node.js: no Linux x64 build listed."
  curl -fsSLO "$base/$f"
  grep "  $f\$" SHASUMS256.txt | sha256sum -c --status || fail "Node.js download does not match. Nothing was installed."
  local v="${f%.tar.xz}"
  tar -xJf "$f"; rm -rf "/opt/${v:?}"; cp -a "$v" "/opt/$v"; chown -R root:root "/opt/$v"
  ln -sfn "/opt/$v" /opt/node
  cd /; rm -rf "${d:?}"
  /opt/node/bin/node -e 'require("node:sqlite")' 2>/dev/null || fail "Node.js has no node:sqlite."
  note "Node.js $(/opt/node/bin/node --version) checked and installed in /opt/node"
}

# ---------- 11. market maker bot ----------
if [ "$INSTALL_BOT" = 1 ]; then
  say "Market maker bot (installed, not quoting)"
  bash "$HERE/bot/autrade-bot-setup.sh"
fi

# ---------- 12. status command ----------
cat > /usr/local/sbin/autrade-btc1-status <<'STATUS'
#!/usr/bin/env bash
# Shows how far btc1 is. Prints no passwords.
set -u
echo "== Bitcoin Core"
runuser -u bitcoin -- /opt/bitcoin/bin/bitcoin-cli -conf=/etc/bitcoin/bitcoin.conf -datadir=/var/lib/bitcoind getblockchaininfo 2>/dev/null \
  | python3 -I -c 'import json,sys;d=json.load(sys.stdin);print("  blocks %s of %s, %.2f%% verified" % (d["blocks"],d["headers"],100*d["verificationprogress"]))' \
  || echo "  not answering yet ($(systemctl is-active bitcoind))"
echo "== Fulcrum: $(systemctl is-active fulcrum)"
journalctl -u fulcrum -n 2 --no-pager -o cat 2>/dev/null | sed 's/^/  /'
if systemctl list-unit-files aurumcoind.service >/dev/null 2>&1; then
  echo "== AurumCoin node: $(systemctl is-active aurumcoind)"
  . /etc/autrade-btc1/au-rpc.secret 2>/dev/null
  port="$(sed -n 's/^rpcport=//p' /etc/aurumcoin/aurumcoin.conf)"
  curl -s --max-time 5 -u "autrade:${AU_RPC_PW:-}" -H 'content-type: text/plain' \
    --data '{"jsonrpc":"1.0","id":"s","method":"getblockcount","params":[]}' "http://127.0.0.1:$port/" \
    | python3 -I -c 'import json,sys;print("  blocks", json.load(sys.stdin)["result"])' 2>/dev/null || echo "  not answering yet"
  unset AU_RPC_PW
  echo "== AU relay: $(systemctl is-active au-relay) $(curl -s --max-time 5 http://127.0.0.1:8787/health)"
  # The relay's secret files: signing key, and the key that hashes AU addresses
  # in its daily-limit database. Both must stay mode 600, owned by au-relay.
  for f in /etc/au-relay/relay-key.json /var/lib/au-relay/autrade-relay.db.hashkey; do
    if [ -f "$f" ]; then echo "  $(stat -c '%a %U' "$f") $f"; else echo "  missing: $f"; fi
  done
  echo "== Explorer: $(systemctl is-active autrade-explorer), last sync ended $(systemctl show -p InactiveEnterTimestamp --value autrade-explorer-sync.service)"
fi
if systemctl list-unit-files autrade-bot-engine.service >/dev/null 2>&1; then
  echo "== Bot engine: $(systemctl is-active autrade-bot-engine)  (quoting starts only with: sudo autrade-bot start)"
  # The guard's last check: quoting, one side, paused for gas, or OUT OF FUNDS.
  python3 -I -c 'import json,sys;s=json.load(open(sys.argv[1]));print("  guard:", s.get("summary","?"), "(checked", s.get("checked","?") + ")")' \
    /var/lib/autrade-bot/guard-state.json 2>/dev/null || echo "  guard: not run yet"
fi
echo "== Disk"; df -h /var/lib | tail -1 | sed 's/^/  /'
[ -r /proc/mdstat ] && grep -o '\[[U_]*\]' /proc/mdstat | sed 's/^/  RAID disks: /'
echo "== Certificate ends: $(openssl x509 -enddate -noout -in /etc/letsencrypt/live/autrade-btc1/cert.pem 2>/dev/null | cut -d= -f2)"
STATUS
chmod 0755 /usr/local/sbin/autrade-btc1-status
# The encrypted backup tool (see INSTRUCTIONS-backup.md).
[ -f "$HERE/autrade-btc1-backup" ] && install -m 0750 -o root -g root "$HERE/autrade-btc1-backup" /usr/local/sbin/autrade-btc1-backup

# AurumCoin AU v32 (Bitcoin Core v32.1 based). The official source is
# github.com/aurumcoin-au/Aurumcoin-AU; releases are signed with the release key
# AU_RELEASE_FPR, which is also the key that signs the git tag.
# au_import_release_key DIR
#   Downloads the AurumCoin release key from AU_DOWNLOAD_BASE into DIR and
#   imports it into the current GNUPGHOME. Stops the script unless the key's
#   fingerprint is exactly AU_RELEASE_FPR, so a swapped key on the website
#   is refused.
au_import_release_key() {
  curl -fsSL -o "$1/au-key.asc" "$AU_DOWNLOAD_BASE/aurumcoin-release-signing-key.asc"
  gpg -q --import "$1/au-key.asc" 2>/dev/null || true
  grep -qx "$AU_RELEASE_FPR" <<<"$(gpg --with-colons --fingerprint 2>/dev/null | awk -F: '/^fpr:/{print $10}')" \
    || fail "AurumCoin: the release key from the website is not $AU_RELEASE_FPR. Nothing was installed."
}
# get_au_daemon
#   Puts aurumcoind (and aurumcoin-cli when available) into
#   /opt/aurumcoin-AU_VERSION/bin and points /opt/aurumcoin at it.
#   AU_SOURCE decides how:
#     release  official Linux build; SHASUMS256 signed by AU_RELEASE_FPR
#     build    builds from tag vAU_VERSION; the tag must be commit
#              AU_TAG_COMMIT and signed by AU_RELEASE_FPR
#     file     AU_BINARY, already checked against AU_BINARY_SHA256
#   Records the source and the daemon's sha256 next to it. Skips the work if
#   the same source was installed before. Stops the script on any failed check.
get_au_daemon() {
  local dest="/opt/aurumcoin-$AU_VERSION" d="$WORK/aurumcoin"
  if [ -x "$dest/bin/aurumcoind" ] && [ -f "$dest/bin/source" ] && [ "$(cat "$dest/bin/source")" = "$AU_SOURCE" ]; then
    ln -sfn "$dest" /opt/aurumcoin; return
  fi
  rm -rf "${d:?}"; mkdir -p "$d"; cd "$d"
  case "$AU_SOURCE" in
    file)
      install -d "$dest/bin"
      install -m 0755 "$AU_BINARY" "$dest/bin/aurumcoind"
      ;;
    release)
      say "Downloading the official AurumCoin $AU_VERSION Linux build and checking its signature"
      local tarball="AurumcoinAU-$AU_VERSION-x86_64-linux-gnu.tar.gz" base="$AU_DOWNLOAD_BASE"
      curl -fsSLO "$base/$tarball"; curl -fsSLO "$base/SHA256SUMS"; curl -fsSLO "$base/SHA256SUMS.asc"
      export GNUPGHOME="$d/gnupg"; install -d -m 0700 "$GNUPGHOME"
      au_import_release_key "$d"
      local signer
      signer="$({ gpg --status-fd 1 --verify SHA256SUMS.asc SHA256SUMS 2>/dev/null || true; } | awk '/^\[GNUPG:\] VALIDSIG/{print $NF; exit}')"
      unset GNUPGHOME
      [ "$signer" = "$AU_RELEASE_FPR" ] || fail "AurumCoin: SHA256SUMS is not signed by the release key (got '${signer:-none}'). Nothing was installed."
      grep -E "^[0-9a-f]{64} [ *]$tarball\$" SHA256SUMS | sed 's/ \*/  /' | sha256sum -c --status \
        || fail "AurumCoin download does not match the signed SHA256SUMS. Nothing was installed."
      note "AurumCoin build checked: signed by the release key, sha256 OK"
      mkdir x; tar -xzf "$tarball" -C x
      local bin; bin="$(find x -type f -name aurumcoind -print -quit)"
      [ -n "$bin" ] || fail "AurumCoin: no aurumcoind in $tarball."
      install -d "$dest/bin"
      install -m 0755 "$bin" "$dest/bin/aurumcoind"
      local cli; cli="$(dirname "$bin")/aurumcoin-cli"
      [ -f "$cli" ] && install -m 0755 "$cli" "$dest/bin/aurumcoin-cli"
      ;;
    build)
      say "Building AurumCoin $AU_VERSION from the signed source tag (a few minutes)"
      apt-get -y -q install build-essential cmake pkgconf python3 libevent-dev libboost-dev libsqlite3-dev git
      git clone -q --depth 1 --branch "v$AU_VERSION" https://github.com/aurumcoin-au/Aurumcoin-AU src
      [ "$(git -C src rev-parse HEAD)" = "$AU_TAG_COMMIT" ] || fail "AurumCoin: tag v$AU_VERSION is not commit $AU_TAG_COMMIT. Nothing was built."
      export GNUPGHOME="$d/gnupg"; install -d -m 0700 "$GNUPGHOME"
      au_import_release_key "$d"
      local signer
      signer="$({ git -c gpg.format=openpgp -C src verify-tag --raw "v$AU_VERSION" 2>&1 || true; } | awk '/^\[GNUPG:\] VALIDSIG/{print $NF; exit}')"
      unset GNUPGHOME
      [ "$signer" = "$AU_RELEASE_FPR" ] || fail "AurumCoin: tag v$AU_VERSION is not signed by the release key (got '${signer:-none}'). Nothing was built."
      note "Source tag checked: commit $AU_TAG_COMMIT, signed by the release key"
      (cd src && cmake -B build -DENABLE_IPC=OFF -DWITH_ZMQ=OFF -DBUILD_GUI=OFF -DENABLE_WALLET=OFF \
          -DBUILD_TESTS=OFF -DBUILD_BENCH=OFF -DBUILD_FUZZ_BINARY=OFF -DCMAKE_BUILD_TYPE=Release >/dev/null \
        && cmake --build build -j"$(nproc)" --target bitcoind bitcoin-cli >/dev/null) \
        || fail "AurumCoin: the build failed."
      local bin; bin="$(find src/build/bin -maxdepth 1 -type f \( -name aurumcoind -o -name bitcoind \) -print -quit)"
      [ -n "$bin" ] || fail "AurumCoin: the build made no daemon."
      install -d "$dest/bin"
      install -m 0755 "$bin" "$dest/bin/aurumcoind"
      local cli; cli="$(find src/build/bin -maxdepth 1 -type f \( -name aurumcoin-cli -o -name bitcoin-cli \) -print -quit)"
      [ -n "$cli" ] && install -m 0755 "$cli" "$dest/bin/aurumcoin-cli"
      ;;
  esac
  { "$dest/bin/aurumcoind" -version 2>/dev/null || true; } | sed -n 1p | sed 's/^/    /' || true
  printf '%s\n' "$AU_SOURCE" > "$dest/bin/source"
  (cd "$dest/bin" && sha256sum aurumcoind > aurumcoind.sha256)
  note "aurumcoind sha256 $(cut -d' ' -f1 "$dest/bin/aurumcoind.sha256")"
  chown -R root:root "$dest"
  ln -sfn "$dest" /opt/aurumcoin
  cd /; rm -rf "${d:?}"
}

RELAY_PUBLIC=""
if [ "$AU_ENABLED" = 1 ]; then
  install_node

  # ---------- 13. AurumCoin node ----------
  say "AurumCoin node (no wallet, RPC on 127.0.0.1 only)"
  get_au_daemon
  install -d -m 0750 -o root -g aurumcoin /etc/aurumcoin
  if [ ! -f /etc/aurumcoin/aurumcoin.conf ]; then
    AU_RPC_PW="$(gen_pw)"
    umask 027
    {
      echo "# AuTrade btc1 AurumCoin node. No wallet. RPC only on this machine."
      echo "server=1"
      echo "txindex=1"
      echo "disablewallet=1"
      if [ "$AU_PUBLIC_P2P" = 1 ]; then echo "listen=1"; else echo "listen=0"; fi
      echo "port=$AU_P2P_PORT"
      echo "rpcbind=127.0.0.1"
      echo "rpcallowip=127.0.0.1"
      echo "rpcport=$AU_RPC_PORT"
      echo "rpcuser=autrade"
      echo "rpcpassword=$AU_RPC_PW"
      for n in ${AU_ADDNODES:-}; do echo "addnode=$n"; done
    } > /etc/aurumcoin/aurumcoin.conf
    umask 022
    chown root:aurumcoin /etc/aurumcoin/aurumcoin.conf; chmod 0640 /etc/aurumcoin/aurumcoin.conf
    printf 'AU_RPC_PW=%s\n' "$AU_RPC_PW" > "$ETC/au-rpc.secret"; chmod 0600 "$ETC/au-rpc.secret"
    unset AU_RPC_PW
  fi
  cat > /etc/systemd/system/aurumcoind.service <<'UNIT'
[Unit]
Description=AurumCoin node (AuTrade btc1)
After=network-online.target
Wants=network-online.target

[Service]
User=aurumcoin
Group=aurumcoin
ExecStart=/opt/aurumcoin/bin/aurumcoind -conf=/etc/aurumcoin/aurumcoin.conf -datadir=/var/lib/aurumcoin -printtoconsole=0
Restart=on-failure
RestartSec=30
TimeoutStopSec=300
UMask=0027
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/lib/aurumcoin
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6 AF_NETLINK
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT
  # The node may open connections only to AurumCoin's P2P port (Dec 30):
  # AurumCoin uses Bitcoin's network bytes, so Bitcoin nodes could otherwise
  # take every peer slot. See au-peers-1230/autrade-au-peerfilter.nft.
  if [ -f "$HERE/au-peers-1230/autrade-au-peerfilter.nft" ] && command -v nft >/dev/null; then
    install -m 0644 "$HERE/au-peers-1230/autrade-au-peerfilter.nft" /etc/autrade-au-peerfilter.nft
    install -m 0644 "$HERE/au-peers-1230/autrade-au-peerfilter.service" /etc/systemd/system/autrade-au-peerfilter.service
    systemctl daemon-reload
    systemctl enable autrade-au-peerfilter.service >/dev/null
    systemctl restart autrade-au-peerfilter.service || fail "The AurumCoin peer firewall rule did not load. Send me the lines above."
  else
    note "AurumCoin peer firewall rule not installed (nft or au-peers-1230 missing)"
  fi
  systemctl daemon-reload
  systemctl enable aurumcoind.service >/dev/null
  systemctl restart aurumcoind.service
  # shellcheck disable=SC1091
  . "$ETC/au-rpc.secret"
  # Wait until the AurumCoin node answers RPC (it may still be loading its block index).
  au_ok=0
  for _ in $(seq 1 60); do
    au_reply="$(curl -s --max-time 5 -u "autrade:$AU_RPC_PW" -H 'content-type: text/plain' \
      --data '{"jsonrpc":"1.0","id":"c","method":"getblockcount","params":[]}' "http://127.0.0.1:$AU_RPC_PORT/" || true)"
    if grep -q '"error":null' <<<"$au_reply"; then au_ok=1; break; fi
    systemctl is-failed --quiet aurumcoind.service && break
    sleep 5
  done
  if [ "$au_ok" != 1 ]; then
    journalctl -u aurumcoind -n 15 --no-pager -o cat || true
    fail "The AurumCoin node did not start answering. Send me the lines above."
  fi
  note "AurumCoin node answers RPC"

  # ---------- 14. AU discount relay ----------
  say "AU discount relay (behind nginx, counts callers by their own IP)"
  rm -rf /opt/au-relay.new; install -d /opt/au-relay.new
  tar -xzf "$HERE/au-relay.tar.gz" -C /opt/au-relay.new
  chown -R root:root /opt/au-relay.new
  (cd /opt/au-relay.new && PATH=/opt/node/bin:$PATH HOME="$WORK" npm ci --omit=dev --ignore-scripts --no-audit --no-fund --loglevel=error)
  rm -rf /opt/au-relay; mv /opt/au-relay.new /opt/au-relay
  install -d -m 0750 -o root -g au-relay /etc/au-relay
  if [ ! -f /etc/au-relay/relay-key.json ]; then
    RELAY_PUBLIC="$(cd /opt/au-relay && /opt/node/bin/node scripts/keygen.js relay-btc1 /etc/au-relay/relay-key.json)"
    printf '%s\n' "$RELAY_PUBLIC" > /etc/au-relay/relay-public.json
  fi
  chown au-relay:au-relay /etc/au-relay/relay-key.json; chmod 0600 /etc/au-relay/relay-key.json
  RELAY_PUBLIC="$(cat /etc/au-relay/relay-public.json 2>/dev/null || true)"
  umask 027
  cat > /etc/au-relay/relay.env <<ENV
AUTRADE_RELAY_KEY_FILE=/etc/au-relay/relay-key.json
AUTRADE_RELAY_DB=/var/lib/au-relay/autrade-relay.db
AUTRADE_RELAY_HOST=127.0.0.1
AUTRADE_RELAY_PORT=8787
AUTRADE_RELAY_TRUST_PROXY=1
AUTRADE_RELAY_ORIGINS=$RELAY_ORIGINS
AU_RPC_HOST=127.0.0.1
AU_RPC_PORT=$AU_RPC_PORT
AU_RPC_USER=autrade
AU_RPC_PASS=$AU_RPC_PW
ENV
  umask 022
  chown root:au-relay /etc/au-relay/relay.env; chmod 0640 /etc/au-relay/relay.env
  cat > /etc/systemd/system/au-relay.service <<'UNIT'
[Unit]
Description=AuTrade AU discount relay (btc1)
After=aurumcoind.service network-online.target

[Service]
User=au-relay
Group=au-relay
EnvironmentFile=/etc/au-relay/relay.env
WorkingDirectory=/opt/au-relay
ExecStart=/opt/node/bin/node --disable-warning=ExperimentalWarning src/server.js
Restart=on-failure
RestartSec=10
UMask=0077
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/var/lib/au-relay
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT

  # AU node watch (Dec 30): every 5 minutes, read only; mails an alert through
  # the report service when the node stops answering, falls behind the network
  # or has no peers, and again when it is OK. It never restarts the node.
  if [ -f "$HERE/au-watch-1230/apply-au-watch.sh" ]; then
    bash "$HERE/au-watch-1230/apply-au-watch.sh" install || note "AU node watch not installed; run au-watch-1230/apply-au-watch.sh install later."
  fi

  # ---------- 15. MongoDB for the explorer ----------
  if ! command -v mongod >/dev/null 2>&1; then
    say "MongoDB (only on 127.0.0.1, with a password)"
    if [ "$CODENAME" = "resolute" ]; then MV=9.0; KEYV=9; else MV=8.0; KEYV=8.0; fi
    install -m 0755 -d /etc/apt/keyrings
    curl -fsSL "https://pgp.mongodb.com/server-$KEYV.asc" -o "/etc/apt/keyrings/mongodb-server-$KEYV.asc"
    chmod 0644 "/etc/apt/keyrings/mongodb-server-$KEYV.asc"
    cat > "/etc/apt/sources.list.d/mongodb-org-$MV.sources" <<SRC
Types: deb
URIs: https://repo.mongodb.org/apt/ubuntu
Suites: ${CODENAME}/mongodb-org/$MV
Components: multiverse
Architectures: amd64
Signed-By: /etc/apt/keyrings/mongodb-server-$KEYV.asc
SRC
    apt-get update -q
    apt-get -y -q install mongodb-org
  fi
  python3 -I - <<'PY'
# Edits /etc/mongod.conf in place: MongoDB listens on 127.0.0.1 only and its
# cache is capped at 1 GB, so it leaves memory for Bitcoin Core and Fulcrum.
import re
p = "/etc/mongod.conf"
s = open(p).read()
s = re.sub(r"(?m)^\s*bindIp:.*$", "  bindIp: 127.0.0.1", s)
if "cacheSizeGB" not in s:
    s = re.sub(r"(?m)^storage:\s*$", "storage:\n  wiredTiger:\n    engineConfig:\n      cacheSizeGB: 1", s, count=1)
open(p, "w").write(s)
PY
  if [ ! -f "$ETC/mongo.secret" ]; then
    MONGO_PW="$(gen_pw)"
    sed -i '/^security:/,/^[^ ]/{/^security:/d;/^  authorization:/d}' /etc/mongod.conf
    systemctl enable --now mongod >/dev/null; systemctl restart mongod
    for _ in $(seq 1 30); do mongosh --quiet --eval 'db.runCommand({ping:1}).ok' >/dev/null 2>&1 && break; sleep 2; done
    MONGO_PW="$MONGO_PW" mongosh --quiet explorerdb --eval 'db.createUser({user:"explorer",pwd:process.env.MONGO_PW,roles:[{role:"readWrite",db:"explorerdb"}]})' >/dev/null \
      || fail "Could not create the explorer database user."
    printf 'MONGO_PW=%s\n' "$MONGO_PW" > "$ETC/mongo.secret"; chmod 0600 "$ETC/mongo.secret"
    unset MONGO_PW
  fi
  grep -q '^security:' /etc/mongod.conf || printf '\nsecurity:\n  authorization: enabled\n' >> /etc/mongod.conf
  systemctl enable mongod >/dev/null; systemctl restart mongod
  # shellcheck disable=SC1091
  . "$ETC/mongo.secret"

  # ---------- 16. eIquidus explorer ----------
  say "eIquidus AU explorer (own user, behind nginx)"
  EXP=/opt/autrade-explorer
  if [ ! -d "$EXP/.git" ]; then
    install -d -m 0750 -o explorer -g explorer "$EXP"
    as_user explorer git clone -q https://github.com/team-exor/eiquidus "$EXP"
  fi
  EXP_COMMIT="$(as_user explorer git -C "$EXP" rev-parse HEAD)"
  (cd "$EXP" && as_user explorer env PATH=/opt/node/bin:$PATH npm install --omit=dev --no-audit --no-fund --loglevel=error)
  [ -f "$EXP/settings.json" ] || as_user explorer cp "$EXP/settings.json.template" "$EXP/settings.json"
  # Our logo and icons in their own folder, so an explorer update does not overwrite them.
  install -d -m 0755 -o explorer -g explorer "$EXP/public/img/autrade"
  install -m 0644 -o explorer -g explorer "$HERE"/explorer-img/*.png "$EXP/public/img/autrade/"
  # Our two small changes to eIquidus (explorer-update-1225/explorer-1225.patch):
  # no Top 100 work on each sync while that page is off, and the top logo
  # links to www.aurumcoin.com. Applied once; skipped when already in place.
  install -m 0644 "$HERE/explorer-update-1225/explorer-1225.patch" /tmp/explorer-1225.patch
  if as_user explorer git -C "$EXP" apply --reverse --check /tmp/explorer-1225.patch 2>/dev/null; then :
  else as_user explorer git -C "$EXP" apply /tmp/explorer-1225.patch || fail "The explorer patch did not apply. Send me the lines above."; fi
  rm -f /tmp/explorer-1225.patch
  # Our custom.js: DataTables errors are never shown to visitors as popups.
  install -m 0644 -o explorer -g explorer "$HERE/explorer-update/custom.js" "$EXP/public/js/custom.js"
  EXP_SETTINGS="$EXP/settings.json" MONGO_PW="$MONGO_PW" AU_RPC_PW="$AU_RPC_PW" AU_RPC_PORT="$AU_RPC_PORT" \
    /opt/node/bin/node - <<'JS' || fail "The explorer settings could not be written. Send me the lines above."
const fs = require("fs");
const p = process.env.EXP_SETTINGS;
const raw = fs.readFileSync(p, "utf8");
// strip(text): returns the text with // and /* */ comments removed (only
// outside strings) and trailing commas dropped, so eIquidus's commented
// settings template parses as plain JSON. Input is the template text.
function strip(t) {
  let o = "", i = 0, q = false;
  while (i < t.length) {
    const c = t[i], n = t[i + 1];
    if (q) { o += c; if (c === "\\") { o += n; i += 2; continue; } if (c === '"') q = false; i++; continue; }
    if (c === '"') { q = true; o += c; i++; continue; }
    if (c === "/" && n === "/") { while (i < t.length && t[i] !== "\n") i++; continue; }
    if (c === "/" && n === "*") { i += 2; while (i < t.length && !(t[i] === "*" && t[i + 1] === "/")) i++; i += 2; continue; }
    o += c; i++;
  }
  return o.replace(/,(\s*[}\]])/g, "$1");
}
const s = JSON.parse(strip(raw));
const want = {
  "coin.name": "AurumCoin", "coin.symbol": "AU",
  "dbsettings.user": "explorer", "dbsettings.password": process.env.MONGO_PW,
  "dbsettings.database": "explorerdb", "dbsettings.address": "127.0.0.1", "dbsettings.port": 27017,
  "wallet.host": "127.0.0.1", "wallet.port": Number(process.env.AU_RPC_PORT),
  "wallet.username": "autrade", "wallet.password": process.env.AU_RPC_PW,
  "webserver.port": 3001,
  // Supply from gettxoutsetinfo (Dec 29): the coins that exist now, as the
  // official AurumCoin explorer shows. COINBASE (all rewards ever paid) also
  // counted about 84 AU that no longer exist. AurumCoin v32 has no getinfo.
  "sync.supply": "TXOUTSET", "api_cmds.gettxoutsetinfo": "gettxoutsetinfo",
  // Our logo and icons, copied to public/img/autrade (see below).
  "shared_pages.logo": "/img/autrade/logo.png",
  "shared_pages.page_header.home_link_logo": "/img/autrade/header-logo.png",
  "shared_pages.favicons.favicon32": "img/autrade/favicon-32.png",
  "shared_pages.favicons.favicon128": "img/autrade/favicon-128.png",
  "shared_pages.favicons.favicon180": "img/autrade/favicon-180.png",
  "shared_pages.favicons.favicon192": "img/autrade/favicon-192.png",
  // The image beside the page title: the white AurumCoin mark, not spinning.
  "shared_pages.page_header.page_title_image.image_path": "/img/autrade/title-mark.png",
  "shared_pages.page_header.page_title_image.enable_animation": false,
  // AurumCoin is proof of work (charts say POW, not POS).
  "shared_pages.difficulty": "POW",
  // No masternodes on AurumCoin, and no claim-address page.
  "masternodes_page.enabled": false,
  "claim_address_page.enabled": false,
  // Movement and Top 100 pages off (Dec 25): they load the server. The
  // address count for the Top 100 is skipped too.
  "movement_page.enabled": false,
  "richlist_page.enabled": false,
  "richlist_page.wealth_distribution.show_address_count": false,
  // Network page off (Dec 25): it would publish other people's node IPs.
  // The API endpoints that do not fit AurumCoin are turned off after this
  // file is written, by explorer-api-1225/explorer-api-settings.js.
  "network_page.enabled": false,
  // Top boxes (at most 5): supply, hashrate, difficulty, USD price, USD market cap.
  "shared_pages.page_header.panels.coin_supply_panel.enabled": true,
  "shared_pages.page_header.panels.coin_supply_panel.display_order": 1,
  "shared_pages.page_header.panels.network_panel.enabled": true,
  "shared_pages.page_header.panels.network_panel.display_order": 2,
  "shared_pages.page_header.panels.difficulty_panel.enabled": true,
  "shared_pages.page_header.panels.difficulty_panel.display_order": 3,
  "shared_pages.page_header.panels.usd_price_panel.enabled": true,
  "shared_pages.page_header.panels.usd_price_panel.display_order": 4,
  "shared_pages.page_header.panels.usd_market_cap_panel.enabled": true,
  "shared_pages.page_header.panels.usd_market_cap_panel.display_order": 5,
  "shared_pages.page_header.panels.masternodes_panel.enabled": false,
  "shared_pages.page_header.panels.masternodes_panel.display_order": 0,
  "shared_pages.page_header.panels.logo_panel.enabled": false,
  "shared_pages.page_header.panels.logo_panel.display_order": 0,
  // Footer: one link, to aurumcoin.com, with the AurumCoin mark (the
  // template's defaults link to another coin's project).
  "shared_pages.page_footer.social_links": [{ enabled: true, tooltip_text: "Website",
    url: "https://aurumcoin.com", fontawesome_class: "", image_path: "/img/autrade/aurumcoin-link.png" }]
};
const missing = [];
for (const [k, v] of Object.entries(want)) {
  const parts = k.split("."); let o = s;
  for (const part of parts.slice(0, -1)) { if (!o || typeof o[part] !== "object") { o = null; break; } o = o[part]; }
  const last = parts[parts.length - 1];
  if (!o || !(last in o)) { missing.push(k); continue; }
  o[last] = v;
}
if (missing.length) { console.error("Settings not found in the template: " + missing.join(", ")); process.exit(1); }
// AurumCoin genesis block and its one transaction (from the v32.1.0 chain parameters).
const genesis = { genesis_block: "0000000040a867146dcc50bee85f69ac20addc33080c2a769c01200920251955",
                  genesis_tx: "a99c7c572f07503bb52506cc6bcc18a0653d78c9c34fd7b576fe093723554bac" };
let found = 0;
(function walk(o) { if (!o || typeof o !== "object") return;
  for (const k of Object.keys(o)) { if (k in genesis && typeof o[k] === "string") { o[k] = genesis[k]; found++; } else walk(o[k]); } })(s);
// AurumCoin v32 (like Bitcoin Core) has no getinfo; a blank command is not used.
if (s.api_cmds && "getinfo" in s.api_cmds) s.api_cmds.getinfo = "";
console.log("    explorer settings written (" + found + " genesis fields set)");
fs.writeFileSync(p, JSON.stringify(s, null, 2) + "\n", { mode: 0o640 });
JS
  chown explorer:explorer "$EXP/settings.json"; chmod 0640 "$EXP/settings.json"
  # API page (Dec 25): endpoints off, real AU examples from the node when it
  # answers (otherwise the template examples stay until the next run).
  /opt/node/bin/node "$HERE/explorer-api-1225/explorer-api-settings.js" "$EXP/settings.json" || note "Explorer API settings could not be applied; run explorer-api-1225/apply-explorer-api.sh later."
  cat > /etc/systemd/system/autrade-explorer.service <<'UNIT'
[Unit]
Description=AuTrade AU explorer (eIquidus)
After=mongod.service aurumcoind.service network-online.target
Wants=mongod.service

[Service]
User=explorer
Group=explorer
WorkingDirectory=/opt/autrade-explorer
Environment=NODE_ENV=production
Environment=PATH=/opt/node/bin:/usr/bin:/bin
Environment=HOME=/var/lib/explorer
ExecStart=/opt/node/bin/npm start
Restart=on-failure
RestartSec=15
UMask=0027
NoNewPrivileges=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/opt/autrade-explorer /var/lib/explorer
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_UNIX AF_INET AF_INET6
RestrictSUIDSGID=yes
LockPersonality=yes
SystemCallArchitectures=native

[Install]
WantedBy=multi-user.target
UNIT
  cat > /etc/systemd/system/autrade-explorer-sync.service <<'UNIT'
[Unit]
Description=AuTrade AU explorer block sync
After=mongod.service aurumcoind.service

[Service]
Type=oneshot
User=explorer
Group=explorer
WorkingDirectory=/opt/autrade-explorer
Environment=PATH=/opt/node/bin:/usr/bin:/bin
Environment=HOME=/var/lib/explorer
ExecStart=/opt/node/bin/npm run sync-blocks
Nice=10
NoNewPrivileges=yes
PrivateTmp=yes
ProtectSystem=strict
ProtectHome=yes
ReadWritePaths=/opt/autrade-explorer /var/lib/explorer
UNIT
  cat > /etc/systemd/system/autrade-explorer-sync.timer <<'UNIT'
[Unit]
Description=Run the AU explorer block sync every minute

[Timer]
OnBootSec=2min
OnUnitInactiveSec=1min

[Install]
WantedBy=timers.target
UNIT

  # ---------- 17. nginx for the explorer and the relay (443) ----------
  LIVE="/etc/letsencrypt/live/$CERT_NAME"
  cat > /etc/nginx/sites-available/autrade-https <<NGX
# Unknown names on 443 get no answer.
server {
  listen 443 ssl default_server;
  listen [::]:443 ssl default_server;
  ssl_reject_handshake on;
}
server {
  listen 443 ssl;
  listen [::]:443 ssl;
  server_name $EXPLORER_HOST;
  error_log /var/log/nginx/error.log crit;  # autrade: no visitor details (IP, address) in the error log
  ssl_certificate $LIVE/fullchain.pem;
  ssl_certificate_key $LIVE/privkey.pem;
  ssl_protocols TLSv1.2 TLSv1.3;
  add_header Strict-Transport-Security "max-age=31536000" always;
  add_header X-Content-Type-Options nosniff always;
  location ^~ /.well-known/acme-challenge/ { root $ACME_ROOT; }
  location /api/ {
    limit_req zone=autrade_explorer burst=40 nodelay;
    limit_req zone=autrade_explorer_api burst=20 nodelay;
    limit_req_status 429;
    proxy_pass http://127.0.0.1:3001;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-Proto https;
  }
  location /ext/ {
    limit_req zone=autrade_explorer burst=40 nodelay;
    limit_req zone=autrade_explorer_ext burst=30 nodelay;
    limit_req_status 429;
    proxy_pass http://127.0.0.1:3001;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-Proto https;
  }
  location / {
    limit_req zone=autrade_explorer burst=40 nodelay;
    proxy_pass http://127.0.0.1:3001;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
    proxy_set_header X-Forwarded-Proto https;
  }
}
server {
  listen 443 ssl;
  listen [::]:443 ssl;
  server_name $RELAY_HOST;
  error_log /var/log/nginx/error.log crit;  # autrade: no visitor details (IP, address) in the error log
  ssl_certificate $LIVE/fullchain.pem;
  ssl_certificate_key $LIVE/privkey.pem;
  ssl_protocols TLSv1.2 TLSv1.3;
  add_header Strict-Transport-Security "max-age=31536000" always;
  client_max_body_size 16k;
  access_log off;
  location ^~ /.well-known/acme-challenge/ { root $ACME_ROOT; }
  location / {
    limit_req zone=autrade_relay burst=20 nodelay;
    proxy_pass http://127.0.0.1:8787;
    proxy_set_header Host \$host;
    proxy_set_header X-Real-IP \$remote_addr;
  }
}
NGX
  ln -sfn /etc/nginx/sites-available/autrade-https /etc/nginx/sites-enabled/autrade-https
  nginx -t -q 2>/dev/null || { nginx -t; fail "nginx settings check failed for the explorer and relay (the lines above say why)."; }
  systemctl daemon-reload
  systemctl enable --now au-relay.service autrade-explorer.service autrade-explorer-sync.timer >/dev/null
  systemctl restart au-relay.service autrade-explorer.service
  systemctl reload nginx
  unset AU_RPC_PW MONGO_PW
fi

# ---------- 18. summary (no secrets) ----------
say "Done. Summary (no secrets):"
note "Server: $MYIP"
note "Electrum for the app: $ELECTRUM_HOST ports 50002 (SSL) and 50004 (WSS), after the sync"
note "Bitcoin Core $BITCOIN_VERSION, Fulcrum $FULCRUM_VERSION, private, not announced"
if [ "$AU_ENABLED" = 1 ]; then
  note "AurumCoin node $AU_VERSION ($AU_SOURCE), sha256 $(cut -d' ' -f1 /opt/aurumcoin/bin/aurumcoind.sha256): RPC $AU_RPC_PORT on 127.0.0.1 only; inbound P2P: $([ "$AU_PUBLIC_P2P" = 1 ] && echo open || echo closed)"
  note "Explorer: https://$EXPLORER_HOST  (eIquidus commit ${EXP_COMMIT:0:12})"
  note "Relay: https://$RELAY_HOST  — public key for the app (send me this block):"
  printf '%s\n' "$RELAY_PUBLIC" | sed 's/^/      /'
fi
note "Check progress any time with: sudo autrade-btc1-status"
note "Before the bot holds money, make a backup: sudo autrade-btc1-backup (see INSTRUCTIONS-backup.md)"
