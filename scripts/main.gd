extends Node2D

## Main game controller managing game state, calibration overlay, streamer HUD,
## zone banners, camera shake, pause settings + section practice teleport, and victory overlay.

enum GameState { CALIBRATION, PLAYING, PAUSED, VICTORY }

const CALIBRATION_MOTION_THRESHOLD: float = 35.0

var state: GameState = GameState.CALIBRATION
var elapsed_time_sec: float = 0.0
var best_time_sec: float = -1.0
var timer_running: bool = false

var peak_height_meters: float = 0.0
var falls_count: int = 0
var current_section_index: int = 0
var practice_mode: bool = false

var _cal_step: int = 1 # 1 = waiting for left mouse, 2 = waiting for right mouse
var _cal_motion: Dictionary = {}
var _cal_left_id: String = ""
var _cal_left_name: String = ""
var _toast_remaining: float = 0.0
var _zone_banner_remaining: float = 0.0
var _highest_section_reached: int = 0
var _camera_shake: float = 0.0
var _dual_mouse: Node = null

@onready var _world: ClimbingWorld = $ClimbingWorld
@onready var _climber: Climber = $Climber
@onready var _camera: Camera2D = $Camera2D
@onready var _ui_sfx: AudioStreamPlayer = $UiSfxPlayer

# HUD nodes
@onready var _hud: Control = $UI/HUD
@onready var _height_label: Label = $UI/HUD/TopLeftPanel/VBox/HeightLabel
@onready var _progress_bar: ProgressBar = $UI/HUD/TopLeftPanel/VBox/ClimbProgress
@onready var _timer_label: Label = $UI/HUD/TopLeftPanel/VBox/TimerLabel
@onready var _section_label: Label = $UI/HUD/TopLeftPanel/VBox/SectionLabel
@onready var _stats_row_label: Label = $UI/HUD/TopLeftPanel/VBox/StatsRowLabel
@onready var _mode_label: Label = $UI/HUD/TopRightPanel/VBox/ModeLabel
@onready var _hand_status_label: Label = $UI/HUD/TopRightPanel/VBox/HandStatusLabel
@onready var _toast_label: Label = $UI/HUD/ToastLabel
@onready var _zone_banner: Label = $UI/HUD/ZoneBanner

# Calibration nodes
@onready var _calibration_overlay: Control = $UI/CalibrationOverlay
@onready var _cal_bridge_status: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/BridgeStatusLabel
@onready var _cal_step_label: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/StepPromptLabel
@onready var _cal_feedback_label: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/FeedbackLabel
@onready var _cal_use_saved_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/ButtonRow/UseSavedButton
@onready var _cal_reset_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/ButtonRow/ResetCalButton
@onready var _cal_skip_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/SkipFallbackButton

# Pause menu nodes
@onready var _pause_menu: Control = $UI/PauseMenu
@onready var _resume_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/ResumeButton
@onready var _left_sens_slider: HSlider = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/LeftSensRow/LeftSensSlider
@onready var _left_sens_value: Label = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/LeftSensRow/LeftSensValue
@onready var _right_sens_slider: HSlider = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/RightSensRow/RightSensSlider
@onready var _right_sens_value: Label = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/RightSensRow/RightSensValue
@onready var _toggle_mode_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/ToggleModeButton
@onready var _recalibrate_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/RecalibrateButton
@onready var _section_option: OptionButton = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/PracticeRow/SectionOption
@onready var _jump_section_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/PracticeRow/JumpSectionButton
@onready var _back_to_start_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/BackToStartButton

# Victory overlay nodes
@onready var _victory_overlay: Control = $UI/VictoryOverlay
@onready var _victory_stats_label: Label = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/StatsLabel
@onready var _climb_again_btn: Button = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/ClimbAgainButton
@onready var _victory_menu_btn: Button = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/VictoryMenuButton

var _sfx_victory: AudioStreamWAV


func _ready() -> void:
	_sfx_victory = ProceduralSFX.create_victory_sound()
	_climber.set_holds(_world.get_holds())
	_climber.reset_to(ClimbingWorld.CLIMBER_SPAWN)
	_camera.limit_top = int(_world.summit_y) - 340
	_camera.global_position = _compute_target_camera_pos()
	_camera.reset_smoothing()

	_populate_practice_sections()
	_connect_signals()
	_sync_sensitivity_sliders()
	_enter_calibration()


func _process(delta: float) -> void:
	if state == GameState.PLAYING:
		if timer_running:
			elapsed_time_sec += delta
		var current_m: float = _world.get_height_meters(_climber.global_position.y)
		if current_m > peak_height_meters:
			peak_height_meters = current_m

		var sec: Dictionary = _world.get_section_for_y(_climber.global_position.y)
		var sec_idx: int = int(sec.get("index", 0))
		current_section_index = sec_idx
		if sec_idx > _highest_section_reached:
			_highest_section_reached = sec_idx
			_show_zone_banner(
				"Stage %d/%d: %s" % [
					sec_idx + 1,
					_world.get_section_count(),
					str(sec.get("name", "")),
				],
				sec.get("accent_color", Color("fef08a")) as Color
			)

		# Safety fallback check in case climber reached summit without triggering body_entered
		if _world.is_position_in_summit_zone(_climber.global_position) and _climber.is_on_floor():
			_on_summit_reached()

	if _toast_remaining > 0.0:
		_toast_remaining -= delta
		if _toast_remaining <= 0.0:
			_toast_label.visible = false

	if _zone_banner_remaining > 0.0:
		_zone_banner_remaining -= delta
		if _zone_banner_remaining <= 0.0:
			_zone_banner.visible = false
		elif _zone_banner_remaining < 0.7:
			_zone_banner.modulate.a = clampf(_zone_banner_remaining / 0.7, 0.0, 1.0)
		else:
			_zone_banner.modulate.a = 1.0

	_update_camera(delta)
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	if key.keycode == KEY_ESCAPE:
		if state == GameState.PLAYING:
			_set_state(GameState.PAUSED)
		elif state == GameState.PAUSED:
			_set_state(GameState.PLAYING)
	elif key.keycode == KEY_F1:
		var dmi := _dmi()
		if dmi == null:
			return
		var switched_to_bridge: bool = dmi.toggle_fallback_mode()
		if switched_to_bridge:
			_show_toast("Mode: Dual-Mouse Bridge active")
		elif not dmi.bridge_connected:
			_show_toast("Bridge disconnected – 1-Mouse Test Mode active")
		elif not dmi.is_calibrated():
			_show_toast("Mice not calibrated – 1-Mouse Test Mode active")
		else:
			_show_toast("Mode: 1-Mouse Test Mode active")
		_refresh_pause_mode_button()
	elif key.keycode == KEY_R and state == GameState.PLAYING:
		_restart_climb()
		_show_toast("Back to start")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == GameState.PLAYING:
		_set_state(GameState.PAUSED)


func jump_to_section(section_index: int) -> void:
	var clamped_idx: int = clampi(section_index, 0, maxi(0, _world.get_section_count() - 1))
	practice_mode = true
	elapsed_time_sec = 0.0
	timer_running = false
	falls_count = 0
	_world.reset_world()
	var spawn_pos: Vector2 = _world.get_section_spawn(clamped_idx)
	_climber.reset_to(spawn_pos)
	current_section_index = clamped_idx
	_highest_section_reached = clamped_idx
	peak_height_meters = _world.get_height_meters(spawn_pos.y)
	_camera.global_position = _compute_target_camera_pos()
	_camera.reset_smoothing()
	_set_state(GameState.PLAYING)

	var sec: Dictionary = _world.sections[clamped_idx]
	_show_zone_banner(
		"[PRACTICE] Stage %d/%d: %s" % [
			clamped_idx + 1,
			_world.get_section_count(),
			str(sec.get("name", "")),
		],
		sec.get("accent_color", Color("fef08a")) as Color
	)


func _populate_practice_sections() -> void:
	_section_option.clear()
	for sec in _world.sections:
		var idx: int = int(sec["index"])
		var start_m: float = _world.get_height_meters(float(sec["spawn_pos"].y))
		_section_option.add_item("Stage %d: %s (%.0f m)" % [idx + 1, str(sec["name"]), start_m], idx)


func _connect_signals() -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.bridge_connection_changed.connect(_on_bridge_connection_changed)
		dmi.input_mode_changed.connect(_on_input_mode_changed)
		dmi.raw_device_activity.connect(_on_raw_device_activity)

	_climber.first_climb_action.connect(_on_first_climb_action)
	_climber.dyno_launched.connect(_on_climber_dyno_launched)
	_climber.big_fall_landed.connect(_on_climber_big_fall_landed)
	_climber.hold_slipped.connect(_on_climber_hold_slipped)
	_world.summit_reached.connect(_on_summit_reached)

	for pad in _world.get_spring_pads():
		pad.pad_bounced.connect(_on_spring_pad_bounced)

	_cal_use_saved_btn.pressed.connect(_on_use_saved_pressed)
	_cal_reset_btn.pressed.connect(_reset_calibration_wizard)
	_cal_skip_btn.pressed.connect(_on_skip_to_fallback_pressed)

	_resume_btn.pressed.connect(func() -> void: _set_state(GameState.PLAYING))
	_left_sens_slider.value_changed.connect(_on_left_sens_changed)
	_right_sens_slider.value_changed.connect(_on_right_sens_changed)
	_toggle_mode_btn.pressed.connect(_on_toggle_mode_pressed)
	_recalibrate_btn.pressed.connect(_enter_calibration)
	_jump_section_btn.pressed.connect(_on_jump_section_pressed)
	_back_to_start_btn.pressed.connect(_on_back_to_start_pressed)

	_climb_again_btn.pressed.connect(_on_climb_again_pressed)
	_victory_menu_btn.pressed.connect(_enter_calibration)


func _set_state(new_state: GameState) -> void:
	state = new_state
	_calibration_overlay.visible = (state == GameState.CALIBRATION)
	_pause_menu.visible = (state == GameState.PAUSED)
	_victory_overlay.visible = (state == GameState.VICTORY)
	_hud.visible = true

	var is_playing: bool = (state == GameState.PLAYING)
	var dmi := _dmi()
	if dmi != null:
		dmi.gameplay_input_enabled = is_playing
	_climber.simulation_paused = not is_playing
	if not is_playing and dmi != null:
		dmi.reset_hand_states()

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_playing else Input.MOUSE_MODE_VISIBLE

	if state == GameState.PAUSED:
		_sync_sensitivity_sliders()
		_refresh_pause_mode_button()
		_section_option.select(clampi(current_section_index, 0, maxi(0, _section_option.item_count - 1)))
	elif state == GameState.CALIBRATION:
		_refresh_calibration_ui()


func _enter_calibration() -> void:
	_reset_calibration_wizard()
	_set_state(GameState.CALIBRATION)


func _reset_calibration_wizard() -> void:
	_cal_step = 1
	_cal_motion.clear()
	_cal_left_id = ""
	_cal_left_name = ""
	_refresh_calibration_ui()


func _refresh_calibration_ui() -> void:
	var dmi := _dmi()
	var count: int = dmi.detected_devices.size() if dmi != null else 0
	if dmi != null and dmi.bridge_connected:
		_cal_bridge_status.text = "Bridge connected (%d mouse device%s detected)" % [
			count, "" if count == 1 else "s"
		]
		_cal_bridge_status.add_theme_color_override("font_color", Color("4ade80"))
	else:
		_cal_bridge_status.text = "Bridge not running – launch tools/dual_mouse_bridge.py or use Test Mode"
		_cal_bridge_status.add_theme_color_override("font_color", Color("fbbf24"))

	if _cal_step == 1:
		_cal_step_label.text = "Step 1/2: Move or click the LEFT mouse"
		_cal_feedback_label.text = "Waiting for left mouse movement or click..."
	else:
		_cal_step_label.text = "Step 2/2: Move or click the RIGHT mouse"
		_cal_feedback_label.text = "Left saved: %s\nNow move or click the other mouse for right." % _cal_left_name

	var saved_ready: bool = dmi != null and dmi.has_saved_devices_connected()
	_cal_use_saved_btn.visible = saved_ready
	_cal_use_saved_btn.disabled = not saved_ready


func _on_raw_device_activity(device_id: String, device_name: String, delta: Vector2, button_pressed: bool) -> void:
	if state != GameState.CALIBRATION:
		return

	_cal_motion[device_id] = float(_cal_motion.get(device_id, 0.0)) + delta.length()
	var triggered: bool = button_pressed or float(_cal_motion[device_id]) >= CALIBRATION_MOTION_THRESHOLD
	if not triggered:
		return

	if _cal_step == 1:
		_cal_left_id = device_id
		_cal_left_name = device_name
		_cal_step = 2
		_cal_motion.clear()
		_refresh_calibration_ui()
	elif _cal_step == 2:
		if device_id == _cal_left_id:
			_cal_feedback_label.text = "That was the left mouse again (%s).\nPlease move or click the RIGHT mouse!" % device_name
			_cal_motion[device_id] = 0.0
			return
		var dmi := _dmi()
		if dmi != null:
			dmi.set_calibration(_cal_left_id, device_id)
			dmi.set_manual_fallback(false)
		_restart_climb()
		_show_toast("Calibration complete – Good luck!")


func _on_use_saved_pressed() -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_manual_fallback(false)
	_restart_climb()
	_show_toast("Saved calibration loaded")


func _on_skip_to_fallback_pressed() -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_manual_fallback(true)
	_restart_climb()
	_show_toast("1-Mouse Test Mode started")


func _on_toggle_mode_pressed() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	var switched_to_bridge: bool = dmi.toggle_fallback_mode()
	_refresh_pause_mode_button()
	if switched_to_bridge:
		_show_toast("Dual-Mouse Bridge enabled")
	elif not dmi.bridge_connected:
		_show_toast("Bridge unreachable – staying in Test Mode")
	elif not dmi.is_calibrated():
		_show_toast("Calibrate both mice first")
	else:
		_show_toast("1-Mouse Test Mode enabled")


func _on_jump_section_pressed() -> void:
	var selected: int = _section_option.selected
	if selected >= 0:
		jump_to_section(selected)


func _on_back_to_start_pressed() -> void:
	_restart_climb()


func _on_climb_again_pressed() -> void:
	_restart_climb()


func _restart_climb() -> void:
	practice_mode = false
	elapsed_time_sec = 0.0
	timer_running = false
	peak_height_meters = 0.0
	falls_count = 0
	current_section_index = 0
	_highest_section_reached = 0
	_camera_shake = 0.0
	_world.reset_world()
	_climber.reset_to(ClimbingWorld.CLIMBER_SPAWN)
	_camera.global_position = _compute_target_camera_pos()
	_camera.reset_smoothing()
	_set_state(GameState.PLAYING)
	if not _world.sections.is_empty():
		var sec0: Dictionary = _world.sections[0]
		_show_zone_banner(
			"Stage 1/%d: %s" % [
				_world.get_section_count(),
				str(sec0.get("name", "")),
			],
			sec0.get("accent_color", Color("38bdf8")) as Color
		)


func _on_first_climb_action() -> void:
	if state == GameState.PLAYING and not timer_running:
		timer_running = true


func _on_climber_dyno_launched(_launch_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 3.8)


func _on_spring_pad_bounced(_climber_node: Climber, _launch_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 5.2)
	_show_toast("BOING!")


func _on_climber_big_fall_landed(drop_meters: float) -> void:
	falls_count += 1
	_camera_shake = minf(16.0, 6.5 + drop_meters * 0.55)
	_show_toast("Fall! -%.1f m" % drop_meters)


func _on_climber_hold_slipped(_hand: StringName, reason: String) -> void:
	if reason == "ice":
		_show_toast("Ice – slipped!")
	elif reason == "crumble":
		_show_toast("Hold shattered!")


func _on_summit_reached() -> void:
	if state != GameState.PLAYING:
		return
	timer_running = false
	if not practice_mode and (best_time_sec < 0.0 or elapsed_time_sec < best_time_sec):
		best_time_sec = elapsed_time_sec

	var best_str: String = _format_time(best_time_sec) if best_time_sec >= 0.0 else "– (practice only)"
	var dmi := _dmi()
	var mode_name: String = dmi.get_mode_display_name() if dmi != null else "1-Mouse Test Mode"
	var run_label: String = "Practice" if practice_mode else "Purist (No Checkpoints)"
	_victory_stats_label.text = (
		"Climb Time: %s\nBest Time: %s\nHeavy Falls: %d\nRun: %s\nInput: %s"
		% [_format_time(elapsed_time_sec), best_str, falls_count, run_label, mode_name]
	)
	if DisplayServer.get_name() != "headless" and _ui_sfx != null and _sfx_victory != null:
		_ui_sfx.stream = _sfx_victory
		_ui_sfx.volume_db = -3.0
		_ui_sfx.play()
	_set_state(GameState.VICTORY)


func _on_bridge_connection_changed(_connected: bool) -> void:
	if state == GameState.CALIBRATION:
		_refresh_calibration_ui()
	elif state == GameState.PAUSED:
		_refresh_pause_mode_button()


func _on_input_mode_changed(_mode: int) -> void:
	_refresh_pause_mode_button()


func _on_left_sens_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_left_sensitivity(val)
	_left_sens_value.text = "%.2fx" % val


func _on_right_sens_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_right_sensitivity(val)
	_right_sens_value.text = "%.2fx" % val


func _sync_sensitivity_sliders() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	_left_sens_slider.set_value_no_signal(dmi.left_sensitivity)
	_left_sens_value.text = "%.2fx" % dmi.left_sensitivity
	_right_sens_slider.set_value_no_signal(dmi.right_sensitivity)
	_right_sens_value.text = "%.2fx" % dmi.right_sensitivity


func _refresh_pause_mode_button() -> void:
	if _toggle_mode_btn == null:
		return
	var dmi := _dmi()
	var mode_name: String = dmi.get_mode_display_name() if dmi != null else "1-Mouse Test Mode"
	_toggle_mode_btn.text = "Input Mode: %s (F1 to switch)" % mode_name


func _update_camera(delta: float) -> void:
	var target: Vector2 = _compute_target_camera_pos()
	_camera.global_position = _camera.global_position.lerp(target, clampf(delta * 8.0, 0.0, 1.0))
	if _camera_shake > 0.1:
		_camera.offset = Vector2(
			randf_range(-_camera_shake, _camera_shake),
			randf_range(-_camera_shake, _camera_shake)
		)
		_camera_shake = maxf(0.0, _camera_shake - delta * 26.0)
	else:
		_camera_shake = 0.0
		_camera.offset = Vector2.ZERO


func _compute_target_camera_pos() -> Vector2:
	return Vector2(
		clampf(_climber.global_position.x * 0.35, -180.0, 180.0),
		_climber.global_position.y - 95.0
	)


func _update_hud() -> void:
	var meters: float = _world.get_height_meters(_climber.global_position.y)
	var summit_meters: float = _world.get_summit_height_meters()
	_height_label.text = "Height: %.1f m / %.0f m" % [meters, summit_meters]
	_progress_bar.max_value = summit_meters
	_progress_bar.value = clampf(meters, 0.0, summit_meters)
	_timer_label.text = "Time: %s%s" % [_format_time(elapsed_time_sec), " [PRACTICE]" if practice_mode else ""]

	var sec: Dictionary = _world.get_section_for_y(_climber.global_position.y)
	var sec_num: int = int(sec.get("index", 0)) + 1
	_section_label.text = "Stage %d/%d: %s" % [sec_num, _world.get_section_count(), str(sec.get("name", ""))]
	_stats_row_label.text = "Best: %.1f m · Falls: %d" % [peak_height_meters, falls_count]

	var dmi := _dmi()
	var bridge_ok: bool = dmi != null and dmi.bridge_connected
	var mode_name: String = dmi.get_mode_display_name() if dmi != null else "1-Mouse Test Mode"
	var bridge_tag: String = "Bridge OK" if bridge_ok else "Bridge off"
	_mode_label.text = "%s (%s)" % [mode_name, bridge_tag]

	var left_txt: String = "GRAB" if _climber.is_hand_anchored(&"left") else "free"
	var right_txt: String = "GRAB" if _climber.is_hand_anchored(&"right") else "free"
	_hand_status_label.text = "L: %s  |  R: %s" % [left_txt, right_txt]


func _dmi() -> Node:
	if _dual_mouse == null:
		_dual_mouse = get_node_or_null("/root/DualMouseInput")
	return _dual_mouse


func _show_toast(msg: String) -> void:
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_remaining = 2.4


func _show_zone_banner(msg: String, accent: Color) -> void:
	_zone_banner.text = msg
	_zone_banner.add_theme_color_override("font_color", accent.lightened(0.35))
	_zone_banner.modulate.a = 1.0
	_zone_banner.visible = true
	_zone_banner_remaining = 3.0


static func _format_time(seconds: float) -> String:
	var clamped: float = maxf(0.0, seconds)
	var mins: int = int(clamped) / 60
	var secs: float = fmod(clamped, 60.0)
	return "%02d:%04.1f" % [mins, secs]
