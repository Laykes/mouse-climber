class_name Climber
extends CharacterBody2D

## Physics-based 2D climber controlled via left and right hand deltas + grab buttons.
## Supports Dyno jumps, Ice slip, Crumble breaks, Moving-hold carry, and SpringPad launches.

signal first_climb_action()
signal hand_anchor_changed(hand: StringName, anchored: bool)
signal dyno_launched(launch_velocity: Vector2)
signal big_fall_landed(drop_meters: float)
signal hold_slipped(hand: StringName, reason: String)

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")
const TENSION_WARN_COLOR := Color("ef4444")

@export_group("Arm Reach & Grip")
@export var max_arm_reach: float = 175.0
@export var max_arm_tension_break: float = 240.0
@export var shoulder_offset_x: float = 24.0
@export var shoulder_offset_y: float = -14.0
@export var hand_grab_radius: float = 22.0

@export_group("Climbing Forces")
@export var pull_impulse_gain: float = 4.5
@export var direct_pull_assist: float = 0.45
@export var gravity: float = 980.0
@export var hang_gravity_scale: float = 0.34
@export var air_damping: float = 0.7
@export var hang_damping: float = 12.0
@export var arm_constraint_stiffness: float = 48.0
@export var max_pull_speed: float = 380.0
@export var max_fall_speed: float = 950.0

@export_group("Dyno & Parkour")
@export var dyno_min_pull_distance: float = 36.0
@export var dyno_launch_gain: float = 9.2
@export var max_dyno_speed: float = 760.0
@export var two_hand_dyno_bonus: float = 1.18
@export var dyno_window_frames: int = 7
@export var big_fall_threshold_px: float = 420.0

var simulation_paused: bool = false

var _holds: Array[ClimbHold] = []
var _has_started_climbing: bool = false
var _was_on_floor: bool = false
var _dual_mouse: Node = null

var _prev_anchored_count: int = 0
var _two_hand_grace_timer: float = 0.0
var _pull_history: Array[Vector2] = []
var _last_released_hold_vel: Vector2 = Vector2.ZERO
var _dyno_airborne: bool = false
var _trail_points: Array[Vector2] = []
var _air_peak_y: float = 0.0

var _left: Dictionary = {
	"hand": &"left",
	"offset": Vector2(-68.0, -48.0),
	"world_pos": Vector2.ZERO,
	"anchored": false,
	"anchored_hold": null,
	"hovered_hold": null,
	"tension": 0.0,
	"ice_slip": 0.0,
	"just_anchored": false,
}

var _right: Dictionary = {
	"hand": &"right",
	"offset": Vector2(68.0, -48.0),
	"world_pos": Vector2.ZERO,
	"anchored": false,
	"anchored_hold": null,
	"hovered_hold": null,
	"tension": 0.0,
	"ice_slip": 0.0,
	"just_anchored": false,
}

@onready var _left_arm_line: Line2D = $LeftArmLine
@onready var _right_arm_line: Line2D = $RightArmLine
@onready var _body_sprite: Sprite2D = get_node_or_null("CustomVisuals/BodySprite") as Sprite2D
@onready var _sfx_player: AudioStreamPlayer = $SfxPlayer

var _sfx_grab: AudioStreamWAV
var _sfx_release: AudioStreamWAV
var _sfx_slip: AudioStreamWAV
var _sfx_land: AudioStreamWAV
var _sfx_dyno: AudioStreamWAV
var _sfx_crumble: AudioStreamWAV
var _sfx_bounce: AudioStreamWAV
var _sfx_big_fall: AudioStreamWAV


func _ready() -> void:
	_sfx_grab = ProceduralSFX.create_grab_sound()
	_sfx_release = ProceduralSFX.create_release_sound()
	_sfx_slip = ProceduralSFX.create_slip_sound()
	_sfx_land = ProceduralSFX.create_land_sound()
	_sfx_dyno = ProceduralSFX.create_dyno_sound()
	_sfx_crumble = ProceduralSFX.create_crumble_sound()
	_sfx_bounce = ProceduralSFX.create_bounce_sound()
	_sfx_big_fall = ProceduralSFX.create_big_fall_sound()
	_air_peak_y = global_position.y
	_sync_hand_world_positions()
	_update_arm_lines()


func set_holds(holds: Array[ClimbHold]) -> void:
	_holds = holds


func reset_to(spawn_pos: Vector2) -> void:
	_release_hand(_left, false)
	_release_hand(_right, false)
	_clear_hover(_left)
	_clear_hover(_right)
	_has_started_climbing = false
	global_position = spawn_pos
	velocity = Vector2.ZERO
	_was_on_floor = false
	_prev_anchored_count = 0
	_two_hand_grace_timer = 0.0
	_pull_history.clear()
	_last_released_hold_vel = Vector2.ZERO
	_dyno_airborne = false
	_trail_points.clear()
	_air_peak_y = spawn_pos.y

	_left["offset"] = Vector2(-68.0, -48.0)
	_right["offset"] = Vector2(68.0, -48.0)
	_left["tension"] = 0.0
	_right["tension"] = 0.0
	_left["ice_slip"] = 0.0
	_right["ice_slip"] = 0.0
	_left["just_anchored"] = false
	_right["just_anchored"] = false

	var dmi := _dmi()
	if dmi != null:
		dmi.set_hand_anchored_hint(false, false)
	_sync_hand_world_positions()
	_update_arm_lines()
	queue_redraw()


func apply_external_launch(launch_vel: Vector2) -> void:
	_release_hand(_left, false)
	_release_hand(_right, false)
	_clear_hover(_left)
	_clear_hover(_right)
	_pull_history.clear()
	_last_released_hold_vel = Vector2.ZERO
	_prev_anchored_count = 0
	velocity = launch_vel
	_dyno_airborne = true
	_air_peak_y = minf(_air_peak_y, global_position.y)
	_play_sfx(_sfx_bounce, -2.0)
	dyno_launched.emit(launch_vel)

	var dmi := _dmi()
	if dmi != null:
		dmi.set_hand_anchored_hint(false, false)
	_sync_hand_world_positions()
	_update_arm_lines()
	queue_redraw()


func is_hand_anchored(hand: StringName) -> bool:
	return bool(_get_hand_dict(hand)["anchored"])


func get_hand_world_position(hand: StringName) -> Vector2:
	return _get_hand_dict(hand)["world_pos"] as Vector2


func get_shoulder_world_position(hand: StringName) -> Vector2:
	var sx: float = -shoulder_offset_x if hand == &"left" else shoulder_offset_x
	return global_position + Vector2(sx, shoulder_offset_y)


func _physics_process(delta: float) -> void:
	if simulation_paused:
		return

	var dmi := _dmi()
	var left_delta: Vector2 = dmi.consume_hand_delta(&"left") if dmi != null else Vector2.ZERO
	var right_delta: Vector2 = dmi.consume_hand_delta(&"right") if dmi != null else Vector2.ZERO
	var left_grab: bool = dmi.is_grab_pressed(&"left") if dmi != null else false
	var right_grab: bool = dmi.is_grab_pressed(&"right") if dmi != null else false

	_left["just_anchored"] = false
	_right["just_anchored"] = false
	_update_hand_input(_left, left_delta, left_grab, delta)
	_update_hand_input(_right, right_delta, right_grab, delta)

	var anchored_count: int = int(_left["anchored"]) + int(_right["anchored"])
	if anchored_count == 2:
		_two_hand_grace_timer = 0.14
	else:
		_two_hand_grace_timer = maxf(0.0, _two_hand_grace_timer - delta)

	if dmi != null:
		dmi.set_hand_anchored_hint(bool(_left["anchored"]), bool(_right["anchored"]))

	# Carry climber smoothly along MOVING holds
	if anchored_count > 0:
		var carry_disp := Vector2.ZERO
		var moving_count: int = 0
		for h in [_left, _right]:
			if bool(h["anchored"]):
				var hold := h["anchored_hold"] as ClimbHold
				if hold != null and is_instance_valid(hold) and hold.hold_type == ClimbHold.HoldType.MOVING:
					carry_disp += hold.frame_displacement
					moving_count += 1
		if moving_count > 0:
			move_and_collide(carry_disp / float(moving_count))

	# Pulling forces + Dyno whip buffer
	if anchored_count > 0:
		_dyno_airborne = false
		_air_peak_y = global_position.y
		var frame_pull := Vector2.ZERO
		if bool(_left["anchored"]) and not bool(_left["just_anchored"]) and left_delta != Vector2.ZERO:
			var hold_l := _left["anchored_hold"] as ClimbHold
			var eff_l: float = hold_l.ice_pull_efficiency if hold_l != null and hold_l.hold_type == ClimbHold.HoldType.ICE else 1.0
			frame_pull += (-left_delta * eff_l) / float(anchored_count)
		if bool(_right["anchored"]) and not bool(_right["just_anchored"]) and right_delta != Vector2.ZERO:
			var hold_r := _right["anchored_hold"] as ClimbHold
			var eff_r: float = hold_r.ice_pull_efficiency if hold_r != null and hold_r.hold_type == ClimbHold.HoldType.ICE else 1.0
			frame_pull += (-right_delta * eff_r) / float(anchored_count)

		_pull_history.append(frame_pull)
		if _pull_history.size() > dyno_window_frames:
			_pull_history.pop_front()

		if frame_pull != Vector2.ZERO:
			velocity += frame_pull * pull_impulse_gain
			move_and_collide(frame_pull * direct_pull_assist)
	else:
		if _prev_anchored_count > 0:
			var whip_vec := Vector2.ZERO
			for pv in _pull_history:
				whip_vec += pv
			if whip_vec.length() >= dyno_min_pull_distance:
				var launch_speed: float = clampf(whip_vec.length() * dyno_launch_gain, 380.0, max_dyno_speed)
				if _two_hand_grace_timer > 0.0:
					launch_speed = minf(launch_speed * two_hand_dyno_bonus, max_dyno_speed * 1.06)
				var launch_dir: Vector2 = whip_vec.normalized()
				if launch_dir.y > -0.25 and launch_dir.y < 0.25:
					launch_dir = (launch_dir + Vector2(0.0, -0.35)).normalized()
				velocity = launch_dir * launch_speed + _last_released_hold_vel * 1.1
				_dyno_airborne = true
				_play_sfx(_sfx_dyno, -2.0)
				dyno_launched.emit(velocity)
			elif _last_released_hold_vel.length() > 40.0:
				velocity += _last_released_hold_vel * 1.05
		_pull_history.clear()
		_last_released_hold_vel = Vector2.ZERO

	# Gravity and velocity damping
	if anchored_count > 0:
		velocity.y += gravity * hang_gravity_scale * delta
		velocity = velocity.lerp(Vector2.ZERO, clampf(hang_damping * delta, 0.0, 1.0))
	else:
		velocity.y += gravity * delta
		if is_on_floor():
			velocity.x = lerpf(velocity.x, 0.0, clampf(14.0 * delta, 0.0, 1.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, clampf(air_damping * delta, 0.0, 1.0))

	# Enforce arm reach constraints & tension break on anchored hands
	_apply_arm_constraint(_left, delta)
	_apply_arm_constraint(_right, delta)

	# Recalculate anchored count in case tension snapped a hand
	var post_constraint_anchored: int = int(_left["anchored"]) + int(_right["anchored"])
	if post_constraint_anchored > 0:
		if velocity.length() > max_pull_speed:
			velocity = velocity.normalized() * max_pull_speed
	else:
		velocity.y = minf(velocity.y, max_fall_speed)
		if not is_on_floor():
			_air_peak_y = minf(_air_peak_y, global_position.y)

	var pre_impact_vy: float = velocity.y
	var was_floor: bool = _was_on_floor
	move_and_slide()
	_was_on_floor = is_on_floor()

	if _was_on_floor:
		_dyno_airborne = false
		if not was_floor:
			var drop_px: float = global_position.y - _air_peak_y
			if drop_px >= big_fall_threshold_px:
				_play_sfx(_sfx_big_fall, -1.0)
				big_fall_landed.emit(drop_px / 60.0)
			elif pre_impact_vy > 240.0:
				_play_sfx(_sfx_land, -4.0)
		_air_peak_y = global_position.y
	elif post_constraint_anchored == 0:
		_air_peak_y = minf(_air_peak_y, global_position.y)

	_prev_anchored_count = post_constraint_anchored

	# Record speed trail while flying through a Dyno or Spring jump
	if _dyno_airborne and velocity.length() > 180.0:
		_trail_points.append(global_position)
		if _trail_points.size() > 10:
			_trail_points.pop_front()
	elif not _trail_points.is_empty():
		_trail_points.pop_front()

	_sync_hand_world_positions()
	_update_arm_lines()
	queue_redraw()


func _update_hand_input(h: Dictionary, hand_delta: Vector2, grab_pressed: bool, delta: float) -> void:
	var hand_name: StringName = h["hand"]
	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)

	if not bool(h["anchored"]):
		var offset: Vector2 = (h["offset"] as Vector2) + hand_delta
		offset = offset.limit_length(max_arm_reach)
		h["offset"] = offset
		h["world_pos"] = shoulder_pos + offset
		h["tension"] = 0.0
		h["ice_slip"] = 0.0

		var best_hold: ClimbHold = _find_best_hold(h["world_pos"] as Vector2)
		_set_hovered_hold(h, best_hold)

		if grab_pressed and best_hold != null:
			_anchor_hand(h, best_hold)
	else:
		var hold := h["anchored_hold"] as ClimbHold
		if hold == null or not is_instance_valid(hold):
			_release_hand(h, false)
			return
		if not hold.can_be_grabbed():
			_release_hand(h, false)
			_play_sfx(_sfx_crumble, -2.0)
			hold_slipped.emit(hand_name, "crumble")
			return

		if hold.hold_type == ClimbHold.HoldType.ICE:
			var slip: float = float(h["ice_slip"]) + hold.ice_slip_speed * delta
			h["ice_slip"] = slip
			if slip >= hold.ice_max_slip_dist:
				_release_hand(h, false)
				_play_sfx(_sfx_slip, -2.0)
				hold_slipped.emit(hand_name, "ice")
				return
			h["world_pos"] = hold.global_position + Vector2(0.0, slip)
		else:
			h["ice_slip"] = 0.0
			h["world_pos"] = hold.global_position

		if not grab_pressed:
			_release_hand(h, true)


func _apply_arm_constraint(h: Dictionary, delta: float) -> void:
	if not bool(h["anchored"]):
		return
	var hand_name: StringName = h["hand"]
	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
	var anchor_pos: Vector2 = h["world_pos"] as Vector2
	var to_shoulder: Vector2 = shoulder_pos - anchor_pos
	var dist: float = to_shoulder.length()

	var tension_start: float = max_arm_reach * 0.85
	var tension_span: float = maxf(1.0, max_arm_tension_break - tension_start)
	h["tension"] = clampf((dist - tension_start) / tension_span, 0.0, 1.0)

	if dist > max_arm_tension_break:
		_release_hand(h, false)
		_play_sfx(_sfx_slip, -2.0)
		hold_slipped.emit(hand_name, "tension")
		return

	if dist > max_arm_reach and dist > 0.001:
		var radial_dir: Vector2 = to_shoulder / dist
		var overshoot: float = dist - max_arm_reach
		var radial_vel: float = velocity.dot(radial_dir)
		if radial_vel > 0.0:
			velocity -= radial_dir * radial_vel
		velocity -= radial_dir * overshoot * arm_constraint_stiffness * delta
		if overshoot > 14.0:
			global_position -= radial_dir * (overshoot - 14.0) * 0.35


func _anchor_hand(h: Dictionary, hold: ClimbHold) -> void:
	var hand_name: StringName = h["hand"]
	_clear_hover(h)
	h["anchored"] = true
	h["anchored_hold"] = hold
	h["world_pos"] = hold.global_position
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["just_anchored"] = true
	hold.set_grabbed(hand_name, true)
	_play_sfx(_sfx_grab, -3.0)
	hand_anchor_changed.emit(hand_name, true)

	if not _has_started_climbing:
		_has_started_climbing = true
		first_climb_action.emit()


func _release_hand(h: Dictionary, play_sound: bool) -> void:
	var hand_name: StringName = h["hand"]
	if not bool(h["anchored"]):
		return
	var hold := h["anchored_hold"] as ClimbHold
	if hold != null and is_instance_valid(hold):
		hold.set_grabbed(hand_name, false)
		if hold.hold_type == ClimbHold.HoldType.MOVING:
			_last_released_hold_vel = hold.current_velocity

	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
	var hand_world: Vector2 = h["world_pos"] as Vector2
	h["offset"] = (hand_world - shoulder_pos).limit_length(max_arm_reach)
	h["anchored"] = false
	h["anchored_hold"] = null
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	if play_sound:
		_play_sfx(_sfx_release, -5.0)
	hand_anchor_changed.emit(hand_name, false)


func _set_hovered_hold(h: Dictionary, hold: ClimbHold) -> void:
	var prev := h["hovered_hold"] as ClimbHold
	if prev == hold:
		return
	var hand_name: StringName = h["hand"]
	if prev != null and is_instance_valid(prev):
		prev.set_hovered(hand_name, false)
	h["hovered_hold"] = hold
	if hold != null:
		hold.set_hovered(hand_name, true)


func _clear_hover(h: Dictionary) -> void:
	_set_hovered_hold(h, null)


func _find_best_hold(hand_world: Vector2) -> ClimbHold:
	var best: ClimbHold = null
	var best_dist_sq: float = INF
	for hold in _holds:
		if not is_instance_valid(hold) or not hold.can_be_grabbed():
			continue
		var reach: float = hand_grab_radius + hold.hold_radius
		var dist_sq: float = hand_world.distance_squared_to(hold.global_position)
		if dist_sq <= reach * reach and dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = hold
	return best


func _sync_hand_world_positions() -> void:
	for h in [_left, _right]:
		var hand_name: StringName = h["hand"]
		if bool(h["anchored"]) and h["anchored_hold"] != null and is_instance_valid(h["anchored_hold"]):
			var hold := h["anchored_hold"] as ClimbHold
			h["world_pos"] = hold.global_position + Vector2(0.0, float(h["ice_slip"]))
		else:
			h["world_pos"] = get_shoulder_world_position(hand_name) + (h["offset"] as Vector2)


func _update_arm_lines() -> void:
	_update_single_arm_line(_left_arm_line, _left)
	_update_single_arm_line(_right_arm_line, _right)


func _update_single_arm_line(line: Line2D, h: Dictionary) -> void:
	if line == null:
		return
	var hand_name: StringName = h["hand"]
	var shoulder_local: Vector2 = to_local(get_shoulder_world_position(hand_name))
	var hand_local: Vector2 = to_local(h["world_pos"] as Vector2)
	var elbow_local: Vector2 = _solve_two_bone_ik(
		shoulder_local,
		hand_local,
		94.0,
		94.0,
		hand_name == &"left"
	)
	line.points = PackedVector2Array([shoulder_local, elbow_local, hand_local])
	var base_col: Color = LEFT_HAND_COLOR if hand_name == &"left" else RIGHT_HAND_COLOR
	var tension: float = float(h["tension"])
	line.default_color = base_col.lerp(TENSION_WARN_COLOR, clampf(tension * 1.15, 0.0, 1.0))


func _solve_two_bone_ik(
	root: Vector2,
	target: Vector2,
	len_a: float,
	len_b: float,
	is_left: bool
) -> Vector2:
	var diff: Vector2 = target - root
	var dist: float = diff.length()
	if dist < 1.0:
		return root + Vector2(-12.0 if is_left else 12.0, 20.0)
	var max_len: float = len_a + len_b - 0.5
	var clamped_d: float = clampf(dist, absf(len_a - len_b) + 1.0, max_len)
	var dir: Vector2 = diff / dist
	var a: float = (len_a * len_a - len_b * len_b + clamped_d * clamped_d) / (2.0 * clamped_d)
	var h: float = sqrt(maxf(0.0, len_a * len_a - a * a))
	var perp := Vector2(-dir.y, dir.x)
	var c1: Vector2 = root + dir * a + perp * h
	var c2: Vector2 = root + dir * a - perp * h
	var outward := Vector2(-1.0 if is_left else 1.0, 0.45).normalized()
	var mid: Vector2 = (root + target) * 0.5
	return c1 if (c1 - mid).dot(outward) >= (c2 - mid).dot(outward) else c2


func _draw() -> void:
	var tilt: float = clampf(velocity.x * 0.0005, -0.22, 0.22)

	# Dyno / bounce airborne speed trail
	for i in _trail_points.size():
		var pct: float = float(i + 1) / float(_trail_points.size() + 1)
		var local_pt: Vector2 = to_local(_trail_points[i])
		draw_circle(local_pt, 7.0 + pct * 8.0, Color(0.95, 0.92, 0.65, pct * 0.28))

	# Subtle reach boundary rings when free-moving a hand
	if not bool(_left["anchored"]):
		var ls := to_local(get_shoulder_world_position(&"left"))
		draw_arc(ls, max_arm_reach, 0.0, TAU, 44, Color(LEFT_HAND_COLOR, 0.11), 1.4, true)
	if not bool(_right["anchored"]):
		var rs := to_local(get_shoulder_world_position(&"right"))
		draw_arc(rs, max_arm_reach, 0.0, TAU, 44, Color(RIGHT_HAND_COLOR, 0.11), 1.4, true)

	var has_custom_body: bool = _body_sprite != null and _body_sprite.texture != null
	if not has_custom_body:
		# Dangling legs with velocity lag
		var lag_x: float = clampf(-velocity.x * 0.035, -16.0, 16.0)
		var left_hip := Vector2(-9.0, 14.0)
		var right_hip := Vector2(9.0, 14.0)
		var left_foot := Vector2(-12.0 + lag_x, 36.0)
		var right_foot := Vector2(12.0 + lag_x, 36.0)
		draw_line(left_hip, left_foot, Color("293548"), 9.0, true)
		draw_line(right_hip, right_foot, Color("293548"), 9.0, true)
		draw_circle(left_foot, 5.0, Color("18202c"))
		draw_circle(right_foot, 5.0, Color("18202c"))

		# Torso & climbing harness
		var torso_rect := Rect2(Vector2(-15.0, -18.0), Vector2(30.0, 34.0))
		draw_rect(torso_rect, Color("3b82f6"), true)
		draw_rect(torso_rect, Color("1e3a8a"), false, 2.0)
		draw_rect(Rect2(Vector2(-15.0, 7.0), Vector2(30.0, 7.0)), Color("1f2937"), true)

		# Head & helmet
		var head_center := Vector2(tilt * 14.0, -31.0)
		draw_circle(head_center, 14.0, Color("f4cba8"))
		draw_arc(head_center, 14.5, PI * 0.92, TAU + 0.25, 22, Color("facc15"), 5.5, true)
		draw_circle(head_center + Vector2(-4.5, -1.0), 2.1, Color("111827"))
		draw_circle(head_center + Vector2(4.5, -1.0), 2.1, Color("111827"))

	# Hands (drawn on top of arm lines)
	_draw_hand(_left, LEFT_HAND_COLOR)
	_draw_hand(_right, RIGHT_HAND_COLOR)


func _draw_hand(h: Dictionary, color: Color) -> void:
	var p: Vector2 = to_local(h["world_pos"] as Vector2)
	var anchored: bool = bool(h["anchored"])
	var tension: float = float(h["tension"])
	var hand_color: Color = color.lerp(TENSION_WARN_COLOR, clampf(tension * 1.15, 0.0, 1.0))

	if anchored:
		draw_circle(p, 13.5, hand_color)
		draw_arc(p, 15.5, 0.0, TAU, 22, Color.WHITE, 2.5, true)
		draw_circle(p, 5.0, Color(1.0, 1.0, 1.0, 0.85))
	else:
		var hover_bonus: float = 2.5 if h["hovered_hold"] != null else 0.0
		draw_circle(p, 10.5 + hover_bonus, Color(hand_color, 0.30))
		draw_arc(p, 11.5 + hover_bonus, 0.0, TAU, 22, hand_color, 3.0, true)
		draw_circle(p, 3.5, hand_color)


func _dmi() -> Node:
	if _dual_mouse == null:
		_dual_mouse = get_node_or_null("/root/DualMouseInput")
	return _dual_mouse


func _get_hand_dict(hand: StringName) -> Dictionary:
	return _left if hand == &"left" else _right


func _play_sfx(stream: AudioStreamWAV, volume_db: float = 0.0) -> void:
	if _sfx_player == null or stream == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = volume_db
	_sfx_player.play()
