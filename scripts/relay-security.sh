#!/bin/zsh
# The relay's limits (relay/test/security.test.mjs) on 127.0.0.1, with presenter-2's installed ws (read only; nothing
# is downloaded): a copy in build/, as relay-check.sh does.
set -euo pipefail
cd "$(dirname "$0")/.."
rm -rf build/relay-sec; mkdir -p build/relay-sec
cp -R relay/server.mjs relay/package.json relay/public relay/test build/relay-sec/
ln -s ~/Projekt/presenter-2/node_modules build/relay-sec/node_modules
cd build/relay-sec && node --test --test-reporter=spec test/security.test.mjs
