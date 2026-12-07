class_name WaterZone
extends Area2D

## Buoyant water basin or floating water bubble supporting Dual-Mouse swimming,
## directional water currents, and Dolphin Breach launches out of the top surface.

const BUBBLE_DECOR_COUNT: int = 16

@export var area_size: Vector2 = Vector2(400.0, 420.0)
@export var current_force: Vector2 = Vector2.ZERO
@export var water_gravity: float = 145.0
@export var is_bubble: bool = false

var _anim_time: float = 0.0
var _decor_bubbles: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	z_index = 6
	_sync_collision_shape()
	_rebuild_decor()
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_area_size: Vector2,
	p_current_force: Vector2 = Vector2.ZERO,
	p_water_gravity: float = 145.0,
	p_is_bubble: bool = false
) -> void:
	position = world_pos
	area_size = Vector2(maxf(48.0, p_area_size.x), maxf(48.0, p_area_size.y))
	current_force = p_current_force
	water_gravity = p_water_gravity
	is_bubble = p_is_bubble
	_rebuild_decor()
	if is_inside_tree():
		_sync_collision_shape()
		queue_redraw()


func contains_point(world_pos: Vector2) -> bool:
	var half: Vector2 = area_size * 0.5
	var center: Vector2 = global_position
	var dx: float = world_pos.x - center.x
	var dy: float = world_pos.y - center.y
	if is_bubble:
		var nx: float = dx / maxf(1.0, half.x)
		var ny: float = dy / maxf(1.0, half.y)
		return (nx * nx + ny * ny) <= 1.0
	return absf(dx) <= half.x and absf(dy) <= half.y


func get_surface_y() -> float:
	return global_position.y - area_size.y * 0.5


func get_current_force() -> Vector2:
	return current_force


func get_water_gravity() -> float:
	return water_gravity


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


func _rebuild_decor() -> void:
	_decor_bubbles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(round(position.x)), int(round(position.y)))) + 911
	for _i in range(BUBBLE_DECOR_COUNT):
		_decor_bubbles.append({
			"nx": rng.randf_range(-0.42, 0.42),
			"phase": rng.randf(),
			"radius": rng.randf_range(2.2, 5.2),
			"speed": rng.randf_range(0.18, 0.42),
		})


func _draw() -> void:
	var half: Vector2 = area_size * 0.5

	if is_bubble:
		var segs: int = 36
		var pts := PackedVector2Array()
		for i in range(segs):
			var a: float = (TAU * float(i)) / float(segs)
			var wobble: float = 1.0 + 0.025 * sin(a * 4.0 + _anim_time * 3.2)
			pts.append(Vector2(cos(a) * half.x * wobble, sin(a) * half.y * wobble))
		draw_colored_polygon(pts, Color(0.06, 0.58, 0.78, 0.28))

		var rim := PackedVector2Array(pts)
		rim.append(pts[0])
		draw_polyline(rim, Color(0.45, 0.94, 1.0, 0.72), 3.0, true)

		# Glossy specular highlight arc
		var spec_pts := PackedVector2Array()
		for s in range(10):
			var sa: float = lerpf(-PI * 0.85, -PI * 0.35, float(s) / 9.0)
			spec_pts.append(Vector2(cos(sa) * half.x * 0.78, sin(sa) * half.y * 0.78))
		draw_polyline(spec_pts, Color(0.92, 0.99, 1.0, 0.65), 4.0, true)
	else:
		var body_rect := Rect2(-half, area_size)
		draw_rect(body_rect, Color(0.04, 0.48, 0.70, 0.27), true)

		# Caustic vertical light beams
		for k in range(5):
			var cx: float = lerpf(-half.x * 0.72, half.x * 0.72, float(k) / 4.0)
			var sway: float = sin(_anim_time * 1.4 + float(k) * 1.3) * 14.0
			draw_line(
				Vector2(cx + sway, -half.y + 6.0),
				Vector2(cx - sway * 0.6, half.y - 6.0),
				Color(0.55, 0.94, 1.0, 0.11),
				12.0,
				true
			)

		# Animated wavy top surface with foam highlight
		var wave_pts := PackedVector2Array()
		var segs_w: int = 24
		for i in range(segs_w + 1):
			var frac: float = float(i) / float(segs_w)
			var wx: float = lerpf(-half.x, half.x, frac)
			var wy: float = -half.y + sin(frac * TAU * 2.5 + _anim_time * 3.4) * 4.5
			wave_pts.append(Vector2(wx, wy))
		draw_polyline(wave_pts, Color(0.75, 0.97, 1.0, 0.85), 3.2, true)
		draw_rect(body_rect, Color(0.22, 0.82, 0.96, 0.40), false, 2.0)

	# Rising decorative micro-bubbles
	for b in _decor_bubbles:
		var t: float = fposmod(float(b["phase"]) + _anim_time * float(b["speed"]), 1.0)
		var bx: float = float(b["nx"]) * area_size.x + sin(_anim_time * 3.0 + float(b["phase"]) * TAU) * 5.0
		var by: float = lerpf(half.y * 0.82, -half.y * 0.82, t)
		if is_bubble:
			var nx: float = bx / maxf(1.0, half.x)
			var ny: float = by / maxf(1.0, half.y)
			if nx * nx + ny * ny > 0.82:
				continue
		var br: float = float(b["radius"])
		draw_arc(Vector2(bx, by), br, 0.0, TAU, 12, Color(0.80, 0.98, 1.0, 0.55), 1.4, true)

	# Directional current chevrons when current_force is non-zero
	if current_force.length_squared() > 25.0:
		var dir: Vector2 = current_force.normalized()
		var perp := Vector2(-dir.y, dir.x)
		var shift: float = fmod(_anim_time * 54.0, 36.0) - 18.0
		for row in [-1, 0, 1]:
			var center_p: Vector2 = perp * (float(row) * minf(half.x, half.y) * 0.42) + dir * shift
			var tip: Vector2 = center_p + dir * 10.0
			var wl: Vector2 = center_p - dir * 4.0 + perp * 9.0
			var wr: Vector2 = center_p - dir * 4.0 - perp * 9.0
			draw_polyline(PackedVector2Array([wl, tip, wr]), Color(0.72, 0.97, 1.0, 0.52), 2.4, true)
