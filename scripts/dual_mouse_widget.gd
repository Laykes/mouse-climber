class_name DualMouseWidget
extends Control

## Compact 236x106 streamer HUD widget visualizing independent Left & Right
## mouse movement, grab/anchor state, grip tension, and panic warnings.

const WIDGET_SIZE: Vector2 = Vector2(236.0, 106.0)
const LEFT_COLOR: Color = Color("2dd4bf")
const RIGHT_COLOR: Color = Color("fb923c")
const WARN_COLOR: Color = Color("ef4444")
const WARN_BRIGHT: Color = Color("fca5a5")
const MAX_PAD_OFFSET: Vector2 = Vector2(28.0, 15.0)


class HandVisualState extends RefCounted:
	var offset: Vector2 = Vector2.ZERO
	var velocity: Vector2 = Vector2.ZERO
	var tilt: float = 0.0
	var pressed: bool = false
	var anchored: bool = false
	var tension: float = 0.0
	var glow_strength: float = 0.0


var _left_state: HandVisualState = HandVisualState.new()
var _right_state: HandVisualState = HandVisualState.new()
var _panic_active: bool = false
var _mode_tag: String = "2-MICE"
var _coop_enabled: bool = false
var _left_label: String = "L"
var _right_label: String = "R"
var _anim_time: float = 0.0

var _card_style: StyleBoxFlat
var _pad_style: StyleBoxFlat
var _pill_style: StyleBoxFlat


func _init() -> void:
	custom_minimum_size = WIDGET_SIZE
	size = WIDGET_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_init_styles()


func _ready() -> void:
	custom_minimum_size = WIDGET_SIZE
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	if _card_style == null:
		_init_styles()
	queue_redraw()


func _init_styles() -> void:
	_card_style = StyleBoxFlat.new()
	_card_style.bg_color = Color(0.145, 0.112, 0.090, 0.92)
	_card_style.border_color = Color("140e0a")
	_card_style.set_border_width_all(3)
	_card_style.set_corner_radius_all(12)
	_card_style.shadow_color = Color(0.04, 0.025, 0.015, 0.52)
	_card_style.shadow_size = 2
	_card_style.shadow_offset = Vector2(3.0, 4.0)

	_pad_style = StyleBoxFlat.new()
	_pad_style.bg_color = Color(0.098, 0.075, 0.060, 0.94)
	_pad_style.border_color = Color(0.42, 0.34, 0.25, 0.58)
	_pad_style.set_border_width_all(2)
	_pad_style.set_corner_radius_all(8)

	_pill_style = StyleBoxFlat.new()
	_pill_style.bg_color = Color("14b8a6")
	_pill_style.set_corner_radius_all(6)


func feed_motion(hand: StringName, delta: Vector2) -> void:
	var st: HandVisualState = _get_hand_state(hand)
	var scaled: Vector2 = delta * 0.42
	st.offset = Vector2(
		clampf(st.offset.x + scaled.x, -MAX_PAD_OFFSET.x, MAX_PAD_OFFSET.x),
		clampf(st.offset.y + scaled.y, -MAX_PAD_OFFSET.y, MAX_PAD_OFFSET.y)
	)
	st.velocity = (st.velocity + scaled * 9.0).limit_length(220.0)
	var target_tilt: float = clampf(delta.x * 0.022 + st.offset.x * 0.014, -0.45, 0.45)
	st.tilt = lerpf(st.tilt, target_tilt, 0.55)
	queue_redraw()


func set_hand_state(hand: StringName, pressed: bool, anchored: bool, tension: float) -> void:
	var st: HandVisualState = _get_hand_state(hand)
	var clamped_tension: float = clampf(tension, 0.0, 1.0)
	var changed: bool = (
		st.pressed != pressed
		or st.anchored != anchored
		or not is_equal_approx(st.tension, clamped_tension)
	)
	st.pressed = pressed
	st.anchored = anchored
	st.tension = clamped_tension
	if changed:
		queue_redraw()


func set_panic(active: bool) -> void:
	if _panic_active != active:
		_panic_active = active
		queue_redraw()


func set_mode_info(
	mode_tag: String,
	coop_enabled: bool,
	left_label: String = "L",
	right_label: String = "R"
) -> void:
	_mode_tag = mode_tag.strip_edges().to_upper() if not mode_tag.strip_edges().is_empty() else "2-MICE"
	_coop_enabled = coop_enabled
	_left_label = left_label if not left_label.is_empty() else "L"
	_right_label = right_label if not right_label.is_empty() else "R"
	queue_redraw()


func _process(delta: float) -> void:
	_anim_time += delta
	var needs_redraw: bool = _panic_active
	needs_redraw = _step_hand_spring(_left_state, delta) or needs_redraw
	needs_redraw = _step_hand_spring(_right_state, delta) or needs_redraw
	if needs_redraw:
		queue_redraw()


func _step_hand_spring(st: HandVisualState, delta: float) -> bool:
	var stiffness: float = 115.0
	var damping: float = 14.5
	var accel: Vector2 = -st.offset * stiffness - st.velocity * damping
	st.velocity += accel * delta
	st.offset += st.velocity * delta
	st.offset = Vector2(
		clampf(st.offset.x, -MAX_PAD_OFFSET.x, MAX_PAD_OFFSET.x),
		clampf(st.offset.y, -MAX_PAD_OFFSET.y, MAX_PAD_OFFSET.y)
	)
	if st.offset.length_squared() < 0.02 and st.velocity.length_squared() < 0.15:
		st.offset = Vector2.ZERO
		st.velocity = Vector2.ZERO

	var desired_tilt: float = clampf(st.offset.x * 0.015 + st.velocity.x * 0.0022, -0.42, 0.42)
	st.tilt = lerpf(st.tilt, desired_tilt, clampf(delta * 14.0, 0.0, 1.0))
	if absf(st.tilt) < 0.002 and st.offset == Vector2.ZERO:
		st.tilt = 0.0

	var target_glow: float = 1.0 if st.anchored else (0.72 if st.pressed else 0.0)
	st.glow_strength = lerpf(st.glow_strength, target_glow, clampf(delta * 16.0, 0.0, 1.0))
	if absf(st.glow_strength - target_glow) < 0.005:
		st.glow_strength = target_glow

	return (
		st.offset != Vector2.ZERO
		or st.velocity != Vector2.ZERO
		or absf(st.tilt) > 0.001
		or st.glow_strength > 0.01
		or st.tension > 0.01
		or st.pressed
		or st.anchored
	)


func _draw() -> void:
	if _card_style == null:
		_init_styles()

	var card_size: Vector2 = Vector2(
		maxf(size.x, WIDGET_SIZE.x),
		maxf(size.y, WIDGET_SIZE.y)
	)
	var card_rect := Rect2(Vector2.ZERO, card_size)
	var panic_pulse: float = 0.5 + 0.5 * sin(_anim_time * 18.0)

	# Outer comic adventure card with thick ink border
	if _panic_active:
		_card_style.border_color = WARN_COLOR.lerp(WARN_BRIGHT, panic_pulse)
		_card_style.set_border_width_all(3)
	else:
		_card_style.border_color = Color("140e0a")
		_card_style.set_border_width_all(3)
	draw_style_box(_card_style, card_rect)
	draw_rect(card_rect.grow(-3.5), Color(0.86, 0.72, 0.48, 0.16), false, 1.2)

	var font: Font = ThemeDB.fallback_font
	_draw_header(card_size, font, panic_pulse)

	# Side-by-side left & right mouse pads
	var pad_top: float = 28.0
	var pad_margin: float = 8.0
	var pad_gap: float = 8.0
	var pad_w: float = (card_size.x - pad_margin * 2.0 - pad_gap) * 0.5
	var pad_h: float = card_size.y - pad_top - 7.0

	var left_pad := Rect2(pad_margin, pad_top, pad_w, pad_h)
	var right_pad := Rect2(pad_margin + pad_w + pad_gap, pad_top, pad_w, pad_h)

	_draw_mouse_pad(left_pad, _left_state, LEFT_COLOR, _left_label, true, font, panic_pulse)
	_draw_mouse_pad(right_pad, _right_state, RIGHT_COLOR, _right_label, false, font, panic_pulse)


func _draw_header(card_size: Vector2, font: Font, panic_pulse: float) -> void:
	var header_y: float = 5.0
	var pill_h: float = 17.0
	var pill_color: Color = _mode_pill_color(_mode_tag)

	var pill_font_size: int = 10
	var tag_w: float = 44.0
	if font != null:
		tag_w = font.get_string_size(_mode_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_font_size).x
	var pill_w: float = maxf(48.0, tag_w + 14.0)
	var pill_rect := Rect2(8.0, header_y, pill_w, pill_h)

	_pill_style.bg_color = Color(pill_color.r, pill_color.g, pill_color.b, 0.24)
	_pill_style.border_color = Color(pill_color.r, pill_color.g, pill_color.b, 0.85)
	_pill_style.set_border_width_all(1)
	draw_style_box(_pill_style, pill_rect)

	if font != null:
		var text_pos := Vector2(
			pill_rect.position.x + (pill_rect.size.x - tag_w) * 0.5,
			pill_rect.position.y + pill_h * 0.5 + font.get_ascent(pill_font_size) * 0.34
		)
		draw_string(font, text_pos, _mode_tag, HORIZONTAL_ALIGNMENT_LEFT, -1, pill_font_size, pill_color.lightened(0.35))

		# Right side of header: panic alert, co-op labels, or subtle dual badge
		if _panic_active:
			var warn_txt: String = "PANIC!"
			var warn_w: float = font.get_string_size(warn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var warn_rect := Rect2(card_size.x - warn_w - 20.0, header_y, warn_w + 12.0, pill_h)
			_pill_style.bg_color = Color(0.93, 0.26, 0.26, 0.35 + 0.35 * panic_pulse)
			_pill_style.border_color = WARN_COLOR.lerp(WARN_BRIGHT, panic_pulse)
			_pill_style.set_border_width_all(1)
			draw_style_box(_pill_style, warn_rect)
			var warn_pos := Vector2(
				warn_rect.position.x + 6.0,
				warn_rect.position.y + pill_h * 0.5 + font.get_ascent(10) * 0.34
			)
			draw_string(font, warn_pos, warn_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("fecaca"))
		elif _coop_enabled:
			var coop_txt: String = (
				"%s / %s" % [_left_label, _right_label]
				if _mode_tag == "CO-OP"
				else "CO-OP %s/%s" % [_left_label, _right_label]
			)
			var coop_w: float = font.get_string_size(coop_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var coop_pos := Vector2(
				card_size.x - coop_w - 9.0,
				header_y + pill_h * 0.5 + font.get_ascent(10) * 0.34
			)
			draw_string(font, coop_pos, coop_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color("e9d5ff"))
		else:
			var sub_txt: String = "%s  •  %s" % [_left_label, _right_label]
			var sub_w: float = font.get_string_size(sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10).x
			var sub_pos := Vector2(
				card_size.x - sub_w - 10.0,
				header_y + pill_h * 0.5 + font.get_ascent(10) * 0.34
			)
			draw_string(font, sub_pos, sub_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(0.68, 0.77, 0.88, 0.78))


func _draw_mouse_pad(
	rect: Rect2,
	st: HandVisualState,
	accent: Color,
	label_text: String,
	is_left: bool,
	font: Font,
	panic_pulse: float
) -> void:
	var warning: bool = _panic_active or st.tension > 0.6
	var warn_t: float = 1.0 if _panic_active else clampf((st.tension - 0.6) / 0.4, 0.0, 1.0)
	var pulse: float = 0.5 + 0.5 * sin(_anim_time * (20.0 if _panic_active else 14.0) + (0.0 if is_left else 1.7))
	var active_color: Color = accent.lerp(WARN_COLOR.lerp(WARN_BRIGHT, pulse * 0.55), warn_t)

	# Pad background and border
	_pad_style.bg_color = Color(0.032, 0.052, 0.092, 0.92)
	if warning:
		_pad_style.bg_color = _pad_style.bg_color.lerp(Color(0.24, 0.04, 0.06, 0.94), 0.25 + 0.30 * pulse * warn_t)
		_pad_style.border_color = WARN_COLOR.lerp(WARN_BRIGHT, pulse * 0.65)
		_pad_style.set_border_width_all(2 if _panic_active or st.tension > 0.8 else 1)
	elif st.anchored:
		_pad_style.border_color = accent
		_pad_style.set_border_width_all(1)
	elif st.pressed:
		_pad_style.border_color = Color(accent.r, accent.g, accent.b, 0.72)
		_pad_style.set_border_width_all(1)
	else:
		_pad_style.border_color = Color(accent.r, accent.g, accent.b, 0.32)
		_pad_style.set_border_width_all(1)
	draw_style_box(_pad_style, rect)

	# Subtle pad crosshair lines
	var pad_center: Vector2 = rect.get_center() + Vector2(0.0, 2.0)
	var grid_col := Color(accent.r, accent.g, accent.b, 0.11)
	draw_line(
		Vector2(rect.position.x + 8.0, pad_center.y),
		Vector2(rect.end.x - 8.0, pad_center.y),
		grid_col,
		1.0,
		true
	)
	draw_line(
		Vector2(pad_center.x, rect.position.y + 12.0),
		Vector2(pad_center.x, rect.end.y - 10.0),
		grid_col,
		1.0,
		true
	)

	# Top-left hand label and top-right status indicator
	if font != null:
		var lbl_pos := Vector2(rect.position.x + 6.0, rect.position.y + 12.0)
		draw_string(font, lbl_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, 10, active_color.lightened(0.2))

		var status_txt: String = ""
		var status_col: Color = active_color
		if warning and (st.anchored or st.pressed or _panic_active):
			status_txt = "STRAIN" if not _panic_active else "HOLD!"
			status_col = WARN_BRIGHT
		elif st.anchored:
			status_txt = "GRAB"
			status_col = accent.lightened(0.35)
		elif st.pressed:
			status_txt = "CLICK"
			status_col = Color(accent.r, accent.g, accent.b, 0.85)

		if not status_txt.is_empty():
			var sw: float = font.get_string_size(status_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 9).x
			draw_string(
				font,
				Vector2(rect.end.x - sw - 6.0, rect.position.y + 11.5),
				status_txt,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				9,
				status_col
			)

	# Compute mouse icon position with subtle jitter under high tension / panic
	var jitter: Vector2 = Vector2.ZERO
	if warning:
		var amp: float = (2.1 if _panic_active else 1.5) * maxf(warn_t, 0.55)
		var phase_shift: float = 0.0 if is_left else 2.3
		jitter = Vector2(
			sin(_anim_time * 57.0 + phase_shift) * amp,
			cos(_anim_time * 63.0 + phase_shift) * amp * 0.75
		)

	var mouse_pos: Vector2 = pad_center + st.offset + jitter
	# Keep mouse icon safely inside pad bounds
	mouse_pos.x = clampf(mouse_pos.x, rect.position.x + 16.0, rect.end.x - 16.0)
	mouse_pos.y = clampf(mouse_pos.y, rect.position.y + 20.0, rect.end.y - 20.0)

	# Faint motion tether from pad center to mouse icon
	if st.offset.length() > 2.2:
		var trail_col := Color(active_color.r, active_color.g, active_color.b, 0.32)
		draw_line(pad_center, mouse_pos, trail_col, 1.5, true)
		draw_circle(pad_center, 2.0, trail_col)

	# Subtle flexible cable from mouse nose toward top of pad
	var cable_anchor := Vector2(pad_center.x, rect.position.y + 2.0)
	var mouse_nose: Vector2 = mouse_pos + Vector2(0.0, -14.0).rotated(st.tilt)
	var cable_mid := Vector2((cable_anchor.x + mouse_nose.x) * 0.5, minf(cable_anchor.y, mouse_nose.y) + 4.0)
	var cable_col := Color(active_color.r, active_color.g, active_color.b, 0.28)
	draw_polyline(PackedVector2Array([cable_anchor, cable_mid, mouse_nose]), cable_col, 1.2, true)

	# Stylized procedural mouse icon
	_draw_mouse_icon(mouse_pos, st.tilt, st, active_color, warning, pulse)

	# Tension bar along the bottom edge of the pad
	var bar_x: float = rect.position.x + 6.0
	var bar_w: float = rect.size.x - 12.0
	var bar_y: float = rect.end.y - 6.0
	var bar_h: float = 3.0
	draw_rect(Rect2(bar_x, bar_y, bar_w, bar_h), Color(1.0, 1.0, 1.0, 0.08), true)
	if st.tension > 0.01 or _panic_active:
		var fill_ratio: float = maxf(st.tension, 0.85 if _panic_active else 0.0)
		var bar_col: Color = accent
		if fill_ratio > 0.6 or _panic_active:
			bar_col = WARN_COLOR.lerp(WARN_BRIGHT, panic_pulse * 0.45)
		elif fill_ratio > 0.35:
			bar_col = accent.lerp(Color("fbbf24"), (fill_ratio - 0.35) / 0.25)
		draw_rect(Rect2(bar_x, bar_y, bar_w * clampf(fill_ratio, 0.0, 1.0), bar_h), bar_col, true)


func _draw_mouse_icon(
	center: Vector2,
	tilt: float,
	st: HandVisualState,
	active_color: Color,
	warning: bool,
	pulse: float
) -> void:
	draw_set_transform(center, tilt, Vector2.ONE)

	# Soft glow aura when pressed, anchored, or warning
	var glow_alpha: float = st.glow_strength * (0.36 if st.anchored else 0.22)
	if warning:
		glow_alpha = maxf(glow_alpha, 0.22 + 0.22 * pulse)
	if glow_alpha > 0.02:
		var aura_col := Color(active_color.r, active_color.g, active_color.b, glow_alpha)
		draw_circle(Vector2.ZERO, 17.5 if st.anchored else 15.0, aura_col)

	# Outer mouse shell silhouette (top-down smooth contour)
	var body_pts: PackedVector2Array = _build_mouse_contour(11.0, 15.0)
	var body_fill := Color(0.11, 0.15, 0.23, 0.98)
	if st.anchored:
		body_fill = body_fill.lerp(active_color, 0.22)
	draw_colored_polygon(body_pts, body_fill)

	# Left & Right clickable button halves on the upper section of the mouse
	var lit: bool = st.pressed or st.anchored or warning
	var btn_intensity: float = 0.0
	if warning:
		btn_intensity = 0.65 + 0.35 * pulse
	elif st.anchored:
		btn_intensity = 1.0
	elif st.pressed:
		btn_intensity = 0.78

	var left_btn_pts: PackedVector2Array = _build_button_half(-1.0, 10.0, 14.0)
	var right_btn_pts: PackedVector2Array = _build_button_half(1.0, 10.0, 14.0)

	var idle_btn_col := Color(0.18, 0.24, 0.34, 0.95)
	var left_btn_col: Color = idle_btn_col
	var right_btn_col: Color = idle_btn_col
	if lit:
		left_btn_col = idle_btn_col.lerp(active_color.lightened(0.25 if st.anchored else 0.12), btn_intensity)
		right_btn_col = idle_btn_col.lerp(active_color.lightened(0.10), btn_intensity * 0.85)

	draw_colored_polygon(left_btn_pts, left_btn_col)
	draw_colored_polygon(right_btn_pts, right_btn_col)

	# Button separator seams (horizontal across shoulders + vertical between LMB/RMB)
	var seam_col := Color(0.05, 0.08, 0.13, 0.92)
	draw_line(Vector2(-10.2, -1.5), Vector2(10.2, -1.5), seam_col, 1.3, true)
	draw_line(Vector2(0.0, -14.5), Vector2(0.0, -1.5), seam_col, 1.4, true)

	# Scroll wheel pill
	var wheel_col: Color = Color.WHITE if st.anchored else Color(0.74, 0.84, 0.94, 0.85)
	draw_line(Vector2(0.0, -11.0), Vector2(0.0, -5.0), wheel_col, 2.4, true)

	# Subtle palm LED accent strip on lower body
	var led_col: Color = active_color if (st.anchored or warning) else Color(active_color.r, active_color.g, active_color.b, 0.55)
	draw_arc(Vector2(0.0, 5.5), 4.6, 0.25 * PI, 0.75 * PI, 10, led_col, 1.8, true)

	# Crisp outer shell rim
	var rim_pts := PackedVector2Array(body_pts)
	rim_pts.append(body_pts[0])
	var rim_col: Color = active_color.lightened(0.28) if (st.anchored or warning) else Color(0.62, 0.74, 0.88, 0.72)
	draw_polyline(rim_pts, rim_col, 1.6 if (st.anchored or warning) else 1.2, true)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _build_mouse_contour(rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var steps: int = 20
	for i in range(steps):
		var a: float = TAU * float(i) / float(steps)
		var x: float = cos(a) * rx
		var y: float = sin(a) * ry
		# Taper slightly narrower toward the front nose (negative y)
		if y < 0.0:
			x *= lerpf(1.0, 0.88, clampf(-y / ry, 0.0, 1.0))
		pts.append(Vector2(x, y))
	return pts


func _build_button_half(side_sign: float, rx: float, ry: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.append(Vector2(side_sign * 0.9, -2.0))
	pts.append(Vector2(side_sign * 0.9, -ry + 0.4))
	var steps: int = 7
	for i in range(1, steps + 1):
		var frac: float = float(i) / float(steps)
		var angle: float = lerpf(-PI * 0.5, 0.0, frac) if side_sign > 0.0 else lerpf(-PI * 0.5, -PI, frac)
		var x: float = cos(angle) * rx
		var y: float = sin(angle) * ry
		if y < 0.0:
			x *= lerpf(1.0, 0.88, clampf(-y / ry, 0.0, 1.0))
		y = minf(y, -2.0)
		pts.append(Vector2(x, y))
	return pts


func _mode_pill_color(tag: String) -> Color:
	match tag:
		"2-MICE":
			return Color("14b8a6")
		"CO-OP":
			return Color("a855f7")
		"1-MOUSE":
			return Color("f59e0b")
		"GAMEPAD":
			return Color("38bdf8")
		_:
			return LEFT_COLOR


func _get_hand_state(hand: StringName) -> HandVisualState:
	if hand == &"left" or String(hand).to_lower() == "left":
		return _left_state
	return _right_state
