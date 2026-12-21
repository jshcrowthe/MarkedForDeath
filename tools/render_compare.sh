#!/usr/bin/env bash
# Draws the addon's windows as they are here and as they are at another commit,
# and says which views differ.
#   tools/render_compare.sh <base ref> [out dir]
# Writes <out>/after (every view), <out>/before (the views that changed, as
# they were), <out>/summary.md, and the names in <out>/changed.txt, new.txt
# and removed.txt. Both are drawn with this checkout's
# renderer and demo data, so only the addon itself can make a difference.
set -euo pipefail
cd "$(dirname "$0")/.."
base="$1"
out="${2:-dist/compare}"
rm -rf "$out"
mkdir -p "$out"
tools/render.sh "$out/after" >/dev/null

tree="$(mktemp -d)"
trap 'git worktree remove --force "$tree" 2>/dev/null || rm -rf "$tree"' EXIT
git worktree add --detach -q "$tree" "$base"
if ! tools/render.sh "$out/all-before" "$tree/MarkedForDeath" >/dev/null 2>"$out/before-error.txt"; then
  # (this demo asks for something the older addon doesn't have: draw it with its own
  # renderer and demo instead, so drawing changes may show up as differences too)
  abs="$(cd "$out" && pwd)"
  rm -rf "$abs/all-before"
  if [ -x "$tree/tools/render.sh" ] && (cd "$tree" && tools/render.sh "$abs/all-before" >/dev/null 2>>"$abs/before-error.txt"); then
    echo "(the older addon was drawn with its own renderer and demo)" >&2
  else
    echo "(the older addon could not be drawn; every view counts as new)" >&2
  fi
fi
[ -s "$out/before-error.txt" ] || rm -f "$out/before-error.txt"

mkdir -p "$out/before"
new=() changed=() same=() gone=()
for f in "$out"/after/*.svg; do
  name="$(basename "$f" .svg)"
  old="$out/all-before/$name.svg"
  if [ ! -f "$old" ]; then new+=("$name")
  elif cmp -s "$f" "$old"; then same+=("$name")
  else
    changed+=("$name")
    cp "$out/all-before/$name".* "$out/before/"
  fi
done
for f in "$out"/all-before/*.svg; do
  [ -e "$f" ] || continue
  name="$(basename "$f" .svg)"
  if [ ! -f "$out/after/$name.svg" ]; then
    gone+=("$name")
    cp "$out/all-before/$name".* "$out/before/"
  fi
done
rm -rf "$out/all-before"
# (one name a line, for tools/pr_artifacts.sh)
printf '%s\n' "${changed[@]+"${changed[@]}"}" | sed '/^$/d' > "$out/changed.txt"
printf '%s\n' "${new[@]+"${new[@]}"}" | sed '/^$/d' > "$out/new.txt"
printf '%s\n' "${gone[@]+"${gone[@]}"}" | sed '/^$/d' > "$out/removed.txt"

list() { local IFS=,; echo "${*//,/, }" | sed 's/,/, /g'; }
{
  if [ ${#changed[@]} -eq 0 ] && [ ${#new[@]} -eq 0 ] && [ ${#gone[@]} -eq 0 ]; then
    echo "No view looks different from \`$base\` with the demo data."
  else
    [ ${#changed[@]} -eq 0 ] || echo "- **Changed:** $(list "${changed[@]}")"
    [ ${#new[@]} -eq 0 ] || echo "- **New:** $(list "${new[@]}")"
    [ ${#gone[@]} -eq 0 ] || echo "- **Removed:** $(list "${gone[@]}")"
    [ ${#same[@]} -eq 0 ] || echo "- Unchanged: $(list "${same[@]}")"
  fi
} > "$out/summary.md"
cat "$out/summary.md"
