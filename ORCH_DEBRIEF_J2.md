# ORCH_DEBRIEF_J2.md — Worker J2 Debrief

## Files Changed
- `godot/scenes/map.gd` — Extended spawn logic to instance heroes, boss, and props from faction data

## Gate Command Output

### Content Validator
```
python3 tests/validate_content.py
```
**Exit code: 0**
```
========================================================================
Prince Parody — Content Validation (content contract v2)
...
Files validated: 16 (16 passed, 0 failed, 0 missing)
Checks executed: 10938
Errors: 0
Warnings: 0

RESULT: PASS — all content satisfies contract v2
```

### Godot Headless (60 ticks)
```
godot-4 --headless --path godot --quit-after 60
```
**Exit code: 0** (no SCRIPT ERROR / Parse Error)
- FactionDatabase loads all 5 factions + 11 reference sets cleanly
- MAP: radius=16 tiles=817
- Runs 60 simulation ticks without script errors
- Only dummy-renderer resource-leak warnings (expected in headless mode)

## Description of Changes

### 1. New Constants Added
- `BOSS_IDS` — Maps faction IDs to boss GLB base names (`great_filing_cabinet` for Hegemony, `replica_cabinet` for Cargo Cult)
- `PROP_IDS` — Maps faction IDs to arrays of 5 prop GLB base names each (clipboard, document_chute, fax_machine, rubber_chicken, stamp)

### 2. New Root Nodes (for clean faction swaps)
- `_heroes_root` / `_hero_nodes` — Container + lookup for hero visuals
- `_boss_root` / `_boss_node` — Container + reference for boss visual
- `_props_root` / `_prop_nodes` — Container + lookup for prop visuals

### 3. New Spawn Functions
- `_spawn_heroes()` — Iterates `_faction["heroes"]` (2 per faction), places at fixed hexes near starting cluster, uses `GLBAssets.scaled_model("HERO_<token>_<hero_id>_01.glb")` with procedural capsule fallback
- `_spawn_boss()` — Spawns single faction boss at `Vector2i(0, -6)`, uses `GLBAssets.scaled_model("BOSS_<boss_id>_01.glb")` with large monolith fallback; wired as selectable enemy target (collision layer 4, meta for facsimile copying)
- `_spawn_props()` — Scatters 5 faction-specific props in a radius-3 spiral around origin, uses `GLBAssets.scaled_model("PROP_<id>_01.glb" / "PROP_cc_<id>_01.glb")` with small box fallback

### 4. Helper Factory Functions
- `_make_hero(def, at)` — Builds hero Node3D with GLB art, name label (name + title), selection ring, meta (id, name, title, lore, tone), and collider
- `_make_boss(boss_id, at)` — Builds boss Node3D with GLB art, "BOSS:" label, large selection ring, full enemy-target meta (hp 500, attack 25, defense 20), and collider
- `_make_prop(prop_id, at)` — Builds prop Node3D with GLB art, capitalized name label, prop meta

### 5. Integration Points
- `_ready()` — Creates new roots, calls `_spawn_heroes()`, `_spawn_boss()`, `_spawn_props()` after buildings, before wildlife
- `_swap_faction()` — Calls new spawn functions after `_clear_visual_nodes()`
- `_clear_visual_nodes()` — Frees all hero/boss/prop children, clears `_hero_nodes`, `_boss_node`, `_prop_nodes`

### 6. GLB Asset Resolution
All new entities use the existing `GLBAssets.scaled_model(filename, target_width, token)` API with the correct per-faction kit token (`_art_token`). Filenames follow the Blender pipeline naming conventions:
- Heroes: `HERO_hegemony_hero_chief_audit_officer_01.glb` / `HERO_cargo_cult_fax_knight_01.glb` etc.
- Boss: `BOSS_great_filing_cabinet_01.glb` / `BOSS_replica_cabinet_01.glb`
- Props: `PROP_clipboard_01.glb` etc. (Hegemony) / `PROP_cc_clipboard_01.glb` etc. (Cargo Cult)

All 5 factions now visually instantiate their 2 heroes, 1 boss, and 5 props in addition to the existing 10 buildings and 10 units.