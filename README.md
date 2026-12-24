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

## How packages get here

A package enters this repository only after three checks: its build record
names the product's release workflow and the release tag, it installs in
clean Debian and Ubuntu containers, and its name does not belong to a file
already published. A published file is never replaced; a fix is a new
version.

Pre-release versions are not published here.

## License

Apache-2.0. See [LICENSE](LICENSE).
