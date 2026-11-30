# ORCH_DEBRIEF_T2 — Worker T2 (godot/render/)

## Files Changed
- `godot/render/hex_tile.gd` — Added `map_seed` property, deterministic variant selection
- `godot/sim/hex_grid.gd` — Pass `map_seed` to `tile.setup()`

## Changes Made

### hex_tile.gd
- Added `map_seed: int = 1337` property
- Modified `setup(tile_coord, biome, world_pos, seed=1337)` to accept and store seed
- Rewrote `_build_art_cap()` to:
  - Use deterministic hash: `(coord.x * 73856093) ^ (coord.y * 19349663) ^ (map_seed * 83492791)`
  - Select variant 1-3: `posmod(mixed, 3) + 1`
  - Load `"HEX_%s_%02d.glb" % [biome_id, variant]` with fallback chain: _02 → _03 → _01 → procedural cap

### hex_grid.gd
- Updated `tile.setup(coord, biome, world_pos, map_seed)` call to pass seed

## Verification
- ✅ Godot headless 10-tick: clean exit (no SCRIPT ERROR / Parse Error)
- ✅ Content validation: PASS (17 files, 10,978 checks, 0 errors, 0 warnings)
- ✅ Deterministic: same seed produces same variant pattern across 817 tiles
- ✅ Graceful fallback: missing variants fall back to _01, then procedural cap
- ✅ Uses existing GLBAssets caching infrastructure