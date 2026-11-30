extends Control

var _custom_slider: HSlider
var _reset_button: Button
var _main_container: VBoxContainer
var _reset_armed := false

func _ready() -> void:
	UITheme.backdrop(self)
	var scroll := ScrollContainer.new()
	scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
	scroll.offset_left = 90
	scroll.offset_right = -90
	scroll.offset_top = 22
	scroll.offset_bottom = -20
	add_child(scroll)
	_main_container = VBoxContainer.new()
	_main_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_main_container.add_theme_constant_override("separation", 10)
	scroll.add_child(_main_container)

	var header := HBoxContainer.new()
	_main_container.add_child(header)
	header.add_child(UITheme.label(Localization.t("settings"), 36, UITheme.GOLD))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	var back := UITheme.small_button(Localization.t("back"), Vector2(150, 46))
	back.pressed.connect(_on_back)
	header.add_child(back)

	var controls := _section("TILT CONTROLS")
	_option_row(controls, "Control mode", ["Auto (sensor + touch)", "Gyroscope only", "Touch D-pad"],
		["auto", "gyro", "touch"], String(SaveManager.get_setting("control_mode", "auto")),
		func(value: String) -> void: SaveManager.set_setting("control_mode", value))
	_option_row(controls, "Sensitivity", ["Low", "Medium", "High", "Custom"],
		["low", "medium", "high", "custom"], String(SaveManager.get_setting("sensitivity_preset", "medium")),
		func(value: String) -> void:
			SaveManager.set_setting("sensitivity_preset", value)
			_custom_slider.editable = value != "custom")
	_custom_slider = _slider_row(controls, "Custom sensitivity", 0.2, 3.0, 0.05,
		float(SaveManager.get_setting("sensitivity_custom", 1.0)),
		func(value: float) -> void: SaveManager.set_setting("sensitivity_custom", value))
	_custom_slider.editable = String(SaveManager.get_setting("sensitivity_preset", "medium")) == "custom"
	_slider_row(controls, "Dead zone", 0.0, 0.35, 0.01,
		float(SaveManager.get_setting("dead_zone", 0.08)),
		func(value: float) -> void: SaveManager.set_setting("dead_zone", value))
	_slider_row(controls, "Sensor smoothing", 0.02, 0.6, 0.01,
		float(SaveManager.get_setting("smoothing", SaveManager.SMOOTHING)),
		func(value: float) -> void: SaveManager.set_setting("smoothing", value))
	_check_row(controls, "Invert tilt left/right", bool(SaveManager.get_setting("invert_x", false)),
		func(value: bool) -> void: SaveManager.set_setting("invert_x", value))
	_check_row(controls, "Invert tilt forward/back", bool(SaveManager.get_setting("invert_z", false)),
		func(value: bool) -> void: SaveManager.set_setting("invert_z", value))
	var calib_row := HBoxContainer.new()
	controls.add_child(calib_row)
	var calib := UITheme.small_button(Localization.t("calibrate"), Vector2(190, 44))
	calib.pressed.connect(func() -> void: AudioManager.ui_click(); GyroController.calibrate())
	calib_row.add_child(calib)
	var reset_orientation := UITheme.small_button("RESET ORIENTATION", Vector2(220, 44))
	reset_orientation.pressed.connect(func() -> void: AudioManager.ui_click(); GyroController.reset_orientation())
	calib_row.add_child(reset_orientation)

	var audio := _section("AUDIO & VIDEO")
	_slider_row(audio, "Sound volume", 0.0, 1.0, 0.01,
		float(SaveManager.get_setting("sound_volume", 0.8)),
		func(value: float) -> void: SaveManager.set_setting_live("sound_volume", value))
	_slider_row(audio, "Music volume", 0.0, 1.0, 0.01,
		float(SaveManager.get_setting("music_volume", 0.5)),
		func(value: float) -> void: SaveManager.set_setting_live("music_volume", value))
	_check_row(audio, "Music enabled", bool(SaveManager.get_setting("music_enabled", true)),
		func(value: bool) -> void: SaveManager.set_setting("music_enabled", value))
	_option_row(audio, "Graphics quality", ["Low", "Medium", "High"], ["low", "medium", "high"],
		String(SaveManager.get_setting("graphics_quality", "high")),
		func(value: String) -> void: SaveManager.set_setting("graphics_quality", value))
	_check_row(audio, "Vibration", bool(SaveManager.get_setting("vibration", true)),
		func(value: bool) -> void: SaveManager.set_setting("vibration", value))
	_option_row(audio, "Language", ["English", "Español", "Français", "Deutsch"],
		["en", "es", "fr", "de"], String(SaveManager.get_setting("language", "en")),
		func(value: String) -> void:
			Localization.set_language(value)
			get_tree().reload_current_scene())

	var data_group := _section("PROGRESS")
	_reset_button = UITheme.small_button("RESET PROGRESS", Vector2(220, 44))
	_reset_button.pressed.connect(_on_reset_progress)
	data_group.add_child(_reset_button)

func _section(title: String) -> VBoxContainer:
	var panel := UITheme.panel(Color(0.045, 0.036, 0.028, 0.92))
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 8)
	panel.add_child(vbox)
	var label := UITheme.label(title, 19, UITheme.GOLD)
	vbox.add_child(label)
	_main_container.add_child(panel)
	return vbox

func _slider_row(parent: VBoxContainer, text: String, min_v: float, max_v: float,
		step: float, value: float, callback: Callable) -> HSlider:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := UITheme.label(text, 17)
	label.custom_minimum_size = Vector2(230, 0)
	row.add_child(label)
	var slider := HSlider.new()
	slider.min_value = min_v
	slider.max_value = max_v
	slider.step = step
	slider.value = value
	slider.custom_minimum_size = Vector2(320, 30)
	slider.value_changed.connect(callback)
	row.add_child(slider)
	var readout := UITheme.label("%.2f" % value, 15, UITheme.DIM)
	readout.custom_minimum_size = Vector2(60, 0)
	slider.value_changed.connect(func(v: float) -> void: readout.text = "%.2f" % v)
	row.add_child(readout)
	return slider

func _option_row(parent: VBoxContainer, text: String, labels: Array[String],
		values: Array[String], current: String, callback: Callable) -> void:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	parent.add_child(row)
	var label := UITheme.label(text, 17)
	label.custom_minimum_size = Vector2(230, 0)
	row.add_child(label)
	var option := OptionButton.new()
	option.custom_minimum_size = Vector2(320, 36)
	for i in range(labels.size()):
		option.add_item(labels[i], i)
		option.set_item_metadata(i, values[i])
		if values[i] == current:
			option.selected = i
	option.item_selected.connect(func(index: int) -> void: callback.call(String(option.get_item_metadata(index))))
	row.add_child(option)

func _check_row(parent: VBoxContainer, text: String, value: bool, callback: Callable) -> void:
	var check := CheckButton.new()
	check.text = text
	check.button_pressed = value
	check.toggled.connect(callback)
	parent.add_child(check)

func _on_reset_progress() -> void:
	if not _reset_armed:
		_reset_armed = true
		_reset_button.text = "CONFIRM RESET?"
		return
	SaveManager.reset_progress()
	_reset_armed = false
	_reset_button.text = "RESET PROGRESS ✓"

func _notification(what: int) -> void:
	if what == NOTIFICATION_EXIT_TREE:
		# Flush any live slider changes before leaving the screen.
		SaveManager.save_game()

func _on_back() -> void:
	AudioManager.ui_click()
	SaveManager.save_game()
	GameManager.return_from_settings()
