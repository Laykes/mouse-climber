extends Node2D

## Main game controller managing game state, 3-second calibration overlay, streamer HUD
## (DualMouseWidget, LiveSplit stage splits, live fall counter), dynamic camera zoom +
## hit-stop, wind/hazard/bell integration, checkpoint/co-op modes, PB ghost, and run summary cards.

enum GameState { CALIBRATION, PLAYING, PAUSED, VICTORY }

const CALIBRATION_MOTION_THRESHOLD: float = 100.0
const CALIBRATION_ARM_DELAY_SEC: float = 0.8
const CALIBRATION_STEP_DELAY_SEC: float = 0.65
const CALIBRATION_UI_PAUSE_SEC: float = 0.55
const CALIBRATION_MIN_SPEED: float = 220.0
const CALIBRATION_FULL_SPEED_SPAN: float = 900.0
const CALIBRATION_MAX_FILL_RATE: float = 105.0
const CALIBRATION_DECAY_GRACE_SEC: float = 0.14
const CALIBRATION_DECAY_RATE: float = 110.0
const CALIBRATION_WRONG_MOUSE_WARN_THRESHOLD: float = 40.0
const DPI_MEASURE_ARM_DELAY_SEC: float = 0.5
const DPI_MEASURE_MIN_COUNTS: float = 180.0
const LIVE_FALL_COUNTER_THRESHOLD_M: float = 4.0

var state: GameState = GameState.CALIBRATION
var elapsed_time_sec: float = 0.0
var best_time_sec: float = -1.0
var timer_running: bool = false

var peak_height_meters: float = 0.0
var falls_count: int = 0
var current_section_index: int = 0
var practice_mode: bool = false

var records: RunRecords = RunRecords.new()
var ghost_recorder: GhostRecorder = GhostRecorder.new()
var coop_tracker: CoopTracker = CoopTracker.new()
var checkpoint_mode: bool = false
var ghost_enabled: bool = true
var total_meters_fallen: float = 0.0
var clutch_saves_count: int = 0

var _cal_step: int = 1 # 1 = waiting for left mouse, 2 = waiting for right mouse
var _cal_progress: Dictionary = {}
var _cal_frame_motion: Dictionary = {}
var _cal_device_names: Dictionary = {}
var _cal_last_move_sec: Dictionary = {}
var _cal_clock_sec: float = 0.0
var _cal_arm_remaining: float = 0.0
var _cal_left_id: String = ""
var _cal_left_name: String = ""

var _dpi_measure_active: bool = false
var _dpi_measure_step: int = 1
var _dpi_measure_arm_remaining: float = 0.0
var _dpi_measure_left_vec: Vector2 = Vector2.ZERO
var _dpi_measure_right_vec: Vector2 = Vector2.ZERO
var _dpi_measure_left_counts: float = 0.0
var _dpi_measure_return_state: GameState = GameState.PAUSED
var _toast_remaining: float = 0.0
var _zone_banner_remaining: float = 0.0
var _highest_section_reached: int = 0
var _camera_shake: float = 0.0
var _camera_zoom_scalar: float = 1.0
var _clutch_zoom_punch: float = 0.0
var _hit_stop_remaining: float = 0.0
var _last_wall_ticks_usec: int = 0
var _dual_mouse: Node = null

var _active_checkpoint_pos: Vector2 = ClimbingWorld.CLIMBER_SPAWN
var _checkpoint_active: bool = false
var _run_stage_splits: Array[Dictionary] = []
var _meter_ascend_time: Dictionary = {}
var _prev_height_meters: float = 0.0
var _last_saved_pb_meters: float = 0.0
var _last_fall_cause: String = ""

var _live_is_falling: bool = false
var _live_fall_drop_meters: float = 0.0
var _live_fall_speed: float = 0.0
var _has_climber_fall_signal: bool = false
var _fallback_fall_peak_y: float = 0.0

var _known_unlocked_hats: Array[String] = []
var _hats_at_run_start: Array[String] = []

@onready var _world: ClimbingWorld = $ClimbingWorld
@onready var _ghost_climber: GhostClimber = $GhostClimber
@onready var _climber: Climber = $Climber
@onready var _vfx_spawner: VfxSpawner = $VfxSpawner
@onready var _camera: Camera2D = $Camera2D
@onready var _ui_sfx: AudioStreamPlayer = $UiSfxPlayer
@onready var _event_sfx: AudioStreamPlayer = $EventSfxPlayer
@onready var _ui_layer: CanvasLayer = $UI

var _atmosphere: AtmosphereOverlay = null
var _dyno_speedline_burst: float = 0.0

# HUD nodes
@onready var _hud: Control = $UI/HUD
@onready var _height_label: Label = $UI/HUD/TopLeftPanel/VBox/HeightLabel
@onready var _progress_bar: ProgressBar = $UI/HUD/TopLeftPanel/VBox/ClimbProgress
@onready var _timer_label: Label = $UI/HUD/TopLeftPanel/VBox/TimerLabel
@onready var _section_label: Label = $UI/HUD/TopLeftPanel/VBox/SectionLabel
@onready var _stats_row_label: Label = $UI/HUD/TopLeftPanel/VBox/StatsRowLabel
@onready var _run_badge_label: Label = $UI/HUD/TopLeftPanel/VBox/RunBadgeLabel
@onready var _splits_panel: PanelContainer = $UI/HUD/SplitsPanel
@onready var _splits_list: VBoxContainer = $UI/HUD/SplitsPanel/VBox/SplitsList
@onready var _mode_label: Label = $UI/HUD/TopRightPanel/VBox/ModeLabel
@onready var _hand_status_label: Label = $UI/HUD/TopRightPanel/VBox/HandStatusLabel
@onready var _dual_mouse_widget: DualMouseWidget = $UI/HUD/DualMouseWidget
@onready var _toast_label: Label = $UI/HUD/ToastLabel
@onready var _zone_banner: Label = $UI/HUD/ZoneBanner
@onready var _fall_counter_label: Label = $UI/HUD/FallCounterLabel

# Calibration / Start screen nodes
@onready var _calibration_overlay: Control = $UI/CalibrationOverlay
@onready var _cal_bridge_status: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/BridgeStatusLabel
@onready var _cal_step_label: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/StepPromptLabel
@onready var _cal_feedback_label: Label = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/FeedbackLabel
@onready var _cal_left_bar: ProgressBar = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/CalProgressRow/LeftCalBox/LeftCalBar
@onready var _cal_right_bar: ProgressBar = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/CalProgressRow/RightCalBox/RightCalBar
@onready var _start_coop_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/ModeTogglesRow/StartCoopToggleButton
@onready var _start_checkpoint_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/ModeTogglesRow/StartCheckpointToggleButton
@onready var _cal_target_dpi_spin: SpinBox = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/CalDpiRow/CalTargetDpiSpin
@onready var _cal_measure_dpi_btn: Button = $UI/CalibrationOverlay/CenterBox/Panel/Margin/VBox/CalDpiRow/CalMeasureDpiButton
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
@onready var _dpi_sync_toggle_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/DpiSyncRow/DpiSyncToggleButton
@onready var _target_dpi_spin: SpinBox = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/DpiSyncRow/TargetDpiSpin
@onready var _measure_dpi_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/DpiSyncRow/MeasureDpiButton
@onready var _left_dpi_spin: SpinBox = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/MouseDpiRow/LeftDpiSpin
@onready var _right_dpi_spin: SpinBox = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/MouseDpiRow/RightDpiSpin
@onready var _dpi_info_label: Label = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/DpiInfoLabel
@onready var _toggle_mode_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/ToggleModeButton
@onready var _pause_coop_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/GameplayRow/CoopModeButton
@onready var _pause_checkpoint_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/GameplayRow/CheckpointModeButton
@onready var _hat_cycle_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/CosmeticsRow/HatCycleButton
@onready var _ghost_toggle_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/CosmeticsRow/GhostToggleButton
@onready var _hat_hint_label: Label = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/HatHintLabel
@onready var _recalibrate_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/RecalibrateButton
@onready var _section_option: OptionButton = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/PracticeRow/SectionOption
@onready var _jump_section_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/PracticeRow/JumpSectionButton
@onready var _back_to_start_btn: Button = $UI/PauseMenu/CenterBox/Panel/Margin/VBox/BackToStartButton

# Victory overlay nodes
@onready var _victory_overlay: Control = $UI/VictoryOverlay
@onready var _victory_stats_label: Label = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/StatsLabel
@onready var _save_card_btn: Button = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/SaveCardButton
@onready var _climb_again_btn: Button = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/ClimbAgainButton
@onready var _victory_menu_btn: Button = $UI/VictoryOverlay/CenterBox/Panel/Margin/VBox/VictoryMenuButton

# DPI Auto-Measure overlay nodes
@onready var _dpi_measure_overlay: Control = $UI/DpiMeasureOverlay
@onready var _dpi_measure_step_label: Label = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/StepLabel
@onready var _dpi_measure_stats_label: Label = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/LiveStatsLabel
@onready var _dpi_measure_left_bar: ProgressBar = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/ProgressRow/LeftBox/LeftMeasureBar
@onready var _dpi_measure_right_bar: ProgressBar = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/ProgressRow/RightBox/RightMeasureBar
@onready var _dpi_measure_target_spin: SpinBox = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/TargetRow/MeasureTargetDpiSpin
@onready var _dpi_measure_confirm_btn: Button = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/ActionRow/ConfirmStepButton
@onready var _dpi_measure_reset_btn: Button = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/ActionRow/ResetStepButton
@onready var _dpi_measure_cancel_btn: Button = $UI/DpiMeasureOverlay/CenterBox/Panel/Margin/VBox/ActionRow/CancelButton

var _sfx_victory: AudioStreamWAV
var _sfx_clutch: AudioStreamWAV
var _sfx_splat: AudioStreamWAV
var _sfx_bell: AudioStreamWAV
var _sfx_bumper: AudioStreamWAV
var _sfx_bird_squawk: AudioStreamWAV
var _sfx_laser_zap: AudioStreamWAV
var _sfx_wings: AudioStreamWAV


func _ready() -> void:
	_last_wall_ticks_usec = Time.get_ticks_usec()
	_setup_visual_polish()
	_init_audio()
	_load_persistent_data()

	_climber.set_holds(_world.get_holds())
	if _climber.has_method("set_ropes"):
		_climber.call("set_ropes", _world.get_swing_ropes())
	if _climber.has_method("set_vfx_spawner"):
		_climber.call("set_vfx_spawner", _vfx_spawner)
	if _climber.has_method("set_birds"):
		_climber.call("set_birds", _world.get_birds())
	if _climber.has_method("set_bells"):
		_climber.call("set_bells", _world.get_bells())
	if _climber.has_method("set_hat"):
		_climber.call("set_hat", records.selected_hat)
	if _climber.has_method("set_coop_labels"):
		_climber.call("set_coop_labels", coop_tracker.enabled, coop_tracker.left_name, coop_tracker.right_name)

	_climber.reset_to(ClimbingWorld.CLIMBER_SPAWN)
	_fallback_fall_peak_y = ClimbingWorld.CLIMBER_SPAWN.y
	_ghost_climber.visible = false
	_camera.limit_top = int(_world.summit_y) - 340
	_camera.global_position = _compute_target_camera_pos()
	_camera.zoom = Vector2.ONE
	_camera.reset_smoothing()

	_populate_practice_sections()
	_connect_signals()
	_sync_sensitivity_sliders()
	_sync_dpi_controls()
	_refresh_mode_buttons()
	_refresh_hat_ui()
	_refresh_splits_ui()
	_refresh_wall_markers()
	_enter_calibration()


func _exit_tree() -> void:
	_reset_hit_stop()


func _physics_process(_delta: float) -> void:
	if state == GameState.PLAYING:
		var cpos: Vector2 = _climber.global_position
		var wind_vec: Vector2 = _world.compute_wind_at(cpos)
		var water_z: WaterZone = _world.get_water_zone_at(cpos)
		var thermal_z: ThermalZone = _world.get_thermal_zone_at(cpos)
		var gravity_z: GravityZone = _world.get_gravity_zone_at(cpos)
		if _climber.has_method("set_environment_zones"):
			_climber.call("set_environment_zones", wind_vec, water_z, thermal_z, gravity_z)
		elif _climber.has_method("set_external_wind"):
			_climber.call("set_external_wind", wind_vec)
	else:
		if _climber.has_method("set_environment_zones"):
			_climber.call("set_environment_zones", Vector2.ZERO, null, null, null)
		elif _climber.has_method("set_external_wind"):
			_climber.call("set_external_wind", Vector2.ZERO)


func _process(delta: float) -> void:
	var now_usec: int = Time.get_ticks_usec()
	var real_dt: float = clampf(float(now_usec - _last_wall_ticks_usec) / 1000000.0, 0.0, 0.1)
	_last_wall_ticks_usec = now_usec

	if _hit_stop_remaining > 0.0:
		_hit_stop_remaining = maxf(0.0, _hit_stop_remaining - real_dt)
		if _hit_stop_remaining <= 0.0:
			Engine.time_scale = 1.0

	if state == GameState.PLAYING:
		if timer_running:
			elapsed_time_sec += delta
			if not practice_mode and not checkpoint_mode:
				ghost_recorder.record_sample(
					elapsed_time_sec,
					_climber.global_position,
					_climber.get_hand_world_position(&"left"),
					_climber.get_hand_world_position(&"right"),
					_climber.is_hand_anchored(&"left"),
					_climber.is_hand_anchored(&"right")
				)
			if ghost_enabled and not practice_mode and ghost_recorder.has_playback():
				var sample: Dictionary = ghost_recorder.sample_playback(elapsed_time_sec)
				_ghost_climber.apply_sample(sample)
			else:
				_ghost_climber.visible = false
		else:
			_ghost_climber.visible = false

		var current_m: float = _world.get_height_meters(_climber.global_position.y)
		if current_m > peak_height_meters:
			peak_height_meters = current_m
			if not practice_mode and peak_height_meters >= _last_saved_pb_meters + 1.0:
				if records.record_peak_height(peak_height_meters):
					_last_saved_pb_meters = records.best_height_meters
					_refresh_wall_markers()
					_check_new_hat_unlocks()

		_track_ascent_timestamps(current_m)

		var sec: Dictionary = _world.get_section_for_y(_climber.global_position.y)
		var sec_idx: int = int(sec.get("index", 0))
		current_section_index = sec_idx
		if sec_idx > _highest_section_reached:
			_highest_section_reached = sec_idx
			_on_new_stage_reached(sec_idx, sec)

		if not _has_climber_fall_signal:
			_update_fallback_fall_tracking()

		# Safety fallback check in case climber reached summit without triggering body_entered
		if _world.is_position_in_summit_zone(_climber.global_position) and _climber.is_on_floor():
			_on_summit_reached()
	else:
		_live_is_falling = false
		_live_fall_drop_meters = 0.0
		_live_fall_speed = 0.0
		var ui_dt: float = clampf(delta, 0.001, 0.1)
		if _dpi_measure_active:
			_step_dpi_measure(ui_dt)
		elif state == GameState.CALIBRATION:
			_step_calibration(ui_dt)

	if _toast_remaining > 0.0:
		_toast_remaining -= real_dt
		if _toast_remaining <= 0.0:
			_toast_label.visible = false

	if _zone_banner_remaining > 0.0:
		_zone_banner_remaining -= real_dt
		if _zone_banner_remaining <= 0.0:
			_zone_banner.visible = false
		elif _zone_banner_remaining < 0.7:
			_zone_banner.modulate.a = clampf(_zone_banner_remaining / 0.7, 0.0, 1.0)
		else:
			_zone_banner.modulate.a = 1.0

	_update_camera(real_dt)
	_update_atmosphere(real_dt)
	var biome_renderer: BiomeRenderer = _world.get_biome_renderer()
	if biome_renderer != null:
		biome_renderer.update_parallax(_camera.global_position, real_dt)
	_update_fall_counter_ui()
	_update_hud()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return

	if _dpi_measure_active:
		var focus_owner: Control = get_viewport().gui_get_focus_owner()
		var editing_text: bool = focus_owner is LineEdit
		if key.keycode == KEY_ESCAPE:
			_close_dpi_measure(false)
			get_viewport().set_input_as_handled()
		elif not editing_text and (key.keycode == KEY_SPACE or key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER):
			_confirm_dpi_measure_step()
			get_viewport().set_input_as_handled()
		elif not editing_text and key.keycode == KEY_R:
			_reset_dpi_measure_step()
			get_viewport().set_input_as_handled()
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
		var switched_to_bridge: bool = bool(dmi.toggle_fallback_mode())
		if switched_to_bridge:
			_show_toast("Mode: Dual-Mouse Bridge active")
		elif not bool(dmi.bridge_connected):
			_show_toast("Bridge disconnected – 1-Mouse / Gamepad Mode active")
		elif not bool(dmi.is_calibrated()):
			_show_toast("Mice not calibrated – 1-Mouse / Gamepad Mode active")
		else:
			_show_toast("Mode: 1-Mouse / Gamepad Mode active")
		_refresh_pause_mode_button()
	elif key.keycode == KEY_F2:
		_dual_mouse_widget.visible = not _dual_mouse_widget.visible
		_show_toast("Mouse overlay shown" if _dual_mouse_widget.visible else "Mouse overlay hidden")
	elif key.keycode == KEY_F3:
		_splits_panel.visible = not _splits_panel.visible
		_show_toast("Stage splits shown" if _splits_panel.visible else "Stage splits hidden")
	elif key.keycode == KEY_R and state == GameState.PLAYING:
		if checkpoint_mode and _checkpoint_active:
			respawn_at_checkpoint()
		else:
			_restart_climb()
			_show_toast("Back to start")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT and state == GameState.PLAYING:
		_set_state(GameState.PAUSED)


func set_checkpoint_mode(enabled: bool) -> void:
	checkpoint_mode = enabled
	if not checkpoint_mode:
		_checkpoint_active = false
		_active_checkpoint_pos = ClimbingWorld.CLIMBER_SPAWN
	elif not _checkpoint_active and current_section_index > 0:
		_active_checkpoint_pos = _world.get_section_spawn(current_section_index)
		_checkpoint_active = true
	_refresh_wall_markers()
	_refresh_mode_buttons()
	_update_hud()


func set_coop_mode(enabled: bool) -> void:
	coop_tracker.enabled = enabled
	if _climber != null and _climber.has_method("set_coop_labels"):
		_climber.call("set_coop_labels", enabled, coop_tracker.left_name, coop_tracker.right_name)
	_refresh_mode_buttons()
	_update_hud()


func respawn_at_checkpoint() -> void:
	if not checkpoint_mode or not _checkpoint_active:
		_restart_climb()
		return
	_reset_hit_stop()
	_camera_shake = 0.0
	_clutch_zoom_punch = 0.0
	_live_is_falling = false
	_live_fall_drop_meters = 0.0
	_live_fall_speed = 0.0
	_vfx_spawner.clear_all()
	_world.reset_world()
	_climber.reset_to(_active_checkpoint_pos)
	_fallback_fall_peak_y = _active_checkpoint_pos.y
	_camera.global_position = _compute_target_camera_pos()
	_camera.reset_smoothing()
	_set_state(GameState.PLAYING)
	_show_toast("Respawned at Checkpoint (%.0f m)" % _world.get_height_meters(_active_checkpoint_pos.y))


func jump_to_section(section_index: int) -> void:
	var clamped_idx: int = clampi(section_index, 0, maxi(0, _world.get_section_count() - 1))
	_reset_hit_stop()
	practice_mode = true
	elapsed_time_sec = 0.0
	timer_running = false
	falls_count = 0
	total_meters_fallen = 0.0
	clutch_saves_count = 0
	_camera_shake = 0.0
	_clutch_zoom_punch = 0.0
	_live_is_falling = false
	_live_fall_drop_meters = 0.0
	_live_fall_speed = 0.0
	_run_stage_splits.clear()
	_meter_ascend_time.clear()
	coop_tracker.reset_run()
	_hats_at_run_start = records.get_unlocked_hats()
	_vfx_spawner.clear_all()
	_ghost_climber.visible = false
	_world.reset_world()

	var spawn_pos: Vector2 = _world.get_section_spawn(clamped_idx)
	_climber.reset_to(spawn_pos)
	_fallback_fall_peak_y = spawn_pos.y
	current_section_index = clamped_idx
	_highest_section_reached = clamped_idx
	peak_height_meters = _world.get_height_meters(spawn_pos.y)
	_prev_height_meters = peak_height_meters
	_meter_ascend_time[int(floor(peak_height_meters))] = 0.0
	if checkpoint_mode:
		_active_checkpoint_pos = spawn_pos
		_checkpoint_active = true
	else:
		_checkpoint_active = false

	_camera.global_position = _compute_target_camera_pos()
	_camera.reset_smoothing()
	_refresh_splits_ui()
	_refresh_wall_markers()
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


func _init_audio() -> void:
	_sfx_victory = ProceduralSFX.create_victory_sound()
	_sfx_clutch = ProceduralSFX.create_clutch_save_sound()
	_sfx_splat = ProceduralSFX.create_splat_sound()
	_sfx_bell = ProceduralSFX.create_bell_ding_sound()
	_sfx_bumper = ProceduralSFX.create_bumper_sound()
	_sfx_bird_squawk = ProceduralSFX.create_bird_squawk_sound()
	_sfx_laser_zap = ProceduralSFX.create_laser_zap_sound()
	_sfx_wings = ProceduralSFX.create_wing_flap_sound()


func _load_persistent_data() -> void:
	records.load_records()
	best_time_sec = records.best_time_sec
	_last_saved_pb_meters = records.best_height_meters
	_known_unlocked_hats = records.get_unlocked_hats()
	_hats_at_run_start = _known_unlocked_hats.duplicate()
	ghost_recorder.load_best_ghost()


func _populate_practice_sections() -> void:
	_section_option.clear()
	for sec in _world.sections:
		var idx: int = int(sec["index"])
		var spawn_v: Vector2 = sec["spawn_pos"] as Vector2
		var start_m: float = _world.get_height_meters(spawn_v.y)
		_section_option.add_item("Stage %d: %s (%.0f m)" % [idx + 1, str(sec["name"]), start_m], idx)


func _connect_signals() -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.bridge_connection_changed.connect(_on_bridge_connection_changed)
		dmi.input_mode_changed.connect(_on_input_mode_changed)
		dmi.raw_device_activity.connect(_on_raw_device_activity)
		if dmi.has_signal("dpi_settings_changed"):
			dmi.connect("dpi_settings_changed", Callable(self, "_sync_dpi_controls"))
		if dmi.has_signal("hand_motion"):
			dmi.connect("hand_motion", Callable(self, "_on_hand_motion"))

	_climber.first_climb_action.connect(_on_first_climb_action)
	_climber.dyno_launched.connect(_on_climber_dyno_launched)
	_climber.big_fall_landed.connect(_on_climber_big_fall_landed)
	_climber.hold_slipped.connect(_on_climber_hold_slipped)

	if _climber.has_signal("clutch_save_triggered"):
		_climber.connect("clutch_save_triggered", Callable(self, "_on_climber_clutch_save"))
	if _climber.has_signal("fall_progress_updated"):
		_climber.connect("fall_progress_updated", Callable(self, "_on_climber_fall_progress_updated"))
	if _climber.has_signal("hand_grabbed_hold"):
		_climber.connect("hand_grabbed_hold", Callable(self, "_on_climber_hand_grabbed_hold"))
	if _climber.has_signal("hand_released_hold"):
		_climber.connect("hand_released_hold", Callable(self, "_on_climber_hand_released_hold"))
	if not _climber.has_signal("hand_grabbed_hold") or not _climber.has_signal("hand_released_hold"):
		_climber.hand_anchor_changed.connect(_on_climber_hand_anchor_changed_fallback)
	if _climber.has_signal("sticky_hold_stuck"):
		_climber.connect("sticky_hold_stuck", Callable(self, "_on_climber_sticky_hold_stuck"))
	if _climber.has_signal("water_breached"):
		_climber.connect("water_breached", Callable(self, "_on_climber_water_breached"))
	if _climber.has_signal("wings_changed"):
		_climber.connect("wings_changed", Callable(self, "_on_climber_wings_changed"))
	if _climber.has_signal("slingshot_launched"):
		_climber.connect("slingshot_launched", Callable(self, "_on_climber_slingshot_launched"))
	if _climber.has_signal("hand_burned"):
		_climber.connect("hand_burned", Callable(self, "_on_climber_hand_burned"))

	_world.summit_reached.connect(_on_summit_reached)

	for pad in _world.get_spring_pads():
		pad.pad_bounced.connect(_on_spring_pad_bounced)
	for bumper in _world.get_bumper_pads():
		bumper.bumper_hit.connect(_on_bumper_pad_hit.bind(bumper))
	for bird in _world.get_birds():
		bird.bird_hit_climber.connect(_on_bird_hit_climber.bind(bird))
		bird.bird_swatted.connect(_on_bird_swatted)
	for bell in _world.get_bells():
		bell.bell_rung.connect(_on_bell_rung)
	for wp in _world.get_wing_pickups():
		wp.wings_collected.connect(_on_wing_pickup_collected)
	for gate in _world.get_laser_gates():
		gate.laser_hit_climber.connect(_on_laser_gate_hit)

	_start_coop_btn.pressed.connect(_on_toggle_coop_pressed)
	_start_checkpoint_btn.pressed.connect(_on_toggle_checkpoint_pressed)
	_cal_target_dpi_spin.value_changed.connect(_on_target_dpi_changed)
	_cal_measure_dpi_btn.pressed.connect(_on_open_dpi_measure_pressed)
	_cal_use_saved_btn.pressed.connect(_on_use_saved_pressed)
	_cal_reset_btn.pressed.connect(_reset_calibration_wizard)
	_cal_skip_btn.pressed.connect(_on_skip_to_fallback_pressed)

	_resume_btn.pressed.connect(func() -> void: _set_state(GameState.PLAYING))
	_left_sens_slider.value_changed.connect(_on_left_sens_changed)
	_right_sens_slider.value_changed.connect(_on_right_sens_changed)
	_dpi_sync_toggle_btn.pressed.connect(_on_toggle_dpi_sync_pressed)
	_target_dpi_spin.value_changed.connect(_on_target_dpi_changed)
	_measure_dpi_btn.pressed.connect(_on_open_dpi_measure_pressed)
	_left_dpi_spin.value_changed.connect(_on_left_dpi_changed)
	_right_dpi_spin.value_changed.connect(_on_right_dpi_changed)
	_toggle_mode_btn.pressed.connect(_on_toggle_mode_pressed)
	_pause_coop_btn.pressed.connect(_on_toggle_coop_pressed)
	_pause_checkpoint_btn.pressed.connect(_on_toggle_checkpoint_pressed)
	_hat_cycle_btn.pressed.connect(_on_cycle_hat_pressed)
	_ghost_toggle_btn.pressed.connect(_on_toggle_ghost_pressed)
	_recalibrate_btn.pressed.connect(_enter_calibration)
	_jump_section_btn.pressed.connect(_on_jump_section_pressed)
	_back_to_start_btn.pressed.connect(_on_back_to_start_pressed)

	_save_card_btn.pressed.connect(_on_save_run_card_pressed)
	_climb_again_btn.pressed.connect(_on_climb_again_pressed)
	_victory_menu_btn.pressed.connect(_enter_calibration)

	_dpi_measure_target_spin.value_changed.connect(_on_target_dpi_changed)
	_dpi_measure_confirm_btn.pressed.connect(_confirm_dpi_measure_step)
	_dpi_measure_reset_btn.pressed.connect(_reset_dpi_measure_step)
	_dpi_measure_cancel_btn.pressed.connect(func() -> void: _close_dpi_measure(false))


func _set_state(new_state: GameState) -> void:
	state = new_state
	_dpi_measure_active = false
	_dpi_measure_overlay.visible = false
	_calibration_overlay.visible = (state == GameState.CALIBRATION)
	_pause_menu.visible = (state == GameState.PAUSED)
	_victory_overlay.visible = (state == GameState.VICTORY)
	_hud.visible = true

	var is_playing: bool = (state == GameState.PLAYING)
	if not is_playing:
		_reset_hit_stop()

	var dmi := _dmi()
	if dmi != null:
		dmi.gameplay_input_enabled = is_playing
	_climber.simulation_paused = not is_playing
	if not is_playing and dmi != null:
		dmi.reset_hand_states()

	if DisplayServer.get_name() != "headless":
		Input.mouse_mode = Input.MOUSE_MODE_CAPTURED if is_playing else Input.MOUSE_MODE_VISIBLE

	if state == GameState.PAUSED:
		if not practice_mode and peak_height_meters > records.best_height_meters:
			if records.record_peak_height(peak_height_meters):
				_last_saved_pb_meters = records.best_height_meters
				_refresh_wall_markers()
		_sync_sensitivity_sliders()
		_sync_dpi_controls()
		_refresh_pause_mode_button()
		_refresh_mode_buttons()
		_refresh_hat_ui()
		_section_option.select(clampi(current_section_index, 0, maxi(0, _section_option.item_count - 1)))
	elif state == GameState.CALIBRATION:
		_sync_dpi_controls()
		_refresh_mode_buttons()
		_refresh_calibration_ui()


func _enter_calibration() -> void:
	_reset_calibration_wizard()
	_set_state(GameState.CALIBRATION)


func _reset_calibration_wizard() -> void:
	_cal_step = 1
	_cal_progress.clear()
	_cal_frame_motion.clear()
	_cal_last_move_sec.clear()
	_cal_arm_remaining = CALIBRATION_ARM_DELAY_SEC
	_cal_left_id = ""
	_cal_left_name = ""
	_cal_left_bar.max_value = CALIBRATION_MOTION_THRESHOLD
	_cal_right_bar.max_value = CALIBRATION_MOTION_THRESHOLD
	_cal_left_bar.value = 0.0
	_cal_right_bar.value = 0.0
	_refresh_calibration_ui()


func _pause_calibration_briefly(duration_sec: float = CALIBRATION_UI_PAUSE_SEC) -> void:
	if state != GameState.CALIBRATION:
		return
	_cal_progress.clear()
	_cal_frame_motion.clear()
	_cal_last_move_sec.clear()
	_cal_arm_remaining = maxf(_cal_arm_remaining, duration_sec)
	if _cal_step == 1:
		_cal_left_bar.value = 0.0
	else:
		_cal_right_bar.value = 0.0
	_refresh_calibration_ui()


func _refresh_calibration_ui() -> void:
	var dmi := _dmi()
	var count: int = dmi.detected_devices.size() if dmi != null else 0
	if dmi != null and dmi.has_method("get_bridge_status_hint"):
		var hint_text: String = str(dmi.call("get_bridge_status_hint"))
		_cal_bridge_status.text = hint_text
		if bool(dmi.bridge_connected):
			_cal_bridge_status.add_theme_color_override("font_color", Color("4ade80"))
		else:
			_cal_bridge_status.add_theme_color_override("font_color", Color("fbbf24"))
	elif dmi != null and bool(dmi.bridge_connected):
		_cal_bridge_status.text = "Bridge connected (%d mouse device%s detected)" % [
			count, "" if count == 1 else "s"
		]
		_cal_bridge_status.add_theme_color_override("font_color", Color("4ade80"))
	else:
		_cal_bridge_status.text = "Bridge not running – launch tools/dual_mouse_bridge.py or use 1-Mouse / Gamepad"
		_cal_bridge_status.add_theme_color_override("font_color", Color("fbbf24"))

	if _cal_step == 1:
		_cal_step_label.text = "Step 1/2: Shake the LEFT mouse (~1 sec)"
		if _cal_arm_remaining > 0.0:
			_cal_feedback_label.text = "Release the right mouse – ready in %.1fs..." % _cal_arm_remaining
		else:
			_cal_feedback_label.text = "Shake your LEFT mouse steadily until the teal bar fills."
		_cal_left_bar.value = clampf(_cal_left_bar.value, 0.0, CALIBRATION_MOTION_THRESHOLD)
		_cal_right_bar.value = 0.0
	else:
		_cal_step_label.text = "Step 2/2: Shake the RIGHT mouse (~1 sec)"
		if _cal_arm_remaining > 0.0:
			_cal_feedback_label.text = "Left locked: %s\nGet ready for the RIGHT mouse (%.1fs)..." % [
				_cal_left_name, _cal_arm_remaining
			]
		else:
			_cal_feedback_label.text = "Left locked: %s\nNow shake the RIGHT mouse steadily until the orange bar fills!" % _cal_left_name
		_cal_left_bar.value = CALIBRATION_MOTION_THRESHOLD

	var saved_ready: bool = dmi != null and bool(dmi.has_saved_devices_connected())
	_cal_use_saved_btn.visible = saved_ready
	_cal_use_saved_btn.disabled = not saved_ready
	_cal_measure_dpi_btn.disabled = not saved_ready


func _step_calibration(dt: float) -> void:
	_cal_clock_sec += dt

	# Pause calibration motion detection while typing into a SpinBox/LineEdit
	var focus_owner: Control = get_viewport().gui_get_focus_owner()
	if focus_owner is LineEdit:
		_cal_frame_motion.clear()
		return

	if _cal_arm_remaining > 0.0:
		_cal_arm_remaining = maxf(0.0, _cal_arm_remaining - dt)
		_cal_frame_motion.clear()
		_refresh_calibration_ui()
		return

	# Integrate active motion with a per-second rate cap so high-DPI 1mm nudges can never instant-lock
	for dev_id in _cal_frame_motion.keys():
		var frame_dist: float = float(_cal_frame_motion[dev_id])
		if frame_dist <= 0.0:
			continue
		var has_prev: bool = _cal_last_move_sec.has(dev_id)
		var elapsed: float = (_cal_clock_sec - float(_cal_last_move_sec.get(dev_id, 0.0))) if has_prev else dt
		var sample_dt: float = clampf(elapsed, 0.004, 0.08) if (has_prev and elapsed <= CALIBRATION_DECAY_GRACE_SEC) else minf(dt, 0.04)
		var speed: float = frame_dist / maxf(sample_dt, 0.001)
		if speed >= CALIBRATION_MIN_SPEED:
			var speed_ratio: float = clampf((speed - CALIBRATION_MIN_SPEED) / CALIBRATION_FULL_SPEED_SPAN, 0.25, 1.0)
			var gain: float = speed_ratio * CALIBRATION_MAX_FILL_RATE * sample_dt
			_cal_progress[dev_id] = clampf(float(_cal_progress.get(dev_id, 0.0)) + gain, 0.0, CALIBRATION_MOTION_THRESHOLD)
			_cal_last_move_sec[dev_id] = _cal_clock_sec
	_cal_frame_motion.clear()

	# Decay idle devices back to 0 so accidental bumps never accumulate over time
	var best_progress: float = 0.0
	var winner_id: String = ""
	for dev_id in _cal_progress.keys():
		var last_t: float = float(_cal_last_move_sec.get(dev_id, -10.0))
		if (_cal_clock_sec - last_t) > CALIBRATION_DECAY_GRACE_SEC:
			_cal_progress[dev_id] = maxf(0.0, float(_cal_progress[dev_id]) - CALIBRATION_DECAY_RATE * dt)

		var prog: float = float(_cal_progress[dev_id])
		if _cal_step == 1:
			if prog > best_progress:
				best_progress = prog
			if prog >= CALIBRATION_MOTION_THRESHOLD and winner_id.is_empty():
				winner_id = str(dev_id)
		elif _cal_step == 2:
			if str(dev_id) == _cal_left_id:
				if prog >= CALIBRATION_WRONG_MOUSE_WARN_THRESHOLD:
					var left_disp: String = str(_cal_device_names.get(dev_id, _cal_left_name))
					_cal_feedback_label.text = "That was the left mouse again (%s).\nPlease shake the RIGHT mouse!" % left_disp
					_cal_progress[dev_id] = 0.0
			else:
				if prog > best_progress:
					best_progress = prog
				if prog >= CALIBRATION_MOTION_THRESHOLD and winner_id.is_empty():
					winner_id = str(dev_id)

	if _cal_step == 1:
		_cal_left_bar.value = clampf(best_progress, 0.0, CALIBRATION_MOTION_THRESHOLD)
		_cal_right_bar.value = 0.0
	else:
		_cal_left_bar.value = CALIBRATION_MOTION_THRESHOLD
		_cal_right_bar.value = clampf(best_progress, 0.0, CALIBRATION_MOTION_THRESHOLD)

	if winner_id.is_empty():
		return

	var winner_name: String = str(_cal_device_names.get(winner_id, winner_id))
	if _cal_step == 1:
		_cal_left_id = winner_id
		_cal_left_name = winner_name
		_cal_step = 2
		_cal_progress.clear()
		_cal_frame_motion.clear()
		_cal_last_move_sec.clear()
		_cal_arm_remaining = CALIBRATION_STEP_DELAY_SEC
		_cal_left_bar.value = CALIBRATION_MOTION_THRESHOLD
		_cal_right_bar.value = 0.0
		_refresh_calibration_ui()
	elif _cal_step == 2:
		_cal_right_bar.value = CALIBRATION_MOTION_THRESHOLD
		var dmi := _dmi()
		if dmi != null:
			dmi.set_calibration(_cal_left_id, winner_id)
			dmi.set_manual_fallback(false)
		_restart_climb()
		_show_toast("Calibration complete – Good luck!")


func _on_raw_device_activity(device_id: String, device_name: String, delta: Vector2, button_pressed: bool) -> void:
	_cal_device_names[device_id] = device_name

	if _dpi_measure_active:
		if _dpi_measure_arm_remaining > 0.0 or button_pressed:
			return
		var dmi := _dmi()
		if dmi == null:
			return
		if _dpi_measure_step == 1 and device_id == str(dmi.left_device_id):
			_dpi_measure_left_vec += delta
			_refresh_dpi_measure_ui()
		elif _dpi_measure_step == 2 and device_id == str(dmi.right_device_id):
			_dpi_measure_right_vec += delta
			_refresh_dpi_measure_ui()
		return

	if state != GameState.CALIBRATION:
		return

	# Ignore single clicks and motion during arming cooldown so clicking UI buttons never triggers calibration
	if _cal_arm_remaining > 0.0 or button_pressed:
		return
	if delta == Vector2.ZERO:
		return

	_cal_frame_motion[device_id] = float(_cal_frame_motion.get(device_id, 0.0)) + delta.length()


func _open_dpi_measure() -> void:
	var dmi := _dmi()
	if dmi == null or not bool(dmi.has_saved_devices_connected()):
		_show_toast("Connect & calibrate both mice first to auto-measure DPI")
		return
	_dpi_measure_return_state = state
	_dpi_measure_active = true
	_dpi_measure_step = 1
	_dpi_measure_arm_remaining = DPI_MEASURE_ARM_DELAY_SEC
	_dpi_measure_left_vec = Vector2.ZERO
	_dpi_measure_right_vec = Vector2.ZERO
	_dpi_measure_left_counts = 0.0
	_calibration_overlay.visible = false
	_pause_menu.visible = false
	_dpi_measure_overlay.visible = true
	get_viewport().gui_release_focus()
	_sync_dpi_controls()
	_refresh_dpi_measure_ui()


func _close_dpi_measure(applied: bool) -> void:
	_dpi_measure_active = false
	_dpi_measure_overlay.visible = false
	_calibration_overlay.visible = (_dpi_measure_return_state == GameState.CALIBRATION)
	_pause_menu.visible = (_dpi_measure_return_state == GameState.PAUSED)
	if _dpi_measure_return_state == GameState.CALIBRATION:
		_pause_calibration_briefly(CALIBRATION_ARM_DELAY_SEC)
	_sync_dpi_controls()
	if not applied:
		_show_toast("DPI Auto-Measure cancelled")


func _step_dpi_measure(dt: float) -> void:
	if _dpi_measure_arm_remaining > 0.0:
		_dpi_measure_arm_remaining = maxf(0.0, _dpi_measure_arm_remaining - dt)
		_refresh_dpi_measure_ui()


func _reset_dpi_measure_step() -> void:
	if not _dpi_measure_active:
		return
	if _dpi_measure_step == 1:
		_dpi_measure_left_vec = Vector2.ZERO
	else:
		_dpi_measure_right_vec = Vector2.ZERO
	_dpi_measure_arm_remaining = 0.35
	get_viewport().gui_release_focus()
	_refresh_dpi_measure_ui()


func _confirm_dpi_measure_step() -> void:
	if not _dpi_measure_active or _dpi_measure_arm_remaining > 0.0:
		return
	var dmi := _dmi()
	if dmi == null:
		_close_dpi_measure(false)
		return

	if _dpi_measure_step == 1:
		var dist_l: float = _dpi_measure_left_vec.length()
		if dist_l < DPI_MEASURE_MIN_COUNTS:
			_show_toast("Slide the LEFT mouse further (~10 cm / 4 in) before locking!")
			return
		_dpi_measure_left_counts = dist_l
		_dpi_measure_step = 2
		_dpi_measure_right_vec = Vector2.ZERO
		_dpi_measure_arm_remaining = DPI_MEASURE_ARM_DELAY_SEC
		get_viewport().gui_release_focus()
		_refresh_dpi_measure_ui()
	else:
		var dist_r: float = _dpi_measure_right_vec.length()
		if dist_r < DPI_MEASURE_MIN_COUNTS:
			_show_toast("Slide the RIGHT mouse further (~10 cm / 4 in) before locking!")
			return
		var est_left_dpi: float = float(dmi.estimate_dpi_from_counts(_dpi_measure_left_counts))
		var est_right_dpi: float = float(dmi.estimate_dpi_from_counts(dist_r))
		dmi.set_dpi_sync_settings(true, float(dmi.target_dpi), est_left_dpi, est_right_dpi)
		_close_dpi_measure(true)
		_show_toast(
			"Synced both mice to %d DPI! (L: %d DPI, R: %d DPI)" % [
				int(round(float(dmi.target_dpi))),
				int(round(est_left_dpi)),
				int(round(est_right_dpi)),
			],
			3.4
		)


func _refresh_dpi_measure_ui() -> void:
	if not _dpi_measure_active:
		return
	var dmi := _dmi()
	var left_counts: float = _dpi_measure_left_vec.length() if _dpi_measure_step == 1 else _dpi_measure_left_counts
	var right_counts: float = _dpi_measure_right_vec.length()
	var left_est: int = int(round(float(dmi.estimate_dpi_from_counts(left_counts)))) if (dmi != null and left_counts >= DPI_MEASURE_MIN_COUNTS) else 0
	var right_est: int = int(round(float(dmi.estimate_dpi_from_counts(right_counts)))) if (dmi != null and right_counts >= DPI_MEASURE_MIN_COUNTS) else 0

	_dpi_measure_left_bar.value = clampf(left_counts, 0.0, _dpi_measure_left_bar.max_value)
	_dpi_measure_right_bar.value = clampf(right_counts, 0.0, _dpi_measure_right_bar.max_value)

	if _dpi_measure_step == 1:
		_dpi_measure_step_label.text = "Step 1/2: Slide LEFT mouse straight 10 cm (4 in), then press SPACE"
		_dpi_measure_confirm_btn.text = "Lock Left (Space)"
		if _dpi_measure_arm_remaining > 0.0:
			_dpi_measure_stats_label.text = "Get ready... (%.1fs)" % _dpi_measure_arm_remaining
		elif left_est > 0:
			_dpi_measure_stats_label.text = "Left travel: %d counts (est. %d DPI) — press SPACE to lock" % [int(round(left_counts)), left_est]
		else:
			_dpi_measure_stats_label.text = "Left travel: %d counts — slide straight 10 cm (4 in)" % int(round(left_counts))
	else:
		_dpi_measure_step_label.text = "Step 2/2: Slide RIGHT mouse the SAME 10 cm, then press SPACE"
		_dpi_measure_confirm_btn.text = "Lock Right & Sync (Space)"
		if _dpi_measure_arm_remaining > 0.0:
			_dpi_measure_stats_label.text = "Left locked (~%d DPI) · Get ready for RIGHT mouse (%.1fs)..." % [left_est, _dpi_measure_arm_remaining]
		elif right_est > 0:
			_dpi_measure_stats_label.text = "Left: ~%d DPI | Right travel: %d counts (est. %d DPI) — press SPACE" % [
				left_est, int(round(right_counts)), right_est
			]
		else:
			_dpi_measure_stats_label.text = "Left: ~%d DPI | Right travel: %d counts — slide same distance" % [
				left_est, int(round(right_counts))
			]


func _on_hand_motion(hand: StringName, delta: Vector2) -> void:
	if _dual_mouse_widget != null:
		_dual_mouse_widget.feed_motion(hand, delta)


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
		if dmi.has_method("set_gamepad_mode_allowed"):
			dmi.call("set_gamepad_mode_allowed", true)
	_restart_climb()
	_show_toast("1-Mouse / Gamepad Mode started")


func _on_toggle_mode_pressed() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	var switched_to_bridge: bool = bool(dmi.toggle_fallback_mode())
	_refresh_pause_mode_button()
	if switched_to_bridge:
		_show_toast("Dual-Mouse Bridge enabled")
	elif not bool(dmi.bridge_connected):
		_show_toast("Bridge unreachable – staying in 1-Mouse / Gamepad Mode")
	elif not bool(dmi.is_calibrated()):
		_show_toast("Calibrate both mice first")
	else:
		_show_toast("1-Mouse / Gamepad Mode enabled")


func _on_toggle_coop_pressed() -> void:
	set_coop_mode(not coop_tracker.enabled)
	_pause_calibration_briefly()
	_show_toast("2-Player Co-op ON (P1 Left / P2 Right)" if coop_tracker.enabled else "Solo Mode (2 Mice)")


func _on_toggle_checkpoint_pressed() -> void:
	set_checkpoint_mode(not checkpoint_mode)
	_pause_calibration_briefly()
	_show_toast("Checkpoint Mode ON (Bells & Stages save!)" if checkpoint_mode else "★ Purist Mode (No Checkpoints)")


func _on_cycle_hat_pressed() -> void:
	var unlocked: Array[String] = records.get_unlocked_hats()
	if unlocked.is_empty():
		return
	var cur_idx: int = unlocked.find(records.selected_hat)
	var next_idx: int = (cur_idx + 1) % unlocked.size()
	var next_hat: String = unlocked[next_idx]
	records.set_selected_hat(next_hat)
	if _climber.has_method("set_hat"):
		_climber.call("set_hat", next_hat)
	_refresh_hat_ui()
	var info: Dictionary = records.get_hat_info(next_hat)
	_show_toast("Equipped: %s" % str(info.get("name", next_hat)))


func _on_toggle_ghost_pressed() -> void:
	ghost_enabled = not ghost_enabled
	if not ghost_enabled:
		_ghost_climber.visible = false
	_refresh_mode_buttons()
	_show_toast("PB Ghost enabled" if ghost_enabled else "PB Ghost hidden")


func _on_jump_section_pressed() -> void:
	var selected: int = _section_option.selected
	if selected >= 0:
		jump_to_section(selected)


func _on_back_to_start_pressed() -> void:
	_restart_climb()


func _on_climb_again_pressed() -> void:
	_restart_climb()


func _on_save_run_card_pressed() -> void:
	var saved_path: String = RunSummaryCard.save_viewport_card(get_viewport())
	if saved_path.is_empty():
		_show_toast("Run Card PNG unavailable in headless mode")
	else:
		_show_toast("Saved Run Card PNG: %s" % saved_path)


func _restart_climb() -> void:
	_reset_hit_stop()
	practice_mode = false
	elapsed_time_sec = 0.0
	timer_running = false
	peak_height_meters = 0.0
	_prev_height_meters = 0.0
	falls_count = 0
	total_meters_fallen = 0.0
	clutch_saves_count = 0
	current_section_index = 0
	_highest_section_reached = 0
	_camera_shake = 0.0
	_clutch_zoom_punch = 0.0
	_camera_zoom_scalar = 1.0
	_live_is_falling = false
	_live_fall_drop_meters = 0.0
	_live_fall_speed = 0.0
	_last_fall_cause = ""
	_active_checkpoint_pos = ClimbingWorld.CLIMBER_SPAWN
	_checkpoint_active = false
	_run_stage_splits.clear()
	_meter_ascend_time.clear()
	_meter_ascend_time[0] = 0.0
	coop_tracker.reset_run()
	_hats_at_run_start = records.get_unlocked_hats()
	_vfx_spawner.clear_all()
	_ghost_climber.visible = false

	if not checkpoint_mode:
		ghost_recorder.start_recording()

	_world.reset_world()
	_climber.reset_to(ClimbingWorld.CLIMBER_SPAWN)
	_fallback_fall_peak_y = ClimbingWorld.CLIMBER_SPAWN.y
	if _climber.has_method("set_hat"):
		_climber.call("set_hat", records.selected_hat)
	if _climber.has_method("set_coop_labels"):
		_climber.call("set_coop_labels", coop_tracker.enabled, coop_tracker.left_name, coop_tracker.right_name)

	_camera.global_position = _compute_target_camera_pos()
	_camera.zoom = Vector2.ONE
	_camera.reset_smoothing()
	_refresh_splits_ui()
	_refresh_wall_markers()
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


func _on_new_stage_reached(sec_idx: int, sec: Dictionary) -> void:
	var sec_name: String = str(sec.get("name", ""))
	var accent: Color = sec.get("accent_color", Color("fef08a")) as Color
	_show_zone_banner(
		"Stage %d/%d: %s" % [sec_idx + 1, _world.get_section_count(), sec_name],
		accent
	)

	if checkpoint_mode:
		_active_checkpoint_pos = _world.get_section_spawn(sec_idx)
		_checkpoint_active = true
		_refresh_wall_markers()

	var split_delta: float = NAN
	if not practice_mode and not checkpoint_mode:
		split_delta = records.record_stage_split(sec_idx, elapsed_time_sec)
	elif records.best_stage_splits.has(sec_idx):
		split_delta = elapsed_time_sec - float(records.best_stage_splits[sec_idx])

	_run_stage_splits.append({
		"index": sec_idx,
		"name": sec_name,
		"time": elapsed_time_sec,
		"delta": split_delta,
	})
	_refresh_splits_ui()

	match sec_idx:
		10:
			_show_toast("ACT II! Water: Hold mouse to paddle, release to recover!", 3.6)
		11:
			_show_toast("HOT holds burn fast! Pull SLINGSHOT holds down & release!", 3.4)
		12:
			_show_toast("L/R holds match hands! Grab vines & pump left/right to swing!", 3.4)
		13:
			_show_toast("Grab WINGS! Flap mice DOWN to fly, hold buttons to GLIDE!", 3.6)
		14:
			_show_toast("Watch PHASE hold timers & time the LASER gates!", 3.4)
		15:
			_show_toast("HYBRID! Fly between floating water bubbles & breach upward!", 3.6)
		16:
			_show_toast("LOW-G SPACE! Gentle pulls launch far · Pull COUNTERWEIGHT pulleys!", 3.6)
		17:
			_show_toast("FINAL STAGE: THE APEX! Every skill to the 466 m Summit!", 3.8)


func _on_first_climb_action() -> void:
	if state == GameState.PLAYING and not timer_running:
		timer_running = true


func _on_climber_dyno_launched(_launch_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 4.2)
	_dyno_speedline_burst = 0.85
	_trigger_hit_stop(0.03)
	_vfx_spawner.spawn_chalk_burst(_climber.global_position, Color("f8efd9"), 11)


func _on_spring_pad_bounced(climber_node: Climber, _launch_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 5.2)
	_vfx_spawner.spawn_spring_rings(climber_node.global_position + Vector2(0.0, 22.0), Color("bef264"))
	_vfx_spawner.spawn_floating_callout(climber_node.global_position + Vector2(0.0, -52.0), "BOING!", Color("bef264"), 1.2)
	_show_toast("BOING!")


func _on_bumper_pad_hit(_climber_node: Node2D, _impulse: Vector2, pad: BumperPad) -> void:
	_camera_shake = maxf(_camera_shake, 7.2)
	_last_fall_cause = "bumper"
	_vfx_spawner.spawn_sparks(pad.global_position, Color("f472b6"), 16)
	_vfx_spawner.spawn_floating_callout(pad.global_position + Vector2(0.0, -34.0), "BUMP!", Color("f472b6"), 1.2)
	_play_event_sfx(_sfx_bumper, -2.0)


func _on_bird_hit_climber(_climber_node: Node2D, _impulse: Vector2, bird: HazardBird) -> void:
	_camera_shake = maxf(_camera_shake, 7.8)
	_last_fall_cause = "bird"
	_vfx_spawner.spawn_feathers(bird.global_position, 14)
	_vfx_spawner.spawn_floating_callout(bird.global_position + Vector2(0.0, -34.0), "SQUAWK!", Color("fb923c"), 1.2)
	_play_event_sfx(_sfx_bird_squawk, -2.0)
	_show_toast("SQUAWK! Swat birds away with a free hand!")


func _on_bird_swatted(bird: HazardBird) -> void:
	_camera_shake = maxf(_camera_shake, 3.0)
	_vfx_spawner.spawn_feathers(bird.global_position, 12)
	_vfx_spawner.spawn_floating_callout(bird.global_position + Vector2(0.0, -32.0), "SHOO!", Color("fef08a"), 1.05)
	_play_event_sfx(_sfx_bird_squawk, -5.0)


func _on_bell_rung(bell: ClimbBell, _hand: StringName) -> void:
	_camera_shake = maxf(_camera_shake, 3.5)
	_vfx_spawner.spawn_sparks(bell.global_position, Color("fde047"), 14)
	_play_event_sfx(_sfx_bell, -2.0)

	if bell.is_checkpoint and checkpoint_mode:
		var inward_x: float = -60.0 if bell.global_position.x > 0.0 else 60.0
		_active_checkpoint_pos = bell.global_position + Vector2(inward_x, 45.0)
		_checkpoint_active = true
		_refresh_wall_markers()
		_vfx_spawner.spawn_floating_callout(bell.global_position + Vector2(0.0, -36.0), "CHECKPOINT!", Color("34d399"), 1.25)
		_show_toast("CHECKPOINT SAVED! Press R to respawn here")
	else:
		var callout_txt: String = bell.label_text if not bell.label_text.is_empty() else "DING!"
		_vfx_spawner.spawn_floating_callout(bell.global_position + Vector2(0.0, -36.0), callout_txt, Color("fde047"), 1.15)
		_show_toast("%s!" % callout_txt)


func _on_climber_clutch_save(drop_meters: float, hand: StringName) -> void:
	clutch_saves_count += 1
	records.record_clutch_save()
	coop_tracker.note_clutch(hand)
	_clutch_zoom_punch = 0.09
	_camera_shake = maxf(_camera_shake, 6.0)
	_trigger_hit_stop(0.055)
	_vfx_spawner.spawn_sparks(_climber.get_hand_world_position(hand), Color("fde047"), 18)
	_vfx_spawner.spawn_floating_callout(
		_climber.global_position + Vector2(0.0, -58.0),
		"CLUTCH SAVE! (%.1fm)" % drop_meters,
		Color("fde047"),
		1.3
	)
	_play_event_sfx(_sfx_clutch, -1.5)
	_show_toast("CLUTCH SAVE! Caught a %.1f m fall!" % drop_meters, 3.0)
	_check_new_hat_unlocks()


func _on_climber_fall_progress_updated(is_falling: bool, current_drop_meters: float, fall_speed: float) -> void:
	_has_climber_fall_signal = true
	_live_is_falling = is_falling
	_live_fall_drop_meters = current_drop_meters
	_live_fall_speed = fall_speed


func _on_climber_hand_grabbed_hold(hand: StringName, _hold: ClimbHold) -> void:
	coop_tracker.note_grab(hand)
	# Subtle tactile impact shake & micro-hitstop when catching a hold out of a fast jump/fall
	var spd: float = _climber.velocity.length()
	if not _climber.is_on_floor() and spd > 290.0:
		_camera_shake = maxf(_camera_shake, clampf(spd * 0.008, 1.8, 4.0))
		if spd > 460.0:
			_trigger_hit_stop(0.022)


func _on_climber_hand_released_hold(hand: StringName, _hold: ClimbHold, reason: String) -> void:
	coop_tracker.note_release(hand, reason, elapsed_time_sec)
	_last_fall_cause = reason


func _on_climber_hand_anchor_changed_fallback(hand: StringName, anchored: bool) -> void:
	if anchored:
		coop_tracker.note_grab(hand)
	else:
		coop_tracker.note_release(hand, _last_fall_cause, elapsed_time_sec)


func _on_climber_sticky_hold_stuck(hand: StringName) -> void:
	var hpos: Vector2 = _climber.get_hand_world_position(hand)
	_vfx_spawner.spawn_slime_drops(hpos, 8)
	_vfx_spawner.spawn_floating_callout(hpos + Vector2(0.0, -24.0), "STICKY!", Color("facc15"), 0.95)


func _on_wing_pickup_collected(_climber_node: Node2D, pickup: WingPickup) -> void:
	_camera_shake = maxf(_camera_shake, 3.0)
	_vfx_spawner.spawn_sparks(pickup.global_position, Color("fde047"), 14)
	_vfx_spawner.spawn_feathers(pickup.global_position, 10)
	_vfx_spawner.spawn_floating_callout(pickup.global_position + Vector2(0.0, -36.0), "WINGS!", Color("fde047"), 1.2)
	_play_event_sfx(_sfx_wings, -2.0)
	_show_toast("WINGS! Flap mice DOWN to fly, hold buttons to GLIDE!", 3.2)


func _on_laser_gate_hit(_climber_node: Node2D, _impulse: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 7.6)
	_last_fall_cause = "laser"
	_vfx_spawner.spawn_sparks(_climber.global_position, Color("f43f5e"), 16)
	_vfx_spawner.spawn_floating_callout(_climber.global_position + Vector2(0.0, -48.0), "ZAPPED!", Color("f43f5e"), 1.2)
	_play_event_sfx(_sfx_laser_zap, -2.0)
	_show_toast("ZAPPED! Time the laser cycles!")


func _on_climber_water_breached(_breach_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 4.2)
	_vfx_spawner.spawn_floating_callout(_climber.global_position + Vector2(0.0, -48.0), "BREACH!", Color("22d3ee"), 1.15)


func _on_climber_wings_changed(active: bool) -> void:
	if not active and state == GameState.PLAYING:
		_show_toast("Wings faded – back to pure climbing!", 2.2)


func _on_climber_slingshot_launched(_launch_vel: Vector2) -> void:
	_camera_shake = maxf(_camera_shake, 5.8)
	_trigger_hit_stop(0.04)
	_vfx_spawner.spawn_floating_callout(_climber.global_position + Vector2(0.0, -56.0), "SLINGSHOT!", Color("f472b6"), 1.25)


func _on_climber_hand_burned(hand: StringName) -> void:
	var hpos: Vector2 = _climber.get_hand_world_position(hand)
	_vfx_spawner.spawn_floating_callout(hpos + Vector2(0.0, -24.0), "HOT!", Color("fb923c"), 1.0)


func _on_climber_big_fall_landed(drop_meters: float) -> void:
	falls_count += 1
	total_meters_fallen += drop_meters
	_camera_shake = minf(20.0, 7.0 + drop_meters * 0.65)
	_trigger_hit_stop(0.065)

	var peak_y: float = _climber.global_position.y - drop_meters * ClimbingWorld.PIXELS_PER_METER
	if _climber.has_method("get_air_peak_y"):
		var reported_peak: float = float(_climber.call("get_air_peak_y"))
		if reported_peak < _climber.global_position.y:
			peak_y = reported_peak

	var land_m: int = int(floor(_world.get_height_meters(_climber.global_position.y)))
	var prev_time: float = _lookup_ascent_time(land_m)
	var time_lost: float = maxf(0.0, elapsed_time_sec - prev_time)

	var splat_msg: String = "SPLAT! -%.1f m (%s)" % [drop_meters, _format_lost_time(time_lost)]
	if coop_tracker.enabled:
		var blame: Dictionary = coop_tracker.attribute_fall(drop_meters, elapsed_time_sec)
		var blame_text: String = str(blame.get("message", ""))
		if not blame_text.is_empty():
			splat_msg += "\n" + blame_text
	_show_toast(splat_msg, 3.6)

	_vfx_spawner.spawn_floating_callout(
		_climber.global_position + Vector2(0.0, -56.0),
		"SPLAT! -%.1fm" % drop_meters,
		Color("f87171"),
		1.25
	)
	_play_event_sfx(_sfx_splat, -1.5)

	if not practice_mode:
		var sec: Dictionary = _world.get_section_for_y(peak_y)
		records.record_fall(peak_y, drop_meters, str(sec.get("name", "")), _last_fall_cause)
		_refresh_wall_markers()
		_check_new_hat_unlocks()

	_live_is_falling = false
	_live_fall_drop_meters = 0.0
	_fallback_fall_peak_y = _climber.global_position.y


func _on_climber_hold_slipped(hand: StringName, reason: String) -> void:
	_last_fall_cause = reason
	var hpos: Vector2 = _climber.get_hand_world_position(hand)
	if reason == "ice":
		_show_toast("Ice – slipped!")
	elif reason == "crumble":
		_show_toast("Hold shattered!")
	elif reason == "tension":
		_vfx_spawner.spawn_sparks(hpos, Color("f87171"), 8)
		_show_toast("Overstretched – grip snapped!")
	elif reason == "burn":
		_show_toast("Too hot – hand burned!")
	elif reason == "phase":
		_show_toast("Phase hold faded!")


func _on_summit_reached() -> void:
	if state != GameState.PLAYING:
		return
	timer_running = false
	_reset_hit_stop()

	var is_purist: bool = not practice_mode and not checkpoint_mode
	var is_pb_time: bool = false

	if not practice_mode:
		records.record_peak_height(_world.get_summit_height_meters())
		_last_saved_pb_meters = records.best_height_meters
		is_pb_time = records.record_summit_clear(elapsed_time_sec, is_purist)
		if is_purist and is_pb_time:
			best_time_sec = elapsed_time_sec
			ghost_recorder.save_best_ghost()
			ghost_recorder.load_best_ghost()
		elif records.best_time_sec >= 0.0:
			best_time_sec = records.best_time_sec
		_refresh_wall_markers()

	var new_hat_names: Array[String] = []
	for hat_id in records.get_unlocked_hats():
		if _hats_at_run_start.find(hat_id) == -1:
			var info: Dictionary = records.get_hat_info(hat_id)
			new_hat_names.append(str(info.get("name", hat_id)))
	_known_unlocked_hats = records.get_unlocked_hats()

	var dmi := _dmi()
	var mode_name: String = str(dmi.get_mode_display_name()) if dmi != null else "1-Mouse Test Mode"
	var rank: String = RunSummaryCard.compute_rank(elapsed_time_sec, falls_count, is_purist)
	var summary_stats: Dictionary = {
		"time_sec": elapsed_time_sec,
		"best_time_sec": best_time_sec,
		"falls": falls_count,
		"meters_fallen": total_meters_fallen,
		"clutch_saves": clutch_saves_count,
		"purist": is_purist,
		"coop": coop_tracker.enabled,
		"coop_summary": coop_tracker.get_summary_text() if coop_tracker.enabled else "",
		"mode_name": mode_name,
		"is_pb_time": is_pb_time,
		"rank": rank,
		"new_hats": new_hat_names,
	}
	_victory_stats_label.text = RunSummaryCard.build_summary_text(summary_stats)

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
		_sync_dpi_controls()


func _on_input_mode_changed(_mode: int) -> void:
	_refresh_pause_mode_button()


func _on_left_sens_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_left_sensitivity(val)
	_left_sens_value.text = "%.2fx" % val
	_sync_dpi_controls()


func _on_right_sens_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi != null:
		dmi.set_right_sensitivity(val)
	_right_sens_value.text = "%.2fx" % val
	_sync_dpi_controls()


func _sync_sensitivity_sliders() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	_left_sens_slider.set_value_no_signal(float(dmi.left_sensitivity))
	_left_sens_value.text = "%.2fx" % float(dmi.left_sensitivity)
	_right_sens_slider.set_value_no_signal(float(dmi.right_sensitivity))
	_right_sens_value.text = "%.2fx" % float(dmi.right_sensitivity)


func _on_toggle_dpi_sync_pressed() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	var next_enabled: bool = not bool(dmi.dpi_sync_enabled)
	dmi.set_dpi_sync_enabled(next_enabled)
	_sync_dpi_controls()
	_show_toast("DPI Sync ON (%d DPI)" % int(round(float(dmi.target_dpi))) if next_enabled else "DPI Sync OFF")


func _on_target_dpi_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	dmi.set_target_dpi(val)
	_pause_calibration_briefly()
	_sync_dpi_controls()


func _on_left_dpi_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	dmi.set_left_mouse_dpi(val)
	_sync_dpi_controls()


func _on_right_dpi_changed(val: float) -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	dmi.set_right_mouse_dpi(val)
	_sync_dpi_controls()


func _on_open_dpi_measure_pressed() -> void:
	_open_dpi_measure()


func _sync_dpi_controls() -> void:
	var dmi := _dmi()
	if dmi == null:
		return
	var sync_on: bool = bool(dmi.dpi_sync_enabled)
	var t_dpi: float = float(dmi.target_dpi)
	var l_dpi: float = float(dmi.left_mouse_dpi)
	var r_dpi: float = float(dmi.right_mouse_dpi)

	if _dpi_sync_toggle_btn != null:
		_dpi_sync_toggle_btn.text = "DPI Sync: ON" if sync_on else "DPI Sync: OFF"
	if _target_dpi_spin != null:
		_target_dpi_spin.set_value_no_signal(t_dpi)
		_target_dpi_spin.editable = sync_on
	if _cal_target_dpi_spin != null:
		_cal_target_dpi_spin.set_value_no_signal(t_dpi)
	if _dpi_measure_target_spin != null:
		_dpi_measure_target_spin.set_value_no_signal(t_dpi)
	if _left_dpi_spin != null:
		_left_dpi_spin.set_value_no_signal(l_dpi)
		_left_dpi_spin.editable = sync_on
	if _right_dpi_spin != null:
		_right_dpi_spin.set_value_no_signal(r_dpi)
		_right_dpi_spin.editable = sync_on
	if _measure_dpi_btn != null:
		_measure_dpi_btn.disabled = not bool(dmi.has_saved_devices_connected())
	if _cal_measure_dpi_btn != null:
		_cal_measure_dpi_btn.disabled = not bool(dmi.has_saved_devices_connected())
	if _dpi_info_label != null:
		if sync_on:
			_dpi_info_label.text = "Synced to %d DPI (Effective scale — L: %.2fx · R: %.2fx)" % [
				int(round(t_dpi)),
				float(dmi.get_effective_left_scale()),
				float(dmi.get_effective_right_scale()),
			]
		else:
			_dpi_info_label.text = "DPI Sync OFF — using raw mouse counts × sensitivity (L: %.2fx · R: %.2fx)" % [
				float(dmi.left_sensitivity),
				float(dmi.right_sensitivity),
			]


func _refresh_pause_mode_button() -> void:
	if _toggle_mode_btn == null:
		return
	var dmi := _dmi()
	var mode_name: String = str(dmi.get_mode_display_name()) if dmi != null else "1-Mouse Test Mode"
	_toggle_mode_btn.text = "Input Mode: %s (F1 to switch)" % mode_name


func _refresh_mode_buttons() -> void:
	if _start_coop_btn != null:
		_start_coop_btn.text = "2-Player Co-op (2 Mice, 1 Body)" if coop_tracker.enabled else "Solo (2 Mice)"
	if _start_checkpoint_btn != null:
		_start_checkpoint_btn.text = "⚑ Checkpoint Mode" if checkpoint_mode else "★ Purist (No Checkpoints)"
	if _pause_coop_btn != null:
		_pause_coop_btn.text = "Co-op: ON (2P 1 Body)" if coop_tracker.enabled else "Co-op: OFF (Solo)"
	if _pause_checkpoint_btn != null:
		_pause_checkpoint_btn.text = "Rules: ⚑ Checkpoints" if checkpoint_mode else "Rules: ★ Purist"
	if _ghost_toggle_btn != null:
		var has_ghost: bool = ghost_recorder.has_playback()
		var status_str: String = "ON" if ghost_enabled else "OFF"
		_ghost_toggle_btn.text = "PB Ghost: %s%s" % [status_str, "" if has_ghost else " (no PB)"]


func _refresh_hat_ui() -> void:
	var unlocked: Array[String] = records.get_unlocked_hats()
	var total: int = RunRecords.HAT_CATALOG.size()
	var info: Dictionary = records.get_hat_info(records.selected_hat)
	var hat_name: String = str(info.get("name", "Hard Hat"))
	if _hat_cycle_btn != null:
		_hat_cycle_btn.text = "Hat: %s (%d/%d)" % [hat_name, unlocked.size(), total]

	if _hat_hint_label != null:
		var next_locked: Dictionary = {}
		for entry in RunRecords.HAT_CATALOG:
			var hid: String = str(entry.get("id", ""))
			if not records.is_hat_unlocked(hid):
				next_locked = entry
				break
		if next_locked.is_empty():
			_hat_hint_label.text = "All %d cosmetic hats unlocked!" % total
		else:
			_hat_hint_label.text = "Next Hat: %s — %s" % [
				str(next_locked.get("name", "")),
				str(next_locked.get("unlock_hint", "")),
			]


func _check_new_hat_unlocks() -> void:
	var current_unlocked: Array[String] = records.get_unlocked_hats()
	for hat_id in current_unlocked:
		if _known_unlocked_hats.find(hat_id) == -1:
			_known_unlocked_hats.append(hat_id)
			var info: Dictionary = records.get_hat_info(hat_id)
			var hat_name: String = str(info.get("name", hat_id))
			_vfx_spawner.spawn_sparks(_climber.global_position + Vector2(0.0, -34.0), Color("fde047"), 16)
			_vfx_spawner.spawn_floating_callout(
				_climber.global_position + Vector2(0.0, -76.0),
				"HAT UNLOCKED: %s!" % hat_name,
				Color("fde047"),
				1.2
			)
			_show_toast("New Hat Unlocked: %s! (Equip in ESC menu)" % hat_name, 3.2)


func _refresh_splits_ui() -> void:
	if _splits_list == null:
		return
	for child in _splits_list.get_children():
		child.queue_free()

	if _run_stage_splits.is_empty():
		var placeholder := Label.new()
		placeholder.text = "Reach Stage 2 for live splits..."
		placeholder.add_theme_font_size_override("font_size", 12)
		placeholder.add_theme_color_override("font_color", Color(0.62, 0.72, 0.84, 0.72))
		_splits_list.add_child(placeholder)
		return

	var start_idx: int = maxi(0, _run_stage_splits.size() - 6)
	for i in range(start_idx, _run_stage_splits.size()):
		var entry: Dictionary = _run_stage_splits[i]
		var stage_num: int = int(entry.get("index", 0)) + 1
		var t_val: float = float(entry.get("time", 0.0))
		var delta_val: float = float(entry.get("delta", NAN))

		var row := Label.new()
		row.add_theme_font_size_override("font_size", 12)
		if is_nan(delta_val):
			row.text = "Stage %d: %s (NEW)" % [stage_num, _format_time(t_val)]
			row.add_theme_color_override("font_color", Color("fde047"))
		elif delta_val <= 0.0:
			row.text = "Stage %d: %s (%.1fs)" % [stage_num, _format_time(t_val), delta_val]
			row.add_theme_color_override("font_color", Color("4ade80"))
		else:
			row.text = "Stage %d: %s (+%.1fs)" % [stage_num, _format_time(t_val), delta_val]
			row.add_theme_color_override("font_color", Color("f87171"))
		_splits_list.add_child(row)


func _refresh_wall_markers() -> void:
	var cp_y: float = _active_checkpoint_pos.y
	_world.refresh_wall_markers(
		records.best_height_meters,
		records.rip_markers,
		cp_y,
		checkpoint_mode and _checkpoint_active
	)


func _track_ascent_timestamps(current_m: float) -> void:
	if current_m > _prev_height_meters:
		var from_bucket: int = maxi(0, int(floor(_prev_height_meters)))
		var to_bucket: int = maxi(0, int(floor(current_m)))
		for b in range(from_bucket, to_bucket + 1):
			_meter_ascend_time[b] = elapsed_time_sec
	_prev_height_meters = current_m


func _lookup_ascent_time(meter_bucket: int) -> float:
	if _meter_ascend_time.has(meter_bucket):
		return float(_meter_ascend_time[meter_bucket])
	var best_b: int = -1
	var best_t: float = 0.0
	for k in _meter_ascend_time.keys():
		var b: int = int(k)
		if b <= meter_bucket and b > best_b:
			best_b = b
			best_t = float(_meter_ascend_time[k])
	return best_t


func _update_fallback_fall_tracking() -> void:
	var anchored: bool = _climber.is_hand_anchored(&"left") or _climber.is_hand_anchored(&"right")
	if anchored or _climber.is_on_floor():
		_fallback_fall_peak_y = _climber.global_position.y
		_live_is_falling = false
		_live_fall_drop_meters = 0.0
		_live_fall_speed = 0.0
		return
	_fallback_fall_peak_y = minf(_fallback_fall_peak_y, _climber.global_position.y)
	var drop_m: float = maxf(0.0, (_climber.global_position.y - _fallback_fall_peak_y) / ClimbingWorld.PIXELS_PER_METER)
	_live_fall_speed = maxf(0.0, _climber.velocity.y)
	_live_fall_drop_meters = drop_m
	_live_is_falling = _climber.velocity.y > 180.0 and drop_m > 1.0


func _update_fall_counter_ui() -> void:
	if state == GameState.PLAYING and _live_is_falling and _live_fall_drop_meters > LIVE_FALL_COUNTER_THRESHOLD_M:
		_fall_counter_label.visible = true
		_fall_counter_label.text = "-%.1f m" % _live_fall_drop_meters
		var danger_t: float = clampf((_live_fall_drop_meters - LIVE_FALL_COUNTER_THRESHOLD_M) / 18.0, 0.0, 1.0)
		var counter_col: Color = Color("fbbf24").lerp(Color("ef4444"), danger_t)
		_fall_counter_label.add_theme_color_override("font_color", counter_col)
		var pulse: float = 1.0 + danger_t * 0.14 * (0.5 + 0.5 * sin(float(Time.get_ticks_msec()) * 0.025))
		_fall_counter_label.scale = Vector2(pulse, pulse)
	else:
		_fall_counter_label.visible = false
		_fall_counter_label.scale = Vector2.ONE


func _trigger_hit_stop(duration_sec: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if duration_sec <= 0.0:
		return
	_hit_stop_remaining = maxf(_hit_stop_remaining, duration_sec)
	Engine.time_scale = 0.05


func _reset_hit_stop() -> void:
	_hit_stop_remaining = 0.0
	Engine.time_scale = 1.0


func _update_camera(delta: float) -> void:
	var target: Vector2 = _compute_target_camera_pos()
	_camera.global_position = _camera.global_position.lerp(target, clampf(delta * 8.0, 0.0, 1.0))

	# Dynamic camera zoom: pull back on fast falls, lean in on high grip tension, punch on clutch save
	var target_zoom: float = 1.0
	if state == GameState.PLAYING:
		var anchored_any: bool = _climber.is_hand_anchored(&"left") or _climber.is_hand_anchored(&"right")
		if not anchored_any and _climber.velocity.y > 300.0:
			var fall_t: float = clampf((_climber.velocity.y - 300.0) / 580.0, 0.0, 1.0)
			target_zoom = lerpf(1.0, 0.80, fall_t)
		else:
			var max_tension: float = maxf(_get_hand_tension(&"left"), _get_hand_tension(&"right"))
			if max_tension > 0.65:
				var tension_t: float = clampf((max_tension - 0.65) / 0.35, 0.0, 1.0)
				target_zoom = lerpf(1.0, 1.05, tension_t)

	_clutch_zoom_punch = maxf(0.0, _clutch_zoom_punch - delta * 0.42)
	var desired_zoom: float = clampf(target_zoom + _clutch_zoom_punch, 0.78, 1.16)
	_camera_zoom_scalar = lerpf(_camera_zoom_scalar, desired_zoom, clampf(delta * 5.2, 0.0, 1.0))
	_camera.zoom = Vector2(_camera_zoom_scalar, _camera_zoom_scalar)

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
	_stats_row_label.text = "Best: %.1f m · Falls: %d · Saves: %d" % [
		maxf(peak_height_meters, records.best_height_meters),
		falls_count,
		clutch_saves_count,
	]

	var badge_text: String = "⚙ PRACTICE" if practice_mode else ("⚑ CHECKPOINT" if checkpoint_mode else "★ PURIST")
	if coop_tracker.enabled:
		badge_text += " · CO-OP"
	_run_badge_label.text = "%s  ·  F2 Mice  ·  F3 Splits" % badge_text
	if practice_mode:
		_run_badge_label.add_theme_color_override("font_color", Color("93c5fd"))
	elif checkpoint_mode:
		_run_badge_label.add_theme_color_override("font_color", Color("34d399"))
	else:
		_run_badge_label.add_theme_color_override("font_color", Color("fde047"))

	var dmi := _dmi()
	var bridge_ok: bool = dmi != null and bool(dmi.bridge_connected)
	var mode_name: String = str(dmi.get_mode_display_name()) if dmi != null else "1-Mouse Test Mode"
	var bridge_tag: String = "Bridge OK" if bridge_ok else "Bridge off"
	_mode_label.text = "%s (%s)" % [mode_name, bridge_tag]

	var left_anchored: bool = _climber.is_hand_anchored(&"left")
	var right_anchored: bool = _climber.is_hand_anchored(&"right")
	var left_txt: String = "GRAB" if left_anchored else "free"
	var right_txt: String = "GRAB" if right_anchored else "free"
	var left_prefix: String = "P1" if coop_tracker.enabled else "L"
	var right_prefix: String = "P2" if coop_tracker.enabled else "R"
	var mode_tag: String = ""
	if _climber.has_method("is_in_water") and bool(_climber.call("is_in_water")):
		mode_tag = " · SWIM"
	elif _climber.has_method("has_active_wings") and bool(_climber.call("has_active_wings")):
		var pct: int = int(round(float(_climber.call("get_wing_stamina_ratio")) * 100.0))
		var glide_lbl: String = "GLIDE" if (_climber.has_method("is_gliding") and bool(_climber.call("is_gliding"))) else "WINGS"
		mode_tag = " · %s %d%%" % [glide_lbl, pct]
	elif _climber.has_method("is_in_low_g") and bool(_climber.call("is_in_low_g")):
		mode_tag = " · LOW-G"
	_hand_status_label.text = "%s: %s  |  %s: %s%s" % [left_prefix, left_txt, right_prefix, right_txt, mode_tag]

	if _dual_mouse_widget != null:
		var left_pressed: bool = bool(dmi.is_grab_pressed(&"left")) if dmi != null else false
		var right_pressed: bool = bool(dmi.is_grab_pressed(&"right")) if dmi != null else false
		_dual_mouse_widget.set_hand_state(&"left", left_pressed, left_anchored, _get_hand_tension(&"left"))
		_dual_mouse_widget.set_hand_state(&"right", right_pressed, right_anchored, _get_hand_tension(&"right"))
		var panic_now: bool = _is_climber_panic_falling()
		_dual_mouse_widget.set_panic(panic_now)
		_dual_mouse_widget.set_mode_info(_get_input_mode_tag(dmi), coop_tracker.enabled, left_prefix, right_prefix)


func _get_hand_tension(hand: StringName) -> float:
	if _climber != null and _climber.has_method("get_hand_tension"):
		return float(_climber.call("get_hand_tension", hand))
	return 0.0


func _is_climber_panic_falling() -> bool:
	if _climber != null and _climber.has_method("is_panic_falling"):
		return bool(_climber.call("is_panic_falling"))
	return _live_is_falling and _live_fall_drop_meters >= LIVE_FALL_COUNTER_THRESHOLD_M


func _get_input_mode_tag(dmi: Node) -> String:
	if coop_tracker.enabled:
		return "CO-OP"
	if dmi == null:
		return "1-MOUSE"
	if bool(dmi.is_bridge_mode_active()):
		return "2-MICE"
	var disp: String = str(dmi.get_mode_display_name()).to_lower()
	if disp.find("gamepad") != -1 or disp.find("controller") != -1:
		return "GAMEPAD"
	return "1-MOUSE"


func _play_event_sfx(stream: AudioStreamWAV, volume_db: float = 0.0, pitch_jitter: float = 0.05) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if _event_sfx == null or stream == null:
		return
	_event_sfx.stream = stream
	_event_sfx.volume_db = volume_db
	_event_sfx.pitch_scale = randf_range(1.0 - pitch_jitter, 1.0 + pitch_jitter) if pitch_jitter > 0.001 else 1.0
	_event_sfx.play()


func _setup_visual_polish() -> void:
	# Apply cohesive hand-inked comic theme across HUD & all menu overlays
	var comic_theme: Theme = ComicUITheme.build_theme()
	if _ui_layer != null:
		_ui_layer.layer = 10
		for child in _ui_layer.get_children():
			if child is Control:
				(child as Control).theme = comic_theme
	if _calibration_overlay is ColorRect:
		(_calibration_overlay as ColorRect).color = Color(0.07, 0.05, 0.04, 0.76)
	if _pause_menu is ColorRect:
		(_pause_menu as ColorRect).color = Color(0.07, 0.05, 0.04, 0.74)
	if _victory_overlay is ColorRect:
		(_victory_overlay as ColorRect).color = Color(0.07, 0.05, 0.04, 0.78)
	if _dpi_measure_overlay is ColorRect:
		(_dpi_measure_overlay as ColorRect).color = Color(0.07, 0.05, 0.04, 0.82)

	# Add atmospheric vignette, warm overhead light, paper grain & comic speedlines below HUD
	_atmosphere = AtmosphereOverlay.new()
	_atmosphere.name = "AtmosphereOverlay"
	add_child(_atmosphere)


func _update_atmosphere(delta: float) -> void:
	if _atmosphere == null:
		return
	_dyno_speedline_burst = maxf(0.0, _dyno_speedline_burst - delta * 2.4)
	var speedline_target: float = _dyno_speedline_burst
	var speedline_col := Color(1.0, 0.96, 0.82, 1.0)
	var tension_target: float = 0.0
	var biome_accent := Color(1.0, 0.94, 0.80, 1.0)

	if state == GameState.PLAYING:
		var anchored_any: bool = _climber.is_hand_anchored(&"left") or _climber.is_hand_anchored(&"right")
		if not anchored_any and _climber.velocity.y > 320.0:
			var fall_lines: float = clampf((_climber.velocity.y - 320.0) / 520.0, 0.0, 1.0)
			if fall_lines > speedline_target:
				speedline_target = fall_lines
				speedline_col = Color(1.0, 0.86, 0.72, 1.0)
		var max_tension: float = maxf(_get_hand_tension(&"left"), _get_hand_tension(&"right"))
		if max_tension > 0.55:
			tension_target = clampf((max_tension - 0.55) / 0.45, 0.0, 1.0)
		var sec: Dictionary = _world.get_section_for_y(_climber.global_position.y)
		if sec.has("accent_color") and sec["accent_color"] is Color:
			biome_accent = sec["accent_color"] as Color

	_atmosphere.update_atmosphere(delta, speedline_target, tension_target, biome_accent, speedline_col)


func _dmi() -> Node:
	if _dual_mouse == null:
		_dual_mouse = get_node_or_null("/root/DualMouseInput")
	return _dual_mouse


func _show_toast(msg: String, duration: float = 2.4) -> void:
	_toast_label.text = msg
	_toast_label.visible = true
	_toast_remaining = duration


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


static func _format_lost_time(seconds: float) -> String:
	var total_sec: int = maxi(0, int(round(seconds)))
	if total_sec >= 60:
		var mins: int = total_sec / 60
		var rem: int = total_sec % 60
		return "%dm %02ds LOST" % [mins, rem]
	return "%ds LOST" % total_sec
