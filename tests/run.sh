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
eq "owner of mqvpn" "$(product_owner mqvpn)" "mp0rta"
eq "packages of mqvpn" "$(product_packages mqvpn)" "mqvpn mqvpn-server mqvpn-dev"
eq "packages of mqvpn-desktop" "$(product_packages mqvpn-desktop)" "mqvpn-desktop"
refuses "unknown product" "unknown product: xquic" product_owner xquic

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
refuses "fetch for an unknown product" "unknown product: xquic" "$S/fetch_release.sh" xquic v1.2.3 "$T/f3"
