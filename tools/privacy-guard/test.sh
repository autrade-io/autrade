#!/bin/sh
# Part of AuTrade.io and AurumCoin.com: see NOTICE for the vision and license terms.
# Tests for the privacy guard, in a throwaway repository. The words here
# are made up for the test.
set -u
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
pass=0
fail() { echo "FAILED: $1"; exit 1; }
ok() { pass=$((pass + 1)); }

cd "$work" || exit 1
git init -q repo && cd repo || exit 1
git config user.name "Test" && git config user.email "test@users.noreply.github.com"
mkdir -p tools/privacy-guard .githooks
cp "$root/tools/privacy-guard/guard.sh" tools/privacy-guard/
cp "$root/.githooks/pre-commit" "$root/.githooks/commit-msg" .githooks/
printf '.privacy-blocklist\n' > .gitignore
printf '# private words\n\nZebulonQuark\nqx-secret-path\n' > .privacy-blocklist
echo "hello" > a.txt
git add -A && git commit -q -m "start" || fail "first commit"
g() { sh tools/privacy-guard/guard.sh "$@" 2>"$work/err"; }

# 1. A clean tree passes.
g tree HEAD && ok || fail "clean tree"

# 2. A word in a file, in any letter case, is found; the output names the
#    file and never the word.
echo "contact zebulonquark here" > b.txt && git add b.txt
g staged; [ $? -eq 1 ] && ok || fail "staged word"
grep -q "b.txt" "$work/err" && ok || fail "file named"
grep -qi "zebulon" "$work/err" && fail "word shown" || ok

# 3. A word in a file name is found without showing the name.
git reset -q b.txt && rm b.txt
echo x > "qx-secret-path.txt" && git add -A
g staged; [ $? -eq 1 ] && ok || fail "file name"
grep -q "a file name" "$work/err" && ok || fail "file name report"
grep -qi "secret-path" "$work/err" && fail "name shown" || ok
git reset -q && rm "qx-secret-path.txt"

# 4. A commit message with a word is found.
printf 'note for ZEBULONQUARK\n' > "$work/msg"
g message "$work/msg"; [ $? -eq 1 ] && ok || fail "message"
grep -qi "zebulon" "$work/err" && fail "message word shown" || ok

# 5. Commits in a range: an author with a word is found.
echo y > c.txt && git add c.txt
GIT_AUTHOR_NAME="ZebulonQuark" git commit -q -m "by someone" --no-verify
g log HEAD~1..HEAD; [ $? -eq 1 ] && ok || fail "log author"
grep -qi "zebulon" "$work/err" && fail "author shown" || ok
g log HEAD~2..HEAD~1 && ok || fail "clean range"

# 6. A word committed into the tree is found by the tree check.
echo "qx-secret-path/file" > d.txt && git add d.txt && git commit -q -m "d" --no-verify
g tree HEAD; [ $? -eq 1 ] && ok || fail "tree word"
# The staged check looks at the whole index, so it stops every commit
# while that file is in the tree.
echo z > z.txt && git add z.txt
g staged; [ $? -eq 1 ] && ok || fail "index word"
git rm -q d.txt && git commit -q -m "remove d" --no-verify

# 7. Without a list the guard stops with status 2.
PRIVACY_BLOCKLIST_FILE="$work/none" sh tools/privacy-guard/guard.sh tree HEAD 2>/dev/null
[ $? -eq 2 ] && ok || fail "no list"

# 8. The hooks stop a commit with a word, and pass a clean one.
git config core.hooksPath .githooks
echo "Zebulonquark" > e.txt && git add e.txt
git commit -q -m "e" 2>/dev/null && fail "hook let it through" || ok
git reset -q && rm e.txt
echo "fine" > f.txt && git add f.txt
git commit -q -m "f" && ok || fail "hook clean commit"
echo "fine2" > g.txt && git add g.txt
git commit -q -m "about zebulonquark" 2>/dev/null && fail "commit-msg hook" || ok
git reset -q && rm g.txt

# 9. With autrade.requireNoreply, a personal address is refused.
git config autrade.requireNoreply true && git config user.email "someone@example.com"
echo "h" > h.txt && git add h.txt
git commit -q -m "h" 2>/dev/null && fail "noreply rule" || ok
git config user.email "test@users.noreply.github.com"
git commit -q -m "h" && ok || fail "noreply address"

echo "privacy guard tests: $pass passed"
