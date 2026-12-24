# mqvpn apt repository

This repository builds the apt repository at `https://apt.mqvpn.org`.
It serves the Debian packages of [mqvpn](https://github.com/mqvpn/mqvpn)
(`mqvpn`, `mqvpn-server`, `mqvpn-dev`) for amd64 and arm64, and of
[mqvpn-desktop](https://github.com/mqvpn/mqvpn-desktop) for amd64.

The packages themselves are built and released in those two repositories.
Nothing is built here.

## Install from the repository

```sh
sudo curl -fsSLo /usr/share/keyrings/mqvpn-archive-keyring.gpg \
  https://apt.mqvpn.org/mqvpn-archive-keyring.gpg
sudo tee /etc/apt/sources.list.d/mqvpn.sources <<'EOF'
Types: deb
URIs: https://apt.mqvpn.org
Suites: stable
Components: main
Signed-By: /usr/share/keyrings/mqvpn-archive-keyring.gpg
EOF
sudo apt update
sudo apt install mqvpn            # or mqvpn-server, mqvpn-desktop
```

After this, `sudo apt upgrade` updates the packages together with the rest
of the system.

Supported systems:

| | amd64 | arm64 |
|---|---|---|
| Ubuntu | 22.04 and later | 24.04 and later |
| Debian | 12 and later | 13 and later |

`mqvpn-desktop` is built for amd64 only.

## Signing key

The repository is signed with a key used for nothing else.

```
Fingerprint: 3A357E99EB8BC913B8B89BC94D9C89F916E9ECA7
```

Check the downloaded file against it:

```sh
gpg --show-keys /usr/share/keyrings/mqvpn-archive-keyring.gpg
```

The same file is in this repository at `keys/mqvpn-archive-keyring.gpg`.

## Checking where a package was built

Every package is built by its product's release workflow on GitHub, which
records where and from which tag it was built. Before a package enters this
repository, that record is checked. You can repeat the check:

```sh
apt download mqvpn
gh attestation verify mqvpn_*.deb --repo mqvpn/mqvpn
```

mqvpn 0.23.0 and earlier were built before the repository moved to the
`mqvpn` organization; check those with `--owner mp0rta` instead.

## For maintainers

### Releasing mqvpn

1. Tag, release workflow and release notes as before.
2. For a stable tag: here, Actions → Publish → Run workflow with
   `repo = mqvpn` and the tag. This step sits beside the AUR and Homebrew
   updates.

### Releasing mqvpn-desktop

1. Set the version in `package.json`, `src-tauri/Cargo.toml` and
   `src-tauri/tauri.conf.json`, merge, and tag `vX.Y.Z`.
2. Edit the release notes.
3. Here: Actions → Publish → Run workflow with `repo = mqvpn-desktop` and
   the tag.

mqvpn-desktop carries its own copy of the mqvpn program and does not need
the `mqvpn` package, so the two can be published in any order.

### What Publish does

It downloads the release's packages, checks that the product's release
workflow built them from that tag, adds them, signs the index, installs
every package in clean Debian and Ubuntu containers on both architectures,
and only then uploads.

- Pre-release tags (`v1.2.3-rc1`) are refused.
- Tags built before the products moved to the `mqvpn` organization (mqvpn
  v0.23.0 and earlier) are refused: their build record names the old owner.
- mqvpn-desktop v0.2.1 and earlier are refused: they have no build record.
- Start one run, wait for it, then start the next. GitHub keeps only one
  waiting run and cancels an older one.
- Never use "Re-run jobs" on a Publish run. A re-run does not upload;
  start a new run with the same inputs instead.
- If the upload job fails, start a new run at once. Until it finishes,
  `apt update` can fail for users.
- `dry_run` does everything except the upload.

### Withdrawing a version

Delete its files under `pool/main/` in the R2 bucket, then run Publish with
an empty tag. The index is rebuilt from what is left. Users who already
installed that version keep it.

A published file is never replaced: Publish refuses a package with the name
of a published one and different contents. Release a new version instead.

### Layout

| Path | Purpose |
|---|---|
| `scripts/products.sh` | which repository may publish which package |
| `scripts/fetch_release.sh` | download a release, verify where it was built |
| `scripts/check_debs.sh` | package name, version, architecture |
| `scripts/add_to_pool.sh` | add to the pool, never replace |
| `scripts/build_index.sh` | build and sign the index |
| `scripts/smoke_test.sh` | install everything in a container |
| `scripts/upload.sh` | copy to and from R2 |
| `tests/run.sh` | tests for the above with fake packages and a throwaway key |

The signing key and the R2 token are secrets of the `publish` environment,
which only runs from `main`.

## License

Apache-2.0. See [LICENSE](LICENSE).
