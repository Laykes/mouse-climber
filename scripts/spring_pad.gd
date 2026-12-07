class_name SpringPad
extends Area2D

## Cushioned bounce pad that launches the climber along bounce_velocity on contact.
## Skips procedural placeholder drawing when CustomSprite has a Texture2D assigned.

signal pad_bounced(climber: Climber, launch_vel: Vector2)

@export var bounce_velocity: Vector2 = Vector2(0.0, -760.0)
@export var pad_size: Vector2 = Vector2(96.0, 24.0)
@export var cooldown_sec: float = 0.25

var _cooldown: float = 0.0
var _bounce_anim: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_sync_collision_shape()
	_sync_custom_sprite_scale(1.0, 1.0)
	queue_redraw()


func configure(world_pos: Vector2, launch_vel: Vector2, size: Vector2 = Vector2(96.0, 24.0)) -> void:
	position = world_pos
	bounce_velocity = launch_vel
	pad_size = size
	if is_inside_tree():
		_sync_collision_shape()
		_sync_custom_sprite_scale(1.0, 1.0)
		queue_redraw()


func reset_pad() -> void:
	_cooldown = 0.0
	_bounce_anim = 0.0
	_sync_custom_sprite_scale(1.0, 1.0)
	queue_redraw()


func _physics_process(delta: float) -> void:
	if _cooldown > 0.0:
		_cooldown = maxf(0.0, _cooldown - delta)
	else:
		for body in get_overlapping_bodies():
			if body is Climber:
				_trigger_bounce(body as Climber)
				break

	if _bounce_anim > 0.0:
		_bounce_anim = maxf(0.0, _bounce_anim - delta * 4.5)
		_sync_custom_sprite_scale(1.0 + _bounce_anim * 0.14, 1.0 - _bounce_anim * 0.22)
		queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if _cooldown > 0.0:
		return
	if body is Climber:
		_trigger_bounce(body as Climber)


func _trigger_bounce(climber: Climber) -> void:
	_cooldown = cooldown_sec
	_bounce_anim = 1.0
	climber.apply_external_launch(bounce_velocity)
	pad_bounced.emit(climber, bounce_velocity)
	queue_redraw()


func _sync_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var rect := RectangleShape2D.new()
	rect.size = pad_size
	col.shape = rect


func _sync_custom_sprite_scale(mult_x: float, mult_y: float) -> void:
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite == null or sprite.texture == null:
		return
	var tsz: Vector2 = sprite.texture.get_size()
	if tsz.x <= 0.0 or tsz.y <= 0.0:
		return
	var base_sc: float = (pad_size.x * 1.18) / tsz.x
	sprite.scale = Vector2(base_sc * mult_x, base_sc * mult_y)


func _draw() -> void:
	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	if custom_sprite != null and custom_sprite.texture != null:
		# Shape-accurate drop shadow behind the spring pad sprite
		var tsz: Vector2 = custom_sprite.texture.get_size()
		draw_set_transform(custom_sprite.position + Vector2(4.0, 7.0), custom_sprite.rotation, custom_sprite.scale)
		draw_texture_rect(custom_sprite.texture, Rect2(-tsz * 0.5, tsz), false, Color(0.05, 0.03, 0.02, 0.38))
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		return

	var half_w: float = pad_size.x * 0.5
	var half_h: float = pad_size.y * 0.5
	var compress_y: float = _bounce_anim * 6.0

	# Base metal bracket
	var base_rect := Rect2(Vector2(-half_w * 0.9, half_h - 6.0), Vector2(pad_size.x * 0.9, 8.0))
	draw_rect(base_rect, Color("334155"), true)

	# Spring coils underneath pad
	for cx in [-half_w * 0.5, 0.0, half_w * 0.5]:
		draw_line(
			Vector2(cx - 5.0, half_h - 6.0),
			Vector2(cx + 5.0, -half_h + 8.0 + compress_y),
			Color("94a3b8"),
			3.0,
			true
		)
		draw_line(
			Vector2(cx + 5.0, half_h - 6.0),
			Vector2(cx - 5.0, -half_h + 8.0 + compress_y),
			Color("cbd5e1"),
			2.2,
			true
		)

	# Cushioned glowing pad surface
	var top_rect := Rect2(
		Vector2(-half_w, -half_h + compress_y),
		Vector2(pad_size.x, 12.0)
	)
	draw_rect(top_rect, Color("84cc16"), true)
	draw_rect(top_rect, Color("ecfccb"), false, 2.2)

	# Upward chevron pointing toward launch direction
	var dir: Vector2 = bounce_velocity.normalized()
	var center := Vector2(0.0, -half_h - 14.0 + compress_y)
	var perp := Vector2(-dir.y, dir.x)
	var tip: Vector2 = center + dir * 11.0
	var wing_l: Vector2 = center - dir * 3.0 + perp * 9.0
	var wing_r: Vector2 = center - dir * 3.0 - perp * 9.0
	draw_polyline(PackedVector2Array([wing_l, tip, wing_r]), Color("bef264"), 3.2, true)
