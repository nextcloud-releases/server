#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Entrypoint of the build snapshot image: rebuild the release tree from the
# inputs frozen in the image, with the tooling that built it. Needs nothing
# from the network. Signing is left out: the keys are never in the image.
#
# Usage: rebuild.sh [<output-dir>]      (default /out)
# Writes <output-dir>/nextcloud and <output-dir>/manifest.txt. With
# EXPECTED_MANIFEST set to a manifest file, exits 1 when the rebuild differs.

set -euo pipefail

SNAPSHOT="${SNAPSHOT:-/snapshot}"
OUT="${1:-/out}"
# shellcheck source=/dev/null
source "$SNAPSHOT/release.env"
export SOURCE_DATE_EPOCH

rm -rf "$OUT/nextcloud"
mkdir -p "$OUT"
bash "$SNAPSHOT/tooling/.github/scripts/build-tree.sh" "$SNAPSHOT/input" "$OUT/nextcloud" "$CHANNEL" "$BRANCH" > /dev/null
bash "$SNAPSHOT/tooling/.github/scripts/tree-manifest.sh" "$OUT/nextcloud" > "$OUT/manifest.txt"
echo "Rebuilt ${TAG}: $(wc -l < "$OUT/manifest.txt") entries in $OUT/nextcloud"

if [ -n "${EXPECTED_MANIFEST:-}" ]; then
  if diff -u "$EXPECTED_MANIFEST" "$OUT/manifest.txt" > "$OUT/manifest.diff"; then
    echo "Identical to the release build"
  else
    echo "Differs from the release build:" >&2
    head -50 "$OUT/manifest.diff" >&2
    exit 1
  fi
fi
