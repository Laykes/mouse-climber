class_name GhostRecorder
extends RefCounted

## Records and replays timestamped climber + hand poses for PB ghost runs.

const DEFAULT_GHOST_PATH: String = "user://best_ghost.json"
const SAMPLE_INTERVAL: float = 0.05

var _recorded_samples: Array[Dictionary] = []
var _playback_samples: Array[Dictionary] = []
var _last_sample_time: float = -INF
var _is_recording: bool = false


func start_recording() -> void:
	_recorded_samples.clear()
	_last_sample_time = -INF
	_is_recording = true


func record_sample(
	t: float,
	climber_pos: Vector2,
	left_pos: Vector2,
	right_pos: Vector2,
	left_anchored: bool,
	right_anchored: bool
) -> void:
	if not _recorded_samples.is_empty() and (t - _last_sample_time) < SAMPLE_INTERVAL:
		return

	_last_sample_time = t
	_recorded_samples.append({
		"t": t,
		"pos": climber_pos,
		"left_pos": left_pos,
		"right_pos": right_pos,
		"left_anchored": left_anchored,
		"right_anchored": right_anchored,
	})


func get_recorded_samples() -> Array[Dictionary]:
	var copy: Array[Dictionary] = []
	for s in _recorded_samples:
		copy.append(s.duplicate())
	return copy


func set_playback_samples(samples: Array[Dictionary]) -> void:
	_playback_samples.clear()
	for raw in samples:
		var parsed: Dictionary = _normalize_sample(raw)
		if not parsed.is_empty():
			_playback_samples.append(parsed)
	_playback_samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("t", 0.0)) < float(b.get("t", 0.0))
	)


func save_best_ghost(path: String = DEFAULT_GHOST_PATH) -> bool:
	var source: Array[Dictionary] = _recorded_samples
	if source.is_empty() and not _is_recording:
		source = _playback_samples
	if source.is_empty():
		return false

	var serialized: Array[Dictionary] = []
	for s in source:
		var pos: Vector2 = _extract_vec2(s.get("pos", Vector2.ZERO))
		var lpos: Vector2 = _extract_vec2(s.get("left_pos", Vector2.ZERO))
		var rpos: Vector2 = _extract_vec2(s.get("right_pos", Vector2.ZERO))
		serialized.append({
			"t": float(s.get("t", 0.0)),
			"x": pos.x,
			"y": pos.y,
			"lx": lpos.x,
			"ly": lpos.y,
			"rx": rpos.x,
			"ry": rpos.y,
			"la": bool(s.get("left_anchored", false)),
			"ra": bool(s.get("right_anchored", false)),
		})

	var payload: Dictionary = {
		"version": 1,
		"samples": serialized,
	}
	var json_text: String = JSON.stringify(payload)
	var file: FileAccess = FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(json_text)
	file.close()
	return true


func load_best_ghost(path: String = DEFAULT_GHOST_PATH) -> bool:
	_playback_samples.clear()
	if not FileAccess.file_exists(path):
		return false

	var file: FileAccess = FileAccess.open(path, FileAccess.READ)
	if file == null:
		return false
	var text: String = file.get_as_text()
	file.close()

	var parsed: Variant = JSON.parse_string(text)
	var raw_list: Array = []
	if parsed is Dictionary:
		var parsed_dict: Dictionary = parsed as Dictionary
		var samples_var: Variant = parsed_dict.get("samples", [])
		if samples_var is Array:
			raw_list = samples_var as Array
	elif parsed is Array:
		raw_list = parsed as Array
	else:
		return false

	for entry in raw_list:
		if entry is Dictionary:
			var normalized: Dictionary = _normalize_sample(entry as Dictionary)
			if not normalized.is_empty():
				_playback_samples.append(normalized)

	_playback_samples.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("t", 0.0)) < float(b.get("t", 0.0))
	)
	return not _playback_samples.is_empty()


func has_playback() -> bool:
	return not _playback_samples.is_empty()


func sample_playback(t: float) -> Dictionary:
	if _playback_samples.is_empty():
		return {"valid": false}

	var first: Dictionary = _playback_samples[0]
	var first_t: float = float(first.get("t", 0.0))
	if _playback_samples.size() == 1 or t <= first_t:
		return _build_playback_result(first)

	var last_idx: int = _playback_samples.size() - 1
	var last: Dictionary = _playback_samples[last_idx]
	var last_t: float = float(last.get("t", 0.0))
	if t >= last_t:
		return _build_playback_result(last)

	# Binary search for interval [lo, lo + 1] containing t
	var lo: int = 0
	var hi: int = last_idx
	while lo + 1 < hi:
		var mid: int = (lo + hi) >> 1
		var mid_t: float = float(_playback_samples[mid].get("t", 0.0))
		if mid_t <= t:
			lo = mid
		else:
			hi = mid

	var s0: Dictionary = _playback_samples[lo]
	var s1: Dictionary = _playback_samples[lo + 1]
	var t0: float = float(s0.get("t", 0.0))
	var t1: float = float(s1.get("t", 0.0))
	var span: float = t1 - t0
	var alpha: float = clampf((t - t0) / span, 0.0, 1.0) if span > 0.00001 else 0.0

	var p0: Vector2 = _extract_vec2(s0.get("pos", Vector2.ZERO))
	var p1: Vector2 = _extract_vec2(s1.get("pos", Vector2.ZERO))
	var l0: Vector2 = _extract_vec2(s0.get("left_pos", Vector2.ZERO))
	var l1: Vector2 = _extract_vec2(s1.get("left_pos", Vector2.ZERO))
	var r0: Vector2 = _extract_vec2(s0.get("right_pos", Vector2.ZERO))
	var r1: Vector2 = _extract_vec2(s1.get("right_pos", Vector2.ZERO))

	var pick_next: bool = alpha >= 0.5
	var left_anc: bool = bool(s1.get("left_anchored", false)) if pick_next else bool(s0.get("left_anchored", false))
	var right_anc: bool = bool(s1.get("right_anchored", false)) if pick_next else bool(s0.get("right_anchored", false))

	return {
		"valid": true,
		"pos": p0.lerp(p1, alpha),
		"left_pos": l0.lerp(l1, alpha),
		"right_pos": r0.lerp(r1, alpha),
		"left_anchored": left_anc,
		"right_anchored": right_anc,
	}


func _build_playback_result(s: Dictionary) -> Dictionary:
	return {
		"valid": true,
		"pos": _extract_vec2(s.get("pos", Vector2.ZERO)),
		"left_pos": _extract_vec2(s.get("left_pos", Vector2.ZERO)),
		"right_pos": _extract_vec2(s.get("right_pos", Vector2.ZERO)),
		"left_anchored": bool(s.get("left_anchored", false)),
		"right_anchored": bool(s.get("right_anchored", false)),
	}


func _normalize_sample(raw: Dictionary) -> Dictionary:
	if not raw.has("t"):
		return {}

	var t: float = float(raw.get("t", 0.0))
	var pos: Vector2 = Vector2.ZERO
	if raw.has("pos"):
		pos = _extract_vec2(raw.get("pos", Vector2.ZERO))
	else:
		pos = Vector2(float(raw.get("x", 0.0)), float(raw.get("y", 0.0)))

	var left_pos: Vector2 = Vector2.ZERO
	if raw.has("left_pos"):
		left_pos = _extract_vec2(raw.get("left_pos", Vector2.ZERO))
	else:
		left_pos = Vector2(float(raw.get("lx", 0.0)), float(raw.get("ly", 0.0)))

	var right_pos: Vector2 = Vector2.ZERO
	if raw.has("right_pos"):
		right_pos = _extract_vec2(raw.get("right_pos", Vector2.ZERO))
	else:
		right_pos = Vector2(float(raw.get("rx", 0.0)), float(raw.get("ry", 0.0)))

	var left_anc: bool = bool(raw.get("left_anchored", raw.get("la", false)))
	var right_anc: bool = bool(raw.get("right_anchored", raw.get("ra", false)))

	return {
		"t": t,
		"pos": pos,
		"left_pos": left_pos,
		"right_pos": right_pos,
		"left_anchored": left_anc,
		"right_anchored": right_anc,
	}


func _extract_vec2(v: Variant) -> Vector2:
	if v is Vector2:
		return v as Vector2
	if v is Array:
		var arr: Array = v as Array
		if arr.size() >= 2:
			return Vector2(float(arr[0]), float(arr[1]))
	if v is Dictionary:
		var d: Dictionary = v as Dictionary
		return Vector2(float(d.get("x", 0.0)), float(d.get("y", 0.0)))
	return Vector2.ZERO
