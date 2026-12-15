#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Build an app's frontend from its sources and compare the result with the
# files the app commits. Runs in the fetch job (online, filling the npm cache)
# and in the snapshot image (offline, from that cache).
#
# Usage: build-js.sh <source-dir> <npm-cache-dir> [--offline]
# Node and npm come from js-toolchain.sh, as the app's engines ask; offline,
# JS_NODE and JS_NPM must name versions already installed.
# <source-dir> is a plain export of the app's tracked files (git archive), so
# npm scripts never see a token. It is built in a copy; the export stays as is.
# Prints "toolchain node <x> npm <y>" first and "<status> <changed> <added>" on
# the last line, status being identical, different, skipped or failed; the
# changed files come in between.

set -uo pipefail

SRC="${1:?Usage: build-js.sh <source-dir> <npm-cache-dir> [--offline]}"
CACHE="${2:?Missing npm cache dir}"
OFFLINE="${3:-}"

pkg="$SRC/package.json"
if [ ! -f "$pkg" ] || [ ! -f "$SRC/package-lock.json" ] || [ "$(jq -r '.scripts.build // empty' "$pkg")" = "" ]; then
  echo "skipped 0 0"; exit 0
fi

# Offline, JS_NODE and JS_NPM name the exact versions the online build used.
# shellcheck source=js-toolchain.sh
. "$(dirname "$0")/js-toolchain.sh"
# Not in $( ): js_toolchain puts Node and npm on PATH, which a subshell loses.
TC=$(mktemp)
if ! js_toolchain "$pkg" "${JS_NODE:-}" "${JS_NPM:-}" > "$TC"; then
  rm -f "$TC"; echo "failed 0 0"; exit 0
fi
cat "$TC"; rm -f "$TC"

WORK=$(mktemp -d)
trap 'rm -rf "$WORK"' EXIT
cp -a "$SRC/." "$WORK/"
export HOME="$WORK/.home" npm_config_cache="$CACHE" npm_config_audit=false npm_config_fund=false npm_config_update_notifier=false
mkdir -p "$HOME"
ARGS=()
[ "$OFFLINE" = "--offline" ] && ARGS+=(--offline)
if ! ( cd "$WORK" && npm ci "${ARGS[@]}" >&2 && npm run build >&2 ); then
  echo "failed 0 0"; exit 0
fi
rm -rf "$WORK/node_modules" "$WORK/.home"

# Changed: committed files the build wrote differently. Added: build output
# the app does not commit. Removed files do not count, builds only write.
changed=0; added=0
while IFS= read -r -d '' f; do
  rel=${f#"$WORK"/}
  if [ ! -e "$SRC/$rel" ]; then
    echo "added $rel"; added=$((added + 1))
  elif ! cmp -s "$f" "$SRC/$rel"; then
    echo "changed $rel"; changed=$((changed + 1))
  fi
done < <(find "$WORK" -type f -print0 | sort -z)

if [ $changed -eq 0 ] && [ $added -eq 0 ]; then status=identical; else status=different; fi
echo "$status $changed $added"
