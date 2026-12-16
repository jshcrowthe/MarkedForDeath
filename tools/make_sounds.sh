#!/bin/zsh
# Makes the announcer voice lines for kill announcements: macOS speech, pitched
# down with a little echo, written as MarkedForDeath/Sounds/<key>.mp3.
# Needs ffmpeg (brew install ffmpeg). The game only plays .ogg and .mp3.
#
#   tools/make_sounds.sh            all lines, voice Ralph
#   tools/make_sounds.sh Fred       another macOS voice (say -v '?' lists them)
set -euo pipefail
cd "${0:A:h}/.."
command -v ffmpeg >/dev/null || { echo "ffmpeg not found: brew install ffmpeg"; exit 1; }
voice="${1:-Ralph}"
out=MarkedForDeath/Sounds
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT

# key (the file name Brag.lua asks for) = what is said
typeset -A lines=(
  first_blood    "First blood!"
  double_kill    "Double kill!"
  triple_kill    "Triple kill!"
  quad_kill      "Quad kill!"
  penta_kill     "Penta kill!"
  massacre       "Massacre!"
  killing_spree  "Killing spree!"
  rampage        "Rampage!"
  unstoppable    "Unstoppable!"
  legendary      "Legendary!"
  revenge        "Revenge!"
  score_settled  "Score settled."
  tables_turned  "Tables turned!"
)
for key text in "${(@kv)lines}"; do
  say -v "$voice" -r 150 -o "$tmp/$key.aiff" "$text"
  # slower and deeper (0.86), a short arena echo, louder
  ffmpeg -loglevel error -y -i "$tmp/$key.aiff" \
    -af "aresample=44100,asetrate=44100*0.86,aresample=44100,aecho=0.8:0.7:70:0.3,volume=2.0,alimiter=limit=0.95" \
    -ac 1 -q:a 4 "$out/$key.mp3"
  echo "$out/$key.mp3"
done
echo "Done. Restart the game (a /reload does not find new files)."
