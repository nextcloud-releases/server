#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Print a sorted manifest of a tree: one line per file with its mode and
# sha256, one per symlink with its target. Two trees are the same release
# when their manifests are equal.
#
# Usage: tree-manifest.sh <dir>

set -euo pipefail

cd "${1:?Usage: tree-manifest.sh <dir>}"
export LC_ALL=C
{
  # Same order on both sides of paste: sorted by path, one hashing pass.
  paste -d' ' \
    <(find . -type f -printf '%P\n' | sort | while IFS= read -r f; do stat -c 'f %a' -- "$f"; done) \
    <(find . -type f -printf '%P\0' | sort -z | xargs -0 -r sha256sum -- | sed -E 's/^\\?([0-9a-f]+)  /\1 /')
  find . -type l -printf 'l %P -> %l\n'
} | sort
