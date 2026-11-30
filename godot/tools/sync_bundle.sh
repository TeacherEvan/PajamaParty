#!/usr/bin/env bash
# Rebuild the bundled copies of content + art that make exported builds
# self-contained. Run from anywhere; paths are relative to this script.
# Dev runs still read the live workspace copies (see FactionDatabase and
# glb_assets path helpers), so this only needs rerunning after content/art edits.
set -euo pipefail

here="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
root="$(cd "$here/../.." && pwd)"

rm -rf "$root/godot/data" "$root/godot/art"
mkdir -p "$root/godot/data" "$root/godot/art/gltf"
cp -r "$root/data/." "$root/godot/data/"
for kit in kit cc_kit synergy_kit aesthetic_kit revisionist_kit upgrade_kit wildlife_kit animation_kit underground_kit; do
	cp -r "$root/blender/exports/gltf/$kit" "$root/godot/art/gltf/"
done

echo "synced $(find "$root/godot/data" "$root/godot/art" -type f | wc -l) bundled files"
