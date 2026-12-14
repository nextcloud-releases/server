#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Write the Dockerfile of a build snapshot image for the context prepared by
# the snapshot job: input/ (fetched components), sources/ and npm-cache/ (the
# frontend inputs), tooling/ (this repository at the release commit) and
# release.env. Each component and each app gets its own layer, so a patch
# release only uploads what changed.
#
# Usage: snapshot-dockerfile.sh <context-dir> > <context-dir>/Dockerfile

set -euo pipefail

CTX="${1:?Usage: snapshot-dockerfile.sh <context-dir>}"

cat <<'HEAD'
# syntax=docker/dockerfile:1
ARG PHP_VERSION
FROM composer:2 AS composer
FROM node:24-bookworm-slim AS node

FROM php:${PHP_VERSION}-cli-bookworm
RUN apt-get update \
 && apt-get install -y --no-install-recommends bzip2 git jq unzip zip \
 && rm -rf /var/lib/apt/lists/*
COPY --from=composer /usr/bin/composer /usr/local/bin/composer
COPY --from=node /usr/local/bin/node /usr/local/bin/node
COPY --from=node /usr/local/lib/node_modules /usr/local/lib/node_modules
RUN ln -s ../lib/node_modules/npm/bin/npm-cli.js /usr/local/bin/npm \
 && ln -s ../lib/node_modules/npm/bin/npx-cli.js /usr/local/bin/npx
HEAD

for part in server 3rdparty updater example-files docs; do
  if [ -d "$CTX/input/$part" ]; then
    echo "COPY input/$part /snapshot/input/$part"
  fi
done
for app in "$CTX"/input/apps/*/; do
  id=$(basename "$app")
  echo "COPY input/apps/$id /snapshot/input/apps/$id"
done

for src in "$CTX"/sources/*/; do
  [ -d "$src" ] || continue
  id=$(basename "$src")
  echo "COPY sources/$id /snapshot/sources/$id"
done
if [ -n "$(ls -A "$CTX/npm-cache" 2>/dev/null)" ]; then
  echo "COPY npm-cache /snapshot/npm-cache"
fi

cat <<'TAIL'
COPY tooling /snapshot/tooling
COPY release.env /snapshot/release.env
LABEL org.opencontainers.image.source="https://github.com/nextcloud-releases/server"
LABEL org.opencontainers.image.description="Inputs and tooling of a Nextcloud server release build. Run it to rebuild the release tree offline."
ENTRYPOINT ["/snapshot/tooling/.github/scripts/rebuild.sh"]
TAIL
