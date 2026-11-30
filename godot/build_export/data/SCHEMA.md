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

## Shared reference files

- `data/reference/eras.json` — 4 eras: Internship, Middle Management, Bureaucratic Maturity, Eternal Review.
- `data/reference/biomes.json` — Filing Wastes, Ink Marshes, Rubber Jungle, Meeting Marsh, Watercooler Oasis.
- `data/reference/global_events.json` — neutral events usable by any faction.
- `data/reference/generic_buildings.json` — 10 faction-neutral building shells that share these ids with the Blender tokens in `blender/pipeline/naming_conventions.md` §2: `paper_mill`, `document_chute`, `registry`, `stamp_mill`, `committee`, `cubicle_farm`, `ministry_seat`, `archive_shaft`, `audit_office`, `meeting_room`. They form the physical production chain described in the GDD §5 (fibre → paper → forms → stamps → approvals).
- `data/reference/underground.json` — 6 entries for the Terraria layer: 2 diggable strata (`the_archives` at depth 1, `deep_filing` at depth 2) plus 4 embedded resource node types (`paper_fibre_seam`, `ink_vein`, `stamp_resin_pocket`, `forgotten_cache`). Each carries `depth`, `era_required`, `dig_seconds` (10 Hz tick cadence), a seven-key resource `yield`, `unlocks` and `lore`. Digging a surface hex opens the layer below it, and each stratum is gated by era index.

Each reference file is an object with `schema_version: 2`, an `id`, a `name`, a `description`, and an `entries` array of rich objects with unique snake_case `id`s. Entries that carry a `lore` field must have it be a non-empty string.

Generic building entries use the same field vocabulary as faction buildings, minus faction-specific `effects`: `id`, `name`, `description`, `tier` (1–3), `hex_footprint` (1, except `ministry_seat` at 2), `cost` and `produces` (resource maps using the seven allowed resource keys), `blueprint_hint`, `animation_hooks` (array of strings), `tone`, and `lore`. `cost` is the one-time build price; `produces` is the ongoing output of the shell, described in `blueprint_hint`.
