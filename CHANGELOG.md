# Changelog

All notable changes to Prince Parody are documented here. Format follows
[Keep a Changelog](https://keepachangelog.com/en/1.1.0/) and the project uses
calendar versioning for phase milestones.

## [r2 audit remediation] — 2026-11-30

Status: implemented by 7 disjoint workers and independently verified.

### Fixed

- **White hex caps:** `hex_tile.gd` now duplicates and tunes authored GLB
  surface materials instead of overwriting them with a white `material_override`;
  seasonal tint uses the same per-surface path with a tint-color meta guard.
- **Grey backdrop:** fog disabled in `_setup_atmosphere()` after an A/B render
  proved it washed out the validated dark navy backdrop.
- **Inert accessibility:** reduced-motion/high-contrast now read project
  settings via `CodexThemeScript.use_reduced_motion()` / `use_high_contrast()`;
  `OS.has_feature("prefers_*")` (never set by Godot) is gone.
- **Camera teleport:** camera pan integrates a clamped 50 ms step.
- **Minimap:** spring stepping moved to `_process(delta)` with the real delta;
  dirty-throttled redraw replaces an unconditional 817-circle redraw/frame.
- **Heal runaway:** per-tick heal clamps to an authored `max_hp`.
- **Save corruption:** `MetaProgress._save()` writes `.tmp`, flushes, then
  rename-first with a guarded remove-and-retry.
- **Build masking:** all 36 Blender pipeline silent catches now log context;
  telemetry reports zero silent catches.

### Proof

- New permanent gate `godot/tools/check_visual_contract.gd` (real node/material
  probes, fog state, accessibility helpers, heal-cap probe) wired into
  `tests/final_gates.sh`.
- `bash tests/final_gates.sh` → **FINAL GATES: PASS** on Godot 4.7.2 and 4.3;
  a real `game_render.png` shows dark navy backdrop and biome-coloured caps.
- Dual-lane frozen-tree review then caught and fixed five more defects:
  `ImporterMesh` API mismatch in exported builds, dead tile→`WorldSystems`
  season wiring, heal cap never binding on real content (no authored
  `max_hp`), unchecked temp-write error in save, and discarded LOD/export
  return codes in the wildlife driver. The gate now probes all of these.
- Health score recomputed: **94/100 LOW** (was 77 HIGH / 55 CRITICAL), M_kill
  87.5% (was 62.5% / 25.8%), silent catches 0.

## r3 audit + orchestration (2026-11-30)

- Full 10-lens audit (72 files / 22,115 LOC) found 21 defects (4 P1, 11 P2, 6
  P3); five disjoint workers fixed all and each diff was independently checked.
- P1: stale combat pending queue blocked live stamps; wildlife never moved
  (missing `set_hex_grid` injection); `wildlife_moved` not relayed; dashboard
  wiped every agenda draw by sniffing Dictionary payloads for a name.
- P2/P3: mimicry per-tick deep copy, audio crossfade cut at t=0, editor content
  shadowed by bundled snapshot, unchecked export exit, partial save merge,
  tautological reference validation, stale faction focus after refresh,
  reduced-motion gaps, dead loading timer, several unbounded state arrays.
- Two invalid Godot 4 APIs from worker edits (`Callable.get_bound_args`,
  `Viewport.get_focus_owner`) were caught by the release gate and replaced.
- New gate `check_runtime_contract.gd` drives the real map to prove the P1
  fixes; wired into `final_gates.sh`. `FINAL GATES: PASS` on 4.7.2 + 4.3 with
  13 gates. Score 97/100 LOW, M_kill 94.4%, silent catches 0.
- Project renamed to **Pajama Party**; full game pushed to
  `TeacherEvan/PajamaParty` `main`, concept doc kept as `README.concept.md`.

## [Deep Building Upgrades] — 2026-11-30

### Added

- **250 building upgrades** (5 per building × 10 × 5 factions) under contract
  v3. Each has sequential level 1..5, positive increasing costs, prose effects,
  unique names/lore and one typed ability from the closed 14-kind enum:
  `output`, `aura_buff`, `aura_debuff`, `shield`, `vision`, `heal`, `xp_boost`,
  `saturation_relief`, `discount`, `decoy_field`, `immunity`, `automation`,
  `ward`, `morale`. Faction identities differ in which family their buildings
  lean on (Hegemony red tape, Cargo Cult facsimiles, Synergy consensus,
  Aesthetic approval, Revisionist errata).
- **`U` key** buys the next sequential upgrade for a selected building; HUD
  inspector and toasts report name/level/cost/ability, and the
  `building_upgraded` signal drives the live rank change.
- **25 faction rank ornaments** (`UPG_<token>_rank_01..05.glb`) combined with
  each faction's BLD GLB for 250 distinct final silhouettes, with procedural
  faction-tinted crowns when art is missing.
- **Proof gates:** `godot/tools/check_upgrades.gd`,
  `godot/tools/capture_upgrade_showcase.gd` (six real PNGs: five faction
  rank ladders plus `upgrade_live.png`), plus new gate/frame/assertion entries
  in `tests/final_gates.sh` and `upgrade_kit` drift/presence/PCK assertions in
  `tests/check_export.sh`.

### Verification

Verified: `bash tests/final_gates.sh` → `FINAL GATES: PASS` with
`CHECK_UPGRADES: PASS (upgrades=250, kinds=14, levels=5)`,
`CHECK_UPGRADE_E2E: PASS signals=5`, six real 1152×648 upgrade frames, clean
scans/runs on both engines and `CHECK_EXPORT: PASS` including upgrade_kit.
Also fixed: the sweep's gate regex now accepts digits in `CHECK_UPGRADE_E2E`;
the HUD now shows discounted upgrade costs via `get_effective_upgrade_cost()`;
both content-clobber scripts were deleted and all 250 upgrades restored under
contract v3.

## [Atmosphere, Live HUD and Full Faction Art] — 2026-11-30

### Added

- **Five complete faction art kits.** Hegemony (`kit/`) and Cargo Cult
  (`cc_kit/`) were authored; synergy, aesthetic and revisionist now have 22 GLBs
  each in `blender/exports/gltf/{synergy_kit,aesthetic_kit,revisionist_kit}/`,
  built by `blender/pipeline/build_variant_faction_kits.py`.
  `godot/render/glb_assets.gd` maps all five tokens and kit paths;
  `godot/tools/sync_bundle.sh` and `tests/check_export.sh` cover every kit.
- **Live HUD feedback.** A read-only `LiveLedger` strip centred at the top shows
  PAPR / STMP / APRV / PATI / REAL / PEND, updated through `set_resources()`
  from `_on_resources_changed` / `_on_pending_changed`. A `ToastStack` shows
  short-lived messages from guarded sim signals: `era_changed`,
  `agenda_played`, `mission_completed`, `technology_researched`, `enemy_action`,
  `building_locked`. Both are pure presentation — they never mutate sim state
  and never touch the `Flavor` node that gameplay gates read.
- **Faction showcase frames** in the rendered-frames sweep: a
  `capture_faction_showcase.gd` harness plus five `faction_<id>.png` proof frames
  let all five kits be checked visually. Each later faction also has its own
  boss and five shared prop GLBs, so no kit falls back to a procedural box.

### Changed

- **Atmosphere is attached to the camera** in `_setup_atmosphere()`:
  `Camera3D.environment`, not a runtime-added `WorldEnvironment`, because this
  project's Compatibility renderer ignores the node but honours the camera.
  Dark navy backdrop (`BG_COLOR`), colour ambient light, gentle depth fog, one
  shadowed Sun and a large faint `AtmosphereFloor` plane at y=-8. A procedural
  sky was tried and removed — the pitched-down RTS camera only saw its gray
  ground hemisphere.
- Season changes now tween `_environment.fog_light_color` alongside the
  existing overlay/Sun tween; dead `_sky_material` state was removed.
- `_spawn_buildings()` derives building IDs from each faction's own dossier for
  synergy/aesthetic/revisionist instead of reusing Hegemony's IDs (which left
  those factions with only the audit target and rival ministry).
- `capture_screenshot.gd` sets `_codex_visible = true` at frame 2 to freeze
  cursor-driven edge-pan, making proof frames reproducible.

### Fixed

- HUD overlays are attached with `host.add_child.call_deferred(...)`. HUDRoot
  is still setting up its authored children when a child's `_ready()` fires, so
  a direct `add_child()` was rejected ("Parent node is busy setting up
  children").

### Verified (commands to run)

`bash tests/final_gates.sh` exits 0 with `FINAL GATES: PASS` after these changes
(nine runtime gates, seven rendered frames, five faction-showcase frames, export
boot). Re-run these after any edit, then inspect the generated PNGs in Godot
`user://`:

```bash
godot-4 --headless --path godot --editor --quit
godot-4 --headless --path godot --quit-after 120
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_faction_showcase.gd
bash tests/final_gates.sh
```

## [HUD Visual Surgery] — 2026-11-30

### Changed

- The in-game HUD now shares the codex/dashboard manila-folder theme instead of
  the engine default. Heading/body font hierarchy, a stamp-red accent on the
  active unit name, word wrapping and a dark outline on the hint bar make both
  columns legible over the 3D continent.
- HUD width stops 12 px short of the right-hand department panel, so the two
  surfaces no longer overlap and clip the unit-info column.
- `StyleBoxFlat` surfaces gain a heavier top edge (specular highlight) and a
  soft offset shadow; tabbed ledgers use the same folder stock, and buttons have
  a complete normal/hover/pressed/focus/disabled state set.
- Dashboard buttons are 26 px tall, clearing the 24 px WCAG 2.5.8 target.
- The codex search slip's placeholder is dark ink instead of near-invisible
  low-alpha gray. The export drift check now also covers `underground_kit`.

### Verified

Preflight scanner reports no new defects. Its one `FRAME_RATE_DEPENDENT_LERP`
hit at `scenes/map.gd:2390` is triaged as a false positive: that `.lerp()` is a
one-shot target-colour blend and the animation itself is a 1.2 s `tween_property`
(`map.gd:2404-2409`), which is time-based. Both engines parse clean; the full
gate sweep and re-rendered frames cover the new skin.

## [Soundscape + Set Dressing] — 2026-11-29

### Added

- **Adaptive soundtrack**: three seamless 24-second beds synthesized with
  `godot/tools/generate_music.py` and processed with the device's ffmpeg
  (`aecho`, `equalizer`, `chorus`, `loudnorm`, Vorbis at 22.05 kHz). Total music
  payload is ~700 KB. `AudioDirector` crossfades between surface, Archives and
  Deep Filing beds on era changes and on `X`/`Z` excavation context changes.
- **Underground props**: three Blender-authored GLBs (`PROP_archives_shelf_01`,
  `PROP_filing_cabinet_01`, `PROP_floating_file_01`) built by
  `blender/pipeline/build_underground_props.py` and placed across both strata.

### Fixed

- Signal-to-cue wiring had regressed to a single 4-parameter callable, so 1-
  and 2-argument signals played an empty cue; it is arity-matched again and the
  gate now checks that `era_changed` also switches the music bed.
- The digging capture aimed its click at y=-0.6, which resolved to a neighbouring
  hex once prop loading shifted camera timing; it now unprojects the real tile
  surface at y=0.

### Verified

`tests/final_gates.sh` covers the new beds and props: `CHECK_AUDIO` asserts 3
music streams plus all context switches, the export proof asserts the Ogg beds,
underground prop GLBs and `AudioDirector cues=7 music=3`, and `CAPTURE_DIGGING`
re-renders the cutaway with the set dressing in place.

## [Terraria + Audio Wave] — 2026-11-29

### Added

- **Diggable underground** (`data/reference/underground.json`, 6 entries): two
  strata — The Archives (depth 1, era index ≥ 2) and The Deep Filing (depth 2,
  era index ≥ 3) — plus four embedded node types. Digging is a real-time 10 Hz
  process with per-site progress, not a turn: `start_dig()` opens a site,
  `on_tick()` advances it and applies the authored yield exactly once on the
  closing tick. Depth 2 on a hex opens only after that hex's surface has been
  excavated. `MiningSystem` injects economy/RNG/era and has a byte-for-byte
  fallback so digging works even if content is missing.
- **Excavation view** (`godot/render/underground_view.gd`, `map.gd`): `X` toggles
  a reversible cutaway, `Z` cycles depth, LMB calls `can_dig()` → `start_dig()`.
  Active digs show a growing disc; completed digs a dark tunnel mouth with a
  gold rim, shaft beam and billboarded yield label. Surface GLB art is hidden
  only while the cutaway is open and restored verbatim. HUD reports the layer,
  dig progress and the completion payload (`Excavation complete at (2, 0):
  STAMPS +6`).
- **Procedural audio** (`godot/autoload/audio_director.gd`, 7 WAVs under
  `godot/audio/sfx/`): stamp, paper, approval, rejected, dig, era and alert
  cues, synthesized in Python with no external assets. Cues are decoded from
  raw bytes in dev builds and loaded through Godot's `.import` resources in
  exported builds. The autoload binds to the live GameDirector and subscribes
  with signal-arity-matched callables; rate limiting prevents spam.

### Fixed

- Audio cues initially reported `cues=0`: a typed-array constructor was parsed
  as a call on an expression, raw WAVs had no loader, and this engine build does
  not expose `PackedByteArray` decoding helpers to GDScript. The decoder now
  uses `FileAccess` seeks/reads, with an imported-resource fallback for PCKs.
- Signal-to-cue wiring originally landed the bound cue in the wrong parameter
  for 1- and 2-argument signals; each signal now gets an arity-matched callable.
- `map.gd` dig handlers took no argument while the relays emit a Dictionary;
  they now consume the payload and format `site["yield"]` into the HUD.
- `BiomeArt` is a Node3D wrapper, not a MeshInstance — the cutaway now hides
  every non-collider Node3D child and restores them on exit.
- Bundled `godot/data/` was stale and lacked `underground.json`; the bundle was
  re-synced and `data/SCHEMA.md` now documents the new reference set.
- `GLBAssets.kit_root()` looked for `res://gltf/<kit>/` but `sync_bundle.sh`
  bundles kits at `res://art/gltf/<kit>/`, so exported builds logged 58
  "missing kit GLB" warnings and fell back to procedural meshes. It now uses
  the bundled path in exports while keeping the live Blender export preferred
  in the editor. The PCK also stores only `.glb.import` + generated `.scn` —
  never raw GLB bytes — so `load_model()` now falls back to resolving the
  imported scene through ResourceLoader. The export gate's `pipefail`/SIGPIPE
  greps had masked this and a false reference-set failure; they are now
  pure-bash `case` matches.

### Verified

`tests/final_gates.sh: FINAL GATES: PASS` — content validator, editor scans and
120-tick runs on both engines, nine runtime gates (including `check_digging`
and `check_audio`), six rendered frames and the exported-binary boot. The new
`CAPTURE_DIGGING` frame proves a real cutaway with a completed tunnel, a 27%
second shaft and a `STA +6` yield label; the export boot reports 12 reference
sets and `AudioDirector cues=7`.

## [Acceptance Wave] — 2026-11-29

### Added

- **Era gates**: all 4 eras from `eras.json` are live. Requirement buildings are
  seeded at setup so the first promotion is reachable; later gates honestly
  report resource shortfalls until they are funded. `advance_era()` charges the
  authored cost and emits `era_changed`.
- **Agenda deck**: all 10 faction cards are playable with real mechanical
  effects — resource deltas, per-tick cadences, timed unit buffs and enemy
  debuffs, staged drains, and a win condition that never ends the match. New
  structured hooks live only in `effect_schema.gd`.
- **Real-time enemy AI**: five deterministic hostile actors act every 3 s via
  decoy-aware `Combat.queue_attack`, resource levies and audit holds. Toggleable
  with `set_ai_enabled`; never crashes with an empty player roster.
- **Clickable facsimiles**: replicas have a dedicated collision layer (8) and a
  replica-first ray, so clicking a copy selects the copy even though it shares
  a hex with the structure it imitates. `C` then files a facsimile of that copy.
  The QA gate exercises the real unmodified-collider path.
- **Faction selection**: the dashboard's Department Selection tab now drives a
  shared `_set_faction()` path — all five factions are selectable, with GLB art
  for the two backed factions and procedural stand-ins for the other three.
- **Self-contained export**: `export_presets.cfg`, bundled `godot/data/` +
  `godot/art/gltf/` (rebuilt by `godot/tools/sync_bundle.sh`), res:// fallbacks
  in `FactionDatabase` and `glb_assets`, and GLB import via
  `append_from_buffer` so models load from inside the PCK.

### Fixed

- `game_director.gd` was double-driving agenda/AI ticks (direct clock signal +
  `_on_tick`); removed the direct connections.
- Agenda effects carried one global cadence, turning one-off patience/reality
  losses into 20-second drains. `EffectSchema` now emits per-resource `periods`.
- `dashboard.gd` called instance methods on the `MetaProgress` preload *class*;
  it now uses the autoload node.
- Units were pole-like and taller than footprint-1 buildings; height factor
  lowered to 0.95 with width 2.7, collider/ring/nametag still AABB-derived.
- `CapsuleMesh.mid_height` / `top_radius` are not Godot 4 properties; the hero
  fallback now uses `radius` + `height`.
- Replica visuals had no collider and used `int("replica_N") == 0`, collapsing
  every copy onto one node; now keyed by `numeric_id`.

### Verified

`tests/final_gates.sh: FINAL GATES: PASS` — content validator, editor scans and
120-tick runs on 4.7.2 and 4.3, seven runtime gates, five rendered frames, and
an exported-binary boot (`Factions: 5 | Validation: OK | MAP: radius=16 tiles=817`).
Independent verifiers scoped UI as VERIFIED and found the sim/map defects listed
above; all were fixed and re-verified.

## [Massive Expansion] — 2026-11-29

### Added

- **One MASSIVE continent** at radius 16 — 817 hexes, no map switching. Camera
  rescaled, GLB loader caches templates (812 hits / 5 misses over 817 loads).
- **Full authored roster in play**: both factions now spawn all 10 units and
  all 10 buildings from their JSON, plus the two hostile structures and 15
  wildlife; the playtest grant covers every building cost.
- **Living world systems**: 4 seasons, 12 technologies, 12 missions, 5 elements
  and 15 seeded wildlife, all exposed through the frozen `GameDirector` API.
- **In-game dashboard** (season, tech, missions, wildlife, elements, ledger) and
  a cycling loading screen.
- **Construction / upgrade / active-mine visuals**: `building_visual.gd` with
  six states, procedural counter-rotating gears, bobbing press and moving
  conveyor sheets, plus snap-on upgrade tiers and a stall lock.
- **Art**: 16 new animation-kit GLBs and 19 wildlife/season/element GLBs
  (107 total). New gates `check_wildlife.gd`, `check_animation.gd` and capture
  tools `capture_closeup.gd`, `capture_animation_showcase.gd`.

### Fixed

- **Empty map on engine swap**: removed `class_name` from the three hex types;
  they are preload constants now, so Godot 4.7 and 4.3 no longer invalidate
  each other's global-class cache. Both engines run clean back-to-back.
- **Dashboard button leak**: press handlers defer `refresh()` and clear buttons
  with `queue_free()` — no locked-object error, no orphan per click.
- **Wildlife biome parity**: sim-side habitat now mirrors
  `HexGrid.BIOME_GUARANTEES` instead of only the hash.
- **Loading screen**: pre-tree `setup()` no longer starts an out-of-tree Timer;
  `finish()` allows clean re-use.
- Dashboard layout and compact resource-number formatting.

### Verified

Content validator PASS; editor scan + 120-tick run clean on 4.7.2 and 4.3; all
five runtime gates PASS; real rendered frames for the continent, in-map units,
and all six building states.

## [Absurdity Annex] — 2026-11-29

### Added

- **`data/reference/absurdity_annex.json`**: 12 escalation-grade events with
  three choices each — sharper, more ridiculous satire of bureaucracy,
  corporate ritual and game conventions. Examples: a meeting that outlives
  everyone in it, mandatory happiness disclosure, interns who unionise Tuesday,
  a KPI that measures KPIs, an org chart that applies for management, and a
  final boss who conducts his own performance review. Satire points upward at
  institutions only; no real peoples, religions or nationalities.
- **Codex Random Event draw** now merges the Annex into the pool, so the new
  content appears in play rather than only in the reference browser.
- **QA gates** `godot/tools/check_absurdity.gd` and
  `godot/tools/capture_absurdity.gd`.

### Changed

- Content contract declares the new reference set (10 files, 10,638 checks,
  0 errors, 0 warnings). Both Godot versions re-verified clean.

## [Phase 1 — Data + Codex] — 2026-11-29

Status: delivered. Phase 1 content and the browsable codex are complete and
validator-green. The design is documented in
[`docs/design/prince-parody-gdd.md`](docs/design/prince-parody-gdd.md); the
simulation layer described below was added in Phase 2.

### Added

- **Content contract v2** in [`data/SCHEMA.md`](data/SCHEMA.md): the required
  JSON shape for one faction (identity, six-part lore, resources, 5 traits,
  10 buildings, 10 units, 2 heroes, 10 agenda cards, 20 events with 3 choices
  each) and three shared reference files.
- **Five core faction data files** under `data/factions/`, one per planned
  bureaucracy: `paperwork_hegemony`, `cargo_cult_confederacy`,
  `synergy_syndicate`, `aesthetic_imperium`, `revisionist_collective`. Each
  has a distinct signature mechanic and a mix of deadpan, slapstick and
  surreal tone.
- **Four shared reference files** under `data/reference/`: `eras.json` (4
  eras), `biomes.json` (5 biomes), `global_events.json` (12 neutral events) and
  `generic_buildings.json` (10 shared building shells).
- **Headless content validator** at
  [`tests/validate_content.py`](tests/validate_content.py): standard-library
  only, discovers every faction/reference JSON, enforces contract v2, reports
  PASS/FAIL with counts and exits non-zero on failure. Missing or malformed
  files are reported clearly instead of crashing.
- **Validator documentation** at [`tests/README.md`](tests/README.md), including
  a CI suggestion.
- **Documentation hub** at [`docs/README.md`](docs/README.md), pointing to the
  GDD, the schema and both content folders.
- **Content and licence notes** at
  [`LICENSE-NOTES.md`](LICENSE-NOTES.md): original satire only, no real peoples
  depicted, third-party tools carry their own licences.

### Scope notes

- Phase 1 deliverable is a **browsable in-game codex** over the data; the
  simulation was added in Phase 2 rather than being part of this phase.
- The Godot code was upgraded to Godot 4 and is runtime-verified headlessly on
  both 4.7.2 and 4.3.

## [Phase 2 — Playable hex-map slice] — 2026-11-29

Status: implemented and engine-verified.

### Added

- **Playable main scene** `godot/scenes/map.tscn`: a 127-hex continent (radius
  6) across five authored biomes, RTS camera (WASD/edge scroll/middle-drag/
  wheel zoom), left-click selection, right-click A* movement, minimap and a
  live HUD. Tab opens the Phase 1 codex overlay.
- **Real-time deterministic simulation**: a 10 Hz `SimClock` drives `Economy`
  and `Combat` through `godot/sim/game_director.gd`. Production, costs,
  patience → Mandatory Meeting, saturation → reality integrity, counters and
  deferral are all data-driven from the authored faction JSON.
- **Signature mechanic live**: right-click the Audit Target to file an attack
  into Pending Review; SPACE stamps it for full damage. Unstamped attacks
  self-resolve at half damage after one tick.
- **Blender art kit**: a 33-mesh Hegemony kit (5 biome tiles, 10 buildings,
  10 units, 2 heroes, boss, 5 props) plus 12 sockets and 22 materials, built
  live through the Blender MCP bridge. 39 GLB files exported with LODs.
- **Runtime gates**: `godot-4 --headless --path godot --editor --quit` and
  `godot-4 --headless --path godot --quit-after 120` both clean on Godot 4.7.2
  and 4.3; content validator at 9 files / 10,580 checks / 0 errors.

### Fixed during integration

- Reserved-identifier and Godot-3-era API errors found only by running the real
  engine (`for match`, `set_input_as_handled()` on `Node`, duplicate `file_name`,
  missing `_as_dict()`, unstarted `SimClock`).
- GLB AABB inspection was blind to `ImporterMeshInstance3D`, silently disabling
  all model scaling; minimap camera-footprint drawing spilled across the screen
  until `clip_contents` was enabled. Camera framing was re-centred above the HUD.

## [Wave 2 — Cargo Cult Confederacy playable] — 2026-11-29

Status: implemented and independently verified.

### Added

- **Runtime faction swap** with `2` and **facsimile filing** with `C`, including a
  selectable hostile Rival Ministry on a far hex.
- **Mimicry simulation** (`godot/sim/mimicry.gd`): 15-tick rehearsal, 70% stat and
  40% output copies, decoy targeting, shrine fidelity radius, Fax Oracle blank
  rulings, all parsed from the authored prose by `effect_schema.gd`.
- **33-mesh Cargo Cult kit** in `PP_CARGO_CULT_KIT`, with painted shadows, a
  tilted clipboard shrine, a blank ruling and brass lettering; 33 GLBs exported
  to `blender/exports/gltf/cc_kit/`.
- **Visual QA tooling**: `godot/tools/capture_screenshot.gd`, `check_glb.gd` and
  `capture_cargo_playtest.gd` — real rendered frames can be captured and read.

### Fixed during this wave

- Loader searched only `gltf/kit/`, so the Cargo Cult GLBs were silently ignored;
  it now resolves a subpath per faction token.
- Replica copies of the Rival Ministry were not flagged as decoys because the
  map sent `role="support"`; enemy structures now send `role="building"`.
- A tick-signal arity mismatch (`clock.tick(int)` → `on_tick()`) was caught by a
  fresh verifier and fixed.
