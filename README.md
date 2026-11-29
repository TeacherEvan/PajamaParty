# Pajama Party

*A cozy, real-time strategy game about building a dream-base before the sun comes up.*

**Status:** design / pre-prototype. This repository is the single source of truth for the game's scope, systems and production principles. The images below are **concept screenshots** illustrating the intended art direction, not captures of a shipped build.

---

## Table of contents

- [What is Pajama Party?](#what-is-pajama-party)
- [Screenshots](#screenshots)
- [Factions](#factions)
- [Buildings](#buildings)
- [Tech trees](#tech-trees)
- [Resource collection](#resource-collection)
- [Multiplayer](#multiplayer)
- [Playing against AI (no LLM)](#playing-against-ai-no-llm)
- [Engineering best practices](#engineering-best-practices)
- [Roadmap](#roadmap)
- [Contributing](#contributing)
- [License](#license)

---

## What is Pajama Party?

Pajama Party is a **real-time** strategy game set on one continuous dream island. You never take turns: workers mine, farms grow, envoys negotiate and armies move at the same time on every client. Matches run from dusk to dawn on an in-game clock; the player who holds the most *Comfort* when sunrise arrives wins.

The tone is soft and funny rather than violent. Units are original, fictional dream-creatures in pajamas. Rivalry is expressed through quilt walls, pillow barricades, schemes and extremely polite declarations of bedtime.

Design pillars:

1. **Always real-time.** No turn button, no paused planning phase. Pause is a single-player convenience only.
2. **One map.** A single, large, persistent dream continent — no level select, no map switching.
3. **Five ways to win resources.** Mining, farming, foraging, fishing and diplomacy all matter.
4. **Fair, legible competition.** Multiplayer is deterministic; AI opponents are classic game AI, never a language model.

---

## Screenshots

| | |
|---|---|
| ![ dream-base overview ](docs/screenshots/01-base-overview.png) | ![ resource gathering ](docs/screenshots/02-resource-gathering.png) |
| *A fortified dream-base at midnight — quilt walls, lanterns and pillow towers.* | *Mining, farming, foraging and fishing happening simultaneously.* |

| | |
|---|---|
| ![ tech tree ](docs/screenshots/03-tech-tree.png) | ![ multiplayer match ](docs/screenshots/04-multiplayer-ai.png) |
| *Three branching tech trees: Hearth, Craft and Lore.* | *Two-player match with teams, banners and a live minimap.* |

> These images are concept art used to communicate the target look and UI layout. They are intentionally text-free so the art direction does not depend on placeholder copy.

---

## Factions

Each faction has a distinct economy trick, a signature building and a signature unit. All five are original fictional groups — no real peoples, religions, nationalities or ethnic groups are represented or parodied.

| Faction | Identity | Playstyle | Signature building | Signature unit |
|---|---|---|---|---|
| **Blanket Bastion** | Quilts as fortification | Turtle, absorb damage, outlast the night | Great Quilt Keep — regenerates nearby walls | Quilt Guard — heavy, slow, shield-bearing |
| **Pillowfort Republic** | Bouncy, improvised defenses | Mobility, raids, terrain hopping | Bouncer Tower — launches defenders over walls | Bounce Scout — fast, ignores rough terrain |
| **Sock Drawer Syndicate** | Lost socks as currency | Economy, trade, scavenging | Sock Loom — turns found socks into cloth | Sock Runner — large carrying capacity |
| **Lantern Wardens** | Light as knowledge | Vision, fog control, diplomacy | Beacon Spire — permanent revealed area | Lantern Bearer — reveals hidden paths |
| **Dreamdeep Guild** | The earth below the bed | Mining, tunnels, underground expansion | Dreamstone Drill — reaches deep veins | Delver — digs tunnels and ambushes |

Faction asymmetry is deliberately **small and readable**: every faction can gather every resource, but each gets one economic bonus, one unique building and one unique unit. Balance changes are data changes, not code changes.

---

## Buildings

Buildings are placed on a hex grid and upgrade in place. Cost is paid in the resource pool at placement time; no building consumes a turn.

| Category | Building | Function |
|---|---|---|
| Economy | Dreamwell | Produces Water daily; unlocks higher-tier economy |
| Economy | Moonbean Farm | Grows Moonbeans over real time; can be rotated for yield |
| Economy | Sock Loom | Converts found socks into Cloth (Syndicate bonus) |
| Economy | Fishing Dock | Assigns fishers to adjacent water hexes |
| Economy | Ore Drill | Extracts Dreamstone from a mined hex (Guild bonus) |
| Economy | Pantry | Stores surplus and slows spoilage |
| Economy | Night Market | Enables player-to-player and AI trade |
| Military | Sleep Camp | Trains workers and basic defenders |
| Military | Quilt Wall | Cheap, high-HP barrier; repairs over time |
| Military | Bouncer Tower | Ranged defence; launches defenders (Republic bonus) |
| Military | Beacon Spire | Reveals fog permanently (Wardens bonus) |
| Military | Guard Barracks | Trains advanced combat units |
| Support | Embassy | Opens diplomacy: pacts, tribute, peace, trade routes |
| Support | Workshop | Upgrades tools and unlocks crafting recipes |
| Support | Research Nook | Houses one active tech-tree branch |
| Support | Infirmary | Heals units using Water and Cloth |

Buildings have a single upgrade path per structure (level 1 → 3). Damage is repaired with resources, never with a button that skips time.

---

## Tech trees

Three independent branches advance in **real time** at a Research Nook. Each node has explicit prerequisites and a visible cost; nothing is random or hidden.

### Hearth (comfort and economy)

| Tier | Nodes |
|---|---|
| 1 | Soft Linens → Better Mattresses → Warm Kitchens |
| 2 | Community Supper → Bountiful Pantry → Efficient Looms |
| 3 | Midnight Feast → Dream larder → Shared Prosperity |

### Craft (production and defence)

| Tier | Nodes |
|---|---|
| 1 | Sturdy Stitches → quilting → Reinforced Walls |
| 2 | Pillow Engineering → Spring Mechanisms → Tower Crews |
| 3 | Master Quilter → Fortified Sleep → Bastion Doctrine |

### Lore (vision and diplomacy)

| Tier | Nodes |
|---|---|
| 1 | Night Vision → Lantern Oils → Beacon Lighting |
| 2 | Polite Letters → Embassy Etiquette → Trade Charters |
| 3 | Slumber Pact → Shared Dreams → Dawn Accord |

Completing one tier-3 node unlocks a faction-specific **Capstone** — for example, the Bastion's *Unbreakable Blanket* or the Syndicate's *Universal Sock Standard*.

---

## Resource collection

All five methods are active, visible and simultaneous. Workers never stand still waiting for a "turn".

| Method | Resource | How it works | Worker / building | Notes |
|---|---|---|---|---|
| **Mining** | Dreamstone | Click a vein; a Delver tunnels and hauls ore back to an Ore Drill | Delver / Ore Drill | Finite veins; tunnels can be used for ambushes |
| **Farming** | Moonbeans | Till a hex, plant, then harvest on a real-time growth timer | Farmer / Moonbean Farm | Soil fertility drops without crop rotation |
| **Foraging** | Lost socks, dewberries | Workers gather from wild patches scattered across the island | Sock Runner / Forager's Hut | Patches regenerate slowly; contests are common |
| **Fishing** | Glimmerfish | Fishers cast into adjacent water hexes from a Dock | Fisher / Fishing Dock | Best at night; weather changes catch rates |
| **Diplomacy** | Favors, tribute, trade income | Envoys sign pacts with rivals or AI; tribute arrives periodically | Envoy / Embassy | Pacts are explicit state, not chat promises |

Supporting resources — Water, Cloth and Comfort — are produced by buildings and consumed by units, healing and victory scoring. A healthy economy uses **at least three** of the five collection methods; single-resource strategies intentionally stall.

---

## Multiplayer

Pajama Party is designed for **2–8 players** on one shared dream island.

- **Modes:** free-for-all, teams, cooperative survival against AI, and observer/spectator.
- **Topology:** peer-to-peer for LAN and small online matches; optional dedicated server for public games.
- **Network model:** deterministic lockstep — every client runs the same fixed-timestep simulation and exchanges *inputs*, not positions. A checksum mismatch triggers a resync rather than silent divergence.
- **Latency:** input buffering with adaptive delay, prediction only for local camera and UI, and replay files from every match.
- **Host migration:** a new host can take over from a replay snapshot without dropping the game.
- **Fair play:** the server (or host) validates every command against simulation state; no client can inject resources or units.
- **Quality of life:** invite codes, rematch, side-by-side replay scrubbing, and ping displayed in the lobby.

Best practice: **the simulation never reads wall-clock time or random numbers directly**. Both are supplied by the deterministic tick, which is what makes replays and lockstep possible.

---

## Playing against AI (no LLM)

The AI opponents are **classic game AI**, not large language models and not generative chat systems. They never write dialogue, never call a model API, and never need a network service to make decisions.

| Layer | Technique | Responsibility |
|---|---|---|
| Strategy | Finite-state machine | Expand → consolidate → harass → defend → finish |
| Tactics | Utility scoring | Pick targets, choose which resource to gather, decide when to retreat |
| Micro | Behavior trees | Move, attack, repair, use abilities |
| Adaptation | Deterministic heuristics | React to scouting information and player build order |
| Difficulty | Tuning knobs | Reaction delay, actions-per-minute cap, aggression, economy focus |

Design rules for the AI:

1. **No cheating by default.** AI obeys the same costs, timers and fog of war as players. Optional handicaps are explicit and shown in the lobby.
2. **Deterministic.** Given the same seed and the same player inputs, an AI match replays identically.
3. **Explainable.** A debug overlay shows the current strategy state and utility scores, so designers can see *why* it moved an army.
4. **Testable.** AI decisions are pure functions in CI tests; no model weights, prompts or external services are involved.

---

## Engineering best practices

These are commitments of the project, not aspirations.

- **Fixed-timestep deterministic simulation.** Logic runs at a fixed tick (target: 20 Hz); rendering interpolates between ticks. No frame-rate-dependent gameplay.
- **Strict sim / presentation split.** The simulation owns state; the renderer only reads it. Inputs are the only thing that crosses the boundary.
- **Data-driven content.** Factions, buildings, units, tech nodes and events live in versioned data files, validated by a schema test in CI.
- **Automated gates.** Content validation, headless engine scans, scripted AI matches and screenshot smoke tests must pass before a release is tagged.
- **Reproducible builds.** Assets are generated from source scripts; committed binaries are checked for drift.
- **Accessibility.** Rebindable controls, colour-blind-friendly faction palettes, scalable UI text and no timing-critical audio-only cues.
- **Network safety.** Validate all remote commands, bound message sizes, rate-limit clients, and never trust client-reported results.
- **Documentation.** Every system has a short rationale next to its implementation so future contributors know *why*, not just *what*.

---

## Roadmap

| Phase | Scope |
|---|---|
| 0 — Design | This README, faction/building/tech data schemas, art direction |
| 1 — Vertical slice | One island, one faction, mining + farming, real-time combat, AI skirmish |
| 2 — Systems complete | All five factions, five gathering methods, three tech trees |
| 3 — Multiplayer | Lockstep netcode, replays, dedicated server, lobby |
| 4 — Polish | Accessibility pass, balance pass, release build |

---

## Contributing

1. Read the design pillars above before adding a feature.
2. Keep changes data-driven where possible and add a validation test for new content.
3. Open an issue describing the *why* before large refactors.
4. Never introduce a real-world people, religion, nationality or ethnic group as a faction or caricature.

---

## License

MIT. See [LICENSE](LICENSE).
