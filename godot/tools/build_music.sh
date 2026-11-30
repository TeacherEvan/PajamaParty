#!/usr/bin/env bash
# Rebuild the three adaptive music beds. Requires the device ffmpeg
# (/home/linuxbrew/.linuxbrew/bin/ffmpeg). Source WAVs stay outside godot/.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
cd "$root"
ffmpeg_bin="${FFMPEG:-/home/linuxbrew/.linuxbrew/bin/ffmpeg}"
src=/tmp/opencode/pp_music
dst=godot/audio/music
mkdir -p "$src" "$dst"

python3 godot/tools/generate_music.py

encode() {
	local name="$1" fx="$2"
	"$ffmpeg_bin" -hide_banner -loglevel error -y -i "$src/$name.wav" \
		-af "$fx" -ar 22050 -ac 2 -c:a vorbis -strict experimental -b:a 72k \
		"$dst/$name.ogg"
}

encode surface_loop "aecho=0.8:0.88:36:0.22,equalizer=f=280:width_type=o:w=1:g=2,loudnorm=I=-20:TP=-2:LRA=11"
encode archives_loop "aecho=0.85:0.9:52:0.3,equalizer=f=180:width_type=o:w=1:g=3,loudnorm=I=-22:TP=-2:LRA=11"
encode deep_loop "aecho=0.9:0.92:68:0.35,chorus=0.6:0.85:45:0.4:0.25:2,loudnorm=I=-23:TP=-2:LRA=11"

rm -rf "$src"
ls -lh "$dst"/*.ogg
