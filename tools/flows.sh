#!/usr/bin/env bash
# Draws the control-flow charts in docs/flows.md as pictures.
#   tools/flows.sh [out dir] [flows.md]
#   tools/flows.sh --draw <chart.mmd>...   (draws each as <chart>.png beside it)
# Writes <out>/<chart>.mmd (the chart's Mermaid source, named after its heading,
# e.g. 6-an-events-life.mmd) and, with Node (npx), <out>/<chart>.png drawn by
# the Mermaid CLI. Default out: dist/flows.
set -euo pipefail
MMDC_VERSION="${MMDC_VERSION:-11.4.2}"
draw() { # chart.mmd... -> chart.png
  command -v npx >/dev/null || { echo "npx not found: no chart pictures" >&2; return 0; }
  local config
  config="$(mktemp)"
  echo '{"args":["--no-sandbox"]}' > "$config" # (CI runners have no sandbox for Chromium)
  for f in "$@"; do
    npx -y "@mermaid-js/mermaid-cli@$MMDC_VERSION" -q -p "$config" -i "$f" -o "${f%.mmd}.png" -b white -s 2 >/dev/null
  done
  rm -f "$config"
}
if [ "${1:-}" = "--draw" ]; then shift; draw "$@"; exit 0; fi
cd "$(dirname "$0")/.."
out="${1:-dist/flows}"
src="${2:-docs/flows.md}"
mkdir -p "$out"
rm -f "$out"/*.mmd "$out"/*.png 2>/dev/null || true
[ -f "$src" ] || { echo "no $src: no charts" >&2; exit 0; }

# one file per ```mermaid block, named after the "## " heading above it
awk -v out="$out" '
  # (no number, no apostrophes: a chart keeps its name when the charts are renumbered)
  function slug(s) { s = tolower(s); sub(/^[0-9]+\. */, "", s); gsub(/\047/, "", s); gsub(/[^a-z0-9]+/, "-", s); gsub(/^-+|-+$/, "", s); return s }
  /^## / { head = slug(substr($0, 4)); n = 0; next }
  /^```mermaid/ { n++; name = head (n > 1 ? "-" n : ""); if (name == "") name = "chart"; file = out "/" name ".mmd"; printf "" > file; on = 1; next }
  /^```/ && on { on = 0; close(file); next }
  on { print >> file }
' "$src"

shopt -s nullglob
charts=("$out"/*.mmd)
[ ${#charts[@]} -eq 0 ] || draw "${charts[@]}"
ls "$out"
