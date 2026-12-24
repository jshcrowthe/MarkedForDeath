#!/usr/bin/env bash
# What a pull request changes, to look at: the addon's windows and the
# control-flow charts, before (at <base ref>) and after (this checkout), with a
# picture of the difference for each one that changed.
#   tools/pr_artifacts.sh <base ref> [out dir]
# Writes (default out: dist/pr):
#   renders/after/   every window as it is here (PNG and SVG)
#   renders/before/  the windows that changed, as they were
#   renders/diff/    for each changed, new or removed window: Before | After | Changes
#   flows/after/     every chart in docs/flows.md (Mermaid source and PNG)
#   flows/before/    the charts that changed, as they were
#   flows/diff/      Before | After | Changes for each, and <chart>.diff of its source
#   summary.md       what changed, for the pull request's comment
#   report/*.html    the same to compare, each picture side by side, as a swipe, as an
#                    onion skin and in redline (tools/compare_html.py)
#   report/*.md      the same with the difference pictures, one Markdown document
#                    each, published as the pull request's artifacts (its
#                    Artifacts tab) by .github/workflows/pr-artifacts.yml. The
#                    first line is "<!-- name: <artifact name> -->"; the pictures
#                    are linked relative to the document, to be attached.
#                    @@IMAGE_DIFF@@ in a report stands for the page of the commit
#                    with these pictures, where GitHub shows its own image diff
#                    (the workflow makes it; windows/<name>.png, charts/<name>.png)
# Needs luajit and rsvg-convert (windows), Node/npx (charts) and python3 with
# Pillow (the difference pictures); each part is skipped without its tools.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$1"
out="${2:-dist/pr}"
rm -rf "$out"
mkdir -p "$out"
can_diff=1
python3 -c "import PIL" 2>/dev/null || { can_diff=0; echo "Pillow not found: no difference pictures" >&2; }
diffpic() { # before after out title
  [ "$can_diff" = 1 ] && python3 tools/image_diff.py "$@" >/dev/null || true
}
list() { local IFS=,; echo "$*" | sed 's/,/, /g'; }
anchor() { # GitHub's anchor for a file on a commit page: diff-<sha256 of its path>
  printf 'diff-%s' "$(printf %s "$1" | { sha256sum 2>/dev/null || shasum -a 256; } | cut -c1-64)"
}

# --- the windows (tools/render_compare.sh does the drawing and the comparing)
tools/render_compare.sh "$base" "$out/renders" >/dev/null
mkdir -p "$out/renders/diff" "$out/renders/redline" "$out/report"
: > "$out/report/windows.tsv"
cat "$out"/renders/changed.txt "$out"/renders/new.txt "$out"/renders/removed.txt | while read -r name; do
  [ -n "$name" ] || continue
  diffpic "$out/renders/before/$name.png" "$out/renders/after/$name.png" "$out/renders/diff/$name.png" "$name"
  diffpic --redline "$out/renders/before/$name.png" "$out/renders/after/$name.png" "$out/renders/redline/$name.png"
  printf '%s\t%s\t%s\t%s\t-\t%s\n' "$name" "$out/renders/before/$name.png" "$out/renders/after/$name.png" \
    "$out/renders/redline/$name.png" "$(anchor "windows/$name.png")" >> "$out/report/windows.tsv"
done

# --- the charts: drawn from docs/flows.md here and at the base
tools/flows.sh "$out/flows/after" >/dev/null 2>&1 || echo "the charts could not be drawn" >&2
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT
git show "$base:docs/flows.md" > "$tmp/flows.md" 2>/dev/null || : > "$tmp/flows.md"
if [ -s "$tmp/flows.md" ]; then
  tools/flows.sh "$tmp/before" "$tmp/flows.md" >/dev/null 2>&1 || true
else
  mkdir -p "$tmp/before"
fi
mkdir -p "$out/flows/before" "$out/flows/diff" "$out/flows/marked"
: > "$out/report/charts.tsv"
fchanged=() fnew=() fgone=()
for f in "$out"/flows/after/*.mmd; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .mmd)"
  old="$tmp/before/$name.mmd"
  if [ ! -f "$old" ]; then
    fnew+=("$name")
    diffpic --pair - "${f%.mmd}.png" "$out/flows/diff/$name.png" "$name"
    printf '%s\t-\t%s\t-\t-\t%s\n' "$name" "${f%.mmd}.png" "$(anchor "charts/$name.png")" >> "$out/report/charts.tsv"
  elif ! cmp -s "$f" "$old"; then
    fchanged+=("$name")
    cp "$tmp/before/$name".* "$out/flows/before/"
    diff -u --label "before/$name.mmd" --label "after/$name.mmd" "$old" "$f" > "$out/flows/diff/$name.diff" || true
    # the after chart again, with what changed in red, beside the before
    mkdir -p "$tmp/marked"
    python3 tools/flow_highlight.py "$old" "$f" "$tmp/marked/$name.mmd" || cp "$f" "$tmp/marked/$name.mmd"
    tools/flows.sh --draw "$tmp/marked/$name.mmd" 2>/dev/null || cp "${f%.mmd}.png" "$tmp/marked/$name.png" 2>/dev/null || true
    diffpic --pair "$tmp/before/$name.png" "$tmp/marked/$name.png" "$out/flows/diff/$name.png" "$name"
    cp "$tmp/marked/$name.png" "$out/flows/marked/$name.png" 2>/dev/null || true
    printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$name" "$out/flows/before/$name.png" "${f%.mmd}.png" \
      "$out/flows/marked/$name.png" "$out/flows/diff/$name.diff" "$(anchor "charts/$name.png")" >> "$out/report/charts.tsv"
  fi
done
for f in "$tmp"/before/*.mmd; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .mmd)"
  if [ ! -f "$out/flows/after/$name.mmd" ]; then
    fgone+=("$name")
    cp "$tmp/before/$name".* "$out/flows/before/"
    diffpic --pair "$tmp/before/$name.png" - "$out/flows/diff/$name.png" "$name"
    printf '%s\t%s\t-\t-\t-\t%s\n' "$name" "$out/flows/before/$name.png" "$(anchor "charts/$name.png")" >> "$out/report/charts.tsv"
  fi
done

# --- the summary
{
  echo "#### Windows"
  echo
  cat "$out/renders/summary.md"
  echo
  echo "#### Control-flow charts (docs/flows.md)"
  echo
  if [ ${#fchanged[@]} -eq 0 ] && [ ${#fnew[@]} -eq 0 ] && [ ${#fgone[@]} -eq 0 ]; then
    echo "No chart changed from \`$base\`."
  else
    [ ${#fchanged[@]} -eq 0 ] || echo "- **Changed:** $(list "${fchanged[@]}")"
    [ ${#fnew[@]} -eq 0 ] || echo "- **New:** $(list "${fnew[@]}")"
    [ ${#fgone[@]} -eq 0 ] || echo "- **Removed:** $(list "${fgone[@]}")"
    for d in "$out"/flows/diff/*.diff; do
      [ -e "$d" ] || continue
      echo
      echo "<details><summary>$(basename "$d" .diff): the chart's source</summary>"
      echo
      echo '```diff'
      cat "$d"
      echo '```'
      echo "</details>"
    done
  fi
} > "$out/summary.md"
cat "$out/summary.md"

# --- the reports: Markdown with the pictures, for the pull request's Artifacts tab
# (a document takes at most 50 pictures: more windows than that are split)
mkdir -p "$out/report"
shopt -s nullglob
wins=("$out"/renders/diff/*.png)
charts=("$out"/flows/diff/*.png)
section() { # title list-file
  [ -s "$2" ] || return 0
  echo "**$1:** $(paste -sd, "$2" | sed 's/,/, /g')"
  echo
}
per=50
parts=$(( (${#wins[@]} + per - 1) / per )); [ "$parts" -ge 1 ] || parts=1
for ((i = 0; i < parts; i++)); do
  name="Windows"; [ "$parts" -gt 1 ] && name="Windows part $((i + 1)) of $parts"
  {
    echo "<!-- name: $name -->"
    echo "# $name: before and after"
    echo
    echo "Every window of the addon drawn with the demo data, here and at \`$base\`."
    echo
    [ ${#wins[@]} -eq 0 ] || { echo "**[Compare them in GitHub's image diff](@@IMAGE_DIFF@@)**: 2-up, swipe, onion skin and difference."; echo; }
    if [ ${#wins[@]} -eq 0 ]; then
      echo "No window looks different."
    else
      if [ "$i" -eq 0 ]; then
        section Changed "$out/renders/changed.txt"
        section New "$out/renders/new.txt"
        section Removed "$out/renders/removed.txt"
      fi
      echo "Each picture: Before | After | Changes (the pixels that differ, in red)."
      echo
      for f in "${wins[@]:$((i * per)):$per}"; do
        n="$(basename "$f" .png)"
        echo "## $n"
        echo
        echo "[Swipe and onion skin on GitHub](@@IMAGE_DIFF@@#$(anchor "windows/$n.png"))"
        echo
        echo "![$n: before, after and the changes](../renders/diff/$n.png)"
        echo
      done
    fi
  } > "$out/report/windows-$((i + 1)).md"
done
{
  echo "<!-- name: Control-flow charts -->"
  echo "# Control-flow charts: before and after"
  echo
  echo "The charts in \`docs/flows.md\`, here and at \`$base\`."
  echo
  [ ${#charts[@]} -eq 0 ] || { echo "**[Compare them in GitHub's image diff](@@IMAGE_DIFF@@)**: 2-up, swipe, onion skin and difference."; echo; }
  if [ ${#charts[@]} -eq 0 ]; then
    echo "No chart changed."
  else
    [ ${#fchanged[@]} -eq 0 ] || echo "**Changed:** $(list "${fchanged[@]}")"$'\n'
    [ ${#fnew[@]} -eq 0 ] || echo "**New:** $(list "${fnew[@]}")"$'\n'
    [ ${#fgone[@]} -eq 0 ] || echo "**Removed:** $(list "${fgone[@]}")"$'\n'
    echo "Each picture: Before | After, with what is new or different in red."
    echo
    for f in "${charts[@]}"; do
      n="$(basename "$f" .png)"
      echo "## $n"
      echo
      echo "[Swipe and onion skin on GitHub](@@IMAGE_DIFF@@#$(anchor "charts/$n.png"))"
      echo
      echo "![$n: before and after](../flows/diff/$n.png)"
      echo
      if [ -f "$out/flows/diff/$n.diff" ]; then
        echo "<details><summary>The chart's source</summary>"
        echo
        echo '```diff'
        cat "$out/flows/diff/$n.diff"
        echo '```'
        echo "</details>"
        echo
      fi
    done
  fi
} > "$out/report/charts.md"

# --- the same, to compare: side by side, swipe, onion skin and redline (embedded HTML)
if [ "$can_diff" = 1 ]; then
  python3 tools/compare_html.py "Windows compared" "Windows: before and after" \
    "Each window that looks different from <code>$base</code>, drawn with the demo data. Redline: the pixels that differ, in red. <a class=\"gh\" href=\"@@IMAGE_DIFF@@\" target=\"_blank\">All of them in GitHub&#39;s image diff</a>" \
    "$out/report/windows.tsv" "$out/report/windows-compared"
  python3 tools/compare_html.py "Control-flow charts compared" "Control-flow charts: before and after" \
    "Each chart in <code>docs/flows.md</code> that changed from <code>$base</code>. Redline: the chart with what is new or different in red. <a class=\"gh\" href=\"@@IMAGE_DIFF@@\" target=\"_blank\">All of them in GitHub&#39;s image diff</a>" \
    "$out/report/charts.tsv" "$out/report/charts-compared"
fi
