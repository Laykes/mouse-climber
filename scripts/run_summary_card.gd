class_name RunSummaryCard
extends RefCounted

## Computes run ranks, formats high-hype VictoryOverlay summary cards,
## and exports shareable PNG snapshots of the current viewport.


static func compute_rank(time_sec: float, falls: int, purist: bool) -> String:
	if purist and time_sec <= 480.0 and falls == 0:
		return "S+"
	if purist and time_sec <= 720.0 and falls <= 3:
		return "S"
	if (purist and time_sec <= 1140.0 and falls <= 10) or (not purist and time_sec <= 720.0 and falls <= 3):
		return "A"
	if time_sec <= 1680.0:
		return "B"
	return "C"


static func build_summary_text(stats: Dictionary) -> String:
	var time_sec: float = float(stats.get("time_sec", 0.0))
	var best_time_sec: float = float(stats.get("best_time_sec", -1.0))
	var falls: int = int(stats.get("falls", 0))
	var meters_fallen: float = float(stats.get("meters_fallen", 0.0))
	var clutch_saves: int = int(stats.get("clutch_saves", 0))
	var purist: bool = bool(stats.get("purist", true))
	var coop: bool = bool(stats.get("coop", false))
	var coop_summary: String = str(stats.get("coop_summary", "")).strip_edges()
	var mode_name: String = str(stats.get("mode_name", "Dual-Mouse")).strip_edges()
	var is_pb_time: bool = bool(stats.get("is_pb_time", false))

	var rank: String = str(stats.get("rank", "")).strip_edges().to_upper()
	if rank.is_empty():
		rank = compute_rank(time_sec, falls, purist)

	var raw_hats: Variant = stats.get("new_hats", [])
	var new_hats: Array = raw_hats if raw_hats is Array else []

	var lines: PackedStringArray = PackedStringArray()
	lines.append("RANK %s  •  %s" % [rank, _rank_hype_tagline(rank, falls, purist)])

	var time_line: String = "Climb Time: %s" % _format_time(time_sec)
	if is_pb_time:
		time_line += "  [NEW PB!]"
	lines.append(time_line)

	if best_time_sec >= 0.0:
		lines.append("Best Time: %s" % _format_time(best_time_sec))
	elif not purist:
		lines.append("Best Time: -- (Practice Run)")

	if falls <= 0:
		lines.append("Falls: 0  (FLAWLESS ASCENT!)")
	elif meters_fallen > 0.05:
		lines.append("Falls: %d  (-%.1f m lost)" % [falls, meters_fallen])
	else:
		lines.append("Falls: %d" % falls)

	if clutch_saves > 0:
		var save_word: String = "save" if clutch_saves == 1 else "saves"
		lines.append("Clutch Saves: %d (%s from the abyss!)" % [clutch_saves, save_word])
	elif stats.has("clutch_saves"):
		lines.append("Clutch Saves: 0")

	var run_label: String = "Purist (No Checkpoints)" if purist else "Practice"
	if coop:
		run_label += " · Co-op"
	lines.append("Run: %s" % run_label)

	if not mode_name.is_empty():
		lines.append("Input: %s" % mode_name)

	if coop and not coop_summary.is_empty():
		lines.append("Co-op: %s" % coop_summary)

	if not new_hats.is_empty():
		var hat_names: PackedStringArray = PackedStringArray()
		for item: Variant in new_hats:
			var label: String = str(item).strip_edges()
			if not label.is_empty():
				hat_names.append(label)
		if not hat_names.is_empty():
			var hat_prefix: String = "NEW HAT UNLOCKED" if hat_names.size() == 1 else "NEW HATS UNLOCKED"
			lines.append("%s: %s!" % [hat_prefix, ", ".join(hat_names)])

	return "\n".join(lines)


static func save_viewport_card(viewport: Viewport, out_path: String = "") -> String:
	if DisplayServer.get_name() == "headless" or viewport == null:
		return ""

	var tex: ViewportTexture = viewport.get_texture()
	if tex == null:
		return ""

	var img: Image = tex.get_image()
	if img == null or img.is_empty():
		return ""

	var target_path: String = out_path.strip_edges()
	if target_path.is_empty():
		target_path = "user://run_card_%d.png" % int(Time.get_unix_time_from_system())

	var base_dir: String = target_path.get_base_dir()
	if not base_dir.is_empty() and base_dir != "user://" and base_dir != "res://":
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(base_dir))

	var err: Error = img.save_png(target_path)
	if err != OK:
		return ""
	return target_path


static func _rank_hype_tagline(rank: String, falls: int, purist: bool) -> String:
	match rank:
		"S+":
			return "UNTOUCHABLE SUMMIT LEGEND!"
		"S":
			return "PURE GRIP MASTERY!"
		"A":
			if purist and falls == 0:
				return "ZERO-FALL PURIST CLIMB!"
			return "CLEAN SUMMIT SEND!"
		"B":
			return "GRITTY TOWER CONQUEST!"
		_:
			return "SURVIVED THE CLIMB!"


static func _format_time(seconds: float) -> String:
	var clamped: float = maxf(0.0, seconds)
	var mins: int = int(clamped) / 60
	var secs: float = fmod(clamped, 60.0)
	return "%02d:%04.1f" % [mins, secs]
