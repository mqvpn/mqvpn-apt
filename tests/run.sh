#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Runs the publish scripts against fake debs and a throwaway signing key.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
S="$ROOT/scripts"
T="$(mktemp -d)"
trap 'rm -rf "$T"' EXIT

fail() { echo "FAIL $*" >&2; exit 1; }
ok() { echo "ok $1"; }
# passes <name> <cmd...>: the command must succeed
passes() { local n="$1"; shift; "$@" >"$T/out" 2>&1 || { cat "$T/out" >&2; fail "$n"; }; ok "$n"; }
# refuses <name> <text> <cmd...>: the command must fail and print <text>
refuses() {
  local n="$1" want="$2"; shift 2
  if "$@" >"$T/out" 2>&1; then cat "$T/out" >&2; fail "$n: succeeded"; fi
  grep -F -- "$want" "$T/out" >/dev/null || { cat "$T/out" >&2; fail "$n: no '$want'"; }
  ok "$n"
}
eq() { [ "$2" = "$3" ] || fail "$1: got '$2', want '$3'"; ok "$1"; }

# make_deb <dir> <package> <version> <arch> [depends] [filename]
make_deb() {
  local dir="$1" pkg="$2" ver="$3" arch="$4" dep="${5:-}" name="${6:-$2_$3_$4.deb}"
  local w; w="$(mktemp -d -p "$T")"
  mkdir -p "$w/DEBIAN" "$dir"
  {
    echo "Package: $pkg"; echo "Version: $ver"; echo "Architecture: $arch"
    echo "Maintainer: test <test@example.invalid>"; echo "Description: test package"
    [ -z "$dep" ] || echo "Depends: $dep"
  } >"$w/DEBIAN/control"
  dpkg-deb --build --root-owner-group "$w" "$dir/$name" >/dev/null
}

# --- product table
# shellcheck source=scripts/products.sh
. "$S/products.sh"
eq "owner of mqvpn" "$(product_owner mqvpn)" "mqvpn"
eq "packages of mqvpn" "$(product_packages mqvpn)" "mqvpn mqvpn-server mqvpn-dev"
eq "packages of mqvpn-desktop" "$(product_packages mqvpn-desktop)" "mqvpn-desktop"
refuses "unknown product" "unknown product: xquic" product_owner xquic
eq "release workflow of mqvpn" "$(product_workflow mqvpn)" "release.yml"
eq "release workflow of mqvpn-desktop" "$(product_workflow mqvpn-desktop)" "build.yml"
refuses "release workflow of an unknown product" "unknown product: xquic" product_workflow xquic

# --- check_debs.sh
D="$T/rel"; make_deb "$D" mqvpn 1.2.3 amd64
passes "accepts a product's own package" "$S/check_debs.sh" mqvpn v1.2.3 "$D"
refuses "another product's package name" "Package" "$S/check_debs.sh" mqvpn-desktop v1.2.3 "$D"
refuses "version differs from the tag" "Version" "$S/check_debs.sh" mqvpn v1.2.4 "$D"
D="$T/armhf"; make_deb "$D" mqvpn 1.2.3 armhf
refuses "architecture outside amd64 arm64" "Architecture" "$S/check_debs.sh" mqvpn v1.2.3 "$D"
D="$T/renamed"; make_deb "$D" mqvpn 1.2.3 amd64 "" x.deb
refuses "file name differs from the control fields" "file name" "$S/check_debs.sh" mqvpn v1.2.3 "$D"
mkdir "$T/none"
refuses "directory without debs" "no debs" "$S/check_debs.sh" mqvpn v1.2.3 "$T/none"

# --- fetch_release.sh argument handling (no network)
refuses "pre-release tag" "pre-release" "$S/fetch_release.sh" mqvpn v1.2.3-rc1 "$T/f1"
refuses "tag without v" "not a release tag" "$S/fetch_release.sh" mqvpn 1.2.3 "$T/f2"
refuses "tag with a path in it" "not a release tag" "$S/fetch_release.sh" mqvpn "v1.2.3/../v1.2.3" "$T/f4"
refuses "tag with a query in it" "not a release tag" "$S/fetch_release.sh" mqvpn "v1.2.3?per_page=1" "$T/f5"
refuses "fetch for an unknown product" "unknown product: xquic" "$S/fetch_release.sh" xquic v1.2.3 "$T/f3"

# --- fetch_release.sh: what it asks GitHub to verify (stand-ins for gh and curl; no network)
F="$T/fake"; mkdir "$F"
cat >"$F/gh" <<'EOF'
#!/bin/sh
# "api" lists one deb; "attestation verify" records its arguments and
# fails when FAKE_VERIFY_FAILS is set.
case "$1" in
  api) echo "https://example.invalid/dl/$FAKE_DEB" ;;
  attestation) echo "$*" >>"$FAKE_LOG"; [ -z "${FAKE_VERIFY_FAILS:-}" ] ;;
esac
EOF
cat >"$F/curl" <<'EOF'
#!/bin/sh
# called as: curl -fsSL -o <file> <url>
: >"$3"
EOF
chmod +x "$F/gh" "$F/curl"
fetch() { FAKE_LOG="$T/gh.log" PATH="$F:$PATH" "$S/fetch_release.sh" "$@"; }
verify_args() { sed -n 's/^attestation verify [^ ]* //p' "$T/gh.log"; }

: >"$T/gh.log"; FAKE_DEB=mqvpn_1.2.3_amd64.deb fetch mqvpn v1.2.3 "$T/v1" >/dev/null
eq "mqvpn must come from its release.yml at the tag" "$(verify_args)" \
  "--repo mqvpn/mqvpn --signer-workflow mqvpn/mqvpn/.github/workflows/release.yml --source-ref refs/tags/v1.2.3"
: >"$T/gh.log"; FAKE_DEB=mqvpn-desktop_1.2.3_amd64.deb fetch mqvpn-desktop v1.2.3 "$T/v2" >/dev/null
eq "mqvpn-desktop must come from its build.yml at the tag" "$(verify_args)" \
  "--repo mqvpn/mqvpn-desktop --signer-workflow mqvpn/mqvpn-desktop/.github/workflows/build.yml --source-ref refs/tags/v1.2.3"
if FAKE_VERIFY_FAILS=1 FAKE_DEB=mqvpn_1.2.3_amd64.deb fetch mqvpn v1.2.3 "$T/v3" >"$T/out" 2>&1; then
  fail "a deb without a valid build record: succeeded"
fi
if grep -F "verified" "$T/out" >/dev/null; then fail "a deb without a valid build record was reported as verified"; fi
ok "a deb without a valid build record is refused"

# --- add_to_pool.sh
R="$T/root"; N="$T/new"; make_deb "$N" mqvpn 1.0.0 amd64
passes "adds a new deb to the pool" "$S/add_to_pool.sh" "$N" "$R"
[ -f "$R/pool/main/mqvpn_1.0.0_amd64.deb" ] || fail "deb is not in pool/main"
touch -d '2020-01-01' "$R/pool/main/mqvpn_1.0.0_amd64.deb"
passes "same deb again is a no-op" "$S/add_to_pool.sh" "$N" "$R"
eq "pooled file was not rewritten" "$(date -r "$R/pool/main/mqvpn_1.0.0_amd64.deb" +%Y)" "2020"
before="$(sha256sum <"$R/pool/main/mqvpn_1.0.0_amd64.deb")"
N2="$T/new2"; make_deb "$N2" mqvpn 1.0.0 amd64 "libc6"; make_deb "$N2" mqvpn-dev 1.0.0 amd64
refuses "published bytes never change" "refusing to replace mqvpn_1.0.0_amd64.deb" "$S/add_to_pool.sh" "$N2" "$R"
eq "pooled file kept its bytes" "$(sha256sum <"$R/pool/main/mqvpn_1.0.0_amd64.deb")" "$before"
[ ! -e "$R/pool/main/mqvpn-dev_1.0.0_amd64.deb" ] || fail "a refused run still copied a deb"
ok "a refused run copies nothing"

# --- build_index.sh (throwaway keys; never the real one)
# new_key <homedir> <keyring-out>: certify-only primary + signing subkey, as in production
new_key() {
  mkdir -m 700 "$1"
  gpg --homedir "$1" --batch --quiet --no-auto-check-trustdb --passphrase '' --quick-generate-key "test $1" ed25519 cert never
  local fpr; fpr="$(gpg --homedir "$1" --list-keys --with-colons | awk -F: '$1=="fpr"{print $10; exit}')"
  gpg --homedir "$1" --batch --quiet --no-auto-check-trustdb --passphrase '' --quick-add-key "$fpr" ed25519 sign 3y
  gpg --homedir "$1" --export "$fpr" >"$2"
}
new_key "$T/gpg" "$T/keyring.gpg"
new_key "$T/gpg-other" "$T/other.gpg"
export GNUPGHOME="$T/gpg" KEYRING="$T/keyring.gpg"

R="$T/idx"; N="$T/idxnew"
for a in amd64 arm64; do make_deb "$N" mqvpn 1.0.0 "$a"; make_deb "$N" mqvpn 1.1.0 "$a"; done
make_deb "$N" mqvpn-desktop 0.5.0 amd64 "mqvpn (>= 1.1.0)"
"$S/add_to_pool.sh" "$N" "$R" >/dev/null
passes "builds the index" "$S/build_index.sh" "$R"
DS="$R/dists/stable"
passes "InRelease is signed by the keyring's key" gpgv --keyring "$KEYRING" "$DS/InRelease"
passes "Release.gpg is signed by the keyring's key" gpgv --keyring "$KEYRING" "$DS/Release.gpg" "$DS/Release"
eq "amd64 stanzas" "$(grep -c '^Package:' "$DS/main/binary-amd64/Packages")" "3"
eq "arm64 stanzas" "$(grep -c '^Package:' "$DS/main/binary-arm64/Packages")" "2"
eq "every Filename is under pool/main" "$(grep '^Filename:' "$DS"/main/binary-*/Packages | grep -vc ': pool/main/' || true)" "0"
sum="$(sha256sum <"$DS/main/binary-amd64/Packages.gz" | cut -d' ' -f1)"
grep -F "$sum" "$DS/Release" >/dev/null || fail "Release does not list Packages.gz's sha256"
ok "Release lists Packages.gz's sha256"
passes "Release names the suite" grep -x "Suite: stable" "$DS/Release"
passes "Release names both architectures" grep -x "Architectures: amd64 arm64" "$DS/Release"
cmp -s "$KEYRING" "$R/mqvpn-archive-keyring.gpg" || fail "keyring was not copied to the root"
ok "keyring is served from the root"

# CI holds only the signing subkey; the primary stays offline.
mkdir -m 700 "$T/gpg-ci"
gpg --homedir "$T/gpg" --batch --export-secret-subkeys | gpg --homedir "$T/gpg-ci" --batch --quiet --import
passes "signs with the subkey alone" env GNUPGHOME="$T/gpg-ci" "$S/build_index.sh" "$R"
passes "subkey-only signature verifies" gpgv --keyring "$KEYRING" "$DS/InRelease"

mkdir -p "$T/empty/pool/main"
refuses "empty pool" "pool is empty" "$S/build_index.sh" "$T/empty"
rm -rf "$R/dists"
refuses "secret key is not the published one" "signing key is not in" env KEYRING="$T/other.gpg" "$S/build_index.sh" "$R"
[ ! -e "$DS/InRelease" ] || fail "signed with a key users do not have"
ok "nothing is signed with an unpublished key"

# --- upload.sh (no network: only that it refuses to run half-configured)
refuses "upload without credentials" "R2_BUCKET" env -u R2_BUCKET "$S/upload.sh" "$R"
refuses "upload of a tree without an index" "no InRelease" env R2_ACCOUNT_ID=x R2_ACCESS_KEY_ID=x R2_SECRET_ACCESS_KEY=x R2_BUCKET=x "$S/upload.sh" "$T/empty"

# --- smoke_test.sh (needs docker; installs from the staged tree like a user would)
if ! docker info >/dev/null 2>&1; then
  echo "SKIPPED install tests: docker is not available"
  exit 0
fi
IMAGE="${SMOKE_IMAGE:-debian:12}"
chmod 755 "$T"   # apt's sandbox user must be able to read the mounted tree
smoke() { docker run --rm -v "$1:/repo:ro" -v "$S:/s:ro" "$IMAGE" /s/smoke_test.sh /repo; }
"$S/build_index.sh" "$R" >/dev/null 2>&1
passes "installs every package at its newest version" smoke "$R"
grep -F "mqvpn 1.1.0 installed" "$T/out" >/dev/null || fail "did not install mqvpn 1.1.0"
ok "newest mqvpn was chosen"

B="$T/unsat"; N="$T/unsatnew"
make_deb "$N" mqvpn 1.1.0 amd64; make_deb "$N" mqvpn-desktop 0.6.0 amd64 "mqvpn (>= 2.0.0)"
"$S/add_to_pool.sh" "$N" "$B" >/dev/null; "$S/build_index.sh" "$B" >/dev/null 2>&1
refuses "a Depends the repository cannot satisfy" "mqvpn-desktop" smoke "$B"

gpg --homedir "$T/gpg-other" --batch --yes --clearsign -o "$R/dists/stable/InRelease" "$R/dists/stable/Release"
refuses "an index signed by another key" "InRelease" smoke "$R"
