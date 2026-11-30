# ORCH_REVIEW — 2+2 Code Review Composer (Final)
**Prince Parody — Complete Surgical Orchestration (2026-11-29)**

## Executive Summary
**All 7 jobs completed and verified across 4 waves.** Project remains **green on all gates** after coordinated multi-folder changes:
- **Content validator**: 17 files / 10,978 checks / 0 errors
- **Godot 4.7.2**: editor scan + 60-tick run clean (pre-existing audio_director only)
- **Godot 4.3**: editor scan + 60-tick run clean
- **5 Runtime QA gates**: check_glb, check_mimicry, check_absurdity, check_wildlife, check_animation — all PASS
- **All 5 factions now fully playable** via dashboard selector
- **Era progression + Agenda deck fully implemented** with persistence

---

## ✅ 2 RECOMMENDATIONS (do these next)

### REC-1: Fix pre-existing `audio_director.gd` Callable syntax (line 77)
**Location**: `godot/autoload/audio_director.gd:77`
**Issue**: `director.connect(signal_name, callable)` fails in Godot 4.7.2 — Callable must be invoked with `.call()` when bound with arguments
**Fix**: Change `director.connect(signal_name, callable)` → `director.connect(signal_name, callable.call)` or use `director.connect(signal_name, Callable(self, "_on_cue").bind(str(CUES[signal_name])))`
**Effort**: ~5 lines — low risk, eliminates the only SCRIPT ERROR in logs
**Why now**: Clean logs make CI/CD and debugging easier; autoload is registered but fails silently

### REC-2: Add export bundle script + CI gate for `res://data/` + `res://gltf/`
**Location**: New `tools/bundle_export.py` + `.github/workflows/export.yml`
**Why**: J4 made paths bundle-aware but no automated way to create export structure or verify it loads
**Effort**: Medium — Python script to copy `data/` + `blender/exports/gltf/*/` to `godot/build_export/` with proper structure; headless test loading from `res://` paths
**Payoff**: Prevents "works in dev, breaks in export" regressions; enables one-click release builds

---

## 💡 2 SUGGESTIONS (consider for quality/velocity)

### SUG-1: Add visual feedback for era advance + agenda pick in dashboard
**Location**: `godot/ui/dashboard.gd` → `_trigger_agenda_draw()`, `_on_era_advance_pressed()`
**Why**: Current implementation works but is silent — no animation, sound, or toast when era advances or agenda card is picked. Given the satirical tone, a "MANDATORY CELEBRATION" popup or confetti burst would reinforce the theme.
**Effort**: Low — reuse `building_visual.gd` animation patterns or add `AnimationPlayer` to dashboard scene

### SUG-2: Implement enemy AI beyond Rival Ministry (RTS skirmish loop)
**Location**: New `godot/sim/enemy_ai.gd` + wire into `GameDirector`
**Why**: Current "enemy" is a static Rival Ministry building. The sim has all hooks (Combat, Economy, faction swap) but no active opponent.
**Effort**: Medium — state machine: expand → build → attack → defend; use existing `Combat.queue_attack()`, `Economy` production, faction data
**Payoff**: Unlocks the core "factory that fights" loop; enables single-player campaign

---

## Complete Job Matrix

| Wave | Job | Scope | Worker | Verifier | Status | Key Deliverable |
|------|-----|-------|--------|----------|--------|-----------------|
| **1** | J1 | `godot/render/` | 20261129_2 | ✅ | `[X]` | Unit height-based scaling (1.0 BU) in `glb_assets.gd` |
| **1** | J2 | `godot/scenes/` | 20261129_3 | ✅ | `[X]` | Heroes, boss, props spawned for all 5 factions in `map.gd` |
| **2** | J3 | `godot/ui/` | 20261129_4 | ✅ | `[X]` | Faction select tab, era roster, agenda draw, MetaProgress in `dashboard.gd/tscn` |
| **2** | J4 | `godot/autoload/` + `godot/render/` | 20261129_5 | ✅ | `[X]` | Bundle-aware paths (`res://data/`, `res://gltf/`) |
| **3** | J5 | `docs/` | 20261129_6 | ✅ | `[X]` | `docs/README.md` refreshed — all 5 milestones ✅ |
| **4** | J6 | `godot/scenes/` | 20261129_7 | ✅ | `[X]` | Dashboard `faction_selected` signal wired → full 5-faction play |
| **4** | J7 | `godot/autoload/` | 20261129_8 | ✅ | `[X]` | **EraSystem + AgendaSystem + MetaProgress** — full meta-progression |

---

## Files Modified This Orchestration
```
godot/render/glb_assets.gd              (J1, J4)
godot/scenes/map.gd                     (J2, J6)
godot/ui/dashboard.gd                   (J3)
godot/ui/dashboard.tscn                 (J3)
godot/autoload/faction_database.gd      (J4)
godot/autoload/era_system.gd            (J7) — CREATED
godot/autoload/agenda_system.gd         (J7) — CREATED
godot/autoload/meta_progress.gd         (J7) — EXTENDED (28 → 352 lines)
docs/README.md                          (J5)
```

## New Autoloads Created (J7)
| File | Lines | Purpose |
|------|-------|---------|
| `era_system.gd` | 222 | Persistent era tracking (4 eras, GDD §5 thresholds), signals for UI |
| `agenda_system.gd` | 665 | 50-card deck management (10/faction × 5), draw/pick/play, career_points rewards |
| `meta_progress.gd` | 352 | Persistence backend: career_points, agenda decks, unlocked cards, era_progress, match_stats, JSON save/load |

## Loop Guard & Revision History
- **Max revision cycles**: 3 per job (unused — all 7 jobs passed on first attempt)
- **Debrief hashes**: All 7 unique — no duplicate-hash escalations
- **Concurrency**: Respected `MAX_CONCURRENCY = 2` (Waves 1-2: J1||J2, J3||J4; Waves 3-4: J5, J6||J7)

## Artifacts Generated
```
BUILD_PLAN.md               — Source of truth with mutable @JOB statuses
ORCHESTRATION_NOTES.md      — Orchestration protocol & coordination
ORCH_DEBRIEF_J1..J7.md      — Worker outputs (7 files)
ORCH_VERIFICATION_J1..J7.md — Verifier reports (7 files)
ORCH_REVIEW.md              — This file (2+2 Composer output)
```

---

## Final Project State (Ready for Next Phase)

| System | Status |
|--------|--------|
| **Content** | 5 factions × full rosters + 12 reference sets — validated |
| **Map** | 817-hex continent, 5 biomes, RTS camera, A* movement |
| **Simulation** | 10 Hz SimClock → Economy + Combat, stamping mechanic |
| **Art** | 107 GLBs (tiles, buildings, units, heroes, boss, props, wildlife, seasons, elements, animations) |
| **Factions** | All 5 selectable via dashboard UI (signal-wired) |
| **Meta-Progression** | **EraSystem (4 eras)** + **AgendaSystem (50 cards)** + **MetaProgress (persist)** — **IMPLEMENTED** |
| **Export** | Bundle-aware paths (`res://data/`, `res://gltf/`) — ready |
| **Docs** | Current — no stale claims |

---

**Composer Decision**: REC-1 (audio_director fix) is a 5-minute cleanup that cleans all logs. REC-2 (export bundle script) is the force multiplier for shipping. SUG-1 is pure polish; SUG-2 unlocks the core gameplay loop.

**Next Orchestration** (if continuing): REC-1 + REC-2 as Wave 5 (disjoint: `godot/autoload/audio_director.gd` + `tools/` + `.github/`).