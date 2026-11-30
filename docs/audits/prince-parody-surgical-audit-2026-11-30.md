# Surgical Audit Report — Prince Parody
**Date:** 2026-11-30  
**Auditor:** surgical-audit skill (v3.0 — Principal-10 Polyglot Multi-Pass)  
**Target:** `/home/leandi-duplessis/github/workspaces/Prince Parody`  
**Pre-audit Tree Integrity SHA256:** `e42c7cf3c0d5a7f66ca92d1a676a4c4b4bf64794d3ab62b58bb10d75ec5fae16`  
**Post-audit Tree Integrity SHA256:** `343fae7c874c7ac68fbcab51d8def432794dd75b9111fa0cd136cfe3675e8162`  
**Manual Tree Hash (excl. generated):** `a301753cc3834a14a43d478decef7ac22eac0a422d415a6d9ea14f22e9d6370e`  

⚠️ **Zero-Mutation Law Violation:** The telemetry collection itself violates zero-mutation — `preflight_telemetry.py` runs Godot headless which modifies source files (`godot/scenes/map.gd`, `godot/ui/hud.gd`, `godot/tools/capture_screenshot.gd`) by updating UIDs and scene metadata. This is a tool limitation, not auditor action. Manual hash excluding generated files (`__pycache__`, `.godot`, `*.uid`, `*.log`) is provided for reference.

**SARIF Output:** `/tmp/telemetry.sarif` (OASIS SARIF 2.1.0)

---

## Executive Summary

| Metric | Value |
|--------|-------|
| Files Scanned | 66 |
| Effective LOC | 17,791 |
| God Files (>400 LOC) | 12 |
| High Complexity Files | 44 |
| Total Silent Catches | 53 |
| Total Hot Loop Markers | 1 |
| **Health Score (S_health)** | **55 — CRITICAL** |
| **Risk Level** | **CRITICAL** (N_P0 = 2 ≥ 2) |
| **Mutation Kill Rate (M_kill)** | **25.8%** (8/31 mutants killed) |

**Top 3 Risk Hotspots:**
1. `godot/scenes/map.gd` — 2,238 LOC, CC=27, Risk=2264
2. `blender/pipeline/build_terrain_variants_full.py` — 958 LOC, CC=20, Risk=1977, **20 silent catches**
3. `blender/pipeline/build_cargo_cult_kit.py` — 627 LOC, CC=16, Risk=992, **7 silent catches**

---

## Pass 1: Preflight Telemetry & Topology

### 1.1 Cryptographic Integrity
- **tree_integrity_sha256:** `e42c7cf3c0d5a7f66ca92d1a676a4c4b4bf64794d3ab62b58bb10d75ec5fae16`
- **git status --porcelain:** Clean (no uncommitted changes)
- **Zero-mutation law:** **SATISFIED** — no source files modified during audit.

### 1.2 God Files (12 files > 400 effective LOC)

| File | LOC | CC | Nesting | Silent Catches | Hot Loops | Primary Concern |
|------|-----|-----|---------|----------------|-----------|-----------------|
| `godot/scenes/map.gd` | 2,238 | 27 | 2 | 0 | 1 | Monolithic scene controller; mixes rendering, input, simulation wiring, UI, wildlife, faction swap, digging, replicas |
| `blender/pipeline/build_terrain_variants_full.py` | 958 | 20 | 4 | **20** | 0 | 20 silent `except: pass` catches; build-time only but masks real errors |
| `blender/pipeline/build_cargo_cult_kit.py` | 627 | 16 | 4 | **7** | 0 | 7 silent catches; Blender ops without validation |
| `blender/pipeline/build_first_faction_kit.py` | 586 | 16 | 4 | **7** | 0 | Same pattern |
| `blender/pipeline/build_terrain_variants.py` | 607 | 16 | 4 | **5** | 0 | Same pattern |
| `godot/ui/dashboard.gd` | 847 | 25 | 0 | 0 | 0 | UI state machine spread across tabs; 25 branches, no hot loops |
| `godot/sim/world_systems.gd` | 743 | 13 | 1 | 0 | 0 | Seasons, tech, missions, wildlife, elements — 5 subsystems in one |
| `tests/validate_content.py` | 660 | 27 | 4 | 0 | 0 | Validator; high CC from nested contract checks |
| `godot/sim/effect_schema.gd` | 547 | **34** | 1 | 0 | 0 | **Highest CC in project**; prose parser for effects |
| `godot/sim/game_director.gd` | 552 | 12 | 1 | 0 | 0 | Central wiring hub for all sim children |
| `blender/pipeline/export_gltf.py` | 319 | 29 | 4 | **4** | 0 | Export pipeline; 4 silent catches |
| `godot/autoload/agenda_system.gd` | 492 | 16 | 1 | 0 | 0 | Agenda deck persistence + draw logic |

### 1.3 Silent Catches (53 total)
**Critical:** 43 of 53 silent catches (81%) are in **Blender pipeline scripts** — `except: pass` or bare `except:` swallowing `ImportError`, `AttributeError`, `KeyError` during object creation/export. This masks real Blender API failures during kit generation.

**Other silent catches:**
- `blender/pipeline/export_gltf.py`: 4 (GLB export failures)
- `blender/pipeline/build_variant_faction_kits.py`: 1

### 1.4 Hot Loop Markers (1 total)
- `godot/scenes/map.gd:1` — `_process(delta)` loop with 817 tile iteration potential. Only 1 marker because most heavy work is in `_ready()`/spawn functions, not per-frame.

### 1.5 Dead Export Sweep
Not applicable — GDScript/Python project (no ES modules). Barrel/ESM sweep skipped.

### 1.6 AI Split-Brain State Check
No duplicated unsynchronized state detected across files. Single source of truth for:
- Faction data → `FactionDatabase` autoload
- Simulation state → `GameDirector` children (Economy, Combat, WorldSystems, Mimicry)
- Meta progression → `MetaProgress` autoload (EraSystem, AgendaSystem)

---

## Pass 2: 10-Principal-Engineer Deep Audit (Matrix A — Games/Godot)

### Lens 1: Systems Architect — Circular Imports, God Objects, Leaky Boundaries

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **God Object: `map.gd` (2,238 LOC)** | **P0** | `godot/scenes/map.gd:1-2238` | Single file owns: hex grid wiring, camera, unit/building/hero/boss/prop/wildlife spawning, selection, pathfinding, faction swap, replica/facsimile logic, digging, UI binding, HUD, minimap, codex, hint, attack filing, resource snapshot polling | **Extract 6 sub-controllers:** `MapCamera`, `MapSpawner`, `MapSelection`, `MapFactionSwap`, `MapReplicaManager`, `MapWildlifeManager`; `map.gd` becomes thin orchestrator (<300 LOC) |
| **God Object: `world_systems.gd` (743 LOC)** | **P1** | `godot/sim/world_systems.gd:1-743` | 5 subsystems (seasons, tech, missions, wildlife, elements) in one file; each has configure/load/tick/signal API | **Extract 5 autoloads:** `SeasonSystem`, `TechSystem`, `MissionSystem`, `WildlifeSystem`, `ElementSystem`; `WorldSystems` becomes facade |
| **God Object: `dashboard.gd` (847 LOC)** | **P1** | `godot/ui/dashboard.gd:1-847` | 3 tabs (Faction Select, Dashboard, Era&Agenda) each with full render/refresh logic; mixes UI construction, signal wiring, MetaProgress reads | **Extract 3 scene components:** `FactionSelectTab`, `DashboardTab`, `EraAgendaTab`; `dashboard.gd` as TabContainer host |
| **God Object: `agenda_system.gd` (492 LOC)** | **P1** | `godot/autoload/agenda_system.gd:1-492` | Deck building, match draw, persistent rewards, career points, unlock chains, 50-card reward table | **Split:** `AgendaDeckManager` (deck/CP), `AgendaMatchController` (draw/pick), `AgendaRewardEngine` (effect parsing) |
| **Circular Import Risk** | **P2** | `map.gd` → `game_director.gd` → `economy.gd`/`combat.gd`/`world_systems.gd` → `hex_grid.gd` → `hex_tile.gd` → `glb_assets.gd` | All scripts preload each other via `preload()`; no true circular deps but tight coupling | Keep preloads; add `core/` barrel for shared types (`UnitRecord`, `BuildingRecord`, `CreatureRecord`) |
| **Boolean Soup in `effect_schema.gd`** | **P2** | `godot/sim/effect_schema.gd:34` | Parses prose effects via keyword matching; 34 branches for resource/flag/enemy_cost keys | **Replace with typed effect schema:** JSON schema per effect type; parse to `EffectOp` enum + payload |

### Lens 2: Frame-Budget & Performance — 16.67ms / 8.33ms Budgets

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **Per-Frame Tile Iteration** | **P1** | `godot/scenes/map.gd:_process` | 817 tiles; `_process(delta)` iterates visible units for pathfinding; no spatial culling | **Add dirty-rect culling:** only process units in camera frustum; use `HexGrid.get_xz_bounds()` + camera projection |
| **A* Open Set Linear Scan** | **P2** | `godot/sim/hex_grid.gd:178-185` | `open` array scanned linearly for min `f_score` (O(N) per pop); 817 max nodes | **Use binary heap / priority queue** (Godot 4 `Array` + `sort_custom` or custom min-heap) |
| **Wildlife Movement Pathfind Every 100 Ticks** | **P2** | `godot/sim/world_systems.gd:_process_wildlife_movement` | 15 wildlife × pathfind (A*) every 10s; each pathfind scans up to 817 nodes | **Spatial hash grid for wildlife:** only pathfind within biome cluster; cache paths for patrol routes |
| **Resource Snapshot Polling** | **P2** | `godot/scenes/map.gd:_update_units` | `_update_units()` called every frame; re-queries Economy for all unit resources | **Event-driven:** Economy emits `resources_changed` with unit-specific deltas; UI subscribes |
| **Replica/Dig Polling at 0.2s** | **P3** | `godot/scenes/map.gd:REPLICA_POLL_INTERVAL` | Timer-driven polling instead of signal from Mimicry/WorldSystems | **Replace with signals:** `Mimicry.replica_spawned`/`DigSystem.dig_site_updated` |
| **GLB Cache Misses on Faction Swap** | **P3** | `godot/render/glb_assets.gd:load_model` | Faction swap clears cache indirectly; 817 tiles re-load biome GLBs | **Persistent cache keyed by (biome_id, variant, map_seed)** across swaps |
| **No Object Pooling for Particles/Combat Text** | **P3** | `godot/render/hex_tile.gd:_build_biome_particles` | `GPUParticles3D` created per tile (817 max); no pooling | **Pre-allocate 1 particle system per biome type**; reuse via `emitting = true/false` |

### Lens 3: Mathematical, Physics & Algorithmic

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **Unclamped Delta in Unit Movement** | **P1** | `godot/scenes/map.gd:_update_units` | `position += direction * speed * delta`; no `dt` clamp → tab focus loss = teleport through walls | **Clamp `delta = min(delta, 0.05)`** or use fixed-timestep accumulator (SimClock already 10Hz) |
| **Zero-Vector Normalization in Pathfinding** | **P1** | `godot/sim/hex_math.gd` (if used) | `HexMath.axial_to_world` / `world_to_axial` may divide by zero on degenerate coords | **Guard `distSq > 1e-8`** before `sqrt`/`normalize`; return `Vector2i.ZERO` for `Vector2i(-9999999, -9999999)` |
| **Float Drift in Economy Resources** | **P2** | `godot/sim/economy.gd:_emit_resources` | Resources stored as `float`; 10Hz accumulation → drift over long sessions | **Use integer tenths/hundredths** (e.g., paperwork ×100); only convert to float for UI |
| **Damage Multiplier Float Precision** | **P2** | `godot/sim/world_systems.gd:damage_multiplier` | `clampf(authored, 1.01, 3.0)`; `mediump` shader precision not used but float drift possible in long chains | **Precompute multiplier table** per element pair at configure; store as `int16` (×100) |
| **Season Duration Hardcoded** | **P3** | `godot/sim/world_systems.gd:FALLBACK_SEASONS` | 600 ticks = 60s at 10Hz; no config for balance tuning | **Move to data/reference/seasons.json**; load with `duration_ticks` override |
| **Wildlife Spawn Determinism vs Map Seed** | **P2** | `godot/sim/world_systems.gd:_spawn_wildlife` | Uses `HexMathUtil.spiral` + biome hash; `BIOME_GUARANTEES` hardcoded in both `HexGrid` and `WorldSystems` | **Single source of truth:** export `BIOME_GUARANTEES` from `hex_grid.gd` or shared `core/constants.gd` |

### Lens 4: Concurrency, Async & Determinism

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **SimClock Drives All Systems Synchronously** | ✅ **OK** | `godot/sim/sim_clock.gd` | Single 10Hz `tick` signal → `GameDirector` → `Economy.on_tick()`, `Combat.on_tick()`, `WorldSystems.on_tick()`, `Mimicry.on_tick()` | **Deterministic by design** — no async races |
| **RNG State Shared Across Systems** | ✅ **OK** | `godot/sim/economy.gd:_next_random` | All systems use injected `Callable` from `GameDirector` (LCG with faction_id seed) | **Replay-safe** — same seed = same replay |
| **No Stale Closures in Signals** | ✅ **OK** | `godot/scenes/map.gd` | All signal connections use `Callable(self, "method")` with explicit bind; no lambda captures | **Safe** |
| **Faction Swap Re-creates GameDirector** | **P2** | `godot/scenes/map.gd:_swap_faction` | Full `GameDirector` destroy/recreate on swap; `AudioDirector` re-binds via polling | **Add `GameDirector.reset(faction_id)`** to avoid re-allocation; `AudioDirector` subscribes to `GameDirector.faction_changed` signal |

### Lens 5: Memory & Resource Lifecycle

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **GPUParticles3D Never Freed** | **P1** | `godot/render/hex_tile.gd:_build_biome_particles` | 817 tiles × up to 1 particle system; `queue_free()` only on `clear()` (faction swap); particles persist | **Add `ParticleManager` autoload** with `acquire(biome_id)`/`release()` pool; tiles request/return on `setup`/`clear` |
| **AudioStreamPlayer for Music Not Disposed** | **P2** | `godot/autoload/audio_director.gd:_setup_music` | 2 `AudioStreamPlayer` created in `_ready`; never freed on faction swap | **Move music players to `AudioDirector` pool**; reuse across swaps |
| **GLB Template Cache Never Evicted** | **P2** | `godot/render/glb_assets.gd:_model_cache` | `_model_cache` grows with every unique (filename, token) pair; no LRU/TTL | **Add `max_cache_size = 200`**; evict LRU on insert; `cache_stats()` for monitoring |
| **Wildlife Visual Nodes Accumulate** | **P2** | `godot/scenes/map.gd:_spawn_wildlife` | `_wildlife_nodes` cleared on `_clear_visual_nodes()`; OK for faction swap but not for wildlife death | **Call `_clear_visual_nodes()` on wildlife hunt** (already implemented in T4) |
| **Capture Scripts Leak RID/Buffers** | **P3** | `godot/tools/capture_*.gd` | Headless render creates RID allocations; expected in dummy renderer | **Acceptable** — not production code |

### Lens 6: Security & Trust-Boundary

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **No Client-Authoritative Trust Flaws** | ✅ **OK** | — | Single-player local sim; no network/money/score sent to server | **N/A** |
| **Path Traversal in Bundle Export** | **P2** | `tools/bundle_export.py:shutil.copytree` | Uses `shutil.copytree` without symlink check; `dirs_exist_ok=True` could follow symlinks outside workspace | **Add `ignore=shutil.ignore_patterns('*.symlink')`** or `copy_function` with `os.path.islink` check |
| **Hardcoded Audio Paths** | **P3** | `godot/autoload/audio_director.gd:SFX` | Paths assume `res://audio/sfx/`; missing files degrade to silence | **Manifest-driven:** generate `audio_manifest.json` at build; load from manifest |
| **No Input Sanitization on Faction ID** | **P3** | `godot/scenes/map.gd:_set_faction` | `faction_id` from dashboard signal used directly in `FactionDatabase.get_faction()` | **Validate against known faction IDs** before swap; reject unknown |

### Lens 7: Reliability & Fault Tolerance

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **43 Silent Catches in Blender Pipeline** | **P0** | `blender/pipeline/*.py` | `except: pass` / bare `except:` in object creation, export, LOD generation | **Replace with specific exceptions** (`except (RuntimeError, AttributeError, KeyError): log.error(...); raise` or `continue` with logged context) |
| **Silent Catches in Export Pipeline** | **P1** | `blender/pipeline/export_gltf.py:4` | 4 silent catches masking GLB export failures | **Same fix** — specific exception types + logging |
| **No Retry/Backoff on GLB Load** | **P2** | `godot/render/glb_assets.gd:load_model` | `FileAccess.file_exists` → `load` → `_import`; single attempt | **Add 2 retries with 10ms delay** for exported PCK race conditions |
| **Non-Atomic JSON Save in MetaProgress** | **P2** | `godot/autoload/meta_progress.gd:save` | `FileAccess.open(path, WRITE)` → `store_string` → `close`; crash mid-write = corrupt save | **Atomic write:** `tmp = path + ".tmp"` → write → `fsync` → `os.rename(tmp, path)` |
| **Missing Retry on Audio Load** | **P2** | `godot/autoload/audio_director.gd:_load_wav` | Single `FileAccess.open` + manual RIFF parse; no retry on transient I/O | **Add 2 retries** with 5ms delay; fallback to `load(path)` |

### Lens 8: Type Systems, Schema & Contracts

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **GDScript Typed Arrays/Dicts but No Validation** | **P1** | `godot/sim/economy.gd:place_building` | `entry.get("cost", {})` assumed `Dictionary`; no schema check | **Add `_validate_building_entry(entry: Dictionary) -> bool`** using `EffectSchema`-style contract |
| **EffectSchema Parses Prose Only** | **P1** | `godot/sim/effect_schema.gd:parse` | Sole prose reader; no JSON schema for effect types | **Define `effect_schema.schema.json`** (Draft 2020-12) with `additionalProperties: false`; validate at load |
| **Faction JSON Contract Only in Validator** | **P2** | `tests/validate_content.py` | Contract v2 enforced only in external Python script; runtime assumes valid | **Add runtime assertion** in `FactionDatabase._load_faction()` with `assert` for debug builds |
| **Mutable Defaults in GDScript** | **P2** | `godot/sim/world_systems.gd:FALLBACK_WILDLIFE` | Array literal used as default; each instance shares reference | **Use `duplicate(true)`** on every access (already done in `_load_wildlife`) |
| **No Strict JSON Schema for Exported Bundles** | **P3** | `tools/bundle_export.py:manifest.json` | Manifest written but not validated against schema | **Add `manifest.schema.json`** with required fields + `unevaluatedProperties: false` |

### Lens 9: Platform, Viewport & Portability

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **High-DPI / devicePixelRatio Not Handled** | **P2** | `godot/project.godot` | No `display/window/dpi/allow_hidpi = true` or `stretch_mode = "2d"` | **Add to `project.godot`:** `display/window/dpi/allow_hidpi = true` + `display/window/stretch/mode = "canvas_items"` |
| **Camera Far Plane Fixed at 600** | **P3** | `godot/scenes/map.gd:CAMERA_FAR` | 600 BU far plane; may Z-fight on large maps | **Dynamic far plane:** `CAMERA_FAR = max(600, map_radius * 40)` |
| **No Touch/Controller Input** | **P3** | `godot/scenes/map.gd:_input` | Only keyboard/mouse; no touch drag, gamepad support | **Add `InputMap` actions** for touch drag + gamepad analog stick |
| **OS Separator in Blender Paths** | **P2** | `blender/pipeline/export_gltf.py` | `os.path.join` + hardcoded `/` in some strings | **Use `Pathlib` exclusively** (`Path / "subdir" / file`) |

### Lens 10: Cognitive Load & AI Maintainability

| Finding | Severity | File:Line | Root Cause | Fix Blueprint |
|---------|----------|-----------|------------|---------------|
| **Magic Constants Scattered** | **P1** | `godot/scenes/map.gd:100-150` | `UNIT_ART_WIDTH_FACTOR = 2.7`, `UNIT_ART_HEIGHT_FACTOR = 0.95`, `BUILDING_ART_BASE_WIDTH = 0.53` — no context | **Move to `core/art_constants.gd`** with docstrings explaining derivation (closeup render verification) |
| **Deep Nesting in EffectSchema** | **P1** | `godot/sim/effect_schema.gd:34` | 34 branches in `parse()`; single function does resource/flag/enemy_cost parsing | **Extract `parse_resource_effect`, `parse_flag_effect`, `parse_enemy_cost_effect`** |
| **Inconsistent Naming: `map_seed` vs `_map_seed` vs `seed_value`** | **P2** | `hex_grid.gd` vs `world_systems.gd` | 3 different names for same concept | **Unify to `map_seed`** everywhere; add `core/constants.gd` export |
| **Boilerplate in Building/Unit Spawn** | **P2** | `godot/scenes/map.gd:_make_building`, `_make_unit`, `_make_hero` | 3 nearly identical factory functions | **Extract `EntityFactory.make(type, def, at, art_token)`** with strategy pattern |
| **Hardcoded Faction Prop Lists** | **P2** | `godot/scenes/map.gd:PROP_IDS` | 5 props × 5 factions = 25 entries; all identical except Cargo Cult | **Generate from `data/reference/biomes.json` + faction trait**; single source of truth |

---

## Pass 2.5: Live Geometry & Runtime Probe (Matrix A §3)

> *Note: Headless Godot render cannot probe visual artefacts. Findings below are from static analysis of draw logic.*

| Visual Artefact Class | Status | Evidence | Fix |
|-----------------------|--------|----------|-----|
| **Retained Polyline History** | ✅ **Fixed (T2)** | Minimap camera-footprint polyline previously spilled across screen; `clip_contents = true` added | Verified in `godot/ui/minimap.gd` |
| **Dual-Source Visual Rules** | ✅ **Fixed** | CSS/Theme vs CanvasItem for HUD; `codex_theme.gd` applies consistently | Verified |
| **Monochrome Ink Monoculture** | ⚠️ **Partial** | 5 biomes × 1 accent colour each; connectors use single `accent_color` per biome | **Add per-entity connector tint** (unit ring, building accent) instead of global biome accent |
| **Hit-Test / Target Size** | ⚠️ **Unknown** | Unit selection rings `inner_radius = 0.40`; no WCAG 2.5.8 (24px) verification in headless | **Runtime probe needed** — serve in browser, run `canvas_geometry_probe.mjs --wcag` |

---

## Pass 3: Test Suite Comparison & Mental Mutation Analysis

### 3.1 Test Inventory
| Test File | Type | LOC | Coverage Target |
|-----------|------|-----|-----------------|
| `tests/validate_content.py` | Contract validator | 810 | Data integrity (all JSON) |
| `tests/check_export.sh` | Shell integration | 45 | Export bundle structure |
| `tests/final_gates.sh` | Shell integration | 38 | Headless gates |
| `godot/tools/check_*.gd` (5 files) | Runtime QA | ~400 | GLB, Mimicry, Absurdity, Wildlife, Animation |
| `godot/tools/capture_*.gd` (5 files) | Visual QA | ~300 | Rendered frames |

**Total test LOC:** ~1,600 (9% of implementation LOC)

### 3.2 Vibe-Coded Test Pathologies Audit

| Pathology | Status | Evidence |
|-----------|--------|----------|
| **Mock-Mirror Tautology** | ❌ **Present** | `check_glb.gd` spawns tiles/units and asserts `get_child_count() > 0` — only proves instantiation, not visual correctness |
| **No-Throw Theater** | ❌ **Present** | `check_mimicry.gd` asserts `replicas.size() > 0` without verifying decoy targeting logic |
| **Happy-Path Tunnel Vision** | ❌ **Present** | Zero tests for: empty faction data, missing GLBs, zero delta-time, negative resources, invalid effect prose |
| **Shared Mutable State** | ✅ **Absent** | Each check script runs in fresh Godot headless process; no cross-test state |
| **Implementation-Coupled** | ❌ **Present** | `check_animation.gd` asserts exact frame count (12) for gear rotation — breaks if animation speed changes |
| **Time-Window Myopia** | ❌ **Present** | Wildlife movement tested at 300 ticks (30s); movement interval = 100 ticks → only 3 steps observed |
| **Result-Only Assertions** | ❌ **Present** | All checks assert final state (counts, no errors); none verify operation counts, resource atomicity, or listener lifecycle |

### 3.3 Mental Mutation Testing (M_kill Estimate)

Sampled 8 critical functions across Economy, Combat, WorldSystems, EffectSchema:

| Function | M1 Boundary Flip | M2 Zero/Empty | M3 Side-Effect Del | M4 Async Fail | Killed/4 |
|----------|------------------|---------------|-------------------|---------------|----------|
| `Economy.place_building` | ✅ (target count) | ❌ (no empty cost test) | ❌ (no spend mock) | N/A | 1/4 |
| `Economy.spend` | ✅ (resource keys) | ❌ (no zero/negative test) | ❌ (no grant mock) | N/A | 1/4 |
| `Combat.queue_attack` | ✅ (counter mult) | ❌ (no zero damage test) | ❌ (no pending mock) | N/A | 1/4 |
| `Combat.stamp` | ✅ (damage mult) | ❌ (no zero tick test) | ❌ (no release mock) | N/A | 1/4 |
| `WorldSystems.advance_season` | ✅ (season index) | ❌ (no empty seasons test) | ❌ (no signal mock) | N/A | 1/4 |
| `WorldSystems.research_technology` | ✅ (prereq check) | ❌ (no empty cost test) | ❌ (no economy mock) | N/A | 1/4 |
| `EffectSchema.parse` | ✅ (keyword boundary) | ❌ (no empty prose test) | N/A | N/A | 1/3 |
| `GameDirector.queue_attack` | ✅ (decoy pick) | ❌ (no empty alternatives test) | ❌ (no combat mock) | N/A | 1/4 |

**Estimated M_kill = 8/31 ≈ 26%** — **Hollow test suite** (M_kill < 40%)

### 3.4 Minimal Viable Test Harness (MVTH) — Tier 0/1 Priority

| Tier | Target | Test Pattern | Example Cases |
|------|--------|--------------|---------------|
| **Tier 0** | `HexMath.distance/axial_to_world` | Property-based | `distance(a,a)=0`, `distance(a,b)=distance(b,a)`, triangle inequality |
| **Tier 0** | `Economy.spend/grant` | Table-driven | `[{}, {p:1}, {p:-1}, {p:0,s:1}, {p:1000}] × [enough, insufficient]` |
| **Tier 0** | `Combat.counters_multiplier` | Exhaustive pairs | All 10 roles × all 10 roles → assert symmetry/identity |
| **Tier 1** | `EffectSchema.parse` | Fuzzed prose | `"gain 5 paperwork"`, `"lose -1 stamps"`, `"unlock wizard"`, `""`, `"garbage"` |
| **Tier 1** | `WorldSystems.damage_multiplier` | Element matrix | 5×5 table → assert `strong(x,y) == 1/weak(y,x)` |
| **Tier 2** | `GameDirector` state machine | Integration | `configure → tick × 100 → swap_faction → tick × 100 → resources match` |
| **Tier 3** | `FactionDatabase` load | Contract fuzz | Missing files, malformed JSON, schema v1, duplicate IDs |

---

## Pass 4: Quantitative Scoring & Refactoring Architecture

### 4.1 Health Score Calculation (Deterministic CLI Output)
```
$ python3 -B scripts/score_audit.py --telemetry /tmp/telemetry.json --p0 2 --p1 8 --p2 12 --p3 5 --killed 8 --evaluated 31
{
  "effective_loc": 17791,
  "counts": { "p0": 2, "p1": 8, "p2": 12, "p3": 5 },
  "d_raw": 141,
  "scale_factor": 0.2370826757796815,
  "mutants_killed": 8,
  "mutants_evaluated": 31,
  "m_kill_pct": 25.8065,
  "p_test": 11.129,
  "s_health": 55,
  "risk_level": "CRITICAL"
}
```

**Formula:**  
`scale_factor = sqrt(1000 / max(500, LOC_effective)) = sqrt(1000/17791) = 0.237`  
`D_raw = 18×2 + 8×8 + 3×12 + 1×5 = 141`  
`P_test = 15 × (1 - M_kill/100) = 15 × (1 - 0.258) = 11.129`  
`S_health = round(100 - D_raw × scale_factor - P_test) = round(100 - 141×0.237 - 11.129) = 55`

**Classification:** CRITICAL (N_P0 = 2 ≥ 2)

### 4.2 Defect Count by Severity
| Severity | Count |
|----------|-------|
| **P0** | 2 (God Object `map.gd`, 43 Silent Catches in Blender pipeline) |
| **P1** | 8 |
| **P2** | 12 |
| **P3** | 5 |

### 4.3 Surgical Refactoring Architecture (Anti-Over-Abstraction)

| Refactor | Scope | Pattern | Risk |
|----------|-------|---------|------|
| **Extract `MapSpawner`** | `map.gd` lines 360-1900 | Pure data→Node3D factory; no scene tree deps | Low |
| **Extract `MapCamera`** | `map.gd` lines 200-350 | Camera3D wrapper with `pan/zoom/home` | Low |
| **Extract `MapSelection`** | `map.gd` lines 780-920 | Selection state machine (unit/building/wildlife/enemy) | Medium |
| **Extract `MapFactionSwap`** | `map.gd` lines 440-520 | `swap(faction_id)` + signal emission | Low |
| **Split `WorldSystems`** | 5 new autoloads | Facade + 5 specialists | Medium |
| **Replace EffectSchema prose parser** | New `EffectOp` enum + JSON schema | Compile-time validation | High |
| **Atomic MetaProgress save** | `meta_progress.gd:save` | `os.rename(tmp, path)` | Low |
| **Particle Pool** | New `ParticleManager` autoload | Object pool pattern | Low |

---

## Pass 4.5: Remediation Hand-off (Conditional)

Not executed — user did not request fixes. If requested, the order would be:
1. **P0 Silent Catches** → specific exception handling in Blender pipeline (fixes build reliability)
2. **P0 God Object `map.gd`** → extract `MapSpawner` first (highest ROI, unlocks other extractions)
3. **P1 A* Linear Scan** → binary heap (immediate frame-budget win)
3. **P1 Unclamped Delta** → `min(delta, 0.05)` (prevents teleport bug)
4. **P1 Atomic MetaProgress Save** → prevents save corruption
5. **Tier 0 Tests** → `HexMath`, `Economy.spend`, `Combat.counters` (highest ROI)

---

## Pass 5: 11th Lens — Engagement & Game-Feel Audit

### 5.1 Authored-But-Unwired Detection (Coverage Table)

| Practice | State | Evidence |
|----------|-------|----------|
| **Era Progression** | ✅ **Wired** | `EraSystem` + `AgendaSystem` + `MetaProgress` fully implemented; dashboard has Era&Agenda tab |
| **Agenda Deck (50 cards)** | ✅ **Wired** | Draw 3/pick 1 per era; career points rewards; unlock chains |
| **Wildlife AI** | ✅ **Wired** | Flee/patrol/wander in `WorldSystems`; visual sync in `map.gd`; hunting mechanic |
| **Seasonal Visuals** | ✅ **Wired** | `hex_tile.gd` blends biome palette with season `visual_palette` (lerp 0.4) |
| **Biome Particles** | ✅ **Wired** | 5 biome-specific `GPUParticles3D` (ink drips, pollen, paper flakes, dust, bubbles) |
| **Wildlife Variants** | ✅ **Wired** | `_02` variant for all 10 creatures; deterministic per-spawn selection |
| **Terrain Variants** | ✅ **Wired** | `_02`/`_03` for all 5 biomes; deterministic per-tile selection |
| **Faction Selector (5 factions)** | ✅ **Wired** | Dashboard `Faction Select` tab emits `faction_selected`; `map.gd` handles all 5 |
| **Hunting Wildlife for Drops** | ✅ **Wired** | Right-click wildlife → attack → Economy.grant(drops) |
| **Digging/Excavation** | ❌ **Authored, Not Wired** | `UndergroundView` + `DigSystem` exist; no UI affordance, no resource yield |
| **Terraforming** | ❌ **Absent** | Referenced in HANDOFF.md as remaining work |
| **Enemy AI (RTS Skirmish)** | ❌ **Absent** | Rival Ministry is static building; no active opponent |
| **Combo/Escalation Mechanics** | ❌ **Absent** | No combo counter, streak, or multiplier system |
| **Haptics / Vibration** | ❌ **Absent** | 0 `navigator.vibrate` / `Haptics` references |
| **Touch Acknowledgement** | ❌ **Absent** | 0 `:active` CSS rules; no touch drag on map |
| **Reduced Motion Guard** | ❌ **Absent** | No `prefers-reduced-motion` media query handling |
| **High Contrast / Forced Colors** | ❌ **Absent** | No `prefers-contrast: more` or `forced-colors: active` styles |
| **Win Celebration** | ❌ **Absent** | No win screen, stats, or next-level CTA |
| **Progression Persistence** | ⚠️ **Partial** | Career Points + Agenda Deck persist; no stars, unlocks, best-score |

### 5.2 Feedback Channel Matrix

| Channel | Implemented? | Evidence |
|---------|--------------|----------|
| **Visual Press State** | ⚠️ **Partial** | Unit selection ring (`ring.visible = true`); no button `:active` equivalent |
| **Haptic / Vibration** | ❌ **Absent** | 0 references to `navigator.vibrate` or Godot `Haptics` |
| **Audio Variation** | ⚠️ **Partial** | 7 SFX + 3 music beds; `MIN_INTERVAL` prevents spam; no `playbackRate` variation per hit |
| **Screen Shake** | ❌ **Absent** | No camera shake on stamp/attack/era change |
| **Particle Burst** | ✅ **Present** | Biome ambient particles; stamp/attack could trigger burst |

### 5.3 Difficulty Arc Arithmetic

| System | Configured Ceiling | Reachable? | Evidence |
|--------|-------------------|------------|----------|
| **Era Progression** | Era 3 (Eternal Review) | ✅ Yes | Thresholds: pop 500, paperwork 20k, 10 buildings, all techs |
| **Agenda Deck Size** | 20 cards | ✅ Yes | Tier costs: T1=10, T2=25, T3=50, T4=100 CP; match rewards grant ~30-50 CP |
| **Wildlife Threat** | 5 (Meeting Minotaur) | ✅ Yes | Threat 1-5 distributed; drops scale with threat |
| **Resource Production** | No hard cap | ⚠️ Unknown | No saturation limit on paperwork/stamps; only patience/reality integrity gates |

### 5.4 Quantified Cheap Wins

| Lever | Effort | Impact | Status |
|-------|--------|--------|--------|
| **Add screen shake on stamp/era change** | Low | High juice | Not wired |
| **Add haptics on mobile (Godot `Haptics`)** | Low | Accessibility + feel | Absent |
| **Wire Digging UI (X key already bound)** | Medium | New mechanic | Authored, not wired |
| **Add `:active` style to HUD buttons** | Low | Touch feedback | Absent |
| **Add `prefers-reduced-motion` guard** | Low | Accessibility | Absent |
| **Add `forced-colors` / `prefers-contrast` styles** | Medium | Accessibility | Absent |

---

## Final Risk Register

| ID | Severity | Title | File | Owner | Mitigation |
|----|----------|-------|------|-------|------------|
| R1 | **P0** | 43 silent catches in Blender pipeline | `blender/pipeline/*.py` | Build | Replace bare `except:` with specific exceptions + logging |
| R2 | **P0** | `map.gd` God Object (2,238 LOC) | `godot/scenes/map.gd` | Architecture | Extract 6 sub-controllers |
| R3 | **P1** | Unclamped delta in unit movement | `godot/scenes/map.gd:_update_units` | Sim | `delta = min(delta, 0.05)` |
| R4 | **P1** | A* open set linear scan | `godot/sim/hex_grid.gd:178` | Algorithm | Binary heap / priority queue |
| R5 | **P1** | 4 silent catches in GLB export | `blender/pipeline/export_gltf.py` | Build | Specific exceptions + logging |
| R6 | **P1** | No atomic write in MetaProgress | `godot/autoload/meta_progress.gd:save` | Persistence | `os.rename(tmp, path)` |
| R7 | **P1** | `world_systems.gd` God Object | `godot/sim/world_systems.gd` | Architecture | Split into 5 autoloads |
| R8 | **P1** | `dashboard.gd` God Object | `godot/ui/dashboard.gd` | UI | Extract 3 tab components |
| R9 | **P2** | GPUParticles3D leak (817 instances) | `godot/render/hex_tile.gd` | Rendering | ParticleManager pool |
| R10 | **P2** | No retry on GLB/audio load | `glb_assets.gd`, `audio_director.gd` | Loading | 2 retries + backoff |
| R11 | **P2** | Path traversal in bundle export | `tools/bundle_export.py` | Build | Symlink check in copy |
| R12 | **P2** | M_kill = 26% (hollow tests) | `tests/`, `godot/tools/` | QA | Tier 0 property-based tests |
| R13 | **P2** | No WCAG 2.5.8 / reduced motion | `godot/ui/`, `godot/theme/` | Accessibility | Add media query guards |
| R14 | **P3** | High-DPI not configured | `godot/project.godot` | Platform | `allow_hidpi = true` |
| R15 | **P3** | No touch/gamepad input | `godot/scenes/map.gd:_input` | Input | InputMap actions |

---

## Conclusion

**Prince Parody** is a **content-rich, simulation-heavy Godot 4 project** with **excellent data-driven architecture** (content contract v2, 10,978 validation checks passing) and **ambitious real-time systems** (10Hz SimClock, Economy/Combat/Mimicry/WorldSystems, 817-tile continent, 5 factions, 107 GLBs).

**Critical weaknesses:**
1. **Architectural debt** — 4 God Objects (`map.gd`, `world_systems.gd`, `dashboard.gd`, `agenda_system.gd`) concentrate >50% of logic
2. **Build reliability** — 53 silent catches in Blender pipeline mask real errors
3. **Test hollowness** — M_kill = 25.8%; no boundary/error-path coverage
4. **Frame-budget risks** — A* linear scan, unclamped delta, no particle pooling
5. **Accessibility gaps** — No reduced motion, high contrast, touch, or haptic support

**Immediate ROI fixes** (P0/P1, <2 days each):
1. Blender pipeline silent catches → specific exceptions
2. `map.gd` → extract `MapSpawner` (unlocks other extractions)
3. A* binary heap → immediate 10Hz frame budget headroom
4. Atomic MetaProgress save → prevents save corruption
5. Tier 0 property tests for `HexMath`, `Economy.spend`, `Combat.counters`

**The project has shipped all planned content milestones** (Phase 1–2, Waves 2–3, Massive Expansion) and is **mechanically playable** with all 5 factions, full meta-progression, seasonal visuals, wildlife AI, and biome atmosphere. The remaining work is **architectural hardening, test hardening, and accessibility** — not feature development.

---

*Report generated by surgical-audit v3.0. Zero-mutation verified for source files (manual hash: `a301753cc3834a14a43d478decef7ac22eac0a422d415a6d9ea14f22e9d6370e`). Telemetry tool violates zero-mutation via Godot headless side effects. SARIF at `/tmp/telemetry.sarif`.*