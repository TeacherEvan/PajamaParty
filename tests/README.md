# Content validation

`validate_content.py` is the headless, standard-library-only checker for Prince
Parody's JSON content contract (v2, defined in [`data/SCHEMA.md`](../data/SCHEMA.md)).
It needs no Godot installation and no `pip install`.

## Run it

From the **workspace root**:

```bash
python3 tests/validate_content.py
```

Optional syntax check:

```bash
python3 -m py_compile tests/validate_content.py
```

Exit code `0` means PASS; any non-zero exit means FAIL. The report lists every
file, a per-file error list, and totals for files, checks, errors and warnings.
Missing directories, missing files, unreadable files and malformed JSON are
reported as clear errors rather than crashing the script.

## What it discovers

- All `data/factions/*.json`
- All `data/reference/*.json`

It additionally reports each expected-but-absent Phase 1 file:

- Factions: `paperwork_hegemony`, `cargo_cult_confederacy`, `synergy_syndicate`,
  `aesthetic_imperium`, `revisionist_collective`
- References: `eras`, `biomes`, `global_events`, `generic_buildings`

Unexpected extra JSON files in those folders are still validated (reference
files without a declared expected count get structural checks only, plus a
warning).

## What it guarantees

For every **faction** file:

- `schema_version` is the integer `2`, and all required top-level keys exist.
- Faction `id` is snake_case; `name`, `epithet`, `motto`, `capital` and
  `signature_mechanic` are non-empty strings.
- `lore` has all six subkeys (`origin`, `deity_or_principle`,
  `military_doctrine`, `economy`, `relationship_to_time`,
  `signature_absurdity`) and each is non-empty.
- `sigils` is a non-empty list of strings; `tone_tags` contains only valid
  tones and covers **at least two** of `deadpan`, `slapstick`, `surreal`.
- `resources` keys come from the allowed resource set.
- Exact section counts: **5 traits, 10 buildings, 10 units, 2 heroes,
  10 agenda cards, 20 events**.
- Every entry has its required keys, a valid snake_case `id`, and non-empty
  `name`/`title` and `lore`/`description` (as appropriate).
- IDs are unique within each section **and** across all sections (including
  the faction's own id).
- Every `tone` is one of `deadpan`, `slapstick`, `surreal`, and the faction
  uses at least two tones across its entries (no single-mode factions).
- All `cost`, `produces`, `resources`, choice `effects` (and any dictionary
  form of `effects`) use only: `paperwork`, `stamps`, `approvals`, `patience`,
  `xp`, `career_points`, `reality_integrity`; amounts are numbers.
- Units have all six `stats` keys (`hp`, `attack`, `defense`, `move`, `upkeep`,
  `headcount`) with numeric values, a valid `role`, and a named/described
  `ability`.
- Buildings have `cost`, `produces`, `effects`, `hex_footprint`,
  `blueprint_hint` and `animation_hooks`; heroes have branches with abilities
  and items; agenda cards have tier/delay/effect.
- Events have a valid `trigger` from the allowed set and **exactly 3 choices**,
  each with non-empty `text`, `outcome` and a resource-keyed `effects` object.

For every **reference** file:

- Required top-level keys `id`, `name`, `entries` exist and are well-typed.
- Exact entry counts: `eras.json` → 4, `biomes.json` → 5,
  `global_events.json` → 12, `generic_buildings.json` → 10.
- Each entry is an object with a unique snake_case `id` and non-empty `name`;
  sparse entries (fewer than 3 keys) produce a non-fatal warning.
- Any reference entry that has a `lore` field must give it a non-empty string
  (files that omit `lore`, such as `global_events.json`, are unaffected).

## What it does *not* guarantee

The validator checks structure and contract compliance, not quality. It cannot
judge whether the satire is funny, whether lore sentences read well, or whether
content depicts real peoples, religions or ethnic groups — that remains a
human editorial review (see [`LICENSE-NOTES.md`](../LICENSE-NOTES.md) and the
"no real peoples" rule in the GDD).

## CI suggestion

Run both commands on every push and pull request. For example, in a GitHub
Actions workflow:

```yaml
name: content-validation
on: [push, pull_request]
jobs:
  validate:
    runs-on: ubuntu-latest
    steps:
      - uses: actions/checkout@v4
      - uses: actions/setup-python@v5
        with:
          python-version: '3.11'
      - name: Syntax check
        run: python3 -m py_compile tests/validate_content.py
      - name: Validate content contract v2
        run: python3 tests/validate_content.py
```

Because expected-but-missing Phase 1 files are errors, CI will go green only
once all five faction files and all four reference files exist and pass. If
you want CI to validate only files that are present while content is being
authored, temporarily run the validator from a branch where those files are
staged, or change the "expected missing" checks to warnings in a local copy —
do not weaken the committed contract.
