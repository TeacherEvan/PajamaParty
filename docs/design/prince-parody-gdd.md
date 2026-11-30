# Prince Parody — Game Design Document (Draft 0)

**Status:** Design proposal for approval. **No implementation has been done for this design.**
**Engine:** Godot 4.x (target) · **Art:** Blender → GLTF
**Core directive:** Real-time only. No turn-based mechanics anywhere.

---

## 1. The pitch

> **Build a factory that fights.**
>
> You are a department head on a hex continent. You dig into it, lay down a physical paperwork production line, raise an army of clerks, and advance your bureaucracy through four eras — all in real time. Your economy is a machine you can walk through. Your army is an extension of your filing system. Your hero is a middle manager with a stapler.

**One-line fusion:** *Warcraft 3* hero progression + *Age of Empires III* age/card progression + *StarCraft* asymmetric real-time armies + *Factorio* physical production chains + *Terraria* diggable, explorable, boss-gated world — all on a **hex continent**.

**Satire target:** Bureaucracy, procedure, corporate culture, and grand-strategy game tropes. Factions are original fictional entities. No real peoples are depicted.

---

## 2. What we take from each game (and why)

| Source game | mechanic we keep | what it contributes |
|---|---|---|
| **Warcraft 3** | Hero units with XP, levels, ability trees, 6-item inventory; day/night; neutral creep camps; upkeep; asymmetric races; punchy unit feedback | Personality and comeback potential. A single hero can turn a fight. |
| **Age of Empires III** | Era advancement; a shipment "Home City" deck; trade routes & native posts; treasure boxes; explorer unit | Meta-progression and strategic pacing. You get stronger between *and* during matches. |
| **StarCraft** | Radically asymmetric economies; headcount supply; control groups; hard counters; build-order depth; fog of war; fast, responsive combat | Skill ceiling and clarity. Two players, same map, completely different games. |
| **Factorio** | Physical production chains on tiles; logistics you place; throughput bottlenecks; blueprints; research; pollution | An economy you can *see* and optimize, not just a number in a UI. |
| **Terraria** | Diggable/destructible terrain; underground layers; biomes; bosses gating progression; deep loot; free building; secrets | Exploration, discovery, and a reason to touch every hex. |

**The synthesis rule:** every source mechanic must earn its place by feeding the central loop. If a mechanic doesn't connect exploration → production → army → era → domination, it gets cut.

---

## 3. Core loop (real time, continuous)

```mermaid
flowchart LR
    A[Explore & dig hexes] --> B[Find resources, caches, creeps]
    B --> C[Build physical production chain]
    C --> D[Paper → Forms → Stamps → Approvals]
    D --> E[Feed army upkeep & hero items]
    E --> F[Fight creeps & rival departments]
    F --> G[Gain XP, cards, era progress]
    G --> H[Advance era → unlock new chain & units]
    H --> A
    F --> I[Control Ministry Seats]
    I --> J[Victory]
```

- There are **no turns**. Time flows continuously; production ticks per second; combat is direct-controlled.
- Pausing is allowed (single-player) for orders only — a classic RTS pause, not a turn structure.

---

## 4. The map: a hex continent

- **Grid:** axial hexes (q, r), radius ~5–6 → roughly 90–130 surface hexes.
- **Layers:** surface + two subterranean levels — **The Archives** and **The Deep Filing**. Digging a surface hex opens the layer below (Terraria).
- **Biomes:**
  - *Filing Wastes* — paper fibre nodes
  - *Ink Marshes* — ink extraction
  - *Rubber Jungle* — stamp resin
  - *Meeting Marsh* — generates Approval passively but drains Patience
  - *Watercooler Oasis* — restores Patience, neutral ground
- **Special hexes:** Ministry Seats (win objective), neutral creep camps, treasure caches, ancient vaults, unstable "surreal zones" (see tone system).
- **Fog of war:** explored vs visible (WC3/SC). Undeground fog is separate.
- **Destructible terrain:** buildings and walls can be dug through to make shortcuts; combat can collapse tunnels.

---

## 5. Economy: physical paperwork production (Factorio layer)

Resources are **not** abstract numbers that appear at a base. They move through buildings you place and connect.

**Chain:**
```
Fibre node → Paper Mill → [Paper]
[Paper] + Ink → Registry → [Forms]
[Forms] + Resin → Stamp Mill → [Stamps]
[Forms] + [Stamps] → Committee → [Approvals]
```

- Buildings connect to neighbours via **Document Chutes** the player lays between adjacent hexes. Throughput is finite; a bottleneck starves your army.
- **Blueprints:** save and stamp a whole connected layout onto another area (Factorio).
- **Patience** is a global morale pool. Committees and meetings consume it. At zero, a *Mandatory Meeting* event locks a random building for 30 seconds.
- **Pollution equivalent:** *Bureaucratic Saturation* — dense production makes hexes mutate into surreal states, increasing absurd-event frequency (ties economy to tone).

---

## 6. Heroes (Warcraft 3 layer)

One **Department Head** hero per faction, chosen before match.

- XP from neutral creeps andObjectives; level cap 10.
- Three ability branches, 6 inventory slots, item drops from creeps and caches.
- Example items: *Stapler of Speed*, *Rubber Chicken of Delegation*, *Form 27-B/6 (immortal until filed)*.
- Hero death = "reassignment" — respawns at your Ministry after a timer.
- **Day/night** changes certain abilities (night shift = +production, -visibility).

Candidate hero archetypes: *Chief Audit Officer* (economic drain), *Minister of Meetings* (crowd control), *Fax Knight* (ranged burst), *Undersecretary of Eternal Deferral* (tank).

---

## 7. Armies (StarCraft layer)

- **Headcount** supply cap, raised by Cubicle Farms (housing).
- Control groups, unit abilities, hard counters, upkeep paid from Approvals.
- Target scale: ~80–140 units per side on a late-game map. Responsive, not sluggish.
- Each faction has a **distinct economy twist**, not just different stats:

| Core faction | Signature mechanic |
|---|---|
| **Paperwork Hegemony** | Paper economy; mass Clerks; Stamps convert to sudden bursts of authority |
| **Cargo Cult Confederacy** | Can copy enemy buildings/units at reduced efficiency — mimicry as strategy |
| **Synergy Syndicate** | Units merge into composite "cross-functional" forms with new abilities |
| **Aesthetic Imperium** | Style meter from attractive layouts; high style = combat buffs, ugly buildings take damage |
| **Revisionist Collective** | Rewrite recent history to retroactively change bonuses and undo losses |

After launch, **branch factions** derive from these cores (e.g., *The Fax Cult* from Hegemony, *The Intern Legion* from Syndicate).

---

## 8. Era progression + Agenda Deck (Age of Empires III layer)

**Four eras:**
1. **Internship** — basic paper, Clerks, no hero
2. **Middle Management** — Committees, hero unlocked, Stamps
3. **Bureaucratic Maturity** — Audits, Regulations, advanced units, digging into Archives
4. **Eternal Review** — Fax Knights, global decrees, Deep Filing access

Advancing requires a specific building + resource threshold, and triggers an **Agenda Card draw**: pick 1 of 5.

**Agenda Deck** is persistent between matches:
- Earn *Career Points* from matches; add/upgrade cards.
- Build a 20-card deck; in-match cards are "shipped" with a delivery delay.
- Example cards: *Emergency Meeting*, *Retroactive Audit*, *Budget Cut*, *Promotion*, *Mandatory Overtime*, *Form 0 (win condition)*.

This gives the AoE3 "Home City" meta-layer without breaking real-time play.

---

## 9. Exploration & bosses (Terraria layer)

- Dig into Archives and Deep Filing for rare ink/resin, ancient forms, and boss arenas.
- **Bosses gate eras:** e.g. *The Great Filing Cabinet* must be defeated before entering Eternal Review. Multi-phase, arena mechanics, loot that changes your production chain.
- Biomes grant environmental rules (Meeting Marsh drains Patience; Watercooler Oasis heals it).
- Secrets: hidden " Tuesday" hex, a room where all forms are valid, etc.

---

## 10. Tone system: deadpan + slapstick + surreal

Every event and unit carries tone tags. The three modes operate simultaneously at different layers:

| Mode | Where it lives | Example |
|---|---|---|
| **Deadpan** | UI text, tooltips, event descriptions, voice lines | "This action requires Form 27-B/6, available in triplicate." |
| **Slapstick** | Animation, audio, unit behaviour | Clerk Militia trips over its own paperwork; Stamp Golem squashes allies; Meeting Minotaur traps units in a circle. |
| **Surreal** | World-state mutation | Tuesday is suspended; terrain turns into forms; the Great Filing Cabinet speaks in stamps. |

**Reality Integrity meter:** high Bureaucratic Saturation lowers it. Low integrity increases surreal event frequency and visually warps the map. This makes the absurdity *emerge from play*, not just from text.

---

## 11. Victory conditions

1. **Procedural Dominance** — destroy all rival Ministries.
2. **Seat Control** — hold 3 Ministry Seats for 10 continuous minutes.
3. **The Final Audit** — research victory via the deepest tech.
4. **Form 0** — file a successful authorization of your own existence against all rivals (absurd alternate win).

---

## 12. Technical architecture (Godot 4.x)

- **Autoloads:** `FactionDatabase`, `EventDirector`, `MetaProgress`, `AudioDirector`, `SaveGame`.
- **Hex grid:** axial-coordinate `HexGrid` with A*/flow-field pathfinding on a 3D scene; hex columns with destructible layers.
- **Simulation:** fixed-tick deterministic core (supports future replay/multiplayer), separated from rendering.
- **Entities:** `Building`, `Unit`, `Hero`, `Projectile`, `ResourceNode` as scenes with data-driven stats from JSON.
- **UI:** Codex, HUD, Agenda Deck builder, Blueprint library, Minimap.
- **Data:** all content in JSON — factions, buildings, units, heroes, cards, events, eras, biomes. Designers author without code changes.
- **Blender pipeline:** modular hex tile kit, building kits, rigged humanoid civilians and heroes, slapstick animation library; GLTF export with strict naming/LOD conventions; Godot imports as reusable scenes.

### Proposed folder structure
```
prince_parody/
├── data/                     # JSON: factions, buildings, units, heroes, cards, events, eras, biomes
├── godot/
│   ├── autoload/
│   ├── sim/                  # hex grid, pathfinding, economy, combat, era logic
│   ├── entities/
│   ├── ui/                   # codex, HUD, deck builder
│   ├── render/               # hex meshes, terrain, lighting, surreal effects
│   └── scenes/
├── blender/                  # .blend sources, export scripts
└── docs/
```

---

## 13. Phased roadmap

Each phase becomes its own detailed implementation plan **after you approve this design**.

| Phase | Deliverable | Contains |
|---|---|---|
| **0 — Design lock** | This document, approved | No code |
| **1 — Data + Codex** *(your chosen first playable)* | Browseable in-game codex | JSON schemas, all 5 core factions' lore/buildings/units/heroes/cards/events/eras, codex UI, no simulation |
| **2 — Map & controls** | RTS camera on hex continent | hex grid, fog, selection, movement, pathfinding, minimap |
| **3 — Physical economy** | Working factory | production chain, chutes, blueprints, Patience, saturation |
| **4 — Heroes & combat** | Fighting | hero progression, creeps, unit combat, day/night, items |
| **5 — Eras & deck** | Progression loop | 4 eras, Agenda Deck, meta-progression, victory conditions |
| **6 — Digging & bosses** | Terraria layer | underground layers, biomes, bosses, surreal reality events |
| **7 — AI & polish** | Playable match | AI opponents, audio, slapstick animation pass, balance |

---

## 14. Decisions I still need from you

1. **2.5D or full 3D?** I recommend full 3D with hex columns since you're making Blender assets — but it changes the whole rendering plan.
2. **Faction count in Phase 1 data:** all 5 cores up front, or 1 fully authored + 4 outlined?
3. **Multiplayer:** design for it now (deterministic sim) or single-player first?
4. **Army scale target:** ~80 units or ~140? Affects pathfinding and performance budget.
5. **Art style direction:** low-poly cartoon, papercraft, or claymation aesthetic?
6. **Do you want the earlier draft files** (`godot/data/factions/paperwork_hegemony.json` and the Godot 3 code I wrote before you stopped me) kept as reference, rewritten for this design, or removed?

---

## 15. Status of pre-existing files

Before you told me to stop, I created a Godot 3.1-era faction JSON, three GDScript files, a scene, a validator, and a README. They are **not part of this design**. I have not touched them since your instruction. I will not modify or delete them until you decide (see decision 6).
