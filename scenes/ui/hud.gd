extends CanvasLayer
## In-game overlay: timer, level info, progress, pause/restart/calibrate,
## sensor indicator and an optional on-screen D-pad for sensor-less devices.

signal pause_requested
signal restart_requested
signal calibrate_requested

var _time_label: Label
var _level_label: Label
var _mode_label: Label
var _progress_label: Label
var _sensitivity_label: Label
var _status_label: Label
var _tilt_bar: ProgressBar
var _toast: Label
var _flash: ColorRect
var _dpad: Control
var _dpad_bits := [false, false, false, false]  # up, right, down, left
var _toast_tween: Tween
var _last_time_text := "00:00.00"
var _last_tilt_value := 0.0
var _last_touch_vector := Vector2.ZERO

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	var root := Control.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(root)

	var top := UITheme.panel(Color(0.045, 0.036, 0.028, 0.88))
	top.set_anchors_preset(Control.PRESET_TOP_WIDE)
	top.offset_left = 16
	top.offset_right = -16
	top.offset_top = 14
	top.offset_bottom = 86
	root.add_child(top)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 18)
	top.add_child(row)

	_level_label = UITheme.label("", 19, UITheme.GOLD)
	row.add_child(_level_label)
	_mode_label = UITheme.label("", 16, UITheme.CREAM)
	row.add_child(_mode_label)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(spacer)
	_time_label = UITheme.label("00:00.00", 26, Color.WHITE)
	row.add_child(_time_label)
	_progress_label = UITheme.label("", 17, UITheme.GREEN)
	row.add_child(_progress_label)
	_sensitivity_label = UITheme.label("", 14, UITheme.DIM)
	row.add_child(_sensitivity_label)
	_status_label = UITheme.label("GYRO", 14, UITheme.GOLD)
	row.add_child(_status_label)

	var calib := UITheme.small_button(Localization.t("calibrate"), Vector2(150, 44))
	calib.pressed.connect(func() -> void: calibrate_requested.emit())
	row.add_child(calib)
	var restart := UITheme.small_button(Localization.t("restart"), Vector2(120, 44))
	restart.pressed.connect(func() -> void: restart_requested.emit())
	row.add_child(restart)
	var pause := UITheme.small_button("II", Vector2(54, 44))
	pause.pressed.connect(func() -> void: pause_requested.emit())
	row.add_child(pause)

	_tilt_bar = ProgressBar.new()
	_tilt_bar.min_value = -1.0
	_tilt_bar.max_value = 1.0
	_tilt_bar.value = 0.0
	_tilt_bar.custom_minimum_size = Vector2(150, 10)
	_tilt_bar.set_anchors_preset(Control.PRESET_TOP_WIDE)
	_tilt_bar.offset_left = 20
	_tilt_bar.offset_top = 88
	_tilt_bar.offset_right = 170
	_tilt_bar.offset_bottom = 98
	root.add_child(_tilt_bar)

	_dpad = _make_dpad()
	root.add_child(_dpad)
	_dpad.hide()

	_toast = UITheme.label("", 22, UITheme.GOLD)
	_toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_toast.set_anchors_preset(Control.PRESET_CENTER_TOP)
	_toast.offset_top = 110
	_toast.offset_bottom = 150
	_toast.offset_left = -260
	_toast.offset_right = 260
	root.add_child(_toast)

	_flash = ColorRect.new()
	_flash.color = Color(0.85, 0.12, 0.05, 0.0)
	_flash.set_anchors_preset(Control.PRESET_FULL_RECT)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(_flash)

	_refresh_labels()

func _make_dpad() -> Control:
	var holder := Control.new()
	holder.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	holder.offset_left = 22
	holder.offset_bottom = -22
	holder.custom_minimum_size = Vector2(190, 150)
	var up := _dpad_button("▲", Vector2(58, 46), Vector2(66, 4), 0)
	var left := _dpad_button("◀", Vector2(58, 46), Vector2(8, 52), 3)
	var down := _dpad_button("▼", Vector2(58, 46), Vector2(66, 100), 2)
	var right := _dpad_button("▶", Vector2(58, 46), Vector2(124, 52), 1)
	for b in [up, left, down, right]:
		holder.add_child(b)
	return holder

func _dpad_button(text: String, size: Vector2, pos: Vector2, index: int) -> Button:
	var b := UITheme.small_button(text, size)
	b.position = pos
	b.button_down.connect(_dpad_down.bind(index))
	b.button_up.connect(_dpad_up.bind(index))
	return b

func _dpad_down(index: int) -> void:
	_dpad_bits[index] = true

func _dpad_up(index: int) -> void:
	_dpad_bits[index] = false

func _process(_delta: float) -> void:
	var touch_mode := GyroController.using_touch_fallback()
	if _dpad.visible != touch_mode:
		_dpad.visible = touch_mode
	# No D-pad polling or input writes while paused or on sensor control.
	if not touch_mode or GameManager.state != GameManager.State.PLAYING:
		return
	var v := Vector2(
		float(int(_dpad_bits[1])) - float(int(_dpad_bits[3])),
		float(int(_dpad_bits[2])) - float(int(_dpad_bits[0])))
	if v != _last_touch_vector:
		_last_touch_vector = v
		GyroController.set_touch_vector(v)

func _refresh_labels() -> void:
	var preset := String(SaveManager.get_setting("sensitivity_preset", "medium")).capitalize()
	_sensitivity_label.text = preset
	var mode := String(SaveManager.get_setting("control_mode", "auto"))
	_status_label.text = Localization.t("touch") if GyroController.using_touch_fallback() else Localization.t("sensor") + " · " + preset
	if mode == "auto" and GyroController.has_motion_sensor():
		_status_label.text += " ✓"

func set_mode(mode: String, display_name: String) -> void:
	_mode_label.text = Localization.t("single") if mode == "single" else Localization.t("dual")
	_level_label.text = Localization.t("level") + " " + str(GameManager.level_index + 1) + " · " + display_name
	_refresh_labels()

func set_time(seconds: float) -> void:
	var minutes := int(seconds) / 60
	var text := "%02d:%05.2f" % [minutes, seconds - float(minutes * 60)]
	if text == _last_time_text:
		return
	_last_time_text = text
	_time_label.text = text

func set_progress(count: int, total: int) -> void:
	_progress_label.text = "" if total <= 1 else "● %d/%d" % [count, total]

func set_gyro_status(_touch: bool) -> void:
	_refresh_labels()

func set_tilt(tilt: Vector2) -> void:
	var value := clampf(tilt.x, -1.0, 1.0)
	if absf(value - _last_tilt_value) < 0.005:
		return
	_last_tilt_value = value
	_tilt_bar.value = value

func flash_penalty(_board_id: int) -> void:
	var tween := create_tween()
	tween.tween_property(_flash, "color:a", 0.34, 0.05)
	tween.tween_property(_flash, "color:a", 0.0, 0.36)

func show_toast(text: String) -> void:
	_toast.text = text
	_toast.modulate.a = 1.0
	if _toast_tween != null and _toast_tween.is_valid():
		_toast_tween.kill()
	_toast_tween = create_tween()
	_toast_tween.tween_interval(0.8)
	_toast_tween.tween_property(_toast, "modulate:a", 0.0, 0.5)
