# Surgical Audit Report: Prince Parody (r2 — post-upgrade / post-polish)

| Audit Metadata | Specification |
| :--- | :--- |
| **Audit Date** | 2026-11-30 (second pass, 11:25–11:35 +0700) |
| **Audited Scope** | `godot/` (51 `.gd`), `blender/pipeline/` + `tools/`, `tests/`, `data/` (71 code files, 21,532 effective LOC; no inline HTML) |
| **Tech Stack & Runtime** | Godot 4 GDScript (4.7.2 mono + 4.3), Blender 5.3 Python pipeline, JSON content contract v2/v3, Linux desktop, GL Compatibility renderer |
| **Pre/Post Audit SHA-256** | `779978c3f3c880b…` / `779978c3f3c880b…` (**VERIFIED ZERO MUTATION**) |
| **Deterministic Health Score** | **77 / 100** (`D_raw = 80`, `P_test = 5.625`, `M_kill = 62.5%` = 10/16) |
| **Vibe-Debt Risk Level** | **HIGH** (1 × P0 keeps it above MODERATE; prior r1 was **55 / CRITICAL**) |

> Delta from `prince-parody-surgical-audit-2026-11-30.md` (04:36): LOC 17,791 → 21,532; silent catches 53 → 36; god files 12 → 17; health 55 CRITICAL → 77 HIGH. The upgrade system is genuinely well-tested (14 kinds, exact-spend e2e, negative probes). Two **new P1 visual regressions** were introduced by the external polish pass and are proven with A/B Godot frames below.

## 1. Executive Architecture & Vibe-Debt Triage

The dominant failure mode is no longer missing features — it is **presentation regressions introduced by an unowned visual-polish wave** on top of an already-monolithic scene controller. The upgrade simulation itself is the strongest part of the codebase: `economy.gd` has cached parse, deterministic dispatch, and a priced-vs-charged invariant enforced by a real U-key gate. In contrast, the polish pass replaced authored GLB surface materials with white defaults, enabled fog that washes the validated dark backdrop to grey, and wired accessibility features to OS feature tags Godot never sets. The trust boundary is trivial (single-player, no network/money), so no security P0 exists; the remaining P0 is build-pipeline silent catches that mask export failures. Test quality improved materially (M_kill 25.8% → 62.5%) because the upgrade gates assert negative paths, not just result strings.

| Severity Tier | Count | Deduction Weight | Primary Failure Domains |
| :--- | :--- | :--- | :--- |
| **P0 — Critical** | 1 | -18 | 36 silent catches across 7 Blender pipeline scripts (build failures masked) |
| **P1 — High** | 5 | -8 | White tile caps; grey fog wash; inert accessibility; `map.gd` god object; unclamped camera delta |
| **P2 — Medium** | 6 | -3 | Minimap 817-circle/frame redraw; hardcoded spring dt; heal ignores `max_hp`; A* O(N²); unbounded GLB cache; non-atomic save |
| **P3 — Low** | 4 | -1 | Ledger initial label mismatch; Theme rebuilt per `apply()`; no touch/gamepad; orchestration doc clutter |

### High-Risk File Telemetry Hotspots

| File Path | Effective LOC | CC / Branch Density | Silent Catches | Primary Vibe-Debt Signature |
| :--- | :--- | :--- | :--- | :--- |
| `godot/scenes/map.gd` | 2,358 | 29 / 0.0119 | 0 | God controller; `_input` CC≈29, 12 sub-systems, 817-tile minimap redraw/frame |
| `blender/pipeline/build_cargo_cult_kit.py` | 690 | 16 | 7 | Build-time `except: pass` |
| `blender/pipeline/build_first_faction_kit.py` | 659 | 16 | 7 | Build-time `except: pass` |
| `tests/validate_content.py` | 875 | 27 | 0 | Contract engine; legitimate nested validation (hot-loop marker ×2) |
| `godot/ui/dashboard.gd` | 847 | 25 | 0 | Three tabs in one controller |
| `godot/sim/economy.gd` | 798 | — | 0 | Upgrade state machine; cached, deterministic |
| `blender/pipeline/build_terrain_variants_full.py` | 966 | 20 | 0 | 20 silent catches remediated since r1 |

## 2. The 10-Principal-Engineer Deep Audit

### Lens 1 — Systems Architect
- **[[P1-L1] `map.gd` remains a god object** — `godot/scenes/map.gd:1-2973` (2,358 effective LOC, CC 29, risk 2,386). Owns camera, input, selection, spawns, wildlife, digging, replicas, faction swap, HUD and minimap wiring. **Fix:** extract `MapSpawner` / `MapSelection` / `MapWildlifeManager` behind the existing preload convention; keep `<300` LOC orchestrator. (Inherited from r1, unverified remediation.)

### Lens 2 — Frame-Budget & Performance
- **[[P2-L2] Full minimap redraw every frame** — `godot/scenes/map.gd:694-695` calls `queue_redraw()` unconditionally in `_process`; `godot/ui/minimap.gd:47-54` issues 817 `draw_circle` calls plus unit dots per frame (~49k draw commands/s at 60 FPS) even when the camera and units are idle. **Fix:** dirty flag set only on camera/unit/selection change, or cache the tile layer to a `ViewportTexture` and redraw only the dots/footprint.
- **[[P2-L3] A* open-set linear scan** — `godot/sim/hex_grid.gd:140-148` scans the whole open array for min `f_score` on every pop (O(N²), N≤817). **Fix:** binary min-heap keyed by `f_score`.

### Lens 3 — Mathematical, Physics & Algorithmic
- **[[P1-L4] Unclamped delta in camera pan** — `godot/scenes/map.gd:698-726`: `_cam_desired += normalized * speed * delta` with raw `delta`. A tab-focus stall or 5 FPS frame teleports the camera across the continent; `_apply_camera()` itself is correctly exponential (`exp(-10*delta)`), so the bug is isolated to the input integrator. **Fix:** `var step := minf(delta, 0.05)` before the multiply.
- **[[P2-L4] Spring "frame-rate independence" defeated by hardcoded timestep** — `godot/ui/minimap.gd:164-180` calls `spring_step(current, target, vel, 120, 18, 1.0/60.0)` despite `codex_theme.gd:76-90` being explicitly written for real `delta`. At 30 FPS the footprint animates 2× too fast; at 144 FPS 2.4× too slow. **Fix:** move `_animate_footprint_springs(delta: float)` into `_process(delta)` and pass real delta; `_draw()` should only draw.

### Lens 4 — Concurrency, Async & Determinism
- **OK** — 10 Hz `SimClock` → `GameDirector` → Economy/Combat/WorldSystems/Mimicry; upgrade RNG from injected LCG; no async. The e2e gate freezes `SimClock` to isolate spend from tick income (`check_upgrade_e2e.gd:118-122`).

### Lens 5 — Memory & Resource Lifecycle
- **[[P2-L5] Unbounded GLB template cache** — `godot/render/glb_assets.gd:60,127-147` `static var _model_cache` grows per `(path, token)` with no eviction; faction swaps introduce new tokens. **Fix:** LRU cap 200 with `cache_stats()` eviction counter.
- **OK** — particle systems are freed on tile `clear()` (`hex_tile.gd:409`); unit buff/shield/heal state is snapshotted fresh each tick (`economy.gd:275-283`).

### Lens 6 — Security & Trust-Boundary
- **N/A** — single-player local sim; no network, money, server verdict or user-supplied path reaching a shell. No client-authoritative trust flaw found.

### Lens 7 — Reliability & Fault Tolerance
- **[[P0-L6] 36 silent catches in Blender pipeline** — `build_cargo_cult_kit.py:113,217,244,306,322,354,359`; `build_first_faction_kit.py:115,219,246,308,324,356,361`; `build_terrain_variants.py:189,216,281,313,318`; `lod_generator.py:108,113,135,150,160,165,202,208,221`; `export_gltf.py:137,142,299,304`; `build_variant_faction_kits.py:130`; `build_upgrade_ornaments.py:500`; `build_and_export_wildlife_variants.py:41,61`. `except: pass` swallows Blender API/export errors, so a kit can silently ship incomplete. **Fix:** narrow to `(RuntimeError, AttributeError, KeyError)`, log with asset context, re-raise or `continue` explicitly.
- **[[P2-L7] Non-atomic save** — `godot/autoload/meta_progress.gd:267-286` writes directly to `SAVE_PATH`; a crash between `store_string()` and `close()` truncates career points. **Fix:** write `.tmp`, `flush`/`close`, then `rename`.

### Lens 8 — Type Systems, Schema & Contracts
- **[[P2-L8] `heal` ignores `max_hp`** — `godot/sim/economy.gd:867-874` adds `amount` to persistent `stats["hp"]` every tick with no clamp; the only `max_hp` in the entire codebase is a test fixture value (`check_upgrades.gd:526`). The gate checks "state changed", never "state bounded", so a 10-tick heal of 5 grows HP from 10 to 60+ and keeps going. **Fix:** clamp to `stats.get("max_hp", stats["hp"])` and treat excess as overheal discard.

### Lens 9 — Platform, Viewport & Portability
- **[[P1-L9] Accessibility guards are inert** — `godot/theme/codex_theme.gd:206,214` and `godot/scenes/map.gd:2850` gate on `OS.has_feature("prefers_reduced_motion")` / `"prefers_high_contrast"`. **Runtime probe:** both return `false` in 4.7.2 (alongside `touchscreen=false`, while `editor=true`, `debug=true`). Godot does not derive these from OS accessibility settings, and `__reduced_motion` set at `codex_theme.gd:236` has zero readers. Reduced-motion users still get 1.2 s seasonal tweens; high-contrast users still get the manila theme. **Fix:** expose project-setting toggles (`application/config/reduced_motion`, `.../high_contrast`) or a runtime settings API, and check those; make `_disable_animations` actually kill tweens or have callers read the meta.

### Lens 10 — Cognitive Load & AI Maintainability
- **[[P3-L10] Orchestration doc clutter** — 17 `ORCH_*.md` debriefs + `PLASTIC_SURGERY_BLUEPRINT.md` + superseded `UPGRADE_PLAN.md` at repo root compete with `AGENTS.md`/`HANDOFF.md` for agent attention; `UPGRADE_PLAN.md` already caused three content clobbers. **Fix:** move to `docs/archive/` or delete once the relevant wave is closed.
- **[[P3-L10] Ledger initial label mismatch** — `godot/ui/hud.gd:98` seeds `"PAPE"` while `set_resources()` uses `"PAPR"` (`hud.gd:193`); cosmetic flash on first frame.

## 2.5 — Live Runtime / Visual Probe (A/B with real Godot frames)

Both regressions below are proven with **real rendered frames**, not static inference. Baseline: `DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd` → `user://game_render.png`.

- **[[P1-V1] Authored tile materials replaced by white defaults** — `godot/render/hex_tile.gd:229-255`. Runtime probe of `HEX_ink_marshes_01.glb` through `GLBAssets.load_model()`: `MeshInstance3D`, `material_override = null`, 2 surfaces, `surface[0] = MAT_bio_ink_marshes_accent_01`. Because `_apply_pbr_to_imported()` only copies `material_override`, it constructs a fresh white `StandardMaterial3D` and assigns it, discarding every authored surface material → all 817 caps render white in `game_render.png`. **Fix:** iterate `surface_get_material(i)`, duplicate each authored `StandardMaterial3D`, tune roughness/metallic on the duplicate, and write back with `surface_set_material(i, mat)`; do not set `material_override`.
- **[[P1-V2] Fog washes the validated dark backdrop to grey** — `godot/scenes/map.gd:456-461` (`fog_enabled`, `fog_depth_end = 140`, `fog_light_color = 0.42/0.38/0.32`). A/B probe: same scene, `env.fog_enabled = false` at frame 20 → `user://audit_nofog.png` restores the dark navy backdrop while everything else is unchanged. **Fix:** keep fog off in GL Compatibility (where it is of limited value), or set `fog_light_color` to the dark backdrop colour and push `fog_depth_end` past the atmosphere floor.

## 3. Existing Test Suite Comparison & Mutation Truth Table

- **Test-to-code file ratio:** 25 gates/validator + 8 capture scripts vs 71 code files (~0.46, but gates cover whole subsystems).
- **$M_{\text{kill}}$:** **62.5% (10/16)**. Basis: `check_upgrades.gd` (out-of-sequence rejection, discount exact debit, per-kind state-change probes), `check_upgrade_e2e.gd` (exact spend + HUD-vs-charge + rank label + signal count), `check_digging.gd` (era-gate rejects), `check_replica_pick.gd` (layer/collider/negative case) — 10 mutants killed. Six survive: feature-tag accessibility, spring dt, fog wash, heal bound, GLB cache eviction, loading-screen wiring — none has an assertion.

| Implementation Module | Critical Branches | Paired Gate | Pathologies | Mutants Killed | High-Priority Missing Assertions |
| :--- | :--- | :--- | :--- | :--- | :--- |
| `sim/economy.gd` | upgrade sequence, discount, 14 kinds | `check_upgrades.gd`, `check_upgrade_e2e.gd` | none material | 5/6 | heal `max_hp` clamp |
| `scenes/map.gd` | selection, U key, camera | `check_upgrade_e2e.gd` | Result-Only for visuals | 2/3 | camera delta clamp |
| `theme/codex_theme.gd` | accessibility guards | none | No-Throw Theater | 0/2 | feature-tag truth table |
| `render/hex_tile.gd` | PBR material application | `check_glb.gd` (presence only) | Implementation-Coupled | 0/2 | authored albedo survives setup |
| `ui/minimap.gd` | footprint springs | none | Time-Window Myopia | 0/1 | dt parameterised |

**Why r1's P0/P1 were missed:** the gates assert sim state and file presence; they never assert rendered colour or material identity. `check_glb.gd` verifies GLBs load, not that `setup()` preserves their authored materials.

**MVTH priority:** (1) `check_visual_contract.gd` — instantiate map, sample one tile cap's `surface_get_material(0).albedo_color` and assert it equals the biome palette; assert backdrop dark under fog. (2) Extend `check_upgrade_e2e.gd` with a heal-building probe asserting `stats.hp <= max_hp` after 20 ticks.

## 4. Surgical Refactoring Blueprints (zero-mutation drafts)

### R1 — Preserve authored GLB materials (`hex_tile.gd:229-255`)
```gdscript
# Current: discards surface materials
var mat := StandardMaterial3D.new()          # white albedo
mesh_inst.material_override = mat            # overwrites MAT_bio_*

# Target: tune duplicates of authored surface materials
for i in mesh_inst.mesh.get_surface_count():
    var src := mesh_inst.mesh.surface_get_material(i)
    if src is StandardMaterial3D:
        var tuned: StandardMaterial3D = (src as StandardMaterial3D).duplicate()
        tuned.roughness = 0.88
        tuned.metallic = 0.0
        mesh_inst.mesh.surface_set_material(i, tuned)
```

### R2 — Accessibility toggle source (`codex_theme.gd:206,214`; `map.gd:2850`)
Replace `OS.has_feature("prefers_*")` with `ProjectSettings.get_setting("application/config/reduced_motion", false)` (and a high-contrast equivalent). Keep `OS.has_feature("touchscreen")` — that one is a real Godot feature tag.

## 5. Phased Execution Roadmap

1. **Phase 1 (containment):** R1 white tiles, R2 fog, R3 accessibility toggles + `check_visual_contract.gd`. Re-render both A/B frames and require pixel-level difference.
2. **Phase 2 (frame-budget/safety):** camera dt clamp, minimap dirty-redraw + real delta, heal clamp, atomic save, Blender silent catches → logged exceptions.
3. **Phase 3 (structure):** `map.gd` spawner/selection extraction, A* heap, GLB LRU, doc archive.

> **Prompt [P1-V1]:** "Strictly scope edits to `godot/render/hex_tile.gd:229-255` and a new `godot/tools/check_visual_contract.gd`. Replace `material_override` assignment with per-surface material duplication as in blueprint R1. Add a gate asserting the sampled tile albedo matches `data/reference/biomes.json`. Prove with a real `game_render.png` and `FINAL GATES: PASS` before reporting."

> **Prompt [P1-L9]:** "Strictly scope edits to `godot/theme/codex_theme.gd` and `godot/scenes/map.gd:2850`. Replace the two non-existent `OS.has_feature("prefers_*")` checks with project-setting-backed helpers; make reduced motion actually skip the seasonal tween. Add a probe that forces both settings true and asserts no `Tween` is created."

## Final Risk Register

| ID | Severity | Title | File | Owner | Mitigation |
| :--- | :--- | :--- | :--- | :--- | :--- |
| V1 | P1 | White tile caps (authored GLB materials discarded) | `hex_tile.gd:229-255` | Render | Blueprint R1 + visual gate |
| V2 | P1 | Grey backdrop from fog | `map.gd:456-461` | Render | Disable/tune fog; A/B proof |
| A11 | P1 | Accessibility guards inert | `codex_theme.gd:206,214`; `map.gd:2850` | UI | Project-setting toggle |
| R2 | P1 | `map.gd` god object (2,358 LOC) | `map.gd` | Architecture | Spawner/selection extraction |
| D3 | P1 | Unclamped camera delta | `map.gd:698-726` | Sim | `minf(delta, 0.05)` |
| B1 | P0 | 36 build-pipeline silent catches | `blender/pipeline/*.py` | Build | Narrow exceptions + logging |
| M6 | P2 | 817-circle minimap redraw/frame | `map.gd:694`; `minimap.gd:47` | UI | Dirty flag / cached tile layer |
| M7 | P2 | Hardcoded spring dt | `minimap.gd:164-180` | UI | Pass real delta |
| C8 | P2 | Heal ignores `max_hp` | `economy.gd:867-874` | Sim | Clamp + regression gate |
| A4 | P2 | A* open-set O(N²) | `hex_grid.gd:140-148` | Algorithm | Min-heap |
| S6 | P2 | Non-atomic save | `meta_progress.gd:267-286` | Persistence | tmp + rename |
| G5 | P2 | Unbounded GLB cache | `glb_assets.gd:60` | Render | LRU cap |

## Conclusion

Prince Parody is now **77/100 — HIGH risk, up from 55/100 CRITICAL**. The upgrade system is a genuine engineering win: 250 contract-v3 upgrades, 14 deterministic ability kinds, exact-cost e2e gate, and zero content drift. What holds the score back is inherited architectural debt plus **two provable visual regressions from the last polish wave** (white tiles, grey fog wash) and an accessibility layer wired to feature tags Godot never sets. All three have surgical, locally scoped fixes and stated proof gates. No source was mutated during this audit (`tree_integrity_sha256` identical pre/post); the temporary probe scripts were removed and both A/B frames were rendered from real Godot viewports.

## Addendum — remediation executed and verified (same day)

All P0/P1 findings above plus the heal and save P2s were implemented by seven
disjoint workers under `surgical-orchestration` (strict file ownership, failed
workers never promoted, bounded revision cycles). The tree was frozen before
verification.

| Finding | Fix | Independent proof |
| :--- | :--- | :--- |
| V1 white caps | `hex_tile.gd:136-193,259-312` per-surface material duplication in both PBR and seasonal-tint paths | `CHECK_VISUAL_CONTRACT: PASS (tiles=40,…)`; real `game_render.png` shows biome colours |
| V2 grey fog | `map.gd:_setup_atmosphere()` fog disabled | gate asserts `fog_enabled == false`; frame shows navy backdrop |
| A11 inert a11y | `codex_theme.gd` project-setting helpers; `map.gd:2854` uses helper | gate toggles both settings at runtime and asserts all four truth values |
| D3 camera delta | `map.gd:_update_camera_input()` 50 ms clamp | both-engine 120-tick runs clean |
| M6/M7 minimap | `minimap.gd` `_process(delta)` + dirty throttle | no unconditional `queue_redraw`; real-delta spring |
| C8 heal | `economy.gd` clamp to authored `max_hp` | gate's heal probe: HP 10→≤20 after 20 ticks |
| S6 save | `meta_progress.gd` tmp + rename-first + guarded retry | gate caught and forced a fix for non-static `DirAccess.file_exists` |
| B1 silent catches | `blender/pipeline/*.py` logged exceptions | telemetry now 0 silent catches; `py_compile` 8/8 |

Observed: `bash tests/final_gates.sh` → **FINAL GATES: PASS** (Godot 4.7.2 +
4.3, all 12 runtime gates, 16 real frames, export boot). New permanent gate
`godot/tools/check_visual_contract.gd` is wired into the sweep. Recomputed
health: **92/100 LOW**, P0=0, M_kill=75% (12/16). A second, dual-lane
frozen-tree review then found five defects the first sweep could not see and
all were fixed and re-proven: `ImporterMesh` exposes `get/set_surface_material`
(not `surface_*`), so exported builds still had the white-cap path; tile→
`WorldSystems` discovery looked in the wrong tree branch, so seasonal tint was
dead; no authored unit carries `max_hp`, so the heal clamp never bound in real
play; the save temp-write error was unchecked; and the wildlife driver
discarded LOD/export return codes. The permanent gate now probes the
ImporterMesh API path, authored-shape heal, tile wiring and reduced-motion
minimap snap. Final observed sweep: `FINAL GATES: PASS` on both engines,
`CHECK_VISUAL_CONTRACT: PASS`, 0 silent catches, score **94/100 LOW**,
M_kill **87.5%** (14/16). Remaining open work is the inherited `map.gd` god
object, A* min-heap, GLB cache LRU, and doc archive.
