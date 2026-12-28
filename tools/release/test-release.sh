#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Tests make-sums.sh and verify.sh with a throwaway key (never a real one).
set -eu
here=$(cd "$(dirname "$0")" && pwd)
t=$(mktemp -d)
trap 'rm -rf "$t"' EXIT
mkdir -p "$t/rel/sub"
echo app > "$t/rel/app.zip"; echo eng > "$t/rel/sub/kdf.wasm"
ssh-keygen -q -t ed25519 -N '' -C test -f "$t/key"
printf 'AuTrade-release namespaces="autrade-release" %s\n' "$(cut -d' ' -f1,2 "$t/key.pub")" > "$t/release-key.txt"
sh "$here/make-sums.sh" "$t/rel" >/dev/null
[ "$(wc -l < "$t/rel/SHA256SUMS")" -eq 2 ] || { echo "FAIL count"; exit 1; }
ssh-keygen -q -Y sign -f "$t/key" -n autrade-release "$t/rel/SHA256SUMS" 2>/dev/null
pass=0
sh "$here/verify.sh" "$t/rel" "$t/release-key.txt" >/dev/null 2>&1 && pass=$((pass+1)) || { echo "FAIL good release"; exit 1; }
echo changed > "$t/rel/app.zip"
sh "$here/verify.sh" "$t/rel" "$t/release-key.txt" >/dev/null 2>&1 && { echo "FAIL changed file passed"; exit 1; } || pass=$((pass+1))
echo app > "$t/rel/app.zip"
ssh-keygen -q -t ed25519 -N '' -C other -f "$t/other"
rm -f "$t/rel/SHA256SUMS.sig"
ssh-keygen -q -Y sign -f "$t/other" -n autrade-release "$t/rel/SHA256SUMS" 2>/dev/null
sh "$here/verify.sh" "$t/rel" "$t/release-key.txt" >/dev/null 2>&1 && { echo "FAIL other key passed"; exit 1; } || pass=$((pass+1))
rm -f "$t/rel/SHA256SUMS.sig"
ssh-keygen -q -Y sign -f "$t/key" -n other-namespace "$t/rel/SHA256SUMS" 2>/dev/null
sh "$here/verify.sh" "$t/rel" "$t/release-key.txt" >/dev/null 2>&1 && { echo "FAIL wrong namespace passed"; exit 1; } || pass=$((pass+1))
echo "release tests: $pass passed"
