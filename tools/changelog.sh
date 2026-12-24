#!/usr/bin/env bash
# Prints the changelog for the next release, in markdown: the commit subjects
# since the newest v* tag (the highest vX.Y.Z reachable from HEAD, found as
# tools/next_version.sh finds it), sorted into what broke, what is new and what
# was fixed. A commit is breaking when its type has a "!" ("feat!: ...") or its
# body has a "BREAKING CHANGE:" (or "BREAKING-CHANGE:") line, as in
# tools/next_version.sh.
# Housekeeping commits (docs, test, ci, chore, build, style) are left out.
#   tools/changelog.sh                  every commit (the GitHub release)
#   tools/changelog.sh MarkedForDeath   only commits that changed the addon (CurseForge)
set -euo pipefail
cd "$(dirname "$0")/.."

order() { sort -t. -k1,1n -k2,2n -k3,3n; }
last=$(git tag -l --merged HEAD 'v[0-9]*.[0-9]*.[0-9]*' | sed 's/^v//' | grep -E '^[0-9]+\.[0-9]+\.[0-9]+$' | order | tail -1 || true)
range=HEAD; [ -n "$last" ] && range="v$last..HEAD"

# one record per commit (ended by \036): the subject, \037, then the body
git log --no-merges --pretty='%s%x1f%b%x1e' "$range" -- "$@" | awk '
    BEGIN { RS = "\036"; FS = "\037" }
    function add(k, s) { n[k]++; item[k, n[k]] = s }
    {
        sub(/^\n+/, "")
        if ($0 == "") next
        s = $1; body = "\n" $2; type = ""; bang = (body ~ /\nBREAKING[ -]CHANGE:/)
        if (match(s, /^[a-z]+(\([^)]*\))?!?: */)) {
            head = substr(s, 1, RLENGTH); s = substr(s, RLENGTH + 1)
            type = head; sub(/[(!:].*/, "", type)
            if (head ~ /!:/) bang = 1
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
