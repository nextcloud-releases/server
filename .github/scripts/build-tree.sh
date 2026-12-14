#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Turn fetched components into the release tree: assemble, remove dev files,
# rewrite version.php. The build job and the snapshot image's rebuild both run
# this, so the two cannot drift apart. Signing and packaging come after.
#
# Usage: build-tree.sh <build-dir> <output-dir> <channel> <branch>
# Honours SOURCE_DATE_EPOCH (version.php) and DEV_FILES_REPORT (clean-dev-files.sh).

set -euo pipefail

BUILD="${1:?Usage: build-tree.sh <build-dir> <output-dir> <channel> <branch>}"
OUTPUT="${2:?Missing output directory}"
CHANNEL="${3:?Missing channel}"
BRANCH="${4:?Missing branch}"
SCRIPTS="$(cd "$(dirname "$0")" && pwd)"

bash "$SCRIPTS/assemble.sh" "$BUILD" "$OUTPUT"

# All app dirs (bundled apps and server's own), plus core/ and settings/.
shopt -s nullglob
for dir in "$OUTPUT"/apps/*/ "$OUTPUT/core/" "$OUTPUT/settings/"; do
  [ -d "$dir" ] || continue
  bash "$SCRIPTS/clean-dev-files.sh" "$dir"
done
shopt -u nullglob

bash "$SCRIPTS/update-version-php.sh" "$OUTPUT" "$CHANNEL" "$BRANCH"
