# ORCH_DEBRIEF_T8 — Worker T8 (godot/render/)

## Files Changed
- `godot/render/hex_tile.gd` — Biome ambient particles

## Changes Made

### Biome Particle Effects
Added `_build_biome_particles()` called from `setup()`. Each biome gets distinct GPUParticles3D:

| Biome | Effect | Color | Amount | Lifetime | Behavior |
|-------|--------|-------|--------|----------|----------|
| **ink_marshes** | Ink drips rising | Purple | 15 | 3s | Upward gravity |
| **rubber_jungle** | Pollen/spores floating | Green-yellow | 20 | 4s | Gentle spread |
| **meeting_marsh** | Paper flakes drifting | Beige-white | 12 | 5s | Slow drift |
| **filing_wastes** | Paper scrap/dust swirl | Grey | 18 | 3.5s | Horizontal swirl |
| **watercooler_oasis** | Water bubbles/steam | Blue-white | 10 | 2.5s | Straight up |

### Performance Optimization
- Only ~20% of tiles spawn particles (deterministic hash per tile)
- Uses default POINT emission shape for Godot 4.7 compatibility
- Subtle particle counts (10-20) and lifetimes (2.5-5s)

## Verification
- ✅ Gate command `godot-4 --headless --path godot --quit-after 10` exits cleanly
- ✅ Map loads 817 tiles successfully
- ✅ Content validator: 10,978 checks, 0 errors, 0 warnings
- ✅ FactionDatabase loads all 5 factions and 12 reference sets
- ✅ All 5 QA gates: PASS