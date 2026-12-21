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

# --- the windows (tools/render_compare.sh does the drawing and the comparing)
tools/render_compare.sh "$base" "$out/renders" >/dev/null
mkdir -p "$out/renders/diff"
cat "$out"/renders/changed.txt "$out"/renders/new.txt "$out"/renders/removed.txt | while read -r name; do
  [ -n "$name" ] || continue
  diffpic "$out/renders/before/$name.png" "$out/renders/after/$name.png" "$out/renders/diff/$name.png" "$name"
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
mkdir -p "$out/flows/before" "$out/flows/diff"
fchanged=() fnew=() fgone=()
for f in "$out"/flows/after/*.mmd; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .mmd)"
  old="$tmp/before/$name.mmd"
  if [ ! -f "$old" ]; then
    fnew+=("$name")
    diffpic --pair - "${f%.mmd}.png" "$out/flows/diff/$name.png" "$name"
  elif ! cmp -s "$f" "$old"; then
    fchanged+=("$name")
    cp "$tmp/before/$name".* "$out/flows/before/"
    diff -u --label "before/$name.mmd" --label "after/$name.mmd" "$old" "$f" > "$out/flows/diff/$name.diff" || true
    # the after chart again, with what changed in red, beside the before
    mkdir -p "$tmp/marked"
    python3 tools/flow_highlight.py "$old" "$f" "$tmp/marked/$name.mmd"
    tools/flows.sh --draw "$tmp/marked/$name.mmd" 2>/dev/null || cp "${f%.mmd}.png" "$tmp/marked/$name.png" 2>/dev/null || true
    diffpic --pair "$tmp/before/$name.png" "$tmp/marked/$name.png" "$out/flows/diff/$name.png" "$name"
  fi
done
for f in "$tmp"/before/*.mmd; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .mmd)"
  if [ ! -f "$out/flows/after/$name.mmd" ]; then
    fgone+=("$name")
    cp "$tmp/before/$name".* "$out/flows/before/"
    diffpic --pair "$tmp/before/$name.png" - "$out/flows/diff/$name.png" "$name"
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
