#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Download the debs of a product release and verify that the product's
# release workflow built each one from that tag.
#
# Usage: fetch_release.sh <repo> <tag> <outdir>
# Needs: gh (GH_TOKEN in CI), curl
set -euo pipefail

[ "$#" -eq 3 ] || { echo "Usage: $0 <repo> <tag> <outdir>" >&2; exit 2; }
repo="$1" tag="$2" out="$3"
# shellcheck source=scripts/products.sh
. "$(dirname "${BASH_SOURCE[0]}")/products.sh"
owner="$(product_owner "$repo")"

case "$tag" in
  *-*) echo "$tag is a pre-release tag; pre-releases are not published to apt" >&2; exit 1 ;;
  v[0-9]*) ;;
  *) echo "$tag is not a release tag (expected vX.Y.Z)" >&2; exit 1 ;;
esac

mkdir -p "$out"
urls="$(gh api "repos/$owner/$repo/releases/tags/$tag" \
  --jq '.assets[] | select(.name | endswith(".deb")) | .browser_download_url')"
[ -n "$urls" ] || { echo "release $owner/$repo $tag has no debs" >&2; exit 1; }

while IFS= read -r url; do
  deb="$out/$(basename "$url")"
  curl -fsSL -o "$deb" "$url"
  # --source-ref tells vX.Y.Z from vX.Y.Z-rc1: both build a deb versioned X.Y.Z.
  gh attestation verify "$deb" --repo "$owner/$repo" \
    --signer-workflow "$owner/$repo/.github/workflows/release.yml" \
    --source-ref "refs/tags/$tag" >/dev/null
  echo "verified $(basename "$deb")"
done <<<"$urls"
