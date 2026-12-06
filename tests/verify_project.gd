extends SceneTree

## Automated headless verification suite for Two Mice Climbing (Phases 1–4).
## Run with: godot --headless --path /home/lukas/Projects/godot/two-mice --script res://tests/verify_project.gd

const TEST_RECORDS_PATH: String = "user://test_verify_records.cfg"
const TEST_GHOST_PATH: String = "user://test_verify_ghost.json"
const TEST_MAIN_RECORDS_PATH: String = "user://test_verify_main_records.cfg"

var _failures: Array[String] = []
var _backup_records_bytes: PackedByteArray = PackedByteArray()
var _had_orig_records: bool = false
var _backup_ghost_bytes: PackedByteArray = PackedByteArray()
var _had_orig_ghost: bool = false


func _init() -> void:
	call_deferred("_run_all_tests")


func _assert_true(cond: bool, label: String) -> void:
	if cond:
		print("PASS: ", label)
	else:
		printerr("FAIL: ", label)
		_failures.append(label)


func _hold_endpoints(hold: ClimbHold) -> Array[Vector2]:
	var origin: Vector2 = hold._origin_pos if hold._has_origin else hold.global_position
	var pts: Array[Vector2] = [origin]
	if hold.hold_type == ClimbHold.HoldType.MOVING and hold.move_offset != Vector2.ZERO:
		pts.append(origin + hold.move_offset)
	elif hold.hold_type == ClimbHold.HoldType.ORBIT:
		var center: Vector2 = hold.get_orbit_center()
		pts.clear()
		for k in range(8):
			var ang: float = (TAU * float(k)) / 8.0
			pts.append(center + Vector2(cos(ang), sin(ang)) * hold.orbit_radius)
	return pts


func _min_endpoint_dist(a_pts: Array[Vector2], b_pts: Array[Vector2]) -> float:
	var best: float = INF
	for a in a_pts:
		for b in b_pts:
			var d: float = a.distance_to(b)
			if d < best:
				best = d
	return best


func _backup_user_saves() -> void:
	var rec_abs: String = ProjectSettings.globalize_path(RunRecords.DEFAULT_RECORDS_PATH)
	if FileAccess.file_exists(RunRecords.DEFAULT_RECORDS_PATH):
		_had_orig_records = true
		_backup_records_bytes = FileAccess.get_file_as_bytes(RunRecords.DEFAULT_RECORDS_PATH)
	else:
		_had_orig_records = false
	var ghost_abs: String = ProjectSettings.globalize_path(GhostRecorder.DEFAULT_GHOST_PATH)
	if FileAccess.file_exists(GhostRecorder.DEFAULT_GHOST_PATH):
		_had_orig_ghost = true
		_backup_ghost_bytes = FileAccess.get_file_as_bytes(GhostRecorder.DEFAULT_GHOST_PATH)
	else:
		_had_orig_ghost = false
	var _unused_r := rec_abs
	var _unused_g := ghost_abs


func _restore_user_saves() -> void:
	if _had_orig_records:
		var f_rec: FileAccess = FileAccess.open(RunRecords.DEFAULT_RECORDS_PATH, FileAccess.WRITE)
		if f_rec != null:
			f_rec.store_buffer(_backup_records_bytes)
			f_rec.close()
	elif FileAccess.file_exists(RunRecords.DEFAULT_RECORDS_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(RunRecords.DEFAULT_RECORDS_PATH))

	if _had_orig_ghost:
		var f_gh: FileAccess = FileAccess.open(GhostRecorder.DEFAULT_GHOST_PATH, FileAccess.WRITE)
		if f_gh != null:
			f_gh.store_buffer(_backup_ghost_bytes)
			f_gh.close()
	elif FileAccess.file_exists(GhostRecorder.DEFAULT_GHOST_PATH):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(GhostRecorder.DEFAULT_GHOST_PATH))

	for temp_path in [TEST_RECORDS_PATH, TEST_GHOST_PATH, TEST_MAIN_RECORDS_PATH]:
		if FileAccess.file_exists(temp_path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(temp_path))


func _run_all_tests() -> void:
	await process_frame
	_backup_user_saves()

	var dmi: Node = root.get_node_or_null("DualMouseInput")
	_assert_true(dmi != null, "DualMouseInput autoload is registered on root")
	if dmi == null:
		_restore_user_saves()
		_finish()
		return

	var orig_left_id: String = dmi.left_device_id
	var orig_right_id: String = dmi.right_device_id
	var orig_left_sens: float = dmi.left_sensitivity
	var orig_right_sens: float = dmi.right_sensitivity

	# 1. DualMouseInput UDP protocol, sensitivity, fallback & Gamepad checks
	dmi.clear_calibration()
	dmi.set_manual_fallback(false)
	dmi.process_packet_dict({
		"t": "hb",
		"devices": [
			{"id": "test:mouse_l", "name": "Test Mouse Left"},
			{"id": "test:mouse_r", "name": "Test Mouse Right"},
		]
	})
	_assert_true(dmi.bridge_connected, "Heartbeat marks bridge_connected = true")
	_assert_true(dmi.detected_devices.size() == 2, "Heartbeat populates both detected devices")

	dmi.set_calibration("test:mouse_l", "test:mouse_r")
	_assert_true(dmi.is_calibrated(), "Calibration accepts two distinct device IDs")
	_assert_true(dmi.input_mode == dmi.InputMode.BRIDGE, "Calibrated + connected bridge activates BRIDGE mode")

	dmi.gameplay_input_enabled = true
	dmi.set_left_sensitivity(1.5)
	dmi.set_right_sensitivity(0.5)
	dmi.consume_hand_delta(&"left")
	dmi.consume_hand_delta(&"right")
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 10, "dy": 20})
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 10, "dy": 20})
	var dl: Vector2 = dmi.consume_hand_delta(&"left")
	var dr: Vector2 = dmi.consume_hand_delta(&"right")
	_assert_true(
		is_equal_approx(dl.x, dr.x * 3.0) and is_equal_approx(dl.y, dr.y * 3.0),
		"Independent left/right sensitivity scaling works accurately"
	)

	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	_assert_true(dmi.is_grab_pressed(&"left") and not dmi.is_grab_pressed(&"right"), "Button packet sets only matching hand grab")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	_assert_true(not dmi.is_grab_pressed(&"left"), "Button release clears hand grab")

	var toggled_to_bridge: bool = dmi.toggle_fallback_mode()
	_assert_true(not toggled_to_bridge and dmi.input_mode == dmi.InputMode.FALLBACK, "toggle_fallback_mode switches BRIDGE -> FALLBACK")
	toggled_to_bridge = dmi.toggle_fallback_mode()
	_assert_true(toggled_to_bridge and dmi.input_mode == dmi.InputMode.BRIDGE, "toggle_fallback_mode switches FALLBACK -> BRIDGE")

	_assert_true("GAMEPAD" in dmi.InputMode, "DualMouseInput defines InputMode.GAMEPAD")
	dmi.set_gamepad_mode_allowed(true)
	_assert_true(dmi.get_bridge_status_hint() is String, "get_bridge_status_hint returns String")
	_assert_true(not str(dmi.get_mode_display_name()).is_empty(), "get_mode_display_name returns non-empty label")

	# 2. Load and instantiate main scene
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert_true(main_scene != null, "res://scenes/main.tscn loads cleanly")
	if main_scene == null:
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
		_restore_user_saves()
		_finish()
		return

	var main_inst := main_scene.instantiate()
	root.add_child(main_inst)
	await physics_frame
	await physics_frame

	# Redirect main_inst records to temp path so real player records are untouched
	main_inst.records.records_path = TEST_MAIN_RECORDS_PATH

	var world := main_inst.get_node_or_null("ClimbingWorld") as ClimbingWorld
	var climber := main_inst.get_node_or_null("Climber") as Climber
	var cam := main_inst.get_node_or_null("Camera2D") as Camera2D
	var vfx_node := main_inst.get_node_or_null("VfxSpawner") as VfxSpawner
	var ghost_node := main_inst.get_node_or_null("GhostClimber") as GhostClimber
	var widget_node := main_inst.get_node_or_null("UI/HUD/DualMouseWidget") as DualMouseWidget

	_assert_true(
		world != null and climber != null and cam != null and vfx_node != null and ghost_node != null and widget_node != null,
		"Main scene contains ClimbingWorld, Climber, Camera2D, VfxSpawner, GhostClimber, and DualMouseWidget"
	)
	if world == null or climber == null or cam == null:
		main_inst.queue_free()
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
		_restore_user_saves()
		_finish()
		return
	_assert_true(main_inst.state == main_inst.GameState.CALIBRATION, "Game starts in CALIBRATION overlay state")

	# 3. Verify 10 Skill-Check Ebenen, all 6 hold types, hazards, and BiomeRenderer
	var holds: Array[ClimbHold] = world.get_holds()
	var pads: Array[SpringPad] = world.get_spring_pads()
	var winds: Array[WindZone] = world.get_wind_zones()
	var bumpers: Array[BumperPad] = world.get_bumper_pads()
	var birds: Array[HazardBird] = world.get_birds()
	var bells: Array[ClimbBell] = world.get_bells()
	var biome_renderer: BiomeRenderer = world.get_biome_renderer()

	_assert_true(world.get_section_count() == 10, "Tower contains all 10 Skill-Check Ebenen")
	_assert_true(world.get_summit_height_meters() >= 210.0, "Tower height is >= 210 m (%.1f m)" % world.get_summit_height_meters())

	var seen_types := {}
	var crumble_hold: ClimbHold = null
	var ice_hold: ClimbHold = null
	var moving_hold: ClimbHold = null
	var sticky_hold: ClimbHold = null
	var orbit_hold: ClimbHold = null
	for h in holds:
		seen_types[h.hold_type] = true
		if h.hold_type == ClimbHold.HoldType.CRUMBLE and crumble_hold == null:
			crumble_hold = h
		elif h.hold_type == ClimbHold.HoldType.ICE and ice_hold == null:
			ice_hold = h
		elif h.hold_type == ClimbHold.HoldType.MOVING and moving_hold == null:
			moving_hold = h
		elif h.hold_type == ClimbHold.HoldType.STICKY and sticky_hold == null:
			sticky_hold = h
		elif h.hold_type == ClimbHold.HoldType.ORBIT and orbit_hold == null:
			orbit_hold = h

	_assert_true(
		seen_types.has(ClimbHold.HoldType.NORMAL)
		and seen_types.has(ClimbHold.HoldType.CRUMBLE)
		and seen_types.has(ClimbHold.HoldType.ICE)
		and seen_types.has(ClimbHold.HoldType.MOVING)
		and seen_types.has(ClimbHold.HoldType.STICKY)
		and seen_types.has(ClimbHold.HoldType.ORBIT),
		"All 6 hold mechanics (NORMAL, CRUMBLE, ICE, MOVING, STICKY, ORBIT) exist in world"
	)
	_assert_true(pads.size() >= 2, "Tower includes >= 2 SpringPads (%d)" % pads.size())
	_assert_true(winds.size() >= 2, "Tower includes >= 2 WindZones (%d)" % winds.size())
	_assert_true(bumpers.size() >= 2, "Tower includes >= 2 BumperPads (%d)" % bumpers.size())
	_assert_true(birds.size() >= 1, "Tower includes >= 1 HazardBird (%d)" % birds.size())
	_assert_true(bells.size() >= 2, "Tower includes >= 2 ClimbBells (%d)" % bells.size())
	_assert_true(biome_renderer != null, "ClimbingWorld initializes BiomeRenderer")

	# 4. Full-tower BFS reachability verification (normal + MOVING + ORBIT + Dyno + SpringPad)
	var normal_reach: float = climber.max_arm_reach - 7.0 # 168 px
	var dyno_reach: float = 260.0
	var spring_reach: float = 310.0

	var left_shoulder: Vector2 = climber.get_shoulder_world_position(&"left")
	var right_shoulder: Vector2 = climber.get_shoulder_world_position(&"right")

	var total_nodes: int = holds.size() + pads.size()
	var visited: Array[bool] = []
	visited.resize(total_nodes)
	visited.fill(false)

	var queue: Array[int] = []
	for i in holds.size():
		var hp: Vector2 = holds[i].global_position
		if hp.distance_to(left_shoulder) <= climber.max_arm_reach or hp.distance_to(right_shoulder) <= climber.max_arm_reach:
			visited[i] = true
			queue.append(i)

	_assert_true(not queue.is_empty(), "At least one starter hold is within standing reach")

	var reached_summit_hold: bool = false
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1

		if cur < holds.size():
			var cur_hold: ClimbHold = holds[cur]
			var cur_pts: Array[Vector2] = _hold_endpoints(cur_hold)
			for p in cur_pts:
				if p.y <= world.summit_y + 20.0:
					reached_summit_hold = true

			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				var d: float = _min_endpoint_dist(cur_pts, nxt_pts)
				if d <= normal_reach or (d <= dyno_reach and nxt_pts[0].y <= cur_pts[0].y + 40.0):
					visited[nxt] = true
					queue.append(nxt)

			for p_idx in pads.size():
				var pad_node_idx: int = holds.size() + p_idx
				if visited[pad_node_idx]:
					continue
				var pad_pos: Vector2 = pads[p_idx].global_position
				if _min_endpoint_dist(cur_pts, [pad_pos]) <= 220.0:
					visited[pad_node_idx] = true
					queue.append(pad_node_idx)
		else:
			var pad: SpringPad = pads[cur - holds.size()]
			var pad_pts: Array[Vector2] = [pad.global_position]
			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				if _min_endpoint_dist(pad_pts, nxt_pts) <= spring_reach and nxt_pts[0].y < pad.global_position.y:
					visited[nxt] = true
					queue.append(nxt)

	_assert_true(reached_summit_hold, "BFS confirms continuous reachable path (normal + MOVING + ORBIT + Dyno + SpringPad) from 0 m to summit")

	# 5. Basic pull & gravity physics via BRIDGE packets
	dmi.set_left_sensitivity(1.0)
	dmi.set_right_sensitivity(1.0)
	dmi.set_manual_fallback(false)
	main_inst._restart_climb()
	await physics_frame

	_assert_true(main_inst.state == main_inst.GameState.PLAYING, "Game transitions cleanly into PLAYING state")

	var target_hold: ClimbHold = holds[0]
	var cur_hand_pos: Vector2 = climber.get_hand_world_position(&"left")
	var needed_delta: Vector2 = (target_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame

	_assert_true(climber.is_hand_anchored(&"left"), "Left hand anchors onto starter hold when moved & pressed")
	_assert_true(main_inst.timer_running, "Climb timer starts on first grab")

	var y_before_pull: float = climber.global_position.y
	for _step in range(15):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 0, "dy": 24})
		await physics_frame

	_assert_true(
		climber.global_position.y < y_before_pull - 35.0,
		"Pulling anchored mouse down lifts climber upward (from y=%.1f to y=%.1f)" % [y_before_pull, climber.global_position.y]
	)

	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	for _f in range(90):
		await physics_frame

	_assert_true(not climber.is_hand_anchored(&"left"), "Releasing mouse button unanchors left hand")
	_assert_true(
		not is_nan(climber.global_position.y) and climber.global_position.y >= -45.0 and climber.global_position.y <= 5.0,
		"Gravity returns climber safely onto start floor (y=%.1f)" % climber.global_position.y
	)

	# 6. Dyno jump launch test
	main_inst._restart_climb()
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (target_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame

	for _w in range(5):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 0, "dy": 45})
		await physics_frame

	var y_at_release: float = climber.global_position.y
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	await physics_frame
	_assert_true(climber.velocity.y <= -380.0, "Dyno whip + release launches climber upward (vy=%.1f)" % climber.velocity.y)
	for _air in range(14):
		await physics_frame
	_assert_true(climber.global_position.y < y_at_release - 75.0, "Dyno jump carries climber significantly upward after release")

	# 7. Crumble hold break + respawn test
	main_inst._restart_climb()
	await physics_frame
	climber.reset_to(crumble_hold.global_position + Vector2(0.0, 50.0))
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (crumble_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left") and crumble_hold.can_be_grabbed(), "Crumble hold is grabbable initially")

	for _c in range(88):
		await physics_frame
	_assert_true(
		not crumble_hold.can_be_grabbed() and not climber.is_hand_anchored(&"left"),
		"Crumble hold breaks after crumble_duration and releases climber hand"
	)

	for _r in range(205):
		await physics_frame
	_assert_true(crumble_hold.can_be_grabbed(), "Crumble hold respawns intact after cooldown")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	# 8. Ice hold slip test
	climber.reset_to(ice_hold.global_position + Vector2(0.0, 45.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (ice_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left"), "Climber initially anchors on ICE hold")

	for _ice in range(42):
		await physics_frame
	_assert_true(not climber.is_hand_anchored(&"left"), "ICE hold forces climber hand to slip off when held still")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	# 9. Moving hold displacement & velocity test
	var moving_start: Vector2 = moving_hold.position
	for _m in range(25):
		await physics_frame
	_assert_true(
		moving_hold.position.distance_to(moving_start) > 10.0 and moving_hold.current_velocity.length() > 5.0,
		"MOVING hold glides smoothly along rail with non-zero velocity"
	)

	# 10. ORBIT hold circular motion & velocity test
	var orbit_start: Vector2 = orbit_hold.position
	for _o in range(25):
		await physics_frame
	_assert_true(
		orbit_hold.position.distance_to(orbit_start) > 10.0
		and orbit_hold.current_velocity.length() > 5.0
		and is_equal_approx(orbit_hold.position.distance_to(orbit_hold.get_orbit_center()), orbit_hold.orbit_radius),
		"ORBIT hold revolves cleanly around hub with non-zero velocity"
	)

	# 11. STICKY hold delayed release test
	var sticky_res := {"count": 0}
	var sticky_cb: Callable = func(_hand: StringName) -> void: sticky_res["count"] = int(sticky_res["count"]) + 1
	climber.sticky_hold_stuck.connect(sticky_cb)
	climber.reset_to(sticky_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (sticky_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left"), "Climber anchors onto STICKY hold")

	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	await physics_frame
	await physics_frame
	_assert_true(
		climber.is_hand_anchored(&"left") and int(sticky_res["count"]) == 1,
		"STICKY hold keeps hand stuck immediately on button release and emits sticky_hold_stuck"
	)
	for _st in range(36): # 0.6s > 0.42s default sticky_release_delay
		await physics_frame
	_assert_true(not climber.is_hand_anchored(&"left"), "STICKY hold releases hand after sticky_release_delay")
	climber.sticky_hold_stuck.disconnect(sticky_cb)

	# 12. SpringPad, BumperPad, ClimbBell, and HazardBird tests
	main_inst._restart_climb()
	await physics_frame
	var pad0: SpringPad = pads[0]
	climber.global_position = pad0.global_position
	climber.velocity = Vector2.ZERO
	await physics_frame
	await physics_frame
	await physics_frame
	_assert_true(climber.velocity.y <= -500.0, "SpringPad launches climber strongly upward (vy=%.1f)" % climber.velocity.y)

	var bumper0: BumperPad = bumpers[0]
	var bumper_res := {"count": 0}
	var bumper_cb: Callable = func(_c: Node2D, _imp: Vector2) -> void: bumper_res["count"] = int(bumper_res["count"]) + 1
	bumper0.bumper_hit.connect(bumper_cb)
	climber.reset_to(bumper0.global_position + Vector2(10.0, 0.0))
	await physics_frame
	await physics_frame
	await physics_frame
	_assert_true(
		int(bumper_res["count"]) >= 1 and climber.velocity.length() >= 350.0,
		"BumperPad bounces climber radially with signal and impulse (speed=%.1f)" % climber.velocity.length()
	)
	bumper0.bumper_hit.disconnect(bumper_cb)

	var bell0: ClimbBell = bells[0]
	bell0.reset_bell()
	var bell_res := {"count": 0}
	var bell_cb: Callable = func(_b: ClimbBell, _h: StringName) -> void: bell_res["count"] = int(bell_res["count"]) + 1
	bell0.bell_rung.connect(bell_cb)
	climber.reset_to(bell0.global_position + Vector2(40.0, 20.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (bell0.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	await physics_frame
	await physics_frame
	_assert_true(int(bell_res["count"]) == 1, "Moving free hand over ClimbBell rings bell and emits bell_rung")
	bell0.bell_rung.disconnect(bell_cb)

	var bird0: HazardBird = birds[0]
	bird0.reset_bird()
	var bird_res := {"count": 0}
	var bird_cb: Callable = func(_bird: HazardBird) -> void: bird_res["count"] = int(bird_res["count"]) + 1
	bird0.bird_swatted.connect(bird_cb)
	climber.reset_to(bird0.global_position + Vector2(45.0, 20.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (bird0.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	await physics_frame
	await physics_frame
	_assert_true(int(bird_res["count"]) == 1, "Moving free hand onto HazardBird swats bird away and emits bird_swatted")
	bird0.bird_swatted.disconnect(bird_cb)

	# 13. Clutch-Save detection test
	main_inst._restart_climb()
	await physics_frame
	var clutch_res := {"count": 0, "drop_m": 0.0}
	var clutch_cb: Callable = func(drop_m: float, _hand: StringName) -> void:
		clutch_res["count"] = int(clutch_res["count"]) + 1
		clutch_res["drop_m"] = drop_m
	climber.clutch_save_triggered.connect(clutch_cb)

	var drop_start_pos: Vector2 = target_hold.global_position + Vector2(0.0, -320.0)
	climber.reset_to(drop_start_pos)
	await physics_frame
	for _fall_f in range(70):
		await physics_frame
		if climber.global_position.y >= target_hold.global_position.y - 12.0:
			break
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (target_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	_assert_true(
		int(clutch_res["count"]) == 1 and float(clutch_res["drop_m"]) >= 4.0,
		"Mid-fall rescue grab triggers clutch_save_triggered (saved %.1f m)" % float(clutch_res["drop_m"])
	)
	climber.clutch_save_triggered.disconnect(clutch_cb)

	# 14. CoopTracker, RunRecords Cosmetics & GhostRecorder unit verification
	var coop := CoopTracker.new()
	coop.enabled = true
	coop.reset_run()
	coop.note_release(&"left", "manual", 10.0)
	var blame_res: Dictionary = coop.attribute_fall(12.0, 11.2)
	_assert_true(
		blame_res.get("culprit", &"") == &"left" and coop.left_blames == 1,
		"CoopTracker accurately blames latest released hand within blame window"
	)

	var rec := RunRecords.new()
	rec.load_records(TEST_RECORDS_PATH)
	for _i in range(10):
		rec.record_fall(-500.0 - float(_i) * 100.0, 8.0 + float(_i), "Test Stage", "manual")
	rec.record_peak_height(105.0)
	rec.record_stage_split(0, 42.5)
	rec.record_summit_clear(195.0, true)
	var selected_ok: bool = rec.set_selected_hat("crown")
	_assert_true(
		rec.is_hat_unlocked("clown") and rec.is_hat_unlocked("viking") and rec.is_hat_unlocked("crown") and selected_ok,
		"RunRecords unlocks clown, viking, and crown hats on milestones"
	)

	var rec2 := RunRecords.new()
	rec2.load_records(TEST_RECORDS_PATH)
	_assert_true(
		is_equal_approx(rec2.best_height_meters, 105.0)
		and rec2.rip_markers.size() == 8
		and rec2.selected_hat == "crown"
		and is_equal_approx(float(rec2.best_stage_splits.get(0, -1.0)), 42.5),
		"RunRecords persists PB, top-8 RIP markers, stage splits, and selected hat"
	)

	var gr := GhostRecorder.new()
	gr.start_recording()
	gr.record_sample(0.0, Vector2(0.0, -40.0), Vector2(-60.0, -135.0), Vector2(60.0, -135.0), true, false)
	gr.record_sample(0.1, Vector2(20.0, -140.0), Vector2(-40.0, -235.0), Vector2(80.0, -235.0), false, true)
	gr.record_sample(0.2, Vector2(40.0, -240.0), Vector2(-20.0, -335.0), Vector2(100.0, -335.0), true, true)
	gr.set_playback_samples(gr.get_recorded_samples())
	var mid_sample: Dictionary = gr.sample_playback(0.05)
	var mid_pos: Vector2 = mid_sample.get("pos", Vector2.ZERO) as Vector2
	_assert_true(
		bool(mid_sample.get("valid", false)) and mid_pos.distance_to(Vector2(10.0, -90.0)) < 0.01,
		"GhostRecorder linearly interpolates mid-interval sample position"
	)
	_assert_true(gr.save_best_ghost(TEST_GHOST_PATH), "GhostRecorder saves ghost JSON cleanly")
	var gr2 := GhostRecorder.new()
	_assert_true(
		gr2.load_best_ghost(TEST_GHOST_PATH) and gr2.has_playback(),
		"GhostRecorder reloads saved ghost JSON into playback buffer"
	)

	# 15. CustomSprite preservation verification (AGENTS.md)
	_assert_true(
		climber.get_node_or_null("CustomVisuals/BodySprite") is Sprite2D
		and holds[0].get_node_or_null("CustomSprite") is Sprite2D
		and pads[0].get_node_or_null("CustomSprite") is Sprite2D
		and bumpers[0].get_node_or_null("CustomSprite") is Sprite2D
		and birds[0].get_node_or_null("CustomSprite") is Sprite2D
		and bells[0].get_node_or_null("CustomSprite") is Sprite2D,
		"CustomSprite / CustomVisuals/BodySprite drop-in hooks preserved across all scenes"
	)

	# 16. Practice Mode teleport, Checkpoint respawn, Purist reset & Victory ranked summary
	main_inst.jump_to_section(1)
	await physics_frame
	_assert_true(
		main_inst.practice_mode and main_inst.current_section_index == 1 and main_inst.state == main_inst.GameState.PLAYING,
		"jump_to_section activates practice mode at Stage 2"
	)

	main_inst.set_checkpoint_mode(true)
	var expected_cp: Vector2 = world.get_section_spawn(1)
	climber.global_position = expected_cp + Vector2(85.0, -140.0)
	main_inst.respawn_at_checkpoint()
	await physics_frame
	_assert_true(
		climber.global_position.distance_to(expected_cp) < 1.0,
		"Checkpoint Mode respawns climber back to active stage checkpoint"
	)

	main_inst.set_checkpoint_mode(false)
	main_inst._restart_climb()
	await physics_frame
	_assert_true(
		not main_inst.practice_mode and not main_inst.checkpoint_mode and main_inst.current_section_index == 0,
		"_restart_climb resets cleanly to Purist run at Stage 1"
	)

	climber.global_position = Vector2(20.0, world.summit_y - 52.0)
	climber.velocity = Vector2.ZERO
	for _f in range(12):
		await physics_frame
		if main_inst.state == main_inst.GameState.VICTORY:
			break

	var victory_lbl := main_inst.get_node_or_null("UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/StatsLabel") as Label
	_assert_true(
		main_inst.state == main_inst.GameState.VICTORY
		and victory_lbl != null
		and victory_lbl.text.contains("RANK "),
		"Reaching SummitZone triggers VICTORY overlay with ranked RunSummaryCard"
	)

	main_inst.queue_free()
	_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
	_restore_user_saves()
	_finish()


func _restore_config(dmi: Node, left_id: String, right_id: String, left_s: float, right_s: float) -> void:
	dmi.left_device_id = left_id
	dmi.right_device_id = right_id
	dmi.left_sensitivity = left_s
	dmi.right_sensitivity = right_s
	dmi.save_config()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL VERIFICATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s))." % _failures.size())
		quit(1)
