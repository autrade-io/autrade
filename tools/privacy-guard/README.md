# Privacy guard

Stops a commit or a push that contains a word from a private block list:
names, e-mail addresses, local paths, wallet addresses, anything that must
never be published. The list is not part of the repository, and a finding
names only the file or the commit, never the word, so the guard's own output
reveals nothing.

## The block list

One entry per line. Blank lines and lines starting with `#` are ignored, and
matching ignores letter case. Use whole, specific entries (a full e-mail
address or path rather than a common word) so that ordinary code does not
match.

- **On your computer:** the file `.privacy-blocklist` at the repository root.
  `.gitignore` lists it, so it is never committed.
- **On GitHub:** the repository secret `PRIVACY_BLOCKLIST`, with the same
  lines. GitHub keeps it encrypted and hides it in run logs. Pull requests
  from forks get no secrets, so the check is skipped there.

## Turning it on locally

    git config core.hooksPath .githooks
    git config user.name "AuTrade"
    git config user.email "autrade-dev@users.noreply.github.com"
    git config autrade.requireNoreply true

`pre-commit` checks every file in the index (which includes the staged
changes) and the author and committer; `commit-msg` checks the message. With
`autrade.requireNoreply` set, a commit with any address other than a GitHub
noreply address is refused.

## On GitHub

`.github/workflows/privacy-guard.yml` runs on every push and pull request.
It checks every file of the pushed commit, and the messages, authors and
committers of the pushed commits (the whole history for a new branch or a
forced push).

## By hand

    sh tools/privacy-guard/guard.sh tree HEAD
    sh tools/privacy-guard/guard.sh log origin/main..HEAD

Exit status: 0 clean, 1 a blocked word was found, 2 no list.

## Tests

    sh tools/privacy-guard/test.sh
