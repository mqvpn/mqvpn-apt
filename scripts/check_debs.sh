#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Check every deb in a directory against the product table and the tag.
#
# Usage: check_debs.sh <repo> <tag> <dir>
set -euo pipefail

[ "$#" -eq 3 ] || { echo "Usage: $0 <repo> <tag> <dir>" >&2; exit 2; }
repo="$1" tag="$2" dir="$3"
# shellcheck source=scripts/products.sh
. "$(dirname "${BASH_SOURCE[0]}")/products.sh"
allowed="$(product_packages "$repo")"
version="${tag#v}"

shopt -s nullglob
debs=("$dir"/*.deb)
[ "${#debs[@]}" -gt 0 ] || { echo "no debs in $dir" >&2; exit 1; }

for deb in "${debs[@]}"; do
  name="$(basename "$deb")"
  pkg="$(dpkg-deb -f "$deb" Package)"
  ver="$(dpkg-deb -f "$deb" Version)"
  arch="$(dpkg-deb -f "$deb" Architecture)"
  case " $allowed " in
    *" $pkg "*) ;;
    *) echo "$name: Package '$pkg' is not one of $repo's ($allowed)" >&2; exit 1 ;;
  esac
  [ "$ver" = "$version" ] || { echo "$name: Version '$ver' is not the tag's ($version)" >&2; exit 1; }
  case " $ARCHES " in
    *" $arch "*) ;;
    *) echo "$name: Architecture '$arch' is not one of ($ARCHES)" >&2; exit 1 ;;
  esac
  [ "$name" = "${pkg}_${ver}_${arch}.deb" ] \
    || { echo "$name: file name is not ${pkg}_${ver}_${arch}.deb" >&2; exit 1; }
  echo "checked $name"
done
