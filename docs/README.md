# Prince Parody — documentation

Prince Parody is a **funny real-time parody strategy game** built with
**Godot 4** (code) and **Blender** (art). It satirises bureaucracy, procedure,
corporate culture and grand-strategy tropes. **No real peoples, religions or
ethnic groups are depicted** — every faction is an original fictional
bureaucracy.

The core pitch: *build a factory that fights*. Players dig a hex continent,
lay physical paperwork production chains, raise clerk armies, progress through
four eras and fight in real time. There are no turns.

## Key documents

| Document | Purpose |
|---|---|
| [`design/prince-parody-gdd.md`](design/prince-parody-gdd.md) | Game Design Document — mechanics, systems, roadmap and open decisions. The source of truth for *what* the game is. |
| [`../data/SCHEMA.md`](../data/SCHEMA.md) | Content contract **v2** — the exact JSON shape and validation rules for all content files. The source of truth for *how content is written*. |
| [`../tests/README.md`](../tests/README.md) | How to run the headless content validator and what it guarantees. |

## Content folders

| Folder | Contents |
|---|---|
| [`../data/factions/`](../data/factions/) | One JSON file per faction: lore, 5 traits, 10 buildings, 10 units, 2 heroes, 10 agenda cards, 20 events. All 5 core factions authored: `paperwork_hegemony`, `cargo_cult_confederacy`, `synergy_syndicate`, `aesthetic_imperium`, `revisionist_collective`. |
| [`../data/reference/`](../data/reference/) | Shared data: `eras.json` (4 entries), `biomes.json` (5 entries), `global_events.json` (12 entries), `generic_buildings.json` (10 shared building shells), `absurdity_annex.json` (12 escalation-grade events). |

All content is data-driven: designers author JSON without changing game code.
Godot loads these files at runtime; the headless validator checks them before
the engine ever sees them.

## Validating content

From the workspace root:

```bash
python3 tests/validate_content.py
```

See [`../tests/README.md`](../tests/README.md) for the full guarantee list and
a CI suggestion.

Current result: **10 files, 10,638 checks, 0 errors, 0 warnings** — PASS.

## Delivered state (as of 2026-11-29)

All planned content and the playable slice are implemented and verified:

| Milestone | Scope | Status |
|---|---|---|
| **Phase 1 — Data + Codex** | 5 factions, 4 reference files, contract v2, headless validator, browsable in-game codex | ✅ Delivered |
| **Phase 2 — Playable hex-map slice** | 127-hex map (radius 6), RTS camera, 10 Hz SimClock, Economy/Combat, stamping mechanic, 33-mesh Hegemony GLB kit, runtime gates clean on Godot 4.7.2 & 4.3 | ✅ Delivered |
| **Wave 2 — Cargo Cult Confederacy playable** | Runtime faction swap (key `2`), facsimile filing (key `C`), Mimicry simulation (15-tick rehearsal, stat/output copies, decoys, shrine, Fax Oracle), 33-mesh Cargo Cult GLB kit, visual QA tooling | ✅ Delivered |
| **Absurdity Annex** | 12 escalation-grade satire events merged into codex draw, QA gates `check_absurdity.gd` / `capture_absurdity.gd` | ✅ Delivered |
| **Massive Expansion** | **817-hex continent** (radius 16), full authored roster spawned (10 units + 10 buildings per faction + 2 hostile structures + 15 wildlife), living world (4 seasons, 12 techs, 12 missions, 5 elements), in-game dashboard & loading screen, construction/upgrade/active-mine visuals (6 states, procedural animation), **107 GLBs total**, all five runtime QA gates PASS | ✅ Delivered |

### Current features in the playable build

- **Map**: One continuous 817-hex continent across 5 biomes; no map switching.
- **Simulation**: Deterministic 10 Hz `SimClock` driving Economy (production, costs, patience → Mandatory Meeting, saturation → reality integrity) and Combat (counters, deferral, stamping).
- **Factions**: Both Hegemony and Cargo Cult spawn their complete JSON rosters. Toggle with `2`; file facsimiles of selected enemies with `C`.
- **Art**: 107 GLB assets (tiles, buildings, units, heroes, props, wildlife, seasons, elements) with LODs; `building_visual.gd` renders 6 states (construction, upgrade tiers, active mine, stall) with procedural gear/conveyor animation.
- **Dashboard**: Live ledger showing season, technologies, missions, wildlife, elements, and resources; cycling loading screen.
- **Content**: Contract v2 validated; 5 factions × (5 traits, 10 buildings, 10 units, 2 heroes, 10 agenda, 20 events) + 5 reference files + Absurdity Annex.
- **Engine verification**: Clean editor scan + 120-tick run on **Godot 4.7.2 (snap)** and **Godot 4.3 (local)**; zero `SCRIPT ERROR` / `Parse Error`.

## Remaining work (from `../HANDOFF.md`)

- Era gates and agenda-card activation
- Clickable replica interaction (Mimicry decoys)
- Fuller enemy AI (beyond the Rival Ministry)
- Digging / terraforming mechanics
- Bundling `data/` + GLB kits for exported builds

See [`../CHANGELOG.md`](../CHANGELOG.md) for recorded history,
[`../HANDOFF.md`](../HANDOFF.md) for the current verified state and next-work
queue, and [`../LICENSE-NOTES.md`](../LICENSE-NOTES.md) for content and tooling
licence notes.