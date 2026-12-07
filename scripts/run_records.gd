class_name RunRecords
extends RefCounted

## Persistent personal-best records, stage splits, RIP fall markers, and unlockable hats.

const DEFAULT_RECORDS_PATH: String = "user://two_mice_records.cfg"
const MAX_RIP_MARKERS: int = 8

const HAT_CATALOG: Array[Dictionary] = [
	{"id": "default", "name": "Hard Hat", "unlock_hint": "Starter gear"},
	{"id": "headband", "name": "Ninja Headband", "unlock_hint": "1 Clutch Save or 30 m PB"},
	{"id": "clown", "name": "Clown Nose & Wig", "unlock_hint": "10 Heavy Falls"},
	{"id": "viking", "name": "Viking Helmet", "unlock_hint": "Reach 100 m PB"},
	{"id": "crown", "name": "Summit Crown", "unlock_hint": "Reach the Summit"},
	{"id": "diver", "name": "Diver Helmet", "unlock_hint": "Reach 230 m (Stage 11)"},
	{"id": "icarus", "name": "Icarus Laurel", "unlock_hint": "Reach 315 m (Stage 14)"},
	{"id": "astro", "name": "Astronaut Helmet", "unlock_hint": "Reach 405 m (Stage 17)"},
	{"id": "apex_halo", "name": "Apex Halo", "unlock_hint": "Conquer the 466 m Summit"},
]

var records_path: String = DEFAULT_RECORDS_PATH
var best_height_meters: float = 0.0
var best_time_sec: float = -1.0
var best_stage_splits: Dictionary = {}
var total_falls: int = 0
var total_meters_fallen: float = 0.0
var total_clutch_saves: int = 0
var summit_clears: int = 0
var rip_markers: Array[Dictionary] = []
var selected_hat: String = "default"


func load_records(path: String = DEFAULT_RECORDS_PATH) -> void:
	records_path = path
	_reset_defaults()

	var cfg: ConfigFile = ConfigFile.new()
	if cfg.load(records_path) != OK:
		return

	best_height_meters = maxf(0.0, float(cfg.get_value("records", "best_height_meters", 0.0)))
	best_time_sec = float(cfg.get_value("records", "best_time_sec", -1.0))
	total_falls = maxi(0, int(cfg.get_value("stats", "total_falls", 0)))
	total_meters_fallen = maxf(0.0, float(cfg.get_value("stats", "total_meters_fallen", 0.0)))
	total_clutch_saves = maxi(0, int(cfg.get_value("stats", "total_clutch_saves", 0)))
	summit_clears = maxi(0, int(cfg.get_value("stats", "summit_clears", 0)))

	best_stage_splits.clear()
	if cfg.has_section("stage_splits"):
		var split_keys: PackedStringArray = cfg.get_section_keys("stage_splits")
		for key_str in split_keys:
			if key_str.is_valid_int():
				var idx: int = int(key_str)
				var split_val: float = float(cfg.get_value("stage_splits", key_str, -1.0))
				if split_val >= 0.0:
					best_stage_splits[idx] = split_val
	else:
		var raw_splits: Variant = cfg.get_value("records", "best_stage_splits", {})
		if raw_splits is Dictionary:
			var splits_dict: Dictionary = raw_splits as Dictionary
			for k in splits_dict.keys():
				var k_str: String = str(k)
				if k_str.is_valid_int():
					var split_val: float = float(splits_dict[k])
					if split_val >= 0.0:
						best_stage_splits[int(k_str)] = split_val

	rip_markers.clear()
	var raw_rips: Variant = cfg.get_value("records", "rip_markers", [])
	if raw_rips is Array:
		var rips_arr: Array = raw_rips as Array
		for entry in rips_arr:
			if entry is Dictionary:
				var d: Dictionary = entry as Dictionary
				rip_markers.append({
					"peak_y": float(d.get("peak_y", 0.0)),
					"drop_meters": float(d.get("drop_meters", 0.0)),
					"stage_name": str(d.get("stage_name", "")),
					"cause": str(d.get("cause", "")),
				})
	_sort_and_trim_rip_markers()

	var loaded_hat: String = str(cfg.get_value("cosmetics", "selected_hat", "default"))
	selected_hat = loaded_hat if is_hat_unlocked(loaded_hat) else "default"


func save_records() -> void:
	var cfg: ConfigFile = ConfigFile.new()
	cfg.set_value("records", "best_height_meters", best_height_meters)
	cfg.set_value("records", "best_time_sec", best_time_sec)
	cfg.set_value("records", "rip_markers", rip_markers)

	for k in best_stage_splits.keys():
		cfg.set_value("stage_splits", str(k), float(best_stage_splits[k]))

	cfg.set_value("stats", "total_falls", total_falls)
	cfg.set_value("stats", "total_meters_fallen", total_meters_fallen)
	cfg.set_value("stats", "total_clutch_saves", total_clutch_saves)
	cfg.set_value("stats", "summit_clears", summit_clears)
	cfg.set_value("cosmetics", "selected_hat", selected_hat)

	cfg.save(records_path)


func record_peak_height(meters: float) -> bool:
	if meters > best_height_meters:
		best_height_meters = meters
		save_records()
		return true
	return false


func record_stage_split(stage_idx: int, elapsed_sec: float) -> float:
	if best_stage_splits.has(stage_idx):
		var prev_best: float = float(best_stage_splits[stage_idx])
		var delta: float = elapsed_sec - prev_best
		if elapsed_sec < prev_best:
			best_stage_splits[stage_idx] = elapsed_sec
			save_records()
		return delta

	best_stage_splits[stage_idx] = elapsed_sec
	save_records()
	return NAN


func record_fall(peak_y: float, drop_meters: float, stage_name: String, cause: String) -> void:
	total_falls += 1
	total_meters_fallen += maxf(0.0, drop_meters)
	rip_markers.append({
		"peak_y": peak_y,
		"drop_meters": drop_meters,
		"stage_name": stage_name,
		"cause": cause,
	})
	_sort_and_trim_rip_markers()
	save_records()


func record_clutch_save() -> void:
	total_clutch_saves += 1
	save_records()


func record_summit_clear(time_sec: float, purist: bool) -> bool:
	summit_clears += 1
	var is_new_best: bool = false
	if purist and time_sec >= 0.0 and (best_time_sec < 0.0 or time_sec < best_time_sec):
		best_time_sec = time_sec
		is_new_best = true
	save_records()
	return is_new_best


func is_hat_unlocked(hat_id: String) -> bool:
	match hat_id:
		"default":
			return true
		"headband":
			return total_clutch_saves >= 1 or best_height_meters >= 30.0
		"clown":
			return total_falls >= 10
		"viking":
			return best_height_meters >= 100.0
		"crown":
			return summit_clears >= 1
		"diver":
			return best_height_meters >= 230.0
		"icarus":
			return best_height_meters >= 315.0
		"astro":
			return best_height_meters >= 405.0
		"apex_halo":
			return summit_clears >= 1
		_:
			return false


func get_unlocked_hats() -> Array[String]:
	var unlocked: Array[String] = []
	for entry in HAT_CATALOG:
		var hat_id: String = str(entry.get("id", ""))
		if not hat_id.is_empty() and is_hat_unlocked(hat_id):
			unlocked.append(hat_id)
	return unlocked


func get_hat_info(hat_id: String) -> Dictionary:
	for entry in HAT_CATALOG:
		if str(entry.get("id", "")) == hat_id:
			return entry.duplicate()
	return {}


func set_selected_hat(hat_id: String) -> bool:
	if not is_hat_unlocked(hat_id):
		return false
	selected_hat = hat_id
	save_records()
	return true


func _reset_defaults() -> void:
	best_height_meters = 0.0
	best_time_sec = -1.0
	best_stage_splits = {}
	total_falls = 0
	total_meters_fallen = 0.0
	total_clutch_saves = 0
	summit_clears = 0
	rip_markers = []
	selected_hat = "default"


func _sort_and_trim_rip_markers() -> void:
	rip_markers.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return float(a.get("drop_meters", 0.0)) > float(b.get("drop_meters", 0.0))
	)
	if rip_markers.size() > MAX_RIP_MARKERS:
		rip_markers.resize(MAX_RIP_MARKERS)
