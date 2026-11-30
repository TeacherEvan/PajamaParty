# Prince Parody — Deep Building Upgrade System (contract v3)

**Status:** PLAN — implementation starts immediately after this document is written.
**Goal:** 5 distinct upgrades for every faction building (10 × 5 × 5 = **250 upgrades**),
each with a special ability, faction-specific capabilities, and a unique rank visual.
**Hard constraints:** real-time only; satire of bureaucracy/corporate culture/game tropes
only; no real peoples, religions or ethnic groups; every claim proven by a gate or a
Godot-rendered frame.

---

## 1. Findings from the investigation

| Area | What exists | Gap |
|---|---|---|
| `data/factions/*.json` | 10 buildings/faction with `cost`, `produces`, prose `effects`, `tone`, `lore` | No upgrade data at all |
| `data/SCHEMA.md` | contract v2, exact counts, global id uniqueness | No upgrade section or rules |
| `tests/validate_content.py` | stdlib validator, ~10.6k checks | No upgrade checks; global-id rule would reject sloppy upgrade ids |
| `godot/sim/effect_schema.gd` | sole prose interpreter; flags, deltas, decay, conversion, buffs, drains, win conditions | No upgrade/typed-ability normalisation |
| `godot/sim/economy.gd` | placement, tick deltas, saturation, units, deterministic LCG | No level, no upgrade API, no ability dispatch, no upgrade signal |
| `godot/sim/game_director.gd` | pass-through facade for economy/combat/world | No upgrade forwarding |
| `godot/entities/building_visual.gd` | 6 states incl. `upgraded_02`/`_03`, shared `UPGRADE_<role>_02/03.glb` | Only used by a QA showcase; **not** used by the live map; ranks 4–6 absent; art is not faction-specific |
| `godot/scenes/map.gd` | `_make_building()` instances one BLD GLB; tile raycast exposes `hex_coord`; keys 2/C/X/Z/Space/Tab | No building selection, no upgrade input, no visual controller |
| `godot/ui/hud.gd` | `set_status`, `push_toast`, live ledger | No building-inspector panel |
| Blender kits | 50 unique faction BLD GLBs already exist (distinct builders/palettes per faction); 16 shared animation GLBs | No per-faction rank ornaments; ranks beyond 3 have no art |
| `tests/final_gates.sh` | content, 2 engines, 9 runtime gates, 7 frames, 5 faction frames, export boot | No upgrade gate or upgrade frames |

**Conclusion:** the base buildings are already faction-unique. The missing depth is
(a) authored upgrades, (b) real sim hooks, (c) 5 visible ranks per faction,
(d) a player action to trigger them, and (e) proof.

---

## 2. Contract v3 — additive, no v2 breakage

`schema_version` stays `2` (v2 fields remain valid). Each building **gains** an
`upgrades` array of exactly **5** objects:

```json
{
  "id": "<building_id>_upgrade_01",     // snake_case, globally unique in faction
  "name": "Retroactive Stamp Halo",
  "level": 1,                            // 1..5, strictly sequential
  "cost": { "paperwork": 60, "career_points": 4 },
  "ability": {
    "kind": "aura_buff",                 // closed enum, table below
    "name": "Approval Echo",             // unique, flavourful ability name
    "description": "Friendly units within 2 hexes gain +1 attack.",
    "params": { "stat": "attack", "amount": 1, "radius": 2 }
  },
  "effects": ["+2 paperwork/tick"],      // prose -> EffectSchema (unchanged rule)
  "tone": "deadpan",
  "lore": "The halo is only visible to units that have been approved."
}
```

### 2.1 Closed ability-kind enum (runtime dispatch)

| kind | params | deterministic runtime effect (economy.gd) |
|---|---|---|
| `output` | `resource`, `percent` | multiply this building's typed `produces[resource]` by `1 + percent/100` |
| `aura_buff` | `stat`, `amount`, `radius` | persistent buff to tracked friendly units in radius; visible in `get_tracked_units().stats` |
| `aura_debuff` | `stat`, `amount`, `radius` | stored enemy verdict; exposed via `get_enemy_debuffs()` |
| `shield` | `amount`, `radius` | add shield pool to tracked friendly units in radius |
| `vision` | `radius` | add a reveal radius; exposed via `get_vision_sources()` |
| `heal` | `amount`, `radius` | regenerate tracked friendly unit hp each tick |
| `xp_boost` | `percent`, `radius` | multiply xp delta for units in radius |
| `saturation_relief` | `amount` | subtract from global saturation each tick |
| `discount` | `percent` | reduce the paperwork cost of all later upgrades |
| `decoy_field` | `radius` | mark tracked units in radius as decoys for mimicry targeting |
| `immunity` | — | this building ignores Mandatory Meeting lock |
| `automation` | `resource`, `amount`, `ticks` | periodic production burst every N ticks |
| `ward` | `amount` | reality_integrity regen per tick |
| `morale` | `amount` | patience regen per tick |

No other kind is legal. Validator enforces the enum and per-kind required params.
Every ability also has a unique `name` + `description` so the 250 upgrades read as
distinct features even when they share a mechanic family.

### 2.2 Faction identity (content direction)

- **Paperwork Hegemony** — red tape, pending review, stamps, retroactive validity.
  Leans on `output`, `immunity`, `discount`, `saturation_relief`, `aura_debuff`.
- **Cargo Cult Confederacy** — convincing facsimiles, invisible documents, blank rulings.
  Leans on `decoy_field`, `vision`, `automation`, `aura_buff`, `output`.
- **Synergy Syndicate** — fusion, consensus, stakeholder matrices.
  Leans on `aura_buff`, `shield`, `heal`, `xp_boost`, `vision`.
- **Aesthetic Imperium** — style ratings, approved colours, public apology.
  Leans on `aura_buff`, `aura_debuff`, `morale`, `output`, `vision`.
- **Revisionist Collective** — amendments, errata, retcons, reality cost.
  Leans on `heal`, `ward`, `discount`, `saturation_relief`, `automation`.

Each faction's **capability** differs: the same building role (e.g. `stamp_mill`-like
production) gets a different ability family per dossier, so swapping factions changes
what upgrading *does*, not just its name.

### 2.3 Validator rules (new)

Per faction: 10 buildings × 5 upgrades = 50 upgrade entries.
Per upgrade: required keys; `level` 1..5; levels exactly `{1,2,3,4,5}` per building;
id matches `<building_id>_upgrade_0N`; global id uniqueness; non-empty `name`,
`ability.name`, `ability.description`, `lore`; `tone` legal; `cost` uses only the
seven resource keys and has at least one positive amount; `effects` is a list of
non-empty strings; `ability.kind` in the enum; all required params present with
legal types/ranges; monotonic total cost across levels (level N+1 costs more than N).

---

## 3. Runtime design

### 3.1 `economy.gd` (new API, all deterministic)

```
signal building_upgraded(hex: Vector2i, upgrade: Dictionary, level: int)

get_building_upgrades(building_id) -> Array[Dictionary]
get_next_upgrade(hex)               -> Dictionary   // empty when maxed
get_upgrade_level(hex)              -> int          // 0 = base, 5 = maxed
can_upgrade(hex, upgrade_id)        -> bool         // sequence + cost + affordability
upgrade_building(hex, upgrade_id)   -> bool         // spend, apply, emit
get_enemy_debuffs()                 -> Array[Dictionary]
get_vision_sources()                -> Array[Dictionary]
```

- `place_building()` records `level: 0`, `upgrades: []`, cached parsed effects.
- `on_tick()` merges parsed `effects` of **applied upgrades** into the same delta
  pipeline (typed `produces` first, then prose, decay, area, conversions), then
  runs `_apply_ability()` dispatch for each applied upgrade. Cached parse results
  avoid re-parsing ~250 upgrade strings per tick.
- `upgrade_building()` uses the existing `spend()` (no new resource plumbing) and
  the shared LCG for any chance-based verdict. `game_director.gd` forwards the API
  and re-emits `building_upgraded`; `map.gd` connects it for HUD + visual update.

### 3.2 `effect_schema.gd`

Add an `upgrade` normalisation path: typed `ability` objects pass through unchanged,
prose `effects` still go through the sole `parse()` interpreter. Add pass-through of
`abilities`/`ability` keys in `_blank()`, `_merge()` and `_parse_dictionary()` so a
normalised upgrade dict survives a round trip (the same discipline used for mimicry
and agenda hooks). No new prose keyword matching is added elsewhere.

### 3.3 Player interaction

- LMB on a building's hex selects it (tile raycast already yields `hex_coord`;
  buildings get a `building_node` meta on the root, mirroring `unit_node`).
- **U** buys the next sequential upgrade for the selected building.
- HUD inspector shows name, level `n/5`, next upgrade name/cost/ability/description.
- Toasts on success/failure; `game_director`'s `building_upgraded` drives the live
  visual rank change immediately (no tick delay for presentation).

---

## 4. Visual & art design (5 ranks × 5 factions)

Base buildings already use faction tokens, but the user has explicitly asked for
**artistic, culture-fitting Blender looks per faction building**. The art worker
therefore owns two things: (1) enrich/re-sculpt the 10 BLD GLBs of each faction so
each dossier reads as a distinct visual culture (silhouette, materials, motifs,
detail density), and (2) the rank ornament kit below. Add a **faction upgrade ornament kit**:

- New Blender script `blender/pipeline/build_upgrade_ornaments.py` generates
  **25 GLBs**: `UPG_<token>_rank_01.glb` … `_rank_05.glb` for tokens
  `hegemony`, `cargo_cult`, `synergy`, `aesthetic`, `revisionist`.
- Each rank is a distinct silhouette, escalating in height/detail:
  - hegemony: stamp halo → red-tape ribbon → approval seal → filing crown → obelisk crown
  - cargo_cult: convincing copy badge → invisible-document ring → blank ruling → facsimile crown → replica aura
  - synergy: one pod → three pods → matrix ring → fused corona → stakeholder constellation
  - aesthetic: approved swatch → gilded frame → palette halo → applause placard → gilded crown
  - revisionist: erratum slip → redaction band → amendment seal → revised halo → current-edition crown
- Strict naming rules extended in `naming_conventions.md`; `export_group` = base name;
  LOD0 unsuffixed; 1 BU = 1 hex radius; base on Z=0; apply scale.
- `glb_assets.gd` registers token `upgrade` → `blender/exports/gltf/upgrade_kit`
  (+ bundled dir for exports).
- `building_visual.gd` gains `set_upgrade_level(0..5)`: stacks the faction BLD GLB
  (live map) plus the rank ornament, tints it with a faction palette, adds a
  `RANK n/5` badge, and keeps existing blueprint/constructing/stalled states intact
  for the QA showcase. Ranks 4/5 are added to `VALID_STATES` equivalent via a
  dedicated level setter — no breaking of the six-state showcase.
- Live `map.gd:_make_building()` attaches the visual controller and stores the
  hex + root in a lookup so selection/upgrade can update rank in place.

**Why 25 meshes, not 250:** the 50 faction base GLBs already carry the per-building
silhouette; combining one of 5 faction rank ornaments with the base yields 250
visually distinct final buildings while keeping Blender generation and export
proof tractable.

---

## 5. Proof gates (no claim without evidence)

1. **Content validator** extended: v3 upgrade checks; target ~13k checks, 0 errors.
2. **`godot/tools/check_upgrades.gd`** headless gate prints `CHECK_UPGRADES: PASS`:
   - all 5 factions × 10 buildings × 5 upgrades parsed with legal kinds/params;
   - economy places a building, rejects an out-of-sequence upgrade, accepts levels 1→5,
     spends resources, emits 5 signals, reports level 5;
   - at least one ability of each of the 14 kinds changes the exposed sim state
     (resource delta, unit buff/shield/heal, debuff, vision, decoy, saturation, etc.);
   - no `SCRIPT ERROR` / `Parse Error`.
3. **`godot/tools/capture_upgrade_showcase.gd`** renders one PNG per faction
   (`upgrade_<id>.png`, 5 frames): the same building at levels 0..5 with rank
   ornaments and ability-name labels. Plus a live-play frame
   (`upgrade_live.png`) after pressing the upgrade path through `game_director`.
4. **`tests/final_gates.sh`** adds `check_upgrades`, 6 new frames + file assertions,
   and the new GLB presence in `tests/check_export.sh` + `sync_bundle.sh`.
5. Editor scan + 120-tick run on **both** Godot 4.7.2 and 4.3 must stay clean.
6. Only after seeing `FINAL GATES: PASS` do the docs get updated.

---

## 6. Work breakdown — disjoint ownership, verified before merge

| Worker | Owns (exclusive) | Verification I run on its output |
|---|---|---|
| A–E (faction content) | `data/factions/<one>.json` only | validator on all files; spot-check 250 ids, kinds, lore tone, costs |
| F (schema/validator) | `data/SCHEMA.md`, `tests/validate_content.py` | validator green; deliberate bad-fixture rejection test |
| G (sim) | `godot/sim/economy.gd`, `godot/sim/effect_schema.gd`, `godot/sim/game_director.gd` | headless probe exercising all 14 kinds; engine scans clean |
| H (presentation) | `godot/entities/building_visual.gd`, `godot/scenes/map.gd`, `godot/ui/hud.gd` | rendered frames + no `SCRIPT ERROR`; existing 7 frames unchanged |
| I (art) | `blender/pipeline/build_upgrade_ornaments.py`, `blender/pipeline/naming_conventions.md`, GLB exports, `godot/tools/sync_bundle.sh` | headless Blender dry-run + real export; 25 GLBs; `check_glb`/`check_export` |
| J (gates/docs) | `godot/tools/check_upgrades.gd`, `godot/tools/capture_upgrade_showcase.gd`, `tests/final_gates.sh`, `tests/check_export.sh`, README/HANDOFF/CHANGELOG | run the full sweep myself |

Shared interfaces are frozen by this document (contract shape, ability enum, API
names, `U` key, ornament filename pattern). Workers must not edit files they do not
own. I integrate, reconcile and verify every result before accepting it.

---

## 7. Risks / mitigations

- **Vote-based "no further upgrades" effects** already parse to `upgrades_locked`.
  Keep them on *agenda cards* only; never author that phrase on an upgrade, or the
  validator's prose check will flag a self-contradiction.
- **Cost inflation over 5 levels:** capped by using small per-level increases and
  the `discount` ability; the playtest grant already gives 40 career_points.
- **`class_name` cache issue:** do not introduce one. All new scripts use `preload`.
- **HUD overlay add_child:** continue using `call_deferred` for runtime overlays.
- **Headless spam:** judge gates by `SCRIPT ERROR|Parse Error|Failed to load`, not
  Godot 4.3's harmless `Parameter "m" is null` or 4.7's exit-time RID leaks.
