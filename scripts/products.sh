# SPDX-License-Identifier: Apache-2.0
# Copyright (c) 2026 mp0rta and mqvpn contributors
# Which repository may publish which package. Sourced by the other scripts.
# This is the only place a product's owner and release workflow are written.
# shellcheck shell=bash

# shellcheck disable=SC2034  # used by the scripts that source this file
ARCHES="amd64 arm64"
SUITE=stable
COMPONENT=main

product_owner() {
  case "$1" in
    mqvpn | mqvpn-desktop) echo mqvpn ;;
    *) echo "unknown product: $1" >&2; return 1 ;;
  esac
}

# The workflow file, under .github/workflows/ of the product's repository,
# that builds its release. A deb built by any other workflow is refused.
product_workflow() {
  case "$1" in
    mqvpn) echo release.yml ;;
    mqvpn-desktop) echo build.yml ;;
    *) echo "unknown product: $1" >&2; return 1 ;;
  esac
}

product_packages() {
  case "$1" in
    mqvpn) echo "mqvpn mqvpn-server mqvpn-dev" ;;
    mqvpn-desktop) echo "mqvpn-desktop" ;;
    *) echo "unknown product: $1" >&2; return 1 ;;
  esac
}
