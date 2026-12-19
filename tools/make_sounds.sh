#!/bin/zsh
# Makes an announcer voice of your own for kill announcements, as an addon to
# copy into the game's Interface/AddOns (see "Your own announcer voice" in the
# README): macOS speech, pitched down with a little echo, written to
# dist/MarkedForDeath_MyVoice.
# Needs ffmpeg (brew install ffmpeg). The game only plays .ogg and .mp3.
#
#   tools/make_sounds.sh            all lines, voice Ralph
#   tools/make_sounds.sh Fred       another macOS voice (say -v '?' lists them)
set -euo pipefail
cd "${0:A:h}/.."
command -v ffmpeg >/dev/null || { echo "ffmpeg not found: brew install ffmpeg"; exit 1; }
voice="${1:-Ralph}"
out=dist/MarkedForDeath_MyVoice
mkdir -p "$out"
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
  purge_over     "The Purge is over!"
)
for key text in "${(@kv)lines}"; do
  say -v "$voice" -r 150 -o "$tmp/$key.aiff" "$text"
  # slower and deeper (0.86), a short arena echo, louder
  ffmpeg -loglevel error -y -i "$tmp/$key.aiff" \
    -af "aresample=44100,asetrate=44100*0.86,aresample=44100,aecho=0.8:0.7:70:0.3,volume=2.0,alimiter=limit=0.95" \
    -ac 1 -q:a 4 "$out/$key.mp3"
  echo "$out/$key.mp3"
done
# the addon around the files: what the game needs to load it, and the list of lines
printf '## Interface: 16001\n## Title: Marked for Death - My voice\nvoice.lua\n' > "$out/MarkedForDeath_MyVoice.toc"
{
  print -r -- 'MarkedForDeath_Voices = MarkedForDeath_Voices or {}'
  print -r -- 'table.insert(MarkedForDeath_Voices, {'
  print -r -- '    name = "My voice",'
  print -r -- '    folder = "Interface\\AddOns\\MarkedForDeath_MyVoice\\",'
  print -r -- '    files = {'
  for key in "${(@ko)lines}"; do print -r -- "        \"$key.mp3\","; done
  print -r -- '    },'
  print -r -- '})'
} > "$out/voice.lua"
echo "Done: copy $out into the game's Interface/AddOns and restart the game."
