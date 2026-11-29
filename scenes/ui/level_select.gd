extends Control

var _mode: String = "single"
var _grid: GridContainer
var _mode_label: Label

func _ready() -> void:
	UITheme.backdrop(self)
	_mode = GameManager.mode if GameManager.mode == &"dual" else "single"
	var root := VBoxContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	root.offset_left = 60
	root.offset_right = -60
	root.offset_top = 28
	root.offset_bottom = -24
	root.add_theme_constant_override("separation", 14)
	add_child(root)

	var header := HBoxContainer.new()
	root.add_child(header)
	var title := UITheme.label(Localization.t("levels"), 36, UITheme.GOLD)
	header.add_child(title)
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(spacer)
	_mode_label = UITheme.label("", 20, UITheme.CREAM)
	header.add_child(_mode_label)
	var b_single := UITheme.small_button(Localization.t("single"), Vector2(150, 44))
	b_single.pressed.connect(func() -> void: AudioManager.ui_click(); _switch_mode("single"))
	header.add_child(b_single)
	var b_dual := UITheme.small_button(Localization.t("dual"), Vector2(150, 44))
	b_dual.pressed.connect(func() -> void: AudioManager.ui_click(); _switch_mode("dual"))
	header.add_child(b_dual)

	_grid = GridContainer.new()
	_grid.columns = 3
	_grid.add_theme_constant_override("h_separation", 18)
	_grid.add_theme_constant_override("v_separation", 18)
	_grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_grid)

	var b_back := UITheme.small_button(Localization.t("back"), Vector2(160, 48))
	b_back.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_main_menu())
	root.add_child(b_back)
	_build_grid()

func _switch_mode(mode: String) -> void:
	_mode = mode
	GameManager.mode = mode
	SaveManager.set_setting("last_mode", mode)
	_build_grid()

func _build_grid() -> void:
	for child in _grid.get_children():
		child.queue_free()
	_mode_label.text = Localization.t("single") if _mode == "single" else Localization.t("dual")
	for i in range(LevelManager.level_count(_mode)):
		var level := LevelManager.get_level(_mode, i)
		var unlocked := LevelManager.is_unlocked(_mode, i)
		var progress := SaveManager.get_progress(_mode, i)
		var text := "%02d  %s\n" % [i + 1, Localization.difficulty_name(level.difficulty)]
		if unlocked:
			var stars := int(progress.get("stars", 0))
			text += "★".repeat(stars) + "☆".repeat(3 - stars)
			var best := float(progress.get("best", 0.0))
			if best > 0.0:
				text += "   " + _format_time(best)
		else:
			text += Localization.t("locked")
		var card := UITheme.button(text, Vector2(250, 116))
		card.disabled = not unlocked
		card.add_theme_font_size_override("font_size", 17)
		var index := i
		card.pressed.connect(func() -> void:
			AudioManager.ui_click()
			GameManager.start_level(_mode, index))
		_grid.add_child(card)

func _format_time(seconds: float) -> String:
	var minutes := int(seconds) / 60
	return "%02d:%05.2f" % [minutes, seconds - float(minutes * 60)]
