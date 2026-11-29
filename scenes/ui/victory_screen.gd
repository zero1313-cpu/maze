extends Control
## End-of-level results overlay.

var _time: Label
var _stars: Label
var _best: Label
var _heading: Label
var _next: Button
var _has_next := false
var _panel: PanelContainer
var _ui_scale := 1.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	hide()
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.74)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	_panel = UITheme.panel(Color(0.055, 0.044, 0.032, 0.99))
	_panel.custom_minimum_size = Vector2(500, 490)
	center.add_child(_panel)
	_ui_scale = UITheme.responsive_scale(get_viewport_rect().size)
	_panel.pivot_offset = _panel.custom_minimum_size * 0.5
	_panel.scale = Vector2(_ui_scale, _ui_scale)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	_panel.add_child(vbox)

	_heading = UITheme.label(Localization.t("victory"), 38, UITheme.GOLD)
	_heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_heading)
	_stars = UITheme.label("☆☆☆", 46, Color(1.0, 0.82, 0.3))
	_stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(_stars)

	var stats := UITheme.panel(Color(0.02, 0.018, 0.016, 0.9))
	vbox.add_child(stats)
	var svbox := VBoxContainer.new()
	svbox.add_theme_constant_override("separation", 6)
	stats.add_child(svbox)
	_time = UITheme.label(Localization.t("time") + ": 00:00.00", 23)
	svbox.add_child(_time)
	_best = UITheme.label(Localization.t("best") + ": 00:00.00", 19, UITheme.DIM)
	svbox.add_child(_best)

	_next = UITheme.button(Localization.t("next"))
	_next.pressed.connect(_on_next_pressed)
	vbox.add_child(_next)
	var replay := UITheme.button(Localization.t("replay"))
	replay.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.restart_level())
	vbox.add_child(replay)
	var menu := UITheme.button(Localization.t("main_menu"))
	menu.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_main_menu())
	vbox.add_child(menu)

func show_results(level: LevelData, time_sec: float, stars: int) -> void:
	var minutes := int(time_sec) / 60
	var formatted := "%02d:%05.2f" % [minutes, time_sec - float(minutes * 60)]
	_time.text = Localization.t("time") + ": " + formatted
	_stars.text = "★".repeat(stars) + "☆".repeat(3 - stars)
	var best := float(SaveManager.get_progress(GameManager.mode, GameManager.level_index).get("best", time_sec))
	var bminutes := int(best) / 60
	_best.text = Localization.t("best") + ": %02d:%05.2f" % [bminutes, best - float(bminutes * 60)]
	_heading.text = Localization.t("victory") + " · " + level.display_name
	_has_next = GameManager.level_index + 1 < LevelManager.level_count(GameManager.mode)
	_next.disabled = false
	_next.text = Localization.t("next") if _has_next else Localization.t("levels")
	show()
	_panel.scale = Vector2(_ui_scale * 0.92, _ui_scale * 0.92)
	var tween := create_tween()
	tween.tween_property(_panel, "scale", Vector2(_ui_scale, _ui_scale), 0.28).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_BACK)
	AudioManager.play_sfx("success", -2.0)

func _on_next_pressed() -> void:
	AudioManager.ui_click()
	if _has_next:
		GameManager.next_level()
	else:
		GameManager.goto_level_select(GameManager.mode)

