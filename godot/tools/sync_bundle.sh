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

# Contract v4: the ten unit-role files are an explicit bundled set too, so a
# partial `data` copy can never ship a role-less exported build.
mkdir -p "$root/godot/data/unit_roles"
cp -r "$root/data/unit_roles/." "$root/godot/data/unit_roles/"
role_count=$(find "$root/godot/data/unit_roles" -maxdepth 1 -type f -name '*.json' | wc -l)
[ "$role_count" -eq 10 ] || {
	echo "sync failed: expected 10 unit-role JSON files in godot/data/unit_roles, got $role_count" >&2
	exit 1
}

for kit in kit cc_kit synergy_kit aesthetic_kit revisionist_kit upgrade_kit wildlife_kit animation_kit underground_kit unit_role_kit; do
	cp -r "$root/blender/exports/gltf/$kit" "$root/godot/art/gltf/"
done

# Contract v4 art: all ten distinct role ornaments must ship with the build.
ornament_count=$(find "$root/godot/art/gltf/unit_role_kit" -maxdepth 1 -type f -name '*.glb' | wc -l)
[ "$ornament_count" -eq 10 ] || {
	echo "sync failed: expected 10 unit-role GLBs in godot/art/gltf/unit_role_kit, got $ornament_count" >&2
	exit 1
}

echo "synced $(find "$root/godot/data" "$root/godot/art" -type f | wc -l) bundled files"
