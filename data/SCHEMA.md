# Prince Parody — Content Schema v2

All content is JSON. Every faction file lives at `data/factions/<id>.json`.
Shared data lives at `data/reference/*.json`. Godot reads these at runtime.

## Faction object (required keys)

```json
{
  "schema_version": 2,
  "id": "snake_case_id",
  "name": "Display Name",
  "epithet": "Short grand title",
  "motto": "One absurd line",
  "capital": "Place name (joke ok)",
  "signature_mechanic": "One-line RTS mechanic that makes this faction unique",
  "sigils": ["emoji or short tokens for UI"],
  "tone_tags": ["deadpan", "slapstick", "surreal"],
  "lore": {
    "origin": "2-4 sentences",
    "deity_or_principle": "2-4 sentences",
    "military_doctrine": "2-4 sentences",
    "economy": "2-4 sentences",
    "relationship_to_time": "2-4 sentences",
    "signature_absurdity": "1-3 sentences"
  },
  "resources": { "paperwork": "description" },
  "traits": [ { "id": "", "name": "", "effect": "", "tone": "deadpan|slapstick|surreal", "lore": "" } ],
  "buildings": [ {
    "id": "", "name": "", "tier": 1,
    "cost": { "paperwork": 0 },
    "produces": { "paperwork": 0 },
    "effects": ["string"],
    "hex_footprint": 1,
    "blueprint_hint": "how it connects in the production chain",
    "animation_hooks": ["slapstick tag"],
    "tone": "deadpan|slapstick|surreal",
    "lore": ""
  } ],
  "units": [ {
    "id": "", "name": "", "role": "infantry|support|heavy|recon|airborne|siege|leader",
    "cost": { "paperwork": 0 },
    "stats": { "hp": 0, "attack": 0, "defense": 0, "move": 0, "upkeep": 0, "headcount": 1 },
    "ability": { "name": "", "description": "" },
    "counters": ["unit_role"],
    "countered_by": ["unit_role"],
    "animation_hooks": ["slapstick tag"],
    "tone": "deadpan|slapstick|surreal",
    "lore": ""
  } ],
  "heroes": [ {
    "id": "", "name": "", "title": "",
    "branches": [ { "name": "", "abilities": [ { "name": "", "description": "" } ] } ],
    "items": [ { "name": "", "description": "" } ],
    "death_flavor": "",
    "tone": "deadpan|slapstick|surreal",
    "lore": ""
  } ],
  "agenda_cards": [ {
    "id": "", "name": "", "tier": 1,
    "shipment_delay_seconds": 20,
    "effect": "",
    "tone": "deadpan|slapstick|surreal",
    "lore": ""
  } ],
  "events": [ {
    "id": "", "title": "", "description": "",
    "weight": 1,
    "trigger": "any_time|era_advance|combat_won|creep_cleared|boss_defeated|patience_zero|saturation_high",
    "tone": "deadpan|slapstick|surreal",
    "lore": "",
    "choices": [ { "text": "", "effects": { "paperwork": 0 }, "outcome": "" } ]
  } ]
}
```

## Rules

- `effects` and `cost`/`produces` keys must be one of: `paperwork`, `stamps`, `approvals`, `patience`, `xp`, `career_points`, `reality_integrity`.
- Each faction must have **10 buildings, 10 units, 2 heroes, 10 agenda cards, 20 events, 5 traits**.
- Every entry needs unique `id` within the faction and non-empty `lore`.
- Events must have 3 choices each.
- Tone must be a mix across the faction (not a single value everywhere).
- No real peoples, religions, or ethnic groups. All factions are original fictional bureaucracies.

## Contract v3 — building upgrades (additive, `schema_version` stays 2)

Contract v3 is **additive**. `schema_version` remains `2`; every v2 field above is
still valid and unchanged. Each building gains one new key, `upgrades`: an array
of **exactly 5** upgrade objects (5 factions × 10 buildings × 5 upgrades =
250 authored upgrades). No new top-level section is introduced.

```json
{
  "id": "<building_id>_upgrade_01",
  "name": "Retroactive Stamp Halo",
  "level": 1,
  "cost": { "paperwork": 60, "career_points": 4 },
  "ability": {
    "kind": "aura_buff",
    "name": "Approval Echo",
    "description": "Friendly units within 2 hexes gain +1 attack.",
    "params": { "stat": "attack", "amount": 1, "radius": 2 }
  },
  "effects": ["+2 paperwork/tick"],
  "tone": "deadpan",
  "lore": "The halo is only visible to units that have been approved."
}
```

### Upgrade field rules

- **Required keys** (all eight): `id`, `name`, `level`, `cost`, `ability`,
  `effects`, `tone`, `lore`.
- `id`: snake_case (`ID_RE`) and **globally unique across the whole faction**
  (shared namespace with every v2 id, including the building id and ids in
  other sections). Its exact form is `<building_id>_upgrade_0N`, where `N` is
  the `level` written as a single digit 1–5 — e.g. a building `stamp_mill`
  owns ids `stamp_mill_upgrade_01` … `stamp_mill_upgrade_05`.
- `level`: an integer 1–5. A building's five upgrades must cover the set
  `{1, 2, 3, 4, 5}` exactly (one of each); levels are sequential and cannot
  skip or repeat. Array order is not itself the contract — the set of levels
  is.
- `name`, `lore`: non-empty strings. Upgrade prose still obeys the "no real
  peoples, religions or ethnic groups" rule and satirises only bureaucracy,
  corporate culture and game tropes.
- `cost`: a resource-keyed object using **only** the seven allowed resource
  keys from v2. Every amount must be a positive number **>= 1**. Costs are
  **strictly monotonic by level**: the summed total of level N+1 must be
  greater than the total of level N (for N = 1..4).
- `effects`: a list of non-empty prose strings, interpreted by
  `godot/sim/effect_schema.gd` exactly as v2 building `effects` are (no new
  prose keywords). Upgrades must **not** contain the phrases `no further
  upgrades` or `no further amendments` — those vote verdicts mean
  `upgrades_locked` and belong on agenda cards only; an upgrade that locks
  upgrades would contradict itself.
- `tone`: one of `deadpan`, `slapstick`, `surreal`. Upgrade tones are folded
  into the faction-wide tone mix (which must contain at least two values).

### Ability object

`ability` is an object with exactly these four keys: `kind`, `name`,
`description`, `params`. `name` and `description` must be non-empty strings
and should read as distinct features; `kind` is a **closed enum** of 14
values, and `params` must contain **exactly** the keys listed for that kind
(no missing keys, no extra keys).

| `kind` | required `params` keys | value rules |
|---|---|---|
| `output` | `resource`, `percent` | resource ∈ seven keys; percent 1–100 |
| `aura_buff` | `stat`, `amount`, `radius` | stat ∈ {attack, defense, hp, move}; amount numeric; radius 1–4 |
| `aura_debuff` | `stat`, `amount`, `radius` | stat ∈ {attack, defense, hp, move}; amount numeric; radius 1–4 |
| `shield` | `amount`, `radius` | amount numeric; radius 1–4 |
| `vision` | `radius` | radius 1–4 |
| `heal` | `amount`, `radius` | amount numeric; radius 1–4 |
| `xp_boost` | `percent`, `radius` | percent 1–100; radius 1–4 |
| `saturation_relief` | `amount` | amount numeric |
| `discount` | `percent` | percent 1–100 |
| `decoy_field` | `radius` | radius 1–4 |
| `immunity` | *(none — `params` must be `{}`)* | ignores the Mandatory Meeting lock |
| `automation` | `resource`, `amount`, `ticks` | resource ∈ seven keys; amount numeric; ticks >= 1 |
| `ward` | `amount` | amount numeric |
| `morale` | `amount` | amount numeric |

No other `kind` is legal. `stat` is limited to `attack`, `defense`, `hp`,
`move`; `radius` is an integer 1–4; `percent` is a number 1–100; `ticks` is a
number >= 1; every `amount` is numeric; `resource` is one of the seven
allowed resource keys. These rules are enforced by `tests/validate_content.py`
(`validate_upgrades` / `validate_ability`) alongside all v2 checks.

## Contract v4 — unit-role upgrades (additive, `schema_version` 3)

Contract v4 is **additive**. Nothing in the v2 or v3 wording above changes:
faction files still use `schema_version: 2`, and building upgrades remain
faction-owned. Only the new files below use `schema_version: 3`.

There is a new directory `data/unit_roles/` with exactly **10** files, one per
role: `workers.json`, `civilians.json`, `miners.json`, `foragers.json`,
`priests.json`, `soldiers.json`, `mercenaries.json`, `vehicles.json`,
`aircraft.json`, `boats.json`. Together they own 10 × 5 = **50** upgrades.

```json
{
  "schema_version": 3,
  "id": "unit_role_workers",
  "role": "workers",
  "name": "Clerk Processors",
  "archetype": "Worker",
  "research": {
    "sources": [
      { "title": "...", "url": "https://...", "finding": "..." }
    ],
    "popular_features": ["gather resources", "construct buildings", "repair"]
  },
  "upgrades": [ /* exactly 5, levels 1..5 */ ]
}
```

### Unit-role field rules

- Top level has exactly `schema_version`, `id`, `role`, `name`, `archetype`,
  `research`, `upgrades`. `id` is `unit_role_<role>` and `role` equals the file
  name stem. `name` and `archetype` are non-empty strings.
- `research` has exactly `sources` and `popular_features`. `sources` is a
  non-empty array of `{title, url, finding}` objects (URL is http/https);
  `popular_features` has at least 3 non-empty, unique strings.
- Each role has exactly 5 upgrades whose `level` values are the set `{1,2,3,4,5}`.
- Upgrade object keys are `id`, `level`, `name`, `ability`, `cost`, `tone`,
  `lore`; the optional `effects` prose array may be present (and then must be
  non-empty strings without the v3 banned verdict phrases). No other key is
  allowed.
- `id` is `unitrole_<role>_upgrade_0N` (`N` = level), snake_case and globally
  unique across **all** sections — faction id, traits, buildings, units,
  heroes, cards, events, v3 building upgrades, other roles and the role ids
  themselves.
- `name` and `lore` are non-empty and unique across all role files. All prose
  still obeys the fictional-bureaucracies rule: no real peoples, religions or
  ethnic groups.
- `cost` uses only the seven allowed resource keys, every amount is >= 1, and
  the summed total rises strictly with level.
- `tone` is one of `deadpan`, `slapstick`, `surreal`, with at least two values
  per role.

### Unit ability object

`ability` has exactly `kind`, `name`, `description`, `params`; `name` and
`description` are non-empty. `kind` is a **closed enum of 10** values and
`params` must contain exactly the keys listed below. The rightmost column is
the documented field the runtime applies to the tracked unit record, which the
headless gate `godot/tools/check_unit_upgrades.gd` asserts through the real
`UnitUpgradeSystem` API.

| `kind` | exact `params` keys | value rules | runtime effect on the unit |
|---|---|---|---|
| `stat_boost` | `stat`, `amount` | stat ∈ {hp, attack, defense, move}; amount > 0 | `buffs[stat] += amount` (hp also raises `max_hp`) |
| `gather_boost` | `resource`, `percent` | resource ∈ seven keys; percent > 0 | `gather_multipliers[resource] *= 1 + percent/100` |
| `build_speed` | `percent` | percent > 0 | `build_speed_percent += percent` |
| `repair` | `amount` | amount > 0 | `repair_rate += amount` |
| `heal` | `amount`, `radius` | amount > 0; radius >= 0 | `heal_rate += amount`; own hp clamped to `max_hp` |
| `vision` | `radius` | radius >= 0 | `vision_radius = max(existing, radius)` |
| `transport` | `capacity` | capacity > 0 | `transport_capacity += capacity` |
| `upkeep_relief` | `amount` | amount > 0 | `stats.upkeep = max(0, upkeep - amount)` |
| `morale` | `amount` | amount > 0 | `morale += amount` |
| `ability_unlock` | `name` | non-empty string | `unlocked_abilities.append(name)` |

No other kind or param key is legal. These rules are enforced by
`tests/validate_content.py` (contract v4 additions) and by the headless
`CHECK_UNIT_UPGRADES` gate. The ten files are bundled into
`godot/data/unit_roles/` by `godot/tools/sync_bundle.sh` and asserted present
in the exported PCK by `tests/check_export.sh`.

## Shared reference files

- `data/reference/eras.json` — 4 eras: Internship, Middle Management, Bureaucratic Maturity, Eternal Review.
- `data/reference/biomes.json` — Filing Wastes, Ink Marshes, Rubber Jungle, Meeting Marsh, Watercooler Oasis.
- `data/reference/global_events.json` — neutral events usable by any faction.
- `data/reference/generic_buildings.json` — 10 faction-neutral building shells that share these ids with the Blender tokens in `blender/pipeline/naming_conventions.md` §2: `paper_mill`, `document_chute`, `registry`, `stamp_mill`, `committee`, `cubicle_farm`, `ministry_seat`, `archive_shaft`, `audit_office`, `meeting_room`. They form the physical production chain described in the GDD §5 (fibre → paper → forms → stamps → approvals).
- `data/reference/underground.json` — 6 entries for the Terraria layer: 2 diggable strata (`the_archives` at depth 1, `deep_filing` at depth 2) plus 4 embedded resource node types (`paper_fibre_seam`, `ink_vein`, `stamp_resin_pocket`, `forgotten_cache`). Each carries `depth`, `era_required`, `dig_seconds` (10 Hz tick cadence), a seven-key resource `yield`, `unlocks` and `lore`. Digging a surface hex opens the layer below it, and each stratum is gated by era index.

Each reference file is an object with `schema_version: 2`, an `id`, a `name`, a `description`, and an `entries` array of rich objects with unique snake_case `id`s. Entries that carry a `lore` field must have it be a non-empty string.

Generic building entries use the same field vocabulary as faction buildings, minus faction-specific `effects`: `id`, `name`, `description`, `tier` (1–3), `hex_footprint` (1, except `ministry_seat` at 2), `cost` and `produces` (resource maps using the seven allowed resource keys), `blueprint_hint`, `animation_hooks` (array of strings), `tone`, and `lore`. `cost` is the one-time build price; `produces` is the ongoing output of the shell, described in `blueprint_hint`.
