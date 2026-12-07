class_name VfxSpawner
extends Node2D

## Self-contained custom-drawn 2D particle and floating callout manager.
## Uses zero external textures and renders crisp streamer-friendly VFX in _draw().

const MAX_PARTICLES: int = 420
const MAX_CALLOUTS: int = 24

enum ParticleShape {
	PUFF,
	ROCK,
	SHARD,
	SPARK,
	RING,
	DROP,
	SLIME,
	FEATHER,
	BUBBLE,
}


class Particle extends RefCounted:
	var shape: int = ParticleShape.PUFF
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var gravity: float = 0.0
	var drag: float = 0.0
	var age: float = 0.0
	var lifetime: float = 0.5
	var delay: float = 0.0
	var size: float = 6.0
	var end_size: float = 2.0
	var stroke_width: float = 2.5
	var aspect_y: float = 1.0
	var rot: float = 0.0
	var angular_vel: float = 0.0
	var color: Color = Color.WHITE
	var accent: Color = Color.WHITE
	var flutter_amp: float = 0.0
	var flutter_freq: float = 0.0
	var phase: float = 0.0
	var poly: PackedVector2Array = PackedVector2Array()


class FloatingCallout extends RefCounted:
	var pos: Vector2 = Vector2.ZERO
	var vel: Vector2 = Vector2.ZERO
	var text: String = ""
	var color: Color = Color("fef08a")
	var scale_mult: float = 1.0
	var age: float = 0.0
	var lifetime: float = 1.15
	var tilt: float = 0.0


var _particles: Array[Particle] = []
var _callouts: Array[FloatingCallout] = []
var _was_active: bool = false


func _init() -> void:
	z_index = 25


func _ready() -> void:
	z_index = 25


func _process(delta: float) -> void:
	var active: bool = not _particles.is_empty() or not _callouts.is_empty()
	if not active:
		if _was_active:
			_was_active = false
			queue_redraw()
		return

	_was_active = true

	var p_idx: int = _particles.size() - 1
	while p_idx >= 0:
		var p: Particle = _particles[p_idx]
		if p.delay > 0.0:
			p.delay -= delta
			p_idx -= 1
			continue

		p.age += delta
		if p.age >= p.lifetime:
			_particles.remove_at(p_idx)
			p_idx -= 1
			continue

		p.vel.y += p.gravity * delta
		if p.drag > 0.0:
			var damp: float = exp(-p.drag * delta)
			p.vel *= damp

		p.pos += p.vel * delta
		if p.flutter_amp > 0.0:
			var sway: float = sin(p.age * p.flutter_freq + p.phase)
			p.pos.x += sway * p.flutter_amp * delta
			p.rot = sway * 0.55
		else:
			p.rot += p.angular_vel * delta
		p_idx -= 1

	var c_idx: int = _callouts.size() - 1
	while c_idx >= 0:
		var c: FloatingCallout = _callouts[c_idx]
		c.age += delta
		if c.age >= c.lifetime:
			_callouts.remove_at(c_idx)
			c_idx -= 1
			continue

		c.pos += c.vel * delta
		c.vel *= exp(-2.4 * delta)
		c_idx -= 1

	queue_redraw()


func spawn_chalk_burst(pos: Vector2, color: Color = Color(0.95, 0.97, 1.0), count: int = 12) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 64)
	for i in range(clamped_count):
		var angle: float = randf_range(0.0, TAU)
		var speed: float = randf_range(28.0, 118.0)
		var p := Particle.new()
		p.shape = ParticleShape.PUFF
		p.pos = origin + Vector2(randf_range(-5.0, 5.0), randf_range(-5.0, 5.0))
		p.vel = Vector2.from_angle(angle) * speed + Vector2(0.0, randf_range(-24.0, -4.0))
		p.gravity = randf_range(18.0, 48.0)
		p.drag = randf_range(3.6, 5.5)
		p.lifetime = randf_range(0.28, 0.56)
		var is_puff: bool = (i % 3) != 0
		p.size = randf_range(5.5, 11.0) if is_puff else randf_range(2.2, 4.0)
		p.end_size = p.size * (1.75 if is_puff else 0.45)
		p.color = color.lerp(Color.WHITE, randf_range(0.0, 0.35))
		p.color.a = randf_range(0.55, 0.88) if is_puff else 0.95
		_add_particle(p)


func spawn_rock_debris(pos: Vector2, color: Color = Color("c2594a"), count: int = 14) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 64)
	for i in range(clamped_count):
		var angle: float = randf_range(-PI * 0.92, -PI * 0.08) if (i % 3 != 0) else randf_range(0.0, TAU)
		var speed: float = randf_range(75.0, 235.0)
		var p := Particle.new()
		p.shape = ParticleShape.ROCK
		p.pos = origin + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0))
		p.vel = Vector2.from_angle(angle) * speed
		p.gravity = randf_range(520.0, 740.0)
		p.drag = 0.55
		p.lifetime = randf_range(0.45, 0.88)
		p.size = randf_range(3.5, 8.5)
		p.end_size = p.size * 0.72
		p.rot = randf_range(0.0, TAU)
		p.angular_vel = randf_range(-11.0, 11.0)
		var tint_shift: float = randf_range(-0.18, 0.16)
		p.color = color.lightened(tint_shift) if tint_shift >= 0.0 else color.darkened(-tint_shift)
		p.accent = p.color.darkened(0.38)
		p.poly = _make_rock_polygon(p.size)
		_add_particle(p)


func spawn_ice_shards(pos: Vector2, count: int = 12) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 64)
	for i in range(clamped_count):
		var angle: float = randf_range(0.0, TAU)
		var speed: float = randf_range(65.0, 210.0)
		var p := Particle.new()
		p.shape = ParticleShape.SHARD
		p.pos = origin + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		p.vel = Vector2.from_angle(angle) * speed + Vector2(0.0, randf_range(-40.0, 15.0))
		p.gravity = randf_range(340.0, 520.0)
		p.drag = 1.1
		p.lifetime = randf_range(0.36, 0.72)
		p.size = randf_range(5.0, 11.0)
		p.end_size = p.size * 0.55
		p.rot = randf_range(0.0, TAU)
		p.angular_vel = randf_range(-14.0, 14.0)
		p.color = Color("7dd3fc").lerp(Color("e0f2fe"), randf_range(0.25, 0.85))
		p.color.a = 0.88
		p.accent = Color(1.0, 1.0, 1.0, 0.95)
		_add_particle(p)

	# Add a few frosty mist puffs to sell the shatter
	for _m in range(4):
		var mist := Particle.new()
		mist.shape = ParticleShape.PUFF
		mist.pos = origin + Vector2(randf_range(-6.0, 6.0), randf_range(-6.0, 6.0))
		mist.vel = Vector2(randf_range(-45.0, 45.0), randf_range(-45.0, 20.0))
		mist.gravity = 22.0
		mist.drag = 4.2
		mist.lifetime = randf_range(0.26, 0.44)
		mist.size = randf_range(6.0, 10.0)
		mist.end_size = mist.size * 1.9
		mist.color = Color(0.84, 0.96, 1.0, 0.55)
		_add_particle(mist)


func spawn_sparks(pos: Vector2, color: Color = Color("fde047"), count: int = 14) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 64)
	for _i in range(clamped_count):
		var angle: float = randf_range(0.0, TAU)
		var speed: float = randf_range(130.0, 340.0)
		var p := Particle.new()
		p.shape = ParticleShape.SPARK
		p.pos = origin
		p.vel = Vector2.from_angle(angle) * speed
		p.gravity = 320.0
		p.drag = 2.8
		p.lifetime = randf_range(0.22, 0.46)
		p.size = randf_range(8.0, 17.0)
		p.end_size = 2.0
		p.stroke_width = randf_range(2.0, 3.4)
		p.color = color.lerp(Color.WHITE, randf_range(0.0, 0.35))
		p.accent = Color(1.0, 1.0, 1.0, 0.95)
		_add_particle(p)


func spawn_spring_rings(pos: Vector2, color: Color = Color("bef264")) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	for i in range(3):
		var ring := Particle.new()
		ring.shape = ParticleShape.RING
		ring.pos = origin + Vector2(0.0, -float(i) * 5.0)
		ring.vel = Vector2(0.0, -52.0 - float(i) * 28.0)
		ring.drag = 2.2
		ring.delay = float(i) * 0.045
		ring.lifetime = 0.36 + float(i) * 0.05
		ring.size = 10.0 + float(i) * 4.0
		ring.end_size = 44.0 + float(i) * 14.0
		ring.stroke_width = 4.2 - float(i) * 0.7
		ring.aspect_y = 0.46
		ring.color = color.lightened(float(i) * 0.12)
		ring.color.a = 0.92
		_add_particle(ring)

	# Upward energy sparks for punchy bounce feedback
	for _s in range(8):
		var sp := Particle.new()
		sp.shape = ParticleShape.SPARK
		sp.pos = origin + Vector2(randf_range(-16.0, 16.0), randf_range(-4.0, 4.0))
		sp.vel = Vector2(randf_range(-120.0, 120.0), randf_range(-280.0, -135.0))
		sp.gravity = 380.0
		sp.drag = 2.4
		sp.lifetime = randf_range(0.24, 0.42)
		sp.size = randf_range(7.0, 13.0)
		sp.end_size = 2.0
		sp.stroke_width = 2.4
		sp.color = color
		sp.accent = Color.WHITE
		_add_particle(sp)


func spawn_splat_dust(pos: Vector2, intensity: float = 1.0) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var power: float = clampf(intensity, 0.4, 2.5)

	# Flattened ground impact shock ring
	var ring := Particle.new()
	ring.shape = ParticleShape.RING
	ring.pos = origin + Vector2(0.0, 2.0)
	ring.lifetime = 0.28 + 0.06 * power
	ring.size = 12.0 * power
	ring.end_size = 56.0 * power
	ring.stroke_width = 3.8 * clampf(power, 0.8, 1.5)
	ring.aspect_y = 0.30
	ring.color = Color(0.95, 0.92, 0.84, 0.78)
	_add_particle(ring)

	# Wide bilateral dust clouds shooting outward along the impact surface
	var puff_count: int = clampi(int(round(12.0 * power)), 6, 30)
	for i in range(puff_count):
		var side: float = -1.0 if (i % 2 == 0) else 1.0
		var speed_x: float = side * randf_range(65.0, 220.0) * power
		var speed_y: float = randf_range(-95.0, -12.0) * power
		var p := Particle.new()
		p.shape = ParticleShape.PUFF
		p.pos = origin + Vector2(randf_range(-10.0, 10.0), randf_range(-4.0, 3.0))
		p.vel = Vector2(speed_x, speed_y)
		p.gravity = 85.0
		p.drag = randf_range(3.2, 4.8)
		p.lifetime = randf_range(0.36, 0.68)
		p.size = randf_range(7.0, 14.0) * clampf(power, 0.75, 1.45)
		p.end_size = p.size * 2.1
		p.color = Color("d6d3d1").lerp(Color("f5f5f4"), randf_range(0.0, 0.6))
		p.color.a = randf_range(0.55, 0.82)
		_add_particle(p)

	# Impact grit specks
	var grit_count: int = clampi(int(round(8.0 * power)), 4, 20)
	for _g in range(grit_count):
		var g := Particle.new()
		g.shape = ParticleShape.ROCK
		g.pos = origin + Vector2(randf_range(-10.0, 10.0), 0.0)
		g.vel = Vector2(randf_range(-180.0, 180.0) * power, randf_range(-210.0, -70.0) * power)
		g.gravity = 620.0
		g.drag = 0.8
		g.lifetime = randf_range(0.32, 0.62)
		g.size = randf_range(2.6, 5.2)
		g.end_size = g.size * 0.6
		g.rot = randf_range(0.0, TAU)
		g.angular_vel = randf_range(-12.0, 12.0)
		g.color = Color("a8a29e")
		g.accent = Color("57534e")
		g.poly = _make_rock_polygon(g.size)
		_add_particle(g)


func spawn_sweat_drop(pos: Vector2, vel: Vector2 = Vector2.ZERO) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var launch_vel: Vector2 = vel
	if launch_vel.length_squared() < 1.0:
		var side: float = -1.0 if randf() < 0.5 else 1.0
		launch_vel = Vector2(side * randf_range(48.0, 115.0), randf_range(-145.0, -80.0))

	var p := Particle.new()
	p.shape = ParticleShape.DROP
	p.pos = origin
	p.vel = launch_vel
	p.gravity = 480.0
	p.drag = 0.6
	p.lifetime = randf_range(0.42, 0.68)
	p.size = randf_range(5.5, 8.0)
	p.end_size = p.size * 0.72
	p.color = Color("38bdf8")
	p.accent = Color(0.92, 0.98, 1.0, 0.95)
	_add_particle(p)


func spawn_slime_drops(pos: Vector2, count: int = 10) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 48)
	for _i in range(clamped_count):
		var angle: float = randf_range(0.0, TAU)
		var speed: float = randf_range(40.0, 150.0)
		var p := Particle.new()
		p.shape = ParticleShape.SLIME
		p.pos = origin + Vector2(randf_range(-7.0, 7.0), randf_range(-5.0, 5.0))
		p.vel = Vector2.from_angle(angle) * speed + Vector2(0.0, randf_range(-40.0, 20.0))
		p.gravity = randf_range(420.0, 590.0)
		p.drag = 1.2
		p.lifetime = randf_range(0.42, 0.78)
		p.size = randf_range(4.2, 7.8)
		p.end_size = p.size * 0.58
		p.color = Color("f59e0b").lerp(Color("facc15"), randf_range(0.0, 0.55))
		p.color.a = 0.92
		p.accent = Color("fef9c3")
		_add_particle(p)


func spawn_feathers(pos: Vector2, count: int = 12) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 48)
	for _i in range(clamped_count):
		var angle: float = randf_range(0.0, TAU)
		var speed: float = randf_range(55.0, 165.0)
		var p := Particle.new()
		p.shape = ParticleShape.FEATHER
		p.pos = origin + Vector2(randf_range(-8.0, 8.0), randf_range(-8.0, 8.0))
		p.vel = Vector2.from_angle(angle) * speed + Vector2(0.0, randf_range(-55.0, -10.0))
		p.gravity = randf_range(46.0, 74.0)
		p.drag = randf_range(2.2, 3.2)
		p.lifetime = randf_range(0.95, 1.65)
		p.size = randf_range(7.0, 12.0)
		p.end_size = p.size
		p.flutter_amp = randf_range(42.0, 82.0)
		p.flutter_freq = randf_range(5.0, 8.5)
		p.phase = randf_range(0.0, TAU)
		p.color = Color("f8fafc").lerp(Color("e2e8f0"), randf_range(0.0, 0.45))
		p.accent = Color("94a3b8")
		_add_particle(p)


func spawn_water_splash(pos: Vector2, count: int = 14) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var ring := Particle.new()
	ring.shape = ParticleShape.RING
	ring.pos = origin + Vector2(0.0, 2.0)
	ring.lifetime = 0.34
	ring.size = 10.0
	ring.end_size = 52.0
	ring.stroke_width = 3.4
	ring.aspect_y = 0.34
	ring.color = Color(0.45, 0.92, 1.0, 0.85)
	_add_particle(ring)

	var clamped_count: int = clampi(count, 1, 48)
	for _i in range(clamped_count):
		var angle: float = randf_range(-PI * 0.92, -PI * 0.08)
		var speed: float = randf_range(85.0, 260.0)
		var p := Particle.new()
		p.shape = ParticleShape.DROP
		p.pos = origin + Vector2(randf_range(-14.0, 14.0), randf_range(-4.0, 4.0))
		p.vel = Vector2.from_angle(angle) * speed
		p.gravity = randf_range(520.0, 740.0)
		p.drag = 0.9
		p.lifetime = randf_range(0.36, 0.68)
		p.size = randf_range(4.5, 8.0)
		p.end_size = p.size * 0.6
		p.color = Color("22d3ee").lerp(Color("e0f2fe"), randf_range(0.15, 0.75))
		p.accent = Color(1.0, 1.0, 1.0, 0.95)
		_add_particle(p)


func spawn_bubbles(pos: Vector2, count: int = 8) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 32)
	for _i in range(clamped_count):
		var p := Particle.new()
		p.shape = ParticleShape.BUBBLE
		p.pos = origin + Vector2(randf_range(-12.0, 12.0), randf_range(-10.0, 10.0))
		p.vel = Vector2(randf_range(-28.0, 28.0), randf_range(-140.0, -68.0))
		p.gravity = -45.0
		p.drag = 1.6
		p.lifetime = randf_range(0.48, 0.95)
		p.size = randf_range(3.5, 7.5)
		p.end_size = p.size * 1.15
		p.flutter_amp = randf_range(22.0, 46.0)
		p.flutter_freq = randf_range(5.5, 9.5)
		p.phase = randf_range(0.0, TAU)
		p.color = Color(0.55, 0.95, 1.0, 0.75)
		p.accent = Color(1.0, 1.0, 1.0, 0.92)
		_add_particle(p)


func spawn_smoke_puffs(pos: Vector2, count: int = 8) -> void:
	var origin: Vector2 = _to_local_pos(pos)
	var clamped_count: int = clampi(count, 1, 32)
	for i in range(clamped_count):
		var p := Particle.new()
		p.shape = ParticleShape.PUFF
		p.pos = origin + Vector2(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0))
		p.vel = Vector2(randf_range(-42.0, 42.0), randf_range(-115.0, -45.0))
		p.gravity = -35.0
		p.drag = randf_range(2.2, 3.6)
		p.lifetime = randf_range(0.36, 0.65)
		p.size = randf_range(5.0, 10.0)
		p.end_size = p.size * 1.85
		var warm: Color = Color("fb923c") if (i % 3 == 0) else Color("78716c")
		p.color = warm.lerp(Color("d6d3d1"), randf_range(0.15, 0.55))
		p.color.a = randf_range(0.52, 0.80)
		_add_particle(p)


func spawn_floating_callout(
	pos: Vector2,
	text: String,
	color: Color = Color("fef08a"),
	scale_mult: float = 1.0
) -> void:
	if text.is_empty():
		return
	var origin: Vector2 = _to_local_pos(pos)
	var c := FloatingCallout.new()
	c.pos = origin
	c.vel = Vector2(randf_range(-10.0, 10.0), -64.0)
	c.text = text
	c.color = color
	c.scale_mult = clampf(scale_mult, 0.5, 2.5)
	c.lifetime = 1.15
	c.tilt = randf_range(-0.075, 0.075)
	if _callouts.size() >= MAX_CALLOUTS:
		_callouts.remove_at(0)
	_callouts.append(c)
	_was_active = true
	queue_redraw()


func clear_all() -> void:
	var had_any: bool = not _particles.is_empty() or not _callouts.is_empty()
	_particles.clear()
	_callouts.clear()
	_was_active = false
	if had_any:
		queue_redraw()


func _draw() -> void:
	for p in _particles:
		if p.delay > 0.0:
			continue
		_draw_particle(p)

	if not _callouts.is_empty():
		var font: Font = ThemeDB.fallback_font
		if font != null:
			for c in _callouts:
				_draw_callout(c, font)

	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_particle(p: Particle) -> void:
	var t: float = clampf(p.age / maxf(p.lifetime, 0.001), 0.0, 1.0)
	var fade: float = clampf(1.0 - pow(t, 1.65), 0.0, 1.0)
	var cur_size: float = lerpf(p.size, p.end_size, t)
	var col: Color = p.color
	col.a *= fade
	var ink := Color(0.11, 0.08, 0.06, clampf(col.a * 1.15, 0.0, 0.92))

	match p.shape:
		ParticleShape.PUFF:
			draw_circle(p.pos, cur_size + 1.8, Color(0.11, 0.08, 0.06, col.a * 0.72))
			draw_circle(p.pos, cur_size, col)
			var core: Color = Color(1.0, 0.98, 0.92, col.a * 0.42)
			draw_circle(p.pos + Vector2(-cur_size * 0.22, -cur_size * 0.22), cur_size * 0.44, core)

		ParticleShape.ROCK:
			var sc: float = cur_size / maxf(p.size, 0.001)
			draw_set_transform(p.pos, p.rot, Vector2(sc, sc))
			draw_colored_polygon(p.poly, col)
			if p.poly.size() >= 3:
				var closed := PackedVector2Array(p.poly)
				closed.append(p.poly[0])
				draw_polyline(closed, ink, 2.2 / maxf(sc, 0.35), true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.SHARD:
			var shard_pts := PackedVector2Array([
				Vector2(cur_size * 1.15, 0.0),
				Vector2(-cur_size * 0.25, cur_size * 0.48),
				Vector2(-cur_size * 0.95, 0.0),
				Vector2(-cur_size * 0.25, -cur_size * 0.48),
			])
			draw_set_transform(p.pos, p.rot, Vector2.ONE)
			draw_colored_polygon(shard_pts, col)
			var shard_border := PackedVector2Array(shard_pts)
			shard_border.append(shard_pts[0])
			draw_polyline(shard_border, ink, 1.8, true)
			var glint: Color = p.accent
			glint.a *= fade
			draw_line(
				Vector2(-cur_size * 0.55, -cur_size * 0.12),
				Vector2(cur_size * 0.72, 0.0),
				glint,
				1.4,
				true
			)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.SPARK:
			var dir: Vector2 = p.vel.normalized() if p.vel.length_squared() > 1.0 else Vector2.UP
			var tail_len: float = cur_size * clampf(p.vel.length() / 160.0, 0.45, 1.65)
			var tail_pos: Vector2 = p.pos - dir * tail_len
			draw_line(tail_pos - dir * 1.5, p.pos + dir * 1.5, ink, p.stroke_width + 2.6, true)
			draw_line(tail_pos.lerp(p.pos, 0.15), p.pos, col, p.stroke_width, true)
			var tip: Color = p.accent
			tip.a *= fade
			draw_circle(p.pos, maxf(1.3, p.stroke_width * 0.55), tip)

		ParticleShape.RING:
			var ring_w: float = maxf(0.8, p.stroke_width * (1.0 - t * 0.75))
			draw_set_transform(p.pos, p.rot, Vector2(1.0, p.aspect_y))
			draw_arc(Vector2.ZERO, cur_size, 0.0, TAU, 28, Color(0.11, 0.08, 0.06, col.a * 0.62), ring_w + 2.8, true)
			draw_arc(Vector2.ZERO, cur_size, 0.0, TAU, 28, col, ring_w, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.DROP:
			var angle: float = p.vel.angle() if p.vel.length_squared() > 4.0 else PI * 0.5
			var drop_pts := PackedVector2Array([
				Vector2(-cur_size * 1.35, 0.0),
				Vector2(-cur_size * 0.15, cur_size * 0.62),
				Vector2(cur_size * 0.55, cur_size * 0.52),
				Vector2(cur_size * 0.85, 0.0),
				Vector2(cur_size * 0.55, -cur_size * 0.52),
				Vector2(-cur_size * 0.15, -cur_size * 0.62),
			])
			draw_set_transform(p.pos, angle, Vector2.ONE)
			draw_colored_polygon(drop_pts, col)
			var drop_border := PackedVector2Array(drop_pts)
			drop_border.append(drop_pts[0])
			draw_polyline(drop_border, ink, 1.8, true)
			var spec: Color = p.accent
			spec.a *= fade
			draw_circle(Vector2(cur_size * 0.25, -cur_size * 0.18), maxf(1.2, cur_size * 0.22), spec)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.SLIME:
			var speed: float = p.vel.length()
			var stretch: float = clampf(1.0 + speed / 260.0, 1.0, 1.85)
			var angle: float = p.vel.angle() if speed > 4.0 else PI * 0.5
			draw_set_transform(p.pos, angle, Vector2(stretch, 1.0 / sqrt(stretch)))
			draw_circle(Vector2.ZERO, cur_size + 1.8, ink)
			draw_circle(Vector2.ZERO, cur_size, col)
			var shine: Color = p.accent
			shine.a *= fade * 0.88
			draw_circle(Vector2(cur_size * 0.22, -cur_size * 0.25), maxf(1.1, cur_size * 0.30), shine)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.FEATHER:
			var feather_pts := PackedVector2Array([
				Vector2(-cur_size * 1.05, 0.0),
				Vector2(-cur_size * 0.35, -cur_size * 0.42),
				Vector2(cur_size * 0.45, -cur_size * 0.34),
				Vector2(cur_size * 1.05, 0.0),
				Vector2(cur_size * 0.45, cur_size * 0.34),
				Vector2(-cur_size * 0.35, cur_size * 0.42),
			])
			draw_set_transform(p.pos, p.rot, Vector2.ONE)
			draw_colored_polygon(feather_pts, col)
			var feather_border := PackedVector2Array(feather_pts)
			feather_border.append(feather_pts[0])
			draw_polyline(feather_border, ink, 1.7, true)
			var quill: Color = p.accent
			quill.a *= fade * 0.8
			draw_line(Vector2(-cur_size * 0.95, 0.0), Vector2(cur_size * 0.95, 0.0), quill, 1.1, true)
			draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)

		ParticleShape.BUBBLE:
			var fill_col: Color = Color(col.r, col.g, col.b, col.a * 0.26)
			draw_circle(p.pos, cur_size, fill_col)
			draw_arc(p.pos, cur_size + 0.8, 0.0, TAU, 16, Color(0.08, 0.14, 0.18, col.a * 0.55), 2.2, true)
			draw_arc(p.pos, cur_size, 0.0, TAU, 16, col, 1.4, true)
			var glint_col: Color = p.accent
			glint_col.a *= fade
			draw_circle(p.pos + Vector2(-cur_size * 0.34, -cur_size * 0.34), maxf(1.0, cur_size * 0.22), glint_col)


func _draw_callout(c: FloatingCallout, font: Font) -> void:
	var t: float = clampf(c.age / maxf(c.lifetime, 0.001), 0.0, 1.0)
	# Elastic pop-in with overshoot during first 22% of lifetime
	var pop_scale: float = 1.0
	if t < 0.10:
		var u: float = t / 0.10
		pop_scale = lerpf(0.25, 1.32, 1.0 - pow(1.0 - u, 2.0))
	elif t < 0.22:
		var u: float = (t - 0.10) / 0.12
		pop_scale = lerpf(1.32, 1.0, u)

	var alpha: float = 1.0
	if t > 0.65:
		alpha = clampf((1.0 - t) / 0.35, 0.0, 1.0)

	var final_scale: float = pop_scale * c.scale_mult
	var font_size: int = 19
	var text_size: Vector2 = font.get_string_size(c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
	var baseline: Vector2 = Vector2(-text_size.x * 0.5, font.get_ascent(font_size) * 0.36)

	draw_set_transform(c.pos, c.tilt, Vector2(final_scale, final_scale))

	# Subtle comic burst badge behind major callouts ("CLUTCH!", "BOING!", "SPLAT!")
	if c.scale_mult >= 1.15:
		var rx: float = text_size.x * 0.58 + 12.0
		var ry: float = 17.0
		var burst_pts := PackedVector2Array()
		var spikes: int = 12
		for s in range(spikes * 2):
			var a: float = (TAU * float(s)) / float(spikes * 2)
			var r_mul: float = 1.0 if (s % 2 == 0) else 0.76
			burst_pts.append(Vector2(cos(a) * rx * r_mul, sin(a) * ry * r_mul))
		var badge_ink := Color(0.10, 0.07, 0.05, 0.82 * alpha)
		var badge_fill := Color(0.20, 0.15, 0.11, 0.86 * alpha)
		draw_colored_polygon(burst_pts, badge_fill)
		var burst_border := PackedVector2Array(burst_pts)
		burst_border.append(burst_pts[0])
		draw_polyline(burst_border, badge_ink, 2.6, true)

	# Drop shadow for extra comic punch
	var shadow_col := Color(0.08, 0.05, 0.04, 0.72 * alpha)
	draw_string(font, baseline + Vector2(1.5, 3.5), c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, shadow_col)

	# Crisp 8-direction warm comic ink outline
	var outline_col := Color(0.09, 0.06, 0.04, 0.98 * alpha)
	var outline_offsets: Array[Vector2] = [
		Vector2(-2.2, 0.0),
		Vector2(2.2, 0.0),
		Vector2(0.0, -2.2),
		Vector2(0.0, 2.2),
		Vector2(-1.6, -1.6),
		Vector2(1.6, -1.6),
		Vector2(-1.6, 1.6),
		Vector2(1.6, 1.6),
	]
	for off in outline_offsets:
		draw_string(font, baseline + off, c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, outline_col)

	# Foreground text
	var fill_col: Color = c.color
	fill_col.a *= alpha
	draw_string(font, baseline, c.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, fill_col)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _add_particle(p: Particle) -> void:
	if _particles.size() >= MAX_PARTICLES:
		_particles.remove_at(0)
	_particles.append(p)
	_was_active = true
	queue_redraw()


func _to_local_pos(world_pos: Vector2) -> Vector2:
	if is_inside_tree():
		return to_local(world_pos)
	return world_pos


func _make_rock_polygon(radius: float) -> PackedVector2Array:
	var verts := PackedVector2Array()
	var sides: int = randi_range(4, 6)
	for i in range(sides):
		var a: float = (TAU * float(i) / float(sides)) + randf_range(-0.24, 0.24)
		var r: float = radius * randf_range(0.68, 1.15)
		verts.append(Vector2.from_angle(a) * r)
	return verts
