class_name Climber
extends CharacterBody2D

## Physics-based 2D climber controlled via left and right hand deltas + grab buttons.
## Supports Dyno jumps, Ice slip, Crumble breaks, Moving/Orbit carry & fling, Sticky holds,
## SpringPad launches, Wind forces, Bird swatting, Bell ringing, Clutch saves, and expressive visuals.

signal first_climb_action()
signal hand_anchor_changed(hand: StringName, anchored: bool)
signal dyno_launched(launch_velocity: Vector2)
signal big_fall_landed(drop_meters: float)
signal hold_slipped(hand: StringName, reason: String)
signal clutch_save_triggered(drop_meters: float, hand: StringName)
signal fall_progress_updated(is_falling: bool, current_drop_meters: float, fall_speed: float)
signal hand_grabbed_hold(hand: StringName, hold: ClimbHold)
signal hand_released_hold(hand: StringName, hold: ClimbHold, reason: String)
signal sticky_hold_stuck(hand: StringName)

enum FaceState { CALM, STRAIN, PANIC, SPLAT, CLUTCH }

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")
const TENSION_WARN_COLOR := Color("ef4444")
const SCARF_POINT_COUNT: int = 5
const SCARF_SEG_LEN: float = 10.5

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
var external_wind_force: Vector2 = Vector2.ZERO

var _holds: Array[ClimbHold] = []
var _birds: Array[HazardBird] = []
var _bells: Array[ClimbBell] = []
var _vfx: VfxSpawner = null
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

# Comedy expressions, VFX & audio timers
var _anim_time: float = 0.0
var _splat_timer: float = 0.0
var _clutch_timer: float = 0.0
var _fall_scream_played: bool = false
var _sweat_timer: float = 0.0
var _creak_timer: float = 0.0
var _scarf_points: Array[Vector2] = []
var _hat_id: String = "default"
var _coop_labels_enabled: bool = false
var _left_coop_label: String = "P1"
var _right_coop_label: String = "P2"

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
	"sticky_releasing": false,
	"sticky_timer": 0.0,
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
	"sticky_releasing": false,
	"sticky_timer": 0.0,
}

@onready var _left_arm_line: Line2D = $LeftArmLine
@onready var _right_arm_line: Line2D = $RightArmLine
@onready var _body_sprite: Sprite2D = get_node_or_null("CustomVisuals/BodySprite") as Sprite2D
@onready var _sfx_player: AudioStreamPlayer = $SfxPlayer
@onready var _wind_audio: AudioStreamPlayer = get_node_or_null("WindAudioPlayer") as AudioStreamPlayer

var _sfx_grab: AudioStreamWAV
var _sfx_release: AudioStreamWAV
var _sfx_slip: AudioStreamWAV
var _sfx_land: AudioStreamWAV
var _sfx_dyno: AudioStreamWAV
var _sfx_crumble: AudioStreamWAV
var _sfx_bounce: AudioStreamWAV
var _sfx_big_fall: AudioStreamWAV
var _sfx_clutch_save: AudioStreamWAV
var _sfx_scream_fall: AudioStreamWAV
var _sfx_splat: AudioStreamWAV
var _sfx_tension_creak: AudioStreamWAV
var _sfx_sticky_grab: AudioStreamWAV
var _sfx_sticky_pop: AudioStreamWAV
var _sfx_bell_ding: AudioStreamWAV
var _sfx_bird_squawk: AudioStreamWAV


func _ready() -> void:
	_sfx_grab = ProceduralSFX.create_grab_sound()
	_sfx_release = ProceduralSFX.create_release_sound()
	_sfx_slip = ProceduralSFX.create_slip_sound()
	_sfx_land = ProceduralSFX.create_land_sound()
	_sfx_dyno = ProceduralSFX.create_dyno_sound()
	_sfx_crumble = ProceduralSFX.create_crumble_sound()
	_sfx_bounce = ProceduralSFX.create_bounce_sound()
	_sfx_big_fall = ProceduralSFX.create_big_fall_sound()
	_sfx_clutch_save = ProceduralSFX.create_clutch_save_sound()
	_sfx_scream_fall = ProceduralSFX.create_scream_fall_sound()
	_sfx_splat = ProceduralSFX.create_splat_sound()
	_sfx_tension_creak = ProceduralSFX.create_tension_creak_sound()
	_sfx_sticky_grab = ProceduralSFX.create_sticky_grab_sound()
	_sfx_sticky_pop = ProceduralSFX.create_sticky_pop_sound()
	_sfx_bell_ding = ProceduralSFX.create_bell_ding_sound()
	_sfx_bird_squawk = ProceduralSFX.create_bird_squawk_sound()

	if DisplayServer.get_name() != "headless" and _wind_audio != null:
		_wind_audio.stream = ProceduralSFX.create_wind_loop()
		_wind_audio.volume_db = -42.0
		_wind_audio.pitch_scale = 0.85
		_wind_audio.play()

	_air_peak_y = global_position.y
	_reset_scarf_points()
	_sync_hand_world_positions()
	_update_arm_lines()


func set_holds(holds: Array[ClimbHold]) -> void:
	_holds = holds


func set_vfx_spawner(spawner: VfxSpawner) -> void:
	_vfx = spawner


func set_birds(birds: Array[HazardBird]) -> void:
	_birds = birds


func set_bells(bells: Array[ClimbBell]) -> void:
	_bells = bells


func set_hat(hat_id: String) -> void:
	_hat_id = hat_id if not hat_id.is_empty() else "default"
	queue_redraw()


func set_coop_labels(enabled: bool, left_label: String, right_label: String) -> void:
	_coop_labels_enabled = enabled
	_left_coop_label = left_label
	_right_coop_label = right_label
	queue_redraw()


func set_external_wind(wind_vec: Vector2) -> void:
	external_wind_force = wind_vec


func get_hand_tension(hand: StringName) -> float:
	return float(_get_hand_dict(hand)["tension"])


func is_panic_falling() -> bool:
	return (
		not bool(_left["anchored"])
		and not bool(_right["anchored"])
		and not is_on_floor()
		and velocity.y > 320.0
		and (global_position.y - _air_peak_y) > 150.0
	)


func get_air_peak_y() -> float:
	return _air_peak_y


func reset_to(spawn_pos: Vector2) -> void:
	_release_hand(_left, false, "reset")
	_release_hand(_right, false, "reset")
	_clear_hover(_left)
	_clear_hover(_right)
	_has_started_climbing = false
	global_position = spawn_pos
	velocity = Vector2.ZERO
	external_wind_force = Vector2.ZERO
	_was_on_floor = false
	_prev_anchored_count = 0
	_two_hand_grace_timer = 0.0
	_pull_history.clear()
	_last_released_hold_vel = Vector2.ZERO
	_dyno_airborne = false
	_trail_points.clear()
	_air_peak_y = spawn_pos.y
	_splat_timer = 0.0
	_clutch_timer = 0.0
	_fall_scream_played = false
	_sweat_timer = 0.0
	_creak_timer = 0.0

	_left["offset"] = Vector2(-68.0, -48.0)
	_right["offset"] = Vector2(68.0, -48.0)
	_left["tension"] = 0.0
	_right["tension"] = 0.0
	_left["ice_slip"] = 0.0
	_right["ice_slip"] = 0.0
	_left["just_anchored"] = false
	_right["just_anchored"] = false
	_left["sticky_releasing"] = false
	_right["sticky_releasing"] = false
	_left["sticky_timer"] = 0.0
	_right["sticky_timer"] = 0.0

	var dmi := _dmi()
	if dmi != null:
		dmi.set_hand_anchored_hint(false, false)
	_reset_scarf_points()
	_sync_hand_world_positions()
	_update_arm_lines()
	queue_redraw()


func apply_external_launch(launch_vel: Vector2) -> void:
	_release_hand(_left, false, "launch")
	_release_hand(_right, false, "launch")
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


func apply_knockback(impulse: Vector2, release_hands: bool = true) -> void:
	if release_hands:
		_release_hand(_left, false, "knockback")
		_release_hand(_right, false, "knockback")
		_clear_hover(_left)
		_clear_hover(_right)
		_prev_anchored_count = 0
		var dmi := _dmi()
		if dmi != null:
			dmi.set_hand_anchored_hint(false, false)
	velocity = impulse
	_pull_history.clear()
	_last_released_hold_vel = Vector2.ZERO
	_dyno_airborne = true
	_air_peak_y = minf(_air_peak_y, global_position.y)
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

	_anim_time += delta
	if _splat_timer > 0.0:
		_splat_timer = maxf(0.0, _splat_timer - delta)
	if _clutch_timer > 0.0:
		_clutch_timer = maxf(0.0, _clutch_timer - delta)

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

	# Carry climber smoothly along MOVING and ORBIT holds
	if anchored_count > 0:
		var carry_disp := Vector2.ZERO
		var moving_count: int = 0
		for h in [_left, _right]:
			if bool(h["anchored"]):
				var hold := h["anchored_hold"] as ClimbHold
				if hold != null and is_instance_valid(hold) and (
					hold.hold_type == ClimbHold.HoldType.MOVING
					or hold.hold_type == ClimbHold.HoldType.ORBIT
				):
					carry_disp += hold.frame_displacement
					moving_count += 1
		if moving_count > 0:
			move_and_collide(carry_disp / float(moving_count))

	# Pulling forces + Dyno whip buffer
	if anchored_count > 0:
		_dyno_airborne = false
		_air_peak_y = global_position.y
		var frame_pull := Vector2.ZERO
		if bool(_left["anchored"]) and not bool(_left["just_anchored"]) and not bool(_left["sticky_releasing"]) and left_delta != Vector2.ZERO:
			var hold_l := _left["anchored_hold"] as ClimbHold
			var eff_l: float = hold_l.ice_pull_efficiency if hold_l != null and hold_l.hold_type == ClimbHold.HoldType.ICE else 1.0
			frame_pull += (-left_delta * eff_l) / float(anchored_count)
		if bool(_right["anchored"]) and not bool(_right["just_anchored"]) and not bool(_right["sticky_releasing"]) and right_delta != Vector2.ZERO:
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
				if _vfx != null and _last_released_hold_vel.length() > 40.0:
					_vfx.spawn_sparks(global_position, Color("fde047"), 14)
				dyno_launched.emit(velocity)
			elif _last_released_hold_vel.length() > 40.0:
				velocity += _last_released_hold_vel * 1.05
				_dyno_airborne = true
				if _vfx != null:
					_vfx.spawn_sparks(global_position, Color("fde047"), 14)
		_pull_history.clear()
		_last_released_hold_vel = Vector2.ZERO

	# Gravity, external wind, and velocity damping
	if anchored_count > 0:
		velocity.y += gravity * hang_gravity_scale * delta
		if external_wind_force != Vector2.ZERO:
			velocity += external_wind_force * 0.25 * delta
		velocity = velocity.lerp(Vector2.ZERO, clampf(hang_damping * delta, 0.0, 1.0))
	else:
		velocity.y += gravity * delta
		if external_wind_force != Vector2.ZERO:
			velocity += external_wind_force * delta
		if is_on_floor():
			velocity.x = lerpf(velocity.x, 0.0, clampf(14.0 * delta, 0.0, 1.0))
		else:
			velocity.x = lerpf(velocity.x, 0.0, clampf(air_damping * delta, 0.0, 1.0))

	# Enforce arm reach constraints & tension break on anchored hands
	_apply_arm_constraint(_left, delta)
	_apply_arm_constraint(_right, delta)

	# Tension sweat drops & creak SFX
	var max_tension: float = maxf(float(_left["tension"]), float(_right["tension"]))
	if max_tension > 0.65:
		_sweat_timer -= delta
		if _sweat_timer <= 0.0:
			_sweat_timer = lerpf(0.38, 0.16, clampf((max_tension - 0.65) / 0.35, 0.0, 1.0))
			if _vfx != null:
				_vfx.spawn_sweat_drop(global_position + Vector2(randf_range(-10.0, 10.0), -34.0))
		_creak_timer -= delta
		if _creak_timer <= 0.0:
			_creak_timer = randf_range(0.55, 0.95)
			_play_sfx(_sfx_tension_creak, -7.0)
	else:
		_sweat_timer = minf(_sweat_timer, 0.12)
		_creak_timer = minf(_creak_timer, 0.25)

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
		_fall_scream_played = false
		if not was_floor:
			var drop_px: float = global_position.y - _air_peak_y
			if drop_px >= big_fall_threshold_px:
				var drop_m: float = drop_px / 60.0
				_splat_timer = 0.95
				_play_sfx(_sfx_splat, -0.5)
				if _vfx != null:
					_vfx.spawn_splat_dust(global_position + Vector2(0.0, 34.0), clampf(drop_m / 8.0, 0.8, 2.2))
					_vfx.spawn_floating_callout(global_position + Vector2(0.0, -44.0), "SPLAT!", Color("f87171"), 1.3)
				big_fall_landed.emit(drop_m)
			elif pre_impact_vy > 240.0:
				_play_sfx(_sfx_land, -4.0)
		_air_peak_y = global_position.y
	elif post_constraint_anchored == 0:
		_air_peak_y = minf(_air_peak_y, global_position.y)
		if velocity.y > 420.0 and (global_position.y - _air_peak_y) > 330.0 and not _fall_scream_played:
			_fall_scream_played = true
			_play_sfx(_sfx_scream_fall, -2.5)

	# Emit fall telemetry every physics frame
	var is_falling_now: bool = post_constraint_anchored == 0 and not _was_on_floor and velocity.y > 40.0
	var current_drop_m: float = maxf(0.0, (global_position.y - _air_peak_y) / 60.0) if (post_constraint_anchored == 0 and not _was_on_floor) else 0.0
	fall_progress_updated.emit(is_falling_now, current_drop_m, velocity.y)

	_prev_anchored_count = post_constraint_anchored

	# Modulate looping wind audio dynamically
	_update_wind_audio(delta)

	# Record speed trail while flying through a Dyno or Spring jump
	if _dyno_airborne and velocity.length() > 180.0:
		_trail_points.append(global_position)
		if _trail_points.size() > 10:
			_trail_points.pop_front()
	elif not _trail_points.is_empty():
		_trail_points.pop_front()

	_update_scarf_physics(delta)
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
		h["sticky_releasing"] = false
		h["sticky_timer"] = 0.0

		_check_hand_world_interactions(hand_name, h["world_pos"] as Vector2)

		var best_hold: ClimbHold = _find_best_hold(h["world_pos"] as Vector2)
		_set_hovered_hold(h, best_hold)

		if grab_pressed and best_hold != null:
			_anchor_hand(h, best_hold)
	else:
		var hold := h["anchored_hold"] as ClimbHold
		if hold == null or not is_instance_valid(hold):
			_release_hand(h, false, "invalid")
			return
		if not hold.can_be_grabbed():
			var broken_pos: Vector2 = hold.global_position
			var broken_col: Color = hold.base_color
			_release_hand(h, false, "crumble")
			_play_sfx(_sfx_crumble, -2.0)
			if _vfx != null:
				_vfx.spawn_rock_debris(broken_pos, broken_col)
			hold_slipped.emit(hand_name, "crumble")
			return

		if hold.hold_type == ClimbHold.HoldType.ICE:
			var slip: float = float(h["ice_slip"]) + hold.ice_slip_speed * delta
			h["ice_slip"] = slip
			if slip >= hold.ice_max_slip_dist:
				var slip_pos: Vector2 = hold.global_position + Vector2(0.0, slip)
				_release_hand(h, false, "ice")
				_play_sfx(_sfx_slip, -2.0)
				if _vfx != null:
					_vfx.spawn_ice_shards(slip_pos)
				hold_slipped.emit(hand_name, "ice")
				return
			h["world_pos"] = hold.global_position + Vector2(0.0, slip)
		elif hold.hold_type == ClimbHold.HoldType.STICKY:
			h["ice_slip"] = 0.0
			if not grab_pressed:
				if not bool(h["sticky_releasing"]):
					h["sticky_releasing"] = true
					h["sticky_timer"] = 0.0
					sticky_hold_stuck.emit(hand_name)
				var st: float = float(h["sticky_timer"]) + delta
				h["sticky_timer"] = st
				var delay: float = maxf(0.05, hold.sticky_release_delay)
				var ratio: float = clampf(st / delay, 0.0, 1.0)
				var tug_vec: Vector2 = shoulder_pos - hold.global_position
				var tug_dir: Vector2 = tug_vec.normalized() if tug_vec.length_squared() > 1.0 else Vector2.DOWN
				h["world_pos"] = hold.global_position + tug_dir * (ratio * 18.0)
				if st >= hold.sticky_release_delay:
					var sticky_pos: Vector2 = hold.global_position
					_play_sfx(_sfx_sticky_pop, -2.0)
					if _vfx != null:
						_vfx.spawn_slime_drops(sticky_pos)
					_pull_history.clear()
					_release_hand(h, false, "sticky")
				return
			else:
				h["sticky_releasing"] = false
				h["sticky_timer"] = 0.0
				h["world_pos"] = hold.global_position
		else:
			h["ice_slip"] = 0.0
			h["sticky_releasing"] = false
			h["sticky_timer"] = 0.0
			h["world_pos"] = hold.global_position

		if not grab_pressed:
			_release_hand(h, true, "manual")


func _check_hand_world_interactions(hand_name: StringName, hand_world_pos: Vector2) -> void:
	for bird in _birds:
		if not is_instance_valid(bird):
			continue
		if bird.try_swat(hand_world_pos):
			_play_sfx(_sfx_bird_squawk, -2.0)
			if _vfx != null:
				_vfx.spawn_feathers(bird.global_position)
				_vfx.spawn_floating_callout(bird.global_position + Vector2(0.0, -24.0), "SWATTED!", Color("fef08a"), 1.05)

	for bell in _bells:
		if not is_instance_valid(bell):
			continue
		if bell.try_ring(hand_world_pos, hand_name):
			_play_sfx(_sfx_bell_ding, -2.0)
			if _vfx != null:
				_vfx.spawn_sparks(bell.global_position, Color("fde047"), 16)
				_vfx.spawn_floating_callout(bell.global_position + Vector2(0.0, -28.0), "DING!", Color("fde047"), 1.15)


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
		_release_hand(h, false, "tension")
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

	# Check Clutch-Save BEFORE setting anchored = true
	var is_clutch_save: bool = (
		not bool(_left["anchored"])
		and not bool(_right["anchored"])
		and not is_on_floor()
		and (global_position.y - _air_peak_y) >= 260.0
		and velocity.y >= 240.0
	)
	var saved_drop_m: float = (global_position.y - _air_peak_y) / 60.0

	_clear_hover(h)
	h["anchored"] = true
	h["anchored_hold"] = hold
	h["world_pos"] = hold.global_position
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["just_anchored"] = true
	h["sticky_releasing"] = false
	h["sticky_timer"] = 0.0
	_fall_scream_played = false
	hold.set_grabbed(hand_name, true)

	if is_clutch_save:
		_clutch_timer = 0.9
		_play_sfx(_sfx_clutch_save, -1.0)
		if _vfx != null:
			_vfx.spawn_chalk_burst(hold.global_position, Color(0.98, 0.99, 1.0), 18)
			_vfx.spawn_sparks(hold.global_position, Color("fde047"), 20)
			_vfx.spawn_floating_callout(hold.global_position + Vector2(0.0, -34.0), "CLUTCH SAVE!", Color("fde047"), 1.25)
		clutch_save_triggered.emit(saved_drop_m, hand_name)
	else:
		if hold.hold_type == ClimbHold.HoldType.STICKY:
			_play_sfx(_sfx_sticky_grab, -2.5)
		else:
			_play_sfx(_sfx_grab, -3.0)
		if _vfx != null:
			var hand_tint: Color = LEFT_HAND_COLOR if hand_name == &"left" else RIGHT_HAND_COLOR
			_vfx.spawn_chalk_burst(hold.global_position, Color(0.95, 0.97, 1.0).lerp(hand_tint, 0.20), 11)

	hand_anchor_changed.emit(hand_name, true)
	hand_grabbed_hold.emit(hand_name, hold)

	if not _has_started_climbing:
		_has_started_climbing = true
		first_climb_action.emit()


func _release_hand(h: Dictionary, play_sound: bool, reason: String = "manual") -> void:
	var hand_name: StringName = h["hand"]
	if not bool(h["anchored"]):
		return
	var hold := h["anchored_hold"] as ClimbHold
	if hold != null and is_instance_valid(hold):
		hold.set_grabbed(hand_name, false)
		if hold.hold_type == ClimbHold.HoldType.MOVING or hold.hold_type == ClimbHold.HoldType.ORBIT:
			_last_released_hold_vel = hold.current_velocity

	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
	var hand_world: Vector2 = h["world_pos"] as Vector2
	h["offset"] = (hand_world - shoulder_pos).limit_length(max_arm_reach)
	h["anchored"] = false
	h["anchored_hold"] = null
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["sticky_releasing"] = false
	h["sticky_timer"] = 0.0
	if play_sound:
		_play_sfx(_sfx_release, -5.0)
	hand_anchor_changed.emit(hand_name, false)
	hand_released_hold.emit(hand_name, hold, reason)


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
			if hold.hold_type == ClimbHold.HoldType.STICKY and bool(h["sticky_releasing"]):
				var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
				var delay: float = maxf(0.05, hold.sticky_release_delay)
				var ratio: float = clampf(float(h["sticky_timer"]) / delay, 0.0, 1.0)
				var tug_vec: Vector2 = shoulder_pos - hold.global_position
				var tug_dir: Vector2 = tug_vec.normalized() if tug_vec.length_squared() > 1.0 else Vector2.DOWN
				h["world_pos"] = hold.global_position + tug_dir * (ratio * 18.0)
			else:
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
	var tension: float = float(h["tension"])
	if tension > 0.55:
		var strain_ratio: float = clampf((tension - 0.55) / 0.45, 0.0, 1.0)
		var phase_off: float = 0.0 if hand_name == &"left" else 1.7
		var tremble_amp: float = 1.5 + strain_ratio * 3.8
		var tremble := Vector2(
			sin(_anim_time * 58.0 + phase_off) * tremble_amp,
			cos(_anim_time * 71.0 + phase_off) * tremble_amp * 0.65
		)
		elbow_local += tremble
	line.points = PackedVector2Array([shoulder_local, elbow_local, hand_local])
	var base_col: Color = LEFT_HAND_COLOR if hand_name == &"left" else RIGHT_HAND_COLOR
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


func _update_wind_audio(delta: float) -> void:
	if DisplayServer.get_name() == "headless" or _wind_audio == null:
		return
	if not _wind_audio.playing and _wind_audio.stream != null:
		_wind_audio.play()
	var alt_factor: float = clampf(-global_position.y / 3600.0, 0.0, 1.0)
	var fall_factor: float = clampf(maxf(0.0, velocity.y - 120.0) / 700.0, 0.0, 1.0)
	var gust_factor: float = clampf(external_wind_force.length() / 420.0, 0.0, 1.0)
	var intensity: float = clampf(alt_factor * 0.45 + fall_factor * 0.65 + gust_factor * 0.75, 0.0, 1.0)
	var target_db: float = lerpf(-38.0, -6.0, intensity)
	var target_pitch: float = lerpf(0.80, 1.48, intensity)
	var smooth: float = clampf(delta * 6.0, 0.0, 1.0)
	_wind_audio.volume_db = lerpf(_wind_audio.volume_db, target_db, smooth)
	_wind_audio.pitch_scale = lerpf(_wind_audio.pitch_scale, target_pitch, smooth)


func _reset_scarf_points() -> void:
	_scarf_points.clear()
	var neck: Vector2 = global_position + Vector2(0.0, -17.0)
	for i in range(SCARF_POINT_COUNT):
		_scarf_points.append(neck + Vector2(-float(i) * SCARF_SEG_LEN * 0.85, float(i) * 2.5))


func _update_scarf_physics(delta: float) -> void:
	if _scarf_points.size() != SCARF_POINT_COUNT:
		_reset_scarf_points()
	var tilt: float = clampf(velocity.x * 0.0005, -0.22, 0.22)
	var neck_world: Vector2 = global_position + Vector2(tilt * 10.0, -17.0)
	_scarf_points[0] = neck_world

	var flow_force: Vector2 = -velocity * 0.35 + external_wind_force * 0.85 + Vector2(-28.0, 75.0)
	var flutter_amp: float = 16.0 + minf((velocity.length() + external_wind_force.length()) * 0.08, 42.0)

	for i in range(1, SCARF_POINT_COUNT):
		var prev_pt: Vector2 = _scarf_points[i - 1]
		var cur_pt: Vector2 = _scarf_points[i]
		var wave: float = sin(_anim_time * 12.0 - float(i) * 1.15) * flutter_amp
		var flutter_vec := Vector2(wave * 0.35, wave * 0.65)
		cur_pt += (flow_force + flutter_vec) * delta
		var diff: Vector2 = cur_pt - prev_pt
		var dist: float = diff.length()
		if dist > 0.001:
			cur_pt = prev_pt + (diff / dist) * SCARF_SEG_LEN
		else:
			cur_pt = prev_pt + Vector2(-SCARF_SEG_LEN, 0.0)
		_scarf_points[i] = cur_pt


func _get_face_state() -> FaceState:
	if _splat_timer > 0.0:
		return FaceState.SPLAT
	if _clutch_timer > 0.0:
		return FaceState.CLUTCH
	if is_panic_falling():
		return FaceState.PANIC
	if maxf(float(_left["tension"]), float(_right["tension"])) > 0.55:
		return FaceState.STRAIN
	return FaceState.CALM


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
		_draw_procedural_climber(tilt)

	# Stretched golden honey strands when tugging off a STICKY hold
	_draw_sticky_strands(_left)
	_draw_sticky_strands(_right)

	# Hands (drawn on top of arm lines)
	_draw_hand(_left, LEFT_HAND_COLOR)
	_draw_hand(_right, RIGHT_HAND_COLOR)


func _draw_procedural_climber(tilt: float) -> void:
	var face_state: FaceState = _get_face_state()

	# Trailing 5-point physics scarf (drawn behind torso/head)
	if _scarf_points.size() == SCARF_POINT_COUNT:
		var local_scarf := PackedVector2Array()
		for pt in _scarf_points:
			local_scarf.append(to_local(pt))
		for i in range(SCARF_POINT_COUNT - 1):
			var w: float = lerpf(8.5, 4.2, float(i) / float(SCARF_POINT_COUNT - 1))
			draw_line(local_scarf[i], local_scarf[i + 1], Color("dc2626"), w, true)
			draw_line(local_scarf[i], local_scarf[i + 1], Color("f87171"), w * 0.36, true)

	# SPLAT squash-and-stretch pancake recovery transform anchored near feet
	var use_splat_xform: bool = _splat_timer > 0.0
	if use_splat_xform:
		var decay: float = clampf(_splat_timer / 0.95, 0.0, 1.0)
		var wobble: float = decay * (0.76 + 0.24 * cos((1.0 - decay) * PI * 4.0))
		var sx: float = 1.0 + 0.50 * wobble
		var sy: float = 1.0 - 0.44 * wobble
		draw_set_transform(Vector2(0.0, 36.0 * (1.0 - sy)), 0.0, Vector2(sx, sy))

	# Legs (dangling normally, flailing rapidly in PANIC!)
	var left_hip := Vector2(-9.0, 14.0)
	var right_hip := Vector2(9.0, 14.0)
	if face_state == FaceState.PANIC:
		var kick_l: float = sin(_anim_time * 28.0)
		var kick_r: float = sin(_anim_time * 28.0 + PI)
		var left_knee := Vector2(-15.0 + kick_l * 7.0, 24.0 + kick_l * 4.0)
		var right_knee := Vector2(15.0 + kick_r * 7.0, 24.0 + kick_r * 4.0)
		var left_foot := Vector2(-19.0 + kick_l * 13.0, 34.0 - absf(kick_l) * 8.0)
		var right_foot := Vector2(19.0 + kick_r * 13.0, 34.0 - absf(kick_r) * 8.0)
		draw_line(left_hip, left_knee, Color("293548"), 9.0, true)
		draw_line(left_knee, left_foot, Color("293548"), 8.0, true)
		draw_line(right_hip, right_knee, Color("293548"), 9.0, true)
		draw_line(right_knee, right_foot, Color("293548"), 8.0, true)
		draw_circle(left_foot, 5.0, Color("18202c"))
		draw_circle(right_foot, 5.0, Color("18202c"))
	else:
		var lag_x: float = clampf(-velocity.x * 0.035, -16.0, 16.0)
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
	# Scarf wrap around neck
	draw_rect(Rect2(Vector2(-12.0, -20.0), Vector2(24.0, 6.0)), Color("dc2626"), true)
	draw_circle(Vector2(-7.0, -17.0), 4.0, Color("b91c1c"))

	# Head base
	var head_center := Vector2(tilt * 14.0, -31.0)
	draw_circle(head_center, 14.0, Color("f4cba8"))
	draw_arc(head_center, 14.0, 0.0, TAU, 24, Color("c29570"), 1.2, true)

	# Expressive facial features
	_draw_face_expression(head_center, face_state)

	# Procedural unlockable hat
	_draw_hat(head_center)

	# Reset squash transform before drawing orbiting dizzy stars / clutch sparkles
	if use_splat_xform:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# SPLAT orbiting golden dizzy stars above head
	if face_state == FaceState.SPLAT:
		var star_orbit_center := head_center + Vector2(0.0, -18.0)
		for i in range(3):
			var ang: float = _anim_time * 7.5 + float(i) * (TAU / 3.0)
			var sp := star_orbit_center + Vector2(cos(ang) * 19.0, sin(ang) * 6.5)
			_draw_four_point_star(sp, 5.2, Color("fde047"))
	elif face_state == FaceState.CLUTCH:
		# Clutch hype sparkles around head
		var pulse: float = 0.7 + 0.3 * sin(_anim_time * 18.0)
		_draw_four_point_star(head_center + Vector2(-22.0, -12.0), 5.5 * pulse, Color("fde047"))
		_draw_four_point_star(head_center + Vector2(23.0, -14.0), 6.2 * pulse, Color("fef08a"))
		_draw_four_point_star(head_center + Vector2(18.0, 4.0), 4.2 * pulse, Color("38bdf8"))


func _draw_face_expression(head_center: Vector2, face_state: FaceState) -> void:
	var eye_l: Vector2 = head_center + Vector2(-4.8, -1.5)
	var eye_r: Vector2 = head_center + Vector2(4.8, -1.5)
	var ink := Color("111827")

	match face_state:
		FaceState.CALM:
			draw_circle(eye_l, 2.1, ink)
			draw_circle(eye_r, 2.1, ink)
			draw_arc(head_center + Vector2(0.0, 3.0), 4.5, 0.15 * PI, 0.85 * PI, 10, ink, 1.6, true)

		FaceState.STRAIN:
			# Furrowed angled brows
			draw_line(eye_l + Vector2(-3.5, -4.5), eye_l + Vector2(3.0, -2.0), ink, 2.0, true)
			draw_line(eye_r + Vector2(3.5, -4.5), eye_r + Vector2(-3.0, -2.0), ink, 2.0, true)
			# Squinting tense eyes
			draw_line(eye_l + Vector2(-2.5, 0.0), eye_l + Vector2(2.5, 0.0), ink, 2.2, true)
			draw_line(eye_r + Vector2(-2.5, 0.0), eye_r + Vector2(2.5, 0.0), ink, 2.2, true)
			# Clenched gritted teeth mouth
			var mouth_rect := Rect2(head_center + Vector2(-5.5, 3.2), Vector2(11.0, 4.6))
			draw_rect(mouth_rect, Color.WHITE, true)
			draw_rect(mouth_rect, ink, false, 1.5)
			draw_line(head_center + Vector2(-1.8, 3.2), head_center + Vector2(-1.8, 7.8), ink, 1.1)
			draw_line(head_center + Vector2(1.8, 3.2), head_center + Vector2(1.8, 7.8), ink, 1.1)
			draw_line(head_center + Vector2(-5.5, 5.5), head_center + Vector2(5.5, 5.5), ink, 1.0)

		FaceState.PANIC:
			# Wide white terrified eyes with shaking pupils
			draw_circle(eye_l, 4.2, Color.WHITE)
			draw_arc(eye_l, 4.2, 0.0, TAU, 16, ink, 1.4, true)
			draw_circle(eye_r, 4.2, Color.WHITE)
			draw_arc(eye_r, 4.2, 0.0, TAU, 16, ink, 1.4, true)
			var shake := Vector2(sin(_anim_time * 62.0) * 1.4, cos(_anim_time * 74.0) * 1.4)
			draw_circle(eye_l + shake, 1.5, ink)
			draw_circle(eye_r - shake * 0.8, 1.5, ink)
			# Screaming O-mouth
			var mouth_center := head_center + Vector2(0.0, 6.2)
			draw_circle(mouth_center, 4.4, Color("7f1d1d"))
			draw_arc(mouth_center, 4.4, 0.0, TAU, 16, ink, 1.6, true)
			draw_circle(mouth_center + Vector2(0.0, 2.0), 2.0, Color("f87171"))

		FaceState.SPLAT:
			# Comical X-eyes
			var r: float = 2.8
			draw_line(eye_l + Vector2(-r, -r), eye_l + Vector2(r, r), ink, 2.0, true)
			draw_line(eye_l + Vector2(r, -r), eye_l + Vector2(-r, r), ink, 2.0, true)
			draw_line(eye_r + Vector2(-r, -r), eye_r + Vector2(r, r), ink, 2.0, true)
			draw_line(eye_r + Vector2(r, -r), eye_r + Vector2(-r, r), ink, 2.0, true)
			# Dizzy wavy mouth
			var pts := PackedVector2Array([
				head_center + Vector2(-5.5, 5.5),
				head_center + Vector2(-2.0, 3.8),
				head_center + Vector2(2.0, 7.0),
				head_center + Vector2(5.5, 5.0),
			])
			draw_polyline(pts, ink, 1.8, true)

		FaceState.CLUTCH:
			# Hyped joyful eyes
			draw_arc(eye_l + Vector2(0.0, 1.0), 3.0, PI * 1.1, PI * 1.9, 10, ink, 2.2, true)
			draw_arc(eye_r + Vector2(0.0, 1.0), 3.0, PI * 1.1, PI * 1.9, 10, ink, 2.2, true)
			# Wide hyped grin
			var grin_pts := PackedVector2Array([
				head_center + Vector2(-6.5, 2.8),
				head_center + Vector2(6.5, 2.8),
				head_center + Vector2(4.2, 7.8),
				head_center + Vector2(0.0, 8.8),
				head_center + Vector2(-4.2, 7.8),
			])
			draw_colored_polygon(grin_pts, Color.WHITE)
			var grin_border := PackedVector2Array(grin_pts)
			grin_border.append(grin_pts[0])
			draw_polyline(grin_border, ink, 1.5, true)


func _draw_hat(head_center: Vector2) -> void:
	match _hat_id:
		"headband":
			# Red ninja headband across forehead + steel plate + fluttering ribbons
			draw_rect(Rect2(head_center + Vector2(-14.5, -10.5), Vector2(29.0, 5.5)), Color("dc2626"), true)
			draw_rect(Rect2(head_center + Vector2(-5.0, -10.0), Vector2(10.0, 4.5)), Color("cbd5e1"), true)
			draw_rect(Rect2(head_center + Vector2(-5.0, -10.0), Vector2(10.0, 4.5)), Color("475569"), false, 1.0)
			var flutter1: float = sin(_anim_time * 13.0) * 5.0
			var flutter2: float = cos(_anim_time * 15.0) * 4.5
			var tail_root := head_center + Vector2(-14.0, -8.0)
			draw_polyline(PackedVector2Array([
				tail_root,
				tail_root + Vector2(-10.0, -2.0 + flutter1 * 0.5),
				tail_root + Vector2(-21.0, 1.0 + flutter1),
			]), Color("ef4444"), 3.2, true)
			draw_polyline(PackedVector2Array([
				tail_root,
				tail_root + Vector2(-9.0, 3.0 + flutter2 * 0.5),
				tail_root + Vector2(-19.0, 7.0 + flutter2),
			]), Color("b91c1c"), 2.8, true)

		"clown":
			# Rainbow afro puffs crowning the head + bright red clown nose
			var puff_specs: Array[Dictionary] = [
				{"off": Vector2(-13.5, -7.5), "r": 6.5, "col": Color("ef4444")},
				{"off": Vector2(-9.0, -14.0), "r": 7.0, "col": Color("f97316")},
				{"off": Vector2(-2.0, -17.0), "r": 7.2, "col": Color("facc15")},
				{"off": Vector2(5.5, -15.5), "r": 7.0, "col": Color("22c55e")},
				{"off": Vector2(11.5, -11.5), "r": 6.6, "col": Color("3b82f6")},
				{"off": Vector2(14.0, -5.0), "r": 6.0, "col": Color("a855f7")},
			]
			for spec in puff_specs:
				var off_v: Vector2 = spec["off"] as Vector2
				var pr: float = float(spec["r"])
				var pc: Color = spec["col"] as Color
				draw_circle(head_center + off_v, pr, pc)
			# Bright red round clown nose
			draw_circle(head_center + Vector2(0.0, 1.5), 4.0, Color("ef4444"))
			draw_circle(head_center + Vector2(-1.2, 0.3), 1.3, Color(1.0, 0.92, 0.92, 0.9))

		"viking":
			# Steel gray horned helmet with iron rim + twin curved ivory horns
			draw_arc(head_center + Vector2(0.0, -1.0), 14.8, PI * 0.96, TAU + 0.14, 22, Color("64748b"), 6.5, true)
			draw_line(head_center + Vector2(-15.5, -6.5), head_center + Vector2(15.5, -6.5), Color("cbd5e1"), 3.2, true)
			draw_circle(head_center + Vector2(0.0, -6.5), 2.2, Color("facc15"))
			# Left curved horn
			var left_horn := PackedVector2Array([
				head_center + Vector2(-13.0, -8.0),
				head_center + Vector2(-23.0, -14.0),
				head_center + Vector2(-26.0, -25.0),
				head_center + Vector2(-19.0, -17.0),
				head_center + Vector2(-11.0, -13.0),
			])
			draw_colored_polygon(left_horn, Color("fef3c7"))
			draw_polyline(left_horn, Color("92400e"), 1.2, true)
			# Right curved horn
			var right_horn := PackedVector2Array([
				head_center + Vector2(13.0, -8.0),
				head_center + Vector2(23.0, -14.0),
				head_center + Vector2(26.0, -25.0),
				head_center + Vector2(19.0, -17.0),
				head_center + Vector2(11.0, -13.0),
			])
			draw_colored_polygon(right_horn, Color("fef3c7"))
			draw_polyline(right_horn, Color("92400e"), 1.2, true)

		"crown":
			# Gleaming golden summit crown with jewels
			var crown_pts := PackedVector2Array([
				head_center + Vector2(-12.5, -10.5),
				head_center + Vector2(-13.5, -23.0),
				head_center + Vector2(-5.5, -16.5),
				head_center + Vector2(0.0, -26.5),
				head_center + Vector2(5.5, -16.5),
				head_center + Vector2(13.5, -23.0),
				head_center + Vector2(12.5, -10.5),
			])
			draw_colored_polygon(crown_pts, Color("facc15"))
			var crown_border := PackedVector2Array(crown_pts)
			crown_border.append(crown_pts[0])
			draw_polyline(crown_border, Color("a16207"), 1.6, true)
			# Gem dots
			draw_circle(head_center + Vector2(0.0, -14.5), 2.3, Color("ef4444"))
			draw_circle(head_center + Vector2(-7.0, -13.5), 1.9, Color("38bdf8"))
			draw_circle(head_center + Vector2(7.0, -13.5), 1.9, Color("22c55e"))

		_:
			# "default" yellow hard hat
			draw_arc(head_center, 14.5, PI * 0.92, TAU + 0.25, 22, Color("facc15"), 5.5, true)
			draw_line(head_center + Vector2(-16.0, -6.5), head_center + Vector2(16.0, -6.5), Color("eab308"), 3.0, true)
			draw_arc(head_center + Vector2(-2.0, -3.0), 11.5, PI * 1.15, PI * 1.65, 10, Color(1.0, 0.99, 0.82, 0.72), 2.0, true)


func _draw_four_point_star(center: Vector2, radius: float, color: Color) -> void:
	var inner: float = radius * 0.34
	var pts := PackedVector2Array([
		center + Vector2(0.0, -radius),
		center + Vector2(inner, -inner),
		center + Vector2(radius, 0.0),
		center + Vector2(inner, inner),
		center + Vector2(0.0, radius),
		center + Vector2(-inner, inner),
		center + Vector2(-radius, 0.0),
		center + Vector2(-inner, -inner),
	])
	draw_colored_polygon(pts, color)


func _draw_sticky_strands(h: Dictionary) -> void:
	if not bool(h["anchored"]) or not bool(h["sticky_releasing"]):
		return
	var hold := h["anchored_hold"] as ClimbHold
	if hold == null or not is_instance_valid(hold):
		return
	var a: Vector2 = to_local(hold.global_position)
	var b: Vector2 = to_local(h["world_pos"] as Vector2)
	var diff: Vector2 = b - a
	var dist: float = diff.length()
	var dir: Vector2 = diff / dist if dist > 0.5 else Vector2.DOWN
	var perp := Vector2(-dir.y, dir.x)
	var delay: float = maxf(0.05, hold.sticky_release_delay)
	var ratio: float = clampf(float(h["sticky_timer"]) / delay, 0.0, 1.0)

	# 3 stretched golden honey strands thinning as release nears
	var offsets: Array[float] = [-7.0, 0.0, 7.0]
	for idx in range(offsets.size()):
		var side: float = offsets[idx]
		var p0: Vector2 = a + perp * side
		var p2: Vector2 = b + perp * (side * 0.65)
		var sag: float = 3.5 + ratio * 4.0
		var mid: Vector2 = (p0 + p2) * 0.5 + Vector2(0.0, sag)
		var width: float = lerpf(4.2, 1.6, ratio) * (1.15 if idx == 1 else 0.8)
		draw_polyline(PackedVector2Array([p0, mid, p2]), Color("f59e0b"), width, true)
		draw_polyline(PackedVector2Array([p0, mid, p2]), Color("fef08a"), width * 0.4, true)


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

	# Co-op mini pill label above hand
	if _coop_labels_enabled:
		var hand_name: StringName = h["hand"]
		var label_txt: String = _left_coop_label if hand_name == &"left" else _right_coop_label
		if not label_txt.is_empty():
			var font: Font = ThemeDB.fallback_font
			if font != null:
				var font_size: int = 11
				var text_size: Vector2 = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
				var pad_x: float = 6.0
				var pill_w: float = text_size.x + pad_x * 2.0
				var pill_h: float = 16.0
				var pill_center := p + Vector2(0.0, -26.0)
				var pill_rect := Rect2(pill_center - Vector2(pill_w * 0.5, pill_h * 0.5), Vector2(pill_w, pill_h))
				draw_rect(pill_rect, Color(0.06, 0.09, 0.15, 0.86), true)
				draw_rect(pill_rect, color, false, 1.5)
				var text_pos := Vector2(
					pill_center.x - text_size.x * 0.5,
					pill_center.y + font.get_ascent(font_size) * 0.36
				)
				draw_string(font, text_pos, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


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
