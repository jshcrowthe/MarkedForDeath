#!/usr/bin/env bash
# Prints the changelog for the next release, in markdown: the commit subjects
# since the newest v* tag, sorted into what broke, what is new and what was
# fixed. Housekeeping commits (docs, test, ci, chore, build, style) are left out.
#   tools/changelog.sh                  every commit (the GitHub release)
#   tools/changelog.sh MarkedForDeath   only commits that changed the addon (CurseForge)
set -euo pipefail
cd "$(dirname "$0")/.."

prev=$(git describe --tags --abbrev=0 --match 'v*' 2>/dev/null || true)
range=HEAD; [ -n "$prev" ] && range="$prev..HEAD"

git log --no-merges --pretty=%s "$range" -- "$@" | awk '
    function add(k, s) { n[k]++; item[k, n[k]] = s }
    {
        s = $0; type = ""; bang = 0
        if (match(s, /^[a-z]+(\([^)]*\))?!?: */)) {
            head = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1)
            type = head; sub(/[(!:].*/, "", type)
            bang = (head ~ /!:/)
        }
        s = toupper(substr(s, 1, 1)) substr(s, 2)
        if (bang) add("break", s)
        else if (type == "feat") add("feat", s)
        else if (type == "fix") add("fix", s)
        else if (type ~ /^(docs|test|ci|chore|build|style)$/) next
        else add("other", s)
    }
    function show(k, title,   i) {
        if (!n[k]) return
        print "### " title
        for (i = 1; i <= n[k]; i++) print "- " item[k, i]
        print ""; any = 1
    }
    END {
        show("break", "Breaking changes"); show("feat", "New"); show("fix", "Fixed"); show("other", "Changed")
        if (!any) print "- Maintenance"
    }'
