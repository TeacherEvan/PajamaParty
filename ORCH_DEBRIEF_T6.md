# ORCH_DEBRIEF_T6 — Wildlife Variants (_02)

## Summary
Successfully created **10 wildlife variant GLBs** (`WILD_<id>_02.glb`) with LODs for all 10 creatures defined in `data/reference/wildlife.json`.

## Files Created
| Creature | GLB File | Size (bytes) | LODs |
|----------|----------|--------------|------|
| Stamp Golem Herd | `WILD_stamp_golem_herd_02.glb` | 58,488 | 3 (LOD0/LOD1/LOD2) |
| Fax Swarm | `WILD_fax_swarm_02.glb` | 39,368 | 3 |
| Meeting Minotaur | `WILD_meeting_minotaur_02.glb` | 27,344 | 3 |
| Coffee Machine Beast | `WILD_coffee_machine_beast_02.glb` | 31,804 | 3 |
| Paper Moth | `WILD_paper_moth_02.glb` | 19,560 | 3 |
| Ink Slug | `WILD_ink_slug_02.glb` | 106,780 | 3 |
| Rubber Chicken | `WILD_rubber_chicken_02.glb` | 121,024 | 3 |
| Filing Cabinet Crawler | `WILD_filing_cabinet_crawler_02.glb` | 27,756 | 3 |
| Tuesday Ghost | `WILD_tuesday_ghost_02.glb` | 65,276 | 3 |
| Approval Hound | `WILD_approval_hound_02.glb` | 32,992 | 3 |

**Total: 10 GLBs, 30 LOD meshes (10 × LOD0/LOD1/LOD2)**

## Pipeline Scripts Created
- `blender/pipeline/build_wildlife_variants.py` — Builds _02 variants with distinct poses/arrangements
- `blender/pipeline/build_and_export_wildlife_variants.py` — Combined build + LOD + export runner

## Visual Differences (Variant _02 vs _01)
Each variant uses a distinct pose/arrangement from the _01 base:

| Creature | _02 Variant Description |
|----------|-------------------------|
| Stamp Golem Herd | Defensive circle formation, stamps facing outward around central form stack |
| Fax Swarm | Tight descending spiral with trailing paper sheets |
| Meeting Minotaur | Mid-charge pose, whiteboard raised as shield, floating action items |
| Coffee Machine Beast | Forward tilt, dispensing coffee with steam puffs, offering mug |
| Paper Moth | Wings fully spread flat, landing on floating form with antennae |
| Ink Slug | Swollen body with visible cabinet pressing against side, ink droplets splashing |
| Rubber Chicken | Coiled S-shape strike pose, head raised with stamp in beak |
| Filing Cabinet Crawler | Rearing back on hind legs, drawers extended, front legs raised |
| Tuesday Ghost | Phasing through calendar page, floating date numbers, ethereal tilt |
| Approval Hound | Low sniffing pose, nose to paper trail, tail raised, stamp on snout |

## Technical Compliance
- ✅ **Naming**: `WILD_<token>_02` (snake_case, lowercase, 2-digit variant per `naming_conventions.md` §1)
- ✅ **Scale**: 1 BU = 1 hex radius, Z-up, origin at base (Z=0), scale (1,1,1) applied
- ✅ **export_group**: Set on each source object; LOD generator copies to LOD1/LOD2
- ✅ **LODs**: Generated at 50% (LOD1) and 25% (LOD2) tri ratios via `lod_generator.py`
- ✅ **Collection**: Isolated in `PP_WILDLIFE_VARIANTS_KIT` (re-runnable, non-destructive)
- ✅ **Materials**: Shared palette from `build_wildlife_kit.py` (paper, ink, stamp, resin, metal, bone, meat, glow, frost, warning)
- ✅ **Deterministic**: Fixed seed (424242) for reproducible generation

## Export Verification
```
Files planned/written: 10
Failures: 0
Mode: tag (export_group)
Each GLB contains 3 objects: [_LOD0x1, _LOD1x1, _LOD2x1]
```

## Notes
- Blender 5.3.0 emits harmless "Mesh ... is not valid" warnings during LOD export (degenerate low-poly meshes from aggressive decimation); export succeeds with 0 failures.
- The combined runner script (`build_and_export_wildlife_variants.py`) avoids CLI argument conflicts between multiple `-P` scripts.
- Existing _01 GLBs in `wildlife_kit/` are untouched; new _02 variants coexist alongside them.

## Next Steps
- Godot integration: `godot/render/glb_assets.gd` will auto-detect _02 variants via `export_group` naming
- Wildlife spawning system can now randomly select between _01 and _02 variants for visual variety