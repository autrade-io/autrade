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
# Release names: the year keeps a new year's releases after the old ones.
order=$(printf 'v2027-0101b\n1231d\nv1230b\n2027-0101a\n2027-0215a\n1227d\n' | sh "$here/release-name.sh" sort | tr '\n' ' ')
[ "$order" = "1227d 1230b 1231d 2027-0101a 2027-0101b 2027-0215a " ] || { echo "FAIL order: $order"; exit 1; }
pass=$((pass+1))
for good in 2027-0101b 2027-1231a 2028-0229c; do
  sh "$here/release-name.sh" check "$good" || { echo "FAIL name $good"; exit 1; }
done
for bad in 0101b 1231d v2027-0101b 2027-0101 2027-1301a 2027-0132a 2027-0101B 27-0101b; do
  sh "$here/release-name.sh" check "$bad" && { echo "FAIL bad name passed: $bad"; exit 1; }
done
pass=$((pass+1))
echo "release tests: $pass passed"
