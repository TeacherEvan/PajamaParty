# Prince Parody — Blender asset pipeline

This folder owns all Blender source art and the scripts that turn it into
Godot-ready glTF 2.0 files. No game logic or content JSON lives here.

## Requirements

* Blender **3.x or 4.x** (both scripts detect renamed glTF exporter arguments).
* The built-in **glTF 2.0** add-on enabled (on by default in current Blender).
* No third-party Python packages.

## Folder layout

```
blender/
├── README.md                  # this file
├── ASSET_MANIFEST.md          # what to model, dimensions, tris, priorities, build order
├── pipeline/
│   ├── export_gltf.py         # batch glTF 2.0 exporter
│   ├── lod_generator.py       # LOD1/LOD2 decimation
│   └── naming_conventions.md  # binding names, scale, origin, axes, rigs, clips
├── sources/                   # hand-authored .blend files (one kit per file)
│   ├── hex.blend
│   ├── buildings.blend
│   ├── units.blend
│   ├── heroes.blend
│   ├── props.blend
│   └── boss.blend
└── exports/
    └── gltf/                  # generated .glb files — Godot reads only this dir
```

`sources/` and `exports/` are created by the modeller; the scripts never
overwrite `.blend` sources (LOD generation edits the in-memory scene only —
save the file yourself if you want to keep LODs in the source).

## Running the scripts headlessly

All commands run from the **repository root**. Arguments for the scripts go
after `--`, because Blender consumes everything before it.

### 1. Generate LODs

```bash
blender -b blender/sources/units.blend \
  -P blender/pipeline/lod_generator.py -- --replace
```

Common flags:

| Flag | Effect |
|---|---|
| `--replace` | Delete and regenerate existing `*_LOD1`/`*_LOD2` objects |
| `--only-selected` | Only decimate selected mesh objects |
| `--ratio1` / `--ratio2` | Override 0.50 / 0.25 decimate ratios |
| `--min-polys N` | Skip meshes below `N` polygons |
| `--dry-run` | Print the plan without touching the scene |

Objects already named `*_LOD0..3` are never used as sources, so the script is
safe to re-run. Materials, transforms, collection membership and custom
properties (including `export_group`) are preserved.

### 2. Export to glTF

```bash
blender -b blender/sources/units.blend \
  -P blender/pipeline/export_gltf.py -- \
  --output-dir blender/exports/gltf --format GLB
```

With no `--output-dir`, the exporter uses `$PRINCE_PARODY_EXPORT_DIR`, then
`<blend dir>/exports/gltf`.

Common flags:

| Flag | Effect |
|---|---|
| `--output-dir DIR` | Destination directory (created if missing) |
| `--format GLB\|GLTF_SEPARATE\|GLTF_EMBEDDED` | Container (default `GLB`) |
| `--tag-key export_group` | Custom property used to group objects |
| `--only-selected` | Tag mode restricted to selected objects |
| `--collections A,B` | Export named collections instead of tag groups |
| `--selected-collections` | Export outliner-selected collections (fallback: collections of selected objects) |
| `--all-collections` | One file per scene collection |
| `--dry-run` | Print planned files and LOD counts only |
| `--report-file PATH` | Also write the printed report to a text file |

Default **tag mode**: objects sharing an `export_group` value become one file;
the value must equal the asset's base name (`HEX_filing_wastes_01`, etc.), so
`HEX_filing_wastes_01.glb` matches the Godot loader. Hidden objects and objects
without the tag are skipped. Modifiers are applied and materials exported.

### 3. Suggested full pass

```bash
for kit in hex buildings units heroes props boss; do
  blender -b blender/sources/${kit}.blend \
    -P blender/pipeline/lod_generator.py -- --replace
  blender -b blender/sources/${kit}.blend \
    -P blender/pipeline/export_gltf.py -- \
      --output-dir blender/exports/gltf --format GLB
done
```

Start with `--dry-run` on both scripts to review counts before writing files.

## In-editor use

Both scripts are also importable modules:

```python
import importlib.util
spec = importlib.util.spec_from_file_location("pp_export", "blender/pipeline/export_gltf.py")
mod = importlib.util.module_from_spec(spec)
spec.loader.exec_module(mod)
mod.main(["--dry-run"])   # pass argv explicitly; no need for Blender's --
```

Nothing runs on import except definitions; the `if __name__ == "__main__":`
guard triggers only under `-P`.

## How Godot consumes the exports

* Godot 4 imports each `.glb` as a **PackedScene**; node names match Blender
  object names, and animation actions become `Animation` resources named
  `ANIM_<unit>_<clip>`.
* `1 Blender unit = 1 Godot hex radius`; the exporter handles Z-up → Y-up, so
  no rotation is needed in Godot and feet land on `Y = 0`.
* LOD siblings (`NAME`, `NAME_LOD1`, `NAME_LOD2`) are exported together; the
  entity script swaps visibility by camera distance.
* Collision is authored in Godot as simple shapes, never exported from Blender.
* See `pipeline/naming_conventions.md` §8 for import details and
  `ASSET_MANIFEST.md` for per-asset budgets and build order.

## Syntax validation (no Blender needed)

```bash
python3 -m py_compile blender/pipeline/export_gltf.py blender/pipeline/lod_generator.py
```

`py_compile` checks syntax only; `import bpy` is intentionally not resolved.
Compiled caches are written under `blender/pipeline/__pycache__/` — delete that
folder if you want a clean tree.

## Troubleshooting

| Symptom | Fix |
|---|---|
| Empty scene / no groups exported | Confirm objects have `export_group` and are not hidden; run with `--dry-run` |
| GLB is 100× wrong size | Apply scale in Blender (`Ctrl-A > Scale`); exports must be `(1,1,1)` |
| Modifiers missing in GLB | Ensure `export_apply` is present (script sets it automatically) |
| Animations missing | Give each action a Fake User and assign it in the NLA/action editor |
| `modifier_apply` fails in background | Make sure the target object is selected and active; the script does this, but a hidden collection can still block it |
| Wrong operator argument | Blender version mismatch — the script picks aliases via RNA; check `--help` output for your version |
