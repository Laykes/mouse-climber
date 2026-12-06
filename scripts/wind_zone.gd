class_name WindZone
extends Area2D

## Periodic wind corridor with a 3-phase cycle:
## Calm -> Telegraph (0.75s directional chevron warning) -> Active Gust (applies force_vec).

enum WindPhase { CALM, TELEGRAPH, GUST }

const TELEGRAPH_DURATION: float = 0.75
const STREAK_COUNT: int = 14

@export var area_size: Vector2 = Vector2(360.0, 220.0)
@export var force_vec: Vector2 = Vector2(420.0, 0.0)
@export var gust_period: float = 4.2
@export var gust_duration: float = 1.8

var _cycle_time: float = 0.0
var _anim_time: float = 0.0
var _phase: WindPhase = WindPhase.CALM
var _phase_progress: float = 0.0
var _streaks: Array[Dictionary] = []


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	_sync_collision_shape()
	_rebuild_streaks()
	_evaluate_phase()
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_area_size: Vector2,
	p_force_vec: Vector2,
	p_gust_period: float = 4.2,
	p_gust_duration: float = 1.8
) -> void:
	position = world_pos
	area_size = Vector2(maxf(24.0, p_area_size.x), maxf(24.0, p_area_size.y))
	force_vec = p_force_vec
	gust_period = maxf(0.5, p_gust_period)
	gust_duration = clampf(p_gust_duration, 0.1, gust_period)
	_cycle_time = 0.0
	_rebuild_streaks()
	_evaluate_phase()
	if is_inside_tree():
		_sync_collision_shape()
		queue_redraw()


func get_current_wind_force() -> Vector2:
	if _phase == WindPhase.GUST:
		return force_vec
	return Vector2.ZERO


func is_gust_active() -> bool:
	return _phase == WindPhase.GUST


func contains_point(world_pos: Vector2) -> bool:
	var half: Vector2 = area_size * 0.5
	var center: Vector2 = global_position
	return (
		absf(world_pos.x - center.x) <= half.x
		and absf(world_pos.y - center.y) <= half.y
	)


func reset_zone() -> void:
	_cycle_time = 0.0
	_anim_time = 0.0
	_evaluate_phase()
	queue_redraw()


func _physics_process(delta: float) -> void:
	var period: float = maxf(0.5, gust_period)
	_cycle_time = fmod(_cycle_time + delta, period)
	_anim_time += delta
	_evaluate_phase()
	queue_redraw()


func _evaluate_phase() -> void:
	var period: float = maxf(0.5, gust_period)
	var gust_dur: float = clampf(gust_duration, 0.1, period)
	var non_gust: float = maxf(0.0, period - gust_dur)
	var tele_dur: float = minf(TELEGRAPH_DURATION, non_gust)
	var calm_dur: float = maxf(0.0, non_gust - tele_dur)

	if _cycle_time < calm_dur:
		_phase = WindPhase.CALM
		_phase_progress = _cycle_time / maxf(0.001, calm_dur)
	elif _cycle_time < calm_dur + tele_dur:
		_phase = WindPhase.TELEGRAPH
		_phase_progress = (_cycle_time - calm_dur) / maxf(0.001, tele_dur)
	else:
		_phase = WindPhase.GUST
		_phase_progress = (_cycle_time - calm_dur - tele_dur) / maxf(0.001, gust_dur)


func _sync_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var rect := RectangleShape2D.new()
	rect.size = area_size
	col.shape = rect


func _rebuild_streaks() -> void:
	_streaks.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(Vector2i(int(round(position.x)), int(round(position.y)))) + 733
	for i in range(STREAK_COUNT):
		_streaks.append({
			"lane": rng.randf_range(-0.44, 0.44),
			"offset": rng.randf(),
			"length": rng.randf_range(38.0, 86.0),
			"speed": rng.randf_range(0.85, 1.35),
		})


func _draw() -> void:
	var half: Vector2 = area_size * 0.5
	var rect := Rect2(-half, area_size)
	var dir: Vector2 = force_vec.normalized() if force_vec.length_squared() > 0.001 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)

	match _phase:
		WindPhase.CALM:
			draw_rect(rect, Color(0.50, 0.82, 0.96, 0.035), true)
			draw_rect(rect, Color(0.55, 0.85, 0.98, 0.16), false, 1.5)
			_draw_chevron_row(dir, perp, Color(0.65, 0.88, 0.98, 0.22), 2.0, 0.0)

		WindPhase.TELEGRAPH:
			var pulse: float = 0.55 + 0.45 * sin(_anim_time * 18.0)
			var ramp: float = 0.45 + 0.55 * _phase_progress
			draw_rect(rect, Color(0.38, 0.88, 0.98, 0.08 * pulse * ramp), true)
			draw_rect(rect, Color(0.45, 0.92, 1.0, (0.35 + 0.45 * pulse) * ramp), false, 2.4)
			var shift: float = sin(_anim_time * 12.0) * 6.0
			_draw_chevron_row(dir, perp, Color(0.70, 0.96, 1.0, (0.45 + 0.45 * pulse) * ramp), 3.0, shift)

		WindPhase.GUST:
			var edge_fade: float = sin(clampf(_phase_progress, 0.0, 1.0) * PI)
			var alpha_scale: float = clampf(0.55 + 0.45 * edge_fade, 0.35, 1.0)
			draw_rect(rect, Color(0.48, 0.90, 1.0, 0.14 * alpha_scale), true)
			draw_rect(rect, Color(0.74, 0.97, 1.0, 0.62 * alpha_scale), false, 2.6)
			_draw_gust_streaks(rect, dir, perp, alpha_scale)
			_draw_chevron_row(dir, perp, Color(0.88, 0.99, 1.0, 0.50 * alpha_scale), 2.4, fmod(_anim_time * 90.0, 28.0) - 14.0)


func _draw_chevron_row(
	dir: Vector2,
	perp: Vector2,
	color: Color,
	width: float,
	shift_along: float
) -> void:
	var major_span: float = absf(dir.x) * area_size.x + absf(dir.y) * area_size.y
	var count: int = clampi(int(major_span / 105.0), 2, 5)
	var step: float = major_span / float(count + 1)
	var start_offset: float = -major_span * 0.5 + step
	for i in range(count):
		var along: float = start_offset + float(i) * step + shift_along
		var c: Vector2 = dir * along
		var tip: Vector2 = c + dir * 12.0
		var w_l: Vector2 = c - dir * 5.0 + perp * 11.0
		var w_r: Vector2 = c - dir * 5.0 - perp * 11.0
		draw_polyline(PackedVector2Array([w_l, tip, w_r]), color, width, true)


func _draw_gust_streaks(
	bounds: Rect2,
	dir: Vector2,
	perp: Vector2,
	alpha_scale: float
) -> void:
	var major_span: float = absf(dir.x) * area_size.x + absf(dir.y) * area_size.y
	var minor_span: float = absf(perp.x) * area_size.x + absf(perp.y) * area_size.y
	var base_speed: float = clampf(force_vec.length() * 1.1, 260.0, 780.0)

	for s_item in _streaks:
		var lane: float = float(s_item["lane"]) * minor_span
		var offset: float = float(s_item["offset"])
		var seg_len: float = float(s_item["length"])
		var spd: float = base_speed * float(s_item["speed"])

		var travel: float = fposmod(offset * major_span + _anim_time * spd, major_span + seg_len) - major_span * 0.5 - seg_len * 0.5
		var p1: Vector2 = perp * lane + dir * (travel - seg_len * 0.5)
		var p2: Vector2 = perp * lane + dir * (travel + seg_len * 0.5)

		# Clamp streak endpoints softly inside bounds
		var cp1 := Vector2(
			clampf(p1.x, bounds.position.x + 4.0, bounds.end.x - 4.0),
			clampf(p1.y, bounds.position.y + 4.0, bounds.end.y - 4.0)
		)
		var cp2 := Vector2(
			clampf(p2.x, bounds.position.x + 4.0, bounds.end.x - 4.0),
			clampf(p2.y, bounds.position.y + 4.0, bounds.end.y - 4.0)
		)
		if cp1.distance_squared_to(cp2) > 9.0:
			draw_line(cp1, cp2, Color(0.84, 0.98, 1.0, 0.72 * alpha_scale), 2.4, true)
			draw_circle(cp2, 2.0, Color(1.0, 1.0, 1.0, 0.85 * alpha_scale))
