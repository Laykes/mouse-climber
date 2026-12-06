class_name ClimbingWorld
extends Node2D

## Modular vertical climbing tower built from Skill-Check Ebenen in LevelSections.
## Builds background biomes, cliff geometry, platforms, overhangs, slopes, rails, holds,
## spring pads, wind zones, bumper pads, hazard birds, and interactive bells.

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

var summit_y: float = -4560.0
var sections: Array[Dictionary] = []

var _holds: Array[ClimbHold] = []
var _spring_pads: Array[SpringPad] = []
var _wind_zones: Array[WindZone] = []
var _bumper_pads: Array[BumperPad] = []
var _birds: Array[HazardBird] = []
var _bells: Array[ClimbBell] = []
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


func get_biome_renderer() -> BiomeRenderer:
	return _biome_renderer


func compute_wind_at(pos: Vector2) -> Vector2:
	var total_wind := Vector2.ZERO
	for wz in _wind_zones:
		if is_instance_valid(wz) and wz.contains_point(pos):
			total_wind += wz.get_current_wind_force()
	return total_wind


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

	var step_count: int = 20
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

	# Semi-translucent cliff rock so BiomeRenderer (-12) tints each biome while holds stay high-contrast
	var cliff := Polygon2D.new()
	cliff.z_index = -10
	cliff.color = Color(0.14, 0.18, 0.25, 0.76)
	cliff.polygon = cliff_pts
	add_child(cliff)

	var shadow_facet := Polygon2D.new()
	shadow_facet.z_index = -9
	shadow_facet.color = Color(0.08, 0.11, 0.17, 0.46)
	shadow_facet.polygon = shadow_pts
	add_child(shadow_facet)

	for edge_pts in [left_edge_pts, right_edge_pts]:
		var rim := Line2D.new()
		rim.z_index = -8
		rim.width = 3.0
		rim.default_color = Color(0.75, 0.85, 0.96, 0.22)
		rim.points = edge_pts
		add_child(rim)

	# Start ground platform
	var ground_visual := Polygon2D.new()
	ground_visual.z_index = -5
	ground_visual.color = Color("28313e")
	ground_visual.polygon = PackedVector2Array([
		Vector2(-950.0, START_FLOOR_Y),
		Vector2(950.0, START_FLOOR_Y),
		Vector2(950.0, 340.0),
		Vector2(-950.0, 340.0),
	])
	add_child(ground_visual)

	var grass_strip := Polygon2D.new()
	grass_strip.z_index = -4
	grass_strip.color = Color("3a7d5c")
	grass_strip.polygon = PackedVector2Array([
		Vector2(-950.0, START_FLOOR_Y),
		Vector2(950.0, START_FLOOR_Y),
		Vector2(950.0, 14.0),
		Vector2(-950.0, 14.0),
	])
	add_child(grass_strip)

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
	summit_cap.color = Color("5c9e72")
	summit_cap.polygon = PackedVector2Array([
		Vector2(-200.0, summit_y),
		Vector2(240.0, summit_y),
		Vector2(240.0, summit_y + 18.0),
		Vector2(-200.0, summit_y + 18.0),
	])
	add_child(summit_cap)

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

		# Holds (+ visible track lines for MOVING and ORBIT holds)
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


func _spawn_platform(plat: Dictionary, base_y: float, accent: Color) -> void:
	var kind: String = str(plat["kind"])
	var body := StaticBody2D.new()
	body.collision_layer = 1
	body.collision_mask = 0

	if kind == "SLOPE":
		var local_pts: PackedVector2Array = plat["points"]
		var world_pts := PackedVector2Array()
		for p in local_pts:
			world_pts.append(p + Vector2(0.0, base_y))

		var poly := Polygon2D.new()
		poly.z_index = -5
		poly.color = Color("3b4659")
		poly.polygon = world_pts
		add_child(poly)

		var border := Line2D.new()
		border.z_index = -4
		border.width = 3.0
		border.default_color = Color(accent, 0.55)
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
		var visual := Polygon2D.new()
		visual.z_index = -4
		visual.color = Color("475569")
		visual.polygon = PackedVector2Array([
			world_center + Vector2(-half.x, 0.0),
			world_center + Vector2(half.x, 0.0),
			world_center + Vector2(half.x, psize.y),
			world_center + Vector2(-half.x, psize.y),
		])
		add_child(visual)

		var top_trim := Line2D.new()
		top_trim.z_index = -3
		top_trim.width = 4.0
		top_trim.default_color = Color(accent, 0.88)
		top_trim.points = PackedVector2Array([
			world_center + Vector2(-half.x, 1.0),
			world_center + Vector2(half.x, 1.0),
		])
		add_child(top_trim)

		var col := CollisionShape2D.new()
		var rect := RectangleShape2D.new()
		rect.size = psize
		col.shape = rect
		col.position = world_center + Vector2(0.0, half.y)
		col.one_way_collision = true
		col.one_way_collision_margin = 10.0
		body.add_child(col)
	else: # SOLID overhang block
		var solid_visual := Polygon2D.new()
		solid_visual.z_index = -5
		solid_visual.color = Color("364152")
		solid_visual.polygon = PackedVector2Array([
			world_center + Vector2(-half.x, -half.y),
			world_center + Vector2(half.x, -half.y),
			world_center + Vector2(half.x, half.y),
			world_center + Vector2(-half.x, half.y),
		])
		add_child(solid_visual)

		var outline := Line2D.new()
		outline.z_index = -4
		outline.width = 3.0
		outline.default_color = Color("1e293b")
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
	var rail_bg := Line2D.new()
	rail_bg.z_index = -6
	rail_bg.width = 7.0
	rail_bg.default_color = Color("1e1b4b")
	rail_bg.begin_cap_mode = Line2D.LINE_CAP_ROUND
	rail_bg.end_cap_mode = Line2D.LINE_CAP_ROUND
	rail_bg.points = PackedVector2Array([start_pos, end_pos])
	add_child(rail_bg)

	var rail_fg := Line2D.new()
	rail_fg.z_index = -5
	rail_fg.width = 2.5
	rail_fg.default_color = Color(0.65, 0.58, 0.98, 0.55)
	rail_fg.points = PackedVector2Array([start_pos, end_pos])
	add_child(rail_fg)


func _build_orbit_track(center: Vector2, radius: float) -> void:
	var ring_pts := PackedVector2Array()
	var segs: int = 40
	for i in range(segs + 1):
		var a: float = (TAU * float(i)) / float(segs)
		ring_pts.append(center + Vector2(cos(a) * radius, sin(a) * radius))

	var track_bg := Line2D.new()
	track_bg.z_index = -6
	track_bg.width = 7.0
	track_bg.default_color = Color("2b1220")
	track_bg.points = ring_pts
	add_child(track_bg)

	var track_fg := Line2D.new()
	track_fg.z_index = -5
	track_fg.width = 2.5
	track_fg.default_color = Color(0.96, 0.45, 0.56, 0.58)
	track_fg.points = ring_pts
	add_child(track_fg)

	# Structural cross spokes connecting hub axle to gear ring
	for spoke_idx in range(4):
		var ang: float = float(spoke_idx) * (PI * 0.5)
		var spoke_dir := Vector2(cos(ang), sin(ang))
		var spoke := Line2D.new()
		spoke.z_index = -6
		spoke.width = 3.0
		spoke.default_color = Color(0.58, 0.44, 0.48, 0.35)
		spoke.points = PackedVector2Array([center, center + spoke_dir * radius])
		add_child(spoke)

	# Center hub axle housing + brass bolt
	var hub_outer := Polygon2D.new()
	hub_outer.z_index = -6
	hub_outer.color = Color("334155")
	hub_outer.polygon = _make_circle_polygon(center, 15.0, 16)
	add_child(hub_outer)

	var hub_inner := Polygon2D.new()
	hub_inner.z_index = -5
	hub_inner.color = Color("eab308")
	hub_inner.polygon = _make_circle_polygon(center, 7.0, 12)
	add_child(hub_inner)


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
		var tick := Line2D.new()
		tick.z_index = -6
		tick.width = 2.0
		tick.default_color = Color(0.85, 0.90, 0.96, 0.25)
		tick.points = PackedVector2Array([
			Vector2(-355.0, marker_y),
			Vector2(-315.0, marker_y),
		])
		add_child(tick)

		var lbl := Label.new()
		lbl.text = "%d m" % meters
		lbl.position = Vector2(-422.0, marker_y - 12.0)
		lbl.add_theme_font_size_override("font_size", 16)
		lbl.add_theme_color_override("font_color", Color(0.85, 0.91, 0.98, 0.65))
		add_child(lbl)


func _build_summit_flag_and_zone() -> void:
	var pole := Line2D.new()
	pole.z_index = -3
	pole.width = 5.0
	pole.default_color = Color("e2e8f0")
	pole.points = PackedVector2Array([
		Vector2(115.0, summit_y),
		Vector2(115.0, summit_y - 135.0),
	])
	add_child(pole)

	var flag := Polygon2D.new()
	flag.z_index = -2
	flag.color = Color("f59e0b")
	flag.polygon = PackedVector2Array([
		Vector2(117.0, summit_y - 132.0),
		Vector2(204.0, summit_y - 108.0),
		Vector2(117.0, summit_y - 84.0),
	])
	add_child(flag)

	var summit_label := Label.new()
	summit_label.text = "SUMMIT · %.0f m" % get_summit_height_meters()
	summit_label.position = Vector2(-60.0, summit_y - 48.0)
	summit_label.add_theme_font_size_override("font_size", 18)
	summit_label.add_theme_color_override("font_color", Color("fef08a"))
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
