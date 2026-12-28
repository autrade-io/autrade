#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
#
# Privacy guard: stops a commit or a push that contains a word from a
# private block list (names, e-mail addresses, local paths and the like).
#
# The list is never part of the repository. Locally it is the git-ignored
# file .privacy-blocklist at the repository root (or the file named by
# PRIVACY_BLOCKLIST_FILE). On GitHub it comes from the repository secret
# PRIVACY_BLOCKLIST. One entry per line; blank lines and lines starting
# with # are ignored; matching ignores letter case.
#
# A finding names the file or the commit only, never the word, so the
# output itself reveals nothing.
#
# Usage:
#   guard.sh staged          files staged for the next commit, and the
#                            commit's author and committer
#   guard.sh message FILE    a commit message file (commit-msg hook)
#   guard.sh tree [REV]      every tracked file at REV (default HEAD)
#   guard.sh log RANGE       messages, authors and committers in RANGE
#
# Exit status: 0 clean, 1 a blocked word was found, 2 no list or bad use.

set -u

top=$(git rev-parse --show-toplevel 2>/dev/null) || { echo "privacy-guard: not inside a git repository" >&2; exit 2; }
list_src=${PRIVACY_BLOCKLIST_FILE:-$top/.privacy-blocklist}

# The list without comments and blank lines, in a private temporary file.
list=$(mktemp) || exit 2
trap 'rm -f "$list"' EXIT
if [ ! -r "$list_src" ]; then
  echo "privacy-guard: no block list at .privacy-blocklist (see tools/privacy-guard/README.md)" >&2
  exit 2
fi
tr -d '\r' < "$list_src" | grep -v '^[[:space:]]*#' | grep -v '^[[:space:]]*$' > "$list"
if [ ! -s "$list" ]; then
  echo "privacy-guard: the block list is empty" >&2
  exit 2
fi

found=0

# Reads text on standard input; true when it holds a blocked word.
hit() { grep -I -i -F -q -f "$list"; }

# Reports one finding without the word.
report() { echo "privacy-guard: blocked word found in $1" >&2; found=1; }

# Checks a path name itself; reports without the name when it matches.
check_name() {
  if printf '%s\n' "$1" | hit; then report "a file name"; return 1; fi
  return 0
}

# Reports each file that git grep lists on standard input, by name, or as
# "a file name" when the name itself holds a blocked word.
report_files() {
  while IFS= read -r f; do
    [ -n "$f" ] || continue
    check_name "$f" && report "$f"
    echo x
  done | wc -l
}

# Reports files whose names hold a blocked word (git grep looks at contents only).
names_hit() { grep -i -F -q -f "$list"; }

case "${1:-}" in
  staged)
    # Contents of every file in the index, which includes the staged changes.
    n=$(git grep --cached -I -i -F -l -f "$list" 2>/dev/null | report_files)
    [ "$n" -eq 0 ] || found=1
    if git diff --cached --name-only --diff-filter=ACMR | names_hit; then report "a file name"; fi
    if git var GIT_AUTHOR_IDENT 2>/dev/null | hit; then report "the commit author"; fi
    if git var GIT_COMMITTER_IDENT 2>/dev/null | hit; then report "the commit committer"; fi
    ;;
  message)
    [ -n "${2:-}" ] || { echo "privacy-guard: message needs a file" >&2; exit 2; }
    if hit < "$2"; then report "the commit message"; fi
    ;;
  tree)
    rev=${2:-HEAD}
    n=$(git grep -I -i -F -l -f "$list" "$rev" -- 2>/dev/null | sed "s|^$rev:||" | report_files)
    [ "$n" -eq 0 ] || found=1
    if git ls-tree -r --name-only "$rev" | names_hit; then report "a file name"; fi
    ;;
  log)
    [ -n "${2:-}" ] || { echo "privacy-guard: log needs a range" >&2; exit 2; }
    # One pass over the whole range; only on a hit, find which commits.
    if git log --format='%an%n%ae%n%cn%n%ce%n%B' "$2" | hit; then
      for c in $(git rev-list "$2"); do
        if git log -1 --format='%an%n%ae%n%cn%n%ce%n%B' "$c" | hit; then
          report "commit $(git rev-parse --short "$c") (message, author or committer)"
        fi
      done
    fi
    ;;
  *)
    echo "usage: guard.sh staged | message FILE | tree [REV] | log RANGE" >&2
    exit 2
    ;;
esac

[ "$found" -eq 0 ] || exit 1
exit 0
