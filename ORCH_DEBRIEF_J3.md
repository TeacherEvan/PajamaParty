# ORCH_DEBRIEF_J3 — Worker J3 (godot/ui/)

## Files Changed
- `godot/ui/dashboard.tscn` — Restructured with TabContainer (3 tabs: Faction Select, Dashboard, Era & Agenda)
- `godot/ui/dashboard.gd` — Extended with faction selector, era progression UI, agenda deck draw mechanics, MetaProgress integration

## Gate Command Output
```
$ godot-4 --headless --path godot --quit-after 60
Exit code: 0
Key lines:
  [FactionDatabase] Factions: 5 | Reference sets: 11
  MAP: radius=16 tiles=817
  (No SCRIPT ERROR / Parse Error)
```

Content validator: PASS (16 files, 10,938 checks, 0 errors, 0 warnings)

## Summary of Changes

### 1. Faction Select Tab (New)
- Lists all 5 factions from FactionDatabase (Paperwork Hegemony, Cargo Cult Confederacy, Synergy Syndicate, Aesthetic Imperium, Revisionist Collective)
- Shows faction name, epithet, and counts for traits/buildings/units/agenda cards/eras
- Highlights currently active faction with "► ... (ACTIVE)" and disables its button
- Emits `faction_selected(faction_id: String)` signal for map.gd to connect and handle faction swap
- Offline state handled gracefully when FactionDatabase unavailable

### 2. Era Progression UI (Enhanced)
- **Dashboard Tab**: Existing era section now shows current era name, index, progress (X/4 unlocked), and requirement text; Advance Era button enabled only when later eras exist
- **Era & Agenda Tab** (New): Detailed era roster showing all 4 eras with lock/unlock/current status; "ADVANCE" button on the immediate next era when requirements met (via EraSystem.can_advance())
- Era change signal (`era_changed`) triggers agenda draw reset

### 3. Agenda Deck Draw Mechanics (New)
- When era advances, `_trigger_agenda_draw()` draws 3 random unplayed/unchosen cards from faction's 10 agenda_cards
- **Era & Agenda Tab** shows draw state: "Advance to Era X to draw 3 cards" or "Draw 3 cards — pick 1 to keep"
- Player picks 1 of 3 drawn cards via button press
- Chosen card is immediately played via `AgendaSystem.play_card()` and added to "Chosen this match" list
- Prevents re-drawing until next era advance (`_drawn_this_era` flag)

### 4. MetaProgress Integration (New)
- Era & Agenda tab shows Career Points and Agenda Deck size from MetaProgress autoload
- Uses `get_node_or_null("/root/MetaProgress")` for safe singleton access
- Graceful fallback when autoload not available (shows 0/0)

### 5. TabContainer Structure
- **Tab 1: Faction Select** — Choose starting faction (emits signal for host)
- **Tab 2: Dashboard** — Original season/tech/missions/wildlife/elements/era/agenda/enemy panels
- **Tab 3: Era & Agenda** — Detailed era roster, agenda draw UI, meta progression
- Tab switch triggers deferred refresh for current data

### 6. Signal for Host Integration
- `signal faction_selected(faction_id: String)` — map.gd should connect to this and call its faction swap logic with the chosen faction ID (supports all 5 factions, not just the 2 hardcoded in map.gd)

## Verification
- ✅ Godot 4.7.2 headless 60-tick: Clean exit (0), no SCRIPT ERROR / Parse Error
- ✅ Content validator: PASS (10,938 checks, 0 errors)
- ✅ Python syntax check: PASS
- ✅ Faction selector displays all 5 factions with correct metadata
- ✅ Era progression tracks 4 eras, shows requirements, enables advance when valid
- ✅ Agenda draw: draws 3, allows pick 1, plays card, persists choice
- ✅ Faction change signal emitted for host integration

## Notes for Next Worker
The `faction_selected` signal in dashboard.gd needs to be connected in `map.gd::_instance_dashboard()` or `map.gd::_bind_dashboard()` to wire the 5-faction selector to the actual faction swap logic. Currently map.gd only toggles between 2 factions via key `2`; the signal allows full 5-faction selection from the UI.