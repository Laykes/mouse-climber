class_name AtmosphereOverlay
extends CanvasLayer

## Screen-space atmospheric finishing pass (GL Compatibility safe):
## - Warm cinematic vignette + subtle paper/comic grain to unify multiplane layers
## - Soft overhead sun-shaft glaze that shifts gently with biome warmth
## - Dynamic radial comic speedlines during fast falls, dynos, or high tension

var _shader_rect: ColorRect = null
var _shader_mat: ShaderMaterial = null
var _speedlines_node: Control = null

var _time: float = 0.0
var _speedline_intensity: float = 0.0
var _tension_vignette: float = 0.0
var _biome_tint: Color = Color(1.0, 0.96, 0.88, 1.0)


class _ComicSpeedlines extends Control:
	var intensity: float = 0.0
	var anim_time: float = 0.0
	var accent_color: Color = Color(1.0, 0.96, 0.85, 1.0)

	func _draw() -> void:
		if intensity <= 0.02:
			return
		var sz: Vector2 = size
		if sz.x < 10.0 or sz.y < 10.0:
			return
		var center: Vector2 = sz * 0.5
		var max_r: float = sz.length() * 0.58
		var line_count: int = 34
		var flicker_step: float = floor(anim_time * 18.0)

		for i in range(line_count):
			var base_ang: float = (TAU * float(i)) / float(line_count)
			var jitter: float = sin(float(i) * 12.9898 + flicker_step * 7.233) * 0.055
			var ang: float = base_ang + jitter
			var dir := Vector2(cos(ang), sin(ang))
			var perp := Vector2(-dir.y, dir.x)

			var len_hash: float = 0.5 + 0.5 * sin(float(i) * 43.17 + flicker_step * 3.91)
			var inner_r: float = lerpf(max_r * 0.82, max_r * 0.44, intensity * (0.65 + 0.35 * len_hash))
			var outer_r: float = max_r * 1.04
			var half_w: float = lerpf(1.4, 5.2, intensity * len_hash)

			var p_in: Vector2 = center + dir * inner_r
			var p_out_a: Vector2 = center + dir * outer_r + perp * half_w
			var p_out_b: Vector2 = center + dir * outer_r - perp * half_w

			var ink_col := Color(0.08, 0.06, 0.05, 0.32 * intensity)
			var fill_col := Color(accent_color.r, accent_color.g, accent_color.b, 0.42 * intensity * (0.55 + 0.45 * len_hash))
			draw_colored_polygon(PackedVector2Array([
				p_in - dir * 3.0,
				p_out_a + perp * 1.6,
				p_out_b - perp * 1.6,
			]), ink_col)
			draw_colored_polygon(PackedVector2Array([p_in, p_out_a, p_out_b]), fill_col)


func _ready() -> void:
	layer = 5
	_build_layers()


func _build_layers() -> void:
	if _shader_rect != null:
		return

	var shader := Shader.new()
	shader.code = """
shader_type canvas_item;

uniform float time_sec = 0.0;
uniform float vignette_strength : hint_range(0.0, 1.0) = 0.28;
uniform float tension_pulse : hint_range(0.0, 1.0) = 0.0;
uniform float grain_amount : hint_range(0.0, 0.12) = 0.026;
uniform vec4 top_light_color : source_color = vec4(1.0, 0.94, 0.80, 0.11);
uniform vec4 vignette_color : source_color = vec4(0.07, 0.05, 0.04, 1.0);

float hash12(vec2 p) {
	vec3 p3 = fract(vec3(p.xyx) * 0.1031);
	p3 += dot(p3, p3.yzx + 33.33);
	return fract((p3.x + p3.y) * p3.z);
}

void fragment() {
	vec2 uv = UV;
	vec2 centered = (uv - vec2(0.5)) * vec2(1.12, 1.0);
	float dist = length(centered);

	// Soft warm vignette (intensifies slightly under extreme grip tension)
	float vig = smoothstep(0.42, 0.92, dist) * (vignette_strength + tension_pulse * 0.22);

	// Overhead sun-shafts / comic atmosphere glaze from top-right
	float ray_coord = uv.x * 5.2 - uv.y * 2.4;
	float rays = 0.55 + 0.45 * sin(ray_coord * 3.1 + time_sec * 0.22) * sin(ray_coord * 1.7 - time_sec * 0.14);
	float top_falloff = pow(clamp(1.0 - uv.y * 1.18, 0.0, 1.0), 1.65);
	float sun_alpha = top_falloff * rays * top_light_color.a;

	// Subtle animated vintage comic paper grain
	float n = hash12(floor(FRAGCOORD.xy * 0.5) + floor(time_sec * 12.0) * 19.3) - 0.5;
	vec3 warm_grain = vec3(0.96, 0.91, 0.82) * (n * grain_amount);

	// Combine vignette darkening, warm overhead glow, and tension tint
	vec3 tension_col = vec3(0.75, 0.14, 0.10);
	vec3 edge_col = mix(vignette_color.rgb, tension_col, tension_pulse * 0.45);

	float total_alpha = clamp(vig + sun_alpha + abs(n) * grain_amount, 0.0, 0.85);
	vec3 out_rgb = edge_col * vig + top_light_color.rgb * sun_alpha + max(warm_grain, vec3(0.0));
	if (total_alpha > 0.001) {
		out_rgb /= total_alpha;
	}
	COLOR = vec4(out_rgb, total_alpha);
}
"""
	_shader_mat = ShaderMaterial.new()
	_shader_mat.shader = shader

	_shader_rect = ColorRect.new()
	_shader_rect.name = "AtmosphereFilter"
	_shader_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_shader_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_shader_rect.color = Color.WHITE
	_shader_rect.material = _shader_mat
	add_child(_shader_rect)

	_speedlines_node = _ComicSpeedlines.new()
	_speedlines_node.name = "ComicSpeedlines"
	_speedlines_node.set_anchors_preset(Control.PRESET_FULL_RECT)
	_speedlines_node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_speedlines_node)


func update_atmosphere(
	delta: float,
	speedline_target: float,
	tension_target: float,
	accent_color: Color = Color(1.0, 0.94, 0.80, 1.0),
	speedline_color: Color = Color(1.0, 0.96, 0.85, 1.0)
) -> void:
	_time += clampf(delta, 0.0, 0.1)
	var smooth: float = clampf(delta * 9.0, 0.0, 1.0)
	_speedline_intensity = lerpf(_speedline_intensity, clampf(speedline_target, 0.0, 1.0), smooth)
	_tension_vignette = lerpf(_tension_vignette, clampf(tension_target, 0.0, 1.0), smooth)
	_biome_tint = _biome_tint.lerp(accent_color, clampf(delta * 2.5, 0.0, 1.0))

	if _shader_mat != null:
		_shader_mat.set_shader_parameter("time_sec", _time)
		_shader_mat.set_shader_parameter("tension_pulse", _tension_vignette)
		var light_col := Color(
			lerpf(1.0, _biome_tint.r, 0.35),
			lerpf(0.94, _biome_tint.g, 0.35),
			lerpf(0.80, _biome_tint.b, 0.35),
			0.11
		)
		_shader_mat.set_shader_parameter("top_light_color", light_col)

	if _speedlines_node != null:
		var sl := _speedlines_node as _ComicSpeedlines
		sl.intensity = _speedline_intensity
		sl.anim_time = _time
		sl.accent_color = speedline_color
		sl.queue_redraw()
