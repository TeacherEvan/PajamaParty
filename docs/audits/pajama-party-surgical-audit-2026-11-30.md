# Surgical Audit Report: Pajama Party

| Audit Metadata | Specification |
| :--- | :--- |
| **Audit Date** | 2026-11-30 |
| **Audited Scope** | `godot/`, `data/`, `tests/`, `blender/pipeline/`, `docs/plans/` (78 implementation files, 14 runtime gates, 24,409 effective LOC; 18 god files, 53 high-complexity files) |
| **Tech Stack & Runtime** | Godot 4.3 / 4.7.2 (GDScript), Python 3 stdlib, Blender 5.3 (bpy), ffmpeg; headless gates + rendered Godot PNG proof frames |
| **Pre/Post Audit SHA-256** | `5669c282ca05aca9` / `5669c282ca05aca9` (`5669c282ca05aca9f023a785976a95635656a7ead1fcefddc4ae271caa9f55c1`) — **VERIFIED ZERO MUTATION** |
| **Deterministic Health Score** | **`80 / 100`** (`D_raw = 45`, `P_test = 11.0`, `M_kill = 26.7%`) |
| **Vibe-Debt Risk Level** | **`HIGH`** (one P0 present: HIGH overrides score band by rubric) |

## 1. Executive Architecture & Vibe-Debt Triage

The repository is a real-time Godot hex-continent RTS with a data/content layer outside `res://`, a 10 Hz `SimClock` driving Economy/Combat/WorldSystems, and three successive additive upgrade contracts. The dominant failure mode is **split-brain state across three representations of one unit**: `UnitActor.stats` (map/combat), `Economy._units[i]` (authoritative sim record), and `UnitUpgradeSystem._states[unit_id]` (rank bookkeeping). Contract v4 writes 50 authored upgrades into the middle representation only, and six of the ten ability kinds write to fields nothing in gameplay reads. The other four are either zeroed by `Economy.on_tick()` (buffs, heal_rate) or only mirrored into a scalar computed once at registration (upkeep). Presentation is genuinely good — ten distinct exported ornaments render in `unit_upgrades.png`, and the HUD/nametag update on the same frame — so the feature *looks* complete while being mechanically inert. Gates are numerous (14) and shape-rigorous, but assert field presence rather than post-tick behavior, which is why `FINAL GATES: PASS` coexists with this P0. There are no silent catches, no unguarded external network trust boundary, and the frame loop is largely allocation-conscious (minimap is dirty-gated and throttled to 30 Hz).

| Severity Tier | Count | Deduction Weight | Primary Failure Domains |
| :--- | :--- | :--- | :--- |
| **P0 — Critical (Crash / Data Loss / Security / Leak)** | `1` | `-18 pts ea` | `godot/sim/unit_upgrade_system.gd:282-361`, `godot/sim/economy.gd:212,279-293,352-353`, `godot/scenes/map.gd:2050-2054,2263-2266`, `godot/sim/combat.gd:261-268` — all ten v4 kinds are write-only, tick-wiped, or applied to a detached copy |
| **P1 — High (Frame-Budget / Race / Logic Bug)** | `2` | `-8 pts ea` | `godot/sim/game_director.gd:176` ignores `configure()` failure; `godot/tools/check_glb.gd:10-24` validates only two kit models, not the ten new role GLBs |
| **P2 — Medium (God File / Split-Brain State / Debt)** | `3` | `-3 pts ea` | `data/SCHEMA.md:209` contract drift on `effects`; `godot/sim/unit_upgrade_system.gd:136-145` comment/implementation mismatch; `godot/scenes/map.gd:715,800` unclamped movement delta |
| **P3 — Low (Magic Constants / DX / Portability)** | `2` | `-1 pt ea` | `godot/scenes/map.gd` (2,472 LOC god file) and `tests/validate_content.py` (1,344 LOC); procedural fallback meshes rebuilt per rank refresh |

### High-Risk File Telemetry Hotspots

| File Path | Effective LOC | CC / Branch Density | Silent Catches | Primary Vibe-Debt Signature |
| :--- | :--- | :--- | :--- | :--- |
| `godot/scenes/map.gd` | 2,472 | 31 / — | 0 | God file: input, camera, spawning, selection, upgrades, digs, minimap; max function 112 LOC |
| `tests/validate_content.py` | 1,344 | 32 / — | 0 | God validator: nested loop depth 5, max function 197 LOC |
| `godot/ui/dashboard.gd` | 877 | 25 / — | 0 | Large UI builder with 105-LOC functions |
| `godot/sim/economy.gd` | 808 | 22 / — | 0 | Tick snapshot resets collide with externally written unit state |
| `godot/sim/world_systems.gd` | 743 | 13 / — | 0 | Broad event/AI dispatch, moderate CC |
| `godot/tools/check_unit_upgrades.gd` | 701 | 32 / — | 0 | 66 assertions, all shape/presence; no post-tick persistence assertion |

## 2. The 10-Principal-Engineer Deep Audit

### Lens 1 — Systems Architect

- **[P0-1] Contract v4 upgrades are mechanically inert (three-representation split brain)** — `godot/sim/unit_upgrade_system.gd:282-361`, `godot/sim/economy.gd:212,221,279-293,352-353`, `godot/scenes/map.gd:2050-2054,2263-2266`, `godot/sim/combat.gd:261-268`
  - **Root Cause Mechanism:** `upgrade_unit()` spends resources and writes effects to the *Economy* unit record (`unit_upgrade_system.gd:245-250`). That record is a `duplicate(true)` copy of the authored stats made at `register_unit()` (`economy.gd:212`). Combat damage is computed from `UnitActor.to_dict()` → `actor.stats` (`unit.gd:54-70`, `map.gd:2050-2054`, `combat.gd:261-268`), which is a *different* dictionary. Meanwhile `economy.on_tick()` zeroes `unit["buffs"]`, `heal_rate`, `shielded`, `healed`, `xp_boost`, `decoy_field` every 100 ms (`economy.gd:288-293`) and rebuilds buffs only from `_active_abilities` (building upgrades, `economy.gd:855-860`). There is no code path that re-applies `unit_upgrade_effects` on tick and no code path that feeds those effects to Combat or Map.
  - **Deterministic Trigger & Failure Mode:** Buy any `stat_boost` or `heal` rank with `Y`, wait one 10 Hz tick (≤100 ms), then file an attack: `buffs` and `heal_rate` are `{}` / `0.0`, so attack/defense/move and healing are unchanged. For the other eight kinds, nothing ever reads the written field at all: `gather_multipliers` (`:312-313`), `build_speed_percent` (`:315-317`), `repair_rate` (`:319-321`), `vision_radius` (`:331-333`), `transport_capacity` (`:335-337`), `unlocked_abilities` (`:347-353`), `morale` (`:343-345`; Economy's "morale" is the global `patience` pool, not this field), and `stats.upkeep` (`:339-340`; Economy drains the separately accumulated `_upkeep` scalar from `economy.gd:221,352-353`, which is never recomputed). All 50 ranks cost real resources and emit real signals; zero change the simulation.
  - **Surgical Fix Specification:** Establish one authoritative unit-state record. Preferred minimal change: (a) make `Economy` own persistent `unit_upgrade_effects` and re-apply them at the start of every `on_tick()` *after* the reset at `:288-293`, using the same dispatch table as `UnitUpgradeSystem._apply_ability()` extracted into a pure shared helper; (b) change `GameDirector.queue_attack()`/`Combat` to resolve stats from `Economy.get_tracked_units()` by id instead of trusting caller-supplied `actor.stats`; (c) recompute `_upkeep` from tracked units on change rather than caching it at registration. Add an assertion that a 5-rank unit's `attack`, `heal_rate` and `upkeep` differ from a 0-rank unit **after at least two ticks**.

- **[P1-1] `configure()` failure is ignored, leaving a half-indexed system live** — `godot/sim/unit_upgrade_system.gd:46-92`, `godot/sim/game_director.gd:172-177`
  - **Root Cause Mechanism:** `configure()` returns `false` when any of the ten tracks is missing or short, but it returns *after* partially populating `_roles`/`_upgrades`; it does not clear the partial index on failure. `GameDirector.setup()` calls `unit_upgrades.call("configure")` without reading the result.
  - **Deterministic Trigger & Failure Mode:** One role JSON missing or truncated at runtime (bundled data drift, bad export, modded file) → `get_next_upgrade()` returns `{}` for that track, `Y` silently refuses, HUD shows an empty inspector, and no error is surfaced to the player or logs.
  - **Surgical Fix Specification:** In `configure()`, index into a temporary dictionary and publish only on full success (atomic swap), then clear on failure. In `GameDirector`, assert the boolean result, set a public `unit_roles_ready` flag, and have map/HUD gate the `Y` hint on it; log a `push_error` with the missing role names.

### Lens 2 — Frame-Budget & Performance

- **N/A (no P0/P1 finding).** `minimap.gd:44-72` is dirty-gated and throttled to ~30 Hz; `map.gd:715-731` uses accumulators for replica/dig polling. `_update_units()` allocates one `Array[Vector2i]` plus transient `Vector3`s per frame (`map.gd:788-808`); at ~50 units this is negligible relative to the 16.67 ms budget. Shipped media is large (250 exported GLBs) but exports bundle 247 and load through a cached `GLTFDocument` template (`glb_assets.gd:60,125-150`).

### Lens 3 — Mathematical, Physics & Algorithmic

- **N/A (no defect).** Zero-vector poisoning is guarded: `map.gd:799-808` checks `remaining < 0.001` before dividing. Camera damping uses frame-rate-independent `exp(-10*delta)` (`map.gd:770`) and delta is clamped to 0.05 s for camera pan (`:761`). Economy clamps all resources (`economy.gd:935-945`).

### Lens 4 — Concurrency, Async & Determinism

- **N/A (no defect).** The sim is single-threaded with a fixed 10 Hz tick; role mapping uses a deterministic byte-sum (`unit_upgrade_system.gd:139-145`); directory listing is sorted (`:60`), so load order is stable across sessions.

### Lens 5 — Memory & Resource Lifecycle

- **N/A (no P0/P1 finding).** `GLBAssets._model_cache` is intentionally process-lifetime. `UnitUpgradeVisual._clear()` uses `queue_free()`, so a same-frame re-rank briefly leaves stale children but cannot dangle. `capture_unit_upgrades.gd:51-72` now frees its sim nodes before `quit()`, removing the earlier exit-time leak noise.

### Lens 6 — Security & Trust-Boundary

- **N/A — no network, auth, payments or user-supplied executable input.** All content is local JSON validated offline by `tests/validate_content.py`; all paths are built with `path_join()` from fixed relative roots (`unit_upgrade_system.gd:32-41`). No `shell=True`, no secret material, no dynamic code execution from content.

### Lens 7 — Reliability & Fault Tolerance

- **[P1-1] (also Lens 1) silent partial initialization** — `godot/sim/unit_upgrade_system.gd:46-92`, `godot/sim/game_director.gd:176`. See Lens 1 for mechanism, trigger and fix. Telemetry reports **0 silent catches** across all 78 scanned files.
- **[P1-2] No content-integrity gate for the ten new role ornaments** — `godot/tools/check_glb.gd:10-24`, `tests/check_export.sh:74-79`
  - **Root Cause Mechanism:** `check_glb` resolves only a Hegemony and a Cargo Cult unit model through `GLBAssets`. `check_export.sh` asserts that ten `UPG_ROLE_*.glb` files *exist* in the PCK, not that their JSON chunk contains the expected named node and `MAT_` materials. A zero-byte, misnamed or corrupted ornament therefore passes CI and degrades silently to `UnitUpgradeVisual._procedural_token()`.
  - **Deterministic Trigger & Failure Mode:** Re-export with a broken modifier, or accidentally truncate one GLB → all gates stay green; the proof frame is manual and would show a generic token instead of the intended silhouette.
  - **Surgical Fix Specification:** Extend `check_glb.gd` to iterate all ten `UPG_ROLE_<role>_01.glb` through `GLBAssets.scaled_model(..., "unit_role")`, assert a non-null node, non-empty AABB, triangle count < 600 and at least one `MAT_` material; print `CHECK_GLB_ROLES: PASS (ornaments=10)`.

### Lens 8 — Type Systems, Schema & Contracts

- **[P2-1] Contract v4 drift: `effects` is documented as optional despite the approved plan requiring exact keys** — `docs/plans/unit_roles_upgrade_plan.md` §2, `data/SCHEMA.md:209`, `tests/validate_content.py` (v4 upgrade validation)
  - **Root Cause Mechanism:** The plan specifies exact upgrade keys `id, level, name, ability, effects, cost, tone, lore`; all 50 shipped files omit `effects`, so the validator and SCHEMA were relaxed to call it optional. Nothing in the runtime reads `effects` at all.
  - **Deterministic Trigger & Failure Mode:** A future faction adds a real prose `effects` array expecting it to be interpreted (as v2 buildings are by `effect_schema.gd`); it is silently ignored, producing another inert upgrade.
  - **Surgical Fix Specification:** Either remove `effects` from the v4 contract and plan explicitly (if prose is intentionally unused), or implement it through `EffectSchema.parse()` on the unit record and restore exact-key validation. Do not leave two contradictory contracts.
- **[P2-2] Role mapping documented as codepoints, implemented as UTF-8 bytes** — `godot/sim/unit_upgrade_system.gd:136-145`
  - **Root Cause Mechanism:** The comment says "sum the unit id's unicode codepoints"; the implementation sums `to_utf8_buffer()` bytes. Identical for ASCII snake_case ids, divergent for any non-ASCII id.
  - **Deterministic Trigger & Failure Mode:** A future localised/custom unit id with a multi-byte character lands on a different role track than the documented contract predicts; gates that compute the same byte sum will not notice.
  - **Surgical Fix Specification:** Update the comment and plan to say "UTF-8 byte sum" (preferred — keeps 4.3/4.7 compatibility), or implement a portable codepoint sum with `to_utf8_buffer()` decoding and assert agreement on all authored ids.

### Lens 9 — Platform, Viewport & Portability

- **N/A (no defect).** Both Godot 4.7.2 and 4.3 editor scans and 120-tick runs are clean; `glb_assets.gd:69-85` prefers live authored kits in editor and bundled `res://` in exports; no OS-separator or DPI coupling found.

### Lens 10 — Cognitive Load & AI Maintainability

- **[P2-3] Unclamped delta in unit movement while the camera path is clamped** — `godot/scenes/map.gd:715,800,808` (contrast `:761`)
  - **Root Cause Mechanism:** `_update_units()` uses raw `delta` for `step = actor.speed * delta`; the camera path explicitly clamps to 0.05 s. A tab-focus stall therefore produces a large one-frame positional jump. It cannot skip hexes (only one hex is advanced per frame), so the impact is visual rather than logical.
  - **Deterministic Trigger & Failure Mode:** Background the game for ≥1 s while a unit is walking, then refocus: the unit visibly teleports to the next hex centre.
  - **Surgical Fix Specification:** `var step: float = actor.speed * minf(delta, 0.05)` to match the camera policy; add a QA assertion that per-frame position delta never exceeds `speed * 0.05`.
- **[P3-1] God files concentrate unrelated concerns** — `godot/scenes/map.gd` (2,472 effective LOC, max function 112) and `tests/validate_content.py` (1,344 LOC, nesting depth 5, max function 197). Neither is broken, but both raise the cost of safe edits; extract frame-loop/unit-actor and validator sub-checks into sibling modules without changing behavior.
- **[P3-2] Procedural fallback tokens rebuild meshes on every rank refresh** — `godot/entities/unit_upgrade_visual.gd:90-130`. `set_rank()` is called on selection and upgrade events (not per frame), but each call allocates new `BoxMesh`, `TorusMesh` and materials. Cache one template per rank or per role if selection churn becomes measurable.

### Lens 11 — Engagement & Game Feel (auxiliary)

- The reward loop is *presentational only*: rank badge, nametag `[Rn]`, stacked distinct ornament, HUD line, toast and signal all fire correctly (verified in `unit_upgrades.png` and `capture_cargo_playtest.gd`). The missing mechanical payoff is P0-1, not a feedback gap. No `forced-colors`/`prefers-contrast` equivalents apply to a Godot 3D viewport; the manila theme reports 12:1 contrast in `README.md`.

## 3. Existing Test Suite Comparison & Mutation Truth Table

- **Test-to-Code File Ratio:** 14 gates / 78 implementation files (`0.18`), plus `tests/validate_content.py` and `tests/final_gates.sh`.
- **Estimated Mutation Kill Score ($M_{\text{kill}}$):** **`26.7%`** (4 killed / 15 evaluated; basis: 66 `_fail()` assertions in `check_unit_upgrades.gd`, 53 in `check_upgrades.gd`, 0 post-tick persistence assertions, 0 affordability/boundary negatives, 0 dependency-failure injections, 0 mocks, 3 unpaired critical modules — `unit_upgrade_system.gd`, `Economy.on_tick()`, `combat._damage_of()`).

| Implementation Module | Critical Functions / Branches | Paired Test File | Pathologies Detected | Mental Mutants Killed | High-Priority Missing Assertions |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `godot/sim/unit_upgrade_system.gd` | `upgrade_unit()`, `can_upgrade()`, `configure()`, `_apply_ability()`, `get_role_id_for_unit()` | `godot/tools/check_unit_upgrades.gd` | Result-Only Assertions; Happy-Path Tunnel Vision; Time-Window Myopia | 3/12 | Affordability boundary at exact cost; empty/unknown unit id; post-tick effect persistence; wrong-track rejection |
| `godot/sim/economy.gd` | `on_tick()` unit reset, `_upkeep` drain | `godot/tools/check_upgrades.gd`, `check_visual_contract.gd` | Result-Only Assertions | 0/1 | Buff persistence after two ticks; upkeep delta after `upkeep_relief` |
| `godot/scenes/map.gd` / `godot/sim/combat.gd` | `_update_units()`, `_damage_of()` | none | NONE (unpaired) | 0/2 | Zero-length direction guard; damage difference between R0 and R5 units |
| `tests/validate_content.py` | v4 role/upgrade validation | self (stdlib checks) | Data-array variant: exact shape, not behavior | 1/0 | `effects` contract decision; cross-contract consistency with the GDD |

**Why existing tests missed P0-1:** `check_unit_upgrades.gd:540-596` reads `unit_upgrade_effects`, `stats` and `buffs` from the unit record immediately after `upgrade_unit()` and only asks "is the documented field ≥ the authored amount?" It never calls `Economy.on_tick()` after the purchase, never routes an attack through `Combat._damage_of()`, and never compares two units with different ranks. The 120-tick run in `final_gates.sh` buys no unit upgrades at all. `capture_unit_upgrades.gd:250-280` likewise stops at "50 signals" — it proves the ledger, not the physics. This is textbook green-checkmark theater: the gate would stay red for a deleted field write but stay green for a field nobody consumes.

### Minimal Viable Test Harness (MVTH) Specifications

1. **Tier 1 — Pure core:** a post-tick invariant test buying `stat_boost(attack)`, `heal`, and `upkeep_relief`, ticking `Economy.on_tick()` twice, and asserting `attack > base`, `heal_rate > 0`, `upkeep < base` on `get_tracked_units()`.
2. **Tier 2 — State-machine/integration:** build R0 and R5 actors with identical authored stats, queue both attacks through `GameDirector.queue_attack()`, and assert the resolved damage differs by the authored amount.
3. **Tier 3 — Contract boundaries:** negative tests for `can_upgrade()` at exact-affordability, one resource short, empty unit id, missing role file, and `configure()` returning false → `Y` disabled.
4. **Tier 0 — Art integrity:** GLB JSON-chunk assertions for all ten `UPG_ROLE_*` files (named node, `MAT_` materials, triangle budget), turning the W_ART one-off verification into a permanent gate.

## 4. Surgical Refactoring Blueprints (Zero-Mutation Drafts)

### Refactor R1: Single authoritative unit-effect state with tick replay

- **Target Scope:** `godot/sim/unit_upgrade_system.gd:282-361`, `godot/sim/economy.gd:279-293,855-860`, `godot/scenes/map.gd:2050-2054,2263-2266`
- **Engineering ROI:** Converts 50 inert purchases into 50 functional ones; eliminates a three-way split brain; no new allocations in the 10 Hz hot path.

**Current Pattern (Audited Code):**

```gdscript
# unit_upgrade_system.gd:305,359
buffs[stat] = _num(buffs.get(stat, 0.0)) + amount
...
target["buffs"] = buffs          # Economy.on_tick():289 will zero this

# economy.gd:289
unit["buffs"] = {}               # only building _active_abilities are re-applied
```

**Target Pattern (Surgical Blueprint):**

```gdscript
# economy.on_tick(), immediately AFTER the existing per-unit reset loop:
for unit in _units:
    var upgrades: Dictionary = _as_dict(unit.get("unit_upgrade_effects", {}))
    if not upgrades.is_empty():
        UnitUpgradeEffects.replay(unit, upgrades)   # extracted pure dispatcher

# game_director.queue_attack(): resolve from Economy, never from the caller's copy
var live: Dictionary = _resolve_tracked_unit(str(attacker.get("id", "")))
if not live.is_empty():
    attacker = live
```

### Refactor R2: Atomic `configure()` and fail-visible wiring

- **Target Scope:** `godot/sim/unit_upgrade_system.gd:46-92`, `godot/sim/game_director.gd:172-177`
- **Engineering ROI:** Removes a silent half-initialized state that can disable all `Y` interactions after any single-file data fault.

```gdscript
# unit_upgrade_system.gd
var staged_roles := {}
var staged_upgrades := {}
# ... index into staged_* ...
if staged_roles.size() != ROLE_ORDER.size():
    clear()
    return false
_roles = staged_roles
_upgrades = staged_upgrades

# game_director.gd
if not bool(unit_upgrades.call("configure")):
    push_error("UnitUpgradeSystem: role index incomplete; reclassification disabled")
    unit_roles_ready = false
```

## 5. Phased Execution Roadmap & Scoped Agent Prompts

1. **Phase 1 — Containment (`P0-1`) + MVTH baseline:** extract the effect dispatcher, replay it after `Economy`'s tick reset, route combat stats through `Economy.get_tracked_units()`, add the two-tick and R0-vs-R5 assertions. Re-run `FINAL GATES` plus the new checks.
2. **Phase 2 — Reliability (`P1-1`, `P1-2`):** atomic `configure()` + fail-visible flag; extend `check_glb.gd` to all ten role ornaments.
3. **Phase 3 — Contract & polish (`P2-1`, `P2-2`, `P2-3`, `P3-*`):** settle the `effects` contract, correct mapping documentation, clamp movement delta, extract god-file modules, cache fallback meshes.

### Copy-Paste Surgical Prompts for Coding Agents

> **Prompt [P0-1] (`godot/sim/unit_upgrade_system.gd`, `godot/sim/economy.gd`, `godot/sim/game_director.gd`):**
> "Strictly scope edits to those three files plus one new `godot/tools/check_unit_behavior.gd`. Extract a pure effect-replay helper from `UnitUpgradeSystem._apply_ability()`; call it from `Economy.on_tick()` immediately after the per-unit reset so all ten v4 kinds survive ticks. Make `GameDirector.queue_attack()` resolve statistics from `Economy.get_tracked_units()` by unit id. Add a regression gate that buys one rank of every kind, ticks twice, and fails if any documented effect is absent or unchanged versus R0. Confirm the test fails on the pre-fix code before reporting green."

> **Prompt [P1-2] (`godot/tools/check_glb.gd`):**
> "Extend the gate to load all ten `UPG_ROLE_<role>_01.glb` via `GLBAssets.scaled_model(..., 'unit_role')`; assert non-null node, non-empty AABB, triangle count < 600 and at least one `MAT_` material. Print `CHECK_GLB_ROLES: PASS (ornaments=10)` and wire it into `tests/final_gates.sh`."

## 6. Zero-Mutation Verification

`tree_integrity_sha256` before Pass 1: `5669c282ca05aca9f023a785976a95635656a7ead1fcefddc4ae271caa9f55c1`. After Pass 5: identical value. `git status --porcelain` empty; `HEAD = b2fe672e74d0bff9d63dc288c51dc8421b3270cc` before and after. No source, config, test or content file was created, edited or deleted by the audit; all scratch output lives under `/tmp/opencode/pp_audit/`. This report is the sole repository change.
