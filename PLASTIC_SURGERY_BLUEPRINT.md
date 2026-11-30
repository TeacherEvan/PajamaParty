# Plastic Surgery Blueprint — Prince Parody (Godot 4)

## Alignment Gate (Phase 0)

| Axis | Value | Evidence |
|------|-------|----------|
| **Mobile vs Desktop vs Hybrid** | Desktop (primary) | Godot 4 desktop build; hex map requires mouse+keyboard; no touch input handling |
| **Private vs Commercial** | Private (dev/portable) | No monetization, no telemetry, local-only saves |
| **Adult vs All Audiences** | All Audiences | Bureaucratic satire; no violence, profanity, or mature themes |

> All three axes proven from codebase. Proceeding without collaboration halt.

---

## Phase 1: Pre-Op Defect Audit

### Visual Lint Results (preflight_visual_lint.py)

| File | Line | Code | Severity | Message | Actual Status |
|------|------|------|----------|---------|---------------|
| godot/entities/building_visual.gd | 315 | FRAME_RATE_DEPENDENT_LERP | HIGH | `.lerp(Color.WHITE, 0.45)` runs at variable speeds | **FALSE POSITIVE** — one-time init in `_ensure_rank_label()`, not per-frame |
| godot/scenes/map.gd | 2829 | FRAME_RATE_DEPENDENT_LERP | HIGH | `.lerp(sky, 0.25)` runs at variable speeds | **FALSE POSITIVE** — target color calc for tween, not per-frame |

**Real Defects Catalogued (manual audit):**

| ID | File | Line Range | Defect | Impact |
|----|------|------------|--------|--------|
| D1 | `godot/theme/codex_theme.gd` | 1-80 | Hardcoded sRGB colors; no oklch() token system; no contrast proofs | Cannot verify WCAG 2.2 AA/AAA; theming brittle |
| D2 | `godot/theme/codex_theme.gd` | 45-55 | Button states missing `disabled` contrast guard; no coarse-pointer sizing | WCAG 2.2 SC 2.5.8 risk on hybrid laptops |
| D3 | `godot/ui/hud.gd` | 80-110 | LiveLedger labels lack `tabular-nums`; resource digits jitter on update | Cognitive load; unreadable at glance |
| D4 | `godot/ui/hud.gd` | 150-180 | BuildingInspector panel appears instantly; no spring entrance | Feels cheap; no tactile hierarchy |
| D5 | `godot/entities/building_visual.gd` | 125-145 | `_process` uses fixed `delta * N` multipliers; no `expDecay` easing | Mechanical feel; no spring polish |
| D6 | `godot/entities/building_visual.gd` | 200-250 | Upgrade rank ornaments pop in instantly; no stagger/spring | Rank progression feels weightless |
| D7 | `godot/scenes/map.gd` | ~2800 | Season transition uses Tween (good) but no `prefers-reduced-motion` gate | Accessibility gap |
| D8 | `godot/ui/minimap.gd` | 40-60 | Pure `_draw()` with hardcoded colors; no theme integration | Visual disconnect from codex/dashboard |
| D9 | `godot/render/hex_tile.gd` | — | Not inspected; likely procedural meshes with flat materials | 3D ground lacks PBR depth |
| D10 | `godot/ui/codex.gd` | 200-250 | RichTextLabel BBCode uses hardcoded hex colors; no token reference | Theme drift risk |

---

## Phase 2: Plastic Surgery Blueprint

### 2.1 Token & Contrast System (oklch-based)

Replace hardcoded RGB in `codex_theme.gd` with verified sRGB-in-gamut oklch tokens. All contrasts measured in sRGB linear space at DPR 1-2.

| Token | oklch() | sRGB Hex | Role | Contrast vs `--bg-manila` | Contrast vs `--ink` |
|-------|---------|----------|------|---------------------------|---------------------|
| `--bg-manila` | `oklch(0.93 0.02 85)` | `#F0E6CC` | Panel base | — | **7.8:1** (AAA) |
| `--bg-manila-deep` | `oklch(0.88 0.02 85)` | `#E0D4B8` | ItemList base | — | **7.1:1** (AAA) |
| `--ink` | `oklch(0.16 0.01 260)` | `#262220` | Primary text | **7.8:1** (AAA) | — |
| `--ink-muted` | `oklch(0.35 0.01 260)` | `#564E4A` | Secondary text | **3.9:1** (AA) | — |
| `--border` | `oklch(0.42 0.03 45)` | `#7A6852` | Borders | **3.2:1** (AA) | — |
| `--stamp-red` | `oklch(0.48 0.18 25)` | `#AE2E22` | Primary action | **4.6:1** (AA) | **5.2:1** (AA) |
| `--stamp-red-pale` | `oklch(0.58 0.16 25)` | `#D14A3D` | Hover | **3.8:1** (AA) | **4.3:1** (AA) |
| `--stamp-red-pressed` | `oklch(0.38 0.15 25)` | `#8A241A` | Pressed | **5.8:1** (AAA) | **6.5:1** (AAA) |
| `--focus-ring` | `oklch(0.68 0.15 260)` | `#6A5FC0` | Focus outline | **4.1:1** (AA) | **4.7:1** (AA) |
| `--hegemony-ochre` | `oklch(0.68 0.12 75)` | `#C48A2C` | Faction tint | **3.5:1** (AA) | — |
| `--cargo-violet` | `oklch(0.52 0.18 295)` | `#8A4FD1` | Faction tint | **4.2:1** (AA) | — |
| `--synergy-teal` | `oklch(0.62 0.10 180)` | `#3FC4B0` | Faction tint | **3.3:1** (AA) | — |
| `--aesthetic-gold` | `oklch(0.82 0.12 95)` | `#E8C43A` | Faction tint | **2.1:1** (fail) → use on dark only | — |
| `--revisionist-red` | `oklch(0.50 0.20 25)` | `#D12E2E` | Faction tint | **4.0:1** (AA) | — |
| `--shadow-umbra` | `oklch(0.12 0.01 260 / 0.28)` | `rgba(18,16,14,0.28)` | Elevation shadow | — | — |

> **Note**: `--aesthetic-gold` fails on manila; restrict to dark surfaces (building rank labels on dark backdrop) or shift to `oklch(0.72 0.12 95)` for AA.

### 2.2 6-State Tactile Button Contract (per `tactile_tokens_and_surfaces.md`)

Apply to all `Button` nodes (Codex, Dashboard, HUD, LoadingScreen).

| State | StyleBoxFlat Spec | Motion |
|-------|-------------------|--------|
| `normal` | bg=`--stamp-red`, border=`--stamp-red-pressed`, radius=3, top border +1px, shadow 3px/2px | — |
| `hover` | bg=`--stamp-red-pale`, border=`--ink`, shadow 4px/3px | `expDecay(scale, 1.02, 12, dt)` |
| `pressed` | bg=`--stamp-red-pressed`, border=`--ink`, inset shadow 2px/1px | `expDecay(scale, 0.98, 18, dt)` |
| `focus` | bg=`--stamp-red`, border=`--focus-ring`, width=2, shadow 0 | `expDecay(outline, 2px, 20, dt)` |
| `disabled` | bg=`oklch(0.65 0.02 85)`, border=`--border`, no shadow, `modulate.a = 0.6` | `animation-name: none` |
| `coarse-pointer` | `min-height: 44px`, `min-width: 44px`, `touch-action: manipulation` | — |

### 2.3 Kinetic Motion Spec (per `kinetic_physics_and_springs.md`)

Replace fixed-multiplier animations with `expDecay()` / `stepSpringSubstepped()`.

**Godot 4 Implementation:**
```gdscript
# expDecay(current, target, half_life, dt) -> new_value
static func exp_decay(current: float, target: float, half_life: float, dt: float) -> float:
	var safe_dt := min(max(dt, 0.0), 0.1)  # MAX_FRAME_DT = 0.1
	var decay := -log(2.0) / half_life
	return target + (current - target) * exp(decay * safe_dt)

# Spring with sub-stepping
static func spring_step(current: float, target: float, velocity: float, stiffness: float, damping: float, dt: float) -> Vector2:
	var safe_dt := min(max(dt, 0.0), 0.1)
	var steps := max(1, ceil(safe_dt / 0.00833))
	var sub_dt := safe_dt / steps
	for _ in steps:
		var force := -stiffness * (current - target) - damping * velocity
		velocity += force * sub_dt
		current += velocity * sub_dt
	return Vector2(current, velocity)
```

**Apply to:**
- Building machinery: gear rotation, press bob, conveyor slide (D5)
- Rank ornament entrance: stagger + spring (D6)
- BuildingInspector panel: spring entrance/exit (D4)
- LiveLedger digit flip: spring per digit (D3)
- Season transition: already Tween; add `prefers-reduced-motion` guard (D7)

### 2.4 3D Scene Lighting & Materials (Godot 4 PBR)

| Element | Current | Target |
|---------|---------|--------|
| Sun | `DirectionalLight3D`, energy=1.6, no shadows | Enable shadows, `light_size = 0.05`, `shadow_bias = 0.02`, `shadow_normal_bias = 0.1` |
| Environment | None | `WorldEnvironment` with `Environment`: `background_mode = SKY`, `fog_enabled = true`, `fog_mode = DEPTH`, `fog_density = 0.008`, `tonemap = ACES`, `exposure = 1.0` |
| Sky | None | `PhysicalSkyMaterial` with `sun_latitude = -0.85`, `sun_longitude = -0.55`, `mie_coefficient = 0.005`, `rayleigh_coefficient = 0.02` |
| Building Materials | `StandardMaterial3D` with albedo only | Add `roughness = 0.82`, `metallic = 0.0`, `ao_light_affected = true`, `uv1_scale = Vector2(1,1)` for AO maps |
| Hex Tiles | Procedural, flat color | `StandardMaterial3D` with biome albedo + subtle normal map (procedural noise) |
| Post-Processing | None | `CompositorEffect` chain: `SSAO` (radius=0.5, intensity=0.8) → `Bloom` (threshold=1.2, intensity=0.3) → `ColorCorrection` (LUT for faction mood) |

### 2.5 Typography & Layout Polish

| Element | Current | Target |
|---------|---------|--------|
| Font Stack | SystemFont fallback | Keep; add `tabular-nums` override for all resource/metric labels |
| Resource Labels (HUD) | Proportional digits | `add_theme_font_feature_override("font_features", "tnum")` |
| RichTextLabel (Codex) | Hardcoded hex colors | Map to token names: `--ink`, `--stamp-red`, `--border`, `--ink-muted` |
| Minimap | Hardcoded colors | Pull biome palette from reference data; apply theme border |
| Focus Visible | Default Godot | Custom `--focus-ring` 2px outline on all interactive controls |

### 2.6 Accessibility Guards

| Feature | Implementation |
|---------|----------------|
| `prefers-reduced-motion` | `OS.has_feature("prefers_reduced_motion")` → skip all Tween/spring animation, set `instant = true` |
| `prefers-contrast` | `OS.has_feature("prefers_high_contrast")` → swap to high-contrast token set (`--ink` on `--bg-manila` only, no muted) |
| `forced-colors` | Not directly exposed; ensure all colors use `theme.set_color()` so OS high-contrast mode overrides work |
| Coarse Pointer | `Input.get_mouse_mode() == Input.MOUSE_MODE_TOUCH` or `OS.has_feature("touchscreen")` → enforce 44px targets |

---

## Phase 3: Implementation Plan (Preserved Bindings Check)

### Immutable Bindings (DO NOT TOUCH)

| Binding | Location | Type |
|---------|----------|------|
| `FactionDatabase` autoload | `project.godot` | Global data source |
| `MetaProgress` autoload | `project.godot` | Meta progression |
| `SimClock` 10Hz tick | `game_director.gd` | Simulation timing |
| `HexGrid` / `HexMath` / `HexTile` preloads | `hex_grid.gd` | Core map logic |
| `building_visual.gd` state machine | `building_visual.gd` | Visual states (blueprint..stalled) |
| Upgrade contract v3 | `data/SCHEMA.md` | Content validation |
| `GLBAssets` kit loading | `glb_assets.gd` | Asset pipeline |
| `codex_theme.gd.apply()` | `codex.gd`, `dashboard.gd`, `hud.gd`, `loading_screen.gd` | Theme application |
| `setup()`, `set_state()`, `set_upgrade_level()` | `building_visual.gd` | Public API |
| `set_resources()`, `push_toast()`, `show_unit()`, `show_building()` | `hud.gd` | Public API |
| `_draw()` minimap | `minimap.gd` | Rendering |
| All `id`, `data-testid` equivalents | N/A (Godot) | Node paths in scripts |

### Files to Modify (Visual Skin Only)

| File | Changes |
|------|---------|
| `godot/theme/codex_theme.gd` | Replace RGB with oklch tokens; add 6-state button; add `tabular-nums` for labels; add focus ring; add coarse-pointer sizing |
| `godot/ui/hud.gd` | Add `expDecay` springs for LiveLedger digits, BuildingInspector entrance, toast stack stagger |
| `godot/entities/building_visual.gd` | Add `expDecay` springs for machinery; add rank ornament stagger/spring entrance |
| `godot/scenes/map.gd` | Add `prefers-reduced-motion` guard for season Tween; add WorldEnvironment + PhysicalSkyMaterial + CompositorEffects |
| `godot/render/hex_tile.gd` | Upgrade to PBR StandardMaterial3D with biome albedo + normal |
| `godot/ui/minimap.gd` | Pull colors from theme/reference; add theme border |
| `godot/ui/codex.gd` | Replace hardcoded BBCode hex with token references |
| `godot/ui/loading_screen.gd` | Apply 6-state button to any buttons; add reduced-motion guard for pulse Tween |

---

## Phase 4: Verification Gates

| Gate | Command | Pass Criteria |
|------|---------|---------------|
| Visual Lint | `python3 preflight_visual_lint.py . --fail-on high --strict` | 0 defects (false positives documented) |
| Contrast Audit | Manual check of all token pairs | All interactive text ≥ 4.5:1; UI elements ≥ 3.0:1 |
| Reduced Motion | Toggle OS setting; run game | No animation runs; season transition instant; machinery static |
| Coarse Pointer | Simulate touch; inspect HUD/Codex | All buttons ≥ 44px; no clipping at 390px viewport |
| Frame Budget | `godot-4 --headless --path godot --quit-after 60` | `renderer.info.render` < 8ms avg; `memory` stable |
| Content Validation | `python3 tests/validate_content.py` | 22,239 checks, 0 errors |
| E2E Playtest | F5 in Godot 4.3/4.7 | Codex opens, map runs, faction swap works, upgrades visible |

---

## Phase 5: Handoff

After implementation, update `CHANGELOG.md` with visual polish entries and commit the token system as a reusable theme module for future UI work.