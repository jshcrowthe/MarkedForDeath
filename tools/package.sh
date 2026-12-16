#!/usr/bin/env bash
# Builds dist/MarkedForDeath-<version>.zip from the addon folder.
#   tools/package.sh            version from the .toc
#   tools/package.sh 0.2.0      the packaged .toc is stamped with 0.2.0
# Prints the path of the zip.
set -euo pipefail
cd "$(dirname "$0")/.."

toc=MarkedForDeath/MarkedForDeath.toc
version=${1:-$(sed -n 's/^## Version:[[:space:]]*//p' "$toc" | tr -d '\r')}
[ -n "$version" ] || { echo "no '## Version:' in $toc" >&2; exit 1; }

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cp -R MarkedForDeath "$work/"
sed "s/^## Version:.*/## Version: $version/" "$toc" > "$work/$toc"
grep -q "^## Version: $version\$" "$work/$toc" || { echo "could not stamp the version into the .toc" >&2; exit 1; }

mkdir -p dist
zip="$PWD/dist/MarkedForDeath-$version.zip"
rm -f "$zip"
(cd "$work" && zip -qr -X "$zip" MarkedForDeath -x '*.DS_Store') >&2
echo "dist/MarkedForDeath-$version.zip"
