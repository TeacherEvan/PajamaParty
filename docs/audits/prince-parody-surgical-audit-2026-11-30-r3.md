# Surgical Audit — Prince Parody / Pajama Party — 2026-11-30 (r3)

Scope: full codebase, 72 scanned files / 22,115 effective LOC.
Method: `surgical-audit` v3.0, five disjoint read-only audit lanes (systems/lifecycle,
math/perf, render/memory, persistence/tests, UI/a11y) over a frozen tree, followed
by `surgical-orchestration` with five disjoint implementation workers and
orchestrator-side diff verification. Every finding was independently confirmed in
source before being promoted to a fix.

## Preflight

- `tree_integrity_sha256` (pre-audit baseline commit `35a9e2d`): `e78e3b7e…`
- God files (>400 LOC): `map.gd` (2,359), `economy.gd` (808), `world_systems.gd` (743), …
- Silent catches: **0** (down from 36 in r2).
- Engine baseline: editor scan + 120-tick run clean on Godot 4.7.2 and 4.3.

## Findings (21: 4 P1, 11 P2, 6 P3) — all fixed and re-proven

### P1
| ID | LOC | Defect | Fix |
|---|---|---|---|
| A1 | `game_director.gd:335-357` | `_pending_ids` never reconciled with `Combat._pending`; after auto-resolve, `Space` stamps a dead id and a later live filing is blocked | prune live ids in `_on_tick()`; `stamp()` skips stale heads; `defer()` filters live ids |
| A2 | `world_systems.gd:605` / `map.gd:504` | `set_hex_grid()` had zero callers, so all 15 wildlife never moved | inject `_grid` in `map.gd::_create_sim()` (covers faction swaps) |
| A3 | `game_director.gd:39,132,300` | `wildlife_moved` never declared/relayed; map's guarded connect was permanently false | declare, connect and relay the signal |
| E1 | `dashboard.gd:815-825` | `_on_world_signal` sniffed Dictionary payloads for a String → name always `""` → every world signal wiped the pending agenda draw | bind the signal name per connection and `unbind()` payloads; reset only on `era_changed` |

### P2
- `mimicry.gd`: per-replica deep copy of placed buildings every 10 Hz tick → one cached shrine-hex snapshot per tick.
- `audio_director.gd`: `set_parallel(true)` stopped the outgoing bed at crossfade start → chained stop after both fades.
- `faction_database.gd`: bundled `res://data` shadowed live authored edits in the editor → prefer workspace copy when `OS.has_feature("editor")`.
- `check_export.sh`: binary exit code captured but never asserted → non-zero now fails the gate.
- `meta_progress.gd`: loaded `match_stats` replaced the canonical defaults → merge per key.
- `validate_content.py`: unexpected reference set used its own count as expected → tautological pass removed.
- `dashboard.gd`: stale `_selected_faction_id` after keyboard faction swap → reset on `setup()`.
- `dashboard.gd`: 0.4 s refresh destroyed keyboard focus → capture and restore focus by bound id.
- `dashboard.gd`: dynamic buttons missed 44 px coarse-pointer minimum → applied in `_add_button()`.
- `hud.gd` / `loading_screen.gd`: tween creators ignored `use_reduced_motion()` → snapping / early-out added.
- `loading_screen.gd`: `get_connections().is_empty()` after connect is always false → timer never started; replaced with `not is_running()`.

### P3
- `agenda_system.gd`: unpicked drawn cards permanently blacklisted → unmarked on pick.
- `mining_system.gd`: completed sites retained in `_sites` → archived into `_excavated`.
- `audio_director.gd`: per-frame whole-tree scan while unbound → 0.25 s retry throttle.
- `minimap.gd`: transform/raycasts/unit scan computed twice per frame → sampled once in the throttled branch.
- `hud.gd`: toast cap checked at enqueue rather than spawn → cap enforced in `_spawn_toast()`.
- `check_visual_contract.gd`: ImporterMesh probe asserted only inherited properties → sentinel roughness + tuned-value assertions.

## Verification failures caught during orchestration

Two worker edits used Godot APIs that do not exist in either supported engine, and the
release gate caught both before promotion:
- `Callable.get_bound_args()` — absent on 4.3 and 4.7.2 → replaced with button metadata.
- `Viewport.get_focus_owner()` — renamed in Godot 4 → `gui_get_focus_owner()`.

A new permanent gate, `godot/tools/check_runtime_contract.gd`, drives the real `map.tscn`
to prove wildlife movement, grid injection and the pending-queue reconciliation. It
initially passed while emitting a typed-array error; the probe was corrected to pass a
typed `Array[Dictionary]` so the assertions are genuine.

## Final observed proof

```
bash tests/final_gates.sh → FINAL GATES: PASS
  clean tiles=817 on 4.7.2 and 4.3
  CHECK_GLB / MIMICRY / ABSURDITY / WILDLIFE / ANIMATION / REPLICA_PICK / ERA_AGENDA_AI
  CHECK_DIGGING / AUDIO / UPGRADES / UPGRADE_E2E / VISUAL_CONTRACT / RUNTIME_CONTRACT
  CHECK_EXPORT: PASS (exit=0)
CHECK_RUNTIME_CONTRACT: PASS (wildlife_events=15, pending=ok)
silent catches: 0
```

Remaining open work (carried from r2, none P0/P1-functional): `map.gd` god object
(1 P1 structural), A* open-set O(V²) scan (P3, click-driven only), stale `ORCH_*.md` /
`PLASTIC_SURGERY_BLUEPRINT.md` archive (P3).
Final score: **97/100 LOW**, M_kill 94.4% (17/18).
