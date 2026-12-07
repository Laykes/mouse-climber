class_name BumperPad
extends Area2D

## Pinball-style radial bumper that knocks/launches the climber outward on contact.
## Skips procedural pinball body drawing when CustomSprite has a Texture2D assigned,
## while retaining a subtle pulse ring on impact.

signal bumper_hit(climber: Node2D, impulse: Vector2)

@export var radius: float = 28.0
@export var bounce_speed: float = 640.0
@export var cooldown_sec: float = 0.22

var _cooldown: float = 0.0
var _pulse_anim: float = 0.0
var _idle_time: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_sync_collision_shape()
	_sync_custom_sprite_scale(1.0)
	queue_redraw()


func configure(world_pos: Vector2, p_radius: float = 28.0, p_bounce_speed: float = 640.0) -> void:
	position = world_pos
	radius = maxf(10.0, p_radius)
	bounce_speed = maxf(50.0, p_bounce_speed)
	if is_inside_tree():
		_sync_collision_shape()
		_sync_custom_sprite_scale(1.0)
		queue_redraw()


func _physics_process(delta: float) -> void:
	_idle_time += delta

	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	else:
		for body in get_overlapping_bodies():
			if body is Climber:
				_trigger_bumper(body as Node2D)
				break

	if _pulse_anim > 0.0:
		_pulse_anim = maxf(0.0, _pulse_anim - delta * 4.8)
		var pop: float = 1.0 + sin(_pulse_anim * PI) * 0.26 if _pulse_anim > 0.001 else 1.0
		_sync_custom_sprite_scale(pop)
		queue_redraw()
	else:
		queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if _cooldown > 0.0:
		return
	if body is Climber:
		_trigger_bumper(body)


func _trigger_bumper(body: Node2D) -> void:
	_cooldown = cooldown_sec
	_pulse_anim = 1.0

	var diff: Vector2 = body.global_position - global_position
	var dir: Vector2 = diff.normalized() if diff.length_squared() > 0.0001 else Vector2.UP
	if dir.y > -0.15:
		dir = (dir + Vector2(0.0, -0.35)).normalized()

	var impulse: Vector2 = dir * bounce_speed
	if body.has_method("apply_knockback"):
		body.call("apply_knockback", impulse, true)
	elif body.has_method("apply_external_launch"):
		body.call("apply_external_launch", impulse)

	bumper_hit.emit(body, impulse)
	queue_redraw()


func _sync_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var circle := CircleShape2D.new()
	circle.radius = radius
	col.shape = circle


func _sync_custom_sprite_scale(mult: float) -> void:
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return
	var tsz: Vector2 = sprite.texture.get_size()
	var max_dim: float = maxf(1.0, maxf(tsz.x, tsz.y))
	var base_sc: float = (radius * 2.30) / max_dim
	sprite.scale = Vector2(base_sc * mult, base_sc * mult)


func _draw() -> void:
	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	# Expanding pulse ring (drawn even when CustomSprite is assigned)
	if _pulse_anim > 0.01:
		var expand: float = 1.0 - _pulse_anim
		var ring_r: float = radius * (1.05 + expand * 0.85)
		draw_arc(
			Vector2.ZERO,
			ring_r,
			0.0,
			TAU,
			32,
			Color(1.0, 0.45, 0.85, _pulse_anim * 0.85),
			3.5,
			true
		)

	if has_custom_art:
		var tsz: Vector2 = custom_sprite.texture.get_size()
		draw_set_transform(custom_sprite.position + Vector2(4.0, 7.0), custom_sprite.rotation, custom_sprite.scale)
		draw_texture_rect(custom_sprite.texture, Rect2(-tsz * 0.5, tsz), false, Color(0.05, 0.03, 0.02, 0.38))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var squash_scale: float = 1.0 + sin(_pulse_anim * PI) * 0.24
	var draw_r: float = radius * squash_scale
	var idle_glow: float = 0.72 + 0.28 * sin(_idle_time * 4.2)

	# Outer neon pinball halo
	draw_circle(Vector2.ZERO, draw_r + 6.0, Color(0.96, 0.22, 0.68, 0.20 * idle_glow))

	# Metallic base rim + glowing magenta body
	draw_circle(Vector2.ZERO, draw_r, Color("1e1b4b"))
	draw_circle(Vector2.ZERO, draw_r * 0.88, Color("ec4899"))
	draw_arc(Vector2.ZERO, draw_r * 0.94, 0.0, TAU, 32, Color("fbcfe8"), 3.2, true)

	# Inner bright ring
	draw_circle(Vector2.ZERO, draw_r * 0.62, Color("be185d"))
	draw_arc(Vector2.ZERO, draw_r * 0.62, 0.0, TAU, 28, Color("fde047"), 2.4, true)

	# Radial 6-point star in center
	var star_pts := PackedVector2Array()
	var points_count: int = 12
	var outer_star: float = draw_r * 0.50
	var inner_star: float = draw_r * 0.22
	var rot_offset: float = _idle_time * 0.8 + _pulse_anim * 1.2
	for i in range(points_count):
		var a: float = rot_offset + (TAU * float(i)) / float(points_count)
		var sr: float = outer_star if (i % 2 == 0) else inner_star
		star_pts.append(Vector2(cos(a) * sr, sin(a) * sr))
	draw_colored_polygon(star_pts, Color("fef08a"))

	# Center specular glint
	draw_circle(Vector2(-draw_r * 0.16, -draw_r * 0.18), draw_r * 0.12, Color(1.0, 1.0, 1.0, 0.85))
