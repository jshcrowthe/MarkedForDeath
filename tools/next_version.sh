#!/usr/bin/env bash
# Prints the version the next release gets, by Semantic Versioning, from the
# messages of the commits that changed the addon (MarkedForDeath/) since the
# newest v* tag (the highest vX.Y.Z reachable from HEAD; Conventional Commits):
#   "feat!: ..." / "fix(ui)!: ..." or a "BREAKING CHANGE:" line   major
#   "feat: ..." / "feat(ui): ..."                                   minor
#   anything else ("fix: ...", "perf: ...", no prefix at all)       patch
# Before 1.0.0 a breaking change raises the minor number, as semver allows:
# 1.0.0 is a decision, made by writing it in the .toc.
# A "## Version:" in the .toc newer than the computed version wins.
set -euo pipefail
cd "$(dirname "$0")/.."

order() { sort -t. -k1,1n -k2,2n -k3,3n; }

toc=$(sed -n 's/^## Version:[[:space:]]*//p' MarkedForDeath/MarkedForDeath.toc | tr -d '\r')
[[ "$toc" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "'## Version: $toc' is not like 1.2.3" >&2; exit 1; }

last=$(git tag -l --merged HEAD 'v[0-9]*.[0-9]*.[0-9]*' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | order | tail -1 || true)
if [ -z "$last" ]; then echo "$toc"; exit 0; fi

subjects=$(git log --no-merges --pretty=%s "v$last..HEAD" -- MarkedForDeath)
bodies=$(git log --no-merges --pretty=%b "v$last..HEAD" -- MarkedForDeath)
bump=patch
if grep -Eq '^feat(\([^)]*\))?:' <<< "$subjects"; then bump=minor; fi
if grep -Eq '^[a-z]+(\([^)]*\))?!:' <<< "$subjects" || grep -Eq '^BREAKING[ -]CHANGE:' <<< "$bodies"; then bump=major; fi

IFS=. read -r a b c <<< "$last"
if [ "$bump" = major ] && [ "$a" -eq 0 ]; then bump=minor; fi
case $bump in
    major) next="$((a + 1)).0.0" ;;
    minor) next="$a.$((b + 1)).0" ;;
    *)     next="$a.$b.$((c + 1))" ;;
esac

printf '%s\n%s\n' "$next" "$toc" | order | tail -1
