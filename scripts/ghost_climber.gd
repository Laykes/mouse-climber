class_name GhostClimber
extends Node2D

## Visual replay node rendering a translucent glowing cyan/white PB ghost climber
## with 2-bone IK arms, hand rings, and a subtle "PB GHOST" label above the head.

const SHOULDER_OFFSET_X: float = 24.0
const SHOULDER_OFFSET_Y: float = -14.0
const ARM_SEGMENT_LEN: float = 94.0

const GHOST_AURA_COLOR: Color = Color(0.20, 0.90, 1.0, 0.14)
const GHOST_FILL_COLOR: Color = Color(0.45, 0.94, 1.0, 0.30)
const GHOST_OUTLINE_COLOR: Color = Color(0.86, 0.99, 1.0, 0.68)
const GHOST_ARM_GLOW_COLOR: Color = Color(0.28, 0.92, 1.0, 0.22)
const GHOST_ARM_CORE_COLOR: Color = Color(0.82, 0.98, 1.0, 0.62)
const GHOST_ANCHOR_FILL_COLOR: Color = Color(0.88, 1.0, 1.0, 0.58)
const GHOST_FREE_FILL_COLOR: Color = Color(0.40, 0.92, 1.0, 0.22)
const GHOST_LABEL_BG_COLOR: Color = Color(0.04, 0.14, 0.20, 0.45)
const GHOST_LABEL_TEXT_COLOR: Color = Color(0.82, 0.98, 1.0, 0.78)

var _left_hand_world: Vector2 = Vector2(-68.0, -48.0)
var _right_hand_world: Vector2 = Vector2(68.0, -48.0)
var _left_anchored: bool = false
var _right_anchored: bool = false
var _has_sample: bool = false


func _ready() -> void:
	visible = _has_sample


func apply_sample(sample: Dictionary) -> void:
	var is_valid: bool = bool(sample.get("valid", false))
	if not is_valid:
		_has_sample = false
		visible = false
		return

	_has_sample = true
	visible = true

	var pos_var: Variant = sample.get("pos", global_position)
	if pos_var is Vector2:
		global_position = pos_var as Vector2

	var left_var: Variant = sample.get("left_pos", global_position + Vector2(-68.0, -48.0))
	if left_var is Vector2:
		_left_hand_world = left_var as Vector2

	var right_var: Variant = sample.get("right_pos", global_position + Vector2(68.0, -48.0))
	if right_var is Vector2:
		_right_hand_world = right_var as Vector2

	_left_anchored = bool(sample.get("left_anchored", false))
	_right_anchored = bool(sample.get("right_anchored", false))
	queue_redraw()


func _draw() -> void:
	if not _has_sample:
		return

	var left_shoulder: Vector2 = Vector2(-SHOULDER_OFFSET_X, SHOULDER_OFFSET_Y)
	var right_shoulder: Vector2 = Vector2(SHOULDER_OFFSET_X, SHOULDER_OFFSET_Y)
	var left_hand: Vector2 = to_local(_left_hand_world)
	var right_hand: Vector2 = to_local(_right_hand_world)

	# Soft translucent aura behind silhouette
	draw_circle(Vector2(0.0, -6.0), 34.0, GHOST_AURA_COLOR)
	draw_circle(Vector2(0.0, -31.0), 21.0, GHOST_AURA_COLOR)

	# Bent IK/elbow arms
	_draw_ghost_arm(left_shoulder, left_hand, true)
	_draw_ghost_arm(right_shoulder, right_hand, false)

	# Dangling ghost legs
	var left_hip: Vector2 = Vector2(-9.0, 14.0)
	var right_hip: Vector2 = Vector2(9.0, 14.0)
	var left_foot: Vector2 = Vector2(-12.0, 36.0)
	var right_foot: Vector2 = Vector2(12.0, 36.0)
	draw_line(left_hip, left_foot, GHOST_FILL_COLOR, 9.0, true)
	draw_line(right_hip, right_foot, GHOST_FILL_COLOR, 9.0, true)
	draw_line(left_hip, left_foot, GHOST_OUTLINE_COLOR, 2.0, true)
	draw_line(right_hip, right_foot, GHOST_OUTLINE_COLOR, 2.0, true)
	draw_circle(left_foot, 4.5, GHOST_OUTLINE_COLOR)
	draw_circle(right_foot, 4.5, GHOST_OUTLINE_COLOR)

	# Ghost torso silhouette
	var torso_rect: Rect2 = Rect2(Vector2(-15.0, -18.0), Vector2(30.0, 34.0))
	draw_rect(torso_rect, GHOST_FILL_COLOR, true)
	draw_rect(torso_rect, GHOST_OUTLINE_COLOR, false, 2.0)

	# Ghost head & helmet halo
	var head_center: Vector2 = Vector2(0.0, -31.0)
	draw_circle(head_center, 14.0, GHOST_FILL_COLOR)
	draw_arc(head_center, 14.0, 0.0, TAU, 24, GHOST_OUTLINE_COLOR, 2.0, true)
	draw_arc(head_center, 15.0, PI * 0.92, TAU + 0.25, 20, Color(0.92, 1.0, 1.0, 0.72), 3.5, true)
	draw_circle(head_center + Vector2(-4.5, -1.0), 2.0, Color(0.95, 1.0, 1.0, 0.80))
	draw_circle(head_center + Vector2(4.5, -1.0), 2.0, Color(0.95, 1.0, 1.0, 0.80))

	# Ghost hand rings
	_draw_ghost_hand(left_hand, _left_anchored)
	_draw_ghost_hand(right_hand, _right_anchored)

	# Subtle "PB GHOST" label above head
	var font: Font = ThemeDB.fallback_font
	if font != null:
		var label_text: String = "PB GHOST"
		var font_size: int = 12
		var text_size: Vector2 = font.get_string_size(label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
		var text_pos: Vector2 = Vector2(-text_size.x * 0.5, -54.0)
		var bg_rect: Rect2 = Rect2(
			text_pos + Vector2(-5.0, -text_size.y + 1.0),
			text_size + Vector2(10.0, 4.0)
		)
		draw_rect(bg_rect, GHOST_LABEL_BG_COLOR, true)
		draw_string(font, text_pos, label_text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, GHOST_LABEL_TEXT_COLOR)


func _draw_ghost_arm(shoulder: Vector2, hand: Vector2, is_left: bool) -> void:
	var elbow: Vector2 = _solve_two_bone_ik(shoulder, hand, ARM_SEGMENT_LEN, ARM_SEGMENT_LEN, is_left)
	var pts: PackedVector2Array = PackedVector2Array([shoulder, elbow, hand])
	draw_polyline(pts, GHOST_ARM_GLOW_COLOR, 10.0, true)
	draw_polyline(pts, GHOST_ARM_CORE_COLOR, 4.0, true)
	draw_circle(elbow, 3.5, GHOST_OUTLINE_COLOR)


func _draw_ghost_hand(pos: Vector2, anchored: bool) -> void:
	if anchored:
		draw_circle(pos, 15.0, GHOST_AURA_COLOR)
		draw_circle(pos, 11.5, GHOST_ANCHOR_FILL_COLOR)
		draw_arc(pos, 13.5, 0.0, TAU, 22, Color(0.95, 1.0, 1.0, 0.85), 2.2, true)
		draw_circle(pos, 4.0, Color(1.0, 1.0, 1.0, 0.90))
	else:
		draw_circle(pos, 9.5, GHOST_FREE_FILL_COLOR)
		draw_arc(pos, 10.5, 0.0, TAU, 22, GHOST_OUTLINE_COLOR, 2.2, true)
		draw_circle(pos, 3.0, GHOST_OUTLINE_COLOR)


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
	var perp: Vector2 = Vector2(-dir.y, dir.x)
	var c1: Vector2 = root + dir * a + perp * h
	var c2: Vector2 = root + dir * a - perp * h
	var outward: Vector2 = Vector2(-1.0 if is_left else 1.0, 0.45).normalized()
	var mid: Vector2 = (root + target) * 0.5
	return c1 if (c1 - mid).dot(outward) >= (c2 - mid).dot(outward) else c2
