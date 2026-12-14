#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Entrypoint of the build snapshot image: rebuild the release tree from the
# inputs frozen in the image, with the tooling that built it. Needs nothing
# from the network. Signing is left out: the keys are never in the image.
#
# Usage: rebuild.sh [<output-dir>]          (default /out)
#        rebuild.sh --js [<output-dir>]
# Writes <output-dir>/nextcloud and <output-dir>/manifest.txt. With
# EXPECTED_MANIFEST set to a manifest file, exits 1 when the rebuild differs.
# With --js, builds every app's frontend offline from the npm cache in the
# image instead, compares it with the files the app commits and writes
# <output-dir>/js-report.tsv: app, status, changed files, added files.

set -euo pipefail

SNAPSHOT="${SNAPSHOT:-/snapshot}"
JS=false
if [ "${1:-}" = "--js" ]; then JS=true; shift; fi
OUT="${1:-/out}"
# shellcheck source=/dev/null
source "$SNAPSHOT/release.env"
export SOURCE_DATE_EPOCH

mkdir -p "$OUT"

if $JS; then
  : > "$OUT/js-report.tsv"
  shopt -s nullglob
  for src in "$SNAPSHOT"/sources/*/; do
    app=$(basename "$src")
    node=$(awk -F'\t' -v a="$app" '$1 == a { print $2 }' "$SNAPSHOT/js-toolchain.tsv")
    npm=$(awk -F'\t' -v a="$app" '$1 == a { print $3 }' "$SNAPSHOT/js-toolchain.tsv")
    result=$(JS_NODE="$node" JS_NPM="$npm" bash "$SNAPSHOT/tooling/.github/scripts/build-js.sh" "${src%/}" "$SNAPSHOT/npm-cache" --offline 2> "$OUT/js-$app.log")
    printf '%s' "$result" | sed '1d;$d' > "$OUT/js-$app.files"
    read -r status changed added <<< "$(printf '%s' "$result" | tail -1)"
    printf '%s\t%s\t%s\t%s\n' "$app" "$status" "$changed" "$added" | tee -a "$OUT/js-report.tsv"
  done
  exit 0
fi

rm -rf "$OUT/nextcloud"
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
