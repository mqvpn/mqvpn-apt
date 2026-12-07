#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Runs as root inside a Debian or Ubuntu container. Adds the staged
# repository the way the README tells users to, then installs every
# package it offers for this architecture.
#
# Usage: smoke_test.sh <root>     (<root> mounted read-only)
set -eu

root="$1"
arch="$(dpkg --print-architecture)"
packages="$root/dists/stable/main/binary-$arch/Packages"

install -m 644 "$root/mqvpn-archive-keyring.gpg" /usr/share/keyrings/mqvpn-archive-keyring.gpg
cat >/etc/apt/sources.list.d/mqvpn.sources <<SRC
Types: deb
URIs: file://$root
Suites: stable
Components: main
Signed-By: /usr/share/keyrings/mqvpn-archive-keyring.gpg
SRC

# apt-get update exits 0 on a bad signature and only warns; make it fail.
apt-get update -o APT::Update::Error-Mode=any

names="$(awk '/^Package:/ {print $2}' "$packages" | sort -u)"
[ -n "$names" ] || { echo "no packages for $arch in the index" >&2; exit 1; }
# shellcheck disable=SC2086  # one argument per package name
DEBIAN_FRONTEND=noninteractive apt-get install -y $names

for name in $names; do
  newest=""
  # shellcheck disable=SC2013  # a version never contains whitespace
  for v in $(awk -v n="$name" '/^Package:/ {p=$2} /^Version:/ && p==n {print $2}' "$packages"); do
    if [ -z "$newest" ] || dpkg --compare-versions "$v" gt "$newest"; then newest="$v"; fi
  done
  got="$(dpkg-query -W -f '${Version}' "$name")"
  [ "$got" = "$newest" ] || { echo "$name: installed $got, newest in the index is $newest" >&2; exit 1; }
  echo "$name $got installed"
done
