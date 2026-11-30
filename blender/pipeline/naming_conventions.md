# Prince Parody — Naming Conventions (strict)

These rules are binding for every `.blend` source, every glTF export and every
Godot import. Godot code and content JSON refer to assets **by these names**;
a mismatch silently breaks lookups. Names are ASCII, `snake_case`, lowercase,
with digits zero-padded to two places. No spaces, no punctuation, no accented
characters, no Blender `.001` duplication suffixes.

## 1. Object name grammar

| Kind | Pattern | Example |
|---|---|---|
| Hex tile | `HEX_<biome>_<variant>` | `HEX_filing_wastes_01` |
| Building shell | `BLD_<faction>_<building>` | `BLD_hegemony_paper_mill` |
| Unit rig | `UNIT_<faction>_<unit>` | `UNIT_hegemony_clerk` |
| Hero rig | `HERO_<faction>_<hero>` | `HERO_hegemony_fax_knight` |
| Prop | `PROP_<name>` | `PROP_rubber_chicken` |
| Boss *(extension)* | `BOSS_<name>` | `BOSS_great_filing_cabinet` |
| Faction rank ornament *(extension)* | `UPG_<token>_rank_<NN>` | `UPG_hegemony_rank_03` |
| Animation action | `ANIM_<unit>_<clip>` | `ANIM_clerk_slapstick_trip` |
| Material *(extension)* | `MAT_<surface>_<variant>` | `MAT_paper_cream` |

`<variant>` is `01`, `02` or `03`. `<faction>` is the short faction token from
the table below — **not** the full display name. Heroes and units use the same
unit token in their animation action names (no faction prefix on the clip side).

For a shared asset kit, `<faction>` may be `generic`; faction-specific
reskins keep the real faction token and reuse the same mesh topology.

## 2. Controlled tokens

**Biomes** (must match the ids in `data/reference/biomes.json` when authored):

| GDD name | Token |
|---|---|
| Filing Wastes | `filing_wastes` |
| Ink Marshes | `ink_marshes` |
| Rubber Jungle | `rubber_jungle` |
| Meeting Marsh | `meeting_marsh` |
| Watercooler Oasis | `watercooler_oasis` |

**Factions** (must match faction `id` in `data/factions/<id>.json`):

| Faction | Short token |
|---|---|
| Paperwork Hegemony | `hegemony` |
| Cargo Cult Confederacy | `cargo_cult` |
| Synergy Syndicate | `synergy` |
| Aesthetic Imperium | `aesthetic` |
| Revisionist Collective | `revisionist` |

**Building roles** (10 generic shells, shared across factions):
`paper_mill`, `registry`, `stamp_mill`, `committee`, `document_chute`,
`cubicle_farm`, `ministry_seat`, `archive_shaft`, `audit_office`, `meeting_room`.

**Unit roles** (10 generic rigs): `clerk`, `filer`, `stamp_guard`, `usher`,
`auditor`, `courier`, `fax_tech`, `intern`, `foreman`, `attendant`.

**Heroes** (Phase 1 pair): `minister_of_meetings`, `fax_knight`.

**Props**: `clipboard`, `stamp`, `fax_machine`, `cubicle`, `rubber_chicken`.

**Boss**: `great_filing_cabinet`, `replica_cabinet` (the Cargo Cult facsimile).

**Cargo Cult kit namespaces** (added so both kits coexist in one Blender scene
without `.001` suffixes): tile objects `HEX_cc_<biome>_01`, props
`PROP_cc_<clipboard|stamp|fax_machine|rubber_chicken|document_chute>_01`, and
socket empties `SOCKET_cc_<token>`. Buildings/units/heroes use the normal
`<faction>=cargo_cult` pattern. Script:
`blender/pipeline/build_cargo_cult_kit.py`; exports:
`blender/exports/gltf/cc_kit/`.

**Wildlife / season / element kit** (Massive Expansion): creatures
`WILD_<token>_01`, season emblems `SEASON_<token>_01`, element totems
`ELEM_<token>_01`. Tokens must match the ids in
`data/reference/wildlife.json`, `seasons.json` and `elements.json`. Script:
`blender/pipeline/build_wildlife_kit.py`; collection `PP_WILDLIFE_KIT`; exports:
`blender/exports/gltf/wildlife_kit/` (19 per-asset GLBs, one per object).
Blender 5.x uses `bpy.ops.mesh.primitive_uv_sphere_add`, **not**
`primitive_sphere_add`.

**Faction upgrade rank ornaments** (5 ranks × 5 factions): one GLB per
faction per rank, named `UPG_<token>_rank_<NN>` where `<NN>` is `01`..`05`
and `<token>` is one of the five faction tokens in the table above. The same
base object name is the `export_group` value (LOD0 unsuffixed). Each mesh is
authored in its own faction palette and stacked on top of the base `BLD_*`
mesh by the rank visual controller; it is a small ornament (base on `Z = 0`,
footprint inside 1 hex, height ~0.4–1.4 BU), not a whole building. Script:
`blender/pipeline/build_upgrade_ornaments.py`; collection
`PP_UPGRADE_ORNAMENTS_KIT`; exports:
`blender/exports/gltf/upgrade_kit/` (25 per-asset GLBs).

Signature silhouettes (faction → rank 01/02/03/04/05):

| Token | 01 | 02 | 03 | 04 | 05 |
|---|---|---|---|---|---|
| `hegemony` | stamp halo | red-tape ribbon | approval seal | filing crown | obelisk crown |
| `cargo_cult` | copy badge | invisible-document ring | blank ruling | facsimile crown | replica aura |
| `synergy` | one pod | three pods | matrix ring | fused corona | stakeholder constellation |
| `aesthetic` | approved swatch | gilded frame | palette halo | applause placard | gilded crown |
| `revisionist` | erratum slip | redaction band | amendment seal | revised halos | current-edition crown |

**Animation kit** (construction / upgrades / active machinery / loading):
construction scaffolds `CONSTRUCT_<role>_01`, snap-on upgrade tiers
`UPGRADE_<role>_<02|03>`, active-mine parts `MINE_base_01`, `GEAR_mine_01`,
`PRESS_mine_01`, `CONVEYOR_mine_01`, and loading emblems `LOAD_<token>_01`.
The mine's moving parts are deliberately separate exported objects; Godot
rotates/bobs nodes whose names start `GEAR_` / `PRESS_` / `CONVEYOR_`.
Script: `blender/pipeline/build_animation_kit.py`; collection `PP_ANIMATION_KIT`;
exports: `blender/exports/gltf/animation_kit/` (16 per-asset GLBs).

If a new token is needed, add it to this table first, then use it everywhere.

## 3. LOD naming

`lod_generator.py` treats the unsuffixed object as **LOD0** and appends:

```
NAME            -> NAME_LOD1   (50% tris)
NAME            -> NAME_LOD2   (25% tris)
```

* LOD copies keep the **same base name**, the same `export_group` value and
  the same materials as their source, so all three levels land in one GLB.
* Never hand-name a source `*_LOD0` — just leave it unsuffixed. The generator
  refuses to use any object ending in `_LOD0`, `_LOD1`, `_LOD2`, `_LOD3` as a
  source, which prevents recursive decimation.
* Never leave `.001` suffixes behind: use `Object > Data > Make Single User`
  and rename explicitly before export.

## 4. `export_group` custom property

`export_gltf.py` groups objects by the custom property `export_group`.

* The value **must equal the asset's base object name**, e.g.
  `export_group = "HEX_filing_wastes_01"`. The exporter derives the GLB
  filename from it: `HEX_filing_wastes_01.glb`.
* Set it on the source **and** let the LOD generator copy it to LOD1/LOD2.
* Armatures and their skinned meshes share a group value.
* Objects without the property are skipped; do not rely on the fallback export.

## 5. Scale, origin and axes

* **1 Blender unit (BU) = 1 Godot hex radius.** A flat-top hex tile has
  circumradius `1.0 BU`, so a tile spans `2 BU` corner-to-corner and
  `sqrt(3) BU` across flats. Tile cap thickness is `0.2 BU`.
* Buildings: footprint `1 hex` fits inside the tile's inscribed circle;
  `2 hex` shells are only used for `ministry_seat` and `great_filing_cabinet`
  arenas.
* Units: `~1.8 BU` tall; heroes `~2.2 BU`; boss `~6 BU`.
* **Origin at the object base**, centred on X/Y, sitting exactly on `Z = 0`
  (the tile top). Roof/hand attachment empties are children with their own
  origins. Never offset the origin to a mesh's centre of mass.
* Model in Blender **Z-up**. Do not pre-rotate anything. The glTF exporter's
  `export_yup=True` performs the Z-up → Y-up conversion; Godot receives
  standard Y-up scenes with feet on `Y = 0`.
* Apply scale (`Ctrl-A > Scale`) on every mesh before export. Export scale must
  be `(1, 1, 1)`.
* Bevels and paper/chunky facets are encouraged; keep facets large and flat for
  papercraft/claymation readability.

## 6. Rig and bone naming

12-bone civilian rig (exact bone names, one per side where marked):

```
Root, Hips, Spine, Chest, Neck, Head,
ArmUpper_L, ArmLower_L, Hand_L,
ArmUpper_R, ArmLower_R, Hand_R,
LegUpper_L, LegLower_L, Foot_L,
LegUpper_R, LegLower_R, Foot_R
```

That is 18 bones including the two legs; the **12-bone budget** for generic
civilians is `Root, Hips, Spine, Head, ArmUpper_L, ArmLower_L, ArmUpper_R,
ArmLower_R, LegUpper_L, LegLower_L, LegUpper_R, LegLower_R` (hands/feet are
weighted to the lower limb). Heroes may use the full 18 plus weapon sockets.

* Bone names are PascalCase (Blender convention) and never renamed after
  animation is authored.
* Weapon/prop sockets are empties named `SOCKET_<prop_token>`, e.g.
  `SOCKET_stamp`, parented to `Hand_R`.
* One Armature object per rig; mesh children named `<rig>_mesh` share the
  rig's `export_group`.

## 7. Animation action naming

Actions are named `ANIM_<unit>_<clip>`. The Phase 1 clip set is fixed:

| Clip token | Meaning |
|---|---|
| `idle` | Loop, deadpan breathing/shift |
| `walk` | Loop, 8–12 frame gait |
| `attack` | One-shot, office-supply strike |
| `death` | One-shot, "reassignment" collapse |
| `slapstick_trip` | One-shot, trips over own paperwork |
| `celebrate` | One-shot, tiny victory shuffledance |

Examples: `ANIM_clerk_idle`, `ANIM_fax_knight_attack`,
`ANIM_great_filing_cabinet_slapstick_trip`.

* Each action gets a single fake user (`Action > Fake User`) so it survives
  file save even when unassigned.
* No NLA strips: export plain actions. Frame ranges start at frame 1.
* Keep root motion out of the action; Godot drives translation.

## 8. Collections

 Collections mirror the export groups and are named `COL_<kind>_<token>`:
`COL_hex_filing_wastes`, `COL_bld_generic`, `COL_unit_generic`,
`COL_hero_hegemony`, `COL_prop_office`, `COL_boss`.

Collection mode in `export_gltf.py` can export these directly via
`--collections COL_hex_filing_wastes`, but the default workflow is
`export_group` tagging.
