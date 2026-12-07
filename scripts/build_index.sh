#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Rebuild and sign the apt index of <root> from everything in <root>/pool.
# The pool is the only state: dists/ is thrown away and written again.
#
# Usage: build_index.sh <root>
# Env:   KEYRING  public keyring users install (default keys/mqvpn-archive-keyring.gpg)
#        GNUPGHOME must hold the secret signing key
set -euo pipefail

[ "$#" -eq 1 ] || { echo "Usage: $0 <root>" >&2; exit 2; }
here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/products.sh
. "$here/products.sh"
keyring="$(realpath "${KEYRING:-$here/../keys/mqvpn-archive-keyring.gpg}")"
cd "$1"

shopt -s nullglob
debs=(pool/"$COMPONENT"/*.deb)
[ "${#debs[@]}" -gt 0 ] || { echo "pool is empty: refusing to publish an empty index" >&2; exit 1; }

# The first key we hold secret material for and that can sign. ("#" in
# field 15 marks a key whose secret part is not here: the offline primary.)
signer="$(gpg --list-secret-keys --with-colons --with-subkey-fingerprints | awk -F: '
  ($1=="sec" || $1=="ssb") { want = ($12 ~ /s/ && $15 != "#") }
  $1=="fpr" && want { print $10; exit }')"
published="$(gpg --show-keys --with-colons --with-subkey-fingerprints "$keyring" | awk -F: '$1=="fpr"{print $10}')"
case $'\n'"$published"$'\n' in
  *$'\n'"${signer:-none}"$'\n'*) ;;
  *) echo "signing key is not in $keyring (have: ${signer:-none})" >&2; exit 1 ;;
esac

dist="dists/$SUITE"
rm -rf dists
for arch in $ARCHES; do
  dir="$dist/$COMPONENT/binary-$arch"
  mkdir -p "$dir"
  apt-ftparchive --arch "$arch" packages "pool/$COMPONENT" >"$dir/Packages"
  gzip -9nk "$dir/Packages"
done

release="$(mktemp)"
apt-ftparchive \
  -o APT::FTPArchive::Release::Origin=mqvpn \
  -o APT::FTPArchive::Release::Label=mqvpn \
  -o APT::FTPArchive::Release::Suite="$SUITE" \
  -o APT::FTPArchive::Release::Codename="$SUITE" \
  -o APT::FTPArchive::Release::Components="$COMPONENT" \
  -o APT::FTPArchive::Release::Architectures="$ARCHES" \
  release "$dist" >"$release"
install -m 644 "$release" "$dist/Release"
rm -f "$release"

gpg --batch --yes --local-user "$signer!" --clearsign -o "$dist/InRelease" "$dist/Release"
gpg --batch --yes --local-user "$signer!" --armor --detach-sign -o "$dist/Release.gpg" "$dist/Release"
install -m 644 "$keyring" mqvpn-archive-keyring.gpg
echo "indexed ${#debs[@]} debs, signed by $signer"
