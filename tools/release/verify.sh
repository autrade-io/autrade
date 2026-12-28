#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Checks an AuTrade release: the signature on SHA256SUMS, then every file.
# Usage: tools/release/verify.sh RELEASE_DIR [RELEASE_KEY_FILE]
# RELEASE_KEY_FILE defaults to a fresh copy of https://autrade.io/release-key.txt
set -eu
dir=${1:?usage: verify.sh RELEASE_DIR [RELEASE_KEY_FILE]}
key=${2:-}
if [ -z "$key" ]; then
  key=$(mktemp)
  trap 'rm -f "$key"' EXIT
  curl -fsS https://autrade.io/release-key.txt -o "$key"
fi
cd "$dir"
ssh-keygen -Y verify -f "$key" -I AuTrade-release -n autrade-release \
  -s SHA256SUMS.sig < SHA256SUMS
sha256sum -c --strict SHA256SUMS
echo "OK: signed by the AuTrade release key and every file matches."
