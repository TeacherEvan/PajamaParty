# Plan: Cargo Cult Confederacy — from data to fully playable faction

Status: **PLAN ONLY**. Nothing below has been implemented. Source data is already authored in
`data/factions/cargo_cult_confederacy.json` (5 traits, 10 buildings, 10 units, 2 heroes,
10 agenda cards, 20 events) and passes contract v2. This plan turns that data into a
second faction that is actually playable in the real-time hex-map slice, using the same
architecture built for the Paperwork Hegemony.

## 1. Identity and comedy target

- **Name:** Cargo Cult Confederacy
- **Epithet:** The Perfectly Convincing Ministries
- **Motto:** *If it looks like a filing cabinet and smells like a filing cabinet, file it.*
- **Capital:** The Replica Secretariat (Replica)
- **Satire target:** cargo-cult ritual, corporate cosplay, ceremony without substance,
  and strategy-game "clone" mechanics. No real peoples, religions or ethnic groups.

**Fantasy:** win by *looking* like you already won. Every building and unit is a
working-but-hollow facsimile of someone else's real thing. The imitation is flawless;
the substance is missing. Enemies hesitate, pathfind badly, and target the wrong object.
The Confederacy does not out-produce you — it out-performs you.

**Beliefs** (already authored, to be surfaced in codex and event text):
- **The Clipboard** once held a form. The form departed; the Clipboard is held at exactly
  the correct angle in expectation of its return.
- The **Fax Oracle** speaks through paper jams; blank pages are the highest guidance.
- A deadline is a sacred object: place it on a desk, look at it, never touch it.
- Accuracy of imitation is a moral achievement, regardless of outcome.

## 2. Signature mechanic — MIMICRY (the facsimile engine)

Current data already implies the maths; make it explicit and deterministic in the sim.

**Core loop:** select a visible enemy building or unit → file a `FACSIMILE` order (the
Confederacy's equivalent of the Hegemony's Pending Review stamp) → after a short
*rehearsal delay*, spawn a replica owned by the player:

| Property | Rule | Authored source |
|---|---|---|
| Silhouette / role | identical to source | `high_fidelity` trait |
| Combat stats | **70%** of source stats (rounded down, min 1) | `high_fidelity` |
| Building output | **40%** of source `produces` | `empty_chutes` |
| Name tag | borrowed enemy name + ` (replica)` | lore |
| Upkeep | source upkeep, not discounted | flavour: conviction is expensive |
| Mimicry action | units cannot rout while miming | `sacred_procedure` |

**Counterplay / weaknesses (design must preserve these):**
- Replicas are *hollow*: 70% stats / 40% output, so a fair fight is lost. Victory comes
  from confusion, not stats.
- Replicas require **line of sight** and a **living or standing source**; you cannot copy
  what you cannot see. Copying a destroyed building yields a known-broken shell.
- **Rehearsal delay** of ~1.5 s (15 ticks at 10 Hz) gives the opponent a window to act.
- `fake_ministry` confuses enemy *targeting and capture logic* — implemented as a
  targeting-decoy flag read by combat, not as raw armour.
- Siege and airborne hard-counter most replicas (see unit counters in §5).
- Fax Oracle can issue a **blank ruling**: a card that does nothing but still costs a
  slot. Deterministic RNG, seeded per match.

**Data-driven rule:** all percentages, delays and radii live in the faction JSON or in
`EffectSchema` parsing — never scattered keyword matches in map/gameplay code.

## 3. Economy and production chain

Starting pool should mirror the Hegemony grant, then diverge through scavenging.

1. `discarded_form_scavenger` (**+5 paperwork/tick**, cost 20) is the real engine: it
   harvests forms other factions discarded. This is the faction's *only* honest income.
2. `replica_paper_mill` (**+2 paperwork/tick**) is ceremonial — visually perfect, 40%
   output via `empty_chutes` when marked as a replica.
3. `fake_registry` (**+3 paperwork**, 60p+5s) and `replica_stamp_mill` (**+1 stamp**)
   unlock stamp production.
4. `fax_oracle_tower` (**+3 approvals**) converts stamps into approvals with a chance of
   a blank ruling.
5. `replica_committee` (**+2 approvals**) and `fake_ministry` (footprint 3, no output,
   targeting decoy) are the mid/late game.
6. `chute_of_faith` moves invisible documents between replica buildings — reuse the
   existing `Economy.connect_chutes()` API.
7. `clipboard_shrine` raises mimicry fidelity of nearby units — the first real `area`
   effect that consumes the newly fixed radius-routing in `Economy`.
8. `airstrip_of_intent` (footprint 4) shortens the next agenda shipment delay.

**Economic identity:** excellent-looking budget, weak real production. Players must
scavenge and copy rather than out-build. Patience pressure should come from rehearsals
and blank rulings, not from Mandatory Meetings alone.

## 4. Culture, tone and text layers

Follow the three-layer tone contract (GDD §10):

- **Deadpan = text:** all lore, status lines and order confirmations use flat official
  language. e.g. `Copy filed. The original has been notified in triplicate.`
- **Slapstick = animation/behavior:** units hold poses, walk backwards from the Oracle,
  paint shadows under buildings, mime a catapult throw with no projectile.
- **Surreal = world-state mutation:** `fake_ministry` changes enemy targeting; blank
  rulings mutate the agenda hand; shadow painting changes apparent solidity; papery
  reality effects (as with the Hegemony's saturation) can be introduced at high
  mimicry density.

## 5. Military roster (authored, to be surfaced)

| Unit | Role | HP/ATK/DEF/MOVE | Counters | Countered by | Ability to implement |
|---|---|---|---|---|---|
| mime_clerk | infantry | 40/5/3/4 | recon | heavy, siege | Exact Replication — borrow nearest enemy infantry pose |
| replica_guard | infantry | 70/7/8/3 | infantry | siege, leader | Borrowed Posture — defense bonus while holding pose |
| empty_form_bearer | support | 50/2/4/4 | support | infantry, recon | Present Blank — confuse enemy target selection |
| fax_acolyte | support | 45/3/3/5 | support | infantry, airborne | Read the Jam — random buff or random confusion |
| clipboard_warden | heavy | 140/12/14/2 | infantry, support | siege, leader | Wrong Angle — absorb first hit aimed at a nearby replica |
| wooden_tank | heavy | 160/10/18/2 | infantry | siege, airborne | Front Profile — convincing from one side only |
| shadow_painter | recon | 35/3/2/6 | support | infantry, airborne | Paint Load-Bearing — apparent solidity / decoy |
| parachuting_ritualist | airborne | 40/6/3/6 | siege, support | infantry, recon | Perfect Landing — brief stun on witnesses |
| replica_catapult | siege | 90/22/6/1 | heavy, support | airborne, recon | Mimed Payload — invisible but real reduced damage |
| high_replica | leader | 180/16/16/3 | infantry, support | leader, siege | Be the Ministry — borrow enemy leader's title |

**Heroes:** The Fax Knight (slow transmission cavalry) and the Secretary of Simulacra
(perfect posture/signature mimicry). Both need mechanical passives, not just lore.

## 6. Upgrades, eras and agenda deck

- **Era gates** reuse `data/reference/eras.json`; rename the four eras thematically in a
  new reference set: *Observation → Rehearsal → Fidelity → Perfect Imitation*. Each era
  unlocks higher-fidelity copies and more elaborate decoys.
- **Agenda cards (10 authored):** Emergency Replica, Form That Was Lost, Fax From the
  Oracle, Mandatory Rehearsal, Ministry Cosplay Drill, Shadow Painting Detail, Double
  File, The Cargo Arrives, Instant Experience, Ritual Overtime. Each becomes a data-driven
  one-shot effect with a cost and a duration, parsed by `EffectSchema`.
- **20 events** already authored with 3 choices each; their resource-keyed choice effects
  work without new code. Surface the Fax Oracle blank-page ruling through
  `fax_divination` (periodic random card, small chance blank).
- **Upgrade path:** copy fidelity 70% → 85% → 100% is the faction's core progression;
  keep it as an authored trait/era multiplier, not a hard-coded constant.

## 7. Art requirements (Blender → GLB kit)

Existing kit covers only the Hegemony. Add `PP_CARGO_CULT_KIT` with strict naming
(`BLD_cargo_cult_<building>_01`, `UNIT_cargo_cult_<unit>_01`, `HERO_...`):

- 5 replica biome tiles (same 1 BU hex, Z-up, origin at base, apply scale).
- 10 buildings — the comedy is in the *details*: painted-on roller shadows, a clipboard
  at exactly the correct angle, an empty chute that still shakes, a wooden tank silhouette.
- 10 units + 2 heroes + a boss facsimile of the Great Filing Cabinet.
- Sockets for clipboard/fax/tank parts so poses can be swapped.
- Export via `blender/pipeline/export_gltf.py`, then LODs with `--min-polys`.

**Runtime art:** `godot/render/glb_assets.gd` already loads absolute-path GLBs via
`GLTFDocument.append_from_file()`; extend its faction token so the map can instance
Cargo Cult models. Remember `ImporterMeshInstance3D` + `get_mesh().get_aabb()`.

## 8. Implementation wave (only after this plan is approved)

Bounded workers with disjoint scopes; fresh verifiers; gates after each.

1. **Codex/UI worker** — `godot/ui/`, expose the Cargo Cult faction in the Tab codex;
   no gameplay changes.
2. **Sim worker** — `godot/sim/effect_schema.gd`, new `godot/sim/mimicry.gd`, `economy.gd`,
   `combat.gd`: facsimile queue, 70%/40% scaling, rehearsal delay, decoy targeting,
   clipboard_shrine area fidelity, fax oracle blank rulings.
3. **Map worker** — `godot/scenes/map.gd`, `godot/render/`: faction selection, mimicry
   order input (a key, e.g. `C`), replica spawn visuals, GLB swap for the new kit.
4. **Content worker** — `data/reference/` new era set; validate with
   `python3 tests/validate_content.py`.
5. **Art worker** — Blender MCP bridge, build and export the kit; verify with `look`.

**Gates (every worker):**
```bash
python3 tests/validate_content.py
godot-4 --headless --path godot --editor --quit
godot-4 --headless --path godot --quit-after 120
```
Judge on `SCRIPT ERROR|Parse Error|Failed to load`. Also capture a real frame with
`DISPLAY=:0 godot-4 --path godot --script res://tools/capture_screenshot.gd` and inspect it.

## 9. Acceptance criteria — "fully playable"

- Faction selectable from the map scene; all 10 buildings placeable and 10 units
  spawnable from authored data.
- MIMICRY works live: copy a visible enemy unit/building → rehearsal → replica with
  70% stats / 40% output and a borrowed name.
- `fake_ministry` demonstrably changes enemy targeting; `clipboard_shrine` demonstrably
  raises nearby fidelity.
- Fax Oracle can issue a blank ruling; agenda cards and all 20 events fire with
  resource effects.
- All 4 eras reachable through the authored gates.
- Kit GLBs instanced in game, not just exported.
- Content validator green; both Godot 4.7.2 and 4.3 headless gates clean; a real
  rendered frame inspected by eye.

## 10. Open decisions for you

1. **Mimicry input:** key `C` on a selected unit/building vs a right-click mode toggle?
2. **Faction switching:** selectable at map start, or a concentrated "second race" scene?
3. How aggressive should the surreal layer be — should high mimicry density start turning
   the world into replicas of itself?
