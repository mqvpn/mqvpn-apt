#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Copy the repository tree to or from the R2 bucket.
#
# Usage: upload.sh <root>               publish <root>
#        upload.sh --fetch-pool <root>  download the bucket's pool into <root>/pool
# Env:   R2_ACCOUNT_ID, R2_ACCESS_KEY_ID, R2_SECRET_ACCESS_KEY, R2_BUCKET
set -euo pipefail

fetch=0
if [ "${1:-}" = "--fetch-pool" ]; then fetch=1; shift; fi
[ "$#" -eq 1 ] || { echo "Usage: $0 [--fetch-pool] <root>" >&2; exit 2; }
root="$1"

: "${R2_BUCKET:?R2_BUCKET env required}"
: "${R2_ACCOUNT_ID:?R2_ACCOUNT_ID env required}"
: "${R2_ACCESS_KEY_ID:?R2_ACCESS_KEY_ID env required}"
: "${R2_SECRET_ACCESS_KEY:?R2_SECRET_ACCESS_KEY env required}"
export AWS_ACCESS_KEY_ID="$R2_ACCESS_KEY_ID"
export AWS_SECRET_ACCESS_KEY="$R2_SECRET_ACCESS_KEY"
export AWS_DEFAULT_REGION=auto
s3() { aws s3 "$@" --endpoint-url "https://${R2_ACCOUNT_ID}.r2.cloudflarestorage.com"; }
bucket="s3://${R2_BUCKET}"

if [ "$fetch" = 1 ]; then
  mkdir -p "$root/pool/main"
  s3 sync "$bucket/pool" "$root/pool"
  exit 0
fi

dist="$root/dists/stable"
[ -f "$dist/InRelease" ] || { echo "no InRelease in $dist: build the index first" >&2; exit 1; }

# Order matters: a client must never see an index that names a deb which
# is not there yet. Debs first, then the index, and InRelease (the file
# apt fetches first) last.
# shortcut: between the dists/ uploads a client can see a hash mismatch
# for a few seconds and succeeds on retry; add by-hash if users report it.
s3 sync "$root/pool" "$bucket/pool" --size-only \
  --cache-control "public, max-age=31536000, immutable"
s3 cp "$root/mqvpn-archive-keyring.gpg" "$bucket/mqvpn-archive-keyring.gpg" --cache-control no-cache
s3 cp "$root/dists" "$bucket/dists" --recursive --exclude '*/InRelease' --cache-control no-cache
s3 cp "$dist/InRelease" "$bucket/dists/stable/InRelease" --cache-control no-cache
echo "published to ${bucket}"
