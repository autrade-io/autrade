#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# AuTrade btc1 (Dec 30): keep the AurumCoin node on AurumCoin peers.
# Why: AurumCoin mainnet uses Bitcoin's network bytes (f9 be b4 d9), so
# Bitcoin nodes can connect to it. On Dec 30 all 10 peers were Bitcoin nodes
# on port 8333, the node had no AurumCoin peer and stayed 3.5 days behind.
# What apply does:
#   1. Backup of /etc/aurumcoin/aurumcoin.conf, peers.dat and anchors.dat.
#   2. addnode= lines for the known AurumCoin nodes (the node keeps trying them).
#   3. A firewall rule: the node may only open connections to port 11080
#      (AurumCoin) and 53 (DNS). Bitcoin's 8333 and every other port are refused.
#   4. peers.dat and anchors.dat moved to the backup (they are full of Bitcoin
#      addresses); the node rebuilds them from AurumCoin's seeds.
#   5. Restarts the node (about a minute without the node: the AU discount
#      check and the explorer pause) and shows its peers.
# Usage: sudo bash apply-au-peers.sh check | apply | undo
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
MODE="${1:-}"
CONF=/etc/aurumcoin/aurumcoin.conf
DATA=/var/lib/aurumcoin
BK=/root/au-peers-backup-1230
NFT=/etc/autrade-au-peerfilter.nft
UNIT=/etc/systemd/system/autrade-au-peerfilter.service
NODES="seed.aurumcoin-au.com:11080 seed.cointech.net:11080 5.199.133.55:11080 93.186.200.229:11080"

# fail TEXT: prints "STOPPED: TEXT" and ends with exit 1.
fail() { printf '\nSTOPPED: %s\n' "$*" >&2; exit 1; }

[ "$(id -u)" -eq 0 ] || fail "Run with sudo."
case "$MODE" in check|apply|undo) ;; *) fail "Use: sudo bash apply-au-peers.sh check|apply|undo" ;; esac
(cd "$HERE" && sha256sum -c --quiet SHA256SUMS.txt) || fail "A file does not match SHA256SUMS.txt. Nothing was changed."
[ -f "$CONF" ] || fail "$CONF is missing."
command -v nft >/dev/null || fail "nft is not installed (apt install nftables). Nothing was changed."

# peers: prints the node's peers: how many, how many are AurumCoin nodes, and
# each peer's address and user agent.
peers() {
  # shellcheck disable=SC1091
  . /etc/autrade-btc1/au-rpc.secret
  local port; port="$(sed -n 's/^rpcport=//p' "$CONF" | head -1)"
  curl -s --max-time 20 -u "autrade:$AU_RPC_PW" -H 'content-type: text/plain' \
    --data '{"jsonrpc":"1.0","id":"p","method":"getpeerinfo","params":[]}' "http://127.0.0.1:$port/" \
  | python3 -I "$HERE/peers.py" || true
  unset AU_RPC_PW
}

# wait_rpc: waits up to 3 minutes for the node to answer again after a restart.
wait_rpc() {
  # shellcheck disable=SC1091
  . /etc/autrade-btc1/au-rpc.secret
  local port i; port="$(sed -n 's/^rpcport=//p' "$CONF" | head -1)"
  for i in $(seq 1 36); do
    curl -s --max-time 5 -u "autrade:$AU_RPC_PW" -H 'content-type: text/plain' \
      --data '{"jsonrpc":"1.0","id":"w","method":"getblockcount","params":[]}' "http://127.0.0.1:$port/" | grep -q '"error":null' && { unset AU_RPC_PW; return 0; }
    sleep 5
  done
  unset AU_RPC_PW
  echo "    the node is not answering yet; run: sudo bash $HERE/apply-au-peers.sh check"
}

case "$MODE" in
  check)
    echo "==> addnode lines in $CONF:"; grep '^addnode=' "$CONF" | sed 's/^/    /' || echo "    none"
    echo "==> Firewall rule: $(nft list table inet autrade_au_peers >/dev/null 2>&1 && echo on || echo off)"
    nft list table inet autrade_au_peers 2>/dev/null | grep -o 'counter packets [0-9]*' | sed 's/^/    refused so far: /' || true
    echo "==> peers.dat: $(stat -c %s "$DATA/peers.dat" 2>/dev/null || echo missing) bytes"
    echo "==> Peers now:"; peers
    ;;
  apply)
    install -d -m 0700 "$BK"
    [ -f "$BK/aurumcoin.conf" ] || cp -a "$CONF" "$BK/aurumcoin.conf"
    echo "==> Backup: $BK"
    for n in $NODES; do
      grep -qx "addnode=$n" "$CONF" || echo "addnode=$n" >> "$CONF"
    done
    echo "==> addnode lines:"; grep '^addnode=' "$CONF" | sed 's/^/    /'
    install -m 0644 "$HERE/autrade-au-peerfilter.nft" "$NFT"
    install -m 0644 "$HERE/autrade-au-peerfilter.service" "$UNIT"
    systemctl daemon-reload
    nft -c -f "$NFT" || { rm -f "$NFT" "$UNIT"; systemctl daemon-reload; cp -a "$BK/aurumcoin.conf" "$CONF"; fail "The firewall rule did not load; everything is back as it was."; }
    systemctl enable autrade-au-peerfilter.service >/dev/null
    systemctl restart autrade-au-peerfilter.service
    echo "==> Firewall rule on: the node may connect only to port 11080 (and DNS)"
    echo "==> Restarting the AurumCoin node (about a minute)..."
    systemctl stop aurumcoind
    for f in peers.dat anchors.dat; do
      [ -f "$DATA/$f" ] && mv "$DATA/$f" "$BK/$f.$(date +%H%M%S)"
    done
    systemctl start aurumcoind
    wait_rpc
    echo "==> Waiting one minute for peers..."; sleep 60
    echo "==> Peers now:"; peers
    ;;
  undo)
    [ -f "$BK/aurumcoin.conf" ] || fail "No backup in $BK. Nothing was changed."
    systemctl disable --now autrade-au-peerfilter.service >/dev/null 2>&1 || true
    nft delete table inet autrade_au_peers 2>/dev/null || true
    rm -f "$NFT" "$UNIT"; systemctl daemon-reload
    cp -a "$BK/aurumcoin.conf" "$CONF"
    echo "==> Old settings back, firewall rule off. Restarting the AurumCoin node..."
    systemctl restart aurumcoind
    wait_rpc
    echo "==> Peers now:"; peers
    echo "    (the old peers.dat stays in $BK; it is not needed)"
    ;;
esac
