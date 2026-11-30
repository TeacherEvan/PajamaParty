# ORCH_DEBRIEF_T3 — Worker T3 (godot/sim/)

## Files Changed
- `godot/sim/world_systems.gd` — Added wildlife movement/patrol AI

## Changes Made

### New Signal
- `wildlife_moved(creature: Dictionary)` — emitted when creature moves

### New State Variables
- `_hex_grid`: Injected HexGrid for A* pathfinding
- `_nearby_unit_hexes`: Player unit positions for flee detection
- `_movement_interval`: 100 ticks (10 seconds at 10Hz)
- `_creature_paths`, `_creature_patrol_points`, `_creature_patrol_index`, `_last_movement_tick`

### New Public Methods
- `set_hex_grid(grid: Node)`: Injects HexGrid for pathfinding
- `update_nearby_units(unit_hexes: Array[Vector2i])`: Updates unit positions

### Core Movement Logic (`_process_wildlife_movement()`)
Called every 100 ticks from `on_tick()`. For each creature:
1. **Behavior determination** based on threat + nearby units:
   - **Flee** (threat ≥ 3 + unit within 3 hexes): Moves away from nearest unit
   - **Patrol** (threat ≤ 2): Cycles between 2-3 habitat hexes
   - **Wander** (default): Random adjacent hex in same biome
2. **Pathfinds** using `HexGrid.find_path()` (A*)
3. **Moves one step** along path per interval
4. **Emits `wildlife_moved`** with updated position

### Helper Functions
- `_determine_behavior()`, `_pick_flee_target()`, `_pick_patrol_target()`, `_pick_wander_target()`, `_generate_patrol_points()`, `_as_vec2i()`

## Verification
- ✅ Content validator: 10,978 checks, 0 errors, 0 warnings
- ✅ Godot 4.7.2 headless: 300 ticks, no SCRIPT ERROR / Parse Error
- ✅ Godot 4.3 headless: 300 ticks, no SCRIPT ERROR / Parse Error
- ✅ Deterministic: Uses injected RNG callable
- ✅ Habitat respect: All behaviors prefer `habitat_biomes`
- ✅ Threat differentiation: Flee (≥3), Patrol (≤2), Wander (default)
- ✅ Slow movement: 100-tick interval (10s real-time at 10Hz)