# AGENTS.md — Prince Parody

Start with `HANDOFF.md` for current state, verified commands and the next-work queue.

## What this is
A **real-time, never turn-based** parody strategy game: WC3 + AoE3 + StarCraft + Factorio + Terraria on a hex continent. Phase 1 data/codex + a Phase 2 playable hex-map slice now exist. Godot 4 code, Blender → glTF art, JSON content.
- Hard content rule: original fictional bureaucracies only. **No real peoples, religions, or ethnic groups.** Satire targets bureaucracy, corporate culture, and game tropes.
- Source of truth: `docs/design/prince-parody-gdd.md` = *what* the game is; `data/SCHEMA.md` (contract v2) = *how content is written*. When prose docs conflict with scripts/config, trust the executable source.

## Environment gotchas (read first)
- `godot` on PATH is still the old **3.1 snap** — do not use it. Real Godot 4 installs: `godot-4` (snap **4.7.2 mono**) and `~/.local/bin/godot-4.3` (**4.3**). Both have been run headlessly against this project successfully; runtime verification is now possible and expected.
- **Fixed:** `HexGrid`/`HexMath`/`HexTile` no longer use `class_name` — they are preload constants, because Godot 4.7 and 4.3 rewrite the global-class cache incompatibly. An editor scan is no longer required after version swaps; both engines now run clean back-to-back. Keep using preloads, not `class_name`, for shared game types.
- Godot 4.3's headless dummy renderer emits harmless `Parameter "m" is null` spam; 4.7 is clean. Judge by `SCRIPT ERROR`/`Parse Error`, not that spam.
- **Blender 5.3.0 is installed at `/snap/bin/blender`** and works headlessly (`/snap/bin/blender -b -P script.py`); it is also live via the MCP bridge. Drive the bridge with `tools.blender.*` inside `execute` (Code Mode): `get_addon_status`, `execute_blender_code`, `look`. Never say "Blender is not installed."
- `ffmpeg`/`ffprobe` live at `/home/linuxbrew/.linuxbrew/bin/`. The Vorbis encoder is `vorbis` (not `libvorbis`) and needs `-strict experimental -ac 2 -ar 22050`. Use it for audio synthesis/processing; no Python numpy/torch/soundfile is installed.
- `tools.blender.look` modes: `viewport`, `camera`, `angles`, `frames` — `object` is invalid.
- Pipeline scripts are runtime-verified inside live Blender, not just syntax-checked. `blender/pipeline/__pycache__/` is committed noise; safe to delete.

## Commands (from workspace root)
- `python3 tests/validate_content.py` — stdlib only, no pip/engine; exit 0 = PASS. Current: 9 files, 10,580 checks, 0 errors, 0 warnings.
- `python3 -m py_compile tests/validate_content.py blender/pipeline/export_gltf.py blender/pipeline/lod_generator.py`
- Blender headless args go **after** `--`: `blender -b <file.blend> -P blender/pipeline/<script>.py -- --dry-run`. Dry-run first.
- Codex/game: open `godot/` in Godot 4.2+, press F5. `run/main_scene` is now `scenes/map.tscn` (playable hex map); **Tab** opens the codex, Space stamps a pending attack, **2** swaps Hegemony/Cargo Cult, **C** files a facsimile of a selected enemy.
- Visual QA: `DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd` saves a real frame to Godot `user://` (snap: `~/snap/godot-4/40/.local/share/godot/app_userdata/Prince Parody - Phase 1 Codex/`). `capture_closeup.gd` zooms onto the starting cluster (units/buildings/wildlife); `capture_animation_showcase.gd` renders all six `building_visual.gd` states in one frame. `capture_cargo_playtest.gd` does the faction swap + facsimile; `capture_absurdity.gd` renders the Annex. Gates: `check_glb.gd`, `check_mimicry.gd`, `check_absurdity.gd`, `check_wildlife.gd`, `check_animation.gd` — all PASS. X11 grabbing is black on this Wayland session — render from Godot instead. IMPORTANT: a `SceneTree` QA script must return `false` from `_process()` until it is done — returning `true` ends the main loop after one frame.
- Engine verification (no GUI needed): `godot-4 --headless --path godot --editor --quit` then `godot-4 --headless --path godot --quit-after 120`; grep output for `SCRIPT ERROR|Parse Error|Failed to load`. Both currently clean on 4.7.2 and 4.3.

## Architecture
- Content lives at `<workspace>/data/`, **outside** `godot/`. `FactionDatabase._content_path()` globalizes `res://` and walks up one dir. Exported builds need data bundled + a path change — don't "fix" this by moving data into `godot/`.
- Autoloads: `FactionDatabase` (loads/validates JSON), `MetaProgress` (declared stub, unused). `scenes/main.tscn` still embeds `ui/codex.tscn` but is no longer the main scene — `scenes/map.tscn` is. `ui/codex.gd` wiring is untouched.
- Godot 4 fixes already applied — don't revert: `load_finished.emit()`, `JSON.parse_string`, `[lb]` BBCode escape (backslash is *not* an escape in RichTextLabel), theme item names `default_color` / `normal_font_size` / `font_hovered_color`, `_validate_effects()` accepting both map and array shapes.
- `effects` is polymorphic: buildings = array of prose strings; event choices = resource-keyed map. `godot/sim/effect_schema.gd` is the ONLY prose interpreter; `godot/sim/game_director.gd` is the glue that starts the 10 Hz `SimClock` and drives Economy/Combat from the map scene. `set_input_as_handled()` belongs to `Viewport`, not `Node`.
- Runtime art lives in `godot/render/glb_assets.gd`: kit GLBs are outside `res://` with no `.import` files, so load them with `GLTFDocument.append_from_file()` + `generate_scene()` (there is no `append_from_path`). Imported scenes contain `ImporterMeshInstance3D` nodes — **not** `MeshInstance3D` — so AABB code must go through `importer.mesh.get_mesh().get_aabb()`.

## Content authoring (contract v2)
- Exact counts per faction JSON: 5 traits, 10 buildings, 10 units, 2 heroes, 10 agenda cards, 20 events (exactly 3 choices each). References: eras=4, biomes=5, global_events=12.
- IDs: snake_case; unique within a section **and** across all sections including the faction id. Every entry needs non-empty `lore`; event `lore` sits beside `description`.
- Resource keys only: `paperwork`, `stamps`, `approvals`, `patience`, `xp`, `career_points`, `reality_integrity`. Tone ∈ {deadpan, slapstick, surreal}, ≥2 per faction. Layers (GDD §10): deadpan = text, slapstick = animation/behavior, surreal = world-state mutation.
- Faction JSON ids differ from Blender short tokens: `paperwork_hegemony`→`hegemony`, `cargo_cult_confederacy`→`cargo_cult`, `synergy_syndicate`→`synergy`, `aesthetic_imperium`→`aesthetic`, `revisionist_collective`→`revisionist` (`blender/pipeline/naming_conventions.md` §2).

## Blender pipeline
- Strict names: ASCII snake_case, lowercase, 2-digit variants, no `.001`. Patterns `HEX_<biome>_<variant>`, `BLD_<faction>_<building>`, `UNIT_…`, `HERO_…`, `PROP_…`, `ANIM_<unit>_<clip>`. Add new tokens to the naming table first.
- `export_group` custom property must equal the asset's base object name (drives GLB filename); untagged/hidden objects are skipped.
- LOD0 = unsuffixed object; generator appends `_LOD1` (50%) / `_LOD2` (25%). Never hand-name `_LOD0`; LOD copies inherit group + materials.
- 1 BU = 1 hex radius, Z-up, origin at base on Z=0, apply scale (1,1,1). No pre-rotation; exporter handles Y-up.
- `blender/pipeline/build_first_faction_kit.py::build_all()` builds the 33-mesh Hegemony kit live (5 tiles, 10 buildings, 10 units, 2 heroes, boss, 5 props + 12 sockets); re-runs clear only `PP_HEGEMONY_KIT`. Exports are in `blender/exports/gltf/kit/`. The LOD generator skips tiny meshes — pass `--min-polys` or decimation produces degenerate slabs.

## Status / stale docs
- No git repo here — no commits/PRs.
- All waves are delivered and the validator is green. `README.md`, `HANDOFF.md`, `CHANGELOG.md`, `data/SCHEMA.md` and `docs/plans/massive_expansion_plan.md` are current. Regenerate the music beds with `bash godot/tools/build_music.sh` (ffmpeg); source WAVs stay in `/tmp/opencode/pp_music` so they never enter the PCK.
- Live Blender currently has collection `PP_HEX_PROTOTYPE` (prototype hex tile + stamp props); default Cube/Light/Camera untouched.
