class_name GravityZone
extends Area2D

## Low-gravity cosmic corridor reducing gravity and air drag for long-arc jumps.

@export var area_size: Vector2 = Vector2(920.0, 1740.0)
@export var gravity_scale: float = 0.18
@export var air_drag: float = 0.18

var _anim_time: float = 0.0
var _specks: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	z_index = -3
	_sync_collision_shape()
	_rebuild_specks()
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_area_size: Vector2,
	p_gravity_scale: float = 0.18,
	p_air_drag: float = 0.18
) -> void:
	position = world_pos
	area_size = Vector2(maxf(48.0, p_area_size.x), maxf(48.0, p_area_size.y))
	gravity_scale = clampf(p_gravity_scale, 0.04, 1.0)
	air_drag = maxf(0.0, p_air_drag)
	_rebuild_specks()
	if is_inside_tree():
		_sync_collision_shape()
		queue_redraw()


func contains_point(world_pos: Vector2) -> bool:
	var half: Vector2 = area_size * 0.5
	var center: Vector2 = global_position
	return (
		absf(world_pos.x - center.x) <= half.x
		and absf(world_pos.y - center.y) <= half.y
	)


func reset_zone() -> void:
	_anim_time = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	queue_redraw()


func _sync_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var rect := RectangleShape2D.new()
	rect.size = area_size
	col.shape = rect


func _rebuild_specks() -> void:
	_specks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(round(position.x)), int(round(position.y)))) + 1291
	for _i in range(28):
		_specks.append({
			"nx": rng.randf_range(-0.46, 0.46),
			"ny": rng.randf_range(-0.48, 0.48),
			"r": rng.randf_range(1.6, 3.6),
			"phase": rng.randf_range(0.0, TAU),
		})


func _draw() -> void:
	var half: Vector2 = area_size * 0.5
	var rect := Rect2(-half, area_size)
	var pulse: float = 0.72 + 0.28 * sin(_anim_time * 2.1)

	draw_rect(rect, Color(0.45, 0.36, 0.96, 0.06), true)
	draw_rect(rect, Color(0.62, 0.55, 0.98, 0.28 * pulse), false, 2.2)

	for s in _specks:
		var sx: float = float(s["nx"]) * area_size.x + cos(_anim_time * 0.6 + float(s["phase"])) * 12.0
		var sy: float = float(s["ny"]) * area_size.y + sin(_anim_time * 0.8 + float(s["phase"])) * 14.0
		var sr: float = float(s["r"])
		draw_circle(Vector2(sx, sy), sr, Color(0.78, 0.72, 1.0, 0.45 * pulse))

	var font: Font = ThemeDB.fallback_font
	if font != null:
		var label_y: float = -half.y + 26.0
		draw_string(font, Vector2(-half.x + 14.0, label_y), "LOW-G", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.76, 0.72, 1.0, 0.65))
		draw_string(font, Vector2(half.x - 62.0, label_y), "LOW-G", HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(0.76, 0.72, 1.0, 0.65))
