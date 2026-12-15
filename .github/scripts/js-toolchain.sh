#!/bin/bash
# SPDX-FileCopyrightText: 2026 Nextcloud GmbH and Nextcloud contributors
# SPDX-License-Identifier: MIT
#
# Node and npm for one app, as its package.json engines ask. Sourced by
# build-js.sh, and by the snapshot image to install every version a release
# used. Node comes from nvm (pinned below), npm into a prefix per version, so
# two apps on the same Node can still use different npm versions.
#
#   js_toolchain <package.json>        resolve and install the newest Node and
#                                      npm the engines allow (online)
#   js_toolchain <package.json> <node> <npm>
#                                      use exactly these, already installed
#                                      (offline)
#
# Both put the toolchain on PATH and print "toolchain node <x.y.z> npm <x.y.z>".
# JS_TOOLCHAIN_DIR holds nvm, the Node versions and the npm prefixes.

NVM_VERSION=v0.41.0
NVM_COMMIT=4e8758a801eea9479b32a904f31093e410ddaba4
JS_TOOLCHAIN_DIR="${JS_TOOLCHAIN_DIR:-$HOME/.js-toolchain}"
export NVM_DIR="$JS_TOOLCHAIN_DIR/nvm"

js_nvm() {
  if [ ! -s "$NVM_DIR/nvm.sh" ]; then
    git clone -q --depth 1 --branch "$NVM_VERSION" https://github.com/nvm-sh/nvm.git "$NVM_DIR" >&2 || return 1
    if [ "$(git -C "$NVM_DIR" rev-parse HEAD)" != "$NVM_COMMIT" ]; then
      echo "nvm ${NVM_VERSION} is not commit ${NVM_COMMIT}" >&2
      return 1
    fi
  fi
  # shellcheck source=/dev/null
  . "$NVM_DIR/nvm.sh" --no-use
}

js_toolchain() {
  local pkg="$1" node="${2:-}" npm="${3:-}" range major nrange prefix
  js_nvm || return 1
  if [ -z "$node" ]; then
    range=$(jq -r '.engines.node // "24"' "$pkg")
    major=$(grep -oE '[0-9]+' <<< "$range" | head -1)
    nvm install "${major:-24}" >&2 || return 1
    node=$(node -p 'process.versions.node')
    # The newest of the major must still satisfy the full range.
    if ! node -e "process.exit(require(process.argv[1]).satisfies(process.version, process.argv[2]) ? 0 : 1)" \
      "$(npm root -g)/npm/node_modules/semver" "$range"; then
      echo "Node ${node} does not satisfy engines.node '${range}'" >&2
      return 1
    fi
  else
    nvm use "$node" >&2 || return 1
  fi
  if [ -z "$npm" ]; then
    nrange=$(jq -r '.engines.npm // empty' "$pkg")
    if [ -n "$nrange" ]; then
      npm=$(npm view "npm@${nrange}" version --json | jq -r 'if type == "array" then .[-1] else . end')
    else
      npm=$(npm --version)
    fi
  fi
  if [ "$npm" != "$(npm --version)" ]; then
    prefix="$JS_TOOLCHAIN_DIR/npm/$npm"
    if [ ! -x "$prefix/bin/npm" ]; then
      npm install -g --prefix "$prefix" "npm@${npm}" >&2 || return 1
    fi
    export PATH="$prefix/bin:$PATH"
  fi
  echo "toolchain node ${node} npm ${npm}"
}
