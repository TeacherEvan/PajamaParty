# ORCH_DEBRIEF_T7 — Worker T7 (godot/scenes/)

## Files Changed
- `godot/scenes/map.gd` — `_make_wildlife()` function (lines ~1850-1865)

## Changes Made
- Extracts creature's hex coordinate from creature dictionary
- Calculates deterministic variant (1 or 2) using hash: `posmod((hx * 73856093) ^ (hy * 19349663) ^ (map_seed * 83492791), 2) + 1`
- Loads `"WILD_%s_%02d.glb" % [art_id, variant]` with fallback chain: selected variant → _01 → procedural marker

## Verification
- ✅ Godot 4.7.2 headless 10-tick: Clean exit (0 SCRIPT ERROR / Parse Error)
- ✅ Content validator: 10,978 checks passed, 0 errors, 0 warnings
- ✅ Deterministic: Same seed produces same variant pattern per hex coordinate
- ✅ Visual variety: Different variants (_01/_02) selected per spawn instance based on position
- ✅ Backward compatible: Falls back to `_01` if variant file missing