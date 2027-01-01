#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Release names: YEAR-MMDD and a letter, such as 2027-0101b (tag v2027-0101b).
# Releases before 2027 were named MMDD and a letter (1230b, 1231d); those
# were all in 2026.
#   release-name.sh check NAME   exits 0 only for a new-style name
#   release-name.sh sort         reads names (with or without a leading v)
#                                and prints them oldest first
set -eu
case "${1:-}" in
  check)
    name=${2:?usage: release-name.sh check NAME}
    printf '%s\n' "$name" | grep -Eq '^20[0-9]{2}-(0[1-9]|1[0-2])(0[1-9]|[12][0-9]|3[01])[a-z]$'
    ;;
  sort)
    # Each name gets a key YEAR-MMDDx; old names get the year 2026.
    sed 's/^v//' | while IFS= read -r n; do
      [ -n "$n" ] || continue
      case "$n" in
        20[0-9][0-9]-*) printf '%s %s\n' "$n" "$n" ;;
        *) printf '2026-%s %s\n' "$n" "$n" ;;
      esac
    done | LC_ALL=C sort | cut -d' ' -f2
    ;;
  *) echo "usage: release-name.sh check NAME | sort" >&2; exit 2 ;;
esac
