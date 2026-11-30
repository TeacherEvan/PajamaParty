```agentplan
@META id=BP-2026-1129-01|repo=Prince Parody|head=unknown|branch=none
@STACK gdscript+python|none|godot-headless+pytest|manual
@GATE build=godot-4 --headless --path godot --editor --quit|test=python3 tests/validate_content.py|lint=godot-4 --headless --path godot --quit-after 120|types=godot-4 --headless --path godot --editor --quit
@ENTRY main scene is scenes/map.tscn|godot/scenes/map.tscn
@FACT F1 Content validator PASS: 16 files, 10938 checks, 0 errors|tests/validate_content.py:exit=0
@FACT F2 Both Godot 4.7.2 and 4.3 headless clean: MAP radius=16 tiles=817|godot-4 --headless --path godot --quit-after 120:grep MAP
@FACT F3 All 5 runtime QA gates PASS: check_glb, check_mimicry, check_absurdity, check_wildlife, check_animation|res://tools/check_*.gd
@FACT F4 Unit scaling issue: units scaled by width (0.30 BU) read as tiny specks/poles|godot/render/glb_assets.gd:_scale_instance
@FACT F5 Only Hegemony + Cargo Cult kits instanced; heroes, boss, props, 8 buildings/faction missing|godot/scenes/map.gd:_instance_building
@FACT F6 Only 2/5 factions playable; era gates + agenda deck not wired|godot/ui/dashboard.gd + autoload
@FACT F7 Data + GLB paths live outside godot/; export needs bundle-aware paths|godot/autoload/faction_database.gd:_content_path
@FACT F8 docs/README.md stale (says "in progress"); CHANGELOG.md + root README.md current|docs/README.md
@RISK R1 Scaling fix affects all unit/building visuals; verify with capture_closeup|blast=wide
@RISK R2 Art swap changes map.gd spawn logic; could break unit/building placement|blast=narrow
@RISK R3 Faction selector + era/agenda is new UI flow; needs dashboard integration|blast=narrow
@RISK R4 Path changes for export affect content loading; must re-run validator|blast=wide
@RISK R5 Doc update is safe, no code impact|blast=narrow
@GAP G1 Unit height/size reference for proper scaling|conf=med|checked=godot/render/glb_assets.gd
@GAP G2 Era progression rules from GDD §5-7 not yet coded|conf=high|checked=docs/design/prince-parody-gdd.md
@GAP G3 Agenda card mechanics not implemented|conf=high|checked=data/factions/*.json
@DONE D1 Hegemony kit (39 GLBs) + Cargo Cult kit (33 GLBs) built and verified|blender/exports/gltf/
@DONE D2 Absurdity Annex (12 events) integrated into codex draw pool|data/reference/absurdity_annex.json
@DONE D3 Mimicry sim (rehearsal, decoys, shrine, Fax Oracle) verified end-to-end|godot/sim/mimicry.gd
@DONE D4 Wildlife kit (19 GLBs) + animation kit (16 GLBs) built|blender/exports/gltf/
@BAN godot/project.godot|.godot/|blender/__pycache__/|*.uid

@JOB J1 [X] scope=godot/render|goal=Fix unit scaling: scale by height or increase base size in _scale_instance(); verify with capture_closeup.gd|needs=F4,G1|gate=DISPLAY=:0 godot-4 --path godot --script res://tools/capture_closeup.gd
@JOB J2 [X] scope=godot/scenes|goal=Broaden art swap: instance heroes, boss, props, 8 remaining buildings per faction from data in _instance_building()/_spawn_units()|needs=F5|gate=python3 tests/validate_content.py && godot-4 --headless --path godot --quit-after 60
@JOB J3 [X] scope=godot/ui|goal=Wire faction selector + era gates + agenda deck: extend dashboard.gd with faction select screen, era progression, agenda draw|needs=F6,G2,G3|gate=godot-4 --headless --path godot --quit-after 60
@JOB J4 [X] scope=godot/autoload|goal=Export bundling: make _content_path() and kit_root() bundle-aware (res://data/ + res://gltf/)|needs=F7|gate=python3 tests/validate_content.py && godot-4 --headless --path godot --editor --quit
@JOB J5 [X] scope=docs|goal=Refresh docs/README.md to match current delivered state|needs=F8|gate=cat docs/README.md
@SEQ J1 par J2
@SEQ J3 par J4
@SEQ J5
@JOB J6 [X] scope=godot/scenes|goal=Wire dashboard.faction_selected signal to map.gd for full 5-faction swap: extend _swap_faction(faction_id) to accept all 5 faction IDs, update _art_token, connect signal in _instance_dashboard()|needs=F5,F6|gate=godot-4 --headless --path godot --quit-after 60
@JOB J7 [X] scope=godot/autoload|goal=Implement EraSystem.gd + AgendaSystem.gd autoloads: era unlock conditions (GDD §5: population/paperwork/reality thresholds), 50 agenda card effects (10 per faction × 5), persist via MetaProgress|needs=F6,G2,G3|gate=godot-4 --headless --path godot --quit-after 60
@SEQ J6 par J7
@EXIT all JOB=[X] && GATE(test)=0 && GATE(build)=0
```