class_name HazardBird
extends Area2D

## Patrolling alpine bird hazard that swoops back and forth along patrol_offset.
## Can be swatted away by a climber's hand via try_swat(), stunning/shooing it for 4.0s.
## Skips procedural bird body/wing drawing when CustomSprite has a Texture2D assigned.

signal bird_hit_climber(climber: Node2D, impulse: Vector2)
signal bird_swatted(bird: HazardBird)

const SWAT_RADIUS: float = 48.0
const STUN_DURATION: float = 4.0
const HIT_COOLDOWN_SEC: float = 1.2

@export var patrol_offset: Vector2 = Vector2(260.0, 0.0)
@export var patrol_speed: float = 1.4
@export var knockback_speed: float = 460.0

var _origin_pos: Vector2 = Vector2.ZERO
var _has_origin: bool = false
var _patrol_time: float = 0.0
var _wing_phase: float = 0.0
var _stun_timer: float = 0.0
var _hit_cooldown: float = 0.0
var _facing_x: float = 1.0
var _current_vel: Vector2 = Vector2.ZERO
var _reversal_warning: bool = false
var _shoo_offset: Vector2 = Vector2.ZERO
var _shoo_dir: Vector2 = Vector2.UP


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	if not _has_origin:
		_origin_pos = position
		_has_origin = true
	body_entered.connect(_on_body_entered)
	_sync_custom_sprite()
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_patrol_offset: Vector2,
	p_speed: float = 1.4,
	p_knockback_speed: float = 460.0
) -> void:
	_origin_pos = world_pos
	_has_origin = true
	position = world_pos
	patrol_offset = p_patrol_offset
	patrol_speed = maxf(0.1, p_speed)
	knockback_speed = maxf(60.0, p_knockback_speed)
	_patrol_time = 0.0
	_stun_timer = 0.0
	_hit_cooldown = 0.0
	_shoo_offset = Vector2.ZERO
	_current_vel = Vector2.ZERO
	_facing_x = -1.0 if patrol_offset.x < 0.0 else 1.0
	_reversal_warning = false
	if is_inside_tree():
		_sync_custom_sprite()
		queue_redraw()


func try_swat(hand_world_pos: Vector2) -> bool:
	if _stun_timer > 0.0:
		return false
	if hand_world_pos.distance_to(global_position) <= SWAT_RADIUS:
		_stun_timer = STUN_DURATION
		var away: Vector2 = global_position - hand_world_pos
		_shoo_dir = away.normalized() if away.length_squared() > 0.01 else Vector2(0.0, -1.0)
		if _shoo_dir.y > -0.2:
			_shoo_dir = (_shoo_dir + Vector2(0.0, -0.5)).normalized()
		_reversal_warning = false
		_sync_custom_sprite()
		bird_swatted.emit(self)
		queue_redraw()
		return true
	return false


func reset_bird() -> void:
	_patrol_time = 0.0
	_wing_phase = 0.0
	_stun_timer = 0.0
	_hit_cooldown = 0.0
	_shoo_offset = Vector2.ZERO
	_current_vel = Vector2.ZERO
	_reversal_warning = false
	_facing_x = -1.0 if patrol_offset.x < 0.0 else 1.0
	if _has_origin:
		position = _origin_pos
	_sync_custom_sprite()
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)

	if _stun_timer > 0.0:
		_stun_timer = maxf(0.0, _stun_timer - delta)
		_wing_phase += delta * 22.0
		var stun_ratio: float = _stun_timer / STUN_DURATION
		var retreat_factor: float = sin(stun_ratio * PI)
		_shoo_offset = _shoo_dir * (38.0 * retreat_factor) + Vector2(0.0, sin(_wing_phase) * 4.0)
		var base_t: float = 0.5 - 0.5 * cos(_patrol_time * patrol_speed)
		position = _origin_pos + patrol_offset * base_t + _shoo_offset
		_current_vel = Vector2.ZERO
		_reversal_warning = false
		_sync_custom_sprite()
		queue_redraw()
		return

	_shoo_offset = Vector2.ZERO
	var prev_pos: Vector2 = position
	_patrol_time += delta
	var phase: float = _patrol_time * patrol_speed
	var cos_p: float = cos(phase)
	var t: float = 0.5 - 0.5 * cos_p
	position = _origin_pos + patrol_offset * t

	_current_vel = (position - prev_pos) / maxf(delta, 0.0001)
	if absf(_current_vel.x) > 4.0:
		_facing_x = 1.0 if _current_vel.x >= 0.0 else -1.0

	# Show bright "!" warning near peak patrol reversal right before swooping back
	_reversal_warning = patrol_offset.length_squared() > 16.0 and absf(cos_p) > 0.80

	var speed_boost: float = 1.0 + clampf(_current_vel.length() / 320.0, 0.0, 1.0)
	_wing_phase += delta * 12.0 * speed_boost

	if _hit_cooldown <= 0.0:
		for body in get_overlapping_bodies():
			if body is Climber:
				_strike_climber(body as Node2D)
				break

	_sync_custom_sprite()
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if _stun_timer > 0.0 or _hit_cooldown > 0.0:
		return
	if body is Climber:
		_strike_climber(body)


func _strike_climber(body: Node2D) -> void:
	_hit_cooldown = HIT_COOLDOWN_SEC
	var push_dir: Vector2 = Vector2.ZERO
	if _current_vel.length_squared() > 25.0:
		push_dir = _current_vel.normalized()
	else:
		var diff: Vector2 = body.global_position - global_position
		push_dir = diff.normalized() if diff.length_squared() > 0.001 else Vector2(_facing_x, -0.3).normalized()

	push_dir = (push_dir + Vector2(0.0, -0.25)).normalized()
	var impulse: Vector2 = push_dir * knockback_speed

	if body.has_method("apply_knockback"):
		body.call("apply_knockback", impulse, true)
	elif body.has_method("apply_external_launch"):
		body.call("apply_external_launch", impulse)

	bird_hit_climber.emit(body, impulse)
	queue_redraw()


func _sync_custom_sprite() -> void:
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite == null:
		return
	sprite.flip_h = _facing_x < 0.0
	if _stun_timer > 0.0:
		sprite.modulate = Color(1.0, 1.0, 1.0, 0.48)
		sprite.rotation = sin(_wing_phase * 0.7) * 0.35
	else:
		sprite.modulate = Color(1.0, 1.0, 1.0, 1.0)
		sprite.rotation = clampf(_current_vel.y * 0.0008, -0.25, 0.25)


func _draw() -> void:
	# Faint dotted flight track along patrol_offset
	if patrol_offset.length_squared() > 16.0:
		var start_local: Vector2 = _origin_pos - position
		var end_local: Vector2 = (_origin_pos + patrol_offset) - position
		_draw_dotted_track(start_local, end_local)

	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	if has_custom_art:
		var tsz: Vector2 = custom_sprite.texture.get_size()
		var sx: float = -custom_sprite.scale.x if custom_sprite.flip_h else custom_sprite.scale.x
		draw_set_transform(custom_sprite.position + Vector2(8.0, 14.0), custom_sprite.rotation, Vector2(sx, custom_sprite.scale.y))
		draw_texture_rect(
			custom_sprite.texture,
			Rect2(-tsz * 0.5, tsz),
			false,
			Color(0.04, 0.03, 0.02, 0.28 * custom_sprite.modulate.a)
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_draw_procedural_bird()

	# Stunned circling stars
	if _stun_timer > 0.0:
		for i in range(3):
			var a: float = _wing_phase * 0.45 + float(i) * (TAU / 3.0)
			var star_pos := Vector2(cos(a) * 18.0, -24.0 + sin(a) * 6.0)
			draw_circle(star_pos, 3.4, Color("fde047"))

	# Bright "!" reversal swoop warning
	if _reversal_warning and _stun_timer <= 0.0:
		var pulse: float = 0.75 + 0.25 * sin(_patrol_time * 24.0)
		var badge_pos := Vector2(0.0, -34.0)
		draw_circle(badge_pos, 11.0 * pulse, Color(0.95, 0.20, 0.18, 0.90))
		draw_arc(badge_pos, 11.5 * pulse, 0.0, TAU, 18, Color("fef08a"), 2.0, true)
		var font: Font = ThemeDB.fallback_font
		if font != null:
			draw_string(
				font,
				badge_pos + Vector2(-4.0, 6.0),
				"!",
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				16,
				Color("fef9c3")
			)


func _draw_procedural_bird() -> void:
	var dir_x: float = _facing_x
	var alpha: float = 0.45 if _stun_timer > 0.0 else 1.0
	var wing_flap: float = sin(_wing_phase) * 15.0

	var body_col := Color(0.20, 0.24, 0.34, alpha)
	var wing_col := Color(0.32, 0.38, 0.52, alpha)
	var accent_col := Color(0.96, 0.62, 0.16, alpha)

	# Tail feathers
	var tail := PackedVector2Array([
		Vector2(-dir_x * 12.0, 0.0),
		Vector2(-dir_x * 26.0, -7.0),
		Vector2(-dir_x * 22.0, 2.0),
		Vector2(-dir_x * 25.0, 8.0),
	])
	draw_colored_polygon(tail, body_col)

	# Back wing
	var back_wing := PackedVector2Array([
		Vector2(-dir_x * 4.0, -3.0),
		Vector2(-dir_x * 14.0, -14.0 - wing_flap * 0.45),
		Vector2(dir_x * 5.0, -7.0 - wing_flap * 0.25),
	])
	draw_colored_polygon(back_wing, wing_col.darkened(0.2))

	# Sleek torso
	var torso := PackedVector2Array([
		Vector2(-dir_x * 15.0, 3.0),
		Vector2(-dir_x * 6.0, -9.0),
		Vector2(dir_x * 13.0, -7.0),
		Vector2(dir_x * 17.0, 2.0),
		Vector2(dir_x * 4.0, 10.0),
		Vector2(-dir_x * 11.0, 8.0),
	])
	draw_colored_polygon(torso, body_col)

	# Front articulated wing
	var front_wing := PackedVector2Array([
		Vector2(-dir_x * 4.0, 2.0),
		Vector2(-dir_x * 13.0, -10.0 + wing_flap * 0.55),
		Vector2(dir_x * 7.0, 2.0),
	])
	draw_colored_polygon(front_wing, wing_col)

	# Sharp beak
	var beak := PackedVector2Array([
		Vector2(dir_x * 15.0, -4.0),
		Vector2(dir_x * 25.0, -1.0),
		Vector2(dir_x * 15.0, 3.0),
	])
	draw_colored_polygon(beak, accent_col)

	# Fierce eye
	draw_circle(Vector2(dir_x * 11.0, -3.5), 3.0, Color(1.0, 0.95, 0.65, alpha))
	draw_circle(Vector2(dir_x * 12.0, -3.5), 1.4, Color(0.08, 0.08, 0.12, alpha))


func _draw_dotted_track(a: Vector2, b: Vector2) -> void:
	var diff: Vector2 = b - a
	var dist: float = diff.length()
	if dist < 1.0:
		return
	var dir: Vector2 = diff / dist
	var step: float = 16.0
	var cur: float = 0.0
	var dot_col := Color(0.95, 0.72, 0.55, 0.24)
	while cur <= dist:
		draw_circle(a + dir * cur, 2.0, dot_col)
		cur += step
	draw_arc(a, 5.0, 0.0, TAU, 12, Color(0.95, 0.72, 0.55, 0.26), 1.4, true)
	draw_arc(b, 5.0, 0.0, TAU, 12, Color(0.95, 0.72, 0.55, 0.26), 1.4, true)
