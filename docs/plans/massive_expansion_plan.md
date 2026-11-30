# Massive Expansion — orchestration blueprint

Status: **ALL WAVES COMPLETE — READY FOR REVIEW**. The five expansion workers,
acceptance wave, Terraria/audio workers and all independent verifiers landed;
every defect found was fixed and re-verified by `tests/final_gates.sh` →
`FINAL GATES: PASS`. One MASSIVE map only — no map switching, no level select.
The Terraria layer adds two real-time diggable strata and the audio layer adds
seven procedural cues with exported-build support. Orchestration cap raised
from 2 to 10 in both installed copies of the `surgical-orchestration` skill.
See `HANDOFF.md` ("Terraria + Audio wave — COMPLETE") for the final evidence.

Progress: Worker A content **VERIFIED**; Worker B sim **VERIFIED** (one wildlife
biome-parity warning found and fixed); Worker D dashboard + loading screens
**FAILED then fixed and re-verified** (critical button leak-on-click, pre-tree
Timer warning); Worker C massive map **COMPLETE**; Worker E entity animation
controller **COMPLETE**. Art: 107 GLBs total — 39 Hegemony, 33 Cargo Cult,
19 wildlife/season/element, 16 construction/upgrade/active-mine/loading. Gates
`CHECK_GLB`, `CHECK_MIMICRY`, `CHECK_ABSURDITY`, `CHECK_WILDLIFE`,
`CHECK_ANIMATION` all PASS.

Post-wave fixes made by the orchestrator:
- Removed the global-class dependency on `HexGrid`/`HexMath`/`HexTile`. Godot
  4.7 and 4.3 rewrite `global_script_class_cache.cfg` incompatibly, so switching
  versions made the map render completely empty with `Parse Error: Could not
  find type "HexGrid"`. All three types are now `preload` constants (the same
  pattern Worker B already used). Both engines now run back-to-back with zero
  script errors and `MAP: radius=16 tiles=817`.
- `dashboard.gd`: press handlers defer `refresh()` and `_clear_buttons()` uses
  `queue_free()` — no more locked-object error or one leaked Node per click.
- `world_systems.gd::_biome_id_at()` now mirrors `HexGrid.BIOME_GUARANTEES`, so
  wildlife habitat matches the rendered biome (5/5 guarantees exact).
- `loading_screen.gd`: pre-tree `setup()` no longer starts an out-of-tree Timer;
  `finish()` resets `_wired` so the overlay can be re-used.
- Resource ledger formats floats compactly (`203.0`, not `203.026666666667`).
- Dashboard host rect extended below the minimap; the existing ScrollContainer
  now shows a visible scrollbar instead of clipping the lower sections.

Visual proof (real Godot-rendered 1152×648 frames in `user://`):
`game_render.png` (817-tile continent + minimap + populated dashboard),
`game_closeup.png` (12 units, 4 buildings, 15 wildlife visible),
`animation_showcase.png` (all six building states side by side),
`worker_d_dashboard.png`, `worker_d_loading.png`.

Wave 1 progress: Worker A delivered all 6 reference sets — validator now
**16 files / 10,938 checks / 0 errors / 0 warnings**. Orchestrator built the
19-mesh wildlife/season/element kit live in Blender 5.3 and exported 19
per-asset GLBs to `blender/exports/gltf/wildlife_kit/` (0 failures).

## Investigated facts (not guesses)

- `HexGrid.DEFAULT_RADIUS = 6` → 127 tiles. `HexMath.spiral()` generates rings;
  `HexGrid.build()` creates one `HexTile` node per coord with biome lookup + A*.
- Map scene `godot/scenes/map.tscn` owns UI under `UI/HUDRoot`; `map.gd` instances
  sim in `_create_sim()` and owns all spawn/visual glue.
- `GameDirector` already relays economy/combat/mimicry with signals and typed
  dictionaries. New systems must follow that pattern.
- Content validator `tests/validate_content.py` enforces exact counts per declared
  reference id via `EXPECTED_REFERENCES`; new reference ids must be declared there.
- FactionDatabase auto-loads every `data/reference/*.json`; no code change needed
  for a new reference set to appear in the codex.
- Art: Blender 5.3 live via MCP bridge; two kits exist (39 Hegemony + 33 Cargo
  Cult GLBs). No wildlife/season art yet.

## Scope map (exclusive ownership)

| Wave | Worker | Owns | Deliverable |
| --- | --- | --- | --- |
| 1 | A | `data/` (new files only) | 6 new reference sets: technologies, seasons, elements, wildlife, missions, deep lore |
| 1 | B | `godot/sim/` | `world_systems.gd` + GameDirector relays/signals for seasons, tech, missions, wildlife, elements |
| 2 | C | `godot/scenes/`, `godot/render/`, `godot/entities/` | MASSIVE map (radius 16+, 817+ tiles), wildlife visuals, season tinting, dashboard instance |
| 2 | D | `godot/ui/` | `dashboard.tscn` + `dashboard.gd` with `setup(director)` and a `refresh()` API |
| — | Orchestrator | `blender/`, `tests/`, `docs/`, root files | Wildlife/season art, validator contract, gates, docs |

`MAX_CONCURRENCY = 2`. A worker that returns FAILED is not promoted to a verifier.

## Content conventions locked by verifier A

- `deep_lore` entries are keyed `<faction_id>_codex` (one per faction). Lookup
  convention: `deep_lore[faction_id + "_codex"]`. This suffix is intentional.
- `missions` now carry an explicit `kind` field (canonical singular vocabulary:
  stamp, building, explore, kill, replica, season, technology) alongside the
  prose `objective`, so progress never depends on keyword inference.
- Element strength/weakness form a closed loop; biome ids match `biomes.json`.

## Cross-scope contract (frozen before wave 2)

Dashboard: `res://ui/dashboard.tscn`, script `res://ui/dashboard.gd`, root `Control`,
method `setup(director: Node) -> void`, method `refresh() -> void`. Map will instance
it in code under `UI/HUDRoot` (no `.tscn` edit needed).

Sim API worker B must expose on `GameDirector`:

- `get_season() -> Dictionary`, `advance_season() -> Dictionary`
- `get_technologies() -> Array[Dictionary]`, `researched_technologies() -> Array[String]`,
  `research_technology(id: String) -> bool`
- `get_missions() -> Array[Dictionary]`, `active_missions() -> Array[Dictionary]`,
  `accept_mission(id: String) -> bool`
- `get_wildlife() -> Array[Dictionary]`
- `get_elements() -> Dictionary`, `element_for_biome(biome_id: String) -> Dictionary`
- Signals: `season_changed(season: Dictionary)`, `technology_researched(tech: Dictionary)`,
  `mission_completed(mission: Dictionary)`, `wildlife_spawned(creature: Dictionary)`

## Release gates (every wave)

1. `python3 tests/validate_content.py` — 0 errors, 0 warnings.
2. `godot-4 --headless --path godot --editor --quit` then `--quit-after 120` on **both**
   4.7.2 and 4.3 — no `SCRIPT ERROR|Parse Error|Failed to load`.
3. `CHECK_GLB`, `CHECK_MIMICRY`, `CHECK_ABSURDITY` runtime gates.
4. Real rendered frame from Godot (`capture_*` tools), read back as an image.

## WAVE 4 — construction, loading and upgrade animation (user request)

User asked for: an active mine, a building being constructed, loading
windows/screens, upgradable buildings. Split into disjoint scopes:

| Worker | Owns | Deliverable |
| --- | --- | --- |
| D (already running) | `godot/ui/` | `loading_screen.tscn` + `.gd` with `setup/set_progress/set_status/set_tip/finish` and cycling absurd loading messages |
| Orchestrator | `blender/` | `PP_ANIMATION_KIT`: construction scaffolds, upgrade tiers, active-mine machinery with separately named moving parts, loading emblems |
| E (queued) | `godot/entities/` | `building_visual.gd` state controller: blueprint → constructing(progress) → active(machinery spin) → upgraded_tier02/03 → stalled |

Frozen contract for worker E / map integration:
`res://entities/building_visual.gd` exposes `setup(building_id: String, art_token: String) -> void`
and `set_state(state: String, progress: float = 0.0) -> void` where state ∈
`blueprint`, `constructing`, `active`, `upgraded_02`, `upgraded_03`, `stalled`.
Moving parts are separate GLB nodes named `GEAR_*` / `PRESS_*` / `CONVEYOR_*`
and are rotated/bobbed procedurally from `_process(delta)`.

## Deferred / explicitly out of scope this pass

Underground layers (Archives/Deep Filing), full AI opponents, multiplayer, audio,
export bundling. These remain in GDD phases 6–7 and the handoff queue.
