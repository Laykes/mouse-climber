class_name ClimbingWorld
extends Node2D

## Modular vertical climbing tower built from Skill-Check Ebenen in LevelSections.
## Builds background biomes, cliff geometry, platforms, overhangs, slopes, rails, holds,
## spring pads, wind zones, water zones, wing pickups, thermals, low-G zones, swing ropes,
## laser gates, bumper pads, hazard birds, and interactive bells.

signal summit_reached()

const PIXELS_PER_METER: float = 60.0
const START_FLOOR_Y: float = 0.0
const CLIMBER_SPAWN: Vector2 = Vector2(0.0, -40.0)

const HOLD_SCENE: PackedScene = preload("res://scenes/hold.tscn")
const SPRING_PAD_SCENE: PackedScene = preload("res://scenes/spring_pad.tscn")
const WIND_ZONE_SCENE: PackedScene = preload("res://scenes/wind_zone.tscn")
const BUMPER_PAD_SCENE: PackedScene = preload("res://scenes/bumper_pad.tscn")
const HAZARD_BIRD_SCENE: PackedScene = preload("res://scenes/hazard_bird.tscn")
const CLIMB_BELL_SCENE: PackedScene = preload("res://scenes/climb_bell.tscn")
const WATER_ZONE_SCENE: PackedScene = preload("res://scenes/water_zone.tscn")
const WING_PICKUP_SCENE: PackedScene = preload("res://scenes/wing_pickup.tscn")
const THERMAL_ZONE_SCENE: PackedScene = preload("res://scenes/thermal_zone.tscn")
const GRAVITY_ZONE_SCENE: PackedScene = preload("res://scenes/gravity_zone.tscn")
const SWING_ROPE_SCENE: PackedScene = preload("res://scenes/swing_rope.tscn")
const LASER_GATE_SCENE: PackedScene = preload("res://scenes/laser_gate.tscn")

const CLIFF_WALL_DARK_PATH: String = "res://assets/environment/layer2_cliff_wall_dark.png"
const CLIFF_WALL_CANYON_PATH: String = "res://assets/environment/layer2_cliff_wall_canyon.png"

var summit_y: float = -27960.0
var sections: Array[Dictionary] = []

var _holds: Array[ClimbHold] = []
var _spring_pads: Array[SpringPad] = []
var _wind_zones: Array[WindZone] = []
var _bumper_pads: Array[BumperPad] = []
var _birds: Array[HazardBird] = []
var _bells: Array[ClimbBell] = []
var _water_zones: Array[WaterZone] = []
var _wing_pickups: Array[WingPickup] = []
var _thermal_zones: Array[ThermalZone] = []
var _gravity_zones: Array[GravityZone] = []
var _swing_ropes: Array[SwingRope] = []
var _laser_gates: Array[LaserGate] = []
var _cw_cables: Array[Dictionary] = []
var _biome_renderer: BiomeRenderer = null
var _summit_triggered: bool = false


func _ready() -> void:
	_prepare_sections()
	_build_sky_and_mountains()
	_build_biome_renderer()
	_build_cliff_and_base()
	_build_sections_content()
	_build_altitude_markers()
	_build_summit_flag_and_zone()


func _process(_delta: float) -> void:
	for cable_info in _cw_cables:
		var line := cable_info["line"] as Line2D
		var a := cable_info["a"] as ClimbHold
		var b := cable_info["b"] as ClimbHold
		var py: float = float(cable_info["pulley_y"])
		if is_instance_valid(line) and is_instance_valid(a) and is_instance_valid(b):
			line.points = PackedVector2Array([
				a.global_position,
				Vector2(a.global_position.x, py),
				Vector2(b.global_position.x, py),
				b.global_position,
			])


func get_holds() -> Array[ClimbHold]:
	return _holds


func get_spring_pads() -> Array[SpringPad]:
	return _spring_pads


func get_wind_zones() -> Array[WindZone]:
	return _wind_zones


func get_bumper_pads() -> Array[BumperPad]:
	return _bumper_pads


func get_birds() -> Array[HazardBird]:
	return _birds


func get_bells() -> Array[ClimbBell]:
	return _bells


func get_water_zones() -> Array[WaterZone]:
	return _water_zones


func get_wing_pickups() -> Array[WingPickup]:
	return _wing_pickups


func get_thermal_zones() -> Array[ThermalZone]:
	return _thermal_zones


func get_gravity_zones() -> Array[GravityZone]:
	return _gravity_zones


func get_swing_ropes() -> Array[SwingRope]:
	return _swing_ropes


func get_laser_gates() -> Array[LaserGate]:
	return _laser_gates


func get_biome_renderer() -> BiomeRenderer:
	return _biome_renderer


func compute_wind_at(pos: Vector2) -> Vector2:
	var total_wind := Vector2.ZERO
	for wz in _wind_zones:
		if is_instance_valid(wz) and wz.contains_point(pos):
			total_wind += wz.get_current_wind_force()
	return total_wind


func get_water_zone_at(pos: Vector2) -> WaterZone:
	for wz in _water_zones:
		if is_instance_valid(wz) and wz.contains_point(pos):
			return wz
	return null


func get_thermal_zone_at(pos: Vector2) -> ThermalZone:
	for tz in _thermal_zones:
		if is_instance_valid(tz) and tz.contains_point(pos):
			return tz
	return null


func get_gravity_zone_at(pos: Vector2) -> GravityZone:
	for gz in _gravity_zones:
		if is_instance_valid(gz) and gz.contains_point(pos):
			return gz
	return null


func refresh_wall_markers(
	pb_meters: float,
	rip_markers: Array[Dictionary],
	checkpoint_y: float,
	checkpoint_active: bool
) -> void:
	if _biome_renderer != null and is_instance_valid(_biome_renderer):
		_biome_renderer.set_markers(pb_meters, rip_markers, checkpoint_y, checkpoint_active)


func get_section_count() -> int:
	return sections.size()


func get_section_spawn(index: int) -> Vector2:
	if index < 0 or index >= sections.size():
		return CLIMBER_SPAWN
	return sections[index]["spawn_pos"] as Vector2


func get_section_for_y(world_y: float) -> Dictionary:
	if sections.is_empty():
		return {}
	for sec in sections:
		var y_bot: float = float(sec["y_bottom"])
		var y_top: float = float(sec["y_top"])
		if world_y <= y_bot + 20.0 and world_y > y_top:
			return sec
	if world_y <= float(sections[-1]["y_top"]):
		return sections[-1]
	return sections[0]


func get_height_meters(world_y: float) -> float:
	var feet_y: float = world_y + 36.0
	return maxf(0.0, (START_FLOOR_Y - feet_y) / PIXELS_PER_METER)


func get_summit_height_meters() -> float:
	return (START_FLOOR_Y - summit_y) / PIXELS_PER_METER


func reset_summit_trigger() -> void:
	reset_world()


func reset_world() -> void:
	_summit_triggered = false
	for hold in _holds:
		if is_instance_valid(hold):
			hold.reset_hold()
	for pad in _spring_pads:
		if is_instance_valid(pad):
			pad.reset_pad()
	for wz in _wind_zones:
		if is_instance_valid(wz):
			wz.reset_zone()
	for bird in _birds:
		if is_instance_valid(bird):
			bird.reset_bird()
	for bell in _bells:
		if is_instance_valid(bell):
			bell.reset_bell()
	for wz_w in _water_zones:
		if is_instance_valid(wz_w):
			wz_w.reset_zone()
	for wp in _wing_pickups:
		if is_instance_valid(wp):
			wp.reset_pickup()
	for tz in _thermal_zones:
		if is_instance_valid(tz):
			tz.reset_zone()
	for gz in _gravity_zones:
		if is_instance_valid(gz):
			gz.reset_zone()
	for rope in _swing_ropes:
		if is_instance_valid(rope):
			rope.reset_rope()
	for gate in _laser_gates:
		if is_instance_valid(gate):
			gate.reset_gate()


func is_position_in_summit_zone(climber_pos: Vector2) -> bool:
	return (
		climber_pos.x >= -195.0
		and climber_pos.x <= 235.0
		and climber_pos.y <= summit_y - 12.0
		and climber_pos.y >= summit_y - 240.0
	)


func _prepare_sections() -> void:
	sections.clear()
	var specs: Array[Dictionary] = LevelSections.build_tower_sections()
	var cursor_y: float = START_FLOOR_Y
	for i in specs.size():
		var spec: Dictionary = specs[i].duplicate(true)
		var h: float = float(spec["height"])
		spec["index"] = i
		spec["y_bottom"] = cursor_y
		spec["y_top"] = cursor_y - h
		spec["spawn_pos"] = Vector2(float(spec.get("spawn_x", 0.0)), cursor_y - 40.0)
		sections.append(spec)
		cursor_y -= h
	summit_y = cursor_y


func _build_sky_and_mountains() -> void:
	var sky_top: float = summit_y - 900.0
	var sky_poly := Polygon2D.new()
	sky_poly.z_index = -30
	sky_poly.polygon = PackedVector2Array([
		Vector2(-1500.0, 420.0),
		Vector2(1500.0, 420.0),
		Vector2(1500.0, sky_top),
		Vector2(-1500.0, sky_top),
	])
	sky_poly.vertex_colors = PackedColorArray([
		Color("0f172a"),
		Color("0f172a"),
		Color("2a527a"),
		Color("2a527a"),
	])
	add_child(sky_poly)

	var summit_glow := Polygon2D.new()
	summit_glow.z_index = -29
	summit_glow.polygon = PackedVector2Array([
		Vector2(-1500.0, summit_y + 1100.0),
		Vector2(1500.0, summit_y + 1100.0),
		Vector2(1500.0, sky_top),
		Vector2(-1500.0, sky_top),
	])
	summit_glow.vertex_colors = PackedColorArray([
		Color(0.24, 0.42, 0.58, 0.0),
		Color(0.24, 0.42, 0.58, 0.0),
		Color(0.95, 0.68, 0.42, 0.42),
		Color(0.95, 0.68, 0.42, 0.42),
	])
	add_child(summit_glow)

	var far_range := Polygon2D.new()
	far_range.z_index = -25
	far_range.color = Color("172436")
	far_range.polygon = PackedVector2Array([
		Vector2(-1500.0, 420.0),
		Vector2(-1500.0, -500.0),
		Vector2(-1020.0, -1350.0),
		Vector2(-650.0, -780.0),
		Vector2(-300.0, -1950.0),
		Vector2(120.0, -1080.0),
		Vector2(560.0, -2100.0),
		Vector2(990.0, -1200.0),
		Vector2(1500.0, -1650.0),
		Vector2(1500.0, 420.0),
	])
	add_child(far_range)


func _build_biome_renderer() -> void:
	_biome_renderer = BiomeRenderer.new()
	_biome_renderer.name = "BiomeRenderer"
	add_child(_biome_renderer)
	_biome_renderer.setup(sections, summit_y, START_FLOOR_Y, PIXELS_PER_METER)


func _build_cliff_and_base() -> void:
	var cliff_pts := PackedVector2Array()
	var shadow_pts := PackedVector2Array()
	var left_edge_pts := PackedVector2Array()
	var right_edge_pts := PackedVector2Array()

	cliff_pts.append(Vector2(-360.0, 220.0))
	shadow_pts.append(Vector2(45.0, 220.0))
	left_edge_pts.append(Vector2(-360.0, START_FLOOR_Y))

	var step_count: int = maxi(24, sections.size() * 2)
	for s in range(1, step_count):
		var frac: float = float(s) / float(step_count)
		var y: float = lerpf(START_FLOOR_Y, summit_y, frac)
		var left_x: float = -365.0 + sin(float(s) * 1.9) * 28.0 + frac * 115.0
		var mid_x: float = 40.0 + cos(float(s) * 1.4) * 55.0
		cliff_pts.append(Vector2(left_x, y))
		shadow_pts.append(Vector2(mid_x, y))
		left_edge_pts.append(Vector2(left_x, y))

	cliff_pts.append(Vector2(-200.0, summit_y))
	cliff_pts.append(Vector2(240.0, summit_y))
	left_edge_pts.append(Vector2(-200.0, summit_y))
	right_edge_pts.append(Vector2(240.0, summit_y))
	shadow_pts.append(Vector2(115.0, summit_y))
	shadow_pts.append(Vector2(240.0, summit_y))

	for s in range(step_count - 1, 0, -1):
		var frac: float = float(s) / float(step_count)
		var y: float = lerpf(START_FLOOR_Y, summit_y, frac)
		var right_x: float = 365.0 + cos(float(s) * 1.7) * 28.0 - frac * 90.0
		cliff_pts.append(Vector2(right_x, y))
		shadow_pts.append(Vector2(right_x, y))
		right_edge_pts.append(Vector2(right_x, y))

	cliff_pts.append(Vector2(360.0, 220.0))
	shadow_pts.append(Vector2(360.0, 220.0))
	right_edge_pts.append(Vector2(360.0, START_FLOOR_Y))

	# Hand-painted vertically stacked cliff column sprites (Layer 2 of Disney Multiplane stack)
	var cliff_dark_tex: Texture2D = _load_world_texture(CLIFF_WALL_DARK_PATH)
	var cliff_canyon_tex: Texture2D = _load_world_texture(CLIFF_WALL_CANYON_PATH)
	var has_cliff_art: bool = cliff_dark_tex != null or cliff_canyon_tex != null

	# Semi-translucent cliff rock backing (hidden/softened when hand-painted cliff sprites are present)
	var cliff := Polygon2D.new()
	cliff.z_index = -11
	cliff.color = Color(0.14, 0.18, 0.25, 0.22 if has_cliff_art else 0.76)
	cliff.polygon = cliff_pts
	add_child(cliff)

	var shadow_facet := Polygon2D.new()
	shadow_facet.z_index = -11
	shadow_facet.color = Color(0.08, 0.11, 0.17, 0.12 if has_cliff_art else 0.46)
	shadow_facet.polygon = shadow_pts
	add_child(shadow_facet)

	if has_cliff_art:
		_build_painted_cliff_column(cliff_dark_tex, cliff_canyon_tex)

	for edge_pts in [left_edge_pts, right_edge_pts]:
		var rim := Line2D.new()
		rim.z_index = -8
		rim.width = 3.0
		rim.default_color = Color(0.75, 0.85, 0.96, 0.08 if has_cliff_art else 0.22)
		rim.points = edge_pts
		add_child(rim)

	# Start ground platform (warm illustrated comic earth + mossy grass ledge with ink outlines)
	var ground_visual := Polygon2D.new()
	ground_visual.z_index = -5
	ground_visual.color = Color("3a2d25")
	ground_visual.polygon = PackedVector2Array([
		Vector2(-950.0, START_FLOOR_Y),
		Vector2(950.0, START_FLOOR_Y),
		Vector2(950.0, 340.0),
		Vector2(-950.0, 340.0),
	])
	add_child(ground_visual)

	# Earth strata shadow band under the grass overhang
	var ground_shadow := Polygon2D.new()
	ground_shadow.z_index = -5
	ground_shadow.color = Color(0.10, 0.07, 0.05, 0.48)
	ground_shadow.polygon = PackedVector2Array([
		Vector2(-950.0, START_FLOOR_Y + 12.0),
		Vector2(950.0, START_FLOOR_Y + 12.0),
		Vector2(950.0, START_FLOOR_Y + 30.0),
		Vector2(-950.0, START_FLOOR_Y + 30.0),
	])
	add_child(ground_shadow)

	# Scalloped mossy grass cap
	var grass_pts := PackedVector2Array([Vector2(-950.0, START_FLOOR_Y), Vector2(950.0, START_FLOOR_Y)])
	var gx: float = 950.0
	while gx >= -950.0:
		var drop: float = 13.0 + 4.5 * sin(gx * 0.055) + 2.5 * cos(gx * 0.13)
		grass_pts.append(Vector2(gx, START_FLOOR_Y + drop))
		gx -= 28.0
	grass_pts.append(Vector2(-950.0, START_FLOOR_Y + 14.0))

	var grass_strip := Polygon2D.new()
	grass_strip.z_index = -4
	grass_strip.color = Color("4c7c48")
	grass_strip.polygon = grass_pts
	add_child(grass_strip)

	var grass_hi := Line2D.new()
	grass_hi.z_index = -4
	grass_hi.width = 4.0
	grass_hi.default_color = Color("7aa85c")
	grass_hi.points = PackedVector2Array([
		Vector2(-950.0, START_FLOOR_Y + 3.0),
		Vector2(950.0, START_FLOOR_Y + 3.0),
	])
	add_child(grass_hi)

	var grass_ink := Line2D.new()
	grass_ink.z_index = -3
	grass_ink.width = 3.6
	grass_ink.default_color = Color("1c1410")
	grass_ink.joint_mode = Line2D.LINE_JOINT_ROUND
	var grass_ink_pts := PackedVector2Array(grass_pts)
	grass_ink_pts.append(grass_pts[0])
	grass_ink.points = grass_ink_pts
	add_child(grass_ink)

	var floor_body := StaticBody2D.new()
	floor_body.name = "StartPlatform"
	floor_body.collision_layer = 1
	floor_body.collision_mask = 0
	var floor_col := CollisionShape2D.new()
	var floor_shape := RectangleShape2D.new()
	floor_shape.size = Vector2(1900.0, 120.0)
	floor_col.shape = floor_shape
	floor_col.position = Vector2(0.0, 60.0)
	floor_body.add_child(floor_col)

	# Arena side walls spanning entire tower height
	var wall_top: float = summit_y - 520.0
	var wall_height: float = START_FLOOR_Y + 200.0 - wall_top
	var wall_center_y: float = (wall_top + START_FLOOR_Y + 200.0) * 0.5
	for side_x in [-480.0, 480.0]:
		var wall_col := CollisionShape2D.new()
		var wall_shape := RectangleShape2D.new()
		wall_shape.size = Vector2(40.0, wall_height)
		wall_col.shape = wall_shape
		wall_col.position = Vector2(side_x, wall_center_y)
		floor_body.add_child(wall_col)

	add_child(floor_body)

	# Summit platform (one-way from below so player smoothly climbs onto top)
	var summit_cap := Polygon2D.new()
	summit_cap.z_index = -4
	summit_cap.color = Color("5c8d56")
	summit_cap.polygon = PackedVector2Array([
		Vector2(-200.0, summit_y),
		Vector2(240.0, summit_y),
		Vector2(240.0, summit_y + 18.0),
		Vector2(-200.0, summit_y + 18.0),
	])
	add_child(summit_cap)

	var summit_ink := Line2D.new()
	summit_ink.z_index = -3
	summit_ink.width = 3.5
	summit_ink.default_color = Color("1c1410")
	summit_ink.points = PackedVector2Array([
		Vector2(-200.0, summit_y),
		Vector2(240.0, summit_y),
		Vector2(240.0, summit_y + 18.0),
		Vector2(-200.0, summit_y + 18.0),
		Vector2(-200.0, summit_y),
	])
	add_child(summit_ink)

	var summit_body := StaticBody2D.new()
	summit_body.name = "SummitPlatform"
	summit_body.collision_layer = 1
	summit_body.collision_mask = 0
	var summit_col := CollisionShape2D.new()
	var summit_shape := RectangleShape2D.new()
	summit_shape.size = Vector2(440.0, 24.0)
	summit_col.shape = summit_shape
	summit_col.position = Vector2(20.0, summit_y + 12.0)
	summit_col.one_way_collision = true
	summit_col.one_way_collision_margin = 10.0
	summit_body.add_child(summit_col)
	add_child(summit_body)


func _build_sections_content() -> void:
	for sec in sections:
		var base_y: float = float(sec["y_bottom"])
		var accent: Color = sec["accent_color"] as Color
		var sec_idx: int = int(sec["index"])

		# Subtle colored stripe along left cliff edge marking Ebene boundary
		if sec_idx > 0:
			var sep_line := Line2D.new()
			sep_line.z_index = -7
			sep_line.width = 2.0
			sep_line.default_color = Color(accent, 0.24)
			sep_line.points = PackedVector2Array([
				Vector2(-350.0, base_y),
				Vector2(350.0, base_y),
			])
			add_child(sep_line)

		# Platforms (ONE_WAY ledges, SOLID overhangs, SLOPE deflectors)
		for plat in sec["platforms"]:
			_spawn_platform(plat, base_y, accent)

		# Spring pads
		for pad_spec in sec["spring_pads"]:
			var pad := SPRING_PAD_SCENE.instantiate() as SpringPad
			var pad_pos: Vector2 = (pad_spec["pos"] as Vector2) + Vector2(0.0, base_y)
			var launch_vel: Vector2 = pad_spec["launch_vel"] as Vector2
			var psize: Vector2 = pad_spec.get("size", Vector2(96.0, 22.0)) as Vector2
			pad.configure(pad_pos, launch_vel, psize)
			add_child(pad)
			_spring_pads.append(pad)

		# Wind zones
		var wind_specs_var: Variant = sec.get("wind_zones", [])
		if wind_specs_var is Array:
			for wz_item in wind_specs_var as Array:
				var wz_spec: Dictionary = wz_item as Dictionary
				var wz := WIND_ZONE_SCENE.instantiate() as WindZone
				var wz_pos: Vector2 = (wz_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var wz_size: Vector2 = wz_spec.get("size", Vector2(360.0, 220.0)) as Vector2
				var wz_force: Vector2 = wz_spec.get("force", Vector2(420.0, 0.0)) as Vector2
				var wz_period: float = float(wz_spec.get("period", 4.2))
				var wz_duration: float = float(wz_spec.get("duration", 1.8))
				wz.z_index = -3
				wz.configure(wz_pos, wz_size, wz_force, wz_period, wz_duration)
				add_child(wz)
				_wind_zones.append(wz)

		# Bumper pads
		var bumper_specs_var: Variant = sec.get("bumper_pads", [])
		if bumper_specs_var is Array:
			for bp_item in bumper_specs_var as Array:
				var bp_spec: Dictionary = bp_item as Dictionary
				var bp := BUMPER_PAD_SCENE.instantiate() as BumperPad
				var bp_pos: Vector2 = (bp_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var bp_radius: float = float(bp_spec.get("radius", 28.0))
				var bp_speed: float = float(bp_spec.get("bounce_speed", 640.0))
				bp.configure(bp_pos, bp_radius, bp_speed)
				add_child(bp)
				_bumper_pads.append(bp)

		# Hazard birds
		var bird_specs_var: Variant = sec.get("birds", [])
		if bird_specs_var is Array:
			for bird_item in bird_specs_var as Array:
				var bird_spec: Dictionary = bird_item as Dictionary
				var bird := HAZARD_BIRD_SCENE.instantiate() as HazardBird
				var bird_pos: Vector2 = (bird_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var bird_offset: Vector2 = bird_spec.get("patrol_offset", Vector2(260.0, 0.0)) as Vector2
				var bird_speed: float = float(bird_spec.get("speed", 1.4))
				var bird_kb: float = float(bird_spec.get("knockback_speed", 460.0))
				bird.z_index = 4
				bird.configure(bird_pos, bird_offset, bird_speed, bird_kb)
				add_child(bird)
				_birds.append(bird)

		# Interactive bells
		var bell_specs_var: Variant = sec.get("bells", [])
		if bell_specs_var is Array:
			for bell_item in bell_specs_var as Array:
				var bell_spec: Dictionary = bell_item as Dictionary
				var bell := CLIMB_BELL_SCENE.instantiate() as ClimbBell
				var bell_pos: Vector2 = (bell_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var bell_label: String = str(bell_spec.get("label", "BELL"))
				var bell_cp: bool = bool(bell_spec.get("is_checkpoint", false))
				bell.z_index = 2
				bell.configure(bell_pos, bell_label, bell_cp, sec_idx)
				add_child(bell)
				_bells.append(bell)

		# Water zones
		var water_specs_var: Variant = sec.get("water_zones", [])
		if water_specs_var is Array:
			for w_item in water_specs_var as Array:
				var w_spec: Dictionary = w_item as Dictionary
				var wz_w := WATER_ZONE_SCENE.instantiate() as WaterZone
				var w_pos: Vector2 = (w_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var w_size: Vector2 = w_spec.get("size", Vector2(400.0, 420.0)) as Vector2
				var w_cur: Vector2 = w_spec.get("current", Vector2.ZERO) as Vector2
				var w_grav: float = float(w_spec.get("water_gravity", 145.0))
				var w_bubble: bool = bool(w_spec.get("is_bubble", false))
				wz_w.configure(w_pos, w_size, w_cur, w_grav, w_bubble)
				add_child(wz_w)
				_water_zones.append(wz_w)

		# Thermal updraft zones
		var thermal_specs_var: Variant = sec.get("thermal_zones", [])
		if thermal_specs_var is Array:
			for t_item in thermal_specs_var as Array:
				var t_spec: Dictionary = t_item as Dictionary
				var tz := THERMAL_ZONE_SCENE.instantiate() as ThermalZone
				var t_pos: Vector2 = (t_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var t_size: Vector2 = t_spec.get("size", Vector2(180.0, 420.0)) as Vector2
				var t_force: float = float(t_spec.get("updraft_force", 560.0))
				var t_bonus: float = float(t_spec.get("glide_bonus", 1.85))
				tz.configure(t_pos, t_size, t_force, t_bonus)
				add_child(tz)
				_thermal_zones.append(tz)

		# Gravity zones (Low-G)
		var grav_specs_var: Variant = sec.get("gravity_zones", [])
		if grav_specs_var is Array:
			for g_item in grav_specs_var as Array:
				var g_spec: Dictionary = g_item as Dictionary
				var gz := GRAVITY_ZONE_SCENE.instantiate() as GravityZone
				var g_pos: Vector2 = (g_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var g_size: Vector2 = g_spec.get("size", Vector2(920.0, 1740.0)) as Vector2
				var g_scale: float = float(g_spec.get("gravity_scale", 0.18))
				var g_drag: float = float(g_spec.get("air_drag", 0.18))
				gz.configure(g_pos, g_size, g_scale, g_drag)
				add_child(gz)
				_gravity_zones.append(gz)

		# Wing pickups
		var wing_specs_var: Variant = sec.get("wing_pickups", [])
		if wing_specs_var is Array:
			var sec_y_top: float = float(sec["y_top"])
			for wp_item in wing_specs_var as Array:
				var wp_spec: Dictionary = wp_item as Dictionary
				var wp := WING_PICKUP_SCENE.instantiate() as WingPickup
				var wp_pos: Vector2 = (wp_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var wp_stam: float = float(wp_spec.get("max_stamina", 100.0))
				var wp_ymin: float = (base_y + float(wp_spec["valid_y_min"])) if wp_spec.has("valid_y_min") else (sec_y_top - 140.0)
				var wp_ymax: float = (base_y + float(wp_spec["valid_y_max"])) if wp_spec.has("valid_y_max") else (base_y + 160.0)
				wp.configure(wp_pos, wp_stam, wp_ymin, wp_ymax)
				add_child(wp)
				_wing_pickups.append(wp)

		# Swing ropes
		var rope_specs_var: Variant = sec.get("swing_ropes", [])
		if rope_specs_var is Array:
			for r_item in rope_specs_var as Array:
				var r_spec: Dictionary = r_item as Dictionary
				var rope := SWING_ROPE_SCENE.instantiate() as SwingRope
				var r_pos: Vector2 = (r_spec["pos"] as Vector2) + Vector2(0.0, base_y)
				var r_len: float = float(r_spec.get("length", 145.0))
				var r_ang: float = float(r_spec.get("max_angle", 1.25))
				var r_rad: float = float(r_spec.get("grab_radius", 30.0))
				rope.configure(r_pos, r_len, r_ang, r_rad)
				add_child(rope)
				_swing_ropes.append(rope)

		# Laser gates
		var laser_specs_var: Variant = sec.get("laser_gates", [])
		if laser_specs_var is Array:
			for l_item in laser_specs_var as Array:
				var l_spec: Dictionary = l_item as Dictionary
				var gate := LASER_GATE_SCENE.instantiate() as LaserGate
				var l_start: Vector2 = (l_spec["start"] as Vector2) + Vector2(0.0, base_y)
				var l_end: Vector2 = (l_spec["end"] as Vector2) + Vector2(0.0, base_y)
				var l_period: float = float(l_spec.get("period", 3.2))
				var l_on: float = float(l_spec.get("on_duration", 1.15))
				var l_phase: float = float(l_spec.get("phase", 0.0))
				var l_kb: float = float(l_spec.get("knockback", 560.0))
				gate.configure(l_start, l_end, l_period, l_on, l_phase, l_kb)
				add_child(gate)
				_laser_gates.append(gate)

		# Holds (+ visible track lines for MOVING, ORBIT, and COUNTERWEIGHT pairs)
		var cw_pairs: Dictionary = {}
		for hold_spec in sec["holds"]:
			var world_pos: Vector2 = (hold_spec["pos"] as Vector2) + Vector2(0.0, base_y)
			var h_size: ClimbHold.HoldSize = hold_spec["size"]
			var h_type: ClimbHold.HoldType = hold_spec["type"]
			var extra_var: Variant = hold_spec.get("extra", {})
			var extra: Dictionary = extra_var as Dictionary if extra_var is Dictionary else {}

			if h_type == ClimbHold.HoldType.MOVING and extra.has("move_offset"):
				var offset: Vector2 = extra["move_offset"] as Vector2
				_build_moving_rail(world_pos, world_pos + offset)

			var hold := HOLD_SCENE.instantiate() as ClimbHold
			hold.configure(world_pos, h_size, h_type, extra)
			if h_type == ClimbHold.HoldType.ORBIT and hold.orbit_radius > 0.0:
				_build_orbit_track(hold.get_orbit_center(), hold.orbit_radius)
			add_child(hold)
			_holds.append(hold)

			if h_type == ClimbHold.HoldType.COUNTERWEIGHT and not hold.pair_id.is_empty():
				if cw_pairs.has(hold.pair_id):
					var partner := cw_pairs[hold.pair_id] as ClimbHold
					if is_instance_valid(partner):
						hold.cw_partner = partner
						partner.cw_partner = hold
						_build_counterweight_pulley(partner, hold)
				else:
					cw_pairs[hold.pair_id] = hold


func _spawn_platform(plat: Dictionary, base_y: float, accent: Color) -> void:
	var kind: String = str(plat["kind"])
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0
	var ink_col := Color("1b1410")

	if kind == "SLOPE":
		var local_pts: PackedVector2Array = plat["points"]
		var world_pts := PackedVector2Array()
		var shadow_pts := PackedVector2Array()
		for p in local_pts:
			var wp: Vector2 = p + Vector2(0.0, base_y)
			world_pts.append(wp)
			shadow_pts.append(wp + Vector2(6.0, 9.0))

		var drop_shadow := Polygon2D.new()
		drop_shadow.z_index = -6
		drop_shadow.color = Color(0.05, 0.03, 0.02, 0.36)
		drop_shadow.polygon = shadow_pts
		add_child(drop_shadow)

		var poly := Polygon2D.new()
		poly.z_index = -5
		poly.color = Color("52463d").lerp(accent, 0.10)
		poly.polygon = world_pts
		add_child(poly)

		# Highlight along top-most edge
		if world_pts.size() >= 2:
			var top_hi := Line2D.new()
			top_hi.z_index = -4
			top_hi.width = 4.0
			top_hi.default_color = Color("8b7d6b").lerp(accent, 0.25)
			top_hi.points = PackedVector2Array([world_pts[0] + Vector2(0.0, 2.5), world_pts[1] + Vector2(0.0, 2.5)])
			add_child(top_hi)

		var border := Line2D.new()
		border.z_index = -4
		border.width = 3.6
		border.joint_mode = Line2D.LINE_JOINT_ROUND
		border.default_color = ink_col
		var border_pts := PackedVector2Array(world_pts)
		border_pts.append(world_pts[0])
		border.points = border_pts
		add_child(border)

		var col_poly := CollisionPolygon2D.new()
		col_poly.polygon = world_pts
		body.add_child(col_poly)
		add_child(body)
		return

	var world_center: Vector2 = (plat["pos"] as Vector2) + Vector2(0.0, base_y)
	var psize: Vector2 = plat["size"] as Vector2
	var half: Vector2 = psize * 0.5

	if kind == "ONE_WAY":
		var shadow := Polygon2D.new()
		shadow.z_index = -5
		shadow.color = Color(0.05, 0.03, 0.02, 0.36)
		shadow.polygon = PackedVector2Array([
			world_center + Vector2(-half.x + 5.0, 6.0),
			world_center + Vector2(half.x + 5.0, 6.0),
			world_center + Vector2(half.x + 5.0, psize.y + 6.0),
			world_center + Vector2(-half.x + 5.0, psize.y + 6.0),
		])
		add_child(shadow)

		var visual := Polygon2D.new()
		visual.z_index = -4
		visual.color = Color("644e3c")
		visual.polygon = PackedVector2Array([
			world_center + Vector2(-half.x, 0.0),
			world_center + Vector2(half.x, 0.0),
			world_center + Vector2(half.x, psize.y),
			world_center + Vector2(-half.x, psize.y),
		])
		add_child(visual)

		# Moss / warm wood top highlight band
		var top_trim := Line2D.new()
		top_trim.z_index = -3
		top_trim.width = 5.0
		top_trim.default_color = Color("769454").lerp(accent, 0.28)
		top_trim.points = PackedVector2Array([
			world_center + Vector2(-half.x + 2.0, 3.0),
			world_center + Vector2(half.x - 2.0, 3.0),
		])
		add_child(top_trim)

		var ledge_ink := Line2D.new()
		ledge_ink.z_index = -3
		ledge_ink.width = 3.4
		ledge_ink.joint_mode = Line2D.LINE_JOINT_ROUND
		ledge_ink.default_color = ink_col
		ledge_ink.points = PackedVector2Array([
			world_center + Vector2(-half.x, 0.0),
			world_center + Vector2(half.x, 0.0),
			world_center + Vector2(half.x, psize.y),
			world_center + Vector2(-half.x, psize.y),
			world_center + Vector2(-half.x, 0.0),
		])
		add_child(ledge_ink)

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = psize
		col.shape = rect
		col.position = world_center + Vector2(0.0, half.y)
		col.one_way_collision = true
		col.one_way_collision_margin = 10.0
		body.add_child(col)
	else: # SOLID overhang block
		var solid_shadow := Polygon2D.new()
		solid_shadow.z_index = -6
		solid_shadow.color = Color(0.05, 0.03, 0.02, 0.38)
		solid_shadow.polygon = PackedVector2Array([
			world_center + Vector2(-half.x + 6.0, -half.y + 8.0),
			world_center + Vector2(half.x + 6.0, -half.y + 8.0),
			world_center + Vector2(half.x + 6.0, half.y + 8.0),
			world_center + Vector2(-half.x + 6.0, half.y + 8.0),
		])
		add_child(solid_shadow)

		var solid_visual := Polygon2D.new()
		solid_visual.z_index = -5
		solid_visual.color = Color("4d423a").lerp(accent, 0.08)
		solid_visual.polygon = PackedVector2Array([
			world_center + Vector2(-half.x, -half.y),
			world_center + Vector2(half.x, -half.y),
			world_center + Vector2(half.x, half.y),
			world_center + Vector2(-half.x, half.y),
		])
		add_child(solid_visual)

		var top_bevel := Line2D.new()
		top_bevel.z_index = -4
		top_bevel.width = 4.5
		top_bevel.default_color = Color("7b6e62").lerp(accent, 0.16)
		top_bevel.points = PackedVector2Array([
			world_center + Vector2(-half.x + 3.0, -half.y + 3.0),
			world_center + Vector2(half.x - 3.0, -half.y + 3.0),
		])
		add_child(top_bevel)

		var outline := Line2D.new()
		outline.z_index = -4
		outline.width = 3.8
		outline.joint_mode = Line2D.LINE_JOINT_ROUND
		outline.default_color = ink_col
		outline.points = PackedVector2Array([
			world_center + Vector2(-half.x, -half.y),
			world_center + Vector2(half.x, -half.y),
			world_center + Vector2(half.x, half.y),
			world_center + Vector2(-half.x, half.y),
			world_center + Vector2(-half.x, -half.y),
		])
		add_child(outline)

		var col_s := CollisionShape2D.new()
		var rect_s := RectangleShape2D.new()
		rect_s.size = psize
		col_s.shape = rect_s
		col_s.position = world_center
		body.add_child(col_s)

	add_child(body)


func _build_moving_rail(start_pos: Vector2, end_pos: Vector2) -> void:
	var rail_ink := Line2D.new()
	rail_ink.z_index = -7
	rail_ink.width = 11.0
	rail_ink.default_color = Color("1b1410")
	rail_ink.begin_cap_mode = Line2D.LINE_CAP_ROUND
	rail_ink.end_cap_mode = Line2D.LINE_CAP_ROUND
	rail_ink.points = PackedVector2Array([start_pos, end_pos])
	add_child(rail_ink)

	var rail_bg := Line2D.new()
	rail_bg.z_index = -6
	rail_bg.width = 6.5
	rail_bg.default_color = Color("4c4266")
	rail_bg.begin_cap_mode = Line2D.LINE_CAP_ROUND
	rail_bg.end_cap_mode = Line2D.LINE_CAP_ROUND
	rail_bg.points = PackedVector2Array([start_pos, end_pos])
	add_child(rail_bg)

	var rail_fg := Line2D.new()
	rail_fg.z_index = -5
	rail_fg.width = 2.4
	rail_fg.default_color = Color(0.82, 0.78, 0.98, 0.65)
	rail_fg.points = PackedVector2Array([start_pos, end_pos])
	add_child(rail_fg)


func _build_orbit_track(center: Vector2, radius: float) -> void:
	var ring_pts := PackedVector2Array()
	var segs: int = 40
	for i in range(segs + 1):
		var a: float = (TAU * float(i)) / float(segs)
		ring_pts.append(center + Vector2(cos(a) * radius, sin(a) * radius))

	var track_ink := Line2D.new()
	track_ink.z_index = -7
	track_ink.width = 11.0
	track_ink.default_color = Color("1b1410")
	track_ink.points = ring_pts
	add_child(track_ink)

	var track_bg := Line2D.new()
	track_bg.z_index = -6
	track_bg.width = 6.5
	track_bg.default_color = Color("5a343b")
	track_bg.points = ring_pts
	add_child(track_bg)

	var track_fg := Line2D.new()
	track_fg.z_index = -5
	track_fg.width = 2.4
	track_fg.default_color = Color(0.96, 0.62, 0.68, 0.65)
	track_fg.points = ring_pts
	add_child(track_fg)

	# Structural cross spokes connecting hub axle to gear ring
	for spoke_idx in range(4):
		var ang: float = float(spoke_idx) * (PI * 0.5)
		var spoke_dir := Vector2(cos(ang), sin(ang))
		var spoke := Line2D.new()
		spoke.z_index = -6
		spoke.width = 3.2
		spoke.default_color = Color(0.24, 0.18, 0.16, 0.55)
		spoke.points = PackedVector2Array([center, center + spoke_dir * radius])
		add_child(spoke)

	# Center hub axle housing + brass bolt with ink border
	var hub_ink := Polygon2D.new()
	hub_ink.z_index = -7
	hub_ink.color = Color("1b1410")
	hub_ink.polygon = _make_circle_polygon(center, 18.0, 16)
	add_child(hub_ink)

	var hub_outer := Polygon2D.new()
	hub_outer.z_index = -6
	hub_outer.color = Color("524a44")
	hub_outer.polygon = _make_circle_polygon(center, 14.5, 16)
	add_child(hub_outer)

	var hub_inner := Polygon2D.new()
	hub_inner.z_index = -5
	hub_inner.color = Color("eab308")
	hub_inner.polygon = _make_circle_polygon(center, 7.0, 12)
	add_child(hub_inner)


func _build_counterweight_pulley(a: ClimbHold, b: ClimbHold) -> void:
	var pa: Vector2 = a.get_origin_pos()
	var pb: Vector2 = b.get_origin_pos()
	var pulley_y: float = minf(pa.y, pb.y) - maxf(a.cw_travel, b.cw_travel) - 36.0

	var cable := Line2D.new()
	cable.z_index = -5
	cable.width = 2.8
	cable.default_color = Color("eab308")
	cable.points = PackedVector2Array([
		pa,
		Vector2(pa.x, pulley_y),
		Vector2(pb.x, pulley_y),
		pb,
	])
	add_child(cable)
	_cw_cables.append({
		"line": cable,
		"a": a,
		"b": b,
		"pulley_y": pulley_y,
	})

	for px in [pa.x, pb.x]:
		var wheel_outer := Polygon2D.new()
		wheel_outer.z_index = -4
		wheel_outer.color = Color("475569")
		wheel_outer.polygon = _make_circle_polygon(Vector2(px, pulley_y), 11.0, 14)
		add_child(wheel_outer)
		var wheel_hub := Polygon2D.new()
		wheel_hub.z_index = -3
		wheel_hub.color = Color("facc15")
		wheel_hub.polygon = _make_circle_polygon(Vector2(px, pulley_y), 4.5, 10)
		add_child(wheel_hub)


func _make_circle_polygon(center: Vector2, radius: float, segs: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	pts.resize(segs)
	for i in range(segs):
		var a: float = (TAU * float(i)) / float(segs)
		pts[i] = center + Vector2(cos(a) * radius, sin(a) * radius)
	return pts


func _build_altitude_markers() -> void:
	var max_m: int = int(ceil(get_summit_height_meters()))
	for meters in range(5, max_m + 5, 5):
		var marker_y: float = START_FLOOR_Y - float(meters) * PIXELS_PER_METER
		if marker_y < summit_y - 20.0:
			break
		var tick_ink := Line2D.new()
		tick_ink.z_index = -7
		tick_ink.width = 4.6
		tick_ink.default_color = Color(0.11, 0.08, 0.06, 0.55)
		tick_ink.begin_cap_mode = Line2D.LINE_CAP_ROUND
		tick_ink.end_cap_mode = Line2D.LINE_CAP_ROUND
		tick_ink.points = PackedVector2Array([
			Vector2(-355.0, marker_y),
			Vector2(-315.0, marker_y),
		])
		add_child(tick_ink)

		var tick := Line2D.new()
		tick.z_index = -6
		tick.width = 2.2
		tick.default_color = Color(0.96, 0.90, 0.76, 0.55)
		tick.begin_cap_mode = Line2D.LINE_CAP_ROUND
		tick.end_cap_mode = Line2D.LINE_CAP_ROUND
		tick.points = PackedVector2Array([
			Vector2(-355.0, marker_y),
			Vector2(-315.0, marker_y),
		])
		add_child(tick)

		var lbl := Label.new()
		lbl.text = "%d m" % meters
		lbl.position = Vector2(-426.0, marker_y - 12.0)
		lbl.add_theme_font_size_override("font_size", 15)
		lbl.add_theme_color_override("font_color", Color("f7ecd2"))
		lbl.add_theme_color_override("font_outline_color", Color("1c1410"))
		lbl.add_theme_constant_override("outline_size", 4)
		add_child(lbl)


func _build_summit_flag_and_zone() -> void:
	var pole_ink := Line2D.new()
	pole_ink.z_index = -4
	pole_ink.width = 9.0
	pole_ink.default_color = Color("1b1410")
	pole_ink.begin_cap_mode = Line2D.LINE_CAP_ROUND
	pole_ink.end_cap_mode = Line2D.LINE_CAP_ROUND
	pole_ink.points = PackedVector2Array([
		Vector2(115.0, summit_y),
		Vector2(115.0, summit_y - 135.0),
	])
	add_child(pole_ink)

	var pole := Line2D.new()
	pole.z_index = -3
	pole.width = 5.0
	pole.default_color = Color("d6c3a5")
	pole.points = PackedVector2Array([
		Vector2(115.0, summit_y),
		Vector2(115.0, summit_y - 135.0),
	])
	add_child(pole)

	var flag_pts := PackedVector2Array([
		Vector2(117.0, summit_y - 132.0),
		Vector2(204.0, summit_y - 108.0),
		Vector2(117.0, summit_y - 84.0),
	])
	var flag := Polygon2D.new()
	flag.z_index = -2
	flag.color = Color("f59e0b")
	flag.polygon = flag_pts
	add_child(flag)

	var flag_ink := Line2D.new()
	flag_ink.z_index = -1
	flag_ink.width = 3.2
	flag_ink.joint_mode = Line2D.LINE_JOINT_ROUND
	flag_ink.default_color = Color("1b1410")
	var flag_border := PackedVector2Array(flag_pts)
	flag_border.append(flag_pts[0])
	flag_ink.points = flag_border
	add_child(flag_ink)

	var summit_label := Label.new()
	summit_label.text = "SUMMIT · %.0f m" % get_summit_height_meters()
	summit_label.position = Vector2(-60.0, summit_y - 48.0)
	summit_label.add_theme_font_size_override("font_size", 18)
	summit_label.add_theme_color_override("font_color", Color("fef08a"))
	summit_label.add_theme_color_override("font_outline_color", Color("1c1410"))
	summit_label.add_theme_constant_override("outline_size", 5)
	add_child(summit_label)

	var zone := Area2D.new()
	zone.name = "SummitZone"
	zone.collision_layer = 0
	zone.collision_mask = 1
	zone.monitoring = true
	zone.monitorable = false
	var zone_col := CollisionShape2D.new()
	var zone_shape := RectangleShape2D.new()
	zone_shape.size = Vector2(430.0, 210.0)
	zone_col.shape = zone_shape
	zone_col.position = Vector2(20.0, summit_y - 110.0)
	zone.add_child(zone_col)
	zone.body_entered.connect(_on_summit_zone_body_entered)
	add_child(zone)


func _on_summit_zone_body_entered(body: Node2D) -> void:
	if _summit_triggered:
		return
	if body is Climber:
		_summit_triggered = true
		summit_reached.emit()


func _load_world_texture(res_path: String) -> Texture2D:
	if ResourceLoader.exists(res_path):
		var res: Resource = load(res_path)
		if res is Texture2D:
			return res as Texture2D
	var abs_path: String = ProjectSettings.globalize_path(res_path)
	if FileAccess.file_exists(abs_path):
		var img := Image.new()
		if img.load(abs_path) == OK:
			return ImageTexture.create_from_image(img)
	return null


func _build_painted_cliff_column(dark_tex: Texture2D, canyon_tex: Texture2D) -> void:
	var holder := Node2D.new()
	holder.name = "PaintedCliffColumn"
	holder.z_index = -10
	add_child(holder)

	var feather_shader := Shader.new()
	feather_shader.code = """
shader_type canvas_item;

uniform float bottom_fade : hint_range(0.0, 0.35) = 0.17;
uniform float wave_seed : hint_range(0.0, 100.0) = 0.0;

void fragment() {
	vec4 col = COLOR;
	if (bottom_fade > 0.001) {
		float wave = sin(UV.x * 15.0 + wave_seed) * 0.024 + sin(UV.x * 34.0 - wave_seed * 1.4) * 0.011;
		float edge_start = 1.0 - bottom_fade + wave;
		float edge_end = 0.985 + wave * 0.35;
		col.a *= 1.0 - smoothstep(edge_start, edge_end, UV.y);
	}
	COLOR = col;
}
"""

	var total_span: float = maxf(1.0, START_FLOOR_Y - summit_y)
	var seg_h: float = 1040.0
	var overlap: float = 185.0
	var step_h: float = seg_h - overlap
	var cursor_bottom: float = START_FLOOR_Y + 48.0
	var seg_idx: int = 0

	while cursor_bottom > summit_y + 24.0:
		var seg_top: float = cursor_bottom - seg_h
		var actual_h: float = seg_h
		var clipped_top: bool = false
		if seg_top < summit_y:
			seg_top = summit_y
			actual_h = cursor_bottom - seg_top
			clipped_top = true
		if actual_h < 40.0:
			break
		var center_y: float = (cursor_bottom + seg_top) * 0.5
		var height_frac: float = clampf((START_FLOOR_Y - center_y) / total_span, 0.0, 1.0)
		var sec: Dictionary = get_section_for_y(center_y)
		var biome_id: String = str(sec.get("biome", "")).to_lower()
		var use_canyon: bool = (
			biome_id == "canyon"
			or biome_id == "honeycomb"
			or biome_id == "foundry"
			or biome_id == "volcano"
		)
		var tex: Texture2D = canyon_tex if (use_canyon and canyon_tex != null) else (dark_tex if dark_tex != null else canyon_tex)
		if tex == null:
			break

		var tsz: Vector2 = tex.get_size()
		var target_w: float = lerpf(780.0, 500.0, height_frac)
		var sp := Sprite2D.new()
		sp.texture = tex
		sp.position = Vector2(0.0, center_y)
		sp.flip_h = (seg_idx % 2 == 1)
		if clipped_top and actual_h < seg_h:
			# Crop cleanly from the bottom of the texture so top stops right at summit_y without squishing rock art
			var keep_frac: float = clampf(actual_h / seg_h, 0.05, 1.0)
			var crop_h: float = tsz.y * keep_frac
			sp.region_enabled = true
			sp.region_rect = Rect2(0.0, tsz.y - crop_h, tsz.x, crop_h)
			sp.scale = Vector2(target_w / maxf(1.0, tsz.x), actual_h / maxf(1.0, crop_h))
		else:
			sp.scale = Vector2(target_w / maxf(1.0, tsz.x), actual_h / maxf(1.0, tsz.y))

		if seg_idx > 0:
			var mat := ShaderMaterial.new()
			mat.shader = feather_shader
			var fade_ratio: float = clampf((overlap * 0.92) / seg_h, 0.08, 0.34)
			mat.set_shader_parameter("bottom_fade", fade_ratio)
			mat.set_shader_parameter("wave_seed", float(seg_idx) * 2.71)
			sp.material = mat

		# Subtle biome harmony tint while keeping rock slightly subdued so holds pop
		var tint := Color(0.86, 0.85, 0.84, 1.0)
		match biome_id:
			"glacier":
				tint = Color(0.76, 0.88, 0.96, 1.0)
			"storm_spire", "gale_ridge":
				tint = Color(0.76, 0.82, 0.90, 1.0)
			"volcano", "foundry":
				tint = Color(0.92, 0.78, 0.72, 1.0)
			"astral", "chronos", "apex":
				tint = Color(0.78, 0.76, 0.92, 1.0)
			"aqueduct", "geyser":
				tint = Color(0.76, 0.88, 0.88, 1.0)
		sp.modulate = tint
		holder.add_child(sp)

		if clipped_top:
			break
		cursor_bottom -= step_h
		seg_idx += 1
