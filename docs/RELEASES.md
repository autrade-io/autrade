# Official releases

AuTrade.io and AurumCoin.com work toward two goals: a gold standard through
crypto, and a place in it for the future AI ecosystem in all its forms.

Every official release has:

- a `SHA256SUMS` file with the SHA-256 of each release file;
- `SHA256SUMS.sig`, a signature made with the AuTrade release key;
- its git commit in https://autrade.io/releases.json.

The release key's public part is at https://autrade.io/release-key.txt. Only
the release key holder has the private part. It is never on a server.

## Check a release

Linux or macOS:

```sh
tools/release/verify.sh RELEASE_DIR
```

Windows (PowerShell, in the release folder, with OpenSSH that comes with
Windows 10 and 11):

```powershell
Invoke-WebRequest https://autrade.io/release-key.txt -OutFile release-key.txt
cmd /c "ssh-keygen -Y verify -f release-key.txt -I AuTrade-release -n autrade-release -s SHA256SUMS.sig < SHA256SUMS"
Get-Content SHA256SUMS | ForEach-Object { $h, $f = $_ -split '  ', 2; if ((Get-FileHash $f -Algorithm SHA256).Hash -ne $h.ToUpper()) { "MISMATCH $f" } }
```

The `ssh-keygen` line prints `Good "autrade-release" signature`, and the last
line prints nothing when every file matches.

The signature line runs through `cmd /c` on purpose: a PowerShell pipe
(`Get-Content SHA256SUMS | ssh-keygen ...`) can change the file's bytes on
the way (line endings, text encoding), and then a good signature fails with
"incorrect signature". `cmd`'s `<` hands `ssh-keygen` the file exactly as it is.

## In the app

Settings shows one line under the version:

- **Official AuTrade build:** the page is on autrade.io and its commit is in
  releases.json.
- **This copy is not from autrade.io:** the page is served from another site.
  Use AuTrade only at autrade.io.
- The test site and a local preview say so. If releases.json can't be read,
  the line says the check could not be made.

A modified version can remove this check, so it protects people who open a
copy of the official site, not people who run a fork.

## Make a release

1. Build from a clean commit and put the release files in one folder.
2. `tools/release/make-sums.sh RELEASE_DIR`
3. The key holder signs, with the key that never leaves their computer:
   `ssh-keygen -Y sign -f <release key> -n autrade-release SHA256SUMS`
4. Add the commit to releases.json on the live site.
5. Publish the folder, `SHA256SUMS` and `SHA256SUMS.sig` together.

`tools/release/test-release.sh` tests steps 2 and 3 and the check with a
throwaway key.
