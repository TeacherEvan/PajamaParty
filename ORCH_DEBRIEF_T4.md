# ORCH_DEBRIEF_T4 — Worker T4 (godot/scenes/)

## Files Changed
- `godot/scenes/map.gd` — Wildlife-unit interaction wiring

## Changes Made

### Signal Connections
- `WorldSystems.wildlife_moved` → `_on_wildlife_moved(creature)` in `_create_sim()`
- Updates visual node position when simulation moves creature
- Stores current hex in node meta (`wildlife_hex`) for hunt tracking

### Unit Position Feed
- `_update_units()` collects all unit hexes each frame
- Calls `WorldSystems.update_nearby_units(unit_hexes)` via GameDirector
- Enables wildlife flee behavior when high-threat units nearby

### Hunting Mechanic
- Right-click on wildlife (`is_wildlife` meta) files attack via `_file_wildlife_attack()`
- Combat resolves with threat × 10 as HP proxy
- On attack resolution (`_on_attack_released()`):
  - Matches attack to pending wildlife hunt by target hex
  - Grants drops via `Economy.grant()` (through GameDirector)
  - Removes creature visual node on successful hunt
  - Displays hunt results in HUD

### Cleanup
- Clears `_pending_wildlife_hunts` in `_clear_visual_nodes()` on faction swap

## Verification
- ✅ Godot 4.7.2 headless: 30-tick + 300-tick runs clean
- ✅ Godot 4.3 headless: 300-tick run clean
- ✅ Content validator: 17 files, 10,978 checks, 0 errors
- ✅ All 5 QA gates: PASS
- ✅ No SCRIPT ERROR / Parse Error