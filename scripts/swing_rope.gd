class_name SwingRope
extends Node2D

## Pendulum vine/rope anchored at global_position with a grabbable knot tip.
## Climbers pump angular momentum with mouse motion and fling off on release.
## Preserves CustomSprite positioned dynamically at the rope tip.

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")

@export var rope_length: float = 145.0
@export var max_angle: float = 1.25
@export var grab_radius: float = 30.0
@export var damping: float = 0.28
@export var pump_gain: float = 0.048

var angle: float = 0.0
var angular_vel: float = 0.0
var frame_displacement: Vector2 = Vector2.ZERO
var current_velocity: Vector2 = Vector2.ZERO

var _grabbed_by: Array[StringName] = []


func _ready() -> void:
	_sync_custom_sprite()
	queue_redraw()


func configure(
	anchor_pos: Vector2,
	p_rope_length: float = 145.0,
	p_max_angle: float = 1.25,
	p_grab_radius: float = 30.0
) -> void:
	position = anchor_pos
	rope_length = maxf(45.0, p_rope_length)
	max_angle = clampf(p_max_angle, 0.25, 1.55)
	grab_radius = maxf(16.0, p_grab_radius)
	angle = 0.0
	angular_vel = 0.0
	frame_displacement = Vector2.ZERO
	current_velocity = Vector2.ZERO
	_grabbed_by.clear()
	if is_inside_tree():
		_sync_custom_sprite()
		queue_redraw()


func get_tip_world_pos() -> Vector2:
	return global_position + Vector2(sin(angle), cos(angle)) * rope_length


func apply_pump(pull_delta: Vector2, _delta: float) -> void:
	var tangent := Vector2(cos(angle), -sin(angle))
	var impulse: float = clampf(pull_delta.dot(tangent) * pump_gain, -2.8, 2.8)
	angular_vel = clampf(angular_vel + impulse, -3.6, 3.6)


func set_grabbed(hand: StringName, active: bool) -> void:
	var idx: int = _grabbed_by.find(hand)
	if active and idx == -1:
		_grabbed_by.append(hand)
		queue_redraw()
	elif not active and idx != -1:
		_grabbed_by.remove_at(idx)
		queue_redraw()


func is_grabbed() -> bool:
	return not _grabbed_by.is_empty()


func reset_rope() -> void:
	angle = 0.0
	angular_vel = 0.0
	frame_displacement = Vector2.ZERO
	current_velocity = Vector2.ZERO
	_grabbed_by.clear()
	_sync_custom_sprite()
	queue_redraw()


func _physics_process(delta: float) -> void:
	var prev_tip: Vector2 = Vector2(sin(angle), cos(angle)) * rope_length
	var angular_acc: float = -(980.0 / maxf(40.0, rope_length)) * sin(angle) - angular_vel * damping
	angular_vel += angular_acc * delta
	angular_vel = clampf(angular_vel, -3.6, 3.6)
	angle += angular_vel * delta
	if absf(angle) > max_angle:
		angle = clampf(angle, -max_angle, max_angle)
		angular_vel *= -0.35

	var new_tip: Vector2 = Vector2(sin(angle), cos(angle)) * rope_length
	frame_displacement = new_tip - prev_tip
	current_velocity = frame_displacement / maxf(delta, 0.0001)
	_sync_custom_sprite()
	queue_redraw()


func _sync_custom_sprite() -> void:
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite == null:
		return
	sprite.position = Vector2(sin(angle), cos(angle)) * rope_length
	sprite.rotation = -angle


func _draw() -> void:
	var tip_local: Vector2 = Vector2(sin(angle), cos(angle)) * rope_length

	# Faint dotted swing arc preview
	var arc_segs: int = 16
	for i in range(arc_segs + 1):
		var a: float = lerpf(-max_angle, max_angle, float(i) / float(arc_segs))
		var pt := Vector2(sin(a), cos(a)) * rope_length
		draw_circle(pt, 2.0, Color(0.55, 0.92, 0.62, 0.22))

	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	# Anchor knot / branch bracket + leafy vine rope (kept even with CustomSprite tip knot)
	draw_circle(Vector2.ZERO, 9.0, Color("5c3a21"))
	draw_arc(Vector2.ZERO, 9.5, 0.0, TAU, 16, Color("86efac"), 2.0, true)

	var segs: int = 8
	var prev_p := Vector2.ZERO
	for i in range(1, segs + 1):
		var frac: float = float(i) / float(segs)
		var p: Vector2 = tip_local * frac
		draw_line(prev_p, p, Color("3f6212"), 6.5, true)
		draw_line(prev_p, p, Color("84cc16"), 2.4, true)
		if i < segs and i % 2 == 0:
			var leaf_side: float = 1.0 if (i % 4 == 0) else -1.0
			var leaf_dir := Vector2(cos(angle), -sin(angle)) * leaf_side
			draw_line(p, p + leaf_dir * 9.0 + Vector2(0.0, 4.0), Color("4ade80"), 3.2, true)
		prev_p = p

	if not has_custom_art:
		# Tip grab knot
		draw_circle(tip_local, 14.0, Color("65a30d"))
		draw_arc(tip_local, 14.5, 0.0, TAU, 20, Color("bef264"), 2.8, true)
		draw_circle(tip_local, 5.5, Color("fef08a"))

	# Grab hand highlight rings (kept even with CustomSprite)
	for i in range(_grabbed_by.size()):
		var ring_col: Color = LEFT_HAND_COLOR if _grabbed_by[i] == &"left" else RIGHT_HAND_COLOR
		draw_arc(tip_local, 18.0 + float(i) * 4.5, 0.0, TAU, 24, Color(ring_col, 0.90), 2.8, true)
