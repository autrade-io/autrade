#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Writes SHA256SUMS for every file in a release folder, sorted by name.
# The release key holder then signs SHA256SUMS (see docs/RELEASES.md).
# Usage: tools/release/make-sums.sh RELEASE_DIR
set -eu
dir=${1:?usage: make-sums.sh RELEASE_DIR}
cd "$dir"
rm -f SHA256SUMS SHA256SUMS.sig
find . -type f ! -name SHA256SUMS ! -name SHA256SUMS.sig | sed 's|^\./||' | LC_ALL=C sort |
  while IFS= read -r f; do sha256sum -- "$f"; done > SHA256SUMS
echo "SHA256SUMS: $(wc -l < SHA256SUMS) files"
