#!/usr/bin/env bash
# Draws the addon's windows with demo data, without the game.
#   tools/render.sh [out dir] [addon dir]
# Writes one SVG and one PNG per view (default: dist/renders). The SVGs under
# docs/images are these, committed, for the README:
#   tools/render.sh docs/images
# Needs luajit; the PNGs also need rsvg-convert (brew install librsvg,
# apt install librsvg2-bin) and are skipped without it.
set -euo pipefail
cd "$(dirname "$0")/.."
out="${1:-dist/renders}"
addon="${2:-MarkedForDeath}"
rm -f "$out"/*.svg "$out"/*.png 2>/dev/null || true
TZ=UTC luajit tools/render/demo.lua "$out" "$addon" >/dev/null
if [ "$out" = "docs/images" ]; then exit 0; fi # the README uses the SVGs alone
if command -v rsvg-convert >/dev/null; then
  for f in "$out"/*.svg; do rsvg-convert "$f" -o "${f%.svg}.png"; done
else
  echo "rsvg-convert not found: SVGs only" >&2
fi
ls "$out"
