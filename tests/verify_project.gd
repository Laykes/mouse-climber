extends SceneTree

## Automated headless verification suite for Two Mice Climbing.
## Run with: godot --headless --path /home/lukas/Projects/godot/two-mice --script res://tests/verify_project.gd

var _failures: Array[String] = []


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
	return pts


func _min_endpoint_dist(a_pts: Array[Vector2], b_pts: Array[Vector2]) -> float:
	var best: float = INF
	for a in a_pts:
		for b in b_pts:
			var d: float = a.distance_to(b)
			if d < best:
				best = d
	return best


func _run_all_tests() -> void:
	await process_frame
	var dmi: Node = root.get_node_or_null("DualMouseInput")
	_assert_true(dmi != null, "DualMouseInput autoload is registered on root")
	if dmi == null:
		_finish()
		return

	var orig_left_id: String = dmi.left_device_id
	var orig_right_id: String = dmi.right_device_id
	var orig_left_sens: float = dmi.left_sensitivity
	var orig_right_sens: float = dmi.right_sensitivity

	# 1. DualMouseInput UDP protocol & sensitivity tests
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

	# 2. Load and instantiate main scene
	var main_scene := load("res://scenes/main.tscn") as PackedScene
	_assert_true(main_scene != null, "res://scenes/main.tscn loads cleanly")
	if main_scene == null:
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
		_finish()
		return

	var main_inst := main_scene.instantiate()
	root.add_child(main_inst)
	await physics_frame
	await physics_frame

	var world := main_inst.get_node_or_null("ClimbingWorld") as ClimbingWorld
	var climber := main_inst.get_node_or_null("Climber") as Climber
	var cam := main_inst.get_node_or_null("Camera2D") as Camera2D
	_assert_true(world != null and climber != null and cam != null, "Main scene contains ClimbingWorld, Climber, and Camera2D")
	if world == null or climber == null or cam == null:
		main_inst.queue_free()
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
		_finish()
		return
	_assert_true(main_inst.state == main_inst.GameState.CALIBRATION, "Game starts in CALIBRATION overlay state")

	# 3. Verify 6 Skill-Check Ebenen, all hold mechanics, and SpringPads
	var holds: Array[ClimbHold] = world.get_holds()
	var pads: Array[SpringPad] = world.get_spring_pads()
	_assert_true(world.get_section_count() == 6, "Tower contains all 6 Skill-Check Ebenen")
	_assert_true(world.get_summit_height_meters() >= 70.0, "Tower height is >= 70 m (%.1f m)" % world.get_summit_height_meters())

	var seen_types := {}
	var crumble_hold: ClimbHold = null
	var ice_hold: ClimbHold = null
	var moving_hold: ClimbHold = null
	for h in holds:
		seen_types[h.hold_type] = true
		if h.hold_type == ClimbHold.HoldType.CRUMBLE and crumble_hold == null:
			crumble_hold = h
		elif h.hold_type == ClimbHold.HoldType.ICE and ice_hold == null:
			ice_hold = h
		elif h.hold_type == ClimbHold.HoldType.MOVING and moving_hold == null:
			moving_hold = h

	_assert_true(
		seen_types.has(ClimbHold.HoldType.NORMAL)
		and seen_types.has(ClimbHold.HoldType.CRUMBLE)
		and seen_types.has(ClimbHold.HoldType.ICE)
		and seen_types.has(ClimbHold.HoldType.MOVING),
		"All 4 hold mechanics (NORMAL, CRUMBLE, ICE, MOVING) exist in world"
	)
	_assert_true(pads.size() >= 2, "Tower includes >= 2 SpringPads (%d)" % pads.size())

	# 4. Route reachability BFS verification (normal reach + Dyno/Spring edges)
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

	_assert_true(reached_summit_hold, "BFS confirms continuous reachable path (normal + Dyno + SpringPad) from 0 m to summit")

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

	# Whip mouse strongly downward across 5 frames (~45 px raw * 5 * 0.35 = 78.75 scaled > 36)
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
	climber.global_position = crumble_hold.global_position + Vector2(0.0, 50.0)
	climber.velocity = Vector2.ZERO
	climber.reset_to(climber.global_position)
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (crumble_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left") and crumble_hold.can_be_grabbed(), "Crumble hold is grabbable initially")

	# Wait ~1.45s (88 physics frames) for crumble_duration (1.25s) to expire
	for _c in range(88):
		await physics_frame
	_assert_true(
		not crumble_hold.can_be_grabbed() and not climber.is_hand_anchored(&"left"),
		"Crumble hold breaks after crumble_duration and releases climber hand"
	)

	# Wait ~3.4s (205 frames) for respawn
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

	for _ice in range(42): # ~0.70s > 44 / 82 = 0.54s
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

	# 10. SpringPad launch test
	main_inst._restart_climb()
	await physics_frame
	var pad0: SpringPad = pads[0]
	climber.global_position = pad0.global_position
	climber.velocity = Vector2.ZERO
	await physics_frame
	await physics_frame
	await physics_frame
	_assert_true(climber.velocity.y <= -500.0, "SpringPad launches climber strongly upward (vy=%.1f)" % climber.velocity.y)

	# 11. Practice Mode teleport + Reset + Victory test
	main_inst.jump_to_section(1)
	await physics_frame
	_assert_true(
		main_inst.practice_mode and main_inst.current_section_index == 1 and main_inst.state == main_inst.GameState.PLAYING,
		"jump_to_section activates practice mode at Ebene 2"
	)

	main_inst._restart_climb()
	await physics_frame
	_assert_true(
		not main_inst.practice_mode and main_inst.current_section_index == 0,
		"_restart_climb resets cleanly to Purist run at Ebene 1"
	)

	climber.global_position = Vector2(20.0, world.summit_y - 52.0)
	climber.velocity = Vector2.ZERO
	for _f in range(12):
		await physics_frame
		if main_inst.state == main_inst.GameState.VICTORY:
			break

	_assert_true(main_inst.state == main_inst.GameState.VICTORY, "Reaching SummitZone triggers VICTORY overlay state")

	main_inst.queue_free()
	_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens)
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
