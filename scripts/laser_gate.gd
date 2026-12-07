class_name LaserGate
extends Area2D

## Periodic energy beam gate with 3-phase cycle: OFF -> TELEGRAPH -> ACTIVE.
## Knocks the climber back on contact during ACTIVE phase.
## Preserves CustomSprite drop-in hook while keeping emitter & beam feedback.

signal laser_hit_climber(climber: Node2D, impulse: Vector2)

enum LaserPhase { OFF, TELEGRAPH, ACTIVE }

const TELEGRAPH_DURATION: float = 0.55
const HIT_COOLDOWN_SEC: float = 0.85

@export var start_pos: Vector2 = Vector2(-120.0, 0.0)
@export var end_pos: Vector2 = Vector2(120.0, 0.0)
@export var cycle_period: float = 3.2
@export var active_duration: float = 1.15
@export var phase_offset: float = 0.0
@export var knockback_speed: float = 560.0

var _local_start: Vector2 = Vector2(-120.0, 0.0)
var _local_end: Vector2 = Vector2(120.0, 0.0)
var _cycle_time: float = 0.0
var _anim_time: float = 0.0
var _phase: LaserPhase = LaserPhase.OFF
var _hit_cooldown: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	_sync_geometry()
	_evaluate_phase()
	queue_redraw()


func configure(
	p_start: Vector2,
	p_end: Vector2,
	p_period: float = 3.2,
	p_on_duration: float = 1.15,
	p_phase: float = 0.0,
	p_knockback: float = 560.0
) -> void:
	start_pos = p_start
	end_pos = p_end
	position = (p_start + p_end) * 0.5
	_local_start = p_start - position
	_local_end = p_end - position
	cycle_period = maxf(0.8, p_period)
	active_duration = clampf(p_on_duration, 0.15, cycle_period - 0.1)
	phase_offset = p_phase
	knockback_speed = maxf(100.0, p_knockback)
	_cycle_time = fposmod(phase_offset * cycle_period, cycle_period)
	_hit_cooldown = 0.0
	_evaluate_phase()
	if is_inside_tree():
		_sync_geometry()
		queue_redraw()


func is_active() -> bool:
	return _phase == LaserPhase.ACTIVE


func reset_gate() -> void:
	var period: float = maxf(0.8, cycle_period)
	_cycle_time = fposmod(phase_offset * period, period)
	_anim_time = 0.0
	_hit_cooldown = 0.0
	_evaluate_phase()
	queue_redraw()


func _physics_process(delta: float) -> void:
	var period: float = maxf(0.8, cycle_period)
	_cycle_time = fmod(_cycle_time + delta, period)
	_anim_time += delta
	_evaluate_phase()

	if _hit_cooldown > 0.0:
		_hit_cooldown = maxf(0.0, _hit_cooldown - delta)
	elif _phase == LaserPhase.ACTIVE:
		for body in get_overlapping_bodies():
			if body is Climber:
				_zap_climber(body as Node2D)
				break

	queue_redraw()


func _evaluate_phase() -> void:
	var period: float = maxf(0.8, cycle_period)
	var on_dur: float = clampf(active_duration, 0.15, period - 0.1)
	var non_on: float = maxf(0.0, period - on_dur)
	var tele_dur: float = minf(TELEGRAPH_DURATION, non_on)
	var off_dur: float = maxf(0.0, non_on - tele_dur)

	if _cycle_time < off_dur:
		_phase = LaserPhase.OFF
	elif _cycle_time < off_dur + tele_dur:
		_phase = LaserPhase.TELEGRAPH
	else:
		_phase = LaserPhase.ACTIVE


func _sync_geometry() -> void:
	var col := get_node_or_null("CollisionShape2D") as CollisionShape2D
	if col == null:
		return
	var diff: Vector2 = _local_end - _local_start
	var len_val: float = maxf(16.0, diff.length())
	var rect := RectangleShape2D.new()
	rect.size = Vector2(len_val, 22.0)
	col.shape = rect
	col.rotation = diff.angle()


func _on_body_entered(body: Node2D) -> void:
	if _phase != LaserPhase.ACTIVE or _hit_cooldown > 0.0:
		return
	if body is Climber:
		_zap_climber(body)


func _zap_climber(body: Node2D) -> void:
	_hit_cooldown = HIT_COOLDOWN_SEC
	var seg: Vector2 = _local_end - _local_start
	var dir: Vector2 = seg.normalized() if seg.length_squared() > 1.0 else Vector2.RIGHT
	var perp := Vector2(-dir.y, dir.x)
	var rel: Vector2 = body.global_position - global_position
	var side: float = 1.0 if rel.dot(perp) >= 0.0 else -1.0
	var push_dir: Vector2 = (perp * side + Vector2(0.0, 0.38)).normalized()
	var impulse: Vector2 = push_dir * knockback_speed

	if body.has_method("apply_knockback"):
		body.call("apply_knockback", impulse, true)
	elif body.has_method("apply_external_launch"):
		body.call("apply_external_launch", impulse)

	laser_hit_climber.emit(body, impulse)
	queue_redraw()


func _draw() -> void:
	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null

	match _phase:
		LaserPhase.OFF:
			draw_line(_local_start, _local_end, Color(0.60, 0.32, 0.72, 0.16), 2.0, true)
		LaserPhase.TELEGRAPH:
			var flicker: float = 0.55 + 0.45 * sin(_anim_time * 30.0)
			draw_line(_local_start, _local_end, Color(1.0, 0.35, 0.55, 0.52 * flicker), 5.0, true)
			draw_line(_local_start, _local_end, Color(1.0, 0.85, 0.90, 0.80 * flicker), 1.8, true)
		LaserPhase.ACTIVE:
			var buzz: float = 0.85 + 0.15 * sin(_anim_time * 48.0)
			draw_line(_local_start, _local_end, Color(0.96, 0.16, 0.48, 0.34 * buzz), 18.0, true)
			draw_line(_local_start, _local_end, Color(1.0, 0.28, 0.64, 0.86 * buzz), 9.0, true)
			draw_line(_local_start, _local_end, Color(1.0, 0.94, 0.98, 0.96), 3.4, true)

	if has_custom_art:
		var pod_tint: Color = Color(1.20, 0.88, 0.94, 1.0) if _phase == LaserPhase.ACTIVE else (Color(1.12, 1.04, 0.85, 1.0) if _phase == LaserPhase.TELEGRAPH else Color(0.82, 0.84, 0.90, 1.0))
		var pod_size := Vector2(30.0, 30.0)
		for pt in [_local_start, _local_end]:
			draw_texture_rect(custom_sprite.texture, Rect2(pt - pod_size * 0.5, pod_size), false, pod_tint)
		return

	# Metallic emitter pods at both endpoints
	var pod_col: Color = Color("f43f5e") if _phase == LaserPhase.ACTIVE else (Color("fbbf24") if _phase == LaserPhase.TELEGRAPH else Color("64748b"))
	for pt in [_local_start, _local_end]:
		draw_circle(pt, 10.5, Color("1e293b"))
		draw_arc(pt, 10.5, 0.0, TAU, 16, Color("94a3b8"), 2.0, true)
		draw_circle(pt, 5.0, pod_col)
