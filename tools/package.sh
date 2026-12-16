#!/usr/bin/env bash
# Builds dist/MarkedForDeath-<version>.zip from the addon folder.
#   tools/package.sh            version from the .toc
#   tools/package.sh 0.2.0      also checks the .toc says 0.2.0
# Prints the path of the zip.
set -euo pipefail
cd "$(dirname "$0")/.."

toc=MarkedForDeath/MarkedForDeath.toc
version=$(sed -n 's/^## Version:[[:space:]]*//p' "$toc" | tr -d '\r')
[ -n "$version" ] || { echo "no '## Version:' in $toc" >&2; exit 1; }

if [ $# -gt 0 ] && [ "$1" != "$version" ]; then
    echo "$toc says version $version, but $1 was asked for. Update the .toc first." >&2
    exit 1
fi

mkdir -p dist
zip="dist/MarkedForDeath-$version.zip"
rm -f "$zip"
zip -qr -X "$zip" MarkedForDeath -x '*.DS_Store' >&2
echo "$zip"
