class_name ClimbHold
extends Area2D

## A single climbing hold on the rock wall.
## Supports NORMAL, CRUMBLE (breaks after brief grab), ICE (slippery), MOVING rails,
## STICKY (honey release delay), and ORBIT (rotating gear wheel) holds.
## Uses deterministic faceted polygon drawing unless CustomSprite has a Texture2D assigned.

signal hold_shattered(hold: ClimbHold)

enum HoldSize { JUG, EDGE, CRIMP }
enum HoldType { NORMAL, CRUMBLE, ICE, MOVING, STICKY, ORBIT }

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")

@export var hold_size: HoldSize = HoldSize.JUG
@export var hold_type: HoldType = HoldType.NORMAL
@export var hold_radius: float = 24.0
@export var base_color: Color = Color("48b884")

@export_group("Hold Mechanics")
@export var crumble_duration: float = 1.25
@export var crumble_respawn_duration: float = 3.2
@export var ice_slip_speed: float = 82.0
@export var ice_max_slip_dist: float = 44.0
@export var ice_pull_efficiency: float = 0.72
@export var move_offset: Vector2 = Vector2.ZERO
@export var move_speed: float = 1.5
@export var move_phase: float = 0.0
@export var sticky_release_delay: float = 0.42
@export var orbit_radius: float = 85.0
@export var orbit_speed: float = 1.5
@export var orbit_phase: float = 0.0

var current_velocity: Vector2 = Vector2.ZERO
var frame_displacement: Vector2 = Vector2.ZERO

var _hovered_by: Array[StringName] = []
var _grabbed_by: Array[StringName] = []
var _poly_points: PackedVector2Array = PackedVector2Array()
var _bevel_points: PackedVector2Array = PackedVector2Array()
var _pulse_time: float = 0.0
var _anim_time: float = 0.0

var _origin_pos: Vector2 = Vector2.ZERO
var _has_origin: bool = false
var _move_time: float = 0.0

var _crumble_triggered: bool = false
var _crumble_broken: bool = false
var _crumble_elapsed: float = 0.0
var _respawn_remaining: float = 0.0
var _shake_offset: Vector2 = Vector2.ZERO


func _ready() -> void:
	collision_layer = 2
	collision_mask = 0
	monitoring = false
	monitorable = true
	if not _has_origin:
		_origin_pos = position
		_has_origin = true
	_apply_size_and_type_defaults()
	_sync_collision_shape()
	_build_rock_geometry()
	if hold_type == HoldType.MOVING and move_offset != Vector2.ZERO:
		var t0: float = 0.5 - 0.5 * cos(move_phase)
		position = _origin_pos + move_offset * t0
	elif hold_type == HoldType.ORBIT and orbit_radius > 0.0:
		position = _origin_pos + Vector2(cos(orbit_phase), sin(orbit_phase)) * orbit_radius
	queue_redraw()


func _process(delta: float) -> void:
	var needs_redraw: bool = false
	if not _hovered_by.is_empty() or not _grabbed_by.is_empty():
		_pulse_time += delta * 5.0
		needs_redraw = true
	if hold_type == HoldType.STICKY or hold_type == HoldType.ORBIT:
		_anim_time += delta
		needs_redraw = true
	if needs_redraw:
		queue_redraw()


func _physics_process(delta: float) -> void:
	frame_displacement = Vector2.ZERO
	current_velocity = Vector2.ZERO

	if hold_type == HoldType.MOVING and move_offset != Vector2.ZERO:
		var prev_pos: Vector2 = position
		_move_time += delta
		var t: float = 0.5 - 0.5 * cos(_move_time * move_speed + move_phase)
		position = _origin_pos + move_offset * t
		frame_displacement = position - prev_pos
		current_velocity = frame_displacement / maxf(delta, 0.0001)
	elif hold_type == HoldType.ORBIT and orbit_radius > 0.0:
		var prev_pos: Vector2 = position
		_move_time += delta
		var ang: float = _move_time * orbit_speed + orbit_phase
		position = _origin_pos + Vector2(cos(ang), sin(ang)) * orbit_radius
		frame_displacement = position - prev_pos
		current_velocity = frame_displacement / maxf(delta, 0.0001)

	if hold_type == HoldType.CRUMBLE:
		if _crumble_broken:
			_respawn_remaining -= delta
			if _respawn_remaining <= 0.0:
				_crumble_broken = false
				_crumble_triggered = false
				_crumble_elapsed = 0.0
				_respawn_remaining = 0.0
				_shake_offset = Vector2.ZERO
			_sync_custom_sprite()
			queue_redraw()
		elif _crumble_triggered:
			_crumble_elapsed += delta
			var ratio: float = clampf(_crumble_elapsed / maxf(0.05, crumble_duration), 0.0, 1.0)
			var amp: float = 1.5 + ratio * 3.5
			_shake_offset = Vector2(
				sin(_crumble_elapsed * 58.0) * amp,
				cos(_crumble_elapsed * 71.0) * amp * 0.7
			)
			if _crumble_elapsed >= crumble_duration:
				_crumble_broken = true
				_respawn_remaining = crumble_respawn_duration
				_shake_offset = Vector2.ZERO
				clear_states()
				hold_shattered.emit(self)
			_sync_custom_sprite()
			queue_redraw()


func configure(
	world_pos: Vector2,
	size_type: HoldSize,
	type_kind: HoldType = HoldType.NORMAL,
	extra: Dictionary = {}
) -> void:
	_origin_pos = world_pos
	_has_origin = true
	position = world_pos
	hold_size = size_type
	hold_type = type_kind

	if extra.has("move_offset"):
		move_offset = extra["move_offset"] as Vector2
	if extra.has("move_speed"):
		move_speed = float(extra["move_speed"])
	if extra.has("move_phase"):
		move_phase = float(extra["move_phase"])
	if extra.has("crumble_duration"):
		crumble_duration = float(extra["crumble_duration"])
	if extra.has("crumble_respawn_duration"):
		crumble_respawn_duration = float(extra["crumble_respawn_duration"])
	if extra.has("ice_slip_speed"):
		ice_slip_speed = float(extra["ice_slip_speed"])
	if extra.has("sticky_release_delay"):
		sticky_release_delay = float(extra["sticky_release_delay"])
	if extra.has("orbit_radius"):
		orbit_radius = float(extra["orbit_radius"])
	if extra.has("orbit_speed"):
		orbit_speed = float(extra["orbit_speed"])
	if extra.has("orbit_phase"):
		orbit_phase = float(extra["orbit_phase"])

	_apply_size_and_type_defaults()
	if hold_type == HoldType.MOVING and move_offset != Vector2.ZERO:
		var t0: float = 0.5 - 0.5 * cos(move_phase)
		position = _origin_pos + move_offset * t0
	elif hold_type == HoldType.ORBIT and orbit_radius > 0.0:
		position = _origin_pos + Vector2(cos(orbit_phase), sin(orbit_phase)) * orbit_radius

	if is_inside_tree():
		_sync_collision_shape()
		_build_rock_geometry()
		_sync_custom_sprite()
		queue_redraw()


func get_orbit_center() -> Vector2:
	return _origin_pos if _has_origin else position


func can_be_grabbed() -> bool:
	return hold_type != HoldType.CRUMBLE or not _crumble_broken


func reset_hold() -> void:
	_crumble_triggered = false
	_crumble_broken = false
	_crumble_elapsed = 0.0
	_respawn_remaining = 0.0
	_shake_offset = Vector2.ZERO
	_move_time = 0.0
	_anim_time = 0.0
	frame_displacement = Vector2.ZERO
	current_velocity = Vector2.ZERO
	if _has_origin:
		if hold_type == HoldType.MOVING and move_offset != Vector2.ZERO:
			var t0: float = 0.5 - 0.5 * cos(move_phase)
			position = _origin_pos + move_offset * t0
		elif hold_type == HoldType.ORBIT and orbit_radius > 0.0:
			position = _origin_pos + Vector2(cos(orbit_phase), sin(orbit_phase)) * orbit_radius
		else:
			position = _origin_pos
	clear_states()
	_sync_custom_sprite()
	queue_redraw()


func set_hovered(hand: StringName, active: bool) -> void:
	if active and not can_be_grabbed():
		return
	var idx: int = _hovered_by.find(hand)
	if active and idx == -1:
		_hovered_by.append(hand)
		queue_redraw()
	elif not active and idx != -1:
		_hovered_by.remove_at(idx)
		queue_redraw()


func set_grabbed(hand: StringName, active: bool) -> void:
	var idx: int = _grabbed_by.find(hand)
	if active and idx == -1:
		_grabbed_by.append(hand)
		if hold_type == HoldType.CRUMBLE and not _crumble_broken:
			_crumble_triggered = true
		queue_redraw()
	elif not active and idx != -1:
		_grabbed_by.remove_at(idx)
		queue_redraw()


func clear_states() -> void:
	if _hovered_by.is_empty() and _grabbed_by.is_empty():
		return
	_hovered_by.clear()
	_grabbed_by.clear()
	queue_redraw()


func is_grabbed() -> bool:
	return not _grabbed_by.is_empty()


func get_crumble_progress() -> float:
	if hold_type != HoldType.CRUMBLE:
		return 0.0
	if _crumble_broken:
		return 1.0
	return clampf(_crumble_elapsed / maxf(0.05, crumble_duration), 0.0, 1.0)


func is_crumble_broken() -> bool:
	return hold_type == HoldType.CRUMBLE and _crumble_broken


func _apply_size_and_type_defaults() -> void:
	match hold_size:
		HoldSize.JUG:
			hold_radius = 26.0
			base_color = Color("48b884")
		HoldSize.EDGE:
			hold_radius = 20.0
			base_color = Color("e09f3e")
		HoldSize.CRIMP:
			hold_radius = 15.0
			base_color = Color("d96b52")

	match hold_type:
		HoldType.CRUMBLE:
			base_color = Color("c2594a")
		HoldType.ICE:
			base_color = Color("7dd3fc")
		HoldType.MOVING:
			base_color = Color("8b7cf6")
		HoldType.STICKY:
			base_color = Color("f59e0b")
		HoldType.ORBIT:
			base_color = Color("f43f5e")
		HoldType.NORMAL:
			pass


func _sync_collision_shape() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var circle := CircleShape2D.new()
	circle.radius = hold_radius
	col.shape = circle


func _sync_custom_sprite() -> void:
	var sprite := get_node_or_null("CustomSprite") as Sprite2D
	if sprite == null:
		return
	sprite.visible = can_be_grabbed()
	sprite.position = _shake_offset


func _build_rock_geometry() -> void:
	var rng := RandomNumberGenerator.new()
	var seed_pos: Vector2 = _origin_pos if _has_origin else position
	rng.seed = hash(Vector2i(int(round(seed_pos.x * 3.0)), int(round(seed_pos.y * 5.0)))) + 101

	var vertex_count: int = 8 if hold_size == HoldSize.JUG else (7 if hold_size == HoldSize.EDGE else 6)
	var pts := PackedVector2Array()
	var bevel := PackedVector2Array()
	var squash_y: float = 0.86 if hold_size == HoldSize.JUG else (0.72 if hold_size == HoldSize.EDGE else 0.65)

	for i in vertex_count:
		var angle: float = (TAU * float(i)) / float(vertex_count) + rng.randf_range(-0.14, 0.14)
		var r: float = hold_radius * rng.randf_range(0.84, 1.10)
		var p := Vector2(cos(angle) * r, sin(angle) * r * squash_y)
		pts.append(p)
		bevel.append(p * 0.62 + Vector2(0.0, -hold_radius * 0.14))

	_poly_points = pts
	_bevel_points = bevel


func _draw() -> void:
	if _poly_points.is_empty():
		return

	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	# Broken crumble ghost silhouette + respawn arc
	if hold_type == HoldType.CRUMBLE and _crumble_broken:
		var ghost_border := PackedVector2Array(_poly_points)
		ghost_border.append(_poly_points[0])
		draw_polyline(ghost_border, Color(0.85, 0.42, 0.36, 0.25), 2.0, true)
		var respawn_pct: float = 1.0 - clampf(_respawn_remaining / maxf(0.1, crumble_respawn_duration), 0.0, 1.0)
		draw_arc(Vector2.ZERO, hold_radius + 4.0, -PI * 0.5, -PI * 0.5 + TAU * respawn_pct, 24, Color(0.95, 0.65, 0.55, 0.55), 2.5, true)
		return

	var off: Vector2 = _shake_offset

	if not has_custom_art:
		var shadow_pts := PackedVector2Array()
		for p in _poly_points:
			shadow_pts.append(p + off + Vector2(3.0, 5.0))
		draw_colored_polygon(shadow_pts, Color(0.05, 0.06, 0.09, 0.55))

		var fill_color: Color = base_color
		if not _grabbed_by.is_empty():
			fill_color = base_color.lightened(0.24)
		elif not _hovered_by.is_empty():
			fill_color = base_color.lightened(0.16)

		var draw_pts := PackedVector2Array()
		var draw_bevel := PackedVector2Array()
		for p in _poly_points:
			draw_pts.append(p + off)
		for bp in _bevel_points:
			draw_bevel.append(bp + off)

		draw_colored_polygon(draw_pts, fill_color)
		draw_colored_polygon(draw_bevel, fill_color.lightened(0.26))

		# Type-specific procedural surface cues
		match hold_type:
			HoldType.NORMAL:
				draw_arc(off + Vector2(0.0, -hold_radius * 0.18), hold_radius * 0.42, PI * 1.1, PI * 1.9, 10, Color(0.96, 0.97, 0.99, 0.35), 2.0)
			HoldType.ICE:
				draw_line(off + Vector2(-hold_radius * 0.45, -hold_radius * 0.25), off + Vector2(hold_radius * 0.15, -hold_radius * 0.52), Color(1.0, 1.0, 1.0, 0.78), 2.5, true)
				draw_line(off + Vector2(-hold_radius * 0.15, hold_radius * 0.10), off + Vector2(hold_radius * 0.45, -hold_radius * 0.20), Color(0.92, 0.98, 1.0, 0.65), 2.0, true)
				draw_line(off + Vector2(-hold_radius * 0.35, hold_radius * 0.35), off + Vector2(-hold_radius * 0.35, hold_radius * 0.95), Color(0.70, 0.93, 1.0, 0.55), 2.2, true)
				draw_line(off + Vector2(hold_radius * 0.25, hold_radius * 0.30), off + Vector2(hold_radius * 0.25, hold_radius * 0.85), Color(0.70, 0.93, 1.0, 0.50), 2.0, true)
			HoldType.MOVING:
				draw_circle(off, hold_radius * 0.36, Color("312e81"))
				draw_circle(off, hold_radius * 0.20, Color("facc15"))
			HoldType.CRUMBLE:
				draw_line(off + Vector2(-hold_radius * 0.35, -hold_radius * 0.3), off + Vector2(0.0, 0.0), Color("451a14"), 2.0)
				draw_line(off + Vector2(0.0, 0.0), off + Vector2(hold_radius * 0.4, hold_radius * 0.28), Color("451a14"), 2.0)
			HoldType.STICKY:
				# Glossy honey highlights
				draw_arc(off + Vector2(-hold_radius * 0.12, -hold_radius * 0.18), hold_radius * 0.46, PI * 1.15, PI * 1.82, 12, Color(1.0, 0.97, 0.80, 0.78), 2.8, true)
				draw_circle(off + Vector2(-hold_radius * 0.28, -hold_radius * 0.26), hold_radius * 0.14, Color(1.0, 0.98, 0.88, 0.72))
				# Two animated honey drips underneath
				var drip_specs: Array[Vector3] = [
					Vector3(-hold_radius * 0.30, 0.0, 0.82),
					Vector3(hold_radius * 0.28, 0.52, 0.95),
				]
				for spec in drip_specs:
					var dx: float = spec.x
					var phase_off: float = spec.y
					var speed_mul: float = spec.z
					var cycle: float = fposmod(_anim_time * speed_mul + phase_off, 1.0)
					var stretch: float = 0.25 + 0.75 * sin(cycle * PI)
					var start_y: float = hold_radius * 0.55
					var drip_len: float = hold_radius * (0.45 + 0.65 * stretch)
					var tip := off + Vector2(dx, start_y + drip_len)
					draw_line(off + Vector2(dx, start_y), tip, Color("f59e0b"), 3.2, true)
					draw_circle(tip, 3.4 + 1.1 * stretch, Color("fbbf24"))
					draw_circle(tip + Vector2(-1.0, -1.0), 1.3, Color(1.0, 0.96, 0.78, 0.85))
			HoldType.ORBIT:
				# Metallic gear-teeth outer ring + brass axle center dot
				var tooth_count: int = 8
				var gear_rot: float = _move_time * orbit_speed + orbit_phase
				var inner_r: float = hold_radius * 0.86
				var outer_r: float = hold_radius * 1.24
				for t_idx in tooth_count:
					var a: float = gear_rot + (TAU * float(t_idx)) / float(tooth_count)
					var dir := Vector2(cos(a), sin(a))
					draw_line(off + dir * inner_r, off + dir * outer_r, Color("94a3b8"), 4.2, true)
					draw_line(off + dir * (inner_r + 1.5), off + dir * (outer_r - 0.5), Color("e2e8f0"), 1.8, true)
				draw_arc(off, hold_radius * 0.76, 0.0, TAU, 24, Color("cbd5e1"), 2.4, true)
				draw_circle(off, hold_radius * 0.38, Color("334155"))
				draw_circle(off, hold_radius * 0.23, Color("eab308"))
				draw_circle(off + Vector2(-1.5, -1.5), hold_radius * 0.09, Color("fef08a"))

		var border_pts := PackedVector2Array(draw_pts)
		border_pts.append(draw_pts[0])

		var outline_color := Color(0.10, 0.12, 0.16, 0.9)
		var outline_width := 2.0
		if hold_type == HoldType.ICE:
			outline_color = Color(0.88, 0.97, 1.0, 0.92)
		elif hold_type == HoldType.MOVING:
			outline_color = Color(0.82, 0.78, 1.0, 0.9)
		elif hold_type == HoldType.STICKY:
			outline_color = Color(1.0, 0.88, 0.45, 0.92)
		elif hold_type == HoldType.ORBIT:
			outline_color = Color(0.95, 0.80, 0.84, 0.92)
		if not _grabbed_by.is_empty():
			outline_color = _pick_hand_color(_grabbed_by[0])
			outline_width = 3.5
		elif not _hovered_by.is_empty():
			var pulse: float = 0.72 + 0.28 * sin(_pulse_time)
			outline_color = Color(1.0, 0.97, 0.75, pulse)
			outline_width = 3.2

		draw_polyline(border_pts, outline_color, outline_width, true)

	# Crumble timer ring + expanding cracks (drawn over both custom & procedural sprites)
	if hold_type == HoldType.CRUMBLE and _crumble_triggered:
		var ratio: float = get_crumble_progress()
		draw_line(off + Vector2(-hold_radius * 0.5, -hold_radius * 0.35), off + Vector2(hold_radius * 0.1, hold_radius * 0.45), Color("2b0907"), 2.4)
		draw_line(off + Vector2(hold_radius * 0.45, -hold_radius * 0.3), off + Vector2(-hold_radius * 0.2, hold_radius * 0.38), Color("2b0907"), 2.2)
		draw_arc(off, hold_radius + 8.0, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - ratio), 24, Color("f87171"), 3.2, true)

	# Interactive hover / grab rings
	if has_custom_art and not _hovered_by.is_empty() and _grabbed_by.is_empty():
		var pulse: float = 0.72 + 0.28 * sin(_pulse_time)
		draw_arc(off, hold_radius + 4.0, 0.0, TAU, 24, Color(1.0, 0.97, 0.75, pulse), 3.0, true)

	if not _grabbed_by.is_empty():
		for i in _grabbed_by.size():
			var ring_color: Color = _pick_hand_color(_grabbed_by[i])
			var ring_r: float = hold_radius + 6.0 + float(i) * 5.0
			draw_arc(off, ring_r, 0.0, TAU, 24, Color(ring_color, 0.88), 2.6, true)


func _pick_hand_color(hand: StringName) -> Color:
	return LEFT_HAND_COLOR if hand == &"left" else RIGHT_HAND_COLOR
