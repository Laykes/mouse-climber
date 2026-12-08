extends Node

## Autoload singleton DualMouseInput.
## Encapsulates dual-mouse raw input received over local UDP from
## tools/dual_mouse_bridge.py as well as a full 1-mouse + keyboard fallback
## and twin-stick gamepad support.

enum InputMode { BRIDGE, FALLBACK, GAMEPAD }

signal bridge_connection_changed(connected: bool)
signal input_mode_changed(mode: InputMode)
signal raw_device_activity(device_id: String, device_name: String, delta: Vector2, button_pressed: bool)
signal hand_motion(hand: StringName, delta: Vector2)
signal hand_grab_changed(hand: StringName, pressed: bool)
signal calibration_changed(left_id: String, right_id: String)
signal dpi_settings_changed()

const UDP_PORT: int = 4242
const BRIDGE_TIMEOUT_SEC: float = 2.0
const CONFIG_PATH: String = "user://dual_mouse_config.cfg"
const BRIDGE_BASE_SCALE: float = 0.35
const FALLBACK_BASE_SCALE: float = 0.85
const KEYBOARD_HAND_SPEED: float = 420.0
const MAX_PACKETS_PER_FRAME: int = 256
const DEFAULT_DPI: float = 800.0
const MIN_DPI: float = 100.0
const MAX_DPI: float = 20000.0
const MIN_TARGET_DPI: float = 200.0
const MAX_TARGET_DPI: float = 6400.0
const MIN_DPI_SCALE: float = 0.05
const MAX_DPI_SCALE: float = 8.0
const CM_PER_INCH: float = 2.54
const DPI_MEASURE_REFERENCE_CM: float = 10.0

var input_mode: InputMode = InputMode.FALLBACK
var manual_fallback: bool = false
var gameplay_input_enabled: bool = false
var bridge_connected: bool = false
var bridge_status_hint: String = ""

## Dictionary mapping device_id (String) -> device_name (String)
var detected_devices: Dictionary = {}
var left_device_id: String = ""
var right_device_id: String = ""
var left_sensitivity: float = 1.0
var right_sensitivity: float = 1.0
var dpi_sync_enabled: bool = true
var target_dpi: float = DEFAULT_DPI
var left_mouse_dpi: float = DEFAULT_DPI
var right_mouse_dpi: float = DEFAULT_DPI
## Dictionary mapping device_id (String) -> configured/measured hardware DPI (float)
var device_dpi_profiles: Dictionary = {}

var _udp: PacketPeerUDP = PacketPeerUDP.new()
var _udp_bound: bool = false
var _last_bridge_packet_sec: float = -100.0
var _bridge_pid: int = -1
var _bridge_launch_attempted: bool = false
var _auto_launch_delay: float = 0.45
var _gamepad_allowed: bool = true
var _gamepad_active: bool = false

var _left_delta: Vector2 = Vector2.ZERO
var _right_delta: Vector2 = Vector2.ZERO
var _left_grab: bool = false
var _right_grab: bool = false

var _device_buttons: Dictionary = {}

# Fallback state
var _fallback_mouse_left: bool = false
var _fallback_mouse_right: bool = false
var _fallback_key_left: bool = false
var _fallback_key_right: bool = false
var _left_anchored_hint: bool = false
var _right_anchored_hint: bool = false
var _active_fallback_hand: StringName = &"left"


func _ready() -> void:
	load_config()
	var err: Error = _udp.bind(UDP_PORT, "127.0.0.1")
	if err == OK:
		_udp_bound = true
	else:
		_udp_bound = false
		push_warning("DualMouseInput: Could not bind UDP port %d (error %d). Falling back to 1-Mouse Test Mode." % [UDP_PORT, err])
	_recompute_input_mode()


func _exit_tree() -> void:
	if _bridge_pid > 0:
		OS.kill(_bridge_pid)
		_bridge_pid = -1
	if _udp_bound:
		_udp.close()
		_udp_bound = false


func _process(delta: float) -> void:
	if _udp_bound:
		var processed: int = 0
		while _udp.get_available_packet_count() > 0 and processed < MAX_PACKETS_PER_FRAME:
			var raw_bytes: PackedByteArray = _udp.get_packet()
			var json_text: String = raw_bytes.get_string_from_utf8()
			var parsed: Variant = JSON.parse_string(json_text)
			if parsed is Dictionary:
				process_packet_dict(parsed)
			processed += 1

	var now_sec: float = Time.get_ticks_msec() / 1000.0
	if bridge_connected and (now_sec - _last_bridge_packet_sec) > BRIDGE_TIMEOUT_SEC:
		bridge_connected = false
		_device_buttons.clear()
		if input_mode == InputMode.BRIDGE:
			_set_hand_grab(&"left", false)
			_set_hand_grab(&"right", false)
		bridge_status_hint = "Bridge disconnected – using fallback mode"
		bridge_connection_changed.emit(false)
		_recompute_input_mode()

	if DisplayServer.get_name() != "headless" and not bridge_connected and not _bridge_launch_attempted:
		_auto_launch_delay -= delta
		if _auto_launch_delay <= 0.0:
			_try_auto_launch_bridge()


func _physics_process(delta: float) -> void:
	if not gameplay_input_enabled or input_mode == InputMode.BRIDGE:
		return

	if _gamepad_allowed:
		var pads: Array[int] = Input.get_connected_joypads()
		if not pads.is_empty():
			var pad_id: int = pads[0]
			var raw_left := Vector2(
				Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_X),
				Input.get_joy_axis(pad_id, JOY_AXIS_LEFT_Y)
			)
			var raw_right := Vector2(
				Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_X),
				Input.get_joy_axis(pad_id, JOY_AXIS_RIGHT_Y)
			)
			var deadzone: float = 0.15
			var left_mag: float = raw_left.length()
			var right_mag: float = raw_right.length()
			var left_stick_active: bool = left_mag > deadzone
			var right_stick_active: bool = right_mag > deadzone
			var left_grab_gp: bool = (
				Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_LEFT) > 0.35
				or Input.is_joy_button_pressed(pad_id, JOY_BUTTON_LEFT_SHOULDER)
			)
			var right_grab_gp: bool = (
				Input.get_joy_axis(pad_id, JOY_AXIS_TRIGGER_RIGHT) > 0.35
				or Input.is_joy_button_pressed(pad_id, JOY_BUTTON_RIGHT_SHOULDER)
			)

			if left_stick_active or right_stick_active or left_grab_gp or right_grab_gp:
				if not _gamepad_active:
					_gamepad_active = true
					_recompute_input_mode()

			if _gamepad_active and input_mode == InputMode.GAMEPAD:
				if left_stick_active:
					var scaled_l_mag: float = clampf((left_mag - deadzone) / (1.0 - deadzone), 0.0, 1.0)
					var d_gl: Vector2 = raw_left.normalized() * scaled_l_mag * KEYBOARD_HAND_SPEED * delta * left_sensitivity
					_left_delta += d_gl
					hand_motion.emit(&"left", d_gl)
				if right_stick_active:
					var scaled_r_mag: float = clampf((right_mag - deadzone) / (1.0 - deadzone), 0.0, 1.0)
					var d_gr: Vector2 = raw_right.normalized() * scaled_r_mag * KEYBOARD_HAND_SPEED * delta * right_sensitivity
					_right_delta += d_gr
					hand_motion.emit(&"right", d_gr)
				_set_hand_grab(&"left", left_grab_gp)
				_set_hand_grab(&"right", right_grab_gp)
				return
		elif _gamepad_active:
			_gamepad_active = false
			_recompute_input_mode()

	if input_mode != InputMode.FALLBACK:
		return

	var left_dir := Vector2(
		float(Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_A)),
		float(Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_W))
	)
	if left_dir != Vector2.ZERO:
		var d_left: Vector2 = left_dir.normalized() * KEYBOARD_HAND_SPEED * delta * left_sensitivity
		_left_delta += d_left
		hand_motion.emit(&"left", d_left)

	var right_dir := Vector2(
		float(Input.is_key_pressed(KEY_RIGHT)) - float(Input.is_key_pressed(KEY_LEFT)),
		float(Input.is_key_pressed(KEY_DOWN)) - float(Input.is_key_pressed(KEY_UP))
	)
	if right_dir != Vector2.ZERO:
		var d_right: Vector2 = right_dir.normalized() * KEYBOARD_HAND_SPEED * delta * right_sensitivity
		_right_delta += d_right
		hand_motion.emit(&"right", d_right)


func _input(event: InputEvent) -> void:
	if not gameplay_input_enabled or input_mode == InputMode.BRIDGE:
		return

	var is_mk_event: bool = false
	if event is InputEventMouseButton or event is InputEventKey:
		is_mk_event = true
	elif event is InputEventMouseMotion:
		var mm_check := event as InputEventMouseMotion
		if mm_check.relative != Vector2.ZERO:
			is_mk_event = true

	if is_mk_event and _gamepad_active:
		_gamepad_active = false
		_recompute_input_mode()

	if input_mode != InputMode.FALLBACK:
		return

	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT:
			_fallback_mouse_left = mb.pressed
			if not mb.pressed:
				_active_fallback_hand = &"left"
			_sync_fallback_grabs()
		elif mb.button_index == MOUSE_BUTTON_RIGHT:
			_fallback_mouse_right = mb.pressed
			if not mb.pressed:
				_active_fallback_hand = &"right"
			_sync_fallback_grabs()
		elif mb.pressed and (mb.button_index == MOUSE_BUTTON_WHEEL_UP or mb.button_index == MOUSE_BUTTON_WHEEL_DOWN):
			_toggle_active_fallback_hand()
	elif event is InputEventKey:
		var key := event as InputEventKey
		if key.echo:
			return
		if key.keycode == KEY_SHIFT or key.keycode == KEY_Q:
			_fallback_key_left = key.pressed
			if not key.pressed:
				_active_fallback_hand = &"left"
			_sync_fallback_grabs()
		elif key.keycode == KEY_SPACE or key.keycode == KEY_E:
			_fallback_key_right = key.pressed
			if not key.pressed:
				_active_fallback_hand = &"right"
			_sync_fallback_grabs()
		elif key.pressed and key.keycode == KEY_TAB:
			_toggle_active_fallback_hand()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if mm.relative == Vector2.ZERO:
			return
		var route: StringName = _choose_fallback_motion_target()
		if route == &"left" or route == &"both":
			var d_l: Vector2 = mm.relative * FALLBACK_BASE_SCALE * left_sensitivity
			_left_delta += d_l
			hand_motion.emit(&"left", d_l)
		if route == &"right" or route == &"both":
			var d_r: Vector2 = mm.relative * FALLBACK_BASE_SCALE * right_sensitivity
			_right_delta += d_r
			hand_motion.emit(&"right", d_r)


func process_packet_dict(pkt: Dictionary) -> void:
	_last_bridge_packet_sec = Time.get_ticks_msec() / 1000.0
	if not bridge_connected:
		bridge_connected = true
		bridge_status_hint = "Bridge active"
		bridge_connection_changed.emit(true)

	var msg_type: String = str(pkt.get("t", ""))
	match msg_type:
		"hb":
			var devices_var: Variant = pkt.get("devices", [])
			if devices_var is Array:
				var updated: Dictionary = {}
				for entry in devices_var:
					if entry is Dictionary:
						var dev_id: String = str(entry.get("id", ""))
						if not dev_id.is_empty():
							updated[dev_id] = str(entry.get("name", dev_id))
				detected_devices = updated
				if detected_devices.is_empty() and OS.has_feature("linux"):
					bridge_status_hint = "Linux: add user to 'input' group if mice aren't detected"
				else:
					bridge_status_hint = "Bridge active"
		"m":
			var dev_id: String = str(pkt.get("id", ""))
			if dev_id.is_empty():
				return
			if not detected_devices.has(dev_id):
				detected_devices[dev_id] = dev_id
			var raw_vec := Vector2(float(pkt.get("dx", 0.0)), float(pkt.get("dy", 0.0)))
			var dev_name: String = str(detected_devices.get(dev_id, dev_id))
			raw_device_activity.emit(dev_id, dev_name, raw_vec, false)

			if input_mode == InputMode.BRIDGE and gameplay_input_enabled:
				if dev_id == left_device_id:
					var scaled_l: Vector2 = raw_vec * BRIDGE_BASE_SCALE * get_effective_left_scale()
					_left_delta += scaled_l
					hand_motion.emit(&"left", scaled_l)
				elif dev_id == right_device_id:
					var scaled_r: Vector2 = raw_vec * BRIDGE_BASE_SCALE * get_effective_right_scale()
					_right_delta += scaled_r
					hand_motion.emit(&"right", scaled_r)
		"b":
			var dev_id: String = str(pkt.get("id", ""))
			if dev_id.is_empty():
				return
			if not detected_devices.has(dev_id):
				detected_devices[dev_id] = dev_id
			var btn: String = str(pkt.get("btn", ""))
			var down: bool = bool(pkt.get("down", false))
			if btn == "left" or btn == "right" or btn == "middle":
				if not _device_buttons.has(dev_id):
					_device_buttons[dev_id] = {}
				_device_buttons[dev_id][btn] = down
			var dev_name: String = str(detected_devices.get(dev_id, dev_id))
			if down:
				raw_device_activity.emit(dev_id, dev_name, Vector2.ZERO, true)

			if input_mode == InputMode.BRIDGE and gameplay_input_enabled:
				var any_down: bool = _is_any_device_button_down(dev_id)
				if dev_id == left_device_id:
					_set_hand_grab(&"left", any_down)
				elif dev_id == right_device_id:
					_set_hand_grab(&"right", any_down)

	_recompute_input_mode()


func consume_hand_delta(hand: StringName) -> Vector2:
	if hand == &"left":
		var out := _left_delta
		_left_delta = Vector2.ZERO
		return out
	var out_r := _right_delta
	_right_delta = Vector2.ZERO
	return out_r


func is_grab_pressed(hand: StringName) -> bool:
	return _left_grab if hand == &"left" else _right_grab


func set_hand_anchored_hint(left_anchored: bool, right_anchored: bool) -> void:
	_left_anchored_hint = left_anchored
	_right_anchored_hint = right_anchored


func get_active_fallback_hand() -> StringName:
	return _active_fallback_hand


func reset_hand_states() -> void:
	_left_delta = Vector2.ZERO
	_right_delta = Vector2.ZERO
	_fallback_mouse_left = false
	_fallback_mouse_right = false
	_fallback_key_left = false
	_fallback_key_right = false
	_left_anchored_hint = false
	_right_anchored_hint = false
	_set_hand_grab(&"left", false)
	_set_hand_grab(&"right", false)


func set_left_device(dev_id: String) -> void:
	left_device_id = dev_id
	var dpi_updated: bool = _apply_saved_device_dpi(left_device_id, &"left")
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	if dpi_updated:
		dpi_settings_changed.emit()
	_recompute_input_mode()


func set_right_device(dev_id: String) -> void:
	right_device_id = dev_id
	var dpi_updated: bool = _apply_saved_device_dpi(right_device_id, &"right")
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	if dpi_updated:
		dpi_settings_changed.emit()
	_recompute_input_mode()


func set_calibration(left_id: String, right_id: String) -> void:
	left_device_id = left_id
	right_device_id = right_id
	var left_updated: bool = _apply_saved_device_dpi(left_device_id, &"left")
	var right_updated: bool = _apply_saved_device_dpi(right_device_id, &"right")
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	if left_updated or right_updated:
		dpi_settings_changed.emit()
	_recompute_input_mode()


func clear_calibration() -> void:
	left_device_id = ""
	right_device_id = ""
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	_recompute_input_mode()


func is_calibrated() -> bool:
	return (
		not left_device_id.is_empty()
		and not right_device_id.is_empty()
		and left_device_id != right_device_id
	)


func has_saved_devices_connected() -> bool:
	return (
		is_calibrated()
		and bridge_connected
		and detected_devices.has(left_device_id)
		and detected_devices.has(right_device_id)
	)


func set_left_sensitivity(value: float) -> void:
	left_sensitivity = clampf(value, 0.1, 3.0)
	save_config()


func set_right_sensitivity(value: float) -> void:
	right_sensitivity = clampf(value, 0.1, 3.0)
	save_config()


func set_dpi_sync_enabled(enabled: bool) -> void:
	if dpi_sync_enabled == enabled:
		return
	dpi_sync_enabled = enabled
	save_config()
	dpi_settings_changed.emit()


func set_target_dpi(dpi: float) -> void:
	var clamped: float = clampf(dpi, MIN_TARGET_DPI, MAX_TARGET_DPI)
	if is_equal_approx(target_dpi, clamped):
		return
	target_dpi = clamped
	save_config()
	dpi_settings_changed.emit()


func set_left_mouse_dpi(dpi: float) -> void:
	var clamped: float = clampf(dpi, MIN_DPI, MAX_DPI)
	var changed: bool = not is_equal_approx(left_mouse_dpi, clamped)
	left_mouse_dpi = clamped
	if not left_device_id.is_empty():
		device_dpi_profiles[left_device_id] = clamped
	save_config()
	if changed:
		dpi_settings_changed.emit()


func set_right_mouse_dpi(dpi: float) -> void:
	var clamped: float = clampf(dpi, MIN_DPI, MAX_DPI)
	var changed: bool = not is_equal_approx(right_mouse_dpi, clamped)
	right_mouse_dpi = clamped
	if not right_device_id.is_empty():
		device_dpi_profiles[right_device_id] = clamped
	save_config()
	if changed:
		dpi_settings_changed.emit()


func set_dpi_sync_settings(
	enabled: bool,
	new_target_dpi: float,
	new_left_dpi: float,
	new_right_dpi: float
) -> void:
	dpi_sync_enabled = enabled
	target_dpi = clampf(new_target_dpi, MIN_TARGET_DPI, MAX_TARGET_DPI)
	left_mouse_dpi = clampf(new_left_dpi, MIN_DPI, MAX_DPI)
	right_mouse_dpi = clampf(new_right_dpi, MIN_DPI, MAX_DPI)
	if not left_device_id.is_empty():
		device_dpi_profiles[left_device_id] = left_mouse_dpi
	if not right_device_id.is_empty():
		device_dpi_profiles[right_device_id] = right_mouse_dpi
	save_config()
	dpi_settings_changed.emit()


func get_left_dpi_scale() -> float:
	if not dpi_sync_enabled:
		return 1.0
	return clampf(target_dpi / maxf(left_mouse_dpi, MIN_DPI), MIN_DPI_SCALE, MAX_DPI_SCALE)


func get_right_dpi_scale() -> float:
	if not dpi_sync_enabled:
		return 1.0
	return clampf(target_dpi / maxf(right_mouse_dpi, MIN_DPI), MIN_DPI_SCALE, MAX_DPI_SCALE)


func get_effective_left_scale() -> float:
	return left_sensitivity * get_left_dpi_scale()


func get_effective_right_scale() -> float:
	return right_sensitivity * get_right_dpi_scale()


func estimate_dpi_from_counts(
	raw_counts: float,
	distance_cm: float = DPI_MEASURE_REFERENCE_CM
) -> float:
	var inches: float = maxf(distance_cm / CM_PER_INCH, 0.1)
	var estimated: float = raw_counts / inches
	var rounded: float = round(estimated / 10.0) * 10.0
	return clampf(rounded, MIN_DPI, MAX_DPI)


func _apply_saved_device_dpi(dev_id: String, hand: StringName) -> bool:
	if dev_id.is_empty() or not device_dpi_profiles.has(dev_id):
		return false
	var saved_dpi: float = clampf(float(device_dpi_profiles[dev_id]), MIN_DPI, MAX_DPI)
	if hand == &"left":
		if is_equal_approx(left_mouse_dpi, saved_dpi):
			return false
		left_mouse_dpi = saved_dpi
		return true
	if is_equal_approx(right_mouse_dpi, saved_dpi):
		return false
	right_mouse_dpi = saved_dpi
	return true


func set_manual_fallback(enabled: bool) -> void:
	if manual_fallback == enabled:
		return
	manual_fallback = enabled
	if enabled:
		_gamepad_active = false
	reset_hand_states()
	_recompute_input_mode()


func toggle_fallback_mode() -> bool:
	if input_mode == InputMode.BRIDGE:
		set_manual_fallback(true)
		return false
	# Only switch back to BRIDGE if bridge is connected and calibrated
	if bridge_connected and is_calibrated():
		_gamepad_active = false
		set_manual_fallback(false)
		return true
	set_manual_fallback(true)
	return false


func get_mode_display_name() -> String:
	match input_mode:
		InputMode.BRIDGE:
			return "Dual-Mouse"
		InputMode.GAMEPAD:
			return "Twin-Stick Gamepad"
		_:
			return "1-Mouse + Keys"


func is_bridge_mode_active() -> bool:
	return input_mode == InputMode.BRIDGE


func get_bridge_status_hint() -> String:
	return bridge_status_hint


func set_gamepad_mode_allowed(enabled: bool) -> void:
	_gamepad_allowed = enabled
	if not _gamepad_allowed and _gamepad_active:
		_gamepad_active = false
		_recompute_input_mode()


func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("devices", "left_id", left_device_id)
	cfg.set_value("devices", "right_id", right_device_id)
	cfg.set_value("sensitivity", "left", left_sensitivity)
	cfg.set_value("sensitivity", "right", right_sensitivity)
	cfg.set_value("dpi", "sync_enabled", dpi_sync_enabled)
	cfg.set_value("dpi", "target_dpi", target_dpi)
	cfg.set_value("dpi", "left_dpi", left_mouse_dpi)
	cfg.set_value("dpi", "right_dpi", right_mouse_dpi)
	for dev_id in device_dpi_profiles.keys():
		var key: String = str(dev_id)
		if not key.is_empty():
			cfg.set_value("device_dpi", key, clampf(float(device_dpi_profiles[dev_id]), MIN_DPI, MAX_DPI))
	cfg.save(CONFIG_PATH)


func load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	left_device_id = str(cfg.get_value("devices", "left_id", ""))
	right_device_id = str(cfg.get_value("devices", "right_id", ""))
	left_sensitivity = clampf(float(cfg.get_value("sensitivity", "left", 1.0)), 0.1, 3.0)
	right_sensitivity = clampf(float(cfg.get_value("sensitivity", "right", 1.0)), 0.1, 3.0)
	dpi_sync_enabled = bool(cfg.get_value("dpi", "sync_enabled", true))
	target_dpi = clampf(float(cfg.get_value("dpi", "target_dpi", DEFAULT_DPI)), MIN_TARGET_DPI, MAX_TARGET_DPI)
	left_mouse_dpi = clampf(float(cfg.get_value("dpi", "left_dpi", DEFAULT_DPI)), MIN_DPI, MAX_DPI)
	right_mouse_dpi = clampf(float(cfg.get_value("dpi", "right_dpi", DEFAULT_DPI)), MIN_DPI, MAX_DPI)
	device_dpi_profiles.clear()
	if cfg.has_section("device_dpi"):
		for key in cfg.get_section_keys("device_dpi"):
			device_dpi_profiles[key] = clampf(float(cfg.get_value("device_dpi", key, DEFAULT_DPI)), MIN_DPI, MAX_DPI)


func _recompute_input_mode() -> void:
	var desired: InputMode = InputMode.FALLBACK
	if not manual_fallback and bridge_connected and is_calibrated():
		desired = InputMode.BRIDGE
	elif _gamepad_allowed and _gamepad_active:
		desired = InputMode.GAMEPAD

	if desired != input_mode:
		input_mode = desired
		reset_hand_states()
		input_mode_changed.emit(input_mode)


func _try_auto_launch_bridge() -> void:
	_bridge_launch_attempted = true
	if DisplayServer.get_name() == "headless" or bridge_connected:
		return

	var exe_dir: String = OS.get_executable_path().get_base_dir()
	var py_res: String = ProjectSettings.globalize_path("res://tools/dual_mouse_bridge.py")
	var py_exe: String = exe_dir.path_join("tools/dual_mouse_bridge.py")
	var py_path: String = py_res if FileAccess.file_exists(py_res) else (py_exe if FileAccess.file_exists(py_exe) else "")

	if OS.has_feature("linux"):
		var bin_res: String = ProjectSettings.globalize_path("res://tools/bin/dual_mouse_bridge_linux")
		var bin_exe: String = exe_dir.path_join("tools/bin/dual_mouse_bridge_linux")
		var bin_path: String = bin_res if FileAccess.file_exists(bin_res) else (bin_exe if FileAccess.file_exists(bin_exe) else "")
		if not bin_path.is_empty():
			var pid: int = OS.create_process(bin_path, ["--wait"], false)
			if pid > 0:
				_bridge_pid = pid
				bridge_status_hint = "Auto-started native Dual-Mouse Bridge"
				return
		if not py_path.is_empty():
			var py_pid: int = OS.create_process("python3", [py_path, "--wait"], false)
			if py_pid > 0:
				_bridge_pid = py_pid
				bridge_status_hint = "Auto-started Python Dual-Mouse Bridge"
				return
		bridge_status_hint = "Linux: add user to 'input' group if mice aren't detected"
	elif OS.has_feature("windows"):
		var win_res: String = ProjectSettings.globalize_path("res://tools/bin/dual_mouse_bridge_win64.exe")
		var win_exe: String = exe_dir.path_join("tools/bin/dual_mouse_bridge_win64.exe")
		var win_path: String = win_res if FileAccess.file_exists(win_res) else (win_exe if FileAccess.file_exists(win_exe) else "")
		if not win_path.is_empty():
			var pid: int = OS.create_process(win_path, ["--wait"], false)
			if pid > 0:
				_bridge_pid = pid
				bridge_status_hint = "Auto-started native Dual-Mouse Bridge"
				return
		if not py_path.is_empty():
			var py_pid: int = OS.create_process("python", [py_path, "--wait"], false)
			if py_pid > 0:
				_bridge_pid = py_pid
				bridge_status_hint = "Auto-started Python Dual-Mouse Bridge"
				return
		bridge_status_hint = "Launch tools/dual_mouse_bridge.py or play with Gamepad / 1-Mouse"
	else:
		if not py_path.is_empty():
			var py_pid: int = OS.create_process("python3", [py_path, "--wait"], false)
			if py_pid > 0:
				_bridge_pid = py_pid
				bridge_status_hint = "Auto-started Python Dual-Mouse Bridge"
				return
		bridge_status_hint = "Dual-Mouse Bridge unavailable – using fallback mode"


func _is_any_device_button_down(dev_id: String) -> bool:
	var btns: Variant = _device_buttons.get(dev_id, null)
	if not (btns is Dictionary):
		return false
	for v in btns.values():
		if bool(v):
			return true
	return false


func _set_hand_grab(hand: StringName, pressed: bool) -> void:
	if hand == &"left":
		if _left_grab == pressed:
			return
		_left_grab = pressed
		hand_grab_changed.emit(&"left", pressed)
	else:
		if _right_grab == pressed:
			return
		_right_grab = pressed
		hand_grab_changed.emit(&"right", pressed)


func _sync_fallback_grabs() -> void:
	_set_hand_grab(&"left", _fallback_mouse_left or _fallback_key_left)
	_set_hand_grab(&"right", _fallback_mouse_right or _fallback_key_right)


func _toggle_active_fallback_hand() -> void:
	_active_fallback_hand = &"right" if _active_fallback_hand == &"left" else &"left"


func _choose_fallback_motion_target() -> StringName:
	var left_reaching: bool = _left_grab and not _left_anchored_hint
	var right_reaching: bool = _right_grab and not _right_anchored_hint

	if left_reaching and not right_reaching:
		return &"left"
	if right_reaching and not left_reaching:
		return &"right"
	if left_reaching and right_reaching:
		return &"both"

	if _left_anchored_hint and not _right_grab:
		return &"left"
	if _right_anchored_hint and not _left_grab:
		return &"right"
	if _left_anchored_hint and _right_anchored_hint:
		return &"both"

	return _active_fallback_hand
