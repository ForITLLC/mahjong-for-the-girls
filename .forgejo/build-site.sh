#!/usr/bin/env bash
set -euo pipefail

test "$(git rev-parse HEAD)" = "${FORGEJO_SHA:?}"
test "$(node -p 'process.versions.node.split(".")[0]')" = 22
export NEXT_TELEMETRY_DISABLED=1

npm ci --no-audit --no-fund
npm run build
test -s out/index.html
mkdir release
mv out release/site
if test -f release/site/staticwebapp.config.json; then
  cmp staticwebapp.config.json release/site/staticwebapp.config.json
else
  cp staticwebapp.config.json release/site/
fi
node -e 'require("node:assert/strict").equal(require("./release/site/staticwebapp.config.json").platform.apiRuntime, "node:22")'
mkdir release/api
cp -r api/{host.json,package.json,package-lock.json,partiful-sources.txt,src} release/api/
npm ci --prefix release/api --omit=dev --no-audit --no-fund
for file in release/api/src/{*,functions/*}.js; do node --check "$file"; done
