#!/usr/bin/env bash
# Export proof: rebuild the bundled copies, export a Linux build with Godot 4.3
# (the installed engine with export templates), then boot the exported binary
# headless and assert it actually loaded the bundled data + GLB kits.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"

echo "== sync bundled copies =="
bash godot/tools/sync_bundle.sh

echo "== bundle drift =="
diff -qr data godot/data >/dev/null || { echo "BUNDLE DRIFT: godot/data differs from data"; exit 1; }
for kit in kit cc_kit synergy_kit aesthetic_kit revisionist_kit upgrade_kit wildlife_kit animation_kit underground_kit; do
	diff -qr "blender/exports/gltf/$kit" "godot/art/gltf/$kit" >/dev/null || {
		echo "BUNDLE DRIFT: godot/art/gltf/$kit differs from source"; exit 1; }
done
echo "no drift"

echo "== unit-role bundle presence =="
for role in workers civilians miners foragers priests soldiers mercenaries vehicles aircraft boats; do
	for side in data godot/data; do
		test -f "$side/unit_roles/$role.json" || {
			echo "MISSING: $side/unit_roles/$role.json"; exit 1; }
	done
done
echo "all 10 unit-role JSON files present (authored + bundled)"

echo "== variant boss/prop presence =="
for kit in synergy_kit aesthetic_kit revisionist_kit; do
	case "$kit" in
		synergy_kit) boss="BOSS_synergy_nexus_01.glb" ;;
		aesthetic_kit) boss="BOSS_aesthetic_arbiter_01.glb" ;;
		revisionist_kit) boss="BOSS_revisionist_archivist_01.glb" ;;
	esac
	for file in "$boss" \
		PROP_clipboard_01.glb PROP_document_chute_01.glb PROP_fax_machine_01.glb \
		PROP_rubber_chicken_01.glb PROP_stamp_01.glb; do
		for side in "blender/exports/gltf/$kit" "godot/art/gltf/$kit"; do
			test -f "$side/$file" || {
				echo "MISSING: $side/$file"; exit 1; }
		done
	done
done
echo "all variant boss/prop GLBs present (exported + bundled)"

echo "== upgrade rank GLBs =="
for rank in 01 05; do
	for side in "blender/exports/gltf/upgrade_kit" "godot/art/gltf/upgrade_kit"; do
		if ! compgen -G "$side/UPG_*_rank_$rank.glb" > /dev/null; then
			echo "MISSING: $side/UPG_*_rank_$rank.glb"; exit 1;
		fi
	done
done
echo "rank 01 + rank 05 ornaments present (exported + bundled)"

echo "== export =="
mkdir -p build
rm -f build/prince-parody.x86_64 build/prince-parody.pck
timeout 240 "$HOME/.local/bin/godot-4.3" --headless --path godot --export-release Linux > /tmp/opencode/export_log.txt 2>&1
grep -q 'res://data/factions/paperwork_hegemony.json' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: faction JSON not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
grep -q 'res://art/gltf/kit/' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: GLB kit not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
for kit in synergy_kit aesthetic_kit revisionist_kit upgrade_kit; do
	grep -q "res://art/gltf/$kit/" /tmp/opencode/export_log.txt || {
		echo "EXPORT FAIL: $kit not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
done
grep -q 'res://data/reference/underground.json' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: underground data not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
grep -q 'res://art/gltf/underground_kit/' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: underground props not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
for role in workers civilians miners foragers priests soldiers mercenaries vehicles aircraft boats; do
	grep -q "res://data/unit_roles/$role.json" /tmp/opencode/export_log.txt || {
		echo "EXPORT FAIL: unit-role $role JSON not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
done
echo "PCK contains all 10 unit-role JSON files"
grep -q 'res://audio/sfx/stamp.wav' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: audio SFX not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
grep -q 'stamp.wav-.*\.sample' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: imported audio sample not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
grep -q 'res://audio/music/deep_loop.ogg' /tmp/opencode/export_log.txt || {
	echo "EXPORT FAIL: music bed not in PCK"; tail -20 /tmp/opencode/export_log.txt; exit 1; }
echo "PCK contains bundled data + GLBs + underground + unit roles + audio"

echo "== boot exported build =="
cd build
set +e
out=$(timeout 90 ./prince-parody.x86_64 --headless --quit-after 60 2>&1)
code=$?
set -e
if [ "$code" -ne 0 ]; then
	echo "EXPORT FAIL: binary exit=$code"
	tail -20 <<< "$out"
	exit 1
fi
echo "$out" | grep -E 'Factions:|Validation:|MAP:|CHECK_' | head -10 || true
case "$out" in
	*'SCRIPT ERROR'*|*'Parse Error'*|*'Failed to load'*|*'missing kit GLB'*|*'Directory not found'*)
		echo "EXPORT FAIL: runtime errors in exported build"
		echo "$out" | grep -E 'SCRIPT ERROR|Parse Error|Failed to load|missing kit GLB|Directory not found' | head -20 || true
		exit 1 ;;
esac
case "$out" in
	*'Factions: 5'*) : ;;
	*) echo "EXPORT FAIL: FactionDatabase did not load bundled data"; exit 1 ;;
esac
case "$out" in
	*'Reference sets: 12'*) : ;;
	*) echo "EXPORT FAIL: bundled underground reference not loaded"; exit 1 ;;
esac
case "$out" in
	*'AudioDirector] cues=7 music=3'*) : ;;
	*) echo "EXPORT FAIL: bundled audio/music not decoded"; exit 1 ;;
esac
echo "CHECK_EXPORT: PASS (exit=$code)"
