# Handoff to the Hermes agent (project-manager notes)

Read `AGENTS.md` first — the shared source of truth for tools and conventions. This file is the current state and the rules to follow while I manage from OpenCode.

## Rules that will make you more useful here

1. **Verify, don't narrate.** Before claiming a tool/engine is unavailable, actually check. A previous agent said "Blender is not installed" because the shell had no `blender` binary, while Blender 5.3.0 was live on the MCP bridge. Same trap applies to Godot now.
2. **Use the real engines.** Godot 4 is installed: `godot-4` (snap 4.7.2 mono) and `~/.local/bin/godot-4.3` (4.3). `godot` on PATH is the obsolete 3.1 snap — never use it for this project.
3. **Don't re-plan already-shipped work.** Read `HANDOFF.md` + `AGENTS.md` + `CHANGELOG.md`, then implement and verify. The user has explicitly asked for building over planning.
4. **Fix root causes, not symptoms.** Real parse errors were found only by running the engine (`for match` reserved keyword, `set_input_as_handled()` on Node instead of Viewport, duplicate `file_name`, missing `_as_dict`, unstarted `SimClock`). A fresh verifier also caught that `GLTFDocument` generates `ImporterMeshInstance3D`, not `MeshInstance3D` — so static-only / worker-self-tests are not enough. Verify independently.
5. **Stay fictional.** No real peoples, religions, nationalities or ethnic caricatures. Satire targets bureaucracy, corporate culture and game tropes.
6. **Exclusive file ownership when delegating.** If you spawn workers, give each disjoint files and verify each worker's output yourself before merging.

## r2 audit remediation — verified

The second surgical audit (`docs/audits/prince-parody-surgical-audit-2026-11-30-r2.md`)
found two new visual regressions and an inert accessibility layer. All were
fixed by seven disjoint workers (render / map / theme / minimap / sim / save /
Blender pipeline), then verified independently:

- `godot/render/hex_tile.gd`: authored GLB surface materials are preserved in
  both `_apply_pbr_to_imported()` and `_apply_color_modulate_to_node()`.
- `godot/scenes/map.gd`: fog off, camera pan delta clamped, reduced motion via
  `CodexThemeScript.use_reduced_motion()`, minimap handoff via `invalidate()`.
- `godot/theme/codex_theme.gd`: `use_reduced_motion()` / `use_high_contrast()`
  read project settings; `OS.has_feature("prefers_*")` was never a real tag.
- `godot/ui/minimap.gd`: springs stepped in `_process(delta)`, dirty-throttled
  redraw. `godot/sim/economy.gd`: heal clamped to authored `max_hp`.
- `godot/autoload/meta_progress.gd`: atomic tmp-write + rename-first save.
- `blender/pipeline/*.py`: 36 silent catches → logged exceptions (now 0).

New gate: `godot/tools/check_visual_contract.gd` (wired into `final_gates.sh`).
Dual-lane frozen-tree review found five more real defects, all fixed and
re-proven: `ImporterMesh` uses `get/set_surface_material` (not `surface_*`),
tile→`WorldSystems` wiring was dead, authored units have no `max_hp` so heal
still ran away, a failed `.tmp` write could replace a good save, and the
wildlife build driver discarded LOD/export return codes. The gate now probes
the ImporterMesh API path, real-content heal shape, save-write failure shape,
and tile wiring. Observed sweep after all revisions: `FINAL GATES: PASS` on
Godot 4.7.2 and 4.3; a real `game_render.png` confirms dark backdrop +
biome-coloured caps with seasonal tint active. Do not revert any of these
compatibility fixes.

## r3 audit + orchestration — verified

Full 10-lens audit of 72 files / 22,115 LOC found 21 more defects (4 P1, 11 P2,
6 P3), all fixed by five disjoint workers and independently diff-verified.
Highlights: stale `GameDirector._pending_ids` blocked live stamps; wildlife
never moved (`set_hex_grid` had zero callers); `wildlife_moved` was never
relayed; the dashboard wiped every agenda draw because it sniffed Dictionary
payloads for a signal name. Also fixed: mimicry's per-tick deep copy, audio
crossfade cutting at t=0, editor content shadowed by the bundled snapshot,
unchecked export exit code, partial `match_stats` saves, tautological reference
validation, stale faction selection/focus after refresh, reduced-motion gaps,
dead loading-screen timer, and several state-growth leaks.

New permanent gate: `godot/tools/check_runtime_contract.gd` drives the real
`map.tscn` to prove wildlife movement, grid injection and pending-queue
reconciliation (`wildlife_events=15`). Two worker APIs that do not exist on
Godot 4.3/4.7.2 (`Callable.get_bound_args`, `Viewport.get_focus_owner`) were
caught by the release gate and replaced. Final: `FINAL GATES: PASS` with all
13 gates on both engines; score 97/100 LOW, silent catches 0. See
`docs/audits/prince-parody-surgical-audit-2026-11-30-r3.md`.

The project is now named **Pajama Party** (`config/name`, window title) and the
full game is pushed to `https://github.com/TeacherEvan/PajamaParty` (`main`).
The original concept doc is preserved as `README.concept.md` with screenshots
in `docs/screenshots/`.

## Upgrade system — integrated and verified

Contract v3 is live: 5 sequential upgrades per building × 10 buildings × 5
factions = **250** authored upgrades, each with a typed ability from the closed
14-kind enum (`output`, `aura_buff`, `aura_debuff`, `shield`, `vision`, `heal`,
`xp_boost`, `saturation_relief`, `discount`, `decoy_field`, `immunity`,
`automation`, `ward`, `morale`). Faction capability families follow the plan:
Hegemony (output/immunity/discount/relief/debuff), Cargo Cult
(decoy/vision/automation/buff/output), Synergy (buff/shield/heal/xp/vision),
Aesthetic (buff/debuff/morale/output/vision), Revisionist
(heal/ward/discount/relief/automation). Player action is **U** on a selected
building; `Economy.upgrade_building()` spends through the existing resource
plumbing, re-emits `building_upgraded` through `GameDirector`, and the live
visual rank updates immediately. No real peoples/religions — satire stays on
bureaucracy and game tropes.

Art: 25 `UPG_<token>_rank_01..05.glb` ornaments in
`blender/exports/gltf/upgrade_kit/`, combined with each faction's own BLD GLB
by `building_visual.set_upgrade_level(0..5)`; the bundled copy and export PCK
are covered by `sync_bundle.sh` / `tests/check_export.sh`. Missing GLBs degrade
to procedural faction-tinted crowns, so the showcase never renders empty.

New proof (all owned by Worker J): `godot/tools/check_upgrades.gd` (headless
SceneTree gate: authored content shape, global id uniqueness, integral levels
1..5, exact per-kind params, positive/increasing costs, banned phrases absent;
then a fabricated dossier proving out-of-sequence rejection, levels 1→5,
resource spend, 5 signals, director forwarding, and a state change for each of
the 14 kinds), the manager's `godot/tools/check_upgrade_e2e.gd` (real `map.tscn`
+ U key, discounted spend, HUD cost, rank labels, max-rank refusal) and
`godot/tools/capture_upgrade_showcase.gd` (one real frame per faction with
levels 0..5 plus `upgrade_live.png`). `tests/final_gates.sh` runs both upgrade
gates and `capture_upgrade_showcase` and asserts all six new PNGs;
`tests/check_export.sh` adds `upgrade_kit` drift, rank-01/rank-05 presence and
the `res://art/gltf/upgrade_kit/` PCK assertion.

**Verified — `bash tests/final_gates.sh` → `FINAL GATES: PASS`.** That run
printed `CHECK_UPGRADES: PASS (upgrades=250, kinds=14, levels=5)` and
`CHECK_UPGRADE_E2E: PASS signals=5`, rendered all six upgrade frames, had zero
errors in editor scans and 120-tick runs on both Godot 4.7.2 and 4.3, and ended
with `CHECK_EXPORT: PASS` (upgrade_kit drift, rank-01/rank-05 presence and PCK
membership included). All six upgrade PNGs were inspected as real rendered
images with escalating rank ornaments and faction/level/upgrade/ability labels.
Two content clobbers were repaired on the way: both `tools/add_building_upgrades*.py`
scripts were deleted, `UPGRADE_PLAN.md` is marked superseded, and all 250
upgrades were restored/re-authored under the frozen contract v3 (independently
checked: 250 unique names and lore, 255 ids, 14 kinds, zero drift). A real
displayed-vs-charged cost bug was also fixed: `get_effective_upgrade_cost()`
now feeds the HUD, so discounts are shown before purchase.

## Second-round improvements — implemented; release sweep PASS

A second polish pass landed across four scopes (atmosphere, live HUD, full
faction art, dossier-derived buildings). The release sweep was re-run after
all of them: `bash tests/final_gates.sh` exits 0 with `FINAL GATES: PASS`,
including nine runtime gates, seven rendered frames, five faction-showcase
frames and the exported-build boot.

**Runtime atmosphere (`godot/scenes/map.gd`)** — `_setup_atmosphere()` attaches
the environment to `Camera3D.environment`, *not* to a runtime-added
`WorldEnvironment`: this project's Compatibility renderer ignores the latter
but honours the camera. Dark navy backdrop (`BG_COLOR`), colour ambient light,
gentle depth fog, one shadowed Sun and a large faint `AtmosphereFloor` plane at
y=-8 for depth. A procedural sky was tried and removed — the RTS camera pitches
down, so only its gray ground hemisphere was visible. Season changes now tween
`_environment.fog_light_color` alongside the existing overlay/sun tween; dead
`_sky_material` state was removed. `capture_screenshot.gd` sets
`_codex_visible = true` at frame 2 to freeze cursor-driven edge-pan so proof
frames are reproducible.

**Live HUD feedback (`godot/ui/hud.gd` + `map.gd`)** — a read-only `LiveLedger`
strip centred at the top shows PAPR / STMP / APRV / PATI / REAL / PEND, fed by
`set_resources()` from `_on_resources_changed` / `_on_pending_changed`. A
`ToastStack` shows short-lived messages from guarded sim signals:
`era_changed`, `agenda_played`, `mission_completed`, `technology_researched`,
`enemy_action`, `building_locked`. Pure presentation — never mutates sim state
and never touches the `Flavor` node that gameplay gates read. Gotcha: HUDRoot
is still setting up its authored children when a child's `_ready()` fires, so
a direct `add_child()` is rejected ("Parent node is busy setting up children");
both overlays are added with `host.add_child.call_deferred(...)`.

**Full faction art** — all five factions now have GLB kits. Hegemony (`kit/`)
and Cargo Cult (`cc_kit/`) were authored; `blender/pipeline/build_variant_faction_kits.py`
generated 22 GLBs each for synergy/aesthetic/revisionist into
`blender/exports/gltf/{synergy_kit,aesthetic_kit,revisionist_kit}/`.
`godot/render/glb_assets.gd` maps all five tokens and kit paths;
`godot/tools/sync_bundle.sh` and `tests/check_export.sh` cover every kit.
`_spawn_buildings()` now derives building IDs from each faction's own dossier
for the three later factions (previously they reused Hegemony's IDs and only
spawned the audit target + rival ministry).

**Commands to re-verify:**

```bash
godot-4 --headless --path godot --editor --quit
godot-4 --headless --path godot --quit-after 120
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_faction_showcase.gd
bash tests/final_gates.sh
```

`capture_faction_showcase.gd` now renders one frame per faction and is part of
the rendered-frames section of `tests/final_gates.sh`; all five kits are checked
visually. Inspect the PNGs in Godot `user://`. Each later faction also has its
own boss and five prop GLBs, so no kit falls back to a procedural box.

## HUD visual surgery — COMPLETE

Applied the plastic-surgery visual pass with zero functional changes: the HUD
now uses the shared manila-folder theme (`godot/ui/hud.gd` `_ready()`), gets a
16/13 px type hierarchy and stamp-red unit accent, and is narrowed in
`scenes/map.tscn` so it no longer sits under the right-hand department panel.
The hint bar has a dark `font_outline_color` so it stays readable over both sky
and bright hexes. `codex_theme.gd` gains tactile top-edge highlights, soft
shadows, cohesive `TabContainer` stock, a disabled button state and a 26 px
button target. Rendered proof: `game_render.png` and `game_closeup.png`
re-captured and inspected. Preflight scanner: no new defects; its lone
`FRAME_RATE_DEPENDENT_LERP` hit at `map.gd:2390` is a one-shot colour blend,
not a per-frame loop, and is documented in `CHANGELOG.md`.

## Soundscape + set dressing — COMPLETE

Device survey found `ffmpeg` (Vorbis/Opus encoders, `aecho`, `chorus`,
`equalizer`, `loudnorm`, `volumedetect`) and a working Blender 5.3 CLI at
`/snap/bin/blender` — `AGENTS.md` is stale on the latter. Both were used, not
just inventoried.

- `godot/tools/generate_music.py` synthesizes three seamless 24 s beds; ffmpeg
  processes them into `godot/audio/music/*.ogg` (~700 KB total). `AudioDirector`
  crossfades two `AudioStreamPlayer`s on era changes and on `X`/`Z` context.
  `CHECK_AUDIO` proves 7 cues, 3 beds and surface/archives/deep switching on
  both engines.
- `blender/pipeline/build_underground_props.py` exports three `PROP_*` GLBs into
  `underground_kit`; `sync_bundle.sh` bundles the kit, `GLBAssets` maps the new
  token and `underground_view.gd` places six props across both strata.
- Fixed a regression where signal-to-cue wiring used one 4-parameter callable
  (empty cue for 1/2-arg signals) and a capture click that resolved to the
  wrong hex after prop loading shifted camera timing.

## Terraria + Audio wave — COMPLETE

The last roadmap gaps are closed. `bash tests/final_gates.sh` → **FINAL GATES:
PASS**.

- **Mining sim** (`godot/sim/mining_system.gd`, `GameDirector`, `check_digging.gd`):
  2 strata + 4 node types from `data/reference/underground.json`; 10 Hz digs,
  era gates 2/3, depth-2 requires a completed surface dig on the same hex,
  authored yields applied once, deterministic RNG. `CHECK_DIGGING: PASS` on
  4.7.2 and 4.3 (`layers=2, site=ink_vein, duration=3.0s, ticks=30,
  yield={ "stamps": 6 }, dig_completed_total=2, era_gates=2/3, excavated=2`).
- **Underground visuals** (`underground_view.gd`, `map.gd`, `capture_digging.gd`):
  `X` cutaway, `Z` depth, LMB dig, 0.2 s site polling, stable `hex|depth` node
  map, progress discs, completed tunnel mouths + yield labels. `CAPTURE_DIGGING:
  PASS` with a real 1152x648 frame in `user://digging_render.png`; HUD proved
  `Excavation complete at (2, 0): STAMPS +6` from the signal payload.
- **Audio** (`audio_director.gd`, 7 procedural WAVs, `check_audio.gd`): raw-byte
  decode in dev, imported `.sample` fallback in exported PCKs, arity-matched
  signal wiring, rate limiting. `CHECK_AUDIO: PASS cues=7 bound=true played=7
  signals=4` on both engines. Exported boot reports `AudioDirector cues=7`.
- **Export**: `CHECK_EXPORT: PASS` — 12 reference sets, underground JSON,
  imported audio samples and 107 GLBs in the PCK; zero bundle drift.

Independent verification found and fixed four real defects: bound signal args
landed in the wrong callable parameter; `map.gd` dig handlers accepted zero
arguments while relays emit a Dictionary; exported audio decoded `cues=0`
because only imported `.sample` resources reach the PCK; and `GLBAssets`
looked for `res://gltf/<kit>/` while `sync_bundle.sh` bundles at
`res://art/gltf/<kit>/` (58 hidden "missing kit GLB" warnings in exported
builds); the PCK also stores only `.glb.import` + `.scn`, so the loader now
falls back to the imported scene. The export gate's `pipefail`/SIGPIPE greps
had masked the latter;
they are now pure-bash `case` matches. All fixed and re-verified.

## Verified state (do not redo)

- Content: 5 factions + 12 reference sets (including `absurdity_annex` and the new `underground`); `python3 tests/validate_content.py` → **17 files, 10,978 checks, 0 errors, 0 warnings**.
- Godot 4 headless gate clean on **both 4.7.2 and 4.3** (editor scan + `--quit-after 120`): no `SCRIPT ERROR` / `Parse Error` / `Failed to load`; `Factions: 5 | Reference sets: 12`, `Validation: OK (0 issues)`.
  ```bash
  godot-4 --headless --path godot --editor --quit
  godot-4 --headless --path godot --quit-after 120
  ```
  After *switching* Godot versions **or adding/removing a script in `godot/`**, run the editor scan once or `class_name` lookups (HexGrid/HexMath/HexTile) fail from stale cache.
- Permanent runtime QA gates (all PASS): `check_glb.gd` (both faction kits), `check_mimicry.gd` (replica/decoy contract), `check_absurdity.gd` (Annex loads + is drawable), `check_wildlife.gd` (19 wildlife/season/element GLBs), `check_animation.gd` (16 construction/upgrade/mine/loading GLBs). Run each with `godot-4 --headless --path godot --script res://tools/<name>.gd`. Godot 4.3 headless prints harmless `Parameter "m" is null` spam; 4.7 prints exit-time `RID allocations ... leaked at exit` after the GLB swap. Both are headless dummy-renderer artifacts — judge on `SCRIPT ERROR|Parse Error|Failed to load`.
- Playable main scene `godot/scenes/map.tscn`: 127 hexes, 5 biomes, RTS camera, selection, A* movement, minimap, HUD, Tab codex, 12 data-driven units + 2 buildings. The map now instances the exported kit GLBs for tiles, units and buildings.
- Real-time sim: `sim_clock.gd` (10 Hz) → `game_director.gd` → `economy.gd` / `combat.gd`. Right-click the teal Audit Target to file an attack; **Space** stamps it (full damage; unstamped self-resolves at half damage after one tick).
- Blender: 33-mesh Hegemony kit built live (`PP_HEGEMONY_KIT`), 39 GLBs in `blender/exports/gltf/` and `blender/exports/gltf/kit/`; exporter + LOD generator runtime-verified. Use `tools.blender.*` via Code Mode `execute`, not a shell `blender` command.

## Highest-value next work (pick in this order)

0. **Release sweep — DONE.** `bash tests/final_gates.sh` exits 0 with
   `FINAL GATES: PASS` after the second-round changes; re-run it after any
   further edit and inspect the rendered frames before calling a pass complete.
1. **Visual/GUI playtest** — a real rendered frame IS possible now: `DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd` saves a PNG to Godot's `user://` (for the snap: `~/snap/godot-4/40/.local/share/godot/app_userdata/Prince Parody - Phase 1 Codex/game_render.png`). Read that PNG to see it. First pass found and fixed: camera framing (continent was clipped by the HUD) and a stray white line across the screen (minimap camera-footprint polyline spilling outside its rect — fixed with `clip_contents = true`). Remaining visual tune: kit units read as tiny specks / tall thin poles vs buildings; units are scaled by width (0.30 BU) — consider scaling by height or increasing size.
2. **Deepen live play feedback** — the ledger and toasts are in place; next tune is camera framing during large fights and readability of tiny kit units at the default zoom.
3. **Gameplay depth beyond the verified slice** — era progression + agenda deck already have a gate (`check_era_agenda_ai` PASS); the remaining work is balancing their pace against the 10 Hz sim and surfacing them in the HUD.
4. **Bundling for export**: data and the GLB kit live outside `godot/`. Packaged builds need both bundled plus path changes in `FactionDatabase._content_path()` and `godot/render/glb_assets.gd`.
5. **Keep docs current**: `CHANGELOG.md`, `docs/README.md` and root `README.md` were just refreshed; update them again when the next phase lands.

## WAVE 3 — Absurdity Annex (integrated)

The user pushed for the satire to be turned up. Added `data/reference/absurdity_annex.json`:
12 escalation-grade incidents with 3 choices each, sharper and more ridiculous
about bureaucracy, corporate ritual and game conventions only — never any real
people, religion or nationality. Highlights: a meeting that outlives its staff,
mandatory happiness forms with a TERMINATION PENDING setting, interns who
notarise a birth certificate for Tuesday, a KPI that measures other KPIs, an org
chart that applies for management, and a final boss who grades his own rebellion.

- Declared in `tests/validate_content.py` `EXPECTED_REFERENCES` so the gate stays at 0 warnings.
- `godot/ui/codex.gd` now merges Annex entries into the Random Event draw pool
  (faction events + Annex), so the content is actually drawable, not just browsable.
- New gates: `godot/tools/check_absurdity.gd` (PASS) and
  `godot/tools/capture_absurdity.gd` (real 1152x648 codex frame saved to
  `user://absurdity_render.png`, Annex visible and selected).
- Full gate re-run: content PASS (10 files / 10,638 checks), 4.7.2 + 4.3 editor and
  game clean, `CHECK_GLB` / `CHECK_MIMICRY` / `CHECK_ABSURDITY` all PASS.

## WAVE 2 — Cargo Cult Confederacy (integrated, scope released)

`docs/plans/cargo_cult_confederacy_plan.md` is the source plan. Implemented with the
chosen defaults: **C key** files a facsimile, **2 key** swaps factions, **moderate**
surreal pressure.

- Worker C delivered `godot/sim/mimicry.gd` + changes to `effect_schema.gd`, `economy.gd`,
  `combat.gd`, `game_director.gd`: 15-tick rehearsal, 70% stats / 40% output, decoy
  targeting, shrine fidelity radius, Fax Oracle blank rulings, Hegemony stays inert.
- Worker D delivered `godot/scenes/map.gd` + `godot/render/glb_assets.gd`: faction swap,
  facsimile input, a selectable Rival Ministry at `(-5,3)`, replica visuals, per-faction
  GLB subpaths.
- I built the 33-mesh `PP_CARGO_CULT_KIT` and 33 GLBs in `blender/exports/gltf/cc_kit/`
  via `blender/pipeline/build_cargo_cult_kit.py`, with painted shadows and signature props.
- Verified visually with `godot/tools/capture_cargo_playtest.gd`: replica
  `Rival Ministry (replica)`, `role=building`, `is_decoy=true`, stats 168/9/12/1.
- Map/render verifier: **VERIFIED**. Fixed its warning (`C` no longer reports success on
  the inactive Hegemony faction) and both suggestions (fallback role `"building"`;
  token normalization in `kit_root()`).
- Sim verifier: **FAILED** on four real defects, all fixed and re-verified:
  1. Decoy mechanic dead end-to-end — map now emits `is_building`, `GameDirector.get_decoy_targets()`
     feeds replicas AND placed decoy buildings into `Combat.queue_attack()` alternatives.
     Playtest confirms `attack target_is_decoy: true`.
  2. Binary-float floor made 180×0.7 = 125 — now uses a 1e-6 epsilon (126).
  3. Upkeep was discounted and never charged — preserved verbatim and replica registered
     with `Economy.register_unit()`.
  4. Fidelity double-floored stats — `base_stats` stays unscaled; one combined 0.7×fidelity pass.
  Also added `numeric_id` and fixed typed-array call in the QA tool.
- New permanent QA gates: `godot/tools/check_glb.gd` and `godot/tools/check_mimicry.gd`
  (both PASS), plus `capture_cargo_playtest.gd` for a real rendered frame.
- Gates: content PASS (10,580 checks); 4.7.2 and 4.3 editor + game clean.

## Completed orchestration wave (scope released)

Two bounded workers ran with disjoint file ownership; both were independently verified. No file locks remain.

- **Worker A — GLB art swap**: `godot/render/glb_assets.gd` (new cached loader), `godot/render/hex_tile.gd`, `godot/scenes/map.gd`. Runtime glTF import with `GLTFDocument.append_from_file()` + `generate_scene()`; graceful procedural fallback. Its first verifier **FAILED** on a real defect — `generate_scene()` yields `ImporterMeshInstance3D`, so the AABB helper saw nothing and all scaling/alignment was a no-op. Fixed via `importer.mesh.get_mesh().get_aabb()` and re-verified at runtime: hex top y=0..0.2, clerk 0.34×1.7 → 0.30 wide (top 1.457), ministry 2.2 wide → footprint target.
- **Worker B — sim gaps**: `godot/sim/effect_schema.gd`, `godot/sim/economy.gd`. Closed all four gaps: generic shells placeable (10 shells indexed from `generic_buildings.json`, faction ids win collisions); `area` prose deltas routed only to in-radius units; Obelisk conversion parsed and applied deterministically to sim-owned unit data; `formsprint` 5% decay parsed and applied with tick/minute rate scaling. Verified **VERIFIED**, 18/18 runtime assertions, no critical defects.
- **Cross-scope follow-up I applied**: `Economy.update_unit_hex(id, hex)` + `GameDirector.update_unit_hex()` + a call in `map.gd::_update_units()` so area effects follow moving units instead of their spawn hex. Gate re-run clean afterwards.

## Watch-outs

- `effects` is polymorphic: building effects are prose arrays, event-choice effects are resource maps. `godot/sim/effect_schema.gd` is the only prose interpreter — never scatter keyword matches elsewhere.
- `FactionDatabase._content_path()` reads `<workspace>/data` from `<workspace>/godot` via absolute path. `glb_assets.gd` does the same for `<workspace>/blender/exports/gltf/kit/`. Both need bundling changes for exported builds.
- `GLTFDocument` has `append_from_file()`, **not** `append_from_path()` (confirmed on 4.3 and 4.7.2). Imported scenes contain `ImporterMeshInstance3D` nodes; `load("res://...glb")` cannot work because there are no `.import` files.
- `set_input_as_handled()` is a `Viewport` method, not `Node`. `match` is a reserved keyword in GDScript.
- No git repo in this workspace — no commits/PRs.

## Massive-expansion wave — COMPLETE

All five workers (A content, B sim, C map, D UI, E animation) and both fresh
verifiers landed. Final state, re-verified after fixes:

- One MASSIVE continent: `MASSIVE_RADIUS = 16` → **817 tiles**. Both factions
  now spawn their FULL authored roster: **10 units + 10 buildings** plus the
  two hostile structures (12 building nodes), and 15 wildlife. GLB loader
  caches templates (812 hits / 5 misses over 817 tile-cap loads). No map
  switching anywhere. The playtest resource grant was raised so every
  authored building is actually affordable (Hegemony 770/143/13; Cargo Cult
  885/50/130 paperwork/stamps/approvals).
- Dashboard + loading screens live; seasons, 12 technologies, 12 missions,
  5 elements and 15 seeded wildlife run through the frozen `GameDirector` API.
- `building_visual.gd` drives all six states: `PENDING REVIEW`,
  `CONSTRUCTING 42%`, `OPERATIONAL`, `UPGRADED · TIER 02`,
  `UPGRADED · TIER 03`, `STALLED · MANDATORY MEETING`. Procedural gear
  counter-rotation, press bob and conveyor sheets verified over 12 frames on
  both engines.
- 107 GLBs total across `kit/` (39), `cc_kit/` (33), `wildlife_kit/` (19),
  `animation_kit/` (16).

Defects found by verification and fixed:
1. **Empty map render** — `HexGrid`/`HexMath`/`HexTile` used `class_name`, and
   Godot 4.7/4.3 rewrite the global-class cache incompatibly. Switching engines
   made `map.tscn` fail to parse and render zero tiles. Removed `class_name`;
   all consumers now use `preload` constants. Both engines run back-to-back
   with 0 errors and `MAP: radius=16 tiles=817`.
2. **Dashboard leaked a Node per click** — press handlers called `refresh()`
   synchronously while freeing the emitting Button. Now `call_deferred("refresh")`
   + `queue_free()` in `_clear_buttons()`.
3. **Wildlife spawned in the wrong biome** at forced-guarantee coords —
   `_biome_id_at()` now mirrors `HexGrid.BIOME_GUARANTEES` (5/5 exact).
4. **Loading screen pre-tree `setup()`** emitted a Timer error — guarded by
   `is_inside_tree()`; `finish()` resets `_wired` for re-use.
5. **Dashboard clipped** — root now uses the full slot below the minimap and
   the ScrollContainer shows a scrollbar; resource floats format compactly.

Final gates: content validator PASS; editor scan + 120-tick run clean on both
4.7.2 and 4.3; `CHECK_GLB`, `CHECK_MIMICRY`, `CHECK_ABSURDITY`,
`CHECK_WILDLIFE`, `CHECK_ANIMATION` all PASS. Real rendered frames in `user://`:
`game_render.png`, `game_closeup.png`, `animation_showcase.png`,
`worker_d_dashboard.png`, `worker_d_loading.png`.

The acceptance gaps listed in the previous wave are all closed in the section below.

## Acceptance wave — COMPLETE (ready for review)

All five gaps above are now closed. `bash tests/final_gates.sh` → **FINAL
GATES: PASS** (content validator; editor scans and 120-tick runs on 4.7.2 and
4.3; seven runtime gates; five rendered frames; exported-binary boot).

- **Era gates**: 4 eras load from `eras.json`; requirement buildings are seeded
  at (8,0)..(8,3) so `internship → middle_management` is reachable from setup
  alone. Later gates report honest shortfalls and open only after `grant()`.
- **Agenda deck**: 10 cards per faction, all playable. `EffectSchema` gained
  per-resource `periods` plus duration/buff/debuff/drain/win-condition hooks;
  all prose interpretation stays in that one file. Verified one-off patience
  −6 / reality −1 and per-tick paperwork +8 on `mandatory_overtime`.
- **Enemy AI**: 5 deterministic actors, one action every 30 ticks via
  decoy-aware `Combat.queue_attack`, resource levies, and audit holds. On tick
  wiring was fixed (direct clock connection removed — it double-applied).
- **Clickable replicas**: facsimiles use collision layer 8 with a replica-first
  ray in `_handle_select`; the QA gate no longer hides source colliders. Keys
  use `numeric_id`, not `int("replica_N")`.
- **Proportions**: units are 0.95 BU tall / ~0.74 wide after a rendered A/B;
  collider, ring and nametag derive from the GLB AABB.
- **Faction selection**: the dashboard tab emits `faction_selected`, wired to a
  shared `map.gd::_set_faction()`; `GameDirector.get_faction_id()` added. All
  five factions selectable. Fixed `CapsuleMesh.mid_height` in the hero fallback.
- **Export**: `export_presets.cfg` + bundled `godot/data/` and `godot/art/gltf/`
  (sync via `godot/tools/sync_bundle.sh`); GLB import reads bytes and uses
  `append_from_buffer` so models load from the PCK. Zero bundle drift.

Independent verifiers: UI **VERIFIED** (no leaks, 18 press cycles, nodes 67→67);
sim **VERIFIED after fixes** (double-tick and cadence defects found and fixed);
map **FAILED then fixed and re-verified** (replica occlusion by source collider,
pole-like units). No worker-owned file remains unverified.

New permanent gates: `check_replica_pick.gd`, `check_era_agenda_ai.gd`.
Sweep: `tests/final_gates.sh`. Export: `tests/check_export.sh`.

Remaining roadmap: underground digging layers, audio.
