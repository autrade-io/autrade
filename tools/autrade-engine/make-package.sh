#!/usr/bin/env bash
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Builds the engine download for agents: one folder with the engine (kdf),
# autrade-engine, coins.json, README, NOTICE and LICENSE, packed as
#   autrade-engine-<version>-linux-x86_64.tar.gz  and  SHA256SUMS
# Usage: bash make-package.sh /path/to/kdf OUTPUT_DIR
# The engine file must match the SHA-256 pinned in autrade-engine. Nothing
# is uploaded.
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
ROOT="$(cd "$HERE/../.." && pwd)"
KDF="${1:?Usage: bash make-package.sh /path/to/kdf OUTPUT_DIR}"
OUT="${2:?Usage: bash make-package.sh /path/to/kdf OUTPUT_DIR}"
VERSION="$(python3 -I "$HERE/autrade-engine" --version)"
WANT="$(grep -E '^KDF_SHA256 = ' "$HERE/autrade-engine" | cut -d'"' -f2)"
GOT="$(sha256sum "$KDF" | cut -d' ' -f1)"
[ "$GOT" = "$WANT" ] || { echo "STOPPED: the engine file is $GOT, autrade-engine expects $WANT" >&2; exit 1; }
NAME="autrade-engine-$VERSION-linux-x86_64"
WORK="$(mktemp -d)"
trap 'rm -rf -- "$WORK"' EXIT
mkdir "$WORK/$NAME"
install -m 0755 "$KDF" "$WORK/$NAME/kdf"
install -m 0755 "$HERE/autrade-engine" "$WORK/$NAME/autrade-engine"
install -m 0644 "$HERE/coins.json" "$HERE/README.md" "$WORK/$NAME/"
install -m 0644 "$ROOT/NOTICE" "$ROOT/LICENSE" "$WORK/$NAME/"
mkdir -p "$OUT"
# Same bytes for the same inputs: fixed order, owner and time.
tar --sort=name --owner=0 --group=0 --numeric-owner --mtime='2026-12-30 00:00:00Z' -C "$WORK" -czf "$OUT/$NAME.tar.gz" "$NAME"
( cd "$OUT" && sha256sum "$NAME.tar.gz" > SHA256SUMS && cat SHA256SUMS )
