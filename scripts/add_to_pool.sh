#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Copy new debs into <root>/pool/main. A published file never changes:
# the same name with other bytes is refused, and then nothing is copied.
#
# Usage: add_to_pool.sh <newdir> <root>
set -euo pipefail

[ "$#" -eq 2 ] || { echo "Usage: $0 <newdir> <root>" >&2; exit 2; }
new="$1" pool="$2/pool/main"
mkdir -p "$pool"

shopt -s nullglob
for deb in "$new"/*.deb; do
  name="$(basename "$deb")"
  if [ -e "$pool/$name" ] && ! cmp -s "$deb" "$pool/$name"; then
    echo "refusing to replace $name: published bytes differ" >&2
    exit 1
  fi
done
for deb in "$new"/*.deb; do
  name="$(basename "$deb")"
  if [ -e "$pool/$name" ]; then
    echo "already published: $name"
  else
    cp "$deb" "$pool/$name"
    echo "added $name"
  fi
done
