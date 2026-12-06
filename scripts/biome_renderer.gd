class_name BiomeRenderer
extends Node2D

## Renders distinct visual identities for 10 vertical tower biomes:
## cliff/backdrop color bands, parallax distant silhouettes, deterministic biome props,
## camera-windowed ambient weather particles, and foreground PB / RIP / Checkpoint markers.

const BIOME_ORDER: Array[String] = [
	"base_camp",
	"canyon",
	"ruins",
	"gale_ridge",
	"glacier",
	"honeycomb",
	"foundry",
	"sky_rails",
	"storm_spire",
	"summit",
]

const BIOME_PALETTES: Dictionary = {
	"base_camp": {
		"sky_bottom": Color("10222f"),
		"sky_top": Color("1c3a4c"),
		"band": Color("1e3a2f"),
		"silhouette": Color("142726"),
		"accent": Color("38bdf8"),
		"prop_a": Color("245c3e"),
		"prop_b": Color("327d52"),
		"particle": Color(0.65, 0.90, 0.52, 0.55),
	},
	"canyon": {
		"sky_bottom": Color("3b1f1c"),
		"sky_top": Color("5c2d23"),
		"band": Color("6b3324"),
		"silhouette": Color("472119"),
		"accent": Color("fb923c"),
		"prop_a": Color("8a432c"),
		"prop_b": Color("b8613d"),
		"particle": Color(0.95, 0.72, 0.48, 0.42),
	},
	"ruins": {
		"sky_bottom": Color("18282b"),
		"sky_top": Color("223a3d"),
		"band": Color("2c403c"),
		"silhouette": Color("1a2a29"),
		"accent": Color("4ade80"),
		"prop_a": Color("4b5c58"),
		"prop_b": Color("3b8252"),
		"particle": Color(0.58, 0.94, 0.68, 0.45),
	},
	"gale_ridge": {
		"sky_bottom": Color("142738"),
		"sky_top": Color("1f3e54"),
		"band": Color("244a5e"),
		"silhouette": Color("173042"),
		"accent": Color("22d3ee"),
		"prop_a": Color("64748b"),
		"prop_b": Color("cbd5e1"),
		"particle": Color(0.76, 0.95, 1.0, 0.48),
	},
	"glacier": {
		"sky_bottom": Color("11263d"),
		"sky_top": Color("1f4266"),
		"band": Color("25537a"),
		"silhouette": Color("173754"),
		"accent": Color("67e8f9"),
		"prop_a": Color("7dd3fc"),
		"prop_b": Color("e0f2fe"),
		"particle": Color(0.92, 0.98, 1.0, 0.65),
	},
	"honeycomb": {
		"sky_bottom": Color("33230f"),
		"sky_top": Color("4d3312"),
		"band": Color("5c3d15"),
		"silhouette": Color("3d280e"),
		"accent": Color("facc15"),
		"prop_a": Color("d97706"),
		"prop_b": Color("fbbf24"),
		"particle": Color(1.0, 0.85, 0.35, 0.58),
	},
	"foundry": {
		"sky_bottom": Color("261817"),
		"sky_top": Color("38211e"),
		"band": Color("3d2420"),
		"silhouette": Color("241514"),
		"accent": Color("f97316"),
		"prop_a": Color("57534e"),
		"prop_b": Color("ea580c"),
		"particle": Color(1.0, 0.52, 0.18, 0.68),
	},
	"sky_rails": {
		"sky_bottom": Color("14122e"),
		"sky_top": Color("211b47"),
		"band": Color("272054"),
		"silhouette": Color("161233"),
		"accent": Color("c084fc"),
		"prop_a": Color("38bdf8"),
		"prop_b": Color("e879f9"),
		"particle": Color(0.82, 0.62, 1.0, 0.55),
	},
	"storm_spire": {
		"sky_bottom": Color("141724"),
		"sky_top": Color("1f2438"),
		"band": Color("23283d"),
		"silhouette": Color("121521"),
		"accent": Color("818cf8"),
		"prop_a": Color("334155"),
		"prop_b": Color("a5b4fc"),
		"particle": Color(0.72, 0.84, 0.98, 0.52),
	},
	"summit": {
		"sky_bottom": Color("161c3b"),
		"sky_top": Color("28204d"),
		"band": Color("2c2759"),
		"silhouette": Color("1c1d3d"),
		"accent": Color("fde047"),
		"prop_a": Color("34d399"),
		"prop_b": Color("fef08a"),
		"particle": Color(1.0, 0.96, 0.68, 0.72),
	},
}

const MAX_RIP_MARKERS: int = 8
const WEATHER_PARTICLE_COUNT: int = 64
const WINDOW_HALF_W: float = 760.0
const WINDOW_HALF_H: float = 520.0


class _WeatherOverlay extends Node2D:
	var owner_renderer: BiomeRenderer = null

	func _draw() -> void:
		if owner_renderer != null:
			owner_renderer._draw_weather_overlay(self)


var _sections: Array[Dictionary] = []
var _summit_y: float = -4560.0
var _start_floor_y: float = 0.0
var _pixels_per_meter: float = 60.0

var _camera_pos: Vector2 = Vector2.ZERO
var _has_camera: bool = false
var _time: float = 0.0
var _lightning_timer: float = 2.6
var _lightning_flash: float = 0.0
var _lightning_x: float = 260.0

var _pb_height_meters: float = 0.0
var _rip_markers: Array[Dictionary] = []
var _checkpoint_y: float = 0.0
var _checkpoint_active: bool = false

var _particles: Array[Dictionary] = []
var _weather_overlay: _WeatherOverlay = null


func _ready() -> void:
	z_index = -12
	_ensure_weather_overlay()


func setup(
	sections: Array[Dictionary],
	summit_y: float,
	start_floor_y: float,
	pixels_per_meter: float
) -> void:
	z_index = -12
	_ensure_weather_overlay()

	_summit_y = summit_y
	_start_floor_y = start_floor_y
	_pixels_per_meter = maxf(1.0, pixels_per_meter)
	_sections.clear()

	var cursor_y: float = _start_floor_y
	for i in range(sections.size()):
		var src: Dictionary = sections[i]
		var height_val: float = float(src.get("height", 720.0))
		var y_bottom: float = float(src.get("y_bottom", cursor_y))
		var y_top: float = float(src.get("y_top", y_bottom - height_val))
		cursor_y = y_top

		var sec_idx: int = int(src.get("index", i))
		var sec_name: String = str(src.get("name", ""))
		var biome_id: String = _resolve_biome_id(str(src.get("biome", "")), sec_name, sec_idx)
		var palette: Dictionary = _get_palette(biome_id)
		var accent_raw: Variant = src.get("accent_color", palette["accent"])
		var accent_col: Color = accent_raw as Color if accent_raw is Color else (palette["accent"] as Color)

		var entry: Dictionary = {
			"index": sec_idx,
			"name": sec_name,
			"biome": biome_id,
			"y_bottom": y_bottom,
			"y_top": y_top,
			"accent_color": accent_col,
			"props": _generate_section_props(biome_id, sec_idx, y_bottom, y_top),
			"silhouettes": _generate_section_silhouettes(biome_id, sec_idx, y_bottom, y_top),
		}
		_sections.append(entry)

	_init_weather_particles()
	queue_redraw()
	if _weather_overlay != null:
		_weather_overlay.queue_redraw()


func update_parallax(camera_pos: Vector2, delta: float) -> void:
	_camera_pos = camera_pos
	_has_camera = true
	var dt: float = clampf(delta, 0.0, 0.1)
	_time += dt

	# Periodic subtle lightning flash for Storm Spire
	_lightning_timer -= dt
	if _lightning_timer <= 0.0:
		_lightning_flash = 1.0
		var seed_val: int = int(floor(_time * 17.0))
		_lightning_x = -380.0 + float(posmod(seed_val * 197, 760))
		_lightning_timer = 3.2 + float(posmod(seed_val * 73, 34)) * 0.1
	elif _lightning_flash > 0.0:
		_lightning_flash = maxf(0.0, _lightning_flash - dt * 3.8)

	_update_weather_particles(dt)
	queue_redraw()
	if _weather_overlay != null:
		_weather_overlay.queue_redraw()


func set_markers(
	pb_height_meters: float,
	rip_markers: Array[Dictionary],
	checkpoint_y: float,
	checkpoint_active: bool
) -> void:
	_pb_height_meters = pb_height_meters
	_rip_markers.clear()
	var count: int = mini(rip_markers.size(), MAX_RIP_MARKERS)
	for i in range(count):
		var m: Dictionary = rip_markers[i]
		_rip_markers.append(m.duplicate(true))
	_checkpoint_y = checkpoint_y
	_checkpoint_active = checkpoint_active
	if _weather_overlay != null:
		_weather_overlay.queue_redraw()


func _ensure_weather_overlay() -> void:
	if _weather_overlay != null and is_instance_valid(_weather_overlay):
		return
	var existing: Node = get_node_or_null("WeatherOverlay")
	if existing is _WeatherOverlay:
		_weather_overlay = existing as _WeatherOverlay
		_weather_overlay.owner_renderer = self
		_weather_overlay.z_index = 20
		return
	_weather_overlay = _WeatherOverlay.new()
	_weather_overlay.name = "WeatherOverlay"
	_weather_overlay.z_index = 20
	_weather_overlay.owner_renderer = self
	add_child(_weather_overlay)


func _resolve_biome_id(raw_biome: String, sec_name: String, sec_idx: int) -> String:
	var cleaned: String = raw_biome.strip_edges().to_lower()
	if BIOME_PALETTES.has(cleaned):
		return cleaned

	var lname: String = sec_name.to_lower()
	if lname.find("canyon") != -1 or lname.find("dyno") != -1:
		return "canyon"
	if lname.find("ruin") != -1 or lname.find("crumble") != -1:
		return "ruins"
	if lname.find("gale") != -1 or lname.find("wind") != -1:
		return "gale_ridge"
	if lname.find("glacier") != -1 or lname.find("ice") != -1:
		return "glacier"
	if lname.find("honey") != -1 or lname.find("hive") != -1:
		return "honeycomb"
	if lname.find("foundry") != -1 or lname.find("gear") != -1:
		return "foundry"
	if lname.find("rail") != -1 or lname.find("sky") != -1:
		return "sky_rails"
	if lname.find("storm") != -1 or lname.find("spire") != -1:
		return "storm_spire"
	if lname.find("summit") != -1 or lname.find("finale") != -1:
		return "summit"
	if lname.find("base") != -1 or lname.find("camp") != -1:
		return "base_camp"

	var safe_idx: int = clampi(sec_idx, 0, BIOME_ORDER.size() - 1)
	return BIOME_ORDER[safe_idx]


func _get_palette(biome_id: String) -> Dictionary:
	if BIOME_PALETTES.has(biome_id):
		return BIOME_PALETTES[biome_id] as Dictionary
	return BIOME_PALETTES["base_camp"] as Dictionary


func _get_biome_at_y(world_y: float) -> String:
	for sec in _sections:
		var y_bot: float = float(sec["y_bottom"])
		var y_top: float = float(sec["y_top"])
		if world_y <= y_bot + 16.0 and world_y > y_top:
			return str(sec["biome"])
	if not _sections.is_empty():
		var top_sec: Dictionary = _sections[_sections.size() - 1]
		if world_y <= float(top_sec["y_top"]):
			return str(top_sec["biome"])
		return str(_sections[0]["biome"])
	return "base_camp"


func _cliff_half_width_at_y(world_y: float) -> float:
	var span: float = maxf(1.0, _start_floor_y - _summit_y)
	var frac: float = clampf((_start_floor_y - world_y) / span, 0.0, 1.0)
	return lerpf(365.0, 240.0, frac)


func _generate_section_silhouettes(
	biome_id: String,
	sec_idx: int,
	y_bottom: float,
	y_top: float
) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome_id) + sec_idx * 7919 + 41
	var results: Array[Dictionary] = []
	var height_span: float = maxf(100.0, y_bottom - y_top)

	for layer in range(2):
		var pts := PackedVector2Array()
		var base_y: float = y_bottom + 40.0
		pts.append(Vector2(-1450.0, base_y))
		var steps: int = 16
		for s in range(steps + 1):
			var frac: float = float(s) / float(steps)
			var x: float = lerpf(-1450.0, 1450.0, frac)
			var h_scale: float = 0.28 if layer == 0 else 0.17
			var peak_h: float = height_span * h_scale
			var profile: float = 0.0
			match biome_id:
				"canyon":
					var step_bucket: int = int(floor(frac * 7.0))
					profile = 0.35 + 0.65 * float(posmod(step_bucket * 3 + layer, 3)) * 0.5
				"sky_rails":
					var tower_h: float = rng.randf_range(0.25, 1.0)
					profile = tower_h
				"glacier", "storm_spire":
					profile = 0.2 + 0.8 * absf(sin(frac * PI * (5.0 + float(layer) * 2.0) + float(sec_idx)))
				"honeycomb":
					profile = 0.35 + 0.45 * (0.5 + 0.5 * cos(frac * TAU * 4.0 + float(layer)))
				_:
					profile = 0.25 + 0.75 * rng.randf_range(0.25, 1.0)
			pts.append(Vector2(x, base_y - peak_h * profile - float(layer) * 18.0))
		pts.append(Vector2(1450.0, base_y))
		results.append({
			"points": pts,
			"parallax": 0.14 if layer == 0 else 0.24,
			"alpha": 0.45 if layer == 0 else 0.68,
		})
	return results


func _generate_section_props(
	biome_id: String,
	sec_idx: int,
	y_bottom: float,
	y_top: float
) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(biome_id) * 31 + sec_idx * 4099 + 13
	var props: Array[Dictionary] = []
	var span: float = maxf(120.0, y_bottom - y_top)

	match biome_id:
		"base_camp":
			# Pine trees along left/right cliff flanks & camp tents near base
			for i in range(8):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 18.0, y_top + 60.0, float(i) / 8.0)
				var edge_x: float = _cliff_half_width_at_y(py)
				var px: float = side * (edge_x + rng.randf_range(26.0, 175.0))
				props.append({
					"kind": "pine",
					"pos": Vector2(px, py),
					"scale": rng.randf_range(0.8, 1.35),
				})
			for t_i in range(2):
				var side_t: float = -1.0 if t_i == 0 else 1.0
				props.append({
					"kind": "tent",
					"pos": Vector2(side_t * rng.randf_range(405.0, 520.0), y_bottom),
					"scale": rng.randf_range(0.9, 1.15),
				})

		"canyon":
			# Layered sandstone arches framing cliff sides and deep backdrop
			for i in range(5):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 70.0, y_top + 90.0, float(i) / 4.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "arch",
					"pos": Vector2(side * (edge_x + rng.randf_range(55.0, 145.0)), py),
					"width": rng.randf_range(120.0, 195.0),
					"height": rng.randf_range(80.0, 130.0),
				})

		"ruins":
			# Mossy broken stone pillars & hanging vine arcs
			for i in range(7):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 40.0, y_top + 70.0, float(i) / 6.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "pillar",
					"pos": Vector2(side * (edge_x + rng.randf_range(25.0, 165.0)), py),
					"width": rng.randf_range(28.0, 44.0),
					"height": rng.randf_range(95.0, 170.0),
					"broken_tilt": rng.randf_range(-0.18, 0.18),
				})

		"gale_ridge":
			# Spinning windmill towers on left/right ridges
			for i in range(4):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 90.0, y_top + 110.0, float(i) / 3.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "windmill",
					"pos": Vector2(side * (edge_x + rng.randf_range(70.0, 170.0)), py),
					"radius": rng.randf_range(58.0, 88.0),
					"spin_speed": rng.randf_range(1.6, 2.8) * side,
					"phase": rng.randf_range(0.0, TAU),
				})

		"glacier":
			# Hanging icicle clusters & faceted crystal spires
			for i in range(9):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 50.0, y_top + 55.0, float(i) / 8.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				var is_crystal: bool = (i % 3 == 0)
				props.append({
					"kind": "crystal" if is_crystal else "icicle",
					"pos": Vector2(side * (edge_x + rng.randf_range(16.0, 140.0)), py),
					"size": rng.randf_range(34.0, 74.0),
					"side": side,
				})

		"honeycomb":
			# Golden hex honeycomb clusters & veins across backdrop
			for i in range(12):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 45.0, y_top + 55.0, float(i) / 11.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "hex_cluster",
					"pos": Vector2(side * (edge_x + rng.randf_range(30.0, 210.0)), py),
					"radius": rng.randf_range(26.0, 44.0),
					"glow_phase": rng.randf_range(0.0, TAU),
				})

		"foundry":
			# Rotating clockwork gears & riveted iron beams
			for i in range(6):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 75.0, y_top + 85.0, float(i) / 5.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "gear",
					"pos": Vector2(side * (edge_x + rng.randf_range(40.0, 165.0)), py),
					"radius": rng.randf_range(42.0, 78.0),
					"teeth": rng.randi_range(8, 14),
					"spin_speed": rng.randf_range(0.55, 1.35) * side,
					"phase": rng.randf_range(0.0, TAU),
				})

		"sky_rails":
			# Glowing neon pylons and floating skyline towers
			for i in range(7):
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var py: float = lerpf(y_bottom - 55.0, y_top + 65.0, float(i) / 6.5)
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "neon_pylon",
					"pos": Vector2(side * (edge_x + rng.randf_range(45.0, 210.0)), py),
					"width": rng.randf_range(24.0, 56.0),
					"height": rng.randf_range(110.0, 220.0),
					"alt_color": (i % 2 == 1),
					"phase": rng.randf_range(0.0, TAU),
				})

		"storm_spire":
			# Billowing thunderclouds & lightning rods
			for i in range(7):
				var py: float = lerpf(y_bottom - 60.0, y_top + 60.0, float(i) / 6.5)
				var side: float = -1.0 if (i % 2 == 0) else 1.0
				var edge_x: float = _cliff_half_width_at_y(py)
				props.append({
					"kind": "storm_cloud",
					"pos": Vector2(side * (edge_x + rng.randf_range(60.0, 280.0)), py),
					"radius": rng.randf_range(52.0, 96.0),
					"drift": rng.randf_range(8.0, 22.0) * side,
				})

		"summit":
			# Starfield & aurora ribbon anchors above and across summit section
			for i in range(28):
				var sx: float = rng.randf_range(-920.0, 920.0)
				var sy: float = rng.randf_range(y_top - 360.0, y_bottom - 40.0)
				props.append({
					"kind": "star",
					"pos": Vector2(sx, sy),
					"size": rng.randf_range(1.6, 3.8),
					"phase": rng.randf_range(0.0, TAU),
				})
			props.append({
				"kind": "aurora",
				"pos": Vector2(0.0, y_top + span * 0.25),
				"span_y": span * 0.65,
			})

	return props


func _init_weather_particles() -> void:
	_particles.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = 202607
	for i in range(WEATHER_PARTICLE_COUNT):
		_particles.append({
			"pos": Vector2(
				rng.randf_range(-WINDOW_HALF_W, WINDOW_HALF_W),
				rng.randf_range(-WINDOW_HALF_H, WINDOW_HALF_H)
			),
			"seed": rng.randf_range(0.0, TAU),
			"size": rng.randf_range(2.0, 5.0),
			"speed_mul": rng.randf_range(0.7, 1.45),
		})


func _update_weather_particles(dt: float) -> void:
	if _particles.is_empty():
		return

	var min_x: float = _camera_pos.x - WINDOW_HALF_W
	var max_x: float = _camera_pos.x + WINDOW_HALF_W
	var min_y: float = _camera_pos.y - WINDOW_HALF_H
	var max_y: float = _camera_pos.y + WINDOW_HALF_H
	var span_x: float = WINDOW_HALF_W * 2.0
	var span_y: float = WINDOW_HALF_H * 2.0

	for p in _particles:
		var pos: Vector2 = p["pos"] as Vector2
		var pseed: float = float(p["seed"])
		var spd: float = float(p["speed_mul"])
		var biome_id: String = _get_biome_at_y(pos.y)
		var vel: Vector2 = _particle_velocity(biome_id, pseed, spd)
		pos += vel * dt

		if pos.x < min_x:
			pos.x = max_x - fmod(min_x - pos.x, span_x)
		elif pos.x > max_x:
			pos.x = min_x + fmod(pos.x - max_x, span_x)

		if pos.y < min_y:
			pos.y = max_y - fmod(min_y - pos.y, span_y)
		elif pos.y > max_y:
			pos.y = min_y + fmod(pos.y - max_y, span_y)

		p["pos"] = pos


func _particle_velocity(biome_id: String, pseed: float, spd: float) -> Vector2:
	match biome_id:
		"base_camp":
			return Vector2(sin(_time * 1.8 + pseed) * 38.0 + 14.0, 34.0 * spd)
		"canyon":
			return Vector2(68.0 * spd, sin(_time * 2.1 + pseed) * 16.0 - 6.0)
		"ruins":
			return Vector2(sin(_time * 1.4 + pseed) * 24.0, 20.0 * spd)
		"gale_ridge":
			return Vector2(125.0 * spd, -95.0 * spd)
		"glacier":
			return Vector2(sin(_time * 1.6 + pseed) * 32.0 - 16.0, 56.0 * spd)
		"honeycomb":
			return Vector2(cos(_time * 1.3 + pseed) * 18.0, -24.0 * spd)
		"foundry":
			return Vector2(sin(_time * 3.1 + pseed) * 34.0, -82.0 * spd)
		"sky_rails":
			return Vector2(92.0 * spd, -28.0 * spd)
		"storm_spire":
			return Vector2(-110.0 * spd, 420.0 * spd)
		"summit":
			return Vector2(cos(_time * 1.1 + pseed) * 22.0, -18.0 * spd)
		_:
			return Vector2(18.0, 28.0 * spd)


func _draw() -> void:
	if _sections.is_empty():
		return

	var vis_min_y: float = _camera_pos.y - 980.0 if _has_camera else (_summit_y - 1000.0)
	var vis_max_y: float = _camera_pos.y + 980.0 if _has_camera else (_start_floor_y + 600.0)

	for sec in _sections:
		var y_bottom: float = float(sec["y_bottom"])
		var y_top: float = float(sec["y_top"])
		if y_bottom < vis_min_y - 260.0 or y_top > vis_max_y + 260.0:
			continue

		var biome_id: String = str(sec["biome"])
		var palette: Dictionary = _get_palette(biome_id)
		var band_col: Color = palette["band"] as Color
		var sky_bot: Color = palette["sky_bottom"] as Color
		var sky_top: Color = palette["sky_top"] as Color
		var sil_col: Color = palette["silhouette"] as Color
		var accent_col: Color = sec["accent_color"] as Color

		# 1. Atmospheric biome backdrop band (smooth gradient quad)
		var band_pts := PackedVector2Array([
			Vector2(-1480.0, y_bottom),
			Vector2(1480.0, y_bottom),
			Vector2(1480.0, y_top),
			Vector2(-1480.0, y_top),
		])
		var band_cols := PackedColorArray([
			Color(sky_bot, 0.72),
			Color(sky_bot, 0.72),
			Color(sky_top, 0.72),
			Color(sky_top, 0.72),
		])
		draw_polygon(band_pts, band_cols)

		# Subtle colored biome horizon band across cliff flanks
		var strip_rect := Rect2(Vector2(-1480.0, y_top), Vector2(2960.0, maxf(10.0, y_bottom - y_top)))
		draw_rect(strip_rect, Color(band_col, 0.22), true)

		# Biome transition glow divider at section bottom
		if int(sec["index"]) > 0:
			draw_line(
				Vector2(-1200.0, y_bottom),
				Vector2(1200.0, y_bottom),
				Color(accent_col, 0.20),
				3.0,
				true
			)

		# 2. Parallax distant silhouettes
		var silhouettes: Array = sec["silhouettes"] as Array
		for sil_item in silhouettes:
			var sil: Dictionary = sil_item as Dictionary
			var base_pts: PackedVector2Array = sil["points"] as PackedVector2Array
			var p_factor: float = float(sil["parallax"])
			var alpha: float = float(sil["alpha"])
			var shift := Vector2(
				-_camera_pos.x * p_factor,
				(_camera_pos.y - (y_bottom + y_top) * 0.5) * p_factor * 0.35
			)
			var shifted := PackedVector2Array()
			shifted.resize(base_pts.size())
			for idx in range(base_pts.size()):
				shifted[idx] = base_pts[idx] + shift
			draw_colored_polygon(shifted, Color(sil_col, alpha))

		# 3. Storm Spire subtle lightning flash wash
		if biome_id == "storm_spire" and _lightning_flash > 0.02:
			draw_rect(strip_rect, Color(0.78, 0.86, 1.0, _lightning_flash * 0.16), true)
			_draw_lightning_bolt(Vector2(_lightning_x, y_top + 20.0), y_bottom - y_top, _lightning_flash)

		# 4. Deterministic procedural biome props
		var props: Array = sec["props"] as Array
		var prop_a: Color = palette["prop_a"] as Color
		var prop_b: Color = palette["prop_b"] as Color
		for prop_item in props:
			var prop: Dictionary = prop_item as Dictionary
			_draw_biome_prop(prop, prop_a, prop_b, accent_col)


func _draw_biome_prop(prop: Dictionary, col_a: Color, col_b: Color, accent: Color) -> void:
	var kind: String = str(prop["kind"])
	var pos: Vector2 = prop["pos"] as Vector2

	match kind:
		"pine":
			var s: float = float(prop["scale"])
			draw_rect(Rect2(pos + Vector2(-4.0 * s, -18.0 * s), Vector2(8.0 * s, 20.0 * s)), Color("4a3222"), true)
			for tier in range(3):
				var ty: float = pos.y - (16.0 + float(tier) * 18.0) * s
				var tw: float = (34.0 - float(tier) * 7.5) * s
				var th: float = 28.0 * s
				var tri := PackedVector2Array([
					Vector2(pos.x, ty - th),
					Vector2(pos.x - tw, ty),
					Vector2(pos.x + tw, ty),
				])
				draw_colored_polygon(tri, col_a if tier % 2 == 0 else col_b)

		"tent":
			var s: float = float(prop["scale"])
			var tent_poly := PackedVector2Array([
				pos + Vector2(-34.0 * s, 0.0),
				pos + Vector2(0.0, -42.0 * s),
				pos + Vector2(34.0 * s, 0.0),
			])
			draw_colored_polygon(tent_poly, Color("e76f51"))
			var door := PackedVector2Array([
				pos + Vector2(-9.0 * s, 0.0),
				pos + Vector2(0.0, -24.0 * s),
				pos + Vector2(9.0 * s, 0.0),
			])
			draw_colored_polygon(door, Color("264653"))

		"arch":
			var w: float = float(prop["width"])
			var h: float = float(prop["height"])
			var outer_pts := PackedVector2Array()
			var segs: int = 12
			for i in range(segs + 1):
				var a: float = PI + (PI * float(i)) / float(segs)
				outer_pts.append(pos + Vector2(cos(a) * w * 0.5, sin(a) * h))
			draw_polyline(outer_pts, col_a, 20.0, true)
			draw_polyline(outer_pts, Color(col_b, 0.72), 6.0, true)

		"pillar":
			var w: float = float(prop["width"])
			var h: float = float(prop["height"])
			var tilt: float = float(prop["broken_tilt"])
			var p_poly := PackedVector2Array([
				pos + Vector2(-w * 0.5, 0.0),
				pos + Vector2(w * 0.5, 0.0),
				pos + Vector2(w * 0.5 + tilt * h, -h),
				pos + Vector2(-w * 0.5 + tilt * h, -h + w * 0.35),
			])
			draw_colored_polygon(p_poly, col_a)
			# Moss cap along broken stone top
			draw_line(
				pos + Vector2(-w * 0.5 + tilt * h, -h + w * 0.35),
				pos + Vector2(w * 0.5 + tilt * h, -h),
				col_b,
				5.5,
				true
			)

		"windmill":
			var r: float = float(prop["radius"])
			var spd: float = float(prop["spin_speed"])
			var phase: float = float(prop["phase"])
			# Support mast
			draw_line(pos, pos + Vector2(0.0, r * 1.45), col_a, 8.0, true)
			draw_circle(pos, 7.0, col_b)
			var angle_base: float = _time * spd + phase
			for b in range(4):
				var a: float = angle_base + float(b) * (PI * 0.5)
				var dir := Vector2(cos(a), sin(a))
				var perp := Vector2(-dir.y, dir.x)
				var blade := PackedVector2Array([
					pos + dir * 6.0,
					pos + dir * r + perp * 7.0,
					pos + dir * r - perp * 3.0,
					pos + dir * 14.0 - perp * 5.0,
				])
				draw_colored_polygon(blade, Color(col_b, 0.72))

		"icicle":
			var sz: float = float(prop["size"])
			for k in range(3):
				var ox: float = (float(k) - 1.0) * (sz * 0.28)
				var len_k: float = sz * (1.0 - absf(float(k) - 1.0) * 0.32)
				var tri := PackedVector2Array([
					pos + Vector2(ox - 6.0, 0.0),
					pos + Vector2(ox + 6.0, 0.0),
					pos + Vector2(ox, len_k),
				])
				draw_colored_polygon(tri, Color(col_a, 0.75))
				draw_line(pos + Vector2(ox - 2.0, 2.0), pos + Vector2(ox, len_k * 0.75), Color(col_b, 0.8), 1.8, true)

		"crystal":
			var sz: float = float(prop["size"])
			var side: float = float(prop["side"])
			var lean: float = sz * 0.14 * side
			var pts := PackedVector2Array([
				pos + Vector2(-sz * 0.24, sz * 0.40),
				pos + Vector2(sz * 0.24, sz * 0.40),
				pos + Vector2(sz * 0.32 + lean * 0.5, -sz * 0.18),
				pos + Vector2(lean, -sz * 0.90),
				pos + Vector2(-sz * 0.32 + lean * 0.5, -sz * 0.18),
			])
			draw_colored_polygon(pts, Color(col_a, 0.52))
			var border := PackedVector2Array(pts)
			border.append(pts[0])
			draw_polyline(border, Color(col_b, 0.82), 2.0, true)

		"hex_cluster":
			var r: float = float(prop["radius"])
			var phase: float = float(prop["glow_phase"])
			var pulse: float = 0.55 + 0.30 * sin(_time * 2.2 + phase)
			var offsets: Array[Vector2] = [
				Vector2.ZERO,
				Vector2(r * 1.52, r * 0.88),
				Vector2(0.0, r * 1.76),
			]
			for off in offsets:
				var hex := PackedVector2Array()
				for k in range(6):
					var a: float = float(k) * (TAU / 6.0)
					hex.append(pos + off + Vector2(cos(a) * r, sin(a) * r))
				draw_colored_polygon(hex, Color(col_a, 0.22 * pulse))
				var hex_ring := PackedVector2Array(hex)
				hex_ring.append(hex[0])
				draw_polyline(hex_ring, Color(col_b, 0.65 * pulse), 2.4, true)

		"gear":
			var r: float = float(prop["radius"])
			var teeth: int = int(prop["teeth"])
			var spd: float = float(prop["spin_speed"])
			var phase: float = float(prop["phase"])
			var rot: float = _time * spd + phase
			draw_arc(pos, r * 0.78, 0.0, TAU, 28, col_a, 10.0, true)
			draw_arc(pos, r * 0.32, 0.0, TAU, 18, Color(col_b, 0.65), 4.0, true)
			for t in range(teeth):
				var a: float = rot + (TAU * float(t)) / float(teeth)
				var d := Vector2(cos(a), sin(a))
				draw_line(pos + d * (r * 0.78), pos + d * (r * 1.04), col_a, 6.0, true)
			for spoke in range(4):
				var a_s: float = rot + float(spoke) * (PI * 0.5)
				var ds := Vector2(cos(a_s), sin(a_s))
				draw_line(pos + ds * (r * 0.30), pos + ds * (r * 0.76), col_a, 4.5, true)
				# Rivet dots
				draw_circle(pos + ds * (r * 0.78), 3.0, col_b)

		"neon_pylon":
			var w: float = float(prop["width"])
			var h: float = float(prop["height"])
			var alt: bool = bool(prop["alt_color"])
			var phase: float = float(prop["phase"])
			var neon_col: Color = col_b if alt else col_a
			var flicker: float = 0.75 + 0.25 * sin(_time * 4.2 + phase)
			var body := Rect2(pos + Vector2(-w * 0.5, -h), Vector2(w, h))
			draw_rect(body, Color("13122b"), true)
			draw_rect(body, Color(neon_col, 0.72 * flicker), false, 2.2)
			# Glowing horizontal window slits
			var rows: int = int(h / 26.0)
			for r_idx in range(1, rows):
				var wy: float = pos.y - float(r_idx) * 26.0
				draw_line(
					Vector2(pos.x - w * 0.32, wy),
					Vector2(pos.x + w * 0.32, wy),
					Color(neon_col, 0.55 * flicker),
					2.5,
					true
				)

		"storm_cloud":
			var r: float = float(prop["radius"])
			var drift: float = float(prop["drift"])
			var cx: float = pos.x + sin(_time * 0.45 + pos.y * 0.01) * drift
			var cpos := Vector2(cx, pos.y)
			draw_circle(cpos, r * 0.65, Color(col_a, 0.52))
			draw_circle(cpos + Vector2(-r * 0.52, r * 0.14), r * 0.48, Color(col_a, 0.48))
			draw_circle(cpos + Vector2(r * 0.55, r * 0.10), r * 0.52, Color(col_a, 0.48))
			if _lightning_flash > 0.05:
				draw_arc(cpos, r * 0.62, PI * 0.1, PI * 0.9, 14, Color(col_b, _lightning_flash * 0.55), 3.0, true)

		"star":
			var sz: float = float(prop["size"])
			var phase: float = float(prop["phase"])
			var twinkle: float = 0.45 + 0.55 * (0.5 + 0.5 * sin(_time * 2.8 + phase))
			draw_circle(pos, sz * twinkle, Color(1.0, 0.98, 0.85, 0.85 * twinkle))

		"aurora":
			var span_y: float = float(prop["span_y"])
			for band_idx in range(3):
				var ribbon := PackedVector2Array()
				var segs: int = 24
				var base_y: float = pos.y - float(band_idx) * 58.0
				for s in range(segs + 1):
					var frac: float = float(s) / float(segs)
					var x: float = lerpf(-1150.0, 1150.0, frac)
					var wave: float = sin(frac * TAU * 2.0 + _time * (0.7 + float(band_idx) * 0.22) + float(band_idx)) * (32.0 + span_y * 0.05)
					ribbon.append(Vector2(x, base_y + wave))
				var ribbon_col: Color = col_a if band_idx % 2 == 0 else accent
				draw_polyline(ribbon, Color(ribbon_col, 0.22), 26.0, true)
				draw_polyline(ribbon, Color(col_b, 0.28), 7.0, true)


func _draw_lightning_bolt(origin: Vector2, span_y: float, intensity: float) -> void:
	var pts := PackedVector2Array()
	pts.append(origin)
	var cur: Vector2 = origin
	var segs: int = 7
	var step_y: float = span_y / float(segs)
	for i in range(1, segs + 1):
		var jag: float = (-1.0 if i % 2 == 0 else 1.0) * (24.0 + float((i * 19) % 35))
		cur = Vector2(origin.x + jag, origin.y + float(i) * step_y)
		pts.append(cur)
	draw_polyline(pts, Color(0.75, 0.85, 1.0, intensity * 0.45), 6.0, true)
	draw_polyline(pts, Color(1.0, 1.0, 1.0, intensity * 0.78), 2.2, true)


func _draw_weather_overlay(canvas: CanvasItem) -> void:
	# 1. Ambient camera-windowed weather particles
	for p in _particles:
		var pos: Vector2 = p["pos"] as Vector2
		if _has_camera:
			if absf(pos.x - _camera_pos.x) > WINDOW_HALF_W + 40.0 or absf(pos.y - _camera_pos.y) > WINDOW_HALF_H + 40.0:
				continue
		var pseed: float = float(p["seed"])
		var sz: float = float(p["size"])
		var biome_id: String = _get_biome_at_y(pos.y)
		var pal: Dictionary = _get_palette(biome_id)
		var col: Color = pal["particle"] as Color

		match biome_id:
			"storm_spire":
				canvas.draw_line(pos, pos + Vector2(-7.0, 22.0), col, 1.6, true)
			"gale_ridge":
				canvas.draw_line(pos, pos + Vector2(22.0, -14.0), col, 1.8, true)
			"sky_rails":
				canvas.draw_line(pos, pos + Vector2(14.0, -4.0), col, 2.0, true)
			"foundry":
				canvas.draw_circle(pos, sz * 0.72, col)
				canvas.draw_circle(pos, sz * 0.35, Color(1.0, 0.92, 0.65, col.a))
			"glacier":
				canvas.draw_circle(pos, sz * 0.78, col)
			"summit":
				var pulse: float = 0.55 + 0.45 * sin(_time * 3.6 + pseed)
				canvas.draw_circle(pos, sz * 0.65 * pulse, Color(col.r, col.g, col.b, col.a * pulse))
			_:
				canvas.draw_circle(pos, sz * 0.7, col)

	var font: Font = ThemeDB.fallback_font

	# 2. Golden dashed PB Height Line when > 5.0m
	if _pb_height_meters > 5.0:
		var pb_y: float = _start_floor_y - _pb_height_meters * _pixels_per_meter
		if not _has_camera or absf(pb_y - _camera_pos.y) <= WINDOW_HALF_H + 140.0:
			var half_w: float = _cliff_half_width_at_y(pb_y) + 25.0
			_draw_dashed_line(
				canvas,
				Vector2(-half_w, pb_y),
				Vector2(half_w, pb_y),
				Color(0.99, 0.84, 0.28, 0.85),
				2.6,
				16.0,
				10.0
			)
			var pb_text: String = "★ PB: %.1f m" % _pb_height_meters
			var tag_pos := Vector2(half_w + 10.0, pb_y - 14.0)
			var tag_rect := Rect2(tag_pos, Vector2(126.0, 26.0))
			canvas.draw_rect(tag_rect, Color(0.14, 0.11, 0.04, 0.86), true)
			canvas.draw_rect(tag_rect, Color("facc15"), false, 1.8)
			if font != null:
				canvas.draw_string(
					font,
					tag_pos + Vector2(8.0, 18.0),
					pb_text,
					HORIZONTAL_ALIGNMENT_LEFT,
					-1.0,
					14,
					Color("fef08a")
				)

	# 3. Up to 8 RIP Fall Markers pinned along right cliff edge at peak_y
	var rip_limit: int = mini(_rip_markers.size(), MAX_RIP_MARKERS)
	for i in range(rip_limit):
		var marker: Dictionary = _rip_markers[i]
		var peak_y: float = float(marker.get("peak_y", 0.0))
		if _has_camera and absf(peak_y - _camera_pos.y) > WINDOW_HALF_H + 120.0:
			continue
		var drop_m: float = float(marker.get("drop_meters", marker.get("fall_meters", marker.get("meters", 0.0))))
		var edge_x: float = _cliff_half_width_at_y(peak_y)
		var pin_pos := Vector2(edge_x - 8.0, peak_y)
		canvas.draw_line(pin_pos + Vector2(-18.0, 0.0), pin_pos + Vector2(12.0, 0.0), Color("f87171"), 2.4, true)
		canvas.draw_circle(pin_pos, 4.5, Color("ef4444"))
		var box_pos := Vector2(edge_x + 14.0, peak_y - 12.0)
		var box_rect := Rect2(box_pos, Vector2(96.0, 24.0))
		canvas.draw_rect(box_rect, Color(0.18, 0.05, 0.06, 0.86), true)
		canvas.draw_rect(box_rect, Color(0.97, 0.44, 0.44, 0.85), false, 1.5)
		if font != null:
			var rip_text: String = "☠ -%.1fm" % absf(drop_m)
			canvas.draw_string(
				font,
				box_pos + Vector2(7.0, 17.0),
				rip_text,
				HORIZONTAL_ALIGNMENT_LEFT,
				-1.0,
				13,
				Color("fecaca")
			)

	# 4. Glowing Checkpoint Flag marker
	if _checkpoint_active:
		if not _has_camera or absf(_checkpoint_y - _camera_pos.y) <= WINDOW_HALF_H + 140.0:
			var cp_half: float = _cliff_half_width_at_y(_checkpoint_y)
			var pulse: float = 0.65 + 0.35 * sin(_time * 4.5)
			_draw_dashed_line(
				canvas,
				Vector2(-cp_half, _checkpoint_y),
				Vector2(cp_half, _checkpoint_y),
				Color(0.20, 0.90, 0.72, 0.42 * pulse),
				2.0,
				12.0,
				10.0
			)
			var flag_base := Vector2(-cp_half + 12.0, _checkpoint_y)
			var pole_top := flag_base + Vector2(0.0, -48.0)
			canvas.draw_circle(flag_base, 11.0 + pulse * 4.0, Color(0.18, 0.92, 0.74, 0.25 * pulse))
			canvas.draw_line(flag_base, pole_top, Color("e2e8f0"), 3.2, true)
			var pennant := PackedVector2Array([
				pole_top,
				pole_top + Vector2(36.0, 11.0),
				pole_top + Vector2(0.0, 22.0),
			])
			canvas.draw_colored_polygon(pennant, Color(0.16, 0.88, 0.68, 0.92))
			canvas.draw_circle(pole_top, 3.6, Color("a7f3d0"))
			if font != null:
				canvas.draw_string(
					font,
					flag_base + Vector2(12.0, -6.0),
					"CHECKPOINT",
					HORIZONTAL_ALIGNMENT_LEFT,
					-1.0,
					12,
					Color("6ee7b7")
				)


func _draw_dashed_line(
	canvas: CanvasItem,
	from_pt: Vector2,
	to_pt: Vector2,
	color: Color,
	width: float,
	dash_len: float,
	gap_len: float
) -> void:
	var diff: Vector2 = to_pt - from_pt
	var total_len: float = diff.length()
	if total_len < 0.01:
		return
	var dir: Vector2 = diff / total_len
	var dist: float = 0.0
	while dist < total_len:
		var seg_end: float = minf(dist + dash_len, total_len)
		canvas.draw_line(from_pt + dir * dist, from_pt + dir * seg_end, color, width, true)
		dist += dash_len + gap_len
