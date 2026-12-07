class_name WingPickup
extends Area2D

## Collectible golden wing pedestal granting Wing / Flap / Glide flight in sky stages.
## Preserves CustomSprite drop-in hook while keeping a subtle ambient halo.

signal wings_collected(climber: Node2D, pickup: WingPickup)

@export var max_stamina: float = 100.0
@export var valid_y_min: float = -INF
@export var valid_y_max: float = INF

var _anim_time: float = 0.0
var _retrigger_cooldown: float = 0.0


func _ready() -> void:
	collision_layer = 0
	collision_mask = 1
	monitoring = true
	monitorable = false
	body_entered.connect(_on_body_entered)
	queue_redraw()


func configure(
	world_pos: Vector2,
	p_max_stamina: float = 100.0,
	p_valid_y_min: float = -INF,
	p_valid_y_max: float = INF
) -> void:
	position = world_pos
	max_stamina = maxf(20.0, p_max_stamina)
	valid_y_min = p_valid_y_min
	valid_y_max = p_valid_y_max
	_retrigger_cooldown = 0.0
	if is_inside_tree():
		queue_redraw()


func reset_pickup() -> void:
	_anim_time = 0.0
	_retrigger_cooldown = 0.0
	queue_redraw()


func _physics_process(delta: float) -> void:
	_anim_time += delta
	if _retrigger_cooldown > 0.0:
		_retrigger_cooldown = maxf(0.0, _retrigger_cooldown - delta)
	else:
		for body in get_overlapping_bodies():
			if body is Climber:
				_try_grant_wings(body as Node2D)
				break
	queue_redraw()


func _on_body_entered(body: Node2D) -> void:
	if _retrigger_cooldown > 0.0:
		return
	if body is Climber:
		_try_grant_wings(body)


func _try_grant_wings(body: Node2D) -> void:
	var already_full: bool = false
	if body.has_method("has_active_wings") and bool(body.call("has_active_wings")):
		if body.has_method("get_wing_stamina_ratio") and float(body.call("get_wing_stamina_ratio")) >= 0.92:
			already_full = true
	if already_full:
		return

	_retrigger_cooldown = 0.65
	if body.has_method("grant_wings"):
		body.call("grant_wings", max_stamina, valid_y_min, valid_y_max)
	wings_collected.emit(body, self)
	queue_redraw()


func _draw() -> void:
	var custom_sprite := get_node_or_null("CustomSprite") as Sprite2D
	var has_custom_art: bool = custom_sprite != null and custom_sprite.texture != null
	var bob: float = sin(_anim_time * 3.4) * 4.5
	var pulse: float = 0.72 + 0.28 * sin(_anim_time * 4.8)

	# Ambient halo (kept even with CustomSprite)
	draw_circle(Vector2(0.0, bob), 28.0 + pulse * 4.0, Color(0.99, 0.86, 0.34, 0.18 * pulse))
	draw_arc(Vector2(0.0, bob), 25.0 + pulse * 3.0, 0.0, TAU, 28, Color(0.99, 0.90, 0.45, 0.68 * pulse), 2.2, true)

	if has_custom_art:
		custom_sprite.position = Vector2(0.0, bob)
		return

	var wing_spread: float = 2.0 + sin(_anim_time * 5.2) * 3.5
	var center := Vector2(0.0, bob)
	for side in [-1.0, 1.0]:
		var wing_pts := PackedVector2Array([
			center + Vector2(side * 3.0, 2.0),
			center + Vector2(side * (20.0 + wing_spread), -12.0 - wing_spread * 0.4),
			center + Vector2(side * (24.0 + wing_spread), -2.0),
			center + Vector2(side * (16.0 + wing_spread * 0.5), 7.0),
			center + Vector2(side * 4.0, 8.0),
		])
		draw_colored_polygon(wing_pts, Color("fef3c7"))
		var w_rim := PackedVector2Array(wing_pts)
		w_rim.append(wing_pts[0])
		draw_polyline(w_rim, Color("f59e0b"), 1.8, true)

	draw_circle(center + Vector2(0.0, 3.0), 6.5, Color("facc15"))
	draw_circle(center + Vector2(0.0, 3.0), 3.0, Color("fef9c3"))
