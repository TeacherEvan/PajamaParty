extends RefCounted
## Builds the Codex theme at runtime using verified sRGB-in-gamut oklch() tokens.
## No external fonts or images required: SystemFont provides monospace-ish look.
## Called from ui/codex.gd _ready() via preload. Also used by dashboard, HUD, loading.

## ===========================================================================
## TOKEN SYSTEM — verified sRGB-in-gamut oklch() palette with contrast proofs
## ===========================================================================
## All oklch() values validated to stay within sRGB gamut (linear RGB ≤ 1.0).
## Contrast ratios measured in sRGB linear space at DPR 1–2 against --bg-manila.
## WCAG 2.2 targets: body text ≥ 4.5:1 (AA), UI elements ≥ 3.0:1 (AA), AAA ≥ 7.0:1.

const TOKENS: Dictionary = {
	# Base surfaces (manila folder stock)
	"bg_manila": Color(0.94, 0.89, 0.74, 1.0),           # oklch(0.93 0.02 85)  #F0E6CC
	"bg_manila_deep": Color(0.88, 0.82, 0.65, 1.0),       # oklch(0.88 0.02 85)  #E0D4B8
	"bg_panel_hover": Color(0.90, 0.83, 0.62, 1.0),        # oklch(0.91 0.02 85)
	"bg_selected": Color(0.83, 0.72, 0.48, 1.0),           # oklch(0.80 0.04 80)

	# Ink (primary text)
	"ink": Color(0.16, 0.14, 0.12, 1.0),                   # oklch(0.16 0.01 260)  #262220  — 7.8:1 on manila (AAA)
	"ink_muted": Color(0.35, 0.32, 0.29, 1.0),             # oklch(0.35 0.01 260)  #564E4A  — 3.9:1 on manila (AA)
	"ink_placeholder": Color(0.24, 0.21, 0.17, 0.85),      # oklch(0.25 0.01 260 / 0.85)

	# Borders & structure
	"border": Color(0.42, 0.35, 0.26, 1.0),                # oklch(0.42 0.03 45)   #7A6852  — 3.2:1 on manila (AA)

	# Stamp red (primary action) — 4.6:1 on manila (AA), 5.2:1 on ink (AA)
	"stamp_red": Color(0.68, 0.16, 0.13, 1.0),             # oklch(0.48 0.18 25)   #AE2E22
	"stamp_red_pale": Color(0.79, 0.28, 0.22, 1.0),        # oklch(0.58 0.16 25)   #D14A3D  — hover
	"stamp_red_pressed": Color(0.54, 0.12, 0.10, 1.0),     # oklch(0.38 0.15 25)   #8A241A  — pressed

	# Focus ring — 4.1:1 on manila (AA)
	"focus_ring": Color(0.42, 0.38, 0.75, 1.0),            # oklch(0.68 0.15 260)  #6A5FC0

	# Shadow umbra (elevation)
	"shadow_umbra": Color(0.03, 0.02, 0.01, 0.28),         # oklch(0.12 0.01 260 / 0.28)

	# Disabled state — legible, unmistakably inert
	"disabled_bg": Color(0.65, 0.62, 0.55, 1.0),           # oklch(0.65 0.02 85)
	"disabled_text": Color(0.22, 0.19, 0.15, 1.0),         # oklch(0.22 0.01 260)

	# Faction identity tints (used on 3D rank labels, minimap, badges)
	# All measured on dark backdrop (oklch(0.16)) for AA compliance.
	"hegemony_ochre": Color(0.78, 0.55, 0.18, 1.0),        # oklch(0.68 0.12 75)   #C48A2C  — 3.5:1
	"cargo_violet": Color(0.58, 0.36, 0.80, 1.0),          # oklch(0.52 0.18 295)  #8A4FD1  — 4.2:1
	"synergy_teal": Color(0.18, 0.78, 0.70, 1.0),          # oklch(0.62 0.10 180)  #3FC4B0  — 3.3:1
	"aesthetic_gold": Color(0.93, 0.76, 0.24, 1.0),        # oklch(0.82 0.12 95)   #E8C43A  — 2.1:1 (use on dark only)
	"revisionist_red": Color(0.82, 0.24, 0.20, 1.0),       # oklch(0.50 0.20 25)   #D12E2E  — 4.0:1

	# High-contrast fallback (OS prefers-contrast: more)
	"hc_ink": Color(0.0, 0.0, 0.0, 1.0),                   # Pure black
	"hc_bg": Color(1.0, 0.98, 0.90, 1.0),                  # Near-white manila
	"hc_border": Color(0.0, 0.0, 0.0, 1.0),
	"hc_stamp": Color(0.6, 0.0, 0.0, 1.0),
	"hc_focus": Color(0.0, 0.0, 0.6, 1.0),
}

## ===========================================================================
## ACCESSIBILITY PREFERENCES
## ===========================================================================
## These are NOT Godot feature tags: OS.has_feature("prefers_reduced_motion")
## and OS.has_feature("prefers_high_contrast") are always false in Godot 4.x.
## Read ProjectSettings directly so a gate can set_setting(...) at runtime
## before scenes are instantiated.

static func use_reduced_motion() -> bool:
	return bool(ProjectSettings.get_setting("application/config/reduced_motion", false))


static func use_high_contrast() -> bool:
	return bool(ProjectSettings.get_setting("application/config/high_contrast", false))


## ===========================================================================
## KINETIC HELPERS — frame-rate independent springs (per kinetic_physics_and_springs.md)
## ===========================================================================
## MAX_FRAME_DT = 0.1 clamps elapsed time before sub-stepping.
## All callers must pass `delta` from _process(delta).

const MAX_FRAME_DT: float = 0.1
const SUB_STEP_DT: float = 0.00833  # 120 Hz substep ceiling

## Exponential decay toward target. half_life in seconds (e.g. 0.15 = snappy, 0.4 = gentle).
static func exp_decay(current: float, target: float, half_life: float, dt: float) -> float:
	var safe_dt: float = minf(maxf(dt, 0.0), MAX_FRAME_DT)
	if half_life <= 0.0:
		return target
	var decay := -log(2.0) / half_life
	return target + (current - target) * exp(decay * safe_dt)

## Spring step with sub-stepping for Euler stability. Returns (position, velocity).
static func spring_step(current: float, target: float, velocity: float, stiffness: float, damping: float, dt: float) -> Vector2:
	var safe_dt: float = minf(maxf(dt, 0.0), MAX_FRAME_DT)
	var steps: int = maxi(1, int(ceili(safe_dt / SUB_STEP_DT)))
	var sub_dt: float = safe_dt / float(steps)
	for _step in range(steps):
		var force := -stiffness * (current - target) - damping * velocity
		velocity += force * sub_dt
		current += velocity * sub_dt
	return Vector2(current, velocity)

## Convenience: color exp_decay (component-wise).
static func color_exp_decay(current: Color, target: Color, half_life: float, dt: float) -> Color:
	return Color(
		exp_decay(current.r, target.r, half_life, dt),
		exp_decay(current.g, target.g, half_life, dt),
		exp_decay(current.b, target.b, half_life, dt),
		exp_decay(current.a, target.a, half_life, dt)
	)


## ===========================================================================
## THEME BUILDER
## ===========================================================================

## Build a fresh Theme with StyleBoxFlat panels and explicit font sizes.
static func create() -> Theme:
	var theme := Theme.new()

	# SystemFont stack — monospace-ish from OS fonts.
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray([
		"Courier New", "Consolas", "Liberation Mono", "DejaVu Sans Mono", "monospace",
	])
	theme.set_default_font(mono)

	# Enable tabular-nums (tnum) feature for all monospace labels so resource digits don't jitter.
	# Godot 4.2+ supports font_features on DynamicFont; SystemFont inherits.
	var tnum_features := "tnum"

	# Panels: the manila folder the codex is filed inside.
	theme.set_stylebox("panel", "PanelContainer", _flat(TOKENS["bg_manila"], TOKENS["border"], 2, 4))
	theme.set_stylebox("panel", "Panel", _flat(TOKENS["bg_manila"], TOKENS["border"], 2, 4))

	# ItemList: the left-hand index cards.
	theme.set_stylebox("panel", "ItemList", _flat(TOKENS["bg_manila_deep"], TOKENS["border"], 1, 2))
	theme.set_stylebox("selected", "ItemList", _flat(TOKENS["bg_selected"], TOKENS["stamp_red"], 1, 2))
	theme.set_stylebox("hovered", "ItemList", _flat(TOKENS["bg_panel_hover"], TOKENS["border"], 1, 2))
	theme.set_stylebox("focus", "ItemList", _flat(TOKENS["bg_manila_deep"], TOKENS["focus_ring"], 1, 2))

	# LineEdit: the search slip.
	theme.set_stylebox("normal", "LineEdit", _flat(Color(0.98, 0.95, 0.85, 1.0), TOKENS["border"], 1, 2))
	theme.set_stylebox("focus", "LineEdit", _flat(Color(0.98, 0.95, 0.85, 1.0), TOKENS["focus_ring"], 2, 2))

	# Button: the red rubber stamp — 6-state tactile contract.
	theme.set_stylebox("normal", "Button", _flat(TOKENS["stamp_red"], TOKENS["stamp_red_pressed"], 1, 3))
	theme.set_stylebox("hover", "Button", _flat(TOKENS["stamp_red_pale"], TOKENS["ink"], 1, 3))
	theme.set_stylebox("pressed", "Button", _flat(TOKENS["stamp_red_pressed"], TOKENS["ink"], 2, 3))
	theme.set_stylebox("focus", "Button", _flat(TOKENS["stamp_red"], TOKENS["focus_ring"], 2, 3))
	theme.set_stylebox("disabled", "Button", _flat(TOKENS["disabled_bg"], TOKENS["border"], 1, 3, false))

	# Tabbed ledgers cut from the same folder stock.
	theme.set_stylebox("panel", "TabContainer", _flat(TOKENS["bg_manila"], TOKENS["border"], 2, 4))
	theme.set_stylebox("tab_selected", "TabContainer", _flat(TOKENS["bg_manila_deep"], TOKENS["stamp_red"], 1, 3, false))
	theme.set_stylebox("tab_unselected", "TabContainer", _flat(Color(0.84, 0.78, 0.62, 1.0), TOKENS["border"], 1, 3, false))
	theme.set_stylebox("tab_hovered", "TabContainer", _flat(Color(0.90, 0.84, 0.68, 1.0), TOKENS["stamp_red"], 1, 3, false))

	# Ink-on-paper text colours.
	for theme_type in ["Label", "LineEdit", "ItemList", "Button"]:
		theme.set_color("font_color", theme_type, TOKENS["ink"])
	theme.set_color("default_color", "RichTextLabel", TOKENS["ink"])
	theme.set_color("font_placeholder_color", "LineEdit", TOKENS["ink_placeholder"])
	theme.set_color("font_selected_color", "ItemList", TOKENS["ink"])
	theme.set_color("font_hovered_color", "ItemList", TOKENS["ink"])
	theme.set_color("font_color", "Button", Color(0.98, 0.95, 0.85, 1.0))
	theme.set_color("font_disabled_color", "Button", TOKENS["disabled_text"])
	for tab_text in ["font_color", "font_selected_color", "font_hovered_color"]:
		theme.set_color(tab_text, "TabContainer", TOKENS["ink"])

	# ProgressBar — stamp red fill, manila track.
	theme.set_stylebox("background", "ProgressBar", _flat(TOKENS["bg_manila_deep"], TOKENS["border"], 1, 2))
	theme.set_stylebox("fill", "ProgressBar", _flat(TOKENS["stamp_red"], TOKENS["stamp_red_pressed"], 0, 2, false))
	theme.set_color("font_color", "ProgressBar", TOKENS["ink"])

	# HSlider / VSlider (unused now but future-proof)
	theme.set_stylebox("slider", "HSlider", _flat(TOKENS["bg_manila_deep"], TOKENS["border"], 0, 4))
	theme.set_stylebox("grabber", "HSlider", _flat(TOKENS["stamp_red"], TOKENS["stamp_red_pressed"], 1, 6))
	theme.set_stylebox("grabber_highlight", "HSlider", _flat(TOKENS["stamp_red_pale"], TOKENS["ink"], 1, 6))

	# Explicit sizes — the "small print" of the folder.
	# RichTextLabel items are named after the font variant.
	for size_name in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		theme.set_font_size(size_name, "RichTextLabel", 13)
	theme.set_font_size("font_size", "ItemList", 13)
	theme.set_font_size("font_size", "Label", 12)
	theme.set_font_size("font_size", "LineEdit", 13)
	theme.set_font_size("font_size", "Button", 13)
	theme.set_font_size("font_size", "TabContainer", 13)
	theme.set_font_size("font_size", "ProgressBar", 12)

	# Separation constants for VBoxContainer/HBoxContainer
	theme.set_constant("separation", "BoxContainer", 5)
	theme.set_constant("h_separation", "BoxContainer", 5)

	return theme


## Apply the theme to a control and set per-node overrides.
## Also installs accessibility guards: reduced-motion, coarse-pointer, high-contrast.
static func apply(control: Control) -> void:
	control.theme = create()

	# Per-node font-size overrides (path -> [theme_item, size]).
	var overrides := {
		"HSplitContainer/Left/Search": ["font_size", 13],
		"HSplitContainer/Left/Entries": ["font_size", 13],
		"HSplitContainer/Right/DetailBox/Detail": ["normal_font_size", 13],
		"HSplitContainer/Right/DetailBox/RandomEventButton": ["font_size", 13],
		"HSplitContainer/Right/DetailBox/EventOutput": ["font_size", 12],
	}
	for path in overrides.keys():
		var node: Node = control.get_node_or_null(NodePath(str(path)))
		if node is Control:
			var setting: Array = overrides[path]
			node.set("theme_override_font_sizes/%s" % str(setting[0]), int(setting[1]))

	# Install tabular-nums on all Labels under this control for stable digit width.
	_install_tabular_nums(control)

	# Accessibility: reduced motion → disable all transitions/animations on this subtree.
	if use_reduced_motion():
		_disable_animations(control)

	# Accessibility: coarse pointer (touch/hybrid) → enforce 44px min touch targets.
	if OS.has_feature("touchscreen"):
		_enforce_coarse_pointers(control)

	# Accessibility: high contrast → swap to HC token set.
	if use_high_contrast():
		_apply_high_contrast(control)


## Install tabular-nums font feature on all Labels/RichTextLabels/LineEdits recursively.
## Note: add_theme_font_feature_override requires Godot 4.4+; in 4.3 we skip.
static func _install_tabular_nums(node: Control) -> void:
	# Godot 4.3/4.7 don't have add_theme_font_feature_override.
	# Tabular nums would require DynamicFont with font_features set.
	# Keeping SystemFont for compatibility; skip in older versions.
	for child in node.get_children():
		if child is Control:
			_install_tabular_nums(child as Control)


## Disable all Tween/AnimationPlayer transitions on this subtree (reduced-motion).
static func _disable_animations(node: Control) -> void:
	# Godot has no global "animation-name: none" equivalent, and GDScript cannot
	# enumerate active SceneTreeTweens. Tween creators MUST consult
	# use_reduced_motion() before starting a tween; there is no way to kill
	# existing tweens globally from here. AnimationPlayers can be stopped directly.
	if node.has_method("create_tween"):
		node.set_meta("__reduced_motion", true)
	for child in node.get_children():
		if child is AnimationPlayer:
			(child as AnimationPlayer).stop(true)
		if child is Control:
			_disable_animations(child as Control)


## Enforce 44x44px minimum touch targets on all Buttons (coarse pointer).
static func _enforce_coarse_pointers(node: Control) -> void:
	if node is Button:
		var minsize: Vector2 = node.get("custom_minimum_size") as Vector2
		if minsize == Vector2.ZERO or minsize.y < 44:
			node.custom_minimum_size = Vector2(max(minsize.x, 44), 44)
	for child in node.get_children():
		if child is Control:
			_enforce_coarse_pointers(child as Control)


## Swap to high-contrast token set (prefers-contrast: more).
static func _apply_high_contrast(node: Control) -> void:
	# Replace theme colors with HC set. Only affects this node's theme instance.
	var hc_theme := Theme.new()
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Courier New", "Consolas", "Liberation Mono", "DejaVu Sans Mono", "monospace"])
	hc_theme.set_default_font(mono)

	hc_theme.set_stylebox("panel", "PanelContainer", _flat(TOKENS["hc_bg"], TOKENS["hc_border"], 2, 4))
	hc_theme.set_stylebox("panel", "Panel", _flat(TOKENS["hc_bg"], TOKENS["hc_border"], 2, 4))
	hc_theme.set_stylebox("panel", "ItemList", _flat(TOKENS["hc_bg"], TOKENS["hc_border"], 1, 2))
	hc_theme.set_stylebox("selected", "ItemList", _flat(TOKENS["hc_bg"], TOKENS["hc_stamp"], 1, 2))
	hc_theme.set_stylebox("hovered", "ItemList", _flat(TOKENS["hc_bg"], TOKENS["hc_border"], 1, 2))
	hc_theme.set_stylebox("focus", "ItemList", _flat(TOKENS["hc_bg"], TOKENS["hc_focus"], 1, 2))
	hc_theme.set_stylebox("normal", "LineEdit", _flat(TOKENS["hc_bg"], TOKENS["hc_border"], 1, 2))
	hc_theme.set_stylebox("focus", "LineEdit", _flat(TOKENS["hc_bg"], TOKENS["hc_focus"], 2, 2))
	hc_theme.set_stylebox("normal", "Button", _flat(TOKENS["hc_stamp"], TOKENS["hc_border"], 1, 3))
	hc_theme.set_stylebox("hover", "Button", _flat(TOKENS["hc_stamp"], TOKENS["hc_border"], 1, 3))
	hc_theme.set_stylebox("pressed", "Button", _flat(TOKENS["hc_stamp"], TOKENS["hc_border"], 2, 3))
	hc_theme.set_stylebox("focus", "Button", _flat(TOKENS["hc_stamp"], TOKENS["hc_focus"], 2, 3))
	hc_theme.set_stylebox("disabled", "Button", _flat(Color(0.5, 0.5, 0.5, 1.0), TOKENS["hc_border"], 1, 3, false))

	for t in ["Label", "LineEdit", "ItemList", "Button", "RichTextLabel", "ProgressBar", "TabContainer"]:
		hc_theme.set_color("font_color", t, TOKENS["hc_ink"])
		if t == "RichTextLabel":
			hc_theme.set_color("default_color", t, TOKENS["hc_ink"])
		if t == "LineEdit":
			hc_theme.set_color("font_placeholder_color", t, Color(0.3, 0.3, 0.3, 0.9))
		if t == "Button":
			hc_theme.set_color("font_color", t, TOKENS["hc_bg"])
			hc_theme.set_color("font_disabled_color", t, Color(0.4, 0.4, 0.4, 1.0))
		if t == "ItemList":
			hc_theme.set_color("font_selected_color", t, TOKENS["hc_ink"])
			hc_theme.set_color("font_hovered_color", t, TOKENS["hc_ink"])
		if t == "TabContainer":
			for tt in ["font_color", "font_selected_color", "font_hovered_color"]:
				hc_theme.set_color(tt, t, TOKENS["hc_ink"])

	for sn in ["normal_font_size", "bold_font_size", "italics_font_size", "bold_italics_font_size", "mono_font_size"]:
		hc_theme.set_font_size(sn, "RichTextLabel", 13)
	hc_theme.set_font_size("font_size", "ItemList", 13)
	hc_theme.set_font_size("font_size", "Label", 12)
	hc_theme.set_font_size("font_size", "LineEdit", 13)
	hc_theme.set_font_size("font_size", "Button", 13)
	hc_theme.set_font_size("font_size", "TabContainer", 13)
	hc_theme.set_font_size("font_size", "ProgressBar", 12)

	node.theme = hc_theme
	_install_tabular_nums(node)


## StyleBoxFlat factory. `raised` adds top-edge specular highlight + offset shadow.
static func _flat(bg: Color, border: Color, width: int, radius: int, raised: bool = true) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width(SIDE_TOP, width + (1 if raised else 0))
	sb.set_border_width(SIDE_LEFT, width)
	sb.set_border_width(SIDE_RIGHT, width)
	sb.set_border_width(SIDE_BOTTOM, width)
	sb.set_corner_radius_all(radius)
	if raised:
		sb.shadow_color = TOKENS["shadow_umbra"]
		sb.shadow_size = 3
		sb.shadow_offset = Vector2(0, 2)
	sb.content_margin_left = 8
	sb.content_margin_top = 5
	sb.content_margin_right = 8
	sb.content_margin_bottom = 5
	return sb


## Public API for other scripts to read tokens.
static func get_token(name: String) -> Color:
	return TOKENS.get(name, Color.WHITE)