#!/usr/bin/env bash
# Makes the @chameo/electron npm package: Electron's own package for the same
# release, with our npm/install.js and the checksums of our builds.
# Usage: npm-package.sh <version, like 45.8.2-chameo.1> <our SHASUMS256.txt> <output folder>
set -euo pipefail

version=$1 sums=$(realpath "$2") out=$(realpath "$3")
repo=$(cd "$(dirname "$0")/../.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

cd "$work"
npm pack --silent "electron@${version%-chameo.*}" >/dev/null
tar xzf electron-*.tgz
cp "$repo/npm/install.js" package/
node - "$version" "$sums" <<'JS'
const fs = require('node:fs');
const [version, sums] = process.argv.slice(2);
const edit = (file, change) => {
  const json = JSON.parse(fs.readFileSync(file, 'utf8'));
  change(json);
  fs.writeFileSync(file, JSON.stringify(json, null, 2) + '\n');
};
edit('package/package.json', (pkg) => {
  pkg.name = '@chameo/electron';
  pkg.version = version;
  pkg.repository = 'https://github.com/chameo-js/electron';
  pkg.description = 'Temporary fork of Electron with a few Linux changes, until they land upstream';
  pkg.author = 'Chameo';
});
edit('package/checksums.json', (checksums) => {
  for (const line of fs.readFileSync(sums, 'utf8').trim().split('\n')) {
    const [hash, file] = line.split(/ [ *]/);
    checksums[file] = hash;
  }
});
JS
npm pack --silent ./package --pack-destination "$out"
