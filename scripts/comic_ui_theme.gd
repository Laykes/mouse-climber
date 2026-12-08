class_name ComicUITheme
extends RefCounted

## Builds a cohesive hand-inked comic-adventure Theme for HUD panels, menus,
## buttons, progress bars, and sliders so the UI matches the illustrated sprites.

const INK_DARK := Color("16100c")
const PANEL_BG := Color(0.155, 0.120, 0.095, 0.93)
const PANEL_RIM := Color(0.84, 0.69, 0.44, 0.30)
const CREAM_TEXT := Color("f8efd9")
const GOLD_ACCENT := Color("f6c953")


static func build_theme() -> Theme:
	var theme := Theme.new()

	# Warm adventure-wood / slate comic PanelContainer
	var panel_sb := _make_box(PANEL_BG, INK_DARK, 3, 12, Vector2(3.0, 5.0), 12, 10)
	theme.set_stylebox("panel", "PanelContainer", panel_sb)

	# Buttons (normal, hover, pressed, focus, disabled)
	var btn_normal := _make_box(Color("3f3024"), INK_DARK, 3, 10, Vector2(2.0, 3.0), 14, 8)
	var btn_hover := _make_box(Color("584331"), GOLD_ACCENT, 3, 10, Vector2(2.0, 4.0), 14, 8)
	var btn_pressed := _make_box(Color("2a1f17"), INK_DARK, 3, 10, Vector2(1.0, 1.0), 14, 8)
	var btn_disabled := _make_box(Color(0.20, 0.17, 0.14, 0.65), Color(0.12, 0.09, 0.07, 0.6), 2, 10, Vector2.ZERO, 14, 8)
	var btn_focus := _make_box(Color(0.0, 0.0, 0.0, 0.0), GOLD_ACCENT, 2, 10, Vector2.ZERO, 0, 0)

	for btn_type in ["Button", "OptionButton"]:
		theme.set_stylebox("normal", btn_type, btn_normal)
		theme.set_stylebox("hover", btn_type, btn_hover)
		theme.set_stylebox("pressed", btn_type, btn_pressed)
		theme.set_stylebox("disabled", btn_type, btn_disabled)
		theme.set_stylebox("focus", btn_type, btn_focus)
		theme.set_color("font_color", btn_type, CREAM_TEXT)
		theme.set_color("font_hover_color", btn_type, Color("fff8e1"))
		theme.set_color("font_pressed_color", btn_type, GOLD_ACCENT)
		theme.set_color("font_disabled_color", btn_type, Color(0.65, 0.59, 0.52, 0.7))
		theme.set_color("font_outline_color", btn_type, INK_DARK)
		theme.set_constant("outline_size", btn_type, 3)

	# Labels: warm cream text with crisp comic ink outline
	theme.set_color("font_color", "Label", CREAM_TEXT)
	theme.set_color("font_outline_color", "Label", INK_DARK)
	theme.set_color("font_shadow_color", "Label", Color(0.05, 0.03, 0.02, 0.65))
	theme.set_constant("outline_size", "Label", 3)
	theme.set_constant("shadow_offset_x", "Label", 1)
	theme.set_constant("shadow_offset_y", "Label", 2)

	# ProgressBar: dark inked trough + vibrant warm golden-amber fill
	var pb_bg := _make_box(Color("19120d"), INK_DARK, 2, 7, Vector2.ZERO, 0, 0)
	var pb_fill := _make_box(Color("e6a92e"), INK_DARK, 2, 6, Vector2.ZERO, 0, 0)
	theme.set_stylebox("background", "ProgressBar", pb_bg)
	theme.set_stylebox("fill", "ProgressBar", pb_fill)

	# HSlider: comic track + warm fill
	var sl_track := _make_box(Color("19120d"), INK_DARK, 2, 5, Vector2.ZERO, 0, 4)
	var sl_fill := _make_box(Color("d98a2b"), INK_DARK, 1, 5, Vector2.ZERO, 0, 4)
	theme.set_stylebox("slider", "HSlider", sl_track)
	theme.set_stylebox("grabber_area", "HSlider", sl_fill)
	theme.set_stylebox("grabber_area_highlight", "HSlider", sl_fill)

	# PopupMenu for OptionButton stage picker
	var popup_sb := _make_box(Color(0.14, 0.11, 0.085, 0.97), INK_DARK, 3, 10, Vector2(3.0, 4.0), 8, 8)
	var popup_hover := _make_box(Color("584331"), GOLD_ACCENT, 2, 6, Vector2.ZERO, 6, 4)
	theme.set_stylebox("panel", "PopupMenu", popup_sb)
	theme.set_stylebox("hover", "PopupMenu", popup_hover)
	theme.set_color("font_color", "PopupMenu", CREAM_TEXT)
	theme.set_color("font_hover_color", "PopupMenu", Color("fff8e1"))

	# LineEdit (used by SpinBox DPI inputs)
	var le_normal := _make_box(Color("19120d"), INK_DARK, 2, 8, Vector2.ZERO, 8, 4)
	var le_focus := _make_box(Color("241a13"), GOLD_ACCENT, 2, 8, Vector2.ZERO, 8, 4)
	var le_readonly := _make_box(Color(0.12, 0.09, 0.07, 0.65), Color(0.10, 0.08, 0.06, 0.6), 2, 8, Vector2.ZERO, 8, 4)
	theme.set_stylebox("normal", "LineEdit", le_normal)
	theme.set_stylebox("focus", "LineEdit", le_focus)
	theme.set_stylebox("read_only", "LineEdit", le_readonly)
	theme.set_color("font_color", "LineEdit", CREAM_TEXT)
	theme.set_color("font_uneditable_color", "LineEdit", Color(0.65, 0.59, 0.52, 0.72))
	theme.set_color("caret_color", "LineEdit", GOLD_ACCENT)
	theme.set_color("selection_color", "LineEdit", Color(0.85, 0.56, 0.18, 0.55))

	return theme


static func _make_box(
	bg: Color,
	border: Color,
	border_w: int,
	radius: int,
	shadow_off: Vector2,
	pad_x: int,
	pad_y: int
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = bg
	sb.border_color = border
	sb.set_border_width_all(border_w)
	sb.set_corner_radius_all(radius)
	if shadow_off != Vector2.ZERO:
		sb.shadow_color = Color(0.04, 0.025, 0.015, 0.56)
		sb.shadow_size = 2
		sb.shadow_offset = shadow_off
	if pad_x > 0 or pad_y > 0:
		sb.content_margin_left = float(pad_x)
		sb.content_margin_right = float(pad_x)
		sb.content_margin_top = float(pad_y)
		sb.content_margin_bottom = float(pad_y)
	return sb
