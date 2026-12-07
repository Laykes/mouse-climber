class_name ClimbBell
extends Area2D

## Interactive brass bell that can be rung by a climber's hand (checkpoint or milestone bell).
## Skips procedural brass bell drawing when CustomSprite has a Texture2D assigned,
## while preserving glow ripples and checkpoint rings.

signal bell_rung(bell: ClimbBell, hand: StringName)

const RING_RADIUS: float = 50.0
const RING_COOLDOWN_SEC: float = 1.0

@export var label_text: String = "BELL"
@export var is_checkpoint: bool = false
@export var section_index: int = 0

var _cooldown: float = 0.0
var _swing_amp: float = 0.0
var _swing_time: float = 0.0
var _swing_angle: float = 0.0
var _glow_anim: float = 0.0
var _idle_time: float = 0.0
var _rung_once: bool = false


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	monitorable = true
	queue_redraw()


func configure(
	world_pos: Vector2,
	bell_label: String = "BELL",
	checkpoint_flag: bool = false,
	sec_idx: int = 0
) -> void:
	position = world_pos
	label_text = bell_label
	is_checkpoint = checkpoint_flag
	section_index = sec_idx
	if is_inside_tree():
		queue_redraw()


func try_ring(hand_world_pos: Vector2, hand: StringName) -> bool:
	if _cooldown > 0.0:
		return false
	if hand_world_pos.distance_to(global_position) <= RING_RADIUS:
		_cooldown = RING_COOLDOWN_SEC
		_swing_amp = 0.62
		_swing_time = 0.0
		_glow_anim = 1.0
		_rung_once = true
		bell_rung.emit(self, hand)
		queue_redraw()
		return true
	return false


func reset_bell() -> void:
	_cooldown = 0.0
	_swing_amp = 0.0
	_swing_time = 0.0
	_swing_angle = 0.0
	_glow_anim = 0.0
	_rung_once = false
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite != null:
		sprite.rotation = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_idle_time += delta
	var needs_redraw: bool = is_checkpoint

	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)

	if _swing_amp > 0.004:
		_swing_time += delta
		_swing_amp = maxf(0.0, _swing_amp - delta * 0.42)
		_swing_angle = sin(_swing_time * 16.0) * _swing_amp
		needs_redraw = true
	elif _swing_angle != 0.0:
		_swing_angle = 0.0
		needs_redraw = true

	if _glow_anim > 0.0:
		_glow_anim = maxf(0.0, _glow_anim - delta * 1.4)
		needs_redraw = true

	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite != null and sprite.texture != null:
		sprite.rotation = _swing_angle

	if needs_redraw:
		queue_redraw()


func _draw() -> void:
	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	# Ambient checkpoint halo / ring (kept for both procedural and CustomSprite)
	if is_checkpoint:
		var pulse: float = 0.65 + 0.35 * sin(_idle_time * 3.8)
		var ring_col: Color = Color(0.20, 0.92, 0.72, 0.45 * pulse) if _rung_once else Color(0.98, 0.80, 0.24, 0.38 * pulse)
		draw_arc(Vector2.ZERO, 30.0 + pulse * 3.0, 0.0, TAU, 32, ring_col, 2.5, true)
		draw_circle(Vector2.ZERO, 26.0, Color(ring_col.r, ring_col.g, ring_col.b, 0.10 * pulse))

	# Expanding golden sound-wave glow rings when rung
	if _glow_anim > 0.01:
		var expand: float = 1.0 - _glow_anim
		draw_arc(
			Vector2.ZERO,
			26.0 + expand * 46.0,
			0.0,
			TAU,
			36,
			Color(1.0, 0.90, 0.38, _glow_anim * 0.90),
			3.2,
			true
		)
		draw_arc(
			Vector2.ZERO,
			18.0 + expand * 28.0,
			0.0,
			TAU,
			32,
			Color(1.0, 0.96, 0.72, _glow_anim * 0.65),
			2.0,
			true
		)

	if has_custom_art:
		var tsz: Vector2 = custom_sprite.texture.get_size()
		draw_set_transform(custom_sprite.position + Vector2(5.0, 8.0), custom_sprite.rotation, custom_sprite.scale)
		draw_texture_rect(custom_sprite.texture, Rect2(-tsz * 0.5, tsz), false, Color(0.05, 0.03, 0.02, 0.38))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_draw_procedural_bell()

	# Crisp label below bell
	if not label_text.is_empty():
		var font: Font = ThemeDB.fallback_font
		if font != null:
			var label_col: Color = Color("a7f3d0") if (is_checkpoint and _rung_once) else Color("fef08a")
			var approx_w: float = float(label_text.length()) * 7.2
			draw_string(
				font,
				Vector2(-approx_w * 0.5, 38.0),
				label_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				12,
				label_col
			)


func _draw_procedural_bell() -> void:
	var pivot := Vector2(0.0, -18.0)

	# Mounting iron bracket
	draw_line(Vector2(-14.0, -21.0), Vector2(14.0, -21.0), Color("475569"), 4.5, true)
	draw_circle(pivot, 4.5, Color("94a3b8"))

	# Swinging clapper (trails slightly behind bell angle)
	var clapper_angle: float = _swing_angle * 1.32
	var clapper_dir := Vector2(sin(clapper_angle), cos(clapper_angle))
	var clapper_pos: Vector2 = pivot + clapper_dir * 34.0
	draw_line(pivot + clapper_dir * 12.0, clapper_pos, Color("78350f"), 2.6, true)
	draw_circle(clapper_pos, 4.8, Color("b45309"))
	draw_circle(clapper_pos + Vector2(-1.2, -1.2), 1.8, Color("fde68a"))

	# Rotated golden brass bell body around top pivot
	var local_profile: Array[Vector2] = [
		Vector2(-5.0, 0.0),
		Vector2(5.0, 0.0),
		Vector2(12.0, 9.0),
		Vector2(15.0, 22.0),
		Vector2(21.0, 31.0),
		Vector2(-21.0, 31.0),
		Vector2(-15.0, 22.0),
		Vector2(-12.0, 9.0),
	]
	var bell_pts := PackedVector2Array()
	bell_pts.resize(local_profile.size())
	var cos_a: float = cos(_swing_angle)
	var sin_a: float = sin(_swing_angle)
	for i in range(local_profile.size()):
		var lp: Vector2 = local_profile[i]
		var rx: float = lp.x * cos_a - lp.y * sin_a
		var ry: float = lp.x * sin_a + lp.y * cos_a
		bell_pts[i] = pivot + Vector2(rx, ry)

	var body_col: Color = Color("f59e0b").lightened(_glow_anim * 0.28)
	draw_colored_polygon(bell_pts, body_col)

	# Flared rim band
	var rim_l: Vector2 = bell_pts[5]
	var rim_r: Vector2 = bell_pts[4]
	draw_line(rim_l, rim_r, Color("fef08a"), 3.2, true)

	# Outline
	var border := PackedVector2Array(bell_pts)
	border.append(bell_pts[0])
	draw_polyline(border, Color("78350f"), 2.0, true)

	# Specular highlight streak
	var h1_local := Vector2(-6.0, 7.0)
	var h2_local := Vector2(-11.0, 24.0)
	var h1: Vector2 = pivot + Vector2(h1_local.x * cos_a - h1_local.y * sin_a, h1_local.x * sin_a + h1_local.y * cos_a)
	var h2: Vector2 = pivot + Vector2(h2_local.x * cos_a - h2_local.y * sin_a, h2_local.x * sin_a + h2_local.y * cos_a)
	draw_line(h1, h2, Color(1.0, 0.98, 0.82, 0.72), 3.0, true)
