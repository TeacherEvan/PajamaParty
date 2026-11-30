# ORCH_DEBRIEF_J1

## Files Changed
- `godot/render/glb_assets.gd`

## Changes Made
1. Modified `scaled_model()` to accept an optional `target_height` parameter (default 0.0). When `target_height > 0`, the function scales the model by its height (Y extent) instead of width (X/Z extent).
2. Updated `unit_model()` to pass `target_height = 1.0` BU, so units are now scaled to a consistent height of 1.0 BU rather than a width of 0.30 BU.

## Gate Command Output
```
DISPLAY=:0 godot-4 --path godot --script res://tools/capture_closeup.gd
```
- Exit code: 0 (success)
- Key output: `closeup: saved user://game_closeup.png (1152x648)`
- No SCRIPT ERROR / Parse Error in Godot output
- Buffer leak warnings are pre-existing and unrelated to the change

## Verification
- Godot 4.7.2 headless editor check: clean (no SCRIPT ERROR / Parse Error)
- Capture script completed 55 settle frames and saved screenshot
- Units now scale by height (1.0 BU) maintaining proportional width, avoiding "tiny specks / tall thin poles" appearance

## Description of Change
The unit scaling issue was caused by `scaled_model()` scaling all models by their widest horizontal extent (width). For tall, thin unit models, this resulted in disproportionately tall, pole-like visuals at 0.30 BU width. The fix adds height-based scaling for units: they now target 1.0 BU height (roughly human-scale relative to hex radius), with width scaling proportionally. Buildings continue to use width-based scaling (0.55+ BU based on footprint) as before.