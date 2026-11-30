# Pajama Party

A funny **real-time** parody strategy game (the codebase was originally titled *Prince Parody*). Phase 1 (data + codex) is delivered; a Phase 2 playable hex-map slice is now the main scene.

Satire targets bureaucracy, corporate culture, and strategy-game tropes. All factions are original fictional bureaucracies — no real peoples are depicted.

The original concept pitch and art-direction screenshots are preserved in [`README.concept.md`](README.concept.md) and `docs/screenshots/`.

## Start here

| Document | What it is |
|---|---|
| `docs/design/prince-parody-gdd.md` | Game design: the WC3 + AoE3 + StarCraft + Factorio + Terraria fusion, hex continent, tone system, 7-phase roadmap |
| `data/SCHEMA.md` | Content contracts v2/v3 + **v4 unit-role upgrades** — how to author all data |
| `docs/plans/unit_roles_upgrade_plan.md` | Approved v4 plan: RTS research, exact 10-kind ability enum, role assignments |
| `docs/README.md` | Repo guide |
| `blender/ASSET_MANIFEST.md` | 3D assets to model, dimensions, budgets, build order |
| `blender/README.md` | How to run the Blender export/LOD scripts |

## Phase 1 content

- `data/factions/` — 5 core factions, each with 5 traits, 10 buildings, 10 units, 2 heroes, 10 agenda cards, and 20 events (3 choices each)
- `data/reference/` — 4 eras, 5 biomes, 12 global events, 10 generic building shells
- `godot/` — Godot 4 project: autoload database, browsable codex, and a playable 127-hex map with a 10 Hz real-time simulation
- `blender/exports/gltf/kit/` — 39 exported GLBs for tiles, buildings, units, heroes and props
- All five factions now ship GLB art: Hegemony and Cargo Cult authored, plus 22 GLBs each for synergy/aesthetic/revisionist (see Second-round improvements below)

## Commands

```bash
# Validate all authored content (no engine needed)
python3 tests/validate_content.py

# Headless engine gate (Godot 4 only — `godot` on PATH is the obsolete 3.1 snap)
godot-4 --headless --path godot --editor --quit
godot-4 --headless --path godot --quit-after 120

# Real rendered proof frames (saved to Godot user://) — inspect the PNGs after each run
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_faction_showcase.gd
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_unit_upgrades.gd
bash tests/final_gates.sh   # full sweep: content, engines, runtime gates, frames, export

# Play: Godot 4.2+ → open the `godot/` folder as a project → F5
#   WASD/edges/middle-drag: camera   wheel: zoom
#   LMB: select   RMB: move (or attack the Audit Target)   SPACE: stamp
#   U: upgrade selected building   Y: reclassify selected unit   TAB: codex
```

> The Godot codex reads JSON from the sibling `data/` folder via an absolute path helper in `godot/autoload/faction_database.gd`. Exported builds need that data bundled — see the comment in that file.

## Status

**Ready for review.** Phases 1 and 2, the massive-expansion, acceptance and Terraria/audio waves are all implemented and verified. One 817-hex continent with no map switching; all five factions selectable from the dashboard, all with GLB art, each spawning its full 10 units + 10 buildings. Live world systems: 4 eras with gates, 10 playable agenda cards per faction, real-time enemy AI, 4 seasons, 12 technologies, 12 missions, 5 elements, 15 wildlife. Cargo Cult facsimiles are clickable/copyable; construction, upgrade and active-mine visuals animate; loading screens run.

**Terraria layer:** two diggable strata beneath the surface — The Archives (depth 1) and The Deep Filing (depth 2) — with real-time site progress at 10 Hz, era gates, depth-2 access only after a completed dig on the same hex, authored resource yields, and four embedded node types. `X` toggles a reversible cutaway excavation view, `Z` cycles depth, and LMB starts a dig; active shafts show filling discs, completed tunnels a rimmed mouth and yield label. **Audio:** seven procedural WAV cues decoded at runtime and bound to live GameDirector signals, with rate limiting and graceful silence in headless/exported builds. A three-bed adaptive soundtrack (surface, Archives, Deep Filing) is synthesized with ffmpeg (`aecho` + EQ + `loudnorm` → Ogg Vorbis), loops seamlessly, and crossfades on era changes and when `X`/`Z` change the excavation context. Rebuild with `bash godot/tools/build_music.sh`.

Underground cells carry six small Blender-authored GLB props (shelves, cabinets, a floating file) so the strata read as places rather than a bare grid.

**Visual skin:** HUD, codex, dashboard and tabs share one manila-folder theme (`godot/theme/codex_theme.gd`) with ink-on-paper contrast (12:1), tactile edges, a full button-state set and a readable type hierarchy. The HUD and department panel no longer overlap.

Content validator green; editor scans and 120-tick runs clean on Godot 4.7.2 and 4.3; all 14 runtime QA gates pass. `bash tests/final_gates.sh` → `FINAL GATES: PASS`, including the real rendered frames and an exported Linux binary that boots with bundled `data/` (including all 10 unit-role files), every art kit, underground data and audio (`Factions: 5 | Reference sets: 12 | Validation: OK | MAP: radius=16 tiles=817`, `AudioDirector cues=7`). Real rendered frames live in Godot `user://`; `FINAL GATES` re-renders them all. See `HANDOFF.md` for detail.

## Upgrade system

Every building in every faction now has **five sequential upgrades**
(5 factions × 10 buildings × 5 = **250** authored upgrades, contract v3). Each
upgrade carries a distinct name, lore, cost, prose effects and one typed ability
drawn from a closed **14-kind enum**: `output`, `aura_buff`, `aura_debuff`,
`shield`, `vision`, `heal`, `xp_boost`, `saturation_relief`, `discount`,
`decoy_field`, `immunity`, `automation`, `ward`, `morale`. The same building
role plays differently per dossier:

- **Paperwork Hegemony** — output, immunity, discount, saturation relief, red-tape debuffs.
- **Cargo Cult Confederacy** — decoy fields, vision, automation, facsimile buffs, output.
- **Synergy Syndicate** — consensus buffs, shields, healing, xp boosts, vision.
- **Aesthetic Imperium** — style buffs/debuffs, morale, approved output, vision.
- **Revisionist Collective** — healing, wards, discounts, saturation relief, amendments-by-automation.

In play, **select a building and press `U`** to buy its next upgrade; the HUD
inspector shows the name, level `n/5`, cost, ability and description, and the
live `building_upgraded` signal changes the model's rank immediately. Art is a
set of 25 faction rank ornaments (`UPG_<token>_rank_01.glb` … `_rank_05.glb`
in `blender/exports/gltf/upgrade_kit/`) combined with each building's own
faction BLD GLB, so all 250 final silhouettes are distinct. Missing art or a
missing kit degrades to a procedural faction-tinted crown.

**Proof gates:** `godot/tools/check_upgrades.gd` prints
`CHECK_UPGRADES: PASS (upgrades=250, kinds=14, levels=5)` (content shape + ids +
costs + banned-phrase check; Economy sequence rejection, levels 1→5, resources
spent, 5 signals, GameDirector forwarding, and a state-change demonstration for
all 14 kinds). `godot/tools/capture_upgrade_showcase.gd` renders six real frames
to `user://`: `upgrade_<faction_id>.png` (levels 0–5 per dossier) and
`upgrade_live.png`. Both are wired into `tests/final_gates.sh`; the rank GLBs are
checked by `tests/check_export.sh` (drift, presence and PCK membership).
**Verified:** `bash tests/final_gates.sh` printed `FINAL GATES: PASS` with
`CHECK_UPGRADES: PASS (upgrades=250, kinds=14, levels=5)`,
`CHECK_UPGRADE_E2E: PASS signals=5`, all six upgrade frames, clean editor scans
on Godot 4.7.2 and 4.3, and `CHECK_EXPORT: PASS` with `upgrade_kit` in the PCK.

## Unit roles (contract v4)

A parallel, faction-agnostic upgrade track now applies to **units**, not just
buildings: `data/unit_roles/` holds exactly **10 role files × 5 sequential
ranks = 50 upgrades**. Every rank is one typed ability from a closed
**10-kind enum** — `stat_boost`, `gather_boost`, `build_speed`, `repair`,
`heal`, `vision`, `transport`, `upkeep_relief`, `morale`, `ability_unlock` —
with exact params and a strictly rising cost. The RTS "priest" archetype is
deliberately the fictional **Ritual Auditors**: forms, stamps and compulsory
procedure, never a real faith.

| Track | Dossier name | Sample ladder |
|---|---|---|
| workers | Clerk Processors | gather → build speed → repair → stats → upkeep relief |
| civilians | Nonessential Attendees | morale → vision → stats → upkeep → ability unlock |
| miners | Subterranean Filing Crews | gather → stats → vision → repair → ability unlock |
| foragers | Commissary Scavengers | gather → stats → morale → vision → upkeep relief |
| priests | Ritual Auditors | heal → vision → morale → stats → ability unlock |
| soldiers | Form-Up Infantry | attack → armor → hp → morale → ability unlock |
| mercenaries | Contracted Enforcers | stats → upkeep relief → gather → morale → ability unlock |
| vehicles | Committee Transports | transport → armor → speed → repair → vision |
| aircraft | Overhead Pamphlet Droppers | vision → speed → attack → ability unlock → morale |
| boats | Bureaucratic Barges | transport → attack → armor → repair → gather |

In play, **select a unit and press `Y`** to file its next reclassification.
A deterministic "mandatory reclassification" rule maps each unit id to one of
the ten tracks (sum of its UTF-8 bytes mod 10), so all 50 upgrades are
reachable across the authored units. The HUD's `UNIT RECLASSIFICATION` line
shows the track, rank `n/5`, next upgrade name and the effective cost;
already-placed units receive the effect immediately (retroactive, like classic
RTS weapon/armor levels). The nametag gains `[Rn]` and the unit stacks one
distinct 3D ornament per earned rank.

Art lives in `blender/exports/gltf/unit_role_kit/` as ten low-poly GLBs
(`UPG_ROLE_<role>_01.glb`) — clipboard halo, lanyard badge, drill rig, basket,
minutes stack, shoulder plate, contract scroll, cargo crate, propeller disc
and rudder fin. Missing art degrades to a procedural token, so gates and dev
runs never crash.

**Proof gates:** `godot/tools/check_unit_upgrades.gd` drives the real
`UnitUpgradeSystem` and `Economy` through 10 units × 5 ranks and prints
`CHECK_UNIT_UPGRADES: PASS (roles=10, upgrades=50, kinds=10, signals=50)`.
`godot/tools/capture_unit_upgrades.gd` renders `user://unit_upgrades.png`: a
plain R0 baseline beside ten R5 units, each with its distinct ornament stack,
captioned with the live sim result. Both are wired into `tests/final_gates.sh`;
the role files and ornaments are bundled by `godot/tools/sync_bundle.sh` and
asserted in the PCK by `tests/check_export.sh`. The content validator now
reports 27 files / 24,603 checks across contracts v2, v3 and v4.

**Behavioural proof (P0 remediation):** `godot/tools/check_unit_behavior.gd`
buys all 50 ranks, runs three real `Economy.on_tick()` cycles, and asserts that
every kind still changes the authoritative snapshot afterwards. It caught the
original inert-upgrade defect (53 failures before the fix) and now prints
`CHECK_UNIT_BEHAVIOR: PASS (ticks=3, units=10)`. A single pure ledger,
`godot/sim/unit_upgrade_effects.gd`, is shared by the purchase writer and the
tick replayer; `Economy` derives upkeep from the replayed units and regenerates
HP, while `GameDirector.resolve_attacker()` makes Combat read those stats
instead of a stale caller copy. The original shape gate still documents the
immediate purchase view; this gate proves the durable one.

## Second-round improvements

A second pass adds runtime atmosphere, live HUD feedback and complete faction art:

- **Atmosphere:** `_setup_atmosphere()` in `godot/scenes/map.gd` attaches the environment to `Camera3D.environment` — the Compatibility renderer ignores a runtime-added `WorldEnvironment` but honours the camera. Dark navy backdrop, colour ambient light, gentle depth fog, one shadowed sun and a faint `AtmosphereFloor` plane at y=-8. A procedural sky was tried and removed because the pitched-down RTS camera only saw its gray ground hemisphere. Seasons now tween `_environment.fog_light_color` (plus the overlay/sun); dead `_sky_material` state is gone.
- **Live HUD:** a read-only `LiveLedger` strip at screen top shows PAPR / STMP / APRV / PATI / REAL / PEND, updated by `set_resources()` from `_on_resources_changed` / `_on_pending_changed`. A `ToastStack` shows short-lived notes from guarded sim signals (`era_changed`, `agenda_played`, `mission_completed`, `technology_researched`, `enemy_action`, `building_locked`). Both are presentation-only — they never mutate sim state or touch the `Flavor` node that gameplay gates read. They are deferred with `host.add_child.call_deferred(...)` because HUDRoot is still setting up authored children when a child's `_ready()` fires.
- **Full faction art:** `godot/render/glb_assets.gd` maps all five tokens and kit paths; `godot/tools/sync_bundle.sh` and `tests/check_export.sh` cover every kit. `_spawn_buildings()` now derives building IDs from each faction's own dossier for synergy/aesthetic/revisionist instead of reusing Hegemony's (which spawned only the audit target and rival ministry).

`capture_screenshot.gd` sets `_codex_visible = true` at frame 2 to freeze cursor-driven edge-pan, so proof frames are reproducible. `capture_faction_showcase.gd` renders one `faction_<id>.png` per dossier and is part of the rendered-frames sweep, so all five kits are checked visually. Each later faction also has its own boss and five prop GLBs — no kit falls back to a procedural box. `bash tests/final_gates.sh` passes with `FINAL GATES: PASS` after these changes; re-run it after any edit and inspect the PNGs in Godot `user://`. See `HANDOFF.md` for the next-work queue.
