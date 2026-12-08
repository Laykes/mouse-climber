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
	var origin: Vector2 = hold.get_origin_pos()
	var pts: Array[Vector2] = [origin]
	if hold.hold_type == ClimbHold.HoldType.MOVING and hold.move_offset != Vector2.ZERO:
		pts.append(origin + hold.move_offset)
	elif hold.hold_type == ClimbHold.HoldType.ORBIT:
		var center: Vector2 = hold.get_orbit_center()
		pts.clear()
		for k in range(8):
			var ang: float = (TAU * float(k)) / 8.0
			pts.append(center + Vector2(cos(ang), sin(ang)) * hold.orbit_radius)
	elif hold.hold_type == ClimbHold.HoldType.COUNTERWEIGHT:
		pts.append(origin + Vector2(0.0, -hold.cw_travel))
		pts.append(origin + Vector2(0.0, hold.cw_travel))
	return pts


func _rope_endpoints(rope: SwingRope) -> Array[Vector2]:
	var pts: Array[Vector2] = []
	for k in range(7):
		var frac: float = float(k) / 6.0
		var ang: float = lerpf(-rope.max_angle, rope.max_angle, frac)
		pts.append(rope.global_position + Vector2(sin(ang), cos(ang)) * rope.rope_length)
	return pts


func _water_endpoints(wz: WaterZone) -> Array[Vector2]:
	var c: Vector2 = wz.global_position
	var h: Vector2 = wz.area_size * 0.5
	return [
		c,
		Vector2(c.x, c.y - h.y),
		Vector2(c.x - h.x * 0.65, c.y - h.y),
		Vector2(c.x + h.x * 0.65, c.y - h.y),
		Vector2(c.x, c.y + h.y * 0.8),
		Vector2(c.x - h.x * 0.6, c.y),
		Vector2(c.x + h.x * 0.6, c.y),
	]


func _thermal_endpoints(tz: ThermalZone) -> Array[Vector2]:
	var c: Vector2 = tz.global_position
	var h: Vector2 = tz.area_size * 0.5
	return [
		c,
		Vector2(c.x, c.y - h.y * 0.85),
		Vector2(c.x, c.y + h.y * 0.85),
	]


func _has_wings_at(pickups: Array[WingPickup], pos: Vector2) -> bool:
	for wp in pickups:
		if pos.y >= wp.valid_y_min - 20.0 and pos.y <= wp.valid_y_max + 20.0:
			return true
	return false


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
	var orig_dpi_sync: bool = dmi.dpi_sync_enabled
	var orig_target_dpi: float = dmi.target_dpi
	var orig_left_dpi: float = dmi.left_mouse_dpi
	var orig_right_dpi: float = dmi.right_mouse_dpi
	var orig_dpi_profiles: Dictionary = dmi.device_dpi_profiles.duplicate(true)

	# 1. DualMouseInput UDP protocol, sensitivity, DPI sync, fallback & Gamepad checks
	dmi.device_dpi_profiles.clear()
	dmi.set_dpi_sync_settings(true, 800.0, 800.0, 800.0)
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

	# 1b. DPI synchronization normalization, device profile recall & config persistence
	dmi.set_left_sensitivity(1.0)
	dmi.set_right_sensitivity(1.0)
	dmi.set_dpi_sync_settings(true, 1200.0, 800.0, 1600.0)
	dmi.consume_hand_delta(&"left")
	dmi.consume_hand_delta(&"right")
	# Equal 1-inch physical travel: 800 DPI mouse sends 800 counts, 1600 DPI mouse sends 1600 counts
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 800, "dy": 0})
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 1600, "dy": 0})
	var dl_dpi: Vector2 = dmi.consume_hand_delta(&"left")
	var dr_dpi: Vector2 = dmi.consume_hand_delta(&"right")
	var expected_1200_px: float = 1200.0 * dmi.BRIDGE_BASE_SCALE
	_assert_true(
		is_equal_approx(dl_dpi.x, dr_dpi.x) and is_equal_approx(dl_dpi.x, expected_1200_px),
		"DPI sync normalizes 800 DPI and 1600 DPI mice to identical 1200 DPI output (L=%.1f, R=%.1f)" % [dl_dpi.x, dr_dpi.x]
	)

	dmi.set_dpi_sync_enabled(false)
	dmi.consume_hand_delta(&"left")
	dmi.consume_hand_delta(&"right")
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 800, "dy": 0})
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 1600, "dy": 0})
	var dl_raw: Vector2 = dmi.consume_hand_delta(&"left")
	var dr_raw: Vector2 = dmi.consume_hand_delta(&"right")
	_assert_true(
		is_equal_approx(dr_raw.x, dl_raw.x * 2.0),
		"Disabling DPI sync restores raw unnormalized mouse deltas"
	)

	_assert_true(
		is_equal_approx(float(dmi.estimate_dpi_from_counts(3150.0, 10.0)), 800.0)
		and is_equal_approx(float(dmi.estimate_dpi_from_counts(6300.0, 10.0)), 1600.0),
		"estimate_dpi_from_counts accurately estimates 800 and 1600 DPI from 10 cm swipes"
	)

	dmi.set_dpi_sync_enabled(true)
	dmi.set_calibration("test:mouse_r", "test:mouse_l")
	_assert_true(
		is_equal_approx(dmi.left_mouse_dpi, 1600.0) and is_equal_approx(dmi.right_mouse_dpi, 800.0),
		"Swapping calibrated mice automatically recalls per-device DPI profiles"
	)
	dmi.set_calibration("test:mouse_l", "test:mouse_r")
	dmi.save_config()
	dmi.dpi_sync_enabled = false
	dmi.target_dpi = 400.0
	dmi.left_mouse_dpi = 400.0
	dmi.right_mouse_dpi = 400.0
	dmi.device_dpi_profiles.clear()
	dmi.load_config()
	_assert_true(
		dmi.dpi_sync_enabled
		and is_equal_approx(dmi.target_dpi, 1200.0)
		and is_equal_approx(dmi.left_mouse_dpi, 800.0)
		and is_equal_approx(dmi.right_mouse_dpi, 1600.0),
		"DPI sync settings and per-device DPI profiles persist cleanly through save/load"
	)

	# Reset DPI settings to neutral 1.0x scale for subsequent physics tests
	dmi.device_dpi_profiles.clear()
	dmi.set_dpi_sync_settings(true, 800.0, 800.0, 800.0)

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
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens, orig_dpi_sync, orig_target_dpi, orig_left_dpi, orig_right_dpi, orig_dpi_profiles)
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
		_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens, orig_dpi_sync, orig_target_dpi, orig_left_dpi, orig_right_dpi, orig_dpi_profiles)
		_restore_user_saves()
		_finish()
		return
	_assert_true(main_inst.state == main_inst.GameState.CALIBRATION, "Game starts in CALIBRATION overlay state")

	# 2b. Verify hardened mouse calibration (arming delay, anti-1mm nudge, no click instant-lock, sustained shake)
	main_inst._enter_calibration()
	# Immediately after entering calibration, right mouse release nudge & click must be ignored
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "left", "down": true})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "left", "down": false})
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 120, "dy": 40})
	main_inst._step_calibration(0.05)
	_assert_true(
		main_inst._cal_step == 1 and main_inst._cal_left_bar.value <= 0.01,
		"Calibration arming cooldown ignores initial right-mouse click and release motion"
	)
	# Advance past arming delay
	for _arm in range(18):
		main_inst._step_calibration(0.05)
	# Single click must not instant-lock
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "left", "down": true})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "left", "down": false})
	main_inst._step_calibration(0.016)
	# Quick 1-2 mm bump (e.g. 90 counts on 1600 DPI mouse) must not lock calibration
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 90, "dy": 0})
	main_inst._step_calibration(0.016)
	var bump_not_locked: bool = main_inst._cal_step == 1 and main_inst._cal_left_bar.value < 20.0
	# Idle decay drains accidental bump back to zero
	for _dec in range(25):
		main_inst._step_calibration(0.02)
	_assert_true(
		bump_not_locked and main_inst._cal_left_bar.value <= 0.01,
		"Accidental click or 1-2 mm mouse nudge does not lock calibration and decays back to zero"
	)
	# Sustained ~1s deliberate shake on left mouse locks Step 1 -> Step 2 with transition cooldown
	for _sh_l in range(70):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 28, "dy": 0})
		main_inst._step_calibration(0.016)
		if main_inst._cal_step == 2:
			break
	_assert_true(
		main_inst._cal_step == 2 and main_inst._cal_left_id == "test:mouse_l" and main_inst._cal_arm_remaining > 0.0,
		"Deliberate ~1s shake locks LEFT mouse and starts Step 2 grace cooldown"
	)
	# Advance past Step 2 grace delay, then deliberately shake RIGHT mouse to complete calibration
	for _arm2 in range(16):
		main_inst._step_calibration(0.05)
	for _sh_r in range(70):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 28, "dy": 0})
		main_inst._step_calibration(0.016)
		if main_inst.state == main_inst.GameState.PLAYING:
			break
	_assert_true(
		main_inst.state == main_inst.GameState.PLAYING
		and dmi.left_device_id == "test:mouse_l"
		and dmi.right_device_id == "test:mouse_r",
		"Deliberate ~1s shake on RIGHT mouse completes calibration and enters PLAYING"
	)

	# 2c. Verify Auto-Measure DPI wizard end-to-end (10 cm swipe: 800 DPI left, 1600 DPI right)
	main_inst._set_state(main_inst.GameState.PAUSED)
	dmi.set_target_dpi(1000.0)
	main_inst._open_dpi_measure()
	for _marm in range(12):
		main_inst._step_dpi_measure(0.05)
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 3150, "dy": 0})
	main_inst._confirm_dpi_measure_step()
	for _marm2 in range(12):
		main_inst._step_dpi_measure(0.05)
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 6300, "dy": 0})
	main_inst._confirm_dpi_measure_step()
	_assert_true(
		not main_inst._dpi_measure_active
		and dmi.dpi_sync_enabled
		and is_equal_approx(dmi.left_mouse_dpi, 800.0)
		and is_equal_approx(dmi.right_mouse_dpi, 1600.0)
		and is_equal_approx(dmi.get_left_dpi_scale(), 1.25)
		and is_equal_approx(dmi.get_right_dpi_scale(), 0.625),
		"DPI Auto-Measure wizard computes per-mouse DPI and syncs both mice to target DPI"
	)
	# Reset back to neutral 800/800 -> 800 for physics tests below
	dmi.device_dpi_profiles.clear()
	dmi.set_dpi_sync_settings(true, 800.0, 800.0, 800.0)

	# 3. Verify 18 Skill-Check Ebenen, all 12 hold types, hazards, zones, and BiomeRenderer
	var holds: Array[ClimbHold] = world.get_holds()
	var pads: Array[SpringPad] = world.get_spring_pads()
	var winds: Array[WindZone] = world.get_wind_zones()
	var bumpers: Array[BumperPad] = world.get_bumper_pads()
	var birds: Array[HazardBird] = world.get_birds()
	var bells: Array[ClimbBell] = world.get_bells()
	var water_zones: Array[WaterZone] = world.get_water_zones()
	var wing_pickups: Array[WingPickup] = world.get_wing_pickups()
	var thermal_zones: Array[ThermalZone] = world.get_thermal_zones()
	var gravity_zones: Array[GravityZone] = world.get_gravity_zones()
	var swing_ropes: Array[SwingRope] = world.get_swing_ropes()
	var laser_gates: Array[LaserGate] = world.get_laser_gates()
	var biome_renderer: BiomeRenderer = world.get_biome_renderer()

	_assert_true(world.get_section_count() == 18, "Tower contains all 18 Skill-Check Ebenen")
	_assert_true(world.get_summit_height_meters() >= 450.0, "Mega-Tower height is >= 450 m (%.1f m)" % world.get_summit_height_meters())

	var seen_types := {}
	var crumble_hold: ClimbHold = null
	var ice_hold: ClimbHold = null
	var moving_hold: ClimbHold = null
	var sticky_hold: ClimbHold = null
	var orbit_hold: ClimbHold = null
	var hot_hold: ClimbHold = null
	var slingshot_hold: ClimbHold = null
	var phase_hold: ClimbHold = null
	var left_only_hold: ClimbHold = null
	var right_only_hold: ClimbHold = null
	var cw_hold: ClimbHold = null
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
		elif h.hold_type == ClimbHold.HoldType.HOT and hot_hold == null:
			hot_hold = h
		elif h.hold_type == ClimbHold.HoldType.SLINGSHOT and slingshot_hold == null:
			slingshot_hold = h
		elif h.hold_type == ClimbHold.HoldType.PHASE and phase_hold == null and h.phase_group == 0:
			phase_hold = h
		elif h.hold_type == ClimbHold.HoldType.LEFT_ONLY and left_only_hold == null:
			left_only_hold = h
		elif h.hold_type == ClimbHold.HoldType.RIGHT_ONLY and right_only_hold == null:
			right_only_hold = h
		elif h.hold_type == ClimbHold.HoldType.COUNTERWEIGHT and cw_hold == null and h.cw_partner != null:
			cw_hold = h

	_assert_true(
		seen_types.has(ClimbHold.HoldType.NORMAL)
		and seen_types.has(ClimbHold.HoldType.CRUMBLE)
		and seen_types.has(ClimbHold.HoldType.ICE)
		and seen_types.has(ClimbHold.HoldType.MOVING)
		and seen_types.has(ClimbHold.HoldType.STICKY)
		and seen_types.has(ClimbHold.HoldType.ORBIT)
		and seen_types.has(ClimbHold.HoldType.HOT)
		and seen_types.has(ClimbHold.HoldType.SLINGSHOT)
		and seen_types.has(ClimbHold.HoldType.PHASE)
		and seen_types.has(ClimbHold.HoldType.LEFT_ONLY)
		and seen_types.has(ClimbHold.HoldType.RIGHT_ONLY)
		and seen_types.has(ClimbHold.HoldType.COUNTERWEIGHT),
		"All 12 hold mechanics exist in Mega-Tower"
	)
	_assert_true(pads.size() >= 2, "Tower includes >= 2 SpringPads (%d)" % pads.size())
	_assert_true(winds.size() >= 2, "Tower includes >= 2 WindZones (%d)" % winds.size())
	_assert_true(bumpers.size() >= 2, "Tower includes >= 2 BumperPads (%d)" % bumpers.size())
	_assert_true(birds.size() >= 1, "Tower includes >= 1 HazardBird (%d)" % birds.size())
	_assert_true(bells.size() >= 2, "Tower includes >= 2 ClimbBells (%d)" % bells.size())
	_assert_true(water_zones.size() >= 4, "Tower includes >= 4 WaterZones (%d)" % water_zones.size())
	_assert_true(wing_pickups.size() >= 3, "Tower includes >= 3 WingPickups (%d)" % wing_pickups.size())
	_assert_true(thermal_zones.size() >= 4, "Tower includes >= 4 ThermalZones (%d)" % thermal_zones.size())
	_assert_true(gravity_zones.size() >= 1, "Tower includes >= 1 GravityZone (%d)" % gravity_zones.size())
	_assert_true(swing_ropes.size() >= 2, "Tower includes >= 2 SwingRopes (%d)" % swing_ropes.size())
	_assert_true(laser_gates.size() >= 4, "Tower includes >= 4 LaserGates (%d)" % laser_gates.size())
	_assert_true(biome_renderer != null, "ClimbingWorld initializes BiomeRenderer")

	# 4. Full 18-stage Mega-Tower BFS reachability verification
	var normal_reach: float = climber.max_arm_reach - 7.0 # 168 px
	var dyno_reach: float = 260.0
	var slingshot_reach: float = 395.0
	var wing_reach: float = 385.0
	var low_g_reach: float = 360.0
	var spring_reach: float = 310.0

	var left_shoulder: Vector2 = climber.get_shoulder_world_position(&"left")
	var right_shoulder: Vector2 = climber.get_shoulder_world_position(&"right")

	var offset_pads: int = holds.size()
	var offset_ropes: int = offset_pads + pads.size()
	var offset_waters: int = offset_ropes + swing_ropes.size()
	var offset_thermals: int = offset_waters + water_zones.size()
	var total_nodes: int = offset_thermals + thermal_zones.size()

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
	var highest_y_reached: float = 0.0
	var head: int = 0
	while head < queue.size():
		var cur: int = queue[head]
		head += 1

		var cur_pts: Array[Vector2] = []
		var is_hold: bool = cur < offset_pads
		var is_pad: bool = cur >= offset_pads and cur < offset_ropes
		var is_rope: bool = cur >= offset_ropes and cur < offset_waters
		var is_water: bool = cur >= offset_waters and cur < offset_thermals

		if is_hold:
			var cur_hold: ClimbHold = holds[cur]
			cur_pts = _hold_endpoints(cur_hold)
			for p in cur_pts:
				highest_y_reached = minf(highest_y_reached, p.y)
				if p.y <= world.summit_y + 20.0:
					reached_summit_hold = true

			var has_sling: bool = cur_hold.hold_type == ClimbHold.HoldType.SLINGSHOT
			var wings_here: bool = _has_wings_at(wing_pickups, cur_pts[0])
			var low_g_here: bool = world.get_gravity_zone_at(cur_pts[0]) != null
			var special_reach: float = wing_reach if wings_here else (low_g_reach if low_g_here else dyno_reach)

			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				var d: float = _min_endpoint_dist(cur_pts, nxt_pts)
				var reachable: bool = (
					d <= normal_reach
					or (d <= special_reach and nxt_pts[0].y <= cur_pts[0].y + 80.0)
					or (has_sling and d <= slingshot_reach and absf(nxt_pts[0].x - cur_pts[0].x) <= 190.0 and nxt_pts[0].y < cur_pts[0].y)
				)
				if reachable:
					visited[nxt] = true
					queue.append(nxt)

			for p_idx in pads.size():
				var pad_node_idx: int = offset_pads + p_idx
				if not visited[pad_node_idx] and _min_endpoint_dist(cur_pts, [pads[p_idx].global_position]) <= 220.0:
					visited[pad_node_idx] = true
					queue.append(pad_node_idx)

			for r_idx in swing_ropes.size():
				var r_node: int = offset_ropes + r_idx
				if not visited[r_node] and _min_endpoint_dist(cur_pts, _rope_endpoints(swing_ropes[r_idx])) <= normal_reach:
					visited[r_node] = true
					queue.append(r_node)

			for w_idx in water_zones.size():
				var w_node: int = offset_waters + w_idx
				if visited[w_node]:
					continue
				var wz: WaterZone = water_zones[w_idx]
				var w_pts: Array[Vector2] = _water_endpoints(wz)
				var wd: float = _min_endpoint_dist(cur_pts, w_pts)
				var inside_w: bool = wz.contains_point(cur_pts[0])
				var sling_to_w: bool = has_sling and wd <= slingshot_reach and cur_pts[0].y > wz.get_surface_y()
				var wing_to_w: bool = wings_here and wd <= wing_reach
				if inside_w or wd <= normal_reach or sling_to_w or wing_to_w:
					visited[w_node] = true
					queue.append(w_node)

			for t_idx in thermal_zones.size():
				var t_node: int = offset_thermals + t_idx
				if visited[t_node]:
					continue
				if wings_here and _min_endpoint_dist(cur_pts, _thermal_endpoints(thermal_zones[t_idx])) <= wing_reach:
					visited[t_node] = true
					queue.append(t_node)
		elif is_pad:
			var pad: SpringPad = pads[cur - offset_pads]
			var pad_pts: Array[Vector2] = [pad.global_position]
			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				if _min_endpoint_dist(pad_pts, nxt_pts) <= spring_reach and nxt_pts[0].y < pad.global_position.y:
					visited[nxt] = true
					queue.append(nxt)
		elif is_rope:
			var rope: SwingRope = swing_ropes[cur - offset_ropes]
			cur_pts = _rope_endpoints(rope)
			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				if _min_endpoint_dist(cur_pts, nxt_pts) <= dyno_reach and nxt_pts[0].y <= rope.global_position.y + rope.rope_length + 40.0:
					visited[nxt] = true
					queue.append(nxt)
		elif is_water:
			var wz: WaterZone = water_zones[cur - offset_waters]
			var surf_y: float = wz.get_surface_y()
			var bot_y: float = wz.global_position.y + wz.area_size.y * 0.5
			var half_w: float = wz.area_size.x * 0.5
			var top_pt := Vector2(wz.global_position.x, surf_y)
			var wings_in_w: bool = _has_wings_at(wing_pickups, top_pt)
			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				var np: Vector2 = nxt_pts[0]
				var breach_ok: bool = absf(np.x - wz.global_position.x) <= half_w + 95.0 and np.y >= surf_y - 225.0 and np.y <= bot_y + 80.0
				var wing_ok: bool = wings_in_w and top_pt.distance_to(np) <= wing_reach
				if breach_ok or wing_ok:
					visited[nxt] = true
					queue.append(nxt)
			for t_idx in thermal_zones.size():
				var t_node: int = offset_thermals + t_idx
				if not visited[t_node] and wings_in_w and _min_endpoint_dist([top_pt], _thermal_endpoints(thermal_zones[t_idx])) <= wing_reach:
					visited[t_node] = true
					queue.append(t_node)
		else:
			var tz: ThermalZone = thermal_zones[cur - offset_thermals]
			cur_pts = _thermal_endpoints(tz)
			for nxt in holds.size():
				if visited[nxt]:
					continue
				var nxt_pts: Array[Vector2] = _hold_endpoints(holds[nxt])
				if _min_endpoint_dist(cur_pts, nxt_pts) <= wing_reach:
					visited[nxt] = true
					queue.append(nxt)
			for w_idx in water_zones.size():
				var w_node: int = offset_waters + w_idx
				if not visited[w_node] and _min_endpoint_dist(cur_pts, _water_endpoints(water_zones[w_idx])) <= wing_reach:
					visited[w_node] = true
					queue.append(w_node)

	if not reached_summit_hold:
		printerr("BFS stalled at highest_y=%.1f (%.1f m), summit_y=%.1f" % [highest_y_reached, -highest_y_reached / 60.0, world.summit_y])
	_assert_true(reached_summit_hold, "BFS confirms continuous reachable path across all 18 stages (0 m to 466 m summit)")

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
	rec.record_peak_height(410.0)
	rec.record_stage_split(0, 42.5)
	rec.record_summit_clear(195.0, true)
	var selected_ok: bool = rec.set_selected_hat("crown")
	_assert_true(
		rec.is_hat_unlocked("clown")
		and rec.is_hat_unlocked("viking")
		and rec.is_hat_unlocked("crown")
		and rec.is_hat_unlocked("diver")
		and rec.is_hat_unlocked("icarus")
		and rec.is_hat_unlocked("astro")
		and rec.is_hat_unlocked("apex_halo")
		and selected_ok,
		"RunRecords unlocks all original and Act-II hats (diver, icarus, astro, apex_halo) on milestones"
	)

	var rec2 := RunRecords.new()
	rec2.load_records(TEST_RECORDS_PATH)
	_assert_true(
		is_equal_approx(rec2.best_height_meters, 410.0)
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
		and bells[0].get_node_or_null("CustomSprite") is Sprite2D
		and wing_pickups[0].get_node_or_null("CustomSprite") is Sprite2D
		and swing_ropes[0].get_node_or_null("CustomSprite") is Sprite2D
		and laser_gates[0].get_node_or_null("CustomSprite") is Sprite2D,
		"CustomSprite / CustomVisuals/BodySprite drop-in hooks preserved across all scenes"
	)

	# 15b. Act-II Mechanics Verification (HOT, LEFT/RIGHT_ONLY, PHASE, SLINGSHOT, COUNTERWEIGHT, SwingRope, LaserGate, Water, Wings, Low-G)
	# HOT hold burn + cooldown
	main_inst._restart_climb()
	await physics_frame
	var burn_res := {"count": 0}
	var burn_cb: Callable = func(_hand: StringName) -> void: burn_res["count"] = int(burn_res["count"]) + 1
	climber.hand_burned.connect(burn_cb)
	climber.reset_to(hot_hold.global_position + Vector2(0.0, 46.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (hot_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left"), "Climber anchors initially onto HOT hold")
	for _hf in range(60):
		await physics_frame
	_assert_true(
		not climber.is_hand_anchored(&"left") and int(burn_res["count"]) == 1,
		"HOT hold burns and releases hand with hand_burned signal + cooldown"
	)
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	climber.hand_burned.disconnect(burn_cb)

	# LEFT_ONLY & RIGHT_ONLY hand filtering
	climber.reset_to(left_only_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	var r_pos: Vector2 = climber.get_hand_world_position(&"right")
	var d_right_to_l: Vector2 = (left_only_hold.global_position - r_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": d_right_to_l.x, "dy": d_right_to_l.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": true})
	await physics_frame
	await physics_frame
	var right_rejected_left_only: bool = not climber.is_hand_anchored(&"right")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": false})
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (left_only_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(right_rejected_left_only and climber.is_hand_anchored(&"left"), "LEFT_ONLY hold accepts left hand and rejects right hand")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	climber.reset_to(right_only_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (right_only_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	var left_rejected_right_only: bool = not climber.is_hand_anchored(&"left")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	r_pos = climber.get_hand_world_position(&"right")
	var d_right_to_r: Vector2 = (right_only_hold.global_position - r_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": d_right_to_r.x, "dy": d_right_to_r.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(left_rejected_right_only and climber.is_hand_anchored(&"right"), "RIGHT_ONLY hold accepts right hand and rejects left hand")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": false})

	# PHASE hold cycling & forced release
	world.reset_world()
	climber.reset_to(phase_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (phase_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(phase_hold.can_be_grabbed() and climber.is_hand_anchored(&"left"), "PHASE hold starts active and grabbable")
	for _pf in range(145):
		await physics_frame
		if not phase_hold.can_be_grabbed():
			break
	_assert_true(not phase_hold.can_be_grabbed() and not climber.is_hand_anchored(&"left"), "PHASE hold cycles inactive and releases climber hand")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	# SLINGSHOT elastic charge & launch
	var sling_res := {"count": 0}
	var sling_cb: Callable = func(_vel: Vector2) -> void: sling_res["count"] = int(sling_res["count"]) + 1
	climber.slingshot_launched.connect(sling_cb)
	climber.reset_to(slingshot_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (slingshot_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	for _sf in range(6):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 0, "dy": 42})
		await physics_frame
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	await physics_frame
	_assert_true(
		int(sling_res["count"]) == 1 and climber.velocity.y <= -520.0,
		"SLINGSHOT hold charges on pull and catapults climber upward (vy=%.1f)" % climber.velocity.y
	)
	climber.slingshot_launched.disconnect(sling_cb)

	# COUNTERWEIGHT pulley opposite motion
	world.reset_world()
	var cw_partner: ClimbHold = cw_hold.cw_partner
	var cw_orig_y: float = cw_hold.position.y
	var cwp_orig_y: float = cw_partner.position.y
	climber.reset_to(cw_hold.global_position + Vector2(0.0, 48.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (cw_hold.global_position - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	for _cwf in range(25):
		await physics_frame
	_assert_true(
		cw_hold.position.y > cw_orig_y + 8.0 and cw_partner.position.y < cwp_orig_y - 8.0,
		"COUNTERWEIGHT hold sinks while coupled partner rises symmetrically"
	)
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	# SwingRope tip grab & pumping
	var rope0: SwingRope = swing_ropes[0]
	rope0.reset_rope()
	climber.reset_to(rope0.get_tip_world_pos() + Vector2(0.0, 45.0))
	await physics_frame
	cur_hand_pos = climber.get_hand_world_position(&"left")
	needed_delta = (rope0.get_tip_world_pos() - cur_hand_pos) / dmi.BRIDGE_BASE_SCALE
	dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": needed_delta.x, "dy": needed_delta.y})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	await physics_frame
	await physics_frame
	_assert_true(climber.is_hand_anchored(&"left") and rope0.is_grabbed(), "Climber grabs SwingRope tip")
	for _rf in range(8):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": -38, "dy": 0})
		await physics_frame
	_assert_true(absf(rope0.angle) > 0.12 and rope0.current_velocity.length() > 30.0, "Pumping SwingRope builds swing angle and velocity")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})

	# LaserGate knockback during ACTIVE phase
	var gate0: LaserGate = laser_gates[0]
	gate0.reset_gate()
	var laser_res := {"count": 0}
	var laser_cb: Callable = func(_c: Node2D, _imp: Vector2) -> void: laser_res["count"] = int(laser_res["count"]) + 1
	gate0.laser_hit_climber.connect(laser_cb)
	for _gf in range(210):
		await physics_frame
		if gate0.is_active():
			break
	climber.reset_to(gate0.global_position)
	await physics_frame
	await physics_frame
	_assert_true(
		gate0.is_active() and int(laser_res["count"]) >= 1 and climber.velocity.length() >= 300.0,
		"Active LaserGate zaps climber with knockback (speed=%.1f)" % climber.velocity.length()
	)
	gate0.laser_hit_climber.disconnect(laser_cb)

	# WaterZone swimming + Dolphin Breach
	var water0: WaterZone = water_zones[0]
	var breach_res := {"count": 0}
	var breach_cb: Callable = func(_v: Vector2) -> void: breach_res["count"] = int(breach_res["count"]) + 1
	climber.water_breached.connect(breach_cb)
	climber.reset_to(water0.global_position + Vector2(0.0, 80.0))
	await physics_frame
	await physics_frame
	_assert_true(climber.is_in_water() and climber.get_move_mode() == climber.MoveMode.SWIM, "Entering WaterZone switches Climber into SWIM mode")
	var swim_y_start: float = climber.global_position.y
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": true})
	for _swf in range(10):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 0, "dy": 28})
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 0, "dy": 28})
		await physics_frame
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": false})
	_assert_true(climber.global_position.y < swim_y_start - 20.0 and climber.velocity.y < -120.0, "Cupped underwater paddles swim climber upward")

	climber.global_position = Vector2(water0.global_position.x, water0.get_surface_y() + 6.0)
	climber.velocity = Vector2(0.0, -340.0)
	for _bf in range(5):
		await physics_frame
	_assert_true(int(breach_res["count"]) >= 1 and climber.velocity.y <= -320.0, "Exiting WaterZone surface upward triggers Dolphin Breach boost")
	climber.water_breached.disconnect(breach_cb)

	# WingPickup + Flap + ThermalZone Glide + auto-expire
	var wp0: WingPickup = wing_pickups[0]
	var tz0: ThermalZone = thermal_zones[0]
	climber.reset_to(wp0.global_position)
	await physics_frame
	await physics_frame
	_assert_true(climber.has_active_wings() and climber.get_move_mode() == climber.MoveMode.WING, "WingPickup activates WING mode")
	climber.global_position = wp0.global_position + Vector2(0.0, -110.0)
	climber.velocity = Vector2.ZERO
	await physics_frame
	for _flf in range(6):
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_l", "dx": 0, "dy": 32})
		dmi.process_packet_dict({"t": "m", "id": "test:mouse_r", "dx": 0, "dy": 32})
		await physics_frame
	_assert_true(climber.velocity.y < -80.0 and climber.get_wing_stamina_ratio() < 1.0, "Downward wing flaps generate upward lift and spend stamina")

	climber.global_position = tz0.global_position
	climber.velocity = Vector2(0.0, 20.0)
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": true})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": true})
	for _tzf in range(8):
		await physics_frame
	_assert_true(climber.is_gliding() and climber.velocity.y < -40.0, "Gliding inside ThermalZone lifts climber upward")
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_l", "btn": "left", "down": false})
	dmi.process_packet_dict({"t": "b", "id": "test:mouse_r", "btn": "right", "down": false})

	climber.global_position = Vector2(0.0, wp0.valid_y_min - 60.0)
	await physics_frame
	await physics_frame
	_assert_true(not climber.has_active_wings(), "Wings automatically clear outside valid altitude bounds")

	# GravityZone (LOW_G)
	var gz0: GravityZone = gravity_zones[0]
	climber.reset_to(gz0.global_position)
	await physics_frame
	await physics_frame
	var vy0: float = climber.velocity.y
	for _lgf in range(10):
		await physics_frame
	var dv_y: float = climber.velocity.y - vy0
	_assert_true(
		climber.is_in_low_g() and climber.get_move_mode() == climber.MoveMode.LOW_G and dv_y < 60.0,
		"GravityZone activates LOW_G mode with strongly reduced fall acceleration (dvy=%.1f)" % dv_y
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

	# 17. Ground walk-back-to-center recovery after falling far outwards
	climber.reset_to(Vector2(340.0, -560.0))
	await physics_frame
	# Let climber fall onto start floor and complete splat + walk back to center
	var saw_walking_right: bool = false
	for _wf in range(260):
		await physics_frame
		if climber.is_walking_to_center():
			saw_walking_right = true
		if saw_walking_right and not climber.is_walking_to_center():
			break
	var reached_starter_after_walk: bool = (
		holds[0].global_position.distance_to(climber.get_shoulder_world_position(&"left")) <= climber.max_arm_reach
		or holds[1].global_position.distance_to(climber.get_shoulder_world_position(&"right")) <= climber.max_arm_reach
	)
	_assert_true(
		saw_walking_right
		and not climber.is_walking_to_center()
		and absf(climber.global_position.x) <= 5.0
		and reached_starter_after_walk,
		"After a big far-out fall, climber walks back to center (x=%.1f) within reach of starter holds" % climber.global_position.x
	)

	# Also verify short fall far to the left walks back to center
	climber.reset_to(Vector2(-300.0, -140.0))
	await physics_frame
	var saw_walking_left: bool = false
	for _wf2 in range(180):
		await physics_frame
		if climber.is_walking_to_center():
			saw_walking_left = true
		if saw_walking_left and not climber.is_walking_to_center():
			break
	_assert_true(
		saw_walking_left and not climber.is_walking_to_center() and absf(climber.global_position.x) <= 5.0,
		"After a short far-left fall, climber walks back to center (x=%.1f)" % climber.global_position.x
	)

	# Elevated stage platforms must NOT trigger ground walk-to-center (even when far from x = 0)
	var stage5_base_y: float = float(world.sections[4]["y_bottom"])
	climber.reset_to(Vector2(140.0, stage5_base_y - 560.0 - 48.0 - 40.0))
	for _ef in range(40):
		await physics_frame
	_assert_true(
		climber.is_on_floor()
		and not climber.is_walking_to_center()
		and absf(climber.global_position.x - 140.0) < 5.0,
		"Elevated off-center platforms do not trigger start-floor walk-to-center"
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
	_restore_config(dmi, orig_left_id, orig_right_id, orig_left_sens, orig_right_sens, orig_dpi_sync, orig_target_dpi, orig_left_dpi, orig_right_dpi, orig_dpi_profiles)
	_restore_user_saves()
	_finish()


func _restore_config(
	dmi: Node,
	left_id: String,
	right_id: String,
	left_s: float,
	right_s: float,
	dpi_sync: bool,
	target_dpi: float,
	left_dpi: float,
	right_dpi: float,
	dpi_profiles: Dictionary
) -> void:
	dmi.left_device_id = left_id
	dmi.right_device_id = right_id
	dmi.left_sensitivity = left_s
	dmi.right_sensitivity = right_s
	dmi.dpi_sync_enabled = dpi_sync
	dmi.target_dpi = target_dpi
	dmi.left_mouse_dpi = left_dpi
	dmi.right_mouse_dpi = right_dpi
	dmi.device_dpi_profiles = dpi_profiles.duplicate(true)
	dmi.save_config()


func _finish() -> void:
	if _failures.is_empty():
		print("ALL VERIFICATION CHECKS PASSED.")
		quit(0)
	else:
		printerr("VERIFICATION FAILED (%d failure(s))." % _failures.size())
		quit(1)
