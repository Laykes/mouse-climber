class_name ThermalZone
extends Area2D

## Golden updraft column that boosts wing gliding upward and regenerates wing stamina.

@export var area_size: Vector2 = Vector2(180.0, 420.0)
@export var updraft_force: float = 560.0
@export var glide_bonus: float = 1.85
@export var stamina_regen_rate: float = 42.0

var _anim_time: float = 0.0
var _ribbons: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	z_index = -3
	_sync_collision_shape()
	_rebuild_ribbons()
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_area_size: Vector2,
	p_updraft_force: float = 560.0,
	p_glide_bonus: float = 1.85
) -> void:
	position = world_pos
	area_size = Vector2(maxf(32.0, p_area_size.x), maxf(48.0, p_area_size.y))
	updraft_force = p_updraft_force
	glide_bonus = maxf(1.0, p_glide_bonus)
	_rebuild_ribbons()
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


func _rebuild_ribbons() -> void:
	_ribbons.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(round(position.x)), int(round(position.y)))) + 541
	for i in range(6):
		_ribbons.append({
			"nx": rng.randf_range(-0.36, 0.36),
			"phase": rng.randf(),
			"speed": rng.randf_range(0.45, 0.85),
			"amp": rng.randf_range(8.0, 16.0),
		})


func _draw() -> void:
	var half: Vector2 = area_size * 0.5
	var rect := Rect2(-half, area_size)
	var shimmer: float = 0.72 + 0.28 * sin(_anim_time * 3.2)

	draw_rect(rect, Color(0.99, 0.78, 0.24, 0.11 * shimmer), true)
	draw_rect(rect, Color(0.99, 0.86, 0.42, 0.34 * shimmer), false, 1.8)

	# Rising warm golden shimmer ribbons
	for r in _ribbons:
		var base_x: float = float(r["nx"]) * area_size.x
		var spd: float = float(r["speed"])
		var amp: float = float(r["amp"])
		var t: float = fposmod(float(r["phase"]) + _anim_time * spd, 1.0)
		var y_bot: float = lerpf(half.y - 10.0, -half.y + 40.0, t)
		var y_top: float = maxf(-half.y + 8.0, y_bot - 56.0)
		var pts := PackedVector2Array()
		for seg in range(5):
			var sf: float = float(seg) / 4.0
			var py: float = lerpf(y_bot, y_top, sf)
			var px: float = base_x + sin(py * 0.04 + _anim_time * 5.0 + float(r["phase"]) * TAU) * amp
			pts.append(Vector2(px, py))
		var alpha: float = sin(t * PI) * 0.52
		draw_polyline(pts, Color(1.0, 0.90, 0.46, alpha), 2.4, true)

	# Upward golden chevrons
	var count: int = clampi(int(area_size.y / 120.0), 2, 5)
	var step_y: float = area_size.y / float(count + 1)
	var shift_y: float = fmod(_anim_time * 60.0, 32.0) - 16.0
	for i in range(count):
		var cy: float = half.y - step_y * float(i + 1) - shift_y
		if cy < -half.y + 18.0 or cy > half.y - 18.0:
			continue
		draw_polyline(PackedVector2Array([
			Vector2(-12.0, cy + 6.0),
			Vector2(0.0, cy - 6.0),
			Vector2(12.0, cy + 6.0),
		]), Color(1.0, 0.92, 0.55, 0.58 * shimmer), 2.5, true)
