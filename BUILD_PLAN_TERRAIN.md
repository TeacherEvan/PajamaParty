```agentplan
@META id=BP-2026-1130-TERRAIN|repo=Prince Parody|head=unknown|branch=none
@STACK gdscript+python|none|godot-headless+pytest|manual
@GATE build=godot-4 --headless --path godot --editor --quit|test=python3 tests/validate_content.py|lint=godot-4 --headless --path godot --quit-after 60
@FACT F1 Terrain: 5 biomes, 817 hexes, 1 GLB per biome (HEX_<biome>_01.glb) via hex_tile.gd|godot/render/hex_tile.gd:113
@FACT F2 Wildlife: 10 creatures, 1 GLB each (WILD_<id>_01.glb), static spawn in _spawn_wildlife|godot/scenes/map.gd:1806
@FACT F3 WorldSystems: Seasons (4), Elements (5), Technologies (12), Missions (12) all data-driven|godot/sim/world_systems.gd
@FACT F4 GLB pipeline: Blender exports in wildlife_kit/ (10 wildlife + 5 season + 5 element GLBs)|blender/exports/gltf/wildlife_kit/
@FACT F5 Biome tiles: kit/ has HEX_<biome>_01.glb for all 5 biomes + 1 variant|blender/exports/gltf/kit/
@RISK R1 Adding biome variants requires Blender pipeline work + new GLB exports|blast=narrow
@RISK R2 Wildlife AI/movement needs sim integration (WorldSystems + map.gd)|blast=narrow
@RISK R3 Seasonal visual changes need hex_tile.gd + WorldSystems coordination|blast=narrow
@GAP G1 No biome tile variants (only _01) — visual repetition across 817 tiles|conf=high|checked=blender/exports/gltf/kit/
@GAP G2 Wildlife is static — no movement, AI, or unit interaction|conf=high|checked=godot/scenes/map.gd:1806
@GAP G3 No seasonal terrain visual changes (color palette unused on GLB tiles)|conf=high|checked=godot/sim/world_systems.gd
@GAP G4 No biome ambient effects (particles, sounds, etc.)|conf=med|checked=godot/render/hex_tile.gd
@BAN godot/project.godot|.godot/|blender/__pycache__/|*.uid

@JOB T1 [X] scope=blender/pipeline|goal=Add biome tile variants: create HEX_<biome>_02.glb, _03.glb for all 5 biomes|needs=F5,G1|gate=ls blender/exports/gltf/kit/HEX_*_02.glb
@JOB T2 [X] scope=godot/render|goal=Random biome variant selection: hex_tile.gd picks random variant (01/02/03) per tile using map_seed|needs=T1|gate=godot-4 --headless --path godot --quit-after 10
@JOB T3 [X] scope=godot/sim|goal=Wildlife AI: Add movement/patrol in world_systems.gd on_tick()|needs=F2,F3,G2|gate=godot-4 --headless --path godot --quit-after 30
@JOB T4 [X] scope=godot/scenes|goal=Wildlife-unit interaction: map.gd handles wildlife attack/retreat, units hunt for drops|needs=T3|gate=godot-4 --headless --path godot --quit-after 30
@JOB T5 [X] scope=godot/render|goal=Seasonal terrain tint: hex_tile.gd reads season from WorldSystems, applies color_modulate|needs=F3,G3|gate=godot-4 --headless --path godot --quit-after 10
@JOB T6 [X] scope=blender/pipeline|goal=Wildlife variants: create WILD_<id>_02.glb for all 10 creatures|needs=F4|gate=ls blender/exports/gltf/wildlife_kit/WILD_*_02.glb
@JOB T7 [X] scope=godot/scenes|goal=Wildlife variant selection: _make_wildlife picks random variant per spawn|needs=T6|gate=godot-4 --headless --path godot --quit-after 10
@JOB T8 [X] scope=godot/render|goal=Biome ambient particles: GPUParticles3D for all 5 biomes|needs=F1,G4|gate=godot-4 --headless --path godot --quit-after 10
@SEQ T1 -> T2
@SEQ T6 -> T7
@SEQ T3 -> T4
@EXIT all JOB=[X] && GATE(test)=0 && GATE(build)=0
```