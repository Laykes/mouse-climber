class_name Climber
extends CharacterBody2D

## Physics-based 2D climber controlled via left and right hand deltas + grab buttons.
## Supports Climbing (Normal, Dyno, Ice, Crumble, Moving/Orbit, Sticky, Hot, Slingshot,
## Phase, Left/Right-only, Counterweight, SwingRope), Swimming (WaterZone), Wings/Gliding,
## Low-G (GravityZone), SpringPads, Wind forces, Bird swatting, Bell ringing, Clutch saves, and hats.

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
signal water_breached(breach_velocity: Vector2)
signal wings_changed(active: bool)
signal slingshot_launched(launch_velocity: Vector2)
signal hand_burned(hand: StringName)

enum FaceState { CALM, STRAIN, PANIC, SPLAT, CLUTCH }
enum MoveMode { CLIMB, SWIM, WING, LOW_G }

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")
const TENSION_WARN_COLOR := Color("ef4444")
const SCARF_POINT_COUNT: int = 5
const SCARF_SEG_LEN: float = 10.5

const TEX_ARM_BICEP_PATH: String = "res://assets/sprites/hires/climber_arm_bicep.png"
const TEX_ARM_FOREARM_PATH: String = "res://assets/sprites/hires/climber_arm_forearm.png"
const TEX_HAND_LEFT_FIST_PATH: String = "res://assets/sprites/hires/climber_hand_left_fist.png"
const TEX_HAND_LEFT_OPEN_PATH: String = "res://assets/sprites/hires/climber_hand_left_open.png"
const TEX_HAND_RIGHT_FIST_PATH: String = "res://assets/sprites/hires/climber_hand_right_fist.png"
const TEX_HAND_RIGHT_OPEN_PATH: String = "res://assets/sprites/hires/climber_hand_right_open.png"

const FACE_TEX_PATHS: Dictionary = {
	FaceState.STRAIN: "res://assets/sprites/hires/climber_face_strain.png",
	FaceState.PANIC: "res://assets/sprites/hires/climber_face_panic.png",
	FaceState.SPLAT: "res://assets/sprites/hires/climber_face_splat.png",
	FaceState.CLUTCH: "res://assets/sprites/hires/climber_face_clutch.png",
}

const HAT_TEX_PATHS: Dictionary = {
	"default": "res://assets/sprites/hires/hat_default.png",
	"headband": "res://assets/sprites/hires/hat_headband.png",
	"clown": "res://assets/sprites/hires/hat_clown.png",
	"viking": "res://assets/sprites/hires/hat_viking.png",
	"crown": "res://assets/sprites/hires/hat_crown.png",
	"diver": "res://assets/sprites/hires/hat_diver.png",
	"icarus": "res://assets/sprites/hires/hat_icarus.png",
	"astro": "res://assets/sprites/hires/hat_astro.png",
	"apex_halo": "res://assets/sprites/hires/hat_apex_halo.png",
}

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

@export_group("Ground Recovery")
@export var ground_center_x: float = 0.0
@export var ground_floor_y: float = 0.0
@export var ground_walk_speed: float = 220.0
@export var ground_walk_accel: float = 12.0
@export var ground_walk_start_dist: float = 65.0
@export var ground_walk_stop_dist: float = 4.0
@export var ground_walk_land_delay: float = 0.25

var simulation_paused: bool = false
var external_wind_force: Vector2 = Vector2.ZERO

var _holds: Array[ClimbHold] = []
var _ropes: Array[SwingRope] = []
var _birds: Array[HazardBird] = []
var _bells: Array[ClimbBell] = []
var _vfx: VfxSpawner = null
var _has_started_climbing: bool = false
var _was_on_floor: bool = false
var _dual_mouse: Node = null

var _active_water_zone: WaterZone = null
var _active_thermal_zone: ThermalZone = null
var _active_gravity_zone: GravityZone = null
var _was_in_water: bool = false

var _has_wings: bool = false
var _wing_stamina: float = 0.0
var _wing_max_stamina: float = 100.0
var _wing_valid_y_min: float = -INF
var _wing_valid_y_max: float = INF
var _is_gliding: bool = false
var _wing_flap_visual_l: float = 0.0
var _wing_flap_visual_r: float = 0.0
var _flap_sfx_cooldown: float = 0.0
var _swim_sfx_cooldown: float = 0.0
var _bubble_vfx_timer: float = 0.0

var _slingshot_active: bool = false
var _slingshot_charge: Vector2 = Vector2.ZERO
var _slingshot_hold: ClimbHold = null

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
var _walking_to_center: bool = false
var _walk_delay_timer: float = 0.0
var _walk_cycle: float = 0.0
var _walk_dir: float = 0.0
var _walk_dust_timer: float = 0.0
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
	"anchored_rope": null,
	"hovered_hold": null,
	"tension": 0.0,
	"ice_slip": 0.0,
	"just_anchored": false,
	"sticky_releasing": false,
	"sticky_timer": 0.0,
	"hot_timer": 0.0,
	"burn_cooldown": 0.0,
	"wing_peak_y": -48.0,
	"paddle_glow": 0.0,
	"burn_vfx_timer": 0.0,
	"snap_pop": 0.0,
}

var _right: Dictionary = {
	"hand": &"right",
	"offset": Vector2(68.0, -48.0),
	"world_pos": Vector2.ZERO,
	"anchored": false,
	"anchored_hold": null,
	"anchored_rope": null,
	"hovered_hold": null,
	"tension": 0.0,
	"ice_slip": 0.0,
	"just_anchored": false,
	"sticky_releasing": false,
	"sticky_timer": 0.0,
	"hot_timer": 0.0,
	"burn_cooldown": 0.0,
	"wing_peak_y": -48.0,
	"paddle_glow": 0.0,
	"burn_vfx_timer": 0.0,
	"snap_pop": 0.0,
}

@onready var _left_arm_line: Line2D = $LeftArmLine
@onready var _right_arm_line: Line2D = $RightArmLine
@onready var _body_sprite: Sprite2D = get_node_or_null("CustomVisuals/BodySprite") as Sprite2D
@onready var _sfx_player: AudioStreamPlayer = $SfxPlayer
@onready var _wind_audio: AudioStreamPlayer = get_node_or_null("WindAudioPlayer") as AudioStreamPlayer

var _tex_arm_bicep: Texture2D = null
var _tex_arm_forearm: Texture2D = null
var _tex_hand_left_fist: Texture2D = null
var _tex_hand_left_open: Texture2D = null
var _tex_hand_right_fist: Texture2D = null
var _tex_hand_right_open: Texture2D = null
var _face_textures: Dictionary = {}
var _hat_textures: Dictionary = {}
var _body_base_scale: Vector2 = Vector2.ONE
var _body_base_pos: Vector2 = Vector2(0.0, -12.0)
var _body_shadow_sprite: Sprite2D = null
var _body_anim_mat: ShaderMaterial = null
var _body_squash: float = 1.0
var _body_squash_vel: float = 0.0
var _leg_sway_smooth: float = 0.0
var _left_elbow_local: Vector2 = Vector2(-52.0, -2.0)
var _right_elbow_local: Vector2 = Vector2(52.0, -2.0)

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
var _sfx_splash: AudioStreamWAV
var _sfx_swim_stroke: AudioStreamWAV
var _sfx_wing_flap: AudioStreamWAV
var _sfx_slingshot: AudioStreamWAV
var _sfx_sizzle: AudioStreamWAV
var _sfx_phase_tick: AudioStreamWAV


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
	_sfx_splash = ProceduralSFX.create_splash_sound()
	_sfx_swim_stroke = ProceduralSFX.create_swim_stroke_sound()
	_sfx_wing_flap = ProceduralSFX.create_wing_flap_sound()
	_sfx_slingshot = ProceduralSFX.create_slingshot_sound()
	_sfx_sizzle = ProceduralSFX.create_sizzle_sound()
	_sfx_phase_tick = ProceduralSFX.create_phase_tick_sound()

	if DisplayServer.get_name() != "headless" and _wind_audio != null:
		_wind_audio.stream = ProceduralSFX.create_wind_loop()
		_wind_audio.volume_db = -42.0
		_wind_audio.pitch_scale = 0.85
		_wind_audio.play()

	_load_custom_art_assets()

	_air_peak_y = global_position.y
	_reset_scarf_points()
	_sync_hand_world_positions()
	_update_arm_lines()


func set_holds(holds: Array[ClimbHold]) -> void:
	_holds = holds


func set_ropes(ropes: Array[SwingRope]) -> void:
	_ropes = ropes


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


func set_environment_zones(
	wind_vec: Vector2,
	water_zone: WaterZone,
	thermal_zone: ThermalZone,
	gravity_zone: GravityZone
) -> void:
	external_wind_force = wind_vec
	_active_water_zone = water_zone
	_active_thermal_zone = thermal_zone
	_active_gravity_zone = gravity_zone


func grant_wings(max_stamina: float = 100.0, valid_y_min: float = -INF, valid_y_max: float = INF) -> void:
	var was_active: bool = _has_wings
	_has_wings = true
	_wing_max_stamina = maxf(20.0, max_stamina)
	_wing_stamina = _wing_max_stamina
	_wing_valid_y_min = valid_y_min
	_wing_valid_y_max = valid_y_max
	_left["wing_peak_y"] = (_left["offset"] as Vector2).y
	_right["wing_peak_y"] = (_right["offset"] as Vector2).y
	if not was_active:
		wings_changed.emit(true)
	queue_redraw()


func clear_wings(emit_fx: bool = false) -> void:
	if not _has_wings:
		return
	_has_wings = false
	_wing_stamina = 0.0
	_is_gliding = false
	_wing_flap_visual_l = 0.0
	_wing_flap_visual_r = 0.0
	_wing_valid_y_min = -INF
	_wing_valid_y_max = INF
	if emit_fx and _vfx != null:
		_vfx.spawn_feathers(global_position, 10)
	wings_changed.emit(false)
	queue_redraw()


func get_move_mode() -> MoveMode:
	if _active_water_zone != null:
		return MoveMode.SWIM
	if _has_wings:
		return MoveMode.WING
	if _active_gravity_zone != null:
		return MoveMode.LOW_G
	return MoveMode.CLIMB


func has_active_wings() -> bool:
	return _has_wings


func get_wing_stamina_ratio() -> float:
	if not _has_wings:
		return 0.0
	return clampf(_wing_stamina / maxf(1.0, _wing_max_stamina), 0.0, 1.0)


func is_gliding() -> bool:
	return _is_gliding


func is_in_water() -> bool:
	return _active_water_zone != null


func is_in_low_g() -> bool:
	return _active_gravity_zone != null


func get_hand_tension(hand: StringName) -> float:
	return float(_get_hand_dict(hand)["tension"])


func is_panic_falling() -> bool:
	if _active_water_zone != null or _is_gliding or _active_gravity_zone != null:
		return false
	return (
		not bool(_left["anchored"])
		and not bool(_right["anchored"])
		and not is_on_floor()
		and velocity.y > 320.0
		and (global_position.y - _air_peak_y) > 150.0
	)


func get_air_peak_y() -> float:
	return _air_peak_y


func is_walking_to_center() -> bool:
	return _walking_to_center


func reset_to(spawn_pos: Vector2) -> void:
	_release_hand(_left, false, "reset")
	_release_hand(_right, false, "reset")
	_clear_hover(_left)
	_clear_hover(_right)
	_has_started_climbing = false
	global_position = spawn_pos
	velocity = Vector2.ZERO
	external_wind_force = Vector2.ZERO
	_active_water_zone = null
	_active_thermal_zone = null
	_active_gravity_zone = null
	_was_in_water = false
	clear_wings(false)
	_is_gliding = false
	_wing_flap_visual_l = 0.0
	_wing_flap_visual_r = 0.0
	_flap_sfx_cooldown = 0.0
	_swim_sfx_cooldown = 0.0
	_bubble_vfx_timer = 0.0
	_slingshot_active = false
	_slingshot_charge = Vector2.ZERO
	_slingshot_hold = null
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
	_stop_ground_walk()
	_walk_delay_timer = 0.0
	_walk_cycle = 0.0
	_walk_dir = 0.0
	_walk_dust_timer = 0.0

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
	_left["anchored_rope"] = null
	_right["anchored_rope"] = null
	_left["hot_timer"] = 0.0
	_right["hot_timer"] = 0.0
	_left["burn_cooldown"] = 0.0
	_right["burn_cooldown"] = 0.0
	_left["wing_peak_y"] = -48.0
	_right["wing_peak_y"] = -48.0
	_left["paddle_glow"] = 0.0
	_right["paddle_glow"] = 0.0
	_left["burn_vfx_timer"] = 0.0
	_right["burn_vfx_timer"] = 0.0
	_left["snap_pop"] = 0.0
	_right["snap_pop"] = 0.0
	_body_squash = 1.0
	_body_squash_vel = 0.0
	_leg_sway_smooth = 0.0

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
	_slingshot_active = false
	_slingshot_charge = Vector2.ZERO
	_slingshot_hold = null
	_stop_ground_walk()
	_dyno_airborne = true
	_body_squash = 1.20
	_body_squash_vel = -1.2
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
	if _has_wings:
		_wing_stamina = maxf(0.0, _wing_stamina - 25.0)
		if _vfx != null:
			_vfx.spawn_feathers(global_position, 8)
	_slingshot_active = false
	_slingshot_charge = Vector2.ZERO
	_slingshot_hold = null
	velocity = impulse
	_stop_ground_walk()
	_pull_history.clear()
	_last_released_hold_vel = Vector2.ZERO
	_dyno_airborne = true
	_body_squash = 1.20
	_body_squash_vel = -1.2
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
	if _flap_sfx_cooldown > 0.0:
		_flap_sfx_cooldown = maxf(0.0, _flap_sfx_cooldown - delta)
	if _swim_sfx_cooldown > 0.0:
		_swim_sfx_cooldown = maxf(0.0, _swim_sfx_cooldown - delta)
	_wing_flap_visual_l = maxf(0.0, _wing_flap_visual_l - delta * 3.8)
	_wing_flap_visual_r = maxf(0.0, _wing_flap_visual_r - delta * 3.8)

	# Water entry / Dolphin Breach detection
	var in_water_now: bool = _active_water_zone != null
	if in_water_now and not _was_in_water:
		velocity *= 0.45
		_air_peak_y = global_position.y
		_fall_scream_played = false
		_dyno_airborne = false
		_play_sfx(_sfx_splash, -2.0)
		if _vfx != null:
			var splash_y: float = global_position.y if _active_water_zone.is_bubble else _active_water_zone.get_surface_y()
			_vfx.spawn_water_splash(Vector2(global_position.x, splash_y), 14)
	elif not in_water_now and _was_in_water:
		if velocity.y < -140.0:
			velocity.y = clampf(velocity.y * 1.32, -740.0, -520.0)
			_dyno_airborne = true
			_air_peak_y = global_position.y
			_play_sfx(_sfx_splash, -1.5)
			if _vfx != null:
				_vfx.spawn_water_splash(global_position + Vector2(0.0, 20.0), 18)
			water_breached.emit(velocity)
	_was_in_water = in_water_now

	# Auto-expire wings if climber leaves the allowed wing altitude span
	if _has_wings and (global_position.y < _wing_valid_y_min or global_position.y > _wing_valid_y_max):
		clear_wings(true)

	_is_gliding = false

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

	# Carry climber smoothly along MOVING, ORBIT, COUNTERWEIGHT holds and SwingRopes
	if anchored_count > 0:
		var carry_disp := Vector2.ZERO
		var moving_count: int = 0
		var active_sling: ClimbHold = null
		for h in [_left, _right]:
			if bool(h["anchored"]):
				var rope := h["anchored_rope"] as SwingRope
				if rope != null and is_instance_valid(rope):
					carry_disp += rope.frame_displacement
					moving_count += 1
					continue
				var hold := h["anchored_hold"] as ClimbHold
				if hold != null and is_instance_valid(hold):
					if hold.hold_type == ClimbHold.HoldType.SLINGSHOT:
						active_sling = hold
					if (
						hold.hold_type == ClimbHold.HoldType.MOVING
						or hold.hold_type == ClimbHold.HoldType.ORBIT
						or hold.hold_type == ClimbHold.HoldType.COUNTERWEIGHT
					):
						carry_disp += hold.frame_displacement
						moving_count += 1
		if active_sling != null:
			_slingshot_active = true
			_slingshot_hold = active_sling
		else:
			_slingshot_active = false
			_slingshot_charge = Vector2.ZERO
			_slingshot_hold = null
		if moving_count > 0:
			move_and_collide(carry_disp / float(moving_count))

	# Pulling forces, Slingshot charging, Rope pumping & Dyno whip buffer
	if anchored_count > 0:
		_dyno_airborne = false
		_air_peak_y = global_position.y
		var frame_pull := Vector2.ZERO
		if bool(_left["anchored"]) and not bool(_left["just_anchored"]) and not bool(_left["sticky_releasing"]) and left_delta != Vector2.ZERO:
			var hold_l := _left["anchored_hold"] as ClimbHold
			var eff_l: float = hold_l.ice_pull_efficiency if hold_l != null and hold_l.hold_type == ClimbHold.HoldType.ICE else 1.0
			frame_pull += (-left_delta * eff_l) / float(anchored_count)
			if hold_l != null and is_instance_valid(hold_l) and hold_l.hold_type == ClimbHold.HoldType.COUNTERWEIGHT and left_delta.y > 0.0:
				hold_l.apply_cw_pull(left_delta.y * 0.35)
		if bool(_right["anchored"]) and not bool(_right["just_anchored"]) and not bool(_right["sticky_releasing"]) and right_delta != Vector2.ZERO:
			var hold_r := _right["anchored_hold"] as ClimbHold
			var eff_r: float = hold_r.ice_pull_efficiency if hold_r != null and hold_r.hold_type == ClimbHold.HoldType.ICE else 1.0
			frame_pull += (-right_delta * eff_r) / float(anchored_count)
			if hold_r != null and is_instance_valid(hold_r) and hold_r.hold_type == ClimbHold.HoldType.COUNTERWEIGHT and right_delta.y > 0.0:
				hold_r.apply_cw_pull(right_delta.y * 0.35)

		if _slingshot_active and _slingshot_hold != null and is_instance_valid(_slingshot_hold):
			if frame_pull != Vector2.ZERO:
				_slingshot_charge = (_slingshot_charge + frame_pull * 1.35).limit_length(_slingshot_hold.slingshot_max_stretch)
				if global_position.distance_to(_slingshot_hold.global_position) < max_arm_reach * 0.82:
					move_and_collide(-frame_pull * 0.18)
		else:
			_pull_history.append(frame_pull)
			if _pull_history.size() > dyno_window_frames:
				_pull_history.pop_front()

			if frame_pull != Vector2.ZERO:
				var pumped_rope: bool = false
				for h in [_left, _right]:
					if bool(h["anchored"]) and h["anchored_rope"] != null and is_instance_valid(h["anchored_rope"]):
						(h["anchored_rope"] as SwingRope).apply_pump(frame_pull / float(anchored_count), delta)
						pumped_rope = true
				if not pumped_rope:
					velocity += frame_pull * pull_impulse_gain
					move_and_collide(frame_pull * direct_pull_assist)
				else:
					velocity += frame_pull * (pull_impulse_gain * 0.25)
	else:
		if _prev_anchored_count > 0:
			if _slingshot_active and _slingshot_charge.length() >= 28.0:
				var launch_dir: Vector2 = _slingshot_charge.normalized()
				if launch_dir.y > -0.25:
					launch_dir = (launch_dir + Vector2(0.0, -0.40)).normalized()
				var pwr: float = _slingshot_hold.slingshot_power if (_slingshot_hold != null and is_instance_valid(_slingshot_hold)) else 7.4
				var max_spd: float = _slingshot_hold.slingshot_max_speed if (_slingshot_hold != null and is_instance_valid(_slingshot_hold)) else 980.0
				var two_bonus: float = _slingshot_hold.slingshot_two_hand_bonus if (_slingshot_hold != null and is_instance_valid(_slingshot_hold)) else 1.22
				var launch_speed: float = clampf(_slingshot_charge.length() * pwr, 520.0, max_spd)
				if _two_hand_grace_timer > 0.0:
					launch_speed = minf(launch_speed * two_bonus, max_spd * 1.10)
				velocity = launch_dir * launch_speed
				_dyno_airborne = true
				_play_sfx(_sfx_slingshot, -1.5)
				if _vfx != null:
					_vfx.spawn_sparks(global_position, Color("f472b6"), 18)
				slingshot_launched.emit(velocity)
				dyno_launched.emit(velocity)
			else:
				var whip_vec := Vector2.ZERO
				for pv in _pull_history:
					whip_vec += pv
				var eff_dyno_min: float = dyno_min_pull_distance * (0.55 if _active_gravity_zone != null else 1.0)
				if whip_vec.length() >= eff_dyno_min:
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
		_slingshot_active = false
		_slingshot_charge = Vector2.ZERO
		_slingshot_hold = null

	# Gravity, Water Swimming, Wings/Glide, Low-G, External Wind & Damping
	if anchored_count > 0:
		_stop_ground_walk()
		var hang_g: float = _active_water_zone.get_water_gravity() if _active_water_zone != null else gravity * hang_gravity_scale
		velocity.y += hang_g * delta
		if external_wind_force != Vector2.ZERO:
			velocity += external_wind_force * 0.25 * delta
		velocity = velocity.lerp(Vector2.ZERO, clampf(hang_damping * delta, 0.0, 1.0))
		if _has_wings:
			_wing_stamina = minf(_wing_max_stamina, _wing_stamina + 75.0 * delta)
	elif _active_water_zone != null:
		_stop_ground_walk()
		_air_peak_y = global_position.y
		_fall_scream_played = false
		velocity.y += _active_water_zone.get_water_gravity() * delta
		velocity += _active_water_zone.get_current_force() * delta
		velocity = velocity.lerp(Vector2.ZERO, clampf(2.6 * delta, 0.0, 1.0))

		var is_fb: bool = dmi != null and dmi.input_mode == dmi.InputMode.FALLBACK
		for hand_pair in [[_left, left_delta, left_grab], [_right, right_delta, right_grab]]:
			var hd: Dictionary = hand_pair[0] as Dictionary
			var hdelta: Vector2 = hand_pair[1] as Vector2
			var hgrab: bool = bool(hand_pair[2])
			if hgrab:
				var stroke: Vector2 = (-hdelta).limit_length(45.0)
				if is_fb:
					stroke.y *= 1.45
					stroke.x *= 0.55
				if stroke.length_squared() > 1.0:
					velocity += stroke * 5.8
					hd["paddle_glow"] = 1.0
			else:
				var rec_stroke: Vector2 = (-hdelta).limit_length(25.0)
				velocity += rec_stroke * 0.45

		# Synchronized breaststroke surge when pulling both hands downward
		if left_grab and right_grab and left_delta.y > 4.0 and right_delta.y > 4.0:
			velocity.y -= minf(left_delta.y, right_delta.y) * 4.5
			if _swim_sfx_cooldown <= 0.0:
				_play_sfx(_sfx_swim_stroke, -3.5)
				_swim_sfx_cooldown = 0.22
			if _vfx != null:
				_vfx.spawn_bubbles(global_position, 4)
		elif ((left_grab and left_delta.length() > 14.0) or (right_grab and right_delta.length() > 14.0)) and _swim_sfx_cooldown <= 0.0:
			_play_sfx(_sfx_swim_stroke, -5.0)
			_swim_sfx_cooldown = 0.26

		_bubble_vfx_timer -= delta
		if _bubble_vfx_timer <= 0.0:
			_bubble_vfx_timer = 0.45
			if _vfx != null and velocity.length() > 60.0:
				_vfx.spawn_bubbles(global_position + Vector2(0.0, -24.0), 2)

		if velocity.length() > 560.0:
			velocity = velocity.normalized() * 560.0
		if _has_wings:
			_wing_stamina = minf(_wing_max_stamina, _wing_stamina + 35.0 * delta)
	else:
		var grav_scale: float = _active_gravity_zone.gravity_scale if _active_gravity_zone != null else 1.0
		var drag_x: float = _active_gravity_zone.air_drag if _active_gravity_zone != null else air_damping

		if _has_wings:
			if is_on_floor():
				_wing_stamina = minf(_wing_max_stamina, _wing_stamina + 75.0 * delta)
			elif _active_thermal_zone != null:
				_wing_stamina = minf(_wing_max_stamina, _wing_stamina + _active_thermal_zone.stamina_regen_rate * delta)
			else:
				_wing_stamina = minf(_wing_max_stamina, _wing_stamina + 6.0 * delta)

			var flap_dy_l: float = clampf(left_delta.y, 0.0, 42.0) if left_delta.y > 2.5 else 0.0
			var flap_dy_r: float = clampf(right_delta.y, 0.0, 42.0) if right_delta.y > 2.5 else 0.0
			var total_dy: float = flap_dy_l + flap_dy_r
			if total_dy > 0.0 and _wing_stamina > 0.0:
				var range_l: float = clampf(((_left["offset"] as Vector2).y - float(_left["wing_peak_y"])) / 70.0, 0.38, 1.35)
				var range_r: float = clampf(((_right["offset"] as Vector2).y - float(_right["wing_peak_y"])) / 70.0, 0.38, 1.35)
				var lift: float = flap_dy_l * 6.4 * range_l + flap_dy_r * 6.4 * range_r
				var steer_x: float = flap_dy_l * 2.1 - flap_dy_r * 2.1
				if dmi != null and dmi.input_mode == dmi.InputMode.FALLBACK:
					lift *= 1.55
					steer_x *= 0.35
				if flap_dy_l > 0.0 and flap_dy_r > 0.0:
					lift *= 1.25
				velocity.y = maxf(-640.0, velocity.y - lift)
				velocity.x += steer_x
				_wing_stamina = maxf(0.0, _wing_stamina - total_dy * 0.16)
				if flap_dy_l > 0.0:
					_left["wing_peak_y"] = lerpf(float(_left["wing_peak_y"]), (_left["offset"] as Vector2).y, 0.14)
					_wing_flap_visual_l = clampf(_wing_flap_visual_l + flap_dy_l * 0.04, 0.0, 1.0)
				if flap_dy_r > 0.0:
					_right["wing_peak_y"] = lerpf(float(_right["wing_peak_y"]), (_right["offset"] as Vector2).y, 0.14)
					_wing_flap_visual_r = clampf(_wing_flap_visual_r + flap_dy_r * 0.04, 0.0, 1.0)
				if _flap_sfx_cooldown <= 0.0:
					_play_sfx(_sfx_wing_flap, -3.0)
					_flap_sfx_cooldown = 0.18
					if _vfx != null and total_dy >= 16.0:
						_vfx.spawn_feathers(global_position, 2)

			var glide_req: bool = (left_grab and right_grab) or (dmi != null and dmi.input_mode == dmi.InputMode.FALLBACK and (left_grab or right_grab))
			if not is_on_floor() and glide_req:
				_is_gliding = true
				grav_scale = minf(grav_scale, 0.26)
				velocity.x += ((_left["offset"] as Vector2).y - (_right["offset"] as Vector2).y) * 2.2 * delta

			if _active_thermal_zone != null:
				var thermal_mult: float = _active_thermal_zone.glide_bonus if _is_gliding else 0.72
				velocity.y -= _active_thermal_zone.updraft_force * thermal_mult * delta
				velocity.y = maxf(-560.0, velocity.y)
		elif _active_thermal_zone != null:
			velocity.y -= _active_thermal_zone.updraft_force * 0.28 * delta

		velocity.y += gravity * grav_scale * delta
		if _is_gliding and velocity.y > 135.0:
			velocity.y = lerpf(velocity.y, 135.0, clampf(10.0 * delta, 0.0, 1.0))
		if external_wind_force != Vector2.ZERO:
			velocity += external_wind_force * delta
		if is_on_floor():
			if not _update_ground_walk(delta):
				velocity.x = lerpf(velocity.x, 0.0, clampf(14.0 * delta, 0.0, 1.0))
		else:
			_stop_ground_walk()
			velocity.x = lerpf(velocity.x, 0.0, clampf(drag_x * delta, 0.0, 1.0))
			if _active_gravity_zone != null:
				velocity.y = lerpf(velocity.y, 0.0, clampf(drag_x * 0.45 * delta, 0.0, 1.0))
				if velocity.length() > 760.0:
					velocity = velocity.normalized() * 760.0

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
	elif _active_water_zone == null:
		velocity.y = minf(velocity.y, max_fall_speed)
		if not is_on_floor():
			if _is_gliding:
				_air_peak_y = global_position.y
			else:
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
			if drop_px >= big_fall_threshold_px and pre_impact_vy >= 280.0:
				var drop_m: float = drop_px / 60.0
				_splat_timer = 0.95
				_walk_delay_timer = 0.0
				if _vfx != null:
					_vfx.spawn_splat_dust(global_position + Vector2(0.0, 34.0), clampf(drop_m / 8.0, 0.8, 2.2))
				big_fall_landed.emit(drop_m)
			else:
				_walk_delay_timer = ground_walk_land_delay
				if pre_impact_vy > 140.0:
					_body_squash = clampf(1.0 - (pre_impact_vy / 1500.0), 0.78, 0.94)
					_body_squash_vel = 2.4
				if pre_impact_vy > 240.0:
					_play_sfx(_sfx_land, -4.0)
		_air_peak_y = global_position.y
	elif post_constraint_anchored == 0 and _active_water_zone == null:
		if _is_gliding:
			_air_peak_y = global_position.y
		else:
			_air_peak_y = minf(_air_peak_y, global_position.y)
		if _active_gravity_zone == null and velocity.y > 420.0 and (global_position.y - _air_peak_y) > 330.0 and not _fall_scream_played:
			_fall_scream_played = true
			_play_sfx(_sfx_scream_fall, -2.5)

	# Emit fall telemetry every physics frame
	var is_falling_now: bool = post_constraint_anchored == 0 and not _was_on_floor and _active_water_zone == null and not _is_gliding and velocity.y > 40.0
	var current_drop_m: float = maxf(0.0, (global_position.y - _air_peak_y) / 60.0) if (post_constraint_anchored == 0 and not _was_on_floor and _active_water_zone == null and not _is_gliding) else 0.0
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

	# Step squash-and-stretch spring + leg pendulum smoothing
	var phys_dt: float = clampf(delta, 0.0, 0.05)
	var sq_acc: float = (1.0 - _body_squash) * 210.0 - _body_squash_vel * 15.0
	_body_squash_vel += sq_acc * phys_dt
	_body_squash = clampf(_body_squash + _body_squash_vel * phys_dt, 0.72, 1.30)
	if absf(_body_squash - 1.0) < 0.002 and absf(_body_squash_vel) < 0.02:
		_body_squash = 1.0
		_body_squash_vel = 0.0

	var target_leg_sway: float = clampf(-velocity.x * 0.00028 + external_wind_force.x * 0.00014, -0.11, 0.11)
	_leg_sway_smooth = lerpf(_leg_sway_smooth, target_leg_sway, clampf(phys_dt * 10.0, 0.0, 1.0))
	_left["snap_pop"] = maxf(0.0, float(_left["snap_pop"]) - phys_dt * 6.5)
	_right["snap_pop"] = maxf(0.0, float(_right["snap_pop"]) - phys_dt * 6.5)

	_update_scarf_physics(delta)
	_sync_hand_world_positions()
	_update_arm_lines()
	queue_redraw()


func _is_on_start_floor() -> bool:
	return is_on_floor() and global_position.y >= ground_floor_y - 52.0


func _stop_ground_walk() -> void:
	_walking_to_center = false
	_walk_dir = 0.0
	_walk_dust_timer = 0.0


func _update_ground_walk(delta: float) -> bool:
	if not _is_on_start_floor() or _splat_timer > 0.0:
		_stop_ground_walk()
		return false

	if _walk_delay_timer > 0.0:
		_walk_delay_timer = maxf(0.0, _walk_delay_timer - delta)
		if _walk_delay_timer > 0.0:
			return false

	var dx: float = ground_center_x - global_position.x
	var dist: float = absf(dx)

	if not _walking_to_center:
		if dist <= ground_walk_start_dist:
			return false
		_walking_to_center = true
		_walk_dir = signf(dx)

	# Stop cleanly if within stop radius or if momentum carried us past center
	if dist <= ground_walk_stop_dist or (_walk_dir != 0.0 and signf(dx) != _walk_dir):
		_stop_ground_walk()
		global_position.x = ground_center_x
		velocity.x = 0.0
		return true

	var dir: float = signf(dx)
	_walk_dir = dir
	var approach_scale: float = clampf(dist / 42.0, 0.25, 1.0)
	var target_vx: float = dir * ground_walk_speed * approach_scale
	var max_step_vx: float = dist / maxf(delta, 0.001)
	if absf(target_vx) > max_step_vx:
		target_vx = dir * max_step_vx

	velocity.x = lerpf(velocity.x, target_vx, clampf(ground_walk_accel * delta, 0.0, 1.0))
	_walk_cycle += delta * (6.5 + absf(velocity.x) * 0.042)

	_walk_dust_timer -= delta
	if _walk_dust_timer <= 0.0 and absf(velocity.x) > 85.0:
		_walk_dust_timer = 0.22
		if _vfx != null:
			_vfx.spawn_chalk_burst(
				global_position + Vector2(-dir * 8.0, 35.0),
				Color(0.76, 0.82, 0.88, 0.65),
				3
			)

	return true


func _update_hand_input(h: Dictionary, hand_delta: Vector2, grab_pressed: bool, delta: float) -> void:
	var hand_name: StringName = h["hand"]
	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
	h["paddle_glow"] = maxf(0.0, float(h["paddle_glow"]) - delta * 4.5)

	if not bool(h["anchored"]):
		var offset: Vector2 = (h["offset"] as Vector2) + hand_delta
		offset = offset.limit_length(max_arm_reach)
		h["offset"] = offset
		h["world_pos"] = shoulder_pos + offset
		h["tension"] = 0.0
		h["ice_slip"] = 0.0
		h["hot_timer"] = 0.0
		h["sticky_releasing"] = false
		h["sticky_timer"] = 0.0
		if hand_delta.y < 0.0:
			h["wing_peak_y"] = minf(float(h["wing_peak_y"]), offset.y)

		_check_hand_world_interactions(hand_name, h["world_pos"] as Vector2)

		var burn_cd: float = float(h["burn_cooldown"])
		if burn_cd > 0.0:
			h["burn_cooldown"] = maxf(0.0, burn_cd - delta)
			h["burn_vfx_timer"] = float(h["burn_vfx_timer"]) - delta
			if float(h["burn_vfx_timer"]) <= 0.0:
				h["burn_vfx_timer"] = 0.14
				if _vfx != null:
					_vfx.spawn_smoke_puffs(h["world_pos"] as Vector2, 2)
			_clear_hover(h)
			return

		var best_hold: ClimbHold = _find_best_hold(h["world_pos"] as Vector2, hand_name)
		_set_hovered_hold(h, best_hold)

		if grab_pressed:
			if best_hold != null:
				_anchor_hand(h, best_hold)
			else:
				var best_rope: SwingRope = _find_best_rope(h["world_pos"] as Vector2)
				if best_rope != null:
					_anchor_hand_to_rope(h, best_rope)
	else:
		if h["anchored_rope"] != null:
			var rope := h["anchored_rope"] as SwingRope
			if rope == null or not is_instance_valid(rope):
				_release_hand(h, false, "invalid")
				return
			h["ice_slip"] = 0.0
			h["hot_timer"] = 0.0
			h["sticky_releasing"] = false
			h["sticky_timer"] = 0.0
			h["world_pos"] = rope.get_tip_world_pos()
			if not grab_pressed:
				_release_hand(h, true, "manual")
			return

		var hold := h["anchored_hold"] as ClimbHold
		if hold == null or not is_instance_valid(hold):
			_release_hand(h, false, "invalid")
			return
		if not hold.can_be_grabbed():
			var broken_pos: Vector2 = hold.global_position
			var broken_col: Color = hold.base_color
			if hold.hold_type == ClimbHold.HoldType.PHASE:
				_release_hand(h, false, "phase")
				_play_sfx(_sfx_phase_tick, -3.0)
				if _vfx != null:
					_vfx.spawn_sparks(broken_pos, broken_col, 10)
				hold_slipped.emit(hand_name, "phase")
			else:
				_release_hand(h, false, "crumble")
				_play_sfx(_sfx_crumble, -2.0)
				if _vfx != null:
					_vfx.spawn_rock_debris(broken_pos, broken_col)
				hold_slipped.emit(hand_name, "crumble")
			return

		if hold.hold_type == ClimbHold.HoldType.HOT:
			h["ice_slip"] = 0.0
			var ht: float = float(h["hot_timer"]) + delta
			h["hot_timer"] = ht
			if ht >= hold.hot_burn_duration:
				var burn_pos: Vector2 = hold.global_position
				_release_hand(h, false, "burn")
				h["burn_cooldown"] = hold.hot_cooldown_sec
				_play_sfx(_sfx_sizzle, -2.0)
				if _vfx != null:
					_vfx.spawn_smoke_puffs(burn_pos, 8)
					_vfx.spawn_sparks(burn_pos, Color("fb923c"), 10)
				hand_burned.emit(hand_name)
				hold_slipped.emit(hand_name, "burn")
				return
			h["world_pos"] = hold.global_position
		elif hold.hold_type == ClimbHold.HoldType.ICE:
			h["hot_timer"] = 0.0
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
			h["hot_timer"] = 0.0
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
			h["hot_timer"] = 0.0
			h["sticky_releasing"] = false
			h["sticky_timer"] = 0.0
			h["world_pos"] = hold.global_position

		if not grab_pressed:
			_release_hand(h, true, "manual")


func _check_hand_world_interactions(hand_name: StringName, hand_world_pos: Vector2) -> void:
	for bird in _birds:
		if not is_instance_valid(bird):
			continue
		bird.try_swat(hand_world_pos)

	for bell in _bells:
		if not is_instance_valid(bell):
			continue
		bell.try_ring(hand_world_pos, hand_name)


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
	h["anchored_rope"] = null
	h["world_pos"] = hold.global_position
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["hot_timer"] = 0.0
	h["just_anchored"] = true
	h["snap_pop"] = 1.0
	h["sticky_releasing"] = false
	h["sticky_timer"] = 0.0
	if not is_on_floor() and velocity.y > 120.0:
		_body_squash = 1.12
		_body_squash_vel = -0.9
	_fall_scream_played = false
	hold.set_grabbed(hand_name, true)
	if hold.hold_type == ClimbHold.HoldType.SLINGSHOT:
		_slingshot_active = true
		_slingshot_hold = hold

	if is_clutch_save:
		_clutch_timer = 0.9
		if _vfx != null:
			_vfx.spawn_chalk_burst(hold.global_position, Color(0.98, 0.99, 1.0), 18)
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


func _anchor_hand_to_rope(h: Dictionary, rope: SwingRope) -> void:
	var hand_name: StringName = h["hand"]
	_clear_hover(h)
	h["anchored"] = true
	h["anchored_hold"] = null
	h["anchored_rope"] = rope
	h["world_pos"] = rope.get_tip_world_pos()
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["hot_timer"] = 0.0
	h["just_anchored"] = true
	h["snap_pop"] = 1.0
	h["sticky_releasing"] = false
	h["sticky_timer"] = 0.0
	if not is_on_floor() and velocity.y > 120.0:
		_body_squash = 1.12
		_body_squash_vel = -0.9
	_fall_scream_played = false
	rope.set_grabbed(hand_name, true)
	_play_sfx(_sfx_grab, -3.0)
	if _vfx != null:
		_vfx.spawn_chalk_burst(rope.get_tip_world_pos(), Color("bef264"), 9)
	hand_anchor_changed.emit(hand_name, true)
	if not _has_started_climbing:
		_has_started_climbing = true
		first_climb_action.emit()


func _release_hand(h: Dictionary, play_sound: bool, reason: String = "manual") -> void:
	var hand_name: StringName = h["hand"]
	if not bool(h["anchored"]):
		return

	var rope := h["anchored_rope"] as SwingRope
	if rope != null and is_instance_valid(rope):
		rope.set_grabbed(hand_name, false)
		var tip_vel: Vector2 = rope.current_velocity
		if tip_vel.length() > 35.0:
			_last_released_hold_vel = tip_vel * 1.25 + Vector2(0.0, -135.0)
		var r_shoulder: Vector2 = get_shoulder_world_position(hand_name)
		var tip_world: Vector2 = rope.get_tip_world_pos()
		h["offset"] = (tip_world - r_shoulder).limit_length(max_arm_reach)
		h["anchored"] = false
		h["anchored_hold"] = null
		h["anchored_rope"] = null
		h["tension"] = 0.0
		h["ice_slip"] = 0.0
		h["hot_timer"] = 0.0
		h["sticky_releasing"] = false
		h["sticky_timer"] = 0.0
		if play_sound:
			_play_sfx(_sfx_release, -5.0)
		hand_anchor_changed.emit(hand_name, false)
		return

	var hold := h["anchored_hold"] as ClimbHold
	if hold != null and is_instance_valid(hold):
		hold.set_grabbed(hand_name, false)
		if (
			hold.hold_type == ClimbHold.HoldType.MOVING
			or hold.hold_type == ClimbHold.HoldType.ORBIT
			or hold.hold_type == ClimbHold.HoldType.COUNTERWEIGHT
		):
			_last_released_hold_vel = hold.current_velocity

	var shoulder_pos: Vector2 = get_shoulder_world_position(hand_name)
	var hand_world: Vector2 = h["world_pos"] as Vector2
	h["offset"] = (hand_world - shoulder_pos).limit_length(max_arm_reach)
	h["anchored"] = false
	h["anchored_hold"] = null
	h["anchored_rope"] = null
	h["tension"] = 0.0
	h["ice_slip"] = 0.0
	h["hot_timer"] = 0.0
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


func _find_best_hold(hand_world: Vector2, hand_name: StringName = &"left") -> ClimbHold:
	var best: ClimbHold = null
	var best_dist_sq: float = INF
	for hold in _holds:
		if not is_instance_valid(hold) or not hold.can_be_grabbed_by(hand_name):
			continue
		var reach: float = hand_grab_radius + hold.hold_radius
		var dist_sq: float = hand_world.distance_squared_to(hold.global_position)
		if dist_sq <= reach * reach and dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = hold
	return best


func _find_best_rope(hand_world: Vector2) -> SwingRope:
	var best: SwingRope = null
	var best_dist_sq: float = INF
	for rope in _ropes:
		if not is_instance_valid(rope):
			continue
		var reach: float = hand_grab_radius + rope.grab_radius
		var tip: Vector2 = rope.get_tip_world_pos()
		var dist_sq: float = hand_world.distance_squared_to(tip)
		if dist_sq <= reach * reach and dist_sq < best_dist_sq:
			best_dist_sq = dist_sq
			best = rope
	return best


func _sync_hand_world_positions() -> void:
	for h in [_left, _right]:
		var hand_name: StringName = h["hand"]
		if bool(h["anchored"]) and h["anchored_rope"] != null and is_instance_valid(h["anchored_rope"]):
			h["world_pos"] = (h["anchored_rope"] as SwingRope).get_tip_world_pos()
		elif bool(h["anchored"]) and h["anchored_hold"] != null and is_instance_valid(h["anchored_hold"]):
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
	if hand_name == &"left":
		_left_elbow_local = elbow_local
	else:
		_right_elbow_local = elbow_local
	var use_muscle_art: bool = _has_custom_muscle_arms()
	line.visible = not use_muscle_art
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

	# Subtle chalk reach boundary arcs when free-moving a hand
	if not bool(_left["anchored"]):
		var ls := to_local(get_shoulder_world_position(&"left"))
		_draw_dashed_arc(ls, max_arm_reach, Color(LEFT_HAND_COLOR, 0.14), 1.5, 28)
	if not bool(_right["anchored"]):
		var rs := to_local(get_shoulder_world_position(&"right"))
		_draw_dashed_arc(rs, max_arm_reach, Color(RIGHT_HAND_COLOR, 0.14), 1.5, 28)

	var has_custom_body: bool = _body_sprite != null and _body_sprite.texture != null
	if has_custom_body:
		_sync_custom_body_transform(tilt)
		_draw_custom_body_overlays(tilt)
	else:
		_draw_procedural_climber(tilt)

	# Massive modular muscular IK arms (drawn over the narrow body, beneath hand fists)
	if _has_custom_muscle_arms():
		_draw_muscle_arm(_left, _left_elbow_local, true)
		_draw_muscle_arm(_right, _right_elbow_local, false)

	# Stretched elastic slingshot bands & launch direction indicator
	if _slingshot_active and _slingshot_hold != null and is_instance_valid(_slingshot_hold) and _slingshot_charge.length() > 8.0:
		var hold_local: Vector2 = to_local(_slingshot_hold.global_position)
		for h in [_left, _right]:
			if bool(h["anchored"]) and h["anchored_hold"] == _slingshot_hold:
				var hp: Vector2 = to_local(h["world_pos"] as Vector2)
				draw_line(hold_local, hp, Color("ec4899"), 4.2, true)
		var preview_dir: Vector2 = _slingshot_charge.normalized()
		if preview_dir.y > -0.25:
			preview_dir = (preview_dir + Vector2(0.0, -0.40)).normalized()
		var arrow_len: float = clampf(_slingshot_charge.length() * 0.75, 22.0, 95.0)
		draw_line(Vector2.ZERO, preview_dir * arrow_len, Color("fef08a"), 2.8, true)
		draw_circle(preview_dir * arrow_len, 4.5, Color("fde047"))

	# Wing stamina gauge arc around climber while wings are active
	if _has_wings and _active_water_zone == null:
		var ratio: float = get_wing_stamina_ratio()
		var stam_col: Color = Color("fef08a") if ratio > 0.32 else Color("f87171")
		draw_arc(Vector2(0.0, 6.0), 44.0, PI * 0.22, PI * 0.78, 22, Color(0.08, 0.12, 0.20, 0.55), 5.0, true)
		if ratio > 0.01:
			var span: float = PI * 0.56 * ratio
			draw_arc(Vector2(0.0, 6.0), 44.0, PI * 0.78 - span, PI * 0.78, 22, stam_col, 3.2, true)

	# Stretched golden honey strands when tugging off a STICKY hold
	_draw_sticky_strands(_left)
	_draw_sticky_strands(_right)

	# Hands (drawn on top of arm lines)
	_draw_hand(_left, LEFT_HAND_COLOR)
	_draw_hand(_right, RIGHT_HAND_COLOR)


func _draw_procedural_climber(tilt: float) -> void:
	var face_state: FaceState = _get_face_state()

	# Feathered wings (drawn behind torso/scarf when active outside water)
	if _has_wings and _active_water_zone == null:
		_draw_climber_wings()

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

	# Legs (dangling normally, walking back to center on ground, flailing rapidly in PANIC!)
	var is_walking_anim: bool = _walking_to_center and absf(velocity.x) > 15.0 and face_state != FaceState.PANIC and not use_splat_xform
	var walk_bob: float = -absf(sin(_walk_cycle)) * 2.5 if is_walking_anim else 0.0
	var left_hip := Vector2(-9.0, 14.0 + walk_bob)
	var right_hip := Vector2(9.0, 14.0 + walk_bob)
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
	elif is_walking_anim:
		var walk_facing: float = _walk_dir if _walk_dir != 0.0 else signf(velocity.x)
		var stride_a: float = sin(_walk_cycle)
		var stride_b: float = sin(_walk_cycle + PI)
		var lift_a: float = maxf(0.0, cos(_walk_cycle))
		var lift_b: float = maxf(0.0, cos(_walk_cycle + PI))
		var left_foot := Vector2(-6.0 + walk_facing * stride_a * 13.0, 36.0 - lift_a * 7.5)
		var right_foot := Vector2(6.0 + walk_facing * stride_b * 13.0, 36.0 - lift_b * 7.5)
		var left_knee := (left_hip + left_foot) * 0.5 + Vector2(walk_facing * 4.5, -lift_a * 2.5)
		var right_knee := (right_hip + right_foot) * 0.5 + Vector2(walk_facing * 4.5, -lift_b * 2.5)
		draw_line(left_hip, left_knee, Color("293548"), 9.0, true)
		draw_line(left_knee, left_foot, Color("293548"), 8.0, true)
		draw_line(right_hip, right_knee, Color("293548"), 9.0, true)
		draw_line(right_knee, right_foot, Color("293548"), 8.0, true)
		draw_circle(left_foot, 5.0, Color("18202c"))
		draw_circle(right_foot, 5.0, Color("18202c"))
	else:
		var lag_x: float = clampf(-velocity.x * 0.035, -16.0, 16.0)
		var swim_kick: float = sin(_anim_time * 12.0) * 8.0 if _active_water_zone != null else 0.0
		var left_foot := Vector2(-12.0 + lag_x, 36.0 + swim_kick)
		var right_foot := Vector2(12.0 + lag_x, 36.0 - swim_kick)
		draw_line(left_hip, left_foot, Color("293548"), 9.0, true)
		draw_line(right_hip, right_foot, Color("293548"), 9.0, true)
		if _active_water_zone != null:
			draw_line(left_foot, left_foot + Vector2(-7.0, 6.0), Color("06b6d4"), 6.0, true)
			draw_line(right_foot, right_foot + Vector2(7.0, 6.0), Color("06b6d4"), 6.0, true)
		else:
			draw_circle(left_foot, 5.0, Color("18202c"))
			draw_circle(right_foot, 5.0, Color("18202c"))

	# Torso & climbing harness
	var torso_rect := Rect2(Vector2(-15.0, -18.0 + walk_bob), Vector2(30.0, 34.0))
	draw_rect(torso_rect, Color("3b82f6"), true)
	draw_rect(torso_rect, Color("1e3a8a"), false, 2.0)
	draw_rect(Rect2(Vector2(-15.0, 7.0 + walk_bob), Vector2(30.0, 7.0)), Color("1f2937"), true)
	# Scarf wrap around neck
	draw_rect(Rect2(Vector2(-12.0, -20.0 + walk_bob), Vector2(24.0, 6.0)), Color("dc2626"), true)
	draw_circle(Vector2(-7.0, -17.0 + walk_bob), 4.0, Color("b91c1c"))

	# Head base
	var head_center := Vector2(tilt * 14.0, -31.0 + walk_bob)
	draw_circle(head_center, 14.0, Color("f4cba8"))
	draw_arc(head_center, 14.0, 0.0, TAU, 24, Color("c29570"), 1.2, true)

	# Expressive facial features
	_draw_face_expression(head_center, face_state)

	# Translucent cyan diving goggles while underwater
	if _active_water_zone != null:
		var goggle_l := head_center + Vector2(-5.2, -1.5)
		var goggle_r := head_center + Vector2(5.2, -1.5)
		draw_circle(goggle_l, 4.4, Color(0.18, 0.88, 0.96, 0.34))
		draw_circle(goggle_r, 4.4, Color(0.18, 0.88, 0.96, 0.34))
		draw_arc(goggle_l, 4.4, 0.0, TAU, 14, Color("0e7490"), 1.6, true)
		draw_arc(goggle_r, 4.4, 0.0, TAU, 14, Color("0e7490"), 1.6, true)
		draw_line(goggle_l + Vector2(4.0, 0.0), goggle_r - Vector2(4.0, 0.0), Color("0e7490"), 1.8, true)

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


func _draw_climber_wings() -> void:
	for wing_spec in [[-1.0, _left, _wing_flap_visual_l], [1.0, _right, _wing_flap_visual_r]]:
		var side: float = float(wing_spec[0])
		var hd: Dictionary = wing_spec[1] as Dictionary
		var flap_vis: float = float(wing_spec[2])
		var root := Vector2(side * 12.0, -14.0)
		var hand_local: Vector2 = to_local(hd["world_pos"] as Vector2)
		var base_dir: Vector2 = (hand_local - root).normalized() if hand_local.distance_to(root) > 8.0 else Vector2(side, -0.4).normalized()
		var span: float = 86.0 if _is_gliding else 72.0
		var lift_y: float = -18.0 if _is_gliding else (flap_vis * 28.0 - 10.0)
		var tip: Vector2 = root + base_dir * span + Vector2(side * 8.0, lift_y)
		var mid: Vector2 = root.lerp(tip, 0.55) + Vector2(0.0, -14.0 + flap_vis * 18.0)
		var inner: Vector2 = root + Vector2(side * 14.0, 16.0)
		var wing_poly := PackedVector2Array([
			root,
			mid,
			tip,
			tip + Vector2(-side * 16.0, 20.0),
			mid + Vector2(-side * 8.0, 24.0),
			inner,
		])
		draw_colored_polygon(wing_poly, Color("fef3c7"))
		var rim := PackedVector2Array(wing_poly)
		rim.append(wing_poly[0])
		draw_polyline(rim, Color("f59e0b"), 2.0, true)
		for feather_i in range(3):
			var f_start: Vector2 = mid.lerp(tip, float(feather_i) / 2.5)
			var f_end: Vector2 = f_start + Vector2(-side * 10.0, 18.0)
			draw_line(f_start, f_end, Color("fde68a"), 2.2, true)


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

		"diver":
			# Vintage brass-rimmed glass diving helmet
			draw_arc(head_center, 17.0, 0.0, TAU, 24, Color("b45309"), 4.2, true)
			draw_circle(head_center, 14.5, Color(0.28, 0.82, 0.95, 0.22))
			draw_circle(head_center + Vector2(-5.5, -5.5), 3.0, Color(1.0, 1.0, 1.0, 0.55))
			draw_rect(Rect2(head_center + Vector2(-5.0, -21.0), Vector2(10.0, 5.0)), Color("d97706"), true)

		"icarus":
			# Golden olive laurel wreath + tiny temple wings
			draw_arc(head_center + Vector2(0.0, -5.0), 15.0, PI * 1.08, PI * 1.92, 16, Color("facc15"), 3.2, true)
			for side in [-1.0, 1.0]:
				var w_root := head_center + Vector2(side * 13.5, -7.0)
				draw_colored_polygon(PackedVector2Array([
					w_root,
					w_root + Vector2(side * 12.0, -9.0),
					w_root + Vector2(side * 9.0, 2.0),
				]), Color("fef3c7"))

		"astro":
			# White space dome + gold reflective visor
			draw_arc(head_center, 16.5, 0.0, TAU, 24, Color("f8fafc"), 4.0, true)
			draw_rect(Rect2(head_center + Vector2(-11.0, -8.0), Vector2(22.0, 12.0)), Color(0.98, 0.72, 0.14, 0.45), true)
			draw_rect(Rect2(head_center + Vector2(-11.0, -8.0), Vector2(22.0, 12.0)), Color("f59e0b"), false, 1.5)
			draw_line(head_center + Vector2(11.0, -13.0), head_center + Vector2(14.0, -24.0), Color("cbd5e1"), 2.0, true)
			draw_circle(head_center + Vector2(14.0, -24.0), 2.4, Color("38bdf8"))

		"apex_halo":
			# Radiant golden double halo + sparkles floating above head
			var hover_y: float = sin(_anim_time * 4.0) * 2.0
			var halo_pos := head_center + Vector2(0.0, -20.0 + hover_y)
			draw_set_transform(halo_pos, 0.0, Vector2(1.0, 0.36))
			draw_arc(Vector2.ZERO, 16.0, 0.0, TAU, 24, Color("facc15"), 4.2, true)
			draw_arc(Vector2.ZERO, 11.5, 0.0, TAU, 20, Color("fef9c3"), 2.0, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
			_draw_four_point_star(halo_pos + Vector2(-18.0, -2.0), 4.2, Color("fef08a"))
			_draw_four_point_star(halo_pos + Vector2(18.0, -2.0), 4.2, Color("fef08a"))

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
	var hand_name: StringName = h["hand"]
	var hand_color: Color = color.lerp(TENSION_WARN_COLOR, clampf(tension * 1.15, 0.0, 1.0))
	var hand_tex: Texture2D = _get_custom_hand_texture(hand_name, anchored)

	if hand_tex != null:
		var elbow_pt: Vector2 = _left_elbow_local if hand_name == &"left" else _right_elbow_local
		var forearm_vec: Vector2 = p - elbow_pt
		var rot: float = forearm_vec.angle() + PI * 0.5 if forearm_vec.length_squared() > 4.0 else 0.0
		var hover_bonus: float = 1.09 if (not anchored and h["hovered_hold"] != null) else 1.0
		var snap_pop: float = float(h.get("snap_pop", 0.0))
		var snap_mult: float = 1.0 + sin(snap_pop * PI) * 0.22 if snap_pop > 0.01 else 1.0
		var base_size: float = (56.0 * snap_mult) if anchored else (62.0 * hover_bonus)
		var tex_sz: Vector2 = hand_tex.get_size()
		var aspect: float = tex_sz.x / maxf(1.0, tex_sz.y)
		var draw_size := Vector2(base_size * aspect, base_size)
		var wrist_cx: float = 0.52 if hand_name == &"left" else 0.47
		var grab_cy: float = 0.40 if anchored else 0.44
		var tint: Color = Color.WHITE.lerp(Color("fca5a5"), clampf(tension * 0.85, 0.0, 0.65))
		var burn_cd: float = float(h["burn_cooldown"])
		if not anchored and burn_cd > 0.0:
			tint = Color("fdba74")
			draw_circle(p, 25.0, Color(0.98, 0.34, 0.10, 0.32))
			draw_arc(p, 26.0, 0.0, TAU, 22, Color("fb923c"), 2.4, true)

		var p_glow: float = float(h["paddle_glow"])
		if not anchored and p_glow > 0.05:
			draw_arc(p, 24.0 + (1.0 - p_glow) * 16.0, 0.0, TAU, 20, Color(0.45, 0.94, 1.0, p_glow * 0.78), 2.5, true)

		# Contact drop shadow under the comic fist/hand
		var shadow_off := Vector2(3.0, 5.0) if anchored else Vector2(5.0, 7.5)
		var shadow_alpha: float = 0.20 if anchored else 0.14
		draw_set_transform(p + shadow_off, rot, Vector2.ONE)
		draw_texture_rect(
			hand_tex,
			Rect2(Vector2(-draw_size.x * wrist_cx, -draw_size.y * grab_cy), draw_size),
			false,
			Color(0.05, 0.03, 0.02, shadow_alpha)
		)

		draw_set_transform(p, rot, Vector2.ONE)
		draw_texture_rect(
			hand_tex,
			Rect2(Vector2(-draw_size.x * wrist_cx, -draw_size.y * grab_cy), draw_size),
			false,
			tint
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	elif anchored:
		draw_circle(p, 13.5, hand_color)
		draw_arc(p, 15.5, 0.0, TAU, 22, Color.WHITE, 2.5, true)
		draw_circle(p, 5.0, Color(1.0, 1.0, 1.0, 0.85))
	else:
		var burn_cd: float = float(h["burn_cooldown"])
		if burn_cd > 0.0:
			draw_circle(p, 13.0, Color(0.98, 0.34, 0.10, 0.45))
			draw_arc(p, 14.5, 0.0, TAU, 20, Color("fb923c"), 3.0, true)
			draw_circle(p, 4.5, Color("fef08a"))
		else:
			var hover_bonus: float = 2.5 if h["hovered_hold"] != null else 0.0
			draw_circle(p, 10.5 + hover_bonus, Color(hand_color, 0.30))
			draw_arc(p, 11.5 + hover_bonus, 0.0, TAU, 22, hand_color, 3.0, true)
			draw_circle(p, 3.5, hand_color)
		var p_glow: float = float(h["paddle_glow"])
		if p_glow > 0.05:
			draw_arc(p, 16.0 + (1.0 - p_glow) * 14.0, 0.0, TAU, 20, Color(0.45, 0.94, 1.0, p_glow * 0.78), 2.5, true)

	# Co-op mini pill label above hand
	if _coop_labels_enabled:
		var label_txt: String = _left_coop_label if hand_name == &"left" else _right_coop_label
		if not label_txt.is_empty():
			var font: Font = ThemeDB.fallback_font
			if font != null:
				var font_size: int = 11
				var text_size: Vector2 = font.get_string_size(label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
				var pad_x: float = 6.0
				var pill_w: float = text_size.x + pad_x * 2.0
				var pill_h: float = 16.0
				var pill_center := p + Vector2(0.0, -32.0 if hand_tex != null else -26.0)
				var pill_rect := Rect2(pill_center - Vector2(pill_w * 0.5, pill_h * 0.5), Vector2(pill_w, pill_h))
				draw_rect(pill_rect, Color(0.06, 0.09, 0.15, 0.86), true)
				draw_rect(pill_rect, color, false, 1.5)
				var text_pos := Vector2(
					pill_center.x - text_size.x * 0.5,
					pill_center.y + font.get_ascent(font_size) * 0.36
				)
				draw_string(font, text_pos, label_txt, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, Color.WHITE)


func _load_custom_art_assets() -> void:
	_tex_arm_bicep = _load_texture_safe(TEX_ARM_BICEP_PATH)
	_tex_arm_forearm = _load_texture_safe(TEX_ARM_FOREARM_PATH)
	_tex_hand_left_fist = _load_texture_safe(TEX_HAND_LEFT_FIST_PATH)
	_tex_hand_left_open = _load_texture_safe(TEX_HAND_LEFT_OPEN_PATH)
	_tex_hand_right_fist = _load_texture_safe(TEX_HAND_RIGHT_FIST_PATH)
	_tex_hand_right_open = _load_texture_safe(TEX_HAND_RIGHT_OPEN_PATH)

	_face_textures.clear()
	for st in FACE_TEX_PATHS.keys():
		var ftex: Texture2D = _load_texture_safe(str(FACE_TEX_PATHS[st]))
		if ftex != null:
			_face_textures[st] = ftex

	_hat_textures.clear()
	for hid in HAT_TEX_PATHS.keys():
		var htex: Texture2D = _load_texture_safe(str(HAT_TEX_PATHS[hid]))
		if htex != null:
			_hat_textures[hid] = htex

	if _body_sprite != null and _body_sprite.texture != null:
		var bsz: Vector2 = _body_sprite.texture.get_size()
		if bsz.y > 0.0:
			var target_h: float = 98.0
			var sc: float = target_h / bsz.y
			_body_base_scale = Vector2(sc, sc)
			_body_base_pos = Vector2(0.0, 36.0 - target_h * 0.5)
			_body_sprite.scale = _body_base_scale
			_body_sprite.position = _body_base_pos
		_ensure_body_anim_shader()
		_ensure_body_shadow_sprite()


func _ensure_body_shadow_sprite() -> void:
	if _body_sprite == null:
		return
	var parent_node: Node = _body_sprite.get_parent()
	if parent_node == null:
		return
	if _body_shadow_sprite == null or not is_instance_valid(_body_shadow_sprite):
		_body_shadow_sprite = Sprite2D.new()
		_body_shadow_sprite.name = "BodyShadowSprite"
		_body_shadow_sprite.z_index = -1
		_body_shadow_sprite.modulate = Color(0.05, 0.03, 0.02, 0.18)
		parent_node.add_child(_body_shadow_sprite)
		parent_node.move_child(_body_shadow_sprite, 0)
	_body_shadow_sprite.texture = _body_sprite.texture
	_body_shadow_sprite.material = _body_anim_mat


func _ensure_body_anim_shader() -> void:
	if _body_sprite == null:
		return
	if _body_anim_mat == null:
		var shader := Shader.new()
		shader.code = """
shader_type canvas_item;

uniform float time_sec = 0.0;
uniform float leg_sway = 0.0;
uniform float panic_amount = 0.0;
uniform float walk_phase = 0.0;
uniform float walk_amp = 0.0;
uniform float swim_amount = 0.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec2 uv = UV;

	// Subtle alive chest breathing in the torso band (0.34 .. 0.58)
	float chest_mask = smoothstep(0.32, 0.44, uv.y) * (1.0 - smoothstep(0.50, 0.62, uv.y));
	float breath = sin(time_sec * 3.1) * 0.014 * chest_mask;
	uv.x = 0.5 + (uv.x - 0.5) * (1.0 - breath);

	// Dynamic lower-body / legs animation below waist (0.62 .. 1.0)
	float leg_mask = smoothstep(0.60, 0.72, uv.y);
	if (leg_mask > 0.001) {
		float leg_depth = clamp((uv.y - 0.60) / 0.40, 0.0, 1.0);
		float side = uv.x < 0.5 ? -1.0 : 1.0;

		// Smooth pendulum lag from horizontal velocity + wind
		float sway_x = leg_sway * leg_depth * leg_depth;

		// Ground walk stride alternating left/right legs
		float walk_x = sin(walk_phase + (side > 0.0 ? 3.14159 : 0.0)) * 0.085 * walk_amp * leg_depth;
		float walk_y = max(0.0, cos(walk_phase + (side > 0.0 ? 3.14159 : 0.0))) * 0.045 * walk_amp * leg_depth;

		// Comedic rapid flailing kick during PANIC falling or underwater swimming
		float kick_rate = panic_amount > 0.1 ? 26.0 : 12.0;
		float kick_amp = max(panic_amount * 0.14, swim_amount * 0.09);
		float kick_wave = sin(time_sec * kick_rate + (side > 0.0 ? 3.14159 : 0.0));
		float kick_x = kick_wave * kick_amp * leg_depth;
		float kick_y = abs(kick_wave) * kick_amp * 0.42 * leg_depth;

		uv.x -= (sway_x + walk_x + kick_x) * leg_mask;
		uv.y += (walk_y + kick_y) * leg_mask;
	}

	if (uv.x < 0.0 || uv.x > 1.0 || uv.y < 0.0 || uv.y > 1.0) {
		COLOR = vec4(0.0);
	} else {
		COLOR = texture(TEXTURE, uv) * v_modulate;
	}
}
"""
		_body_anim_mat = ShaderMaterial.new()
		_body_anim_mat.shader = shader
	_body_sprite.material = _body_anim_mat


func _load_texture_safe(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is Texture2D:
			return loaded as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _has_custom_muscle_arms() -> bool:
	return _tex_arm_bicep != null and _tex_arm_forearm != null


func _get_custom_hand_texture(hand_name: StringName, anchored: bool) -> Texture2D:
	if hand_name == &"left":
		return _tex_hand_left_fist if anchored else _tex_hand_left_open
	return _tex_hand_right_fist if anchored else _tex_hand_right_open


func _sync_custom_body_transform(tilt: float) -> void:
	if _body_sprite == null:
		return
	var face_state: FaceState = _get_face_state()
	var use_splat: bool = _splat_timer > 0.0
	var is_walking_anim: bool = _walking_to_center and absf(velocity.x) > 15.0 and face_state != FaceState.PANIC and not use_splat
	var walk_bob: float = -absf(sin(_walk_cycle)) * 2.8 if is_walking_anim else 0.0
	var sx: float = 1.0 / sqrt(maxf(0.5, _body_squash))
	var sy: float = _body_squash
	if use_splat:
		var decay: float = clampf(_splat_timer / 0.95, 0.0, 1.0)
		var wobble: float = decay * (0.76 + 0.24 * cos((1.0 - decay) * PI * 4.0))
		sx = 1.0 + 0.45 * wobble
		sy = 1.0 - 0.38 * wobble

	_body_sprite.scale = Vector2(_body_base_scale.x * sx, _body_base_scale.y * sy)
	var feet_anchor_y: float = 36.0
	var scaled_offset_y: float = (_body_base_pos.y - feet_anchor_y) * sy
	_body_sprite.position = Vector2(0.0, feet_anchor_y + scaled_offset_y + walk_bob)
	_body_sprite.rotation = 0.0 if use_splat else tilt * 0.55

	if _body_shadow_sprite != null and is_instance_valid(_body_shadow_sprite):
		_body_shadow_sprite.visible = _body_sprite.visible and _body_sprite.texture != null
		_body_shadow_sprite.texture = _body_sprite.texture
		_body_shadow_sprite.scale = _body_sprite.scale
		_body_shadow_sprite.rotation = _body_sprite.rotation
		_body_shadow_sprite.position = _body_sprite.position + Vector2(3.5, 5.5)

	if _body_anim_mat != null:
		_body_anim_mat.set_shader_parameter("time_sec", _anim_time)
		_body_anim_mat.set_shader_parameter("leg_sway", 0.0 if use_splat else _leg_sway_smooth)
		_body_anim_mat.set_shader_parameter("panic_amount", 1.0 if face_state == FaceState.PANIC else 0.0)
		_body_anim_mat.set_shader_parameter("walk_phase", _walk_cycle)
		_body_anim_mat.set_shader_parameter("walk_amp", 1.0 if is_walking_anim else 0.0)
		_body_anim_mat.set_shader_parameter("swim_amount", 1.0 if _active_water_zone != null else 0.0)


func _draw_custom_body_overlays(tilt: float) -> void:
	var face_state: FaceState = _get_face_state()
	var use_splat: bool = _splat_timer > 0.0
	var is_walking_anim: bool = _walking_to_center and absf(velocity.x) > 15.0 and face_state != FaceState.PANIC and not use_splat
	var walk_bob: float = -absf(sin(_walk_cycle)) * 2.8 if is_walking_anim else 0.0

	var sx: float = 1.0 / sqrt(maxf(0.5, _body_squash))
	var sy: float = _body_squash
	if use_splat:
		var decay: float = clampf(_splat_timer / 0.95, 0.0, 1.0)
		var wobble: float = decay * (0.76 + 0.24 * cos((1.0 - decay) * PI * 4.0))
		sx = 1.0 + 0.45 * wobble
		sy = 1.0 - 0.38 * wobble

	# Feathered wings (drawn behind arms when active outside water)
	if _has_wings and _active_water_zone == null:
		_draw_climber_wings()

	# Calibrated head center for climber_body.png (98px tall, feet at +36 -> top at -62, face center ~ -47.5)
	var head_local := Vector2(tilt * 10.0, 36.0 + (-45.0 - 36.0) * sy + walk_bob)
	var face_local := Vector2(tilt * 10.0, 36.0 + (-47.5 - 36.0) * sy + walk_bob)

	# Swap expressive cartoon head on STRAIN / PANIC / SPLAT / CLUTCH
	if face_state != FaceState.CALM and _face_textures.has(face_state):
		var ftex := _face_textures[face_state] as Texture2D
		var fsz: Vector2 = ftex.get_size()
		var fh: float = 32.0 * sy
		var fw: float = fh * (fsz.x / maxf(1.0, fsz.y)) * sx
		var face_rot: float = 0.0 if use_splat else tilt * 0.55
		draw_set_transform(face_local, face_rot, Vector2.ONE)
		draw_texture_rect(ftex, Rect2(-Vector2(fw, fh) * 0.5, Vector2(fw, fh)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# Diving goggles while underwater
	if _active_water_zone != null:
		var goggle_l := head_local + Vector2(-4.5, -1.5)
		var goggle_r := head_local + Vector2(4.5, -1.5)
		draw_circle(goggle_l, 4.0, Color(0.18, 0.88, 0.96, 0.38))
		draw_circle(goggle_r, 4.0, Color(0.18, 0.88, 0.96, 0.38))
		draw_arc(goggle_l, 4.0, 0.0, TAU, 14, Color("0e7490"), 1.6, true)
		draw_arc(goggle_r, 4.0, 0.0, TAU, 14, Color("0e7490"), 1.6, true)
		draw_line(goggle_l + Vector2(3.6, 0.0), goggle_r - Vector2(3.6, 0.0), Color("0e7490"), 1.8, true)

	# Modular hat sprite seated cleanly on the hatless climber head (including default hard hat)
	var hat_key: String = _hat_id if _hat_textures.has(_hat_id) else "default"
	if _hat_textures.has(hat_key):
		var htex := _hat_textures[hat_key] as Texture2D
		var hsz: Vector2 = htex.get_size()
		var hat_w: float = 24.5
		var hat_off := Vector2(-1.2, -7.8)
		match hat_key:
			"default":
				hat_w = 24.5
				hat_off = Vector2(-1.2, -7.8)
			"headband":
				hat_w = 24.2
				hat_off = Vector2(-2.3, -4.4)
			"clown":
				hat_w = 31.5
				hat_off = Vector2(0.5, -7.8)
			"viking":
				hat_w = 29.8
				hat_off = Vector2(0.0, -8.5)
			"crown":
				hat_w = 22.0
				hat_off = Vector2(0.0, -10.8)
			"diver":
				hat_w = 29.8
				hat_off = Vector2(0.0, 0.4)
			"icarus":
				hat_w = 30.4
				hat_off = Vector2(0.0, -9.8)
			"astro":
				hat_w = 31.4
				hat_off = Vector2(0.0, -2.2)
			"apex_halo":
				hat_w = 24.0
				hat_off = Vector2(0.0, -14.2 + sin(_anim_time * 4.0) * 1.8)
		var hat_h: float = hat_w * (hsz.y / maxf(1.0, hsz.x))
		var hat_rot: float = 0.0 if use_splat else tilt * 0.55
		draw_set_transform(face_local + Vector2(hat_off.x * sx, hat_off.y * sy).rotated(hat_rot), hat_rot, Vector2(sx, sy))
		draw_texture_rect(htex, Rect2(-Vector2(hat_w, hat_h) * 0.5, Vector2(hat_w, hat_h)), false)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

	# SPLAT orbiting dizzy stars & CLUTCH sparkles
	if face_state == FaceState.SPLAT:
		var star_orbit_center := head_local + Vector2(0.0, -20.0)
		for i in range(3):
			var ang: float = _anim_time * 7.5 + float(i) * (TAU / 3.0)
			var sp := star_orbit_center + Vector2(cos(ang) * 20.0, sin(ang) * 6.5)
			_draw_four_point_star(sp, 5.4, Color("fde047"))
	elif face_state == FaceState.CLUTCH:
		var pulse: float = 0.7 + 0.3 * sin(_anim_time * 18.0)
		_draw_four_point_star(head_local + Vector2(-24.0, -14.0), 5.6 * pulse, Color("fde047"))
		_draw_four_point_star(head_local + Vector2(25.0, -16.0), 6.2 * pulse, Color("fef08a"))
		_draw_four_point_star(head_local + Vector2(20.0, 2.0), 4.4 * pulse, Color("38bdf8"))


func _draw_muscle_arm(h: Dictionary, elbow_local: Vector2, is_left: bool) -> void:
	if _tex_arm_bicep == null or _tex_arm_forearm == null:
		return
	var shoulder_visual := Vector2(-6.5 if is_left else 6.5, -22.0)
	var hand_local: Vector2 = to_local(h["world_pos"] as Vector2)
	var tension: float = float(h["tension"])
	var tint: Color = Color.WHITE.lerp(Color("fca5a5"), clampf(tension * 0.85, 0.0, 0.60))
	var flex_bulge: float = 1.0 + tension * 0.08 + (0.06 if bool(h["anchored"]) else 0.0)
	var shadow_col := Color(0.05, 0.03, 0.02, 0.16)
	var shadow_off := Vector2(3.5, 5.5)

	# Upper arm (colossal bulging bicep tucked cleanly into narrow tank-top shoulder)
	var upper_vec: Vector2 = elbow_local - shoulder_visual
	var upper_len: float = maxf(24.0, upper_vec.length())
	var upper_dir: Vector2 = upper_vec / upper_len
	var upper_start: Vector2 = shoulder_visual - upper_dir * 10.0
	var upper_end: Vector2 = elbow_local + upper_dir * 12.0
	var upper_mid: Vector2 = (upper_start + upper_end) * 0.5
	var upper_ang: float = upper_vec.angle()
	var upper_w: float = maxf(upper_start.distance_to(upper_end), 68.0)
	var upper_h: float = clampf(upper_w * 0.54, 44.0, 54.0) * flex_bulge
	var upper_flip_y: float = -1.0 if is_left else 1.0

	# Forearm (flipped horizontally so bulky Popeye belly sits at elbow and tapers cleanly into wrist tape)
	var fore_vec: Vector2 = hand_local - elbow_local
	var fore_raw_len: float = maxf(24.0, fore_vec.length())
	var fore_dir: Vector2 = fore_vec / fore_raw_len
	var wrist_inset: float = 13.0 if bool(h["anchored"]) else 15.0
	var fore_start: Vector2 = elbow_local - fore_dir * 11.0
	var fore_end: Vector2 = hand_local - fore_dir * wrist_inset
	var fore_mid: Vector2 = (fore_start + fore_end) * 0.5
	var fore_ang: float = fore_vec.angle()
	var fore_w: float = maxf(fore_start.distance_to(fore_end), 58.0)
	var fore_h: float = clampf(fore_w * 0.53, 38.0, 47.0) * flex_bulge
	var fore_flip_y: float = -1.0 if is_left else 1.0

	# 1. Soft wall shadow behind both muscle segments
	draw_set_transform(upper_mid + shadow_off, upper_ang, Vector2(1.0, upper_flip_y))
	draw_texture_rect(_tex_arm_bicep, Rect2(-Vector2(upper_w, upper_h) * 0.5, Vector2(upper_w, upper_h)), false, shadow_col)
	draw_set_transform(fore_mid + shadow_off, fore_ang, Vector2(-1.0, fore_flip_y))
	draw_texture_rect(_tex_arm_forearm, Rect2(-Vector2(fore_w, fore_h) * 0.5, Vector2(fore_w, fore_h)), false, shadow_col)

	# 2. Foreground hand-drawn muscle segments
	draw_set_transform(upper_mid, upper_ang, Vector2(1.0, upper_flip_y))
	draw_texture_rect(_tex_arm_bicep, Rect2(-Vector2(upper_w, upper_h) * 0.5, Vector2(upper_w, upper_h)), false, tint)
	draw_set_transform(fore_mid, fore_ang, Vector2(-1.0, fore_flip_y))
	draw_texture_rect(_tex_arm_forearm, Rect2(-Vector2(fore_w, fore_h) * 0.5, Vector2(fore_w, fore_h)), false, tint)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_dashed_arc(center: Vector2, radius: float, color: Color, width: float, dashes: int) -> void:
	var step: float = TAU / float(maxi(4, dashes))
	for i in range(dashes):
		var a0: float = float(i) * step
		var a1: float = a0 + step * 0.52
		draw_arc(center, radius, a0, a1, 3, color, width, true)


func _dmi() -> Node:
	if _dual_mouse == null:
		_dual_mouse = get_node_or_null("/root/DualMouseInput")
	return _dual_mouse


func _get_hand_dict(hand: StringName) -> Dictionary:
	return _left if hand == &"left" else _right


func _play_sfx(stream: AudioStreamWAV, volume_db: float = 0.0, pitch_jitter: float = 0.06) -> void:
	if _sfx_player == null or stream == null:
		return
	if DisplayServer.get_name() == "headless":
		return
	_sfx_player.stream = stream
	_sfx_player.volume_db = volume_db
	_sfx_player.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.001 else 1.0
	_sfx_player.play()
