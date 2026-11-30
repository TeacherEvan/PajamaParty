# Prince Parody — Building Upgrade Plan
## 5 Upgrades per Building × 50 Buildings = 250 Upgrades

> **SUPERSEDED — DO NOT IMPLEMENT FROM THIS FILE.** This early draft's generic
> upgrade names and out-of-range params were used by two scripts that clobbered
> the authored content (`tools/add_building_upgrades.py` and
> `tools/add_building_upgrades_v2.py`; both deleted). The frozen, authoritative
> contract is `docs/plans/building_upgrades_plan.md` plus `data/SCHEMA.md` §
> "Contract v3". Never generate or overwrite `data/factions/*.json` from this
> draft.

### Design Principles
- Each upgrade is a **meaningful choice** with distinct gameplay impact
- Upgrades **fit faction identity** mechanically and thematically
- **Visual distinction**: each upgrade tier adds unique geometry (handled by existing `upgraded_02`/`upgraded_03` GLBs)
- **Progression**: Upgrade 1 = efficiency, 2 = specialization, 3 = faction mechanic synergy, 4 = strategic pivot, 5 = capstone/legendary
- **Cost scaling**: Paperwork/Stamps/Approvals scale with building tier
- **Effect prose** must parse through `effect_schema.gd` (use existing patterns)

---

## FACTION 1: PAPERWORK HEGEMONY
*Theme: Procedural correctness, red tape, eternal review, meetings, stamps as authority*

### 1. Ministry of Red Tape (Tier 1) — *The Red Tape Anchor*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Supplementary Filing Cabinet** | 20P, 2S | "+1 paperwork/tick. Forms filed here are never lost, only misplaced in a drawer that does not exist." | deadpan | Extra drawer module on scaffold |
| 2 | **Red Tape Spools of Infinite Length** | 35P, 5S | "Enemy actions within 3 hexes cost +2 paperwork. The tape is measured in kilometres and the spool has no end." | deadpan | Red ribbon spools rotating on roof |
| 3 | **Visitor Pass Printing Press** | 40P, 3S, 5A | "Visitor passes now expire *before* the visitor arrives. Generates +1 approvals/tick from the confusion." | slapstick | Small press module emitting paper |
| 4 | **Form 1,399 Compliance Wing** | 60P, 10S | "Adjacent buildings produce +15% paperwork. The wing exists solely to define the word 'before' on Form 1,399." | surreal | Angular wing with impossible geometry |
| 5 | **The Ministry That Was Always Here** | 100P, 20S, 10A | "This building cannot be targeted until attacker files Form 27-B/6 in triplicate. Retroactively, it was never built." | surreal | Phase-shifting facade, timestamp glitch |

### 2. Registry of Existence (Tier 1) — *The Proof of Being*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Triplicate Verification Desk** | 15P, 3S | "+1 approvals/tick. Each unit verified here receives three identical IDs, two of which are wrong." | deadpan | Three-stamp array on desk |
| 2 | **Future-Self Signature Booth** | 30P, 5S, 2A | "Units routed through here regenerate 2 HP/tick. The booth asks for a signature from tomorrow." | surreal | Booth with clock running backward |
| 3 | **Non-Existence Nullifier** | 45P, 8S | "Unregistered enemy units in 2 hexes take 3 damage/tick. Their paperwork is declared invalid by fiat." | deadpan | Red stamp hovering over empty chair |
| 4 | **Retroactive Birth Certificate Press** | 60P, 10S, 5A | "Friendly units spawned this era start with +10 HP. Their births were filed before they happened." | surreal | Press stamping cradles |
| 5 | **The Registry That Registers Itself** | 100P, 25S, 15A | "This building registers itself every tick, generating +5 approvals. It is its own witness." | surreal | Infinite mirror of stamping clerks |

### 3. Stamp Mill (Tier 1) — *The Authority Factory*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Resin Vats of Eternal Stickiness** | 15P | "+2 stamps/tick. The resin never dries; stamps adhere to concepts as well as paper." | deadpan | Bubbling resin vats |
| 2 | **Backdate Calibration Dial** | 25P, 3S | "Stamps may be backdated by two eras. The dial has no numbers, only 'yesterday' and 'always'." | surreal | Large dial on mill side |
| 3 | **Conviction-Pressed Stamp Line** | 40P, 5S | "+3 stamps/tick. Stamps pressed with conviction are legally binding even if upside down." | slapstick | Press with clerk leaning on it |
| 4 | **The MAYBE Stamp Chamber** | 60P, 10S, 3A | "10% chance/tick to produce a MAYBE stamp. MAYBE stamps satisfy any requirement and confuse auditors." | surreal | Locked drawer glowing faintly |
| 5 | **Stamp That Stamps the Stamper** | 120P, 30S, 10A | "Each stamp produced generates a microscopic stamp on the mill itself. Infinite recursion = +10 stamps/tick." | surreal | Mill covered in tiny stamps |

### 4. The Eternal Meeting Room (Tier 2) — *The Meeting That Never Ends*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Agenda Expansion Annex** | 40P, 5A | "+2 approvals/tick, -1 patience/tick. The agenda now includes 'discussing the agenda' as a standing item." | deadpan | Extra table section |
| 2 | **Chair Multiplication Ritual** | 50P, 8A | "Each enemy unit in this hex spawns a chair. Seated enemies lose all movement until they agree on minutes." | slapstick | Chairs replicating around table |
| 3 | **Consensus Feedback Loop** | 70P, 10A, 5S | "+3 approvals/tick. Adjournment votes require a quorum of people who voted to adjourn." | surreal | Circular light pattern on floor |
| 4 | **Minute Taker's Eternal Stenography** | 80P, 15A | "All damage to this building is recorded as 'discussed'. Recorded damage heals 1 HP/tick." | deadpan | Floating quill writing in air |
| 5 | **The Meeting That Became a Building** | 150P, 30A, 10S | "This hex becomes a zone of eternal meeting. Enemy units inside become attendees; friendly units gain +50% defence." | surreal | Room walls dissolving into chairs |

### 5. Approval Tower (Tier 2) — *The Vertical Bureaucracy*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Inspector Ladder Extension** | 30P, 5S | "+2 approvals/tick. Construction speed +30% in 4 hexes. The ladder now reaches the floor that doesn't exist." | surreal | Ladder extending into clouds |
| 2 | **Rain of Approval Stamps** | 50P, 10S, 3A | "Nearby construction requires only 2 approvals. Stamps fall like rain; workers catch them in hard hats." | slapstick | Particle stamps falling |
| 3 | **Permit-By-Height Ordinance** | 70P, 15S | "Enemy units below this tower have -2 attack. They lack the vertical clearance to strike effectively." | deadpan | Height markers on tower |
| 4 | **The Happy Place Observation Deck** | 90P, 20S, 5A | "Grants vision of all enemy buildings in 5 hexes. The Happy Place is visible only from here." | surreal | Glass deck with impossible view |
| 5 | **Tower That Approves Itself** | 150P, 40S, 20A | "This tower generates +10 approvals/tick and approves its own upgrades instantly. No ladder permit needed." | surreal | Self-stamping golden stamp at peak |

### 6. Archive of Denied Permits (Tier 2) — *The Rejection Repository*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Denial Fibre Extraction** | 35P, 3S | "+3 paperwork/tick. Each denied permit yields fibre; rejection literally feeds the paper chain." | deadpan | Fibre chutes from drawers |
| 2 | **Retroactive Permit Finder** | 50P, 5S, 2A | "Lost permits found retroactively become valid. +2 approvals/tick from permits that were never denied." | surreal | Drawers opening into light |
| 3 | **Appeal Tribunal Chamber** | 65P, 10S | "Enemy units in 3 hexes have 15% chance/tick to file an appeal. Appealing units cannot attack." | slapstick | Tiny courtroom in drawer |
| 4 | **The Denial That Became Approval** | 80P, 15S, 5A | "One denied permit per tick flips to approved. The Archive apologizes to itself and gains +5 paperwork." | surreal | Stamp flipping from red to green |
| 5 | **Archive That Contains Its Own Denial** | 140P, 30S, 15A | "This building cannot be destroyed. Its destruction permit was denied, and the denial is stored here." | surreal | Infinite drawer recursion |

### 7. Committee Chamber (Tier 2) — *Where All Chairs Are The Chair*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Gavel That Splits In Two** | 45P, 5A | "+2 approvals/tick. When the gavel splits, both halves are the Chair. Decisions are twice as unanimous." | slapstick | Two gavels crossing |
| 2 | **Unanimous Disagreement Protocol** | 60P, 10A, 3S | "Technology votes never fail. Inconclusive votes create a new sub-committee that agrees with itself." | deadpan | Sub-committee forming in corner |
| 3 | **Chair Occupation Visualizer** | 75P, 15A | "All 200 chairs visibly occupied by The Chair. Enemy units in 2 hexes lose 1 attack from intimidation." | surreal | 200 identical chairs filling |
| 4 | **Follow-Up Meeting Generator** | 90P, 20A, 5S | "Each vote spawns a Follow-Up Meeting. Follow-Up Meetings generate +1 approvals/tick each (max 5)." | deadpan | Mini-meetings orbiting main table |
| 5 | **The Committee That Is The Building** | 160P, 40A, 20S | "The Chamber *is* the committee. It votes to upgrade itself. Upgrades are free but take 3 votes." | surreal | Building breathing like organism |

### 8. Compliance Obelisk (Tier 3) — *The Regulation Broadcaster*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Hum-to-Clause Transducer** | 60P, 10A, 5S | "-2 reality_integrity/tick in 4 hexes. The hum is now legally binding regulation 4,000,001." | surreal | Visible sound waves as text |
| 2 | **Auditor Conversion Field** | 80P, 15A, 10S | "Enemy units in 3 hexes: 30% chance/tick to become Auditors. Auditors cannot attack, only audit." | deadpan | Golden badge particles |
| 3 | **Retroactive Compliance Aura** | 100P, 20A, 15S | "Friendly buildings in 4 hexes gain +25% HP. They have always been compliant; the Obelisk confirms it." | surreal | Golden glow on friendly buildings |
| 4 | **The Regulation That Regulates Regulations** | 130P, 30A, 20S | "Enemy Obelisks/Foundries in 5 hexes shut down. Their regulations are non-compliant with *this* regulation." | deadpan | Obelisk humming louder |
| 5 | **Obelisk That Is The Law** | 200P, 50A, 30S | "This hex becomes a zone of Absolute Compliance. All units (friend or foe) gain +50% defence, -50% attack." | surreal | Obelisk becomes pure light |

### 9. Policy Foundry (Tier 3) — *Where Regulations Are Forged*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Regulation Extrusion Die** | 50P, 10S | "+2 paperwork/tick, +1 approvals/tick. New regulations extrude as physical bars, stacked neatly." | deadpan | Metal bars extruding |
| 2 | **Enforcement Field Projector** | 70P, 15S, 5A | "Each new regulation creates a 2-hex enforcement field. Enemy units in fields lose 1 movement." | surreal | Hex grid lighting up |
| 3 | **Amendment Recycling Furnace** | 90P, 20S | "Failed regulations are recycled into +3 paperwork. The furnace runs on 'we'll fix it in post'." | slapstick | Furnace eating paper, spitting gold |
| 4 | **The Policy That Writes Itself** | 120P, 25S, 10A | "Generates 1 random regulation/tick for free. The regulation is always about the Foundry's temperature." | surreal | Quill writing on hot metal |
| 5 | **Foundry That Forges Reality** | 200P, 50S, 25A | "Spend 50 paperwork to rewrite one biome tile in 3 hexes. The new biome is 'Filed'." | surreal | Molten reality pouring |

### 10. Formsprint (Tier 3) — *The High-Speed Form Printer*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Turbine-Driven Form Rollers** | 60P, 10S | "+4 paperwork/tick. Forms print so fast they achieve escape velocity; catch nets required." | slapstick | Forms flying into nets |
| 2 | **Pre-Stamped Form Cache** | 80P, 15S, 5A | "Forms print with stamps pre-applied. Saves 2 stamps/tick. The stamps are technically forge by the printer." | deadpan | Stamp heads inside printer |
| 3 | **Form 0 Authorization Loop** | 100P, 20S, 10A | "Each form printed authorizes the printer to print it. Infinite recursion = +10 paperwork/tick." | surreal | Forms folding into Klein bottles |
| 4 | **Emergency Form Overdrive** | 120P, 30S | "Activates on patience < 20: +20 paperwork/tick for 30 seconds, then building stalls for 60 seconds." | slapstick | Red warning lights, overheat |
| 5 | **Formsprint That Prints The Future** | 200P, 60S, 30A | "Prints forms for next era's buildings. Those buildings cost 50% less. The future is now pre-approved." | surreal | Forms with tomorrow's date |

---

## FACTION 2: CARGO CULT CONFEDERACY
*Theme: Mimicry, hollow replicas, faith in form over function, fax divination, sacred procedure*

### 1. Replica Paper Mill (Tier 1) — *The Mill That Turns With Conviction*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Solemn Rotation Upgrade** | 15P | "Rotation speed increases 20%. The mill turns with *more* conviction. Output unchanged." | deadpan | Rollers spinning faster |
| 2 | **Empty Chute Amplifier** | 25P, 2S | "Chute rattle volume +50%. Nearby replicas gain +10% mimicry fidelity from the sound alone." | slapstick | Larger chute, louder clatter |
| 3 | **Phantom Output Manifestation** | 35P, 5S | "10% chance/tick to generate 1 *real* paperwork. The mill briefly believes its own lie." | surreal | Single sheet glowing real |
| 4 | **Inspection Plaque of Excellence** | 50P, 10S | "Visually identical to a real Paper Mill. Enemy units prioritize attacking it (decoy)." | deadpan | Brass plaque: "EXCELLENT OUTPUT" |
| 5 | **The Mill That Became Real** | 100P, 30S, 10A | "Produces 3 real paperwork/tick. The faith was sufficient. Other replicas nearby gain +20% fidelity." | surreal | Faint golden glow on rollers |

### 2. Discarded Form Scavenger (Tier 1) — *Reverent Gathering*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Kneeling Pad of Reverence** | 10P | "+1 paperwork/tick. Clerks kneel more comfortably. The forms feel more respected." | deadpan | Pads on wooden frame |
| 2 | **Divine Selection Filter** | 20P, 3S | "Only 'truly rejected' forms collected. Quality +50%, quantity -25%. The faithful prefer it this way." | surreal | Glowing filter over forms |
| 3 | **Border Pilgrimage Route** | 30P, 5S | "Extends collection range to 3 hexes. Clerks walk the route in silent procession." | deadpan | Path of worn boards |
| 4 | **Ritual Dust Brushing** | 40P, 8S, 2A | "Each form brushed generates +1 approvals. The dust is sacred; the brush is a relic." | slapstick | Brush particles glowing |
| 5 | **Scavenger That Finds The Original** | 80P, 20S, 10A | "Discovers 1 *original* form per era. Originals grant +5 career_points. The form glows with truth." | surreal | One golden form in pile |

### 3. Chute of Faith (Tier 1) — *The Conveyor of Conviction*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Emphatic Clatter Resonators** | 15P | "Clatter audible in 3 hexes. Nearby replicas gain +5% output. The sound *is* the production." | slapstick | Resonator bells on chute |
| 2 | **Invisible Document Illuminator** | 25P, 3S | "Documents briefly visible as golden light. Faithful gain +2 patience seeing the cargo." | surreal | Particles in chute |
| 3 | **Faith-Powered Pneumatic Boost** | 35P, 5S | "Connects replicas up to 4 hexes apart. The tube bends impossibly; faith bridges the gap." | surreal | Tube curving through air |
| 4 | **The Chute That Delivers Belief** | 50P, 10S, 3A | "Units passing under gain +10% mimicry fidelity. The thump is a baptism of procedure." | deadpan | Units glowing under chute |
| 5 | **Chute of the First Form** | 90P, 25S, 15A | "Once per era, delivers a Form 0. The Chute *is* the connection to the original bureaucracy." | surreal | Chute becomes light bridge |

### 4. Fake Registry (Tier 2) — *Stamping Air With Solemnity*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Inkless Press of Authority** | 30P, 5S | "+2 paperwork/tick. Stamps air with such force the desk develops opinions about emptiness." | slapstick | Press stamping nothing |
| 2 | **Posture-Generated Approvals** | 45P, 8S, 3A | "Generates +1 approvals/tick from sheer posture. The building *looks* like it's working." | deadpan | Building standing taller |
| 3 | **Phantom Form Detector** | 60P, 10S | "Detects enemy forms in 3 hexes. Copies their IDs. Enemy units lose 1 defence (identity theft)." | surreal | Antenna detecting forms |
| 4 | **The Registry That Registers Faith** | 80P, 15S, 5A | "Registers nearby replicas as 'real'. They gain +15% output. The Registry believes for them." | surreal | Golden stamps on replicas |
| 5 | **Registry of the Clipboard** | 120P, 30S, 15A | "The Clipboard itself is registered here. All replicas in 5 hexes gain maximum fidelity." | surreal | Clipboard floating above |

### 5. Clipboard Shrine (Tier 2) — *The Angle of Reverence*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Standardized Tilt Mechanism** | 40P, 5A | "Holds Clipboard at precisely correct angle. Mimicry fidelity +10% in 3 hexes. The angle is law." | deadpan | Precision hinge |
| 2 | **Collective Genuflection Platform** | 55P, 10A, 3S | "Units in 2 hexes genuflect automatically. Genuflecting units: +15% HP, cannot move." | slapstick | Units kneeling in unison |
| 3 | **Form-That-Was-Once-Here Echo** | 70P, 15A | "The missing form's ghost grants +2 paperwork/tick. The Shrine remembers what it held." | surreal | Faint form outline on clipboard |
| 4 | **Angle Standardization Beacon** | 90P, 20A, 5S | "All Shrines in territory synchronize angles. Global mimicry fidelity +20%. The standard is absolute." | surreal | Beam connecting Shrines |
| 5 | **Shrine That Holds The Clipboard** | 150P, 40A, 20S | "The Clipboard *is* here. All Confederate units gain maximum fidelity. The form returns." | surreal | Clipboard glowing, form appearing |

### 6. Fax Oracle Tower (Tier 2) — *The Machine That Speaks in Jams*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Paper Jam Divination Chamber** | 45P, 8S | "Paper jams produce rulings. Blank pages = strongest prophecy. +2 approvals/tick from interpretations." | surreal | Jammed paper unfolding |
| 2 | **Screech of Revelation Amplifier** | 60P, 12S, 5A | "Fax screech stuns enemy units in 2 hexes. They pause to listen. -2 movement for 3 seconds." | slapstick | Sound waves visible |
| 3 | **Daily Prophecy Subscription** | 75P, 15S | "Receives 2 agenda cards/day instead of 1. One is always blank. The blank one is most accurate." | deadpan | Fax printing continuously |
| 4 | **The Oracle That Faxes Itself** | 95P, 20S, 10A | "Faxes its own rulings to itself. Creates infinite loop of guidance. +5 approvals/tick." | surreal | Fax feeding own output |
| 5 | **Tower of the Final Blank Page** | 160P, 40S, 20A | "Once per era: produces a truly blank page. All enemy units in territory stop for 10 seconds to read it." | surreal | Page floating, enemies frozen |

### 7. Replica Committee (Tier 3) — *The Meeting That Mimes Decisions*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Nodding Synchronization** | 55P, 10A | "Six chairs nod in perfect unison. Generates +2 approvals/tick. The minutes: 'AGREED' × 200." | deadpan | Chairs nodding |
| 2 | **Identical Silence Amplifier** | 70P, 15A, 5S | "Silence is so convincing enemy units in 2 hexes hold fire. They await a decision that never comes." | surreal | Silence visible as haze |
| 3 | **Mimed Decision Projector** | 85P, 20A | "Projects holographic decisions. Friendly units in 3 hexes gain +1 attack (they *believe* orders exist)." | surreal | Holograms of gavels |
| 4 | **The Committee That Decided To Be Real** | 110P, 30A, 10S | "10% chance/tick: decisions become real. Real decisions grant +3 approvals. The minutes are binding." | surreal | One chair glowing real |
| 5 | **Committee of the Original Bureaucracy** | 180P, 50A, 25S | "The original Committee is mimed perfectly. All Confederate buildings gain +25% output. The imitation is complete." | surreal | Ghost committee overlay |

### 8. Fake Ministry (Tier 3) — *The Ministry That Confers No Authority*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Brass Lettering Perfection** | 75P, 15A, 5S | "Lettering so perfect enemy units hesitate to attack. -20% enemy attack vs this building." | deadpan | Glowing brass letters |
| 2 | **Grand Door To Nothing** | 100P, 20A, 10S | "Door opens to impressive void. Enemy units entering are teleported out, confused. 30s cooldown." | slapstick | Door opening to stars |
| 3 | **Flag Salute Battery** | 120P, 25A | "Flags salute automatically. Nearby friendly units: +20% morale. The salute is the only real thing." | surreal | Flags moving without wind |
| 4 | **Disappointed Officials Gallery** | 140P, 30A, 10S | "Officials emerge disappointed. Their disappointment generates +3 paperwork/tick. They expected more." | deadpan | Officials sighing particles |
| 5 | **Ministry That Became The Original** | 200P, 60A, 30S | "Enemy units cannot target this. It *is* the Ministry. All Confederate units gain +2 movement (faith validated)." | surreal | Building phases between real/fake |

### 9. Replica Stamp Mill (Tier 3) — *The Stamp That Is A Miracle*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Thunderous Stamp Resonance** | 60P, 10S | "Stamp sound shakes ground. Nearby replicas: +10% output. The sound *is* the stamp." | slapstick | Shockwave from stamp |
| 2 | **Tiny Stamp Magnifier** | 80P, 15S, 5A | "The one real stamp is magnified 100x. Visible as holy relic. Generates +2 approvals/tick from awe." | surreal | Giant glowing stamp |
| 3 | **Collective Wince Dampener** | 100P, 20S | "Clergy wince less. Engineers nod more. Output +1 stamp/tick (disputed by both sides)." | deadpan | Clergy/engineer particles |
| 4 | **Clerical Error Correction** | 120P, 30S, 10A | "The 'error' stamp is now a feature. Grants random bonus to nearby replica. The miracle is intentional." | surreal | Stamp changing colors |
| 5 | **Mill That Stamps Reality** | 180P, 50S, 25A | "Stamps apply to terrain. Stamped hexes become 'Filed' biome. The stamp is law." | surreal | Stamp hitting ground, biome changing |

### 10. Airstrip of Intent (Tier 4) — *The Runway For Aircraft That Never Existed*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Wind Sock Panic Calmer** | 100P, 20A | "Wind sock stops panicking. Shortens agenda shipment delay by 10%. Intent is steadier." | slapstick | Wind sock standing calm |
| 2 | **Imaginary Landing Lights** | 150P, 30A, 10S | "Lights guide non-existent craft. Friendly units in 4 hexes: +15% accuracy (they follow the lights)." | surreal | Lights sweeping sky |
| 3 | **Painted Markings That Are Cargo** | 200P, 40A | "Markings renewed each era. The paint *is* the cargo. Generates +5 paperwork/tick from belief." | deadpan | Paint glowing fresh |
| 4 | **Wave of Painted Flags** | 250P, 50A, 20S | "Flags wave in unison. Enemy air units (if any) land here. Ground units: +2 movement (they march to the rhythm)." | surreal | Flag wave across strip |
| 5 | **Airstrip That The Aircraft Finally Land On** | 300P, 80A, 40S | "Aircraft arrive. They are made of paperwork. Unload 100 paperwork/era. The wait is over." | surreal | Paper planes landing |

---

## FACTION 3: AESTHETIC IMPERIUM
*Theme: Style, beauty as power, focus groups, font wars, curated doctrine, landscape demands*

### 1. Ministry of Mood Boards (Tier 1) — *The Anchor of Approved Beauty*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Swatch Flutter Enhancement** | 20P, 2A | "+1 Style/tick. Swatches flutter more elegantly. Ugly buildings in 3 tiles take +1 decay." | deadpan | Swatches animating |
| 2 | **Panel Defense Array** | 35P, 5A | "40 beige panels each defended in separate meeting. +2 defence for units on approved colours." | slapstick | Panels rotating to block |
| 3 | **The Incident Containment Cloth** | 50P, 8A, 3CP | "Unapproved panels covered in cloth. Enemy units seeing cloth: -2 attack (confusion)." | surreal | Cloth moving on its own |
| 4 | **Nine-Minute Standing Mandate** | 65P, 12A | "Employees stand before approved panel 9 min/day. Generates +3 approvals/tick from posture." | deadpan | Tiny figures standing |
| 5 | **Mood Board That Is The Landscape** | 100P, 30A, 15CP | "All terrain in 5 tiles shifts to approved palette. Enemy camouflage fails for being off-brand." | surreal | Terrain repainting wave |

### 2. Focus Group Booth (Tier 1) — *The Eight-Chair Crucible*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|--------------|------|---------------|------|-------------|
| 1 | **Biscuit Policy Upgrade** | 15P, 1A | "Better biscuits. Participants answer honestly. 'It's fine' damage increased to 5. Patience drain -1." | slapstick | Biscuit particles |
| 2 | **Chair Squeak Waltz Choreography** | 25P, 3A | "Chairs squeak in harmony. Enemy units rating booth: must dance. -3 movement for 2 seconds." | slapstick | Chairs waltzing |
| 3 | **Moderator Loses Count (Feature)** | 40P, 6A, 2CP | "Moderator loses count permanently. Sessions run 3x longer. +3 approvals/tick from extended feedback." | deadpan | Moderator head spinning |
| 4 | **Insufficient Candour Detector** | 55P, 10A | "Detects 'it's fine' at 5 hexes. Units saying it take damage *before* they enter. Pre-emptive critique." | surreal | Scanner beam |
| 5 | **Booth That Focuses The Enemy** | 90P, 25A, 10CP | "Enemy units in 3 hexes forced to rate *your* buildings. Their ratings become your approvals." | surreal | Enemy units at booth |

### 3. Brand Guidelines Vault (Tier 2) — *The 900-Page Constitution*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Page 612 Guard Reinforcement** | 35P, 4A | "Guard at page 612 no longer faints. +2 defence on approved colours. Colour changes require 8 approvals." | slapstick | Guard standing firm |
| 2 | **Thursday Exception Codification** | 50P, 8A, 3CP | "Thursdays officially in scope. Colour changes on Thursdays cost 1 approval. The exception is the rule." | surreal | Calendar page turning |
| 3 | **Rulebook Flip Animation** | 65P, 12A | "Rulebook flips to relevant page instantly. Units on approved colours: +2 movement. No page 612 delays." | deadpan | Pages flipping fast |
| 4 | **Stamp Bounce Defence** | 80P, 15A, 5CP | "Approval stamps bounce off units on approved colours. Enemy projectiles: 30% reflect chance." | surreal | Stamps bouncing |
| 5 | **Vault That Is The Brand** | 130P, 35A, 20CP | "The Vault *is* the brand. All Imperium territory becomes approved palette. Enemy units must apologise to enter." | surreal | Territory recoloring |

### 4. Font Foundry (Tier 2) — *The Glyph Caster*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Kerning Shriek Dampener** | 30P, 3CP | "Kerning shrieks muffled. Font changes: secession chance 15%. Glyph output +20%." | slapstick | Letters not toppling |
| 2 | **Bold Choice Fire Suppression** | 45P, 6CP, 2A | "Bold choice fires contained. National font stable for 3 eras. +3 paperwork/tick from consistent typography." | deadpan | Fire extinguishers on letters |
| 3 | **Typography Ability Unlock: Ligature Bind** | 60P, 10CP | "Unlocks 'Ligature Bind': enemy units in 2 hexes linked by serifs. -2 movement, share damage." | surreal | Letters connecting |
| 4 | **Comic Sans Containment Protocol** | 80P, 15CP, 5A | "Comic Sans detected → immediate quarantine. Province secedes but as a *font*, not territory. Harmless." | slapstick | Quarantine zone around font |
| 5 | **Foundry That Casts The Final Draft** | 120P, 30CP, 15A | "Casts glyphs of The Final Draft. All Imperium units gain +2 attack (typography is weapon). Font changes impossible." | surreal | Golden glyphs floating |

### 5. Negative Space Plaza (Tier 2) — *The Space Between Things*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Wind Through Nothing Conductor** | 25P | "Wind plays music through emptiness. +2 patience/tick. Enemy units crossing: must hum along (-1 attack)." | surreal | Wind visible as lines |
| 2 | **Mime Emptiness Troupe** | 40P, 5A, 2CP | "Mimes demonstrate emptiness professionally. Enemy units: 20% chance to mime instead of attack." | slapstick | Mimes in plaza |
| 3 | **Vandalism Prevention Aura** | 55P, 10A | "Filling plaza = vandalism. Enemy buildings cannot be placed adjacent. Your buildings gain +1 Style from emptiness." | deadpan | Invisible barrier |
| 4 | **Apology Compulsion Field** | 70P, 15A, 5CP | "Enemy units crossing must write apology. Apology generates +1 approvals. They comply politely." | surreal | Floating apology notes |
| 5 | **Plaza That Is The Composition** | 100P, 30A, 15CP | "The plaza *is* the composition. All Imperium territory gains +10 Style. Enemy units in territory: -50% attack." | surreal | Territory becoming minimal |

### 6. Pantone Refinery (Tier 3) — *The Landscape Distillery*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Terrain Repaint Wave Accelerator** | 55P, 8A | "Repaint wave 2x faster. Rubber Jungle trees request transfer. +2 reality_integrity/tick from compliance." | surreal | Color wave speeding |
| 2 | **Colour Bleed Containment** | 70P, 12A, 5CP | "Bleed contained to 3 tiles. Horizon blushes only on command. Enemy off-brand camouflage: -3 defence." | deadpan | Sharp color boundaries |
| 3 | **Approved Palette Enforcement** | 90P, 18A | "All terrain in 4 tiles matches palette *exactly*. Enemy units on wrong colour: take 2 damage/tick." | surreal | Terrain snapping to grid |
| 4 | **Sunrise Contract Negotiation** | 110P, 25A, 10CP | "Sun requests contract. Negotiated: warmer tones. +3 paperwork/tick from solar compliance. Sun smaller." | slapstick | Sun signing paper |
| 5 | **Refinery That Is The Palette** | 150P, 40A, 20CP | "The Refinery *is* the palette. Entire map shifts to your colours. Enemy buildings decay 3 HP/tick (embarrassment)." | surreal | World recoloring |

### 7. Apology Cathedral (Tier 3) — *The Building That Apologizes To Attackers*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Bowing Spire Calibration** | 50P, 8A, 3CP | "Spires bow deeper. Repairs 8 HP when attacked. Attackers lose 3 attack from remorse (was 2)." | surreal | Spires bowing |
| 2 | **Floating Note Calligraphy** | 65P, 12A | "Apology notes in perfect calligraphy. Attackers keep notes as mementos. +2 career_points per attack." | deadpan | Notes floating |
| 3 | **Goose Forgiveness Protocol** | 80P, 15A, 5CP | "Apologises to passing geese. Geese become neutral units. Goose honk = +1 patience for all." | slapstick | Geese landing |
| 4 | **Architect Apology Loop** | 100P, 20A, 10CP | "Apologizes to architect mid-construction. Construction speed +50%. Architect visits, weeps, approves." | surreal | Ghost architect |
| 5 | **Cathedral That Is Forgiveness** | 160P, 50A, 25CP | "The Cathedral *is* forgiveness. Enemy units in 5 hexes cannot attack. They leave gifts. Territory gains +20 patience." | surreal | Light of absolution |

### 8. Critique Labyrinth (Tier 3) — *The Feedback Loop Trap*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Circular Walking Optimization** | 45P, 7A | "Prisoners walk 20% faster. Trapped units submit ratings faster. +2 approvals/tick from throughput." | slapstick | Units speed-walking |
| 2 | **Clipboard Thunder Amplifier** | 60P, 12A, 4CP | "Clipboard thunder stuns new entrants. Trap capacity +2 (max 6). Trapped units gain +2 career_points." | surreal | Thunder sound waves |
| 3 | **Exit Sign That Exists** | 75P, 15A | "Exit sign added *and stays*. Trapped units may leave after 3 ratings. They leave... improved." | deadpan | Exit sign glowing |
| 4 | **Suggestion Box That Reads** | 90P, 20A, 5CP | "Box reads forms aloud. Forms improve themselves. Trapped units emerge with +1 random stat permanently." | surreal | Box glowing, forms flying |
| 5 | **Labyrinth That Critiques Itself** | 140P, 40A, 20CP | "The Labyrinth critiques its own design. All Imperium buildings gain +15% Style. Enemy units avoid it instinctively." | surreal | Maze rewriting itself |

### 9. Render Farm of the Gods (Tier 3) — *The Sunrise Perfectionist*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Progressive Scan Acceleration** | 60P, 10A, 5RI | "Scan 3x faster. Pixel sweat reduced. +15 Style/tick. Sunrise asks for smaller role (granted)." | surreal | Scan lines racing |
| 2 | **Pixel Sweat Cooling** | 80P, 15A | "Pixels no longer sweat. Render quality +25%. Every 5th render improves terrain permanently." | deadpan | Cooling fans on pixels |
| 3 | **Sunrise Contract Lawyer** | 100P, 20A, 10CP | "Sun's lawyer negotiates. Sun gets residuals. +5 reality_integrity/tick. Sunrise is 'honest' 100%." | slapstick | Tiny lawyer at sun |
| 4 | **Fourteen Thousand Frame Cache** | 120P, 30A, 15RI | "Caches 14,000 sunrises. Terrain improvements every render. Map edge renders in real-time." | surreal | Frame counter |
| 5 | **Farm That Renders Reality** | 200P, 60A, 30CP | "The Farm *renders* reality. You choose the sunrise. Entire map gains +50 Style. Enemy terrain becomes 'ugly'." | surreal | World re-rendering |

### 10. Gallery of Unanimous Approval (Tier 3) — *The Capstone of Taste*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Unanimous Nod Storm Intensifier** | 70P, 12A, 5CP | "Nod storm 3x density. Highest-Style building counts as 3x for combat buffs. Minutes: fiction bestseller." | surreal | Nod particles storm |
| 2 | **Frame Flash Re-Renderer** | 90P, 18A | "Opinions re-rendered in 0.1s. Units with unapproved opinions: quietly corrected. +3 career_points/tick." | deadpan | Frames flashing |
| 3 | **Gift Shop Bestseller Royalties** | 110P, 25A, 10CP | "Minutes sell in gift shop. +10 paperwork/tick. Visitors leave with approved opinions implanted." | slapstick | Books flying |
| 4 | **Corridor of Unified Judgement** | 130P, 30A, 15CP | "All judgement flows through one corridor. Ministry + Gallery = double Style. Enemy decisions invalidated." | surreal | Corridor of light |
| 5 | **Gallery That Approves The World** | 200P, 60A, 30CP | "The Gallery *approves* the world. All Imperium units: +50% stats. Enemy units: re-rendered as 'approved' (join you)." | surreal | World gaining golden frame |

---

## FACTION 4: SYNERGY SYNDICATE
*Theme: Fusion/merger, alignment, rightsizing, ideation, cross-functional, synergy cascade*

### 1. Ideation Hub (Tier 1) — *The Brainstorming Engine*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Sticky Note Eruption Control** | 18P | "+2 paperwork/tick. Notes erupt in organized patterns. Alignment required before each colour." | deadpan | Notes in grids |
| 2 | **Violent Nodding Synchronization** | 30P, 4A | "Nodding so violent it generates kinetic energy. +1 approvals/tick. Neck braces issued." | slapstick | Heads nodding blur |
| 3 | **Single Hand Writing Detection** | 40P, 6A, 2CP | "Detects if one person writes all notes. If so: output ×3 (they're *very* aligned). The hand is promoted." | surreal | One glowing hand |
| 4 | **Standing Circle Expansion** | 55P, 10A | "Circle expands to 12. More ideas, same alignment. +3 paperwork/tick. Promotion rate increases." | deadpan | Circle growing |
| 5 | **Hub That Ideates Itself** | 90P, 25A, 10CP | "The Hub generates ideas about itself. Self-referential loop: +10 paperwork/tick. The Hub is its own associate." | surreal | Hub writing on itself |

### 2. Alignment Chapel (Tier 1) — *The Merger Circle*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Merge Shudder Dampener** | 22P, 3Patience | "Shudder less violent. Units fuse 20% faster. Patience cost -1. Shared blink is now a feature." | slapstick | Smooth merge |
| 2 | **Single Spine Reinforcement** | 35P, 6Patience, 2A | "Fused units share one reinforced spine. +30% HP. Cannot separate until meeting ends (never)." | surreal | Spine glowing |
| 3 | **Consensus Accelerator** | 50P, 10Patience | "Consensus reached in 1 tick instead of 3. Meeting still never ends, but *starts* faster." | deadpan | Timer at 0 |
| 4 | **Wandering Alignment Trap** | 65P, 15Patience, 5A | "Any unit wandering in fuses with nearest ally. Enemy units: fuse with each other (confusion)." | surreal | Circle pulling units |
| 5 | **Chapel That Aligns The World** | 100P, 30Patience, 15A | "All units in territory auto-align each tick. No patience cost. The meeting *is* the territory." | surreal | Territory lines merging |

### 3. Consensus Watercooler (Tier 1) — *The Silent Refresher*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Synchronized Sip Perfection** | 12P | "Sip perfectly synchronized. +2 patience/tick. Small talk loop optimized: 0 words, maximum refreshment." | slapstick | Perfect sip arcs |
| 2 | **Nod Chain Reaction** | 20P, 3A | "One nod triggers infinite nod chain. +3 patience/tick. Nobody speaks, everyone agrees." | deadpan | Nod wave |
| 3 | **Mandatory Refreshment Enforcement** | 30P, 6A, 2CP | "Units in 2 hexes forced to drink. Even enemies. Refreshed enemies: -2 attack (too relaxed to fight)." | surreal | Enemies drinking |
| 4 | **Bottleneck Morale Dissolver** | 40P, 10A | "Dissolves morale bottlenecks in 3 hexes. Production buildings: +15% output. Watercooler is the keystone." | deadpan | Flow particles |
| 5 | **Watercooler That Is Consensus** | 70P, 20A, 10CP | "The Watercooler *is* consensus. All units in territory permanently aligned. Patience never drains." | surreal | Water glowing |

### 4. Deliverables Foundry (Tier 2) — *The Idea Press*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---||
| 1 | **Rhythmic Stamping Optimization** | 35P, 5S | "Stamping rhythm matches composite heartbeats. +3 paperwork/tick. Celebratory shout harmonized." | deadpan | Stamps in rhythm |
| 2 | **Conveyor Hum Resonance** | 50P, 8S, 3A | "Conveyor hum aligns with nearby composites. Each composite: +2 output. Hum is the alignment." | surreal | Hum visible waves |
| 3 | **Quality Control Self-Merge** | 65P, 12S | "QC worker merges with producer. One worker, two roles. Output ×2. Worker argues with self." | slapstick | Worker splitting |
| 4 | **Unaligned Idea Incinerator** | 80P, 15S, 5A | "Burns unaligned ideas for +5 paperwork. The ash fertilizes aligned ideas. Efficiency: inspiring." | surreal | Ash to flowers |
| 5 | **Foundry That Delivers Itself** | 130P, 35S, 15A | "The Foundry delivers itself as a deliverable. All composites in territory: +50% stats. Self-delivered." | surreal | Building on conveyor |

### 5. Rightsizing Shredder (Tier 2) — *The Empowerment Engine*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Grinding Roar Harmonization** | 45P, 8A | "Roar tuned to C-major. Confetti of badges forms art. Morale buff +25%. Survivors applaud in key." | slapstick | Musical confetti |
| 2 | **Wellness Door Expansion** | 60P, 12A, 5CP | "Door marked 'Wellness' now fits 4 units at once. Paperwork refund +50%. Liberation accelerated." | deadpan | Wider door |
| 3 | **Confetti Badge Recycling** | 75P, 15A | "Badges recycled into new hires. New hires pre-aligned. +2 composites/tick from shredder output." | surreal | Badges → units |
| 4 | **Relieved Applause Amplifier** | 90P, 20A, 10CP | "Applause so relieved it heals nearby units 5 HP/tick. Survivors *feel* empowered. It's contagious." | surreal | Applause waves |
| 5 | **Shredder That Rightsizes Itself** | 140P, 40A, 20CP | "Shredder shreds its own middle management. Becomes leaner, faster. Output ×3. No survivors needed." | surreal | Shredder shrinking |

### 6. Stakeholder Silo (Tier 2) — *The Buy-In Battery*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Sealed Hatch Pressure Gauge** | 30P | "Gauge shows buy-in pressure. Prevents explosion. Adjacent departments: info blocked 50% more." | deadpan | Gauge needle |
| 2 | **Muffled Agreement Clarifier** | 45P, 6A | "Agreements clarified before sealing. Stored buy-in quality +30%. Retrieval (rare) yields +5 approvals." | surreal | Hatch whispering |
| 3 | **Department Boundary Fortification** | 60P, 10A, 3CP | "Boundaries so fortified info *cannot* cross. Composites on each side: +20% stats (isolated focus)." | deadpan | Wall thickening |
| 4 | **Valuable Input Generator** | 75P, 15A | "Generates 'extremely valuable' input automatically. +3 approvals/tick. Input never retrieved, always valued." | surreal | Input glowing |
| 5 | **Silo That Stakeholds Itself** | 110P, 30A, 15CP | "The Silo becomes a stakeholder. Holds buy-in for entire territory. All composites: +1 free merge/tick." | surreal | Silo pulsing |

### 7. Paradigm Incubator (Tier 3) — *The Maturation Chamber*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Glowing Buzzword Filter** | 60P, 15A | "Filters buzzwords: only 'synergy', 'alignment', 'paradigm' pass. Composites mature 2x faster. Title inflation +2." | surreal | Buzzwords glowing |
| 2 | **Title Inflation Stabilizer** | 80P, 20A, 10CP | "Titles inflate but stabilize at 'Senior Principal Lead'. Forced perspective: units look 50% larger." | slapstick | Units growing |
| 3 | **Professional Development Accelerator** | 100P, 30A | "Composites develop extra head in 1 tick (was 3). New title: 'Self-Managing Matrix'. Extra head nods." | surreal | Head growing |
| 4 | **Composite of Composite Detector** | 120P, 40A, 15CP | "Detects meta-composites. Grants them 'Director' badge. Directors command 3 composites. Recursion acknowledged." | deadpan | Badge appearing |
| 5 | **Incubator That Paradigms Itself** | 180P, 60A, 30CP | "The Incubator shifts paradigm every tick. All composites in territory gain new ability each era. The paradigm *is* the shift." | surreal | Building shifting |

### 8. Vertical Integration Stack (Tier 3) — *The Middle Management Wall*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Floor Rise Velocity** | 55P, 10S | "Floors rise 50% faster. Elevator ding synchronized. Enemy units: +3 floors to climb per hex." | slapstick | Floors stacking |
| 2 | **Confused Corridor Mapper** | 70P, 15S, 5A | "Corridors map themselves incorrectly. Enemy units lost for 10s. Friendly units: shortcuts appear." | surreal | Map rewriting |
| 3 | **Middle Management Density** | 90P, 20S | "Each floor: 20 middle managers. Enemy advances: -1 movement per floor. Managers file reports on enemy." | deadpan | Manager particles |
| 4 | **Promotion Assumption Field** | 110P, 30S, 10A | "Enemy units entering ground floor: assumed promoted. They stop attacking, start managing. Never leave." | surreal | Enemies in suits |
| 5 | **Stack That Integrates Vertically** | 160P, 50S, 25A | "The Stack *is* the organization. No ground floor. Enemy units spawn *inside* at top floor, already managed." | surreal | No ground visible |

### 9. Synergy Matrix Lab (Tier 3) — *The Advanced Merger Facility*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Merge Glow Stabilization** | 70P, 20A | "Glow stable. Composites refine into matrices with 3 abilities (was 2). Organ sound harmonized." | surreal | Steady glow |
| 2 | **Extra Head Standardization** | 90P, 30A, 10CP | "All matrices get standardized extra head. Heads share one brain. New ability: 'Consensus Beam'." | slapstick | Uniform heads |
| 3 | **Composite of Composite Assembly Line** | 110P, 40A, 15CP | "Automates meta-mergers. Produces 1 Director/tick. Directors shaped like committees (they are)." | surreal | Assembly line |
| 4 | **Advanced Matrix Ability Unlock** | 130P, 50A, 20CP | "Unlocks 'Restructuring': matrix splits into 3 specialists on death. Each specialist: 40% stats, new ability." | deadpan | Splitting animation |
| 5 | **Lab That Synergizes Itself** | 200P, 80A, 40CP | "The Lab merges with its own output. Becomes a Mega-Matrix. Territory: all units auto-merge optimally." | surreal | Building becoming unit |

### 10. The Quarterly Offsite (Tier 4) — *The Meeting That Breathes*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Chair Arrhythmia Pacemaker** | 110P, 30A, 10Patience | "Chairs beat in rhythm. Meeting develops pulse. Approvals +5/tick. Pulse audible in 5 hexes." | surreal | Chairs pulsing |
| 2 | **Breathing Wall Insulation** | 150P, 40A, 20Patience | "Walls breathe less loudly. Reality_integrity drain -50%. Caterers no longer get lost in walls." | slapstick | Walls breathing |
| 3 | **Caterer Navigation System** | 180P, 50A | "Caterers find meeting instantly. Food quality: approvals +8/tick. Meeting digests food as paperwork." | deadpan | Caterers glowing |
| 4 | **Good Quarter Manifestation** | 220P, 60A, 30Patience | "On good quarters: meeting gets badge, salary, votes. Badge grants +10% stats to all territory units." | surreal | Badge floating |
| 5 | **Offsite That Quarters The Year** | 300P, 100A, 50Patience | "The Offsite *is* the quarter. Time measured in offsites. All alignment instant. Reality_integrity: -10/era (worth it)." | surreal | Calendar rewriting |

---

## FACTION 5: REVISIONIST COLLECTIVE
*Theme: Retconning, editions, history rewriting, footnotes, preemptive apologies, capital relocation*

### 1. Ministry of Current Editions (Tier 1) — *The Daily Publisher*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Comma-Based Edition Trigger** | 20P, 2A | "Single comma triggers new edition. +2 paperwork/tick per edition. Readers issued corrected memories." | deadpan | Comma detector |
| 2 | **Draft Declaration Accelerator** | 35P, 5A | "Yesterday's edition declared draft in 1 tick (was 3). Edition number ticks up visibly. Clerks deny earlier versions faster." | slapstick | Edition counter speed |
| 3 | **Storage Where Nobody Cites** | 50P, 8A, 3CP | "Older editions stored in non-Euclidean shelves. Cannot be cited. +3 approvals/tick from un-citeability." | surreal | Shelves sliding |
| 4 | **Six AM Publication Ritual** | 65P, 12A | "New edition every 6 AM exactly. Dawn broadcast: +2 career_points/tick. Memory correction forms auto-filled." | deadpan | Dawn light on pages |
| 5 | **Ministry That Is The Current Edition** | 100P, 30A, 15CP | "The Ministry *is* the Current Edition. All territory uses latest edition. Enemy units: memories corrected to your version." | surreal | Building = edition |

### 2. Archive of Revised Yesterdays (Tier 1) — *The Damage Undoer*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Ink Blot Reversal Precision** | 18P, 1RI | "Reverses 4 damage/tick (was 3). 'Printing error' description now includes footnote. Guard forgets attack faster." | surreal | Ink un-blotting |
| 2 | **Shelves Slide Into Yesterday** | 30P, 4RI, 2A | "Shelves slide to reveal yesterday. Undo applies to 2 buildings/tick. Librarians avoid 'Tuesdays, withdrawn'." | deadpan | Shelves moving |
| 3 | **Withdrawn Tuesday Recovery** | 45P, 8RI | "Recovers 1 withdrawn Tuesday/era. Restored Tuesday: +2 movement for units. Nobody notices it returned." | surreal | Tuesday card fluttering |
| 4 | **Memory Correction Form Automation** | 60P, 12RI, 5A | "Forms auto-fill for corrected memories. Units healed: +5 HP, believe they were never hurt. Patience +3." | slapstick | Forms flying |
| 5 | **Archive That Revises The Present** | 90P, 25RI, 10A | "The Archive revises *now*. Damage undone before it happens. Friendly buildings: invulnerable for 1 tick/era." | surreal | Time stuttering |

### 3. Correction Press (Tier 2) — *The Headline Changer*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Mid-Print Headline Change** | 35P, 4A | "Headlines change mid-print. Ink refuses to dry (feature). Retcon abilities: range +1 hex. +2 career_points/tick." | slapstick | Headlines shifting |
| 2 | **Ink Dryness Negotiation** | 50P, 8A, 3CP | "Ink agrees to dry on Tuesdays only. Press runs faster. +3 paperwork/tick. Ink requests slower schedule (denied)." | deadpan | Ink negotiating |
| 3 | **Disproved Edition Auto-Reprint** | 65P, 12A | "Disproved editions reprinted before ink dry. Edition → disproved → reprinted in 1 tick. Loop generates +5 paperwork." | surreal | Loop visible |
| 4 | **Retcon Ability: Casualty Reclassification** | 80P, 18A, 5CP | "Unlocks: reclassify casualties as 'draft material'. Lost units return at 50% HP. Costs 1 reality_integrity." | deadpan | Casualty forms changing |
| 5 | **Press That Corrects Reality** | 120P, 35A, 15CP | "The Press *corrects* reality. Spend 20 paperwork: undo any 1 event last 3 turns. Reality_integrity -5 per use." | surreal | Reality rewriting |

### 4. Footnote Foundry (Tier 2) — *The Citation Forge*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Superscript Pop Velocity** | 30P, 3CP | "Superscripts pop 2x faster. +2 defence for cited units. Brackets multiply: each citation spawns 2 sub-citations." | surreal | Superscripts popping |
| 2 | **Page Numbers Argument Resolution** | 45P, 6CP, 2A | "Page numbers stop arguing. Footnote 9,001 proves 9,000 and 9,002 exist. +3 career_points/tick. Evidence robust." | deadpan | Numbers aligning |
| 3 | **Active Citation Shield** | 60P, 10CP | "Units with active citation: +3 defence, +1 paperwork/tick. Citation costs 1 reality_integrity (worth it)." | surreal | Citation shield |
| 4 | **Robust Evidentiary Structure** | 75P, 15CP, 5A | "Citation circle (47→48→47) recognized as 'robust'. All cited units: +20% HP. Enemies cannot target citations." | surreal | Circle glowing |
| 5 | **Foundry That Footnotes Itself** | 110P, 30CP, 15A | "The Foundry footnotes its own output. Every paperwork gain generates citation. Reality_integrity: -2/tick, but paperwork ×3." | surreal | Self-footnoting |

### 5. Chronology Court (Tier 2) — *The Dispute Resolver*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Gavel Strike Calendar Fly** | 40P, 6A | "Gavel strikes: calendar pages fly. Enemy units in range: -2 attack (uncertain of date). Witness forgets testimony." | slapstick | Pages flying |
| 2 | **Newest Edition Citation Priority** | 55P, 10A, 3CP | "Disputes resolved by whoever cites newest edition. Your editions always newest. Enemy attacks: 30% chance to target wrong turn." | deadpan | Edition comparison |
| 3 | **Adjournment To Last Week** | 70P, 15A | "Proceedings adjourned to last week. Enemy units in 3 hexes: sent to last week's position. They arrive confused." | surreal | Units time-traveling |
| 4 | **Verdict That Never Comes** | 85P, 20A, 5CP | "No verdict ever. Building generates +4 approvals/tick from perpetual proceedings. Enemy certainty: -50%." | surreal | Empty verdict stand |
| 5 | **Court That Chronologizes The Enemy** | 130P, 40A, 20CP | "The Court writes enemy's history. Enemy units: history rewritten as 'always allied'. 20% chance to defect/tick." | surreal | Enemy history books |

### 6. Retroactive Barracks (Tier 2) — *The Pre-Veteran Producer*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Boot Prints Backwards Optimization** | 35P, 4A | "Boot prints appear backwards more efficiently. New units: 6 XP (was 4). Service record from war in 3 turns." | slapstick | Backwards prints |
| 2 | **Roll Call Answers Early** | 50P, 8A, 2CP | "Roll call answers before names called. Units produced: +2 XP, medals pre-attached. Medal for campaign in 5 turns." | surreal | Medals floating |
| 3 | **Enlistment Date Ambiguity** | 65P, 12A | "No specific enlistment date. Units exist in all eras simultaneously. Enemy targeting: -30% accuracy (when were they born?)." | deadpan | Date blurred |
| 4 | **Future Campaign Medal Pre-Award** | 80P, 18A, 5CP | "Medals for campaigns 10 turns future. Units take medals *very* seriously. +2 attack, +10 HP (confidence)." | slapstick | Shiny medals |
| 5 | **Barracks That Retroactively Exists** | 120P, 35A, 15CP | "The Barracks *was always here*. Units spawn already deployed. Production instant. Archive gives them past before uniform." | surreal | Building phasing |

### 7. Museum of Things That Never Happened (Tier 3) — *The Defeat Exhibit*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Enemy Reading Compulsion** | 55P, 10CP | "Enemy units viewing defeat exhibit: must read plaques. -3 attack (was 2). Plaques rewrite themselves to be worse." | surreal | Enemies reading |
| 2 | **Plaque Self-Rewrite Acceleration** | 70P, 15CP, 5A | "Plaques rewrite in real-time. Captured territory displayed as 'always yours'. Guide smiles 20% more." | deadpan | Plaques shifting |
| 3 | **Diorama Of Current Battle** | 90P, 20CP | "Diorama shows battle *currently fought*. Smoke late (curator apologizes). Enemy units: -2 defence (see themselves losing)." | surreal | Live diorama |
| 4 | **Historical Accuracy Enforcement** | 110P, 30CP, 10A | "Exhibits historically accurate *by decree*. Enemy defeats displayed as your victories. Territory: always yours." | deadpan | Exhibits changing |
| 5 | **Museum That Never Happened** | 160P, 50CP, 25A | "The Museum *never happened*. But its exhibits are real. Enemy territory displayed as yours. They believe it." | surreal | Museum phasing |

### 8. Index of Forgotten Tuesdays (Tier 3) — *The Day Storage*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Calendar Hiccup Stabilization** | 50P, 8RI | "Hiccup stabilized. 412 Tuesdays accessible. Units remembering nothing: +3 movement (was 2). Alphabetical order enforced." | surreal | Calendar steady |
| 2 | **Day Card Flutter Control** | 65P, 12RI, 5A | "Day cards flutter on command. Restore 1 Tuesday/era for 2 approvals (was 3). Nobody notices the extra day." | deadpan | Cards controlled |
| 3 | **Overlap Prevention Field** | 80P, 18RI | "Missing days stored at territory edge. No overlap. Your units: +2 movement on restored days. Enemy Tuesdays: deleted." | surreal | Edge storage |
| 4 | **Tuesday Memory Implant** | 100P, 25RI, 10CP | "Implant Tuesday memories in enemy units. They remember a Tuesday that wasn't there. Confusion: -2 attack, -1 move." | slapstick | Memory implants |
| 5 | **Index That Forgets Itself** | 140P, 40RI, 20CP | "The Index forgets it exists. All Tuesdays restored globally. Your units: +50% stats on Tuesdays. Enemy Tuesdays: never existed." | surreal | Index vanishing |

### 9. Department of Preemptive Apologies (Tier 3) — *The Future Regret Office*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Envelope Float Optimization** | 45P, 8A | "Envelopes float faster. Apologies for future actions: enemy -2 damage for 3 turns (was 2 turns, -1). Clerk winces less." | deadpan | Envelopes streaming |
| 2 | **Enemy Weapon Lowering Protocol** | 60P, 12A, 5CP | "Enemy units lower weapons *politely* when receiving apology. -3 damage, they bow. Apology binding retroactively." | surreal | Enemies bowing |
| 3 | **Next Spring Draft Completion** | 75P, 18A | "Draft for next spring's atrocity complete. Warm note ready. +3 patience/tick. Apologies cover 2 future eras." | slapstick | Draft glowing |
| 4 | **Retroactive Binding Acceleration** | 90P, 25A, 10CP | "Apology binds *instantly* after action. Action occurs → apology exists before. Enemy damage: -50% for that action." | surreal | Time binding |
| 5 | **Department That Apologizes For Existence** | 140P, 50A, 25CP | "The Department apologizes for existing. Enemy units: cannot attack (too polite). Territory: +20 patience, all actions pre-forgiven." | surreal | Department bowing |

### 10. Perpetual Erratum (Tier 3) — *The Self-Correcting Correction*
| # | Upgrade Name | Cost | Effects Prose | Tone | Visual Hook |
|---|---|---|---|---|---|
| 1 | **Notice Nail-Amend Cycle** | 60P, 10RI | "Notice nailed → amended → amended again. Cycle 3x faster. Amend 1 own order/turn. Capture speed +15% on corrected tiles." | deadpan | Notices cycling |
| 2 | **Erratum Corrects Edition Loop** | 80P, 15RI, 8A | "Erratum corrects edition → edition corrects erratum → erratum corrects edition. Construction date revised 50×/day." | surreal | Loop visible |
| 3 | **Capture Speed History Bonus** | 100P, 25RI | "Tiles with corrected history: capture speed +25%. History corrected by Erratum counts double. Past is pliable." | surreal | Tiles glowing |
| 4 | **Self-Amending Construction Date** | 120P, 35RI, 15A | "Building's own date revised 100×/day. Existed yesterday, exists tomorrow, exists *before built*. +10 paperwork/tick." | deadpan | Date blurring |
| 5 | **Erratum That Erratums The World** | 200P, 70RI, 35A | "The Erratum corrects the world. Spend 50 paperwork: rewrite any 1 tile's history. Reality_integrity -10. The world is a draft." | surreal | World rewriting |

---

## IMPLEMENTATION NOTES

### JSON Structure for Upgrades
Add `"upgrades"` array to each building object:
```json
"upgrades": [
  {
    "id": "upgrade_id",
    "name": "Upgrade Name",
    "tier": 1,
    "cost": { "paperwork": 20, "stamps": 2 },
    "effects": ["Prose effect 1", "Prose effect 2"],
    "animation_hooks": ["hook1", "hook2"],
    "tone": "deadpan|slapstick|surreal",
    "lore": "Flavor text"
  }
  // ... 4 more
]
```

### Cost Scaling Guidelines
- Tier 1 buildings: 10-50 paperwork, 0-10 stamps/approvals
- Tier 2 buildings: 30-100 paperwork, 5-20 stamps/approvals, 0-5 career_points
- Tier 3 buildings: 60-200 paperwork, 10-50 stamps/approvals, 5-15 career_points
- Tier 4 buildings: 100-300 paperwork, 20-80 approvals, 10-25 patience/career_points
- Reality_integrity costs for Revisionist/Aesthetic surreal upgrades

### Effect Prose Patterns (must parse in effect_schema.gd)
- Resource gains: `"+N paperwork/tick"`, `"+N approvals/tick"`
- Enemy costs: `"Enemy actions cost +N paperwork"`, `"Enemy units lose N attack"`
- Auras: `"Within N hexes..."`, `"Aura: ..."`
- Chance: `"N% chance/tick to become X"`
- Decay: `"N% of stored X becomes outdated each tick"`
- Conversion: `"N% chance/tick to become auditor"`
- Duration: `"for N seconds/turns/eras"`

### Visual Hooks
Map to existing `animation_hooks` patterns:
- `slapstick_*`: physical comedy (bouncing, spinning, falling)
- `surreal_*`: impossible geometry, glowing, phasing
- `deadpan_*`: procedural, bureaucratic animations

### Validation
Run `python3 tests/validate_content.py` after adding upgrades to ensure:
- All IDs unique within faction
- Cost/produces keys valid
- Effects prose parses
- Tone ∈ {deadpan, slapstick, surreal}
- Lore non-empty