# Prince Parody — Phase 1 Art Asset Manifest

**Scope:** the first complete art kit that can dress a playable hex continent.
Godot consumes only the exported GLB files. Blender sources live in `sources/`;
generated exports live in `exports/gltf/`.

**Units:** all dimensions are in Blender units (BU). `1 BU = 1 Godot hex
radius`. Flat-top hex tiles have circumradius `1.0 BU`. Every origin is at the
object's base, feet on `Z = 0`. See `pipeline/naming_conventions.md` for names.

**Style bible (applies to every asset):** papercraft / claymation friendly —
chunky beveled forms, large flat facets, no tiny filigree. Palette is photocopy
cream, office grey, stamp red, ink blue, highlighter yellow and rubber-chicken
yellow. Weapons are office supplies (staplers, stamps, clipboards, fax rolls);
 damage reads as paper cuts and scattered forms, never gore. Slight asymmetry
and a 2–3° wobble make the bureaucracy feel handmade. Flat shading by default;
smooth only on cloth and rubber.

**Budget legend:** tris = triangles at LOD0. LOD1 ≈ 50%, LOD2 ≈ 25%. Priority
P0 blocks the first playable map/economy, P1 blocks combat/heroes, P2 is polish.

## Budget summary

| Group | Count | Tris each (LOD0) | Total LOD0 tris |
|---|---:|---:|---:|
| Hex tiles | 15 | ~500 | ~7,500 |
| Building shells | 10 | 800–1,600 | ~11,500 |
| Civilian rigs | 10 | ~2,000 | ~20,000 |
| Hero rigs | 2 | ~3,500 | ~7,000 |
| Props | 5 | 60–400 | ~1,100 |
| Boss | 1 | ~8,000 | ~8,000 |

---

## A. Hex tile kit — 15 tiles (5 biomes × 3 variants)

All: radius `1.0 BU`, cap thickness `0.2 BU`, origin at cap centre base.
Each variant changes surface scatter, not silhouette height. Include a flat
top cap and a shallow side skirt so stacked/cutaway layers still read.
Target ~500 tris each including topo details; bake nothing that can be geometry.
Priority **P0** — blocks Phase 2 (map & controls).

| Asset | Size (BU) | Tris | Notes |
|---|---|---:|---|
| `HEX_filing_wastes_01/02/03` | 2.0 × 1.73 × 0.2 | 480/520/500 | Loose paper drifts, fibre spools; v03 has an exposed fibre node |
| `HEX_ink_marshes_01/02/03` | 2.0 × 1.73 × 0.2 | 500/520/510 | Ink puddles (flat discs), blotchy stain decals via vertex colour; v03 has an ink pump stub |
| `HEX_rubber_jungle_01/02/03` | 2.0 × 1.73 × 0.25 | 520/500/540 | Chunky rubberStamp trees, resin bubbles; v03 clears a path |
| `HEX_meeting_marsh_01/02/03` | 2.0 × 1.73 × 0.2 | 510/490/530 | Overturned chairs, agenda-circle ring; v03 includes a tiny podium |
| `HEX_watercooler_oasis_01/02/03` | 2.0 × 1.73 × 0.25 | 500/480/520 | Cooler, paper cups, a palm made of filing folders; v03 neutral-camp clearing |

Underground layer variants (later phase, not Phase 1): `HEX_archives_*`,
`HEX_deep_filing_*` reuse these meshes with a darker palette.

## B. Building shells — 10 generic modular buildings

All fit a `1 hex` footprint (`<= 1.6 BU` across flats) except `ministry_seat`
(`2 hex`). Origin at the front-left base corner aligned to hex flat. Each shell
has: a solid base plate, 4 wall modules with a door gap, a detachable roof,
and named sockets `SOCKET_chute_in` / `SOCKET_chute_out` at `Z = 0.35 BU` for
`document_chute` connections. Target ~800–1,600 tris; keep roofs simple.
Priority **P0** for `paper_mill`, `registry`, `document_chute`; **P1** for the
rest — blocks Phase 3 (physical economy).

| Asset (`BLD_generic_<building>`) | Size W×D×H (BU) | Tris | Role / satire |
|---|---|---:|---|
| `paper_mill` | 1.4 × 1.4 × 1.1 | 1,300 | Pulps forms into fresh paper; rotating drum made of stacked sheets |
| `registry` | 1.4 × 1.4 × 1.3 | 1,400 | Paper + ink → Forms; inkpot on every desk |
| `stamp_mill` | 1.3 × 1.3 × 1.2 | 1,250 | Forms + resin → Stamps; giant rubber stamp as a piston |
| `committee` | 1.5 × 1.5 × 1.0 | 1,600 | Forms + Stamps → Approvals; round table with too many chairs |
| `document_chute` | 1.0 × 0.35 × 0.45 | 800 | Physical conduit laid between hexes; pneumatic tube + paper shuttle |
| `cubicle_farm` | 1.5 × 1.5 × 0.9 | 1,100 | Raises headcount; six tiny cubicles, one occupant-shaped hole each |
| `ministry_seat` | 3.0 × 2.6 × 1.8 | 1,500 | Victory objective; grand desk, sealed envelope on a pedestal |
| `archive_shaft` | 1.2 × 1.2 × 0.9 | 900 | Dig entrance to The Archives; stairwell of forms |
| `audit_office` | 1.3 × 1.3 × 1.1 | 1,100 | Unlocks advanced chain; magnifying glass and red-pen fence |
| `meeting_room` | 1.5 × 1.4 × 1.0 | 1,200 | Drains Patience; long table, projector showing the same slide |

`cubicle` as a standalone prop (section E) is the furniture module reused
inside `cubicle_farm` and `audit_office`.

## C. Civilian / civil-servant rigs — 10 rigs

All ~`1.8 BU` tall, ~`0.5 BU` shoulder width, **~2,000 tris**, **12-bone rig**
(`Root, Hips, Spine, Head, ArmUpper_L/R, ArmLower_L/R, LegUpper_L/R,
LegLower_L/R`). Weighted to lower limbs for hands/feet. Each rig gets one
material variant per faction (reuse topology, swap palette) and the fixed six
clips listed in section D. Priority **P0** for `clerk`, `filer`, `stamp_guard`;
**P1** for the rest — blocks Phase 4 (combat).

| Asset (`UNIT_generic_<unit>`) | Silhouette | Signature prop / gag |
|---|---|---|
| `clerk` | Slim, shirt + tie, rolled sleeves | Clipboard; trips over its own paperwork |
| `filer` | Hunched, stack of folders | Folder stack taller than head |
| `stamp_guard` | Square shoulders, helmet = inkwell | Stamp as a mallet |
| `usher` | Sash + numbered badge | Redirects crowds with a folded agenda |
| `auditor` | Monocle, red pen behind ear | Points with an accusing ruler |
| `courier` | Satchel, one leg mid-stride | Paper-plane projectiles |
| `fax_tech` | Toolbelt, fax-roll over shoulder | Fax roll as a shield |
| `intern` | Oversized tie, tiny shoulders | Coffee cup, permanently surprised |
| `foreman` | Broad, high-vis vest made of sticky notes | Clipboard with 47 checkboxes |
| `attendant` | Watercooler apron | Rubber chicken as a rubber chicken |

## D. Hero rigs — 2 rigs × 6 animation clips

Both ~`2.2 BU` tall, **~3,500 tris**, **18-bone rig** (12-bone civilian plus
`Neck`, `Chest`, `Hand_L/R`, `Foot_L/R`) with a `SOCKET_<prop>` on `Hand_R`.
Priority **P1**.

| Asset | Size (BU) | Tris | Design |
|---|---|---:|---|
| `HERO_hegemony_minister_of_meetings` | 0.6 × 0.5 × 2.2 | 3,500 | Crowd-control caster; folding-chair crown, gavel made of a staple remover, agenda-scroll cape |
| `HERO_hegemony_fax_knight` | 0.7 × 0.55 × 2.2 | 3,400 | Ranged burst; fax-machine shield, toner-cartridge lance, paper-beam muzzle |

**Clip set (both heroes, and every combat unit at reduced fidelity):**

| Action name | Frames | Description |
|---|---:|---|
| `ANIM_<hero>_idle` | 32 loop | Deadpan weight shift, tiny paper shuffle |
| `ANIM_<hero>_walk` | 16 loop | Exaggerated, 8-frame contact cycle |
| `ANIM_<hero>_attack` | 20 | Office-supply strike / paper burst |
| `ANIM_<hero>_death` | 28 | "Reassignment" — boneless collapse into a form pile |
| `ANIM_<hero>_slapstick_trip` | 24 | Slips on loose pages, windmills, lands seated |
| `ANIM_<hero>_celebrate` | 30 | Stiff shuffledance, one raised stamp |

No root motion; all clips start at frame 1 and get Fake User.

## E. Props — 5

Origin at base; all share the office palette. Priority **P0** for `clipboard`
and `stamp` (unit weapons), **P1** for the rest.

| Asset | Size W×D×H (BU) | Tris | Notes |
|---|---|---:|---|
| `PROP_clipboard` | 0.30 × 0.22 × 0.04 | 120 | Held in `Hand_R`; paper sheet + 27-B/6 form printed on top |
| `PROP_stamp` | 0.16 × 0.16 × 0.28 | 90 | Rubber stamp; APPROVED / REJECTED swappable head |
| `PROP_fax_machine` | 0.5 × 0.4 × 0.35 | 400 | Shield and turret; paper curling out of the slot |
| `PROP_cubicle` | 1.0 × 1.0 × 0.9 | 300 | Three fabric walls, desk, chair; reuse inside buildings |
| `PROP_rubber_chicken` | 0.22 × 0.12 × 0.35 | 60 | Item/hero toy; squeaky squash shape, no rig needed |

## F. Boss — The Great Filing Cabinet

`BOSS_great_filing_cabinet` — **~6 BU tall**, **~8,000 tris**, 24 bones
(drawer stack rig: `Root, Body, Drawer_01..06, Handle_01..06, Head_Lid,
Arm_L/R, StampArm, PaperFan_01..04`). Multiple drawers open as attack
telegraphs; a stamp swings from a ceiling-mounted arm. It speaks in stamps:
text comes out as paper sheets with ink blot glyphs. Priority **P2** — blocks
Phase 6 era gate. Arena footprint `2 hex`.

Clips: reuse `idle`, `walk`, `attack`, `death`, `slapstick_trip`, `celebrate`
with `ANIM_great_filing_cabinet_<clip>` names; add three phase-specific
one-shots later (`drawer_barrage`, `paper_storm`, `stamp_slam`).

---

## Build order

1. **Hex tile kit** (section A) — nothing else can be placed until tiles exist.
   Start with `HEX_filing_wastes_01` as the template, then 02/03, then biomes.
2. **`document_chute`, `paper_mill`, `registry`** — the minimum visible
   production chain; validate chute sockets meet on adjacent hexes.
3. **`clipboard`, `stamp`** — unit weapon placeholders; cheap to model, huge
   impact on reading the satire in first combat tests.
4. **`clerk`, `filer`, `stamp_guard`** rigs + `idle`, `walk`, `attack` clips —
   first mobile units; check the 12-bone rig deforms cleanly before rigging the rest.
5. **`stamp_mill`, `committee`, `cubicle_farm`** — completes the Paper → Forms
   → Stamps → Approvals chain and headcount supply.
6. **Both heroes** + all six clips each — validate slapstick animation reads at
   RTS camera distance before animating the remaining rigs.
7. **Remaining buildings** (`ministry_seat`, `archive_shaft`, `audit_office`,
   `meeting_room`) and **remaining 7 rigs**, with their full clip sets.
8. **Remaining props** (`fax_machine`, `cubicle`, `rubber_chicken`) — reuse the
   fax machine on `fax_tech` and `HERO_..._fax_knight`.
9. **Boss + arena** — last, because it gates the final era.
10. **LOD pass + export verification** — run `lod_generator.py` on every
    source file, then `export_gltf.py --dry-run`, then real export; confirm one
    GLB per `export_group` with `*_LOD1`/`*_LOD2` nodes present.

## Godot import notes

* Import every `.glb` under `blender/exports/gltf/` as a **Godot 4 scene**
  (default glTF import). Do not re-import Blender `.blend` files directly.
* GLB object names become node names; the `export_group` value becomes the
  filename. Keep names exactly as in `naming_conventions.md` so loaders can
  map `BLD_generic_paper_mill` → `BLD_generic_paper_mill.glb`.
* Animations arrive as `Animation` resources in the scene's `AnimationPlayer`,
  named after the Blender actions (`ANIM_clerk_idle`, etc.). Use `find_by_name`
  on the library or an `AnimationTree` state machine driven by these names.
* Scale must import as `1.0`; if a GLB appears 100× too small/large, an
  unapplied scale slipped through in Blender. Feet should sit on `Y = 0`.
* LOD nodes are exported as sibling meshes `NAME`, `NAME_LOD1`, `NAME_LOD2` in
  the same scene. Godot 4 has no automatic glTF LOD switching: hide all but
  the active level and swap by camera distance in the entity script.
* Do not export collision from Blender. Add `StaticBody3D`/simple convex shapes
  in Godot: one hex prism per tile, one cylinder/box per unit, one box per
  building. Keep collision separate from render meshes.
* Materials come from Principled BSDF via glTF. Use unlit-looking surfaces
  only where the papercraft style needs them; vertex colours survive export
  for ink stains and saturation/warping effects.
* Skip cameras and lights in the exporter (already disabled) — light the
  continent in Godot so day/night and surreal tinting work uniformly.
* Keep tris within the budgets above: the army target is ~80–140 units per
  side, so the generic civilian LOD1 (~1,000 tris) and LOD2 (~500 tris) are
  the levels actually rendered during battles.
