class_name ClimbHold
extends Area2D

## A single climbing hold on the rock wall.
## Supports NORMAL, CRUMBLE, ICE, MOVING, STICKY, ORBIT, HOT, SLINGSHOT, PHASE,
## LEFT_ONLY, RIGHT_ONLY, and COUNTERWEIGHT holds.
## Uses deterministic faceted polygon drawing unless CustomSprite has a Texture2D assigned.

signal hold_shattered(hold: ClimbHold)

enum HoldSize { JUG, EDGE, CRIMP }
enum HoldType {
	NORMAL,
	CRUMBLE,
	ICE,
	MOVING,
	STICKY,
	ORBIT,
	HOT,
	SLINGSHOT,
	PHASE,
	LEFT_ONLY,
	RIGHT_ONLY,
	COUNTERWEIGHT,
}

const LEFT_HAND_COLOR := Color("2dd4bf")
const RIGHT_HAND_COLOR := Color("fb923c")

const HOLD_TEX_PATHS: Dictionary = {
	HoldType.NORMAL: "res://assets/sprites/hires/hold_normal.png",
	HoldType.CRUMBLE: "res://assets/sprites/hires/hold_crumble.png",
	HoldType.ICE: "res://assets/sprites/hires/hold_ice.png",
	HoldType.MOVING: "res://assets/sprites/hires/hold_moving.png",
	HoldType.STICKY: "res://assets/sprites/hires/hold_sticky.png",
	HoldType.ORBIT: "res://assets/sprites/hires/hold_orbit.png",
	HoldType.HOT: "res://assets/sprites/hires/hold_hot.png",
	HoldType.SLINGSHOT: "res://assets/sprites/hires/hold_slingshot.png",
	HoldType.PHASE: "res://assets/sprites/hires/hold_phase.png",
	HoldType.LEFT_ONLY: "res://assets/sprites/hires/hold_left_only.png",
	HoldType.RIGHT_ONLY: "res://assets/sprites/hires/hold_right_only.png",
	HoldType.COUNTERWEIGHT: "res://assets/sprites/hires/hold_counterweight.png",
}

static var _type_tex_cache: Dictionary = {}
static var _highlight_shader: Shader = null
var _uses_auto_type_sprite: bool = false
var _highlight_mat: ShaderMaterial = null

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
@export var hot_burn_duration: float = 0.78
@export var hot_cooldown_sec: float = 0.48
@export var slingshot_max_stretch: float = 135.0
@export var slingshot_power: float = 7.4
@export var slingshot_max_speed: float = 980.0
@export var slingshot_two_hand_bonus: float = 1.22
@export var phase_group: int = 0
@export var phase_period: float = 3.4
@export var phase_duty: float = 0.56
@export var phase_offset: float = 0.0
@export var pair_id: String = ""
@export var cw_travel: float = 115.0
@export var cw_sink_speed: float = 95.0
@export var cw_return_speed: float = 32.0

var current_velocity: Vector2 = Vector2.ZERO
var frame_displacement: Vector2 = Vector2.ZERO
var cw_partner: ClimbHold = null
var cw_offset_y: float = 0.0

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
var _phase_active: bool = true
var _phase_cycle: float = 0.0
var _bounce_scale: float = 1.0
var _bounce_vel: float = 0.0
var _hover_scale: float = 1.0
var _weight_dip_y: float = 0.0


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
	_evaluate_phase_state()
	_sync_custom_sprite()
	queue_redraw()


func _process(delta: float) -> void:
	var needs_redraw: bool = false
	if not _hovered_by.is_empty() or not _grabbed_by.is_empty():
		_pulse_time += delta * 5.2
		needs_redraw = true

	# Tactile spring squash-and-stretch on grab/release + hover lift + weight dip
	var dt: float = clampf(delta, 0.0, 0.05)
	var target_hover: float = 1.07 if (not _hovered_by.is_empty() and _grabbed_by.is_empty()) else 1.0
	if absf(_hover_scale - target_hover) > 0.002:
		_hover_scale = lerpf(_hover_scale, target_hover, clampf(dt * 16.0, 0.0, 1.0))
		needs_redraw = true
	else:
		_hover_scale = target_hover

	var target_dip: float = 2.8 if not _grabbed_by.is_empty() else 0.0
	if absf(_weight_dip_y - target_dip) > 0.02:
		_weight_dip_y = lerpf(_weight_dip_y, target_dip, clampf(dt * 18.0, 0.0, 1.0))
		needs_redraw = true
	else:
		_weight_dip_y = target_dip

	if absf(_bounce_scale - 1.0) > 0.002 or absf(_bounce_vel) > 0.02:
		var spring_acc: float = (1.0 - _bounce_scale) * 260.0 - _bounce_vel * 16.5
		_bounce_vel += spring_acc * dt
		_bounce_scale = clampf(_bounce_scale + _bounce_vel * dt, 0.72, 1.24)
		needs_redraw = true
	else:
		_bounce_scale = 1.0
		_bounce_vel = 0.0

	if (
		hold_type == HoldType.STICKY
		or hold_type == HoldType.ORBIT
		or hold_type == HoldType.HOT
		or hold_type == HoldType.SLINGSHOT
		or hold_type == HoldType.PHASE
		or hold_type == HoldType.COUNTERWEIGHT
	):
		_anim_time += delta
		needs_redraw = true
	if needs_redraw:
		_sync_custom_sprite()
		queue_redraw()


func _physics_process(delta: float) -> void:
	var is_cw_slave: bool = (
		hold_type == HoldType.COUNTERWEIGHT
		and cw_partner != null
		and is_instance_valid(cw_partner)
		and get_instance_id() > cw_partner.get_instance_id()
	)
	if not is_cw_slave:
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
	elif hold_type == HoldType.PHASE:
		_move_time += delta
		_evaluate_phase_state()
		_sync_custom_sprite()
		queue_redraw()
	elif hold_type == HoldType.COUNTERWEIGHT and not is_cw_slave:
		var prev_cw: Vector2 = position
		var self_grabbed: bool = is_grabbed()
		var has_partner: bool = cw_partner != null and is_instance_valid(cw_partner)
		var partner_grabbed: bool = has_partner and cw_partner.is_grabbed()
		if self_grabbed and not partner_grabbed:
			cw_offset_y = minf(cw_travel, cw_offset_y + cw_sink_speed * delta)
		elif partner_grabbed and not self_grabbed:
			cw_offset_y = maxf(-cw_travel, cw_offset_y - cw_sink_speed * delta)
		else:
			cw_offset_y = move_toward(cw_offset_y, 0.0, cw_return_speed * delta)
		position = _origin_pos + Vector2(0.0, cw_offset_y)
		frame_displacement = position - prev_cw
		current_velocity = frame_displacement / maxf(delta, 0.0001)
		if has_partner:
			var p_prev: Vector2 = cw_partner.position
			cw_partner.cw_offset_y = -cw_offset_y
			cw_partner.position = cw_partner._origin_pos + Vector2(0.0, cw_partner.cw_offset_y)
			cw_partner.frame_displacement = cw_partner.position - p_prev
			cw_partner.current_velocity = cw_partner.frame_displacement / maxf(delta, 0.0001)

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
	if extra.has("hot_burn_duration"):
		hot_burn_duration = float(extra["hot_burn_duration"])
	if extra.has("hot_cooldown_sec"):
		hot_cooldown_sec = float(extra["hot_cooldown_sec"])
	if extra.has("slingshot_max_stretch"):
		slingshot_max_stretch = float(extra["slingshot_max_stretch"])
	if extra.has("slingshot_power"):
		slingshot_power = float(extra["slingshot_power"])
	if extra.has("slingshot_max_speed"):
		slingshot_max_speed = float(extra["slingshot_max_speed"])
	if extra.has("slingshot_two_hand_bonus"):
		slingshot_two_hand_bonus = float(extra["slingshot_two_hand_bonus"])
	if extra.has("phase_group"):
		phase_group = int(extra["phase_group"])
	if extra.has("phase_period"):
		phase_period = float(extra["phase_period"])
	if extra.has("phase_duty"):
		phase_duty = float(extra["phase_duty"])
	if extra.has("phase_offset"):
		phase_offset = float(extra["phase_offset"])
	if extra.has("pair_id"):
		pair_id = str(extra["pair_id"])
	if extra.has("cw_travel"):
		cw_travel = float(extra["cw_travel"])
	if extra.has("cw_sink_speed"):
		cw_sink_speed = float(extra["cw_sink_speed"])
	if extra.has("cw_return_speed"):
		cw_return_speed = float(extra["cw_return_speed"])

	_apply_size_and_type_defaults()
	if hold_type == HoldType.MOVING and move_offset != Vector2.ZERO:
		var t0: float = 0.5 - 0.5 * cos(move_phase)
		position = _origin_pos + move_offset * t0
	elif hold_type == HoldType.ORBIT and orbit_radius > 0.0:
		position = _origin_pos + Vector2(cos(orbit_phase), sin(orbit_phase)) * orbit_radius
	_evaluate_phase_state()

	if is_inside_tree():
		_sync_collision_shape()
		_build_rock_geometry()
		_sync_custom_sprite()
		queue_redraw()


func get_orbit_center() -> Vector2:
	return _origin_pos if _has_origin else position


func get_origin_pos() -> Vector2:
	return _origin_pos if _has_origin else position


func get_phase_active() -> bool:
	return _phase_active


func apply_cw_pull(downward_px: float) -> void:
	if hold_type != HoldType.COUNTERWEIGHT:
		return
	if cw_partner != null and is_instance_valid(cw_partner) and get_instance_id() > cw_partner.get_instance_id():
		cw_partner.cw_offset_y = clampf(cw_partner.cw_offset_y - downward_px, -cw_partner.cw_travel, cw_partner.cw_travel)
	else:
		cw_offset_y = clampf(cw_offset_y + downward_px, -cw_travel, cw_travel)


func can_be_grabbed() -> bool:
	if hold_type == HoldType.CRUMBLE and _crumble_broken:
		return false
	if hold_type == HoldType.PHASE and not _phase_active:
		return false
	return true


func can_be_grabbed_by(hand: StringName) -> bool:
	if not can_be_grabbed():
		return false
	if hold_type == HoldType.LEFT_ONLY:
		return hand == &"left"
	if hold_type == HoldType.RIGHT_ONLY:
		return hand == &"right"
	return true


func reset_hold() -> void:
	_crumble_triggered = false
	_crumble_broken = false
	_crumble_elapsed = 0.0
	_respawn_remaining = 0.0
	_shake_offset = Vector2.ZERO
	_bounce_scale = 1.0
	_bounce_vel = 0.0
	_hover_scale = 1.0
	_weight_dip_y = 0.0
	_move_time = 0.0
	_anim_time = 0.0
	cw_offset_y = 0.0
	frame_displacement = Vector2.ZERO
	current_velocity = Vector2.ZERO
	_evaluate_phase_state()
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
		_sync_custom_sprite()
		queue_redraw()
	elif not active and idx != -1:
		_hovered_by.remove_at(idx)
		_sync_custom_sprite()
		queue_redraw()


func set_grabbed(hand: StringName, active: bool) -> void:
	var idx: int = _grabbed_by.find(hand)
	if active and idx == -1:
		_grabbed_by.append(hand)
		_bounce_scale = 0.85
		_bounce_vel = 4.6
		if hold_type == HoldType.CRUMBLE and not _crumble_broken:
			_crumble_triggered = true
		_sync_custom_sprite()
		queue_redraw()
	elif not active and idx != -1:
		_grabbed_by.remove_at(idx)
		_bounce_scale = 1.06
		_bounce_vel = -1.6
		_sync_custom_sprite()
		queue_redraw()


func clear_states() -> void:
	if _hovered_by.is_empty() and _grabbed_by.is_empty():
		return
	_hovered_by.clear()
	_grabbed_by.clear()
	_sync_custom_sprite()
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
		HoldType.HOT:
			base_color = Color("ea580c")
		HoldType.SLINGSHOT:
			base_color = Color("ec4899")
		HoldType.PHASE:
			base_color = Color("06b6d4") if phase_group == 0 else Color("f59e0b")
		HoldType.LEFT_ONLY:
			base_color = Color("14b8a6")
		HoldType.RIGHT_ONLY:
			base_color = Color("f97316")
		HoldType.COUNTERWEIGHT:
			base_color = Color("eab308")
		HoldType.NORMAL:
			pass


func _evaluate_phase_state() -> void:
	if hold_type != HoldType.PHASE:
		_phase_active = true
		return
	var period: float = maxf(0.4, phase_period)
	var offset: float = phase_offset if phase_offset != 0.0 else (0.0 if phase_group == 0 else 0.5)
	_phase_cycle = fposmod(_move_time / period + offset, 1.0)
	var new_active: bool = _phase_cycle < clampf(phase_duty, 0.15, 0.90)
	if _phase_active and not new_active:
		clear_states()
	_phase_active = new_active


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
	if sprite.texture == null or _uses_auto_type_sprite:
		var auto_tex: Texture2D = _get_hold_type_texture(hold_type)
		if auto_tex != null:
			sprite.texture = auto_tex
			_uses_auto_type_sprite = true
	var max_dim: float = 64.0
	if sprite.texture != null:
		var tsz: Vector2 = sprite.texture.get_size()
		max_dim = maxf(1.0, maxf(tsz.x, tsz.y))
		var target_diameter: float = hold_radius * 2.28
		var sc: float = target_diameter / max_dim
		# Volume-preserving squash & stretch on grab bounce
		var sx: float = sc * _hover_scale * (1.0 / sqrt(maxf(0.5, _bounce_scale)))
		var sy: float = sc * _hover_scale * _bounce_scale
		sprite.scale = Vector2(sx, sy)
	sprite.visible = can_be_grabbed()
	sprite.position = _shake_offset + Vector2(0.0, _weight_dip_y)
	if hold_type == HoldType.ORBIT:
		sprite.rotation = _move_time * orbit_speed + orbit_phase
	else:
		sprite.rotation = 0.0

	var mod_col := Color.WHITE
	if hold_type == HoldType.HOT:
		var ember: float = 0.5 + 0.5 * sin(_anim_time * 8.0)
		mod_col = Color(1.0 + ember * 0.14, 0.94 + ember * 0.06, 0.88, 1.0)
	if hold_type == HoldType.PHASE and _phase_active:
		var duty_p: float = clampf(phase_duty, 0.15, 0.90)
		var time_left: float = maxf(0.0, (duty_p - _phase_cycle) * maxf(0.4, phase_period))
		var flash: float = 1.0 if time_left > 0.45 else (0.35 + 0.65 * absf(sin(_anim_time * 24.0)))
		mod_col.a = flash
	sprite.modulate = mod_col

	# Silhouette comic highlight outline shader on hover / grab (replaces debug circles)
	var is_grabbed_now: bool = not _grabbed_by.is_empty()
	var is_hovered_now: bool = not _hovered_by.is_empty()
	if (is_grabbed_now or is_hovered_now) and sprite.texture != null:
		_ensure_highlight_material(sprite)
		var px_width: float = clampf(max_dim * 0.036, 2.0, 26.0)
		if is_grabbed_now:
			var grab_col: Color = _pick_hand_color(_grabbed_by[0])
			if _grabbed_by.size() > 1:
				grab_col = Color("fef08a")
			_highlight_mat.set_shader_parameter("outline_color", Color(grab_col.r, grab_col.g, grab_col.b, 0.96))
			_highlight_mat.set_shader_parameter("outline_width", px_width * 1.12)
			_highlight_mat.set_shader_parameter("brightness", 1.14)
		else:
			var pulse: float = 0.72 + 0.28 * sin(_pulse_time)
			var hover_col: Color = _pick_hand_color(_hovered_by[0]).lerp(Color("fef9c3"), 0.58)
			_highlight_mat.set_shader_parameter("outline_color", Color(hover_col.r, hover_col.g, hover_col.b, 0.92 * pulse))
			_highlight_mat.set_shader_parameter("outline_width", px_width * (0.85 + 0.22 * pulse))
			_highlight_mat.set_shader_parameter("brightness", 1.08)
	elif _highlight_mat != null and sprite.material == _highlight_mat:
		_highlight_mat.set_shader_parameter("outline_width", 0.0)
		_highlight_mat.set_shader_parameter("brightness", 1.0)


func _ensure_highlight_material(sprite: Sprite2D) -> void:
	if _highlight_shader == null:
		_highlight_shader = Shader.new()
		_highlight_shader.code = """
shader_type canvas_item;

uniform vec4 outline_color : source_color = vec4(1.0, 0.96, 0.75, 0.95);
uniform float outline_width : hint_range(0.0, 32.0) = 0.0;
uniform float brightness : hint_range(0.8, 1.5) = 1.0;

varying vec4 v_modulate;

void vertex() {
	v_modulate = COLOR;
}

void fragment() {
	vec4 tex = texture(TEXTURE, UV) * v_modulate;
	if (outline_width > 0.01 && tex.a < 0.35) {
		vec2 px = TEXTURE_PIXEL_SIZE * outline_width;
		float a = 0.0;
		a = max(a, texture(TEXTURE, UV + vec2(px.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV + vec2(-px.x, 0.0)).a);
		a = max(a, texture(TEXTURE, UV + vec2(0.0, px.y)).a);
		a = max(a, texture(TEXTURE, UV + vec2(0.0, -px.y)).a);
		a = max(a, texture(TEXTURE, UV + vec2(px.x, px.y) * 0.72).a);
		a = max(a, texture(TEXTURE, UV + vec2(-px.x, px.y) * 0.72).a);
		a = max(a, texture(TEXTURE, UV + vec2(px.x, -px.y) * 0.72).a);
		a = max(a, texture(TEXTURE, UV + vec2(-px.x, -px.y) * 0.72).a);
		if (a > 0.38) {
			COLOR = vec4(outline_color.rgb, outline_color.a * smoothstep(0.38, 0.75, a) * v_modulate.a);
		} else {
			COLOR = tex;
		}
	} else {
		COLOR = vec4(tex.rgb * brightness, tex.a);
	}
}
"""
	if _highlight_mat == null:
		_highlight_mat = ShaderMaterial.new()
		_highlight_mat.shader = _highlight_shader
	if sprite.material != _highlight_mat:
		sprite.material = _highlight_mat


static func _get_hold_type_texture(htype: HoldType) -> Texture2D:
	if _type_tex_cache.has(htype):
		return _type_tex_cache[htype] as Texture2D
	if not HOLD_TEX_PATHS.has(htype):
		return null
	var res_path: String = str(HOLD_TEX_PATHS[htype])
	var tex: Texture2D = null
	if ResourceLoader.exists(res_path):
		var loaded: Resource = load(res_path)
		if loaded is Texture2D:
			tex = loaded as Texture2D
	if tex == null:
		var abs_path: String = ProjectSettings.globalize_path(res_path)
		if FileAccess.file_exists(abs_path):
			var img := Image.new()
			if img.load(abs_path) == OK:
				tex = ImageTexture.create_from_image(img)
	if tex != null:
		_type_tex_cache[htype] = tex
	return tex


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

	# Inactive PHASE ghost silhouette + recharge arc
	if hold_type == HoldType.PHASE and not _phase_active:
		var p_ghost := PackedVector2Array(_poly_points)
		p_ghost.append(_poly_points[0])
		draw_polyline(p_ghost, Color(base_color.r, base_color.g, base_color.b, 0.28), 2.0, true)
		var duty_c: float = clampf(phase_duty, 0.15, 0.90)
		var fill_pct: float = clampf((_phase_cycle - duty_c) / maxf(0.05, 1.0 - duty_c), 0.0, 1.0)
		draw_arc(Vector2.ZERO, hold_radius + 4.0, -PI * 0.5, -PI * 0.5 + TAU * fill_pct, 24, Color(base_color, 0.62), 2.6, true)
		return

	var off: Vector2 = _shake_offset + Vector2(0.0, _weight_dip_y)

	if has_custom_art and custom_sprite.visible:
		# Shape-accurate contact drop shadow grounding the hold onto the cliff wall
		var shadow_alpha: float = 0.40 * custom_sprite.modulate.a
		draw_circle(off + Vector2(3.0, 5.5), hold_radius * 0.92, Color(0.05, 0.03, 0.02, 0.22 * custom_sprite.modulate.a))
		var tsz: Vector2 = custom_sprite.texture.get_size()
		var shadow_pos: Vector2 = custom_sprite.position + Vector2(4.5, 7.5)
		draw_set_transform(shadow_pos, custom_sprite.rotation, custom_sprite.scale)
		draw_texture_rect(
			custom_sprite.texture,
			Rect2(-tsz * 0.5, tsz),
			false,
			Color(0.05, 0.03, 0.02, shadow_alpha)
		)
		draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		# Subtle warm ambient glow behind HOT holds
		if hold_type == HoldType.HOT:
			var ember: float = 0.55 + 0.45 * sin(_anim_time * 8.5)
			draw_circle(off, hold_radius * 1.28, Color(0.98, 0.36, 0.08, 0.18 * ember))
		# Crisp countdown halo for PHASE holds so timing remains super readable
		elif hold_type == HoldType.PHASE and _phase_active:
			var duty_p: float = clampf(phase_duty, 0.15, 0.90)
			var rem_pct: float = clampf(1.0 - (_phase_cycle / duty_p), 0.0, 1.0)
			draw_arc(off, hold_radius + 6.0, -PI * 0.5, -PI * 0.5 + TAU * rem_pct, 24, Color(base_color.lightened(0.35), 0.82 * custom_sprite.modulate.a), 3.0, true)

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
			HoldType.HOT:
				var ember: float = 0.60 + 0.40 * sin(_anim_time * 9.0)
				draw_circle(off, hold_radius * 0.72, Color(0.98, 0.36, 0.08, 0.28 * ember))
				draw_line(off + Vector2(-hold_radius * 0.45, -hold_radius * 0.15), off + Vector2(hold_radius * 0.12, hold_radius * 0.25), Color(1.0, 0.85, 0.35, 0.85 * ember), 2.4, true)
				draw_line(off + Vector2(hold_radius * 0.35, -hold_radius * 0.30), off + Vector2(-hold_radius * 0.15, hold_radius * 0.38), Color(1.0, 0.72, 0.24, 0.82 * ember), 2.0, true)
			HoldType.SLINGSHOT:
				var pulse_s: float = 0.78 + 0.22 * sin(_anim_time * 5.2)
				draw_arc(off, hold_radius * 0.72, 0.0, TAU, 20, Color(1.0, 0.72, 0.90, 0.85 * pulse_s), 2.6, true)
				draw_polyline(PackedVector2Array([
					off + Vector2(-6.0, 3.0),
					off + Vector2(0.0, -4.0),
					off + Vector2(6.0, 3.0),
				]), Color("fef08a"), 2.4, true)
				draw_polyline(PackedVector2Array([
					off + Vector2(-5.0, -3.0),
					off + Vector2(0.0, -10.0),
					off + Vector2(5.0, -3.0),
				]), Color("fef08a"), 2.2, true)
			HoldType.PHASE:
				var duty_p: float = clampf(phase_duty, 0.15, 0.90)
				var time_left: float = maxf(0.0, (duty_p - _phase_cycle) * maxf(0.4, phase_period))
				var flash: float = 1.0 if time_left > 0.45 else (0.35 + 0.65 * absf(sin(_anim_time * 24.0)))
				draw_circle(off, hold_radius * 0.42, Color(1.0, 1.0, 1.0, 0.42 * flash))
				var rem_pct: float = clampf(1.0 - (_phase_cycle / duty_p), 0.0, 1.0)
				draw_arc(off, hold_radius + 5.0, -PI * 0.5, -PI * 0.5 + TAU * rem_pct, 24, Color(base_color.lightened(0.35), 0.88 * flash), 2.8, true)
			HoldType.LEFT_ONLY, HoldType.RIGHT_ONLY:
				var font: Font = ThemeDB.fallback_font
				var glyph: String = "L" if hold_type == HoldType.LEFT_ONLY else "R"
				var badge_col: Color = Color("99f6e4") if hold_type == HoldType.LEFT_ONLY else Color("fed7aa")
				draw_circle(off, hold_radius * 0.54, Color(0.07, 0.11, 0.16, 0.72))
				if font != null:
					draw_string(font, off + Vector2(-4.5, 5.0), glyph, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, badge_col)
			HoldType.COUNTERWEIGHT:
				draw_arc(off, hold_radius * 0.66, 0.0, TAU, 20, Color("fef08a"), 2.4, true)
				draw_rect(Rect2(off + Vector2(-5.5, -4.0), Vector2(11.0, 9.0)), Color("78350f"), true)
				draw_rect(Rect2(off + Vector2(-5.5, -4.0), Vector2(11.0, 9.0)), Color("fde047"), false, 1.5)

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
		elif hold_type == HoldType.HOT:
			outline_color = Color(1.0, 0.62, 0.25, 0.95)
		elif hold_type == HoldType.SLINGSHOT:
			outline_color = Color(0.99, 0.74, 0.92, 0.95)
		elif hold_type == HoldType.PHASE:
			outline_color = base_color.lightened(0.4)
		elif hold_type == HoldType.LEFT_ONLY:
			outline_color = LEFT_HAND_COLOR
		elif hold_type == HoldType.RIGHT_ONLY:
			outline_color = RIGHT_HAND_COLOR
		elif hold_type == HoldType.COUNTERWEIGHT:
			outline_color = Color("fef08a")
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
		draw_arc(off, hold_radius + 8.5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - ratio), 24, Color(0.08, 0.04, 0.03, 0.72), 5.4, true)
		draw_arc(off, hold_radius + 8.5, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - ratio), 24, Color("f87171"), 3.0, true)

	# Interactive hover / grab rings only needed for procedural holds (custom art uses silhouette shader)
	if not has_custom_art and not _grabbed_by.is_empty():
		for i in _grabbed_by.size():
			var ring_color: Color = _pick_hand_color(_grabbed_by[i])
			var ring_r: float = hold_radius + 6.0 + float(i) * 5.0
			draw_arc(off, ring_r, 0.0, TAU, 24, Color(ring_color, 0.88), 2.6, true)


func _pick_hand_color(hand: StringName) -> Color:
	return LEFT_HAND_COLOR if hand == &"left" else RIGHT_HAND_COLOR
