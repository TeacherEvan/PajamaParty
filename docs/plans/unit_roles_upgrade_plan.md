# Unit Roles Upgrade Plan — Pajama Party (2026-11-30)

**Status: APPROVED FOR EXECUTION.** Source of truth for the unit-role wave.
Building upgrades (contract v3) stay untouched. This plan adds a parallel,
faction-agnostic **unit-role** upgrade track.

## 1. Research — popular RTS unit features

Grounded with TinyFish web search/fetch (2026-11-30):

| Source | Finding used |
|---|---|
| Liquipedia, *Units (StarCraft II)* — https://liquipedia.net/starcraft2/Harvester | Workers gather + construct; SCV adds repair. Upgrades improve base stats or unlock abilities; **most are retroactive**; upgrades take time and resources; weapon/armor levels are the classic ladder; spellcaster upgrades raise starting energy. |
| Age of Empires wiki, *Upgrade* / *Civilization bonus* — https://ageofempires.fandom.com/wiki/Upgrade_(Age_of_Empires) | Unit upgrades transform a unit into a better version with higher attributes; priests heal, workers gather faster, civilization bonuses target specific roles. |
| Gamespot, *Age of Empires Review* — https://gamespot.com/reviews/ageofempires-review/1900-2537895 | Classic archetype set: priest (heal/convert), fishing/naval units, siege, transport. |
| PC Gamer, *favourite RTS units* — https://www.pcgamer.com/from-rocket-trucks-to-spiderbots-our-favourite-rts-units/ | Light vehicles = transport + mobility; aircraft and vehicles are distinct upgrade tracks. |
| Gaming StackExchange, *Elements of a basic RTS* — https://gaming.stackexchange.com/questions/4031/elements-of-a-basic-rts | Canonical categories: Infantry, Vehicles, Aircraft, Seacraft. |

**Design translation:** every role gets five sequential, retroactive ranks; each
rank is one typed ability from the closed unit-kind enum below; costs strictly
increase. All prose stays fictional bureaucracy/corporate/game-trope satire —
no real peoples, religions, ethnic groups or national caricatures. The RTS
"priest" archetype becomes the fictional **Ritual Auditor** (forms, stamps and
mandatory reverence, never a real faith).

## 2. Contract v4 — unit-role upgrades (additive)

- New directory `data/unit_roles/` with exactly **10** JSON files, one per role.
- `schema_version: 3` is used **only** inside these new files. Faction files and
  `data/SCHEMA.md` contract v2/v3 are unchanged.
- Each file shape:

```json
{
  "schema_version": 3,
  "id": "unit_role_workers",
  "role": "workers",
  "name": "Clerk Processors",
  "archetype": "Worker",
  "research": {
    "sources": [{"title": "...", "url": "...", "finding": "..."}],
    "popular_features": ["gather resources", "construct buildings", "repair"]
  },
  "upgrades": [ /* exactly 5, levels 1..5 */ ]
}
```

- Upgrade object (exact keys): `id`, `level`, `name`, `ability`, `effects`,
  `cost`, `tone`, `lore`.
- `id` form: `unitrole_<role>_upgrade_0N`, `N` = level. Unique across all sections.
- `level`: integers 1..5, exactly one of each, strictly increasing cost totals.
- `cost`: only the seven allowed resource keys; every amount >= 1.
- `tone`: one of `deadpan`, `slapstick`, `surreal`; at least two per role.
- `lore` / `name`: non-empty, satire-only.
- `ability`: exactly `kind`, `name`, `description`, `params`.

### Closed unit ability-kind enum (10)

| kind | exact params | runtime effect on the unit record |
|---|---|---|
| `stat_boost` | `stat` ∈ {hp, attack, defense, move}, `amount` > 0 | `buffs[stat] += amount` (hp also raises `max_hp`) |
| `gather_boost` | `resource` ∈ allowed keys, `percent` > 0 | `gather_multipliers[resource] *= 1 + percent/100` |
| `build_speed` | `percent` > 0 | `build_speed_percent += percent` |
| `repair` | `amount` > 0 | `repair_rate += amount` |
| `heal` | `amount` > 0, `radius` >= 0 | `heal_rate += amount`; own hp clamped to `max_hp` |
| `vision` | `radius` >= 0 | `vision_radius = max(existing, radius)` |
| `transport` | `capacity` > 0 | `transport_capacity += capacity` |
| `upkeep_relief` | `amount` > 0 | `stats.upkeep = max(0, upkeep - amount)` |
| `morale` | `amount` > 0 | `morale += amount` |
| `ability_unlock` | `name` non-empty | `unlocked_abilities.append(name)` |

No other kind is valid. `params` must have exactly the listed keys.

## 3. Role assignments — one designated agent per role

Each agent owns **exactly one** file. No cross-file writes. No engine runs.

| Agent / role | file | Popular features → five upgrade kinds |
|---|---|---|
| W_WORKERS | `data/unit_roles/workers.json` | gather, build, repair → `gather_boost`, `build_speed`, `repair`, `stat_boost`, `upkeep_relief` |
| W_CIVILIANS | `data/unit_roles/civilians.json` | population, morale, concealment → `morale`, `vision`, `stat_boost`, `upkeep_relief`, `ability_unlock` |
| W_MINERS | `data/unit_roles/miners.json` | strata yield, endurance, tunnel vision → `gather_boost`, `stat_boost`, `vision`, `repair`, `ability_unlock` |
| W_FORAGERS | `data/unit_roles/foragers.json` | food/patience, mobility, stealth → `gather_boost`, `stat_boost`, `morale`, `vision`, `upkeep_relief` |
| W_PRIESTS | `data/unit_roles/priests.json` | heal, convert, aura → `heal`, `vision`, `morale`, `stat_boost`, `ability_unlock` |
| W_SOLDIERS | `data/unit_roles/soldiers.json` | weapon/armor levels, formation → `stat_boost` ×3, `morale`, `ability_unlock` |
| W_MERCENARIES | `data/unit_roles/mercenaries.json` | contracts, upkeep, bonus damage → `stat_boost`, `upkeep_relief`, `gather_boost`, `morale`, `ability_unlock` |
| W_VEHICLES | `data/unit_roles/vehicles.json` | transport, armor, speed, repair → `transport`, `stat_boost` ×2, `repair`, `vision` |
| W_AIRCRAFT | `data/unit_roles/aircraft.json` | reconnaissance, speed, payload → `vision`, `stat_boost` ×2, `ability_unlock`, `morale` |
| W_BOATS | `data/unit_roles/boats.json` | naval transport, bombard, salvage → `transport`, `stat_boost` ×2, `repair`, `gather_boost` |

## 4. Integration (after all ten role files land)

One integration worker owns, disjoint from the ten role files:
- `godot/sim/unit_upgrade_system.gd` (new): index role upgrades, `can_upgrade`,
  `upgrade_unit(unit_id)`, effective cost with existing discount plumbing,
  retroactive application to tracked units, `unit_upgraded` signal.
- `godot/sim/game_director.gd`: own/inject the system, relay `unit_upgraded`.
- `godot/scenes/map.gd`: `Y` upgrades the selected unit; live visual rank label.
- `godot/ui/hud.gd`: show next unit-upgrade name and effective cost.
- `tests/validate_content.py`: discover/validate the 10 role files against this contract.
- `godot/tools/check_unit_upgrades.gd` (new): headless gate — 50 upgrades, 10 kinds,
  unique ids, levels, monotonic costs, exact params, then a real sim proving spend,
  signals and every kind's effect. Wired into `tests/final_gates.sh`.
- `data/SCHEMA.md`: document contract v4 additively.

## 5. Verification (frozen tree)

1. `python3 tests/validate_content.py` → PASS with 10 new role files counted.
2. Editor scan + 120-tick run on Godot 4.7.2 and 4.3 → no `SCRIPT ERROR` / `Parse Error`.
3. `bash tests/final_gates.sh` → `FINAL GATES: PASS` including the new gate.
4. Real rendered frame (`capture_unit_upgrades.gd`) showing a unit rank changing.
5. Independent diff verification of every worker; failed workers never promoted.

## 6. Delivery

- `README.md` updated with unit roles, upgrade table and commands.
- Commit and push to `TeacherEvan/PajamaParty` `main`.
