extends Node

## Autoload singleton DualMouseInput.
## Encapsulates dual-mouse raw input received over local UDP from
## tools/dual_mouse_bridge.py as well as a full 1-mouse + keyboard fallback.

enum InputMode { BRIDGE, FALLBACK }

signal bridge_connection_changed(connected: bool)
signal input_mode_changed(mode: InputMode)
signal raw_device_activity(device_id: String, device_name: String, delta: Vector2, button_pressed: bool)
signal hand_motion(hand: StringName, delta: Vector2)
signal hand_grab_changed(hand: StringName, pressed: bool)
signal calibration_changed(left_id: String, right_id: String)

const UDP_PORT: int = 4242
const BRIDGE_TIMEOUT_SEC: float = 2.0
const CONFIG_PATH: String = "user://dual_mouse_config.cfg"
const BRIDGE_BASE_SCALE: float = 0.35
const FALLBACK_BASE_SCALE: float = 0.85
const KEYBOARD_HAND_SPEED: float = 420.0
const MAX_PACKETS_PER_FRAME: int = 256

var input_mode: InputMode = InputMode.FALLBACK
var manual_fallback: bool = false
var gameplay_input_enabled: bool = false
var bridge_connected: bool = false

## Dictionary mapping device_id (String) -> device_name (String)
var detected_devices: Dictionary = {}
var left_device_id: String = ""
var right_device_id: String = ""
var left_sensitivity: float = 1.0
var right_sensitivity: float = 1.0

var _udp: PacketPeerUDP = PacketPeerUDP.new()
var _udp_bound: bool = false
var _last_bridge_packet_sec: float = -100.0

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
	if _udp_bound:
		_udp.close()
		_udp_bound = false


func _process(_delta: float) -> void:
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
		bridge_connection_changed.emit(false)
		_recompute_input_mode()


func _physics_process(delta: float) -> void:
	if not gameplay_input_enabled or input_mode != InputMode.FALLBACK:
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
	if not gameplay_input_enabled or input_mode != InputMode.FALLBACK:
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
					var scaled_l: Vector2 = raw_vec * BRIDGE_BASE_SCALE * left_sensitivity
					_left_delta += scaled_l
					hand_motion.emit(&"left", scaled_l)
				elif dev_id == right_device_id:
					var scaled_r: Vector2 = raw_vec * BRIDGE_BASE_SCALE * right_sensitivity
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
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	_recompute_input_mode()


func set_right_device(dev_id: String) -> void:
	right_device_id = dev_id
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
	_recompute_input_mode()


func set_calibration(left_id: String, right_id: String) -> void:
	left_device_id = left_id
	right_device_id = right_id
	save_config()
	calibration_changed.emit(left_device_id, right_device_id)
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


func set_manual_fallback(enabled: bool) -> void:
	if manual_fallback == enabled:
		return
	manual_fallback = enabled
	reset_hand_states()
	_recompute_input_mode()


func toggle_fallback_mode() -> bool:
	if input_mode == InputMode.BRIDGE:
		set_manual_fallback(true)
		return false
	# Only switch back to BRIDGE if bridge is connected and calibrated
	if bridge_connected and is_calibrated():
		set_manual_fallback(false)
		return true
	set_manual_fallback(true)
	return false


func get_mode_display_name() -> String:
	if input_mode == InputMode.BRIDGE:
		return "Dual-Mouse Bridge"
	return "1-Mouse Test Mode"


func is_bridge_mode_active() -> bool:
	return input_mode == InputMode.BRIDGE


func save_config() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("devices", "left_id", left_device_id)
	cfg.set_value("devices", "right_id", right_device_id)
	cfg.set_value("sensitivity", "left", left_sensitivity)
	cfg.set_value("sensitivity", "right", right_sensitivity)
	cfg.save(CONFIG_PATH)


func load_config() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(CONFIG_PATH) != OK:
		return
	left_device_id = str(cfg.get_value("devices", "left_id", ""))
	right_device_id = str(cfg.get_value("devices", "right_id", ""))
	left_sensitivity = clampf(float(cfg.get_value("sensitivity", "left", 1.0)), 0.1, 3.0)
	right_sensitivity = clampf(float(cfg.get_value("sensitivity", "right", 1.0)), 0.1, 3.0)


func _recompute_input_mode() -> void:
	var desired: InputMode = InputMode.FALLBACK
	if not manual_fallback and bridge_connected and is_calibrated():
		desired = InputMode.BRIDGE

	if desired != input_mode:
		input_mode = desired
		reset_hand_states()
		input_mode_changed.emit(input_mode)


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
