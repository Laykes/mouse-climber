class_name CoopTracker
extends RefCounted

## Tracks 2-player shared-climber stats (one player per mouse/hand) and
## attributes big falls to whichever hand released last (or both).

const BLAME_WINDOW_SEC: float = 2.5
const SIMULTANEOUS_WINDOW_SEC: float = 0.35

var enabled: bool = false
var left_name: String = "P1 (Left)"
var right_name: String = "P2 (Right)"
var left_blames: int = 0
var right_blames: int = 0
var both_blames: int = 0
var left_grabs: int = 0
var right_grabs: int = 0
var left_clutches: int = 0
var right_clutches: int = 0

var _last_left_release_sec: float = -1000.0
var _last_right_release_sec: float = -1000.0
var _last_left_release_reason: String = ""
var _last_right_release_reason: String = ""


func reset_run() -> void:
	left_blames = 0
	right_blames = 0
	both_blames = 0
	left_grabs = 0
	right_grabs = 0
	left_clutches = 0
	right_clutches = 0
	_last_left_release_sec = -1000.0
	_last_right_release_sec = -1000.0
	_last_left_release_reason = ""
	_last_right_release_reason = ""


func note_grab(hand: StringName) -> void:
	if hand == &"left":
		left_grabs += 1
	elif hand == &"right":
		right_grabs += 1


func note_release(hand: StringName, reason: String, now_sec: float) -> void:
	if hand == &"left":
		_last_left_release_sec = now_sec
		_last_left_release_reason = reason
	elif hand == &"right":
		_last_right_release_sec = now_sec
		_last_right_release_reason = reason


func note_clutch(hand: StringName) -> void:
	if hand == &"left":
		left_clutches += 1
	elif hand == &"right":
		right_clutches += 1


func attribute_fall(drop_meters: float, now_sec: float) -> Dictionary:
	var left_age: float = now_sec - _last_left_release_sec
	var right_age: float = now_sec - _last_right_release_sec
	var left_recent: bool = left_age >= 0.0 and left_age <= BLAME_WINDOW_SEC
	var right_recent: bool = right_age >= 0.0 and right_age <= BLAME_WINDOW_SEC

	if left_recent and right_recent:
		if absf(_last_left_release_sec - _last_right_release_sec) <= SIMULTANEOUS_WINDOW_SEC:
			both_blames += 1
			return {
				"culprit": &"both",
				"message": "Team wipe (%.1f m)! %s & %s both let go!" % [drop_meters, left_name, right_name],
			}
		if _last_left_release_sec > _last_right_release_sec:
			left_blames += 1
			return {
				"culprit": &"left",
				"message": _format_blame_message(left_name, _last_left_release_reason, drop_meters),
			}
		right_blames += 1
		return {
			"culprit": &"right",
			"message": _format_blame_message(right_name, _last_right_release_reason, drop_meters),
		}

	if left_recent:
		left_blames += 1
		return {
			"culprit": &"left",
			"message": _format_blame_message(left_name, _last_left_release_reason, drop_meters),
		}

	if right_recent:
		right_blames += 1
		return {
			"culprit": &"right",
			"message": _format_blame_message(right_name, _last_right_release_reason, drop_meters),
		}

	both_blames += 1
	return {
		"culprit": &"both",
		"message": "Gravity won (%.1f m)! %s & %s share the blame." % [drop_meters, left_name, right_name],
	}


func get_summary_text() -> String:
	return "%s: %d grabs | %d saves | %d blames\n%s: %d grabs | %d saves | %d blames\nShared blames: %d" % [
		left_name,
		left_grabs,
		left_clutches,
		left_blames,
		right_name,
		right_grabs,
		right_clutches,
		right_blames,
		both_blames,
	]


func _format_blame_message(player_name: String, reason: String, drop_meters: float) -> String:
	match reason:
		"ice":
			return "%s slipped off ice (%.1f m drop)!" % [player_name, drop_meters]
		"crumble":
			return "%s hung on a crumbling hold too long (%.1f m drop)!" % [player_name, drop_meters]
		"tension":
			return "%s overstretched and snapped grip (%.1f m drop)!" % [player_name, drop_meters]
		_:
			return "%s let go (%.1f m drop)!" % [player_name, drop_meters]
