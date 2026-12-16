#!/usr/bin/env bash
# Prints the version the next release gets.
#   The .toc version, when it is newer than every v* tag (how a minor or major
#   bump is asked for: edit "## Version:" and push).
#   Otherwise the newest tag with its last number raised by one.
set -euo pipefail
cd "$(dirname "$0")/.."

toc=$(sed -n 's/^## Version:[[:space:]]*//p' MarkedForDeath/MarkedForDeath.toc | tr -d '\r')
[[ "$toc" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "'## Version: $toc' is not like 1.2.3" >&2; exit 1; }

last=$(git tag -l 'v[0-9]*.[0-9]*.[0-9]*' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | sort -t. -k1,1n -k2,2n -k3,3n | tail -1 || true)
if [ -z "$last" ]; then echo "$toc"; exit 0; fi

newest=$(printf '%s\n%s\n' "$toc" "$last" | sort -t. -k1,1n -k2,2n -k3,3n | tail -1)
if [ "$newest" = "$toc" ] && [ "$toc" != "$last" ]; then
    echo "$toc"
else
    IFS=. read -r a b c <<< "$last"
    echo "$a.$b.$((c + 1))"
fi
