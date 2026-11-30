#!/usr/bin/env bash
# Full release sweep: content, engine scans, runtime gates, rendered frames.
# Run from anywhere. Exits non-zero on the first real failure.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$root"
user_dir="$HOME/snap/godot-4/40/.local/share/godot/app_userdata/Pajama Party - Phase 1 Codex"
mkdir -p /tmp/opencode

fail() { echo "FINAL GATES: FAIL — $1"; exit 1; }

echo "== content validator =="
python3 tests/validate_content.py | tail -4 || fail "content validator"

echo "== editor scans + 120-tick runs (4.7.2 and 4.3) =="
for engine in godot-4 "$HOME/.local/bin/godot-4.3"; do
	printf '%-30s ' "$engine"
	out=$(timeout 120 "$engine" --headless --path godot --editor --quit 2>&1)
	n=$(printf '%s' "$out" | grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' || true)
	[ "$n" -eq 0 ] || { echo "editor errors=$n"; printf '%s\n' "$out" | grep -E 'SCRIPT ERROR|Parse Error|Failed to load' | head -10; fail "editor scan $engine"; }
	out=$(timeout 120 "$engine" --headless --path godot --quit-after 120 2>&1)
	n=$(printf '%s' "$out" | grep -cE 'SCRIPT ERROR|Parse Error|Failed to load' || true)
	[ "$n" -eq 0 ] || { echo "run errors=$n"; printf '%s\n' "$out" | grep -E 'SCRIPT ERROR|Parse Error|Failed to load' | head -10; fail "120-tick run $engine"; }
	tiles=$(printf '%s' "$out" | grep -o 'tiles=[0-9]*' | head -1)
	echo "clean ${tiles:-tiles=?}"
done

echo "== runtime gates =="
for gate in check_glb check_mimicry check_absurdity check_wildlife check_animation check_replica_pick check_era_agenda_ai check_digging check_audio check_upgrades check_upgrade_e2e check_unit_upgrades check_unit_behavior check_visual_contract check_runtime_contract; do
	[ -f "godot/tools/$gate.gd" ] || fail "missing gate $gate"
	printf '%-22s ' "$gate"
	out=$(timeout 120 godot-4 --headless --path godot --script "res://tools/$gate.gd" 2>&1)
	line=$(printf '%s' "$out" | grep -E 'CHECK_[A-Z0-9_]+: (PASS|FAIL)' | tail -1)
	printf '%s\n' "$line"
	printf '%s' "$line" | grep -q 'PASS' || { printf '%s\n' "$out" | tail -20; fail "gate $gate"; }
done

echo "== rendered frames =="
for tool in capture_screenshot capture_closeup capture_animation_showcase capture_cargo_playtest capture_absurdity capture_digging capture_faction_showcase capture_upgrade_showcase capture_unit_upgrades; do
	printf '%-28s ' "$tool"
	out=$(DISPLAY=:0 timeout 120 godot-4 --path godot --script "res://tools/$tool.gd" 2>&1)
	printf '%s\n' "$out" | grep -E 'saved|CAPTURE_[A-Z_]+: PASS|SCRIPT ERROR' | tail -3 || fail "render $tool"
	if printf '%s' "$out" | grep -qE 'SCRIPT ERROR|Error calling from signal'; then
		printf '%s\n' "$out" | grep -E 'SCRIPT ERROR|Error calling from signal' | head -5
		fail "render errors in $tool"
	fi
done
for png in game_render.png game_closeup.png animation_showcase.png cargo_playtest.png absurdity_render.png digging_render.png faction_paperwork_hegemony.png faction_cargo_cult_confederacy.png faction_synergy_syndicate.png faction_aesthetic_imperium.png faction_revisionist_collective.png upgrade_paperwork_hegemony.png upgrade_cargo_cult_confederacy.png upgrade_synergy_syndicate.png upgrade_aesthetic_imperium.png upgrade_revisionist_collective.png upgrade_live.png unit_upgrades.png; do
	[ -s "$user_dir/$png" ] || fail "missing frame $png"
done
echo "frames present in $user_dir"

echo "== export proof =="
bash tests/check_export.sh || fail "export"

echo "FINAL GATES: PASS"
