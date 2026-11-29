extends Control

func _ready() -> void:
	UITheme.backdrop(self)
	AudioManager.play_music()

	var root := CenterContainer.new()
	root.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(root)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	root.add_child(vbox)

	var logo_row := HBoxContainer.new()
	logo_row.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_row.add_theme_constant_override("separation", 18)
	vbox.add_child(logo_row)
	var logo: Control = preload("res://scenes/ui/marble_logo.tscn").instantiate()
	logo.custom_minimum_size = Vector2(150, 150)
	logo_row.add_child(logo)
	var titles := VBoxContainer.new()
	titles.alignment = BoxContainer.ALIGNMENT_CENTER
	logo_row.add_child(titles)
	var title := UITheme.label(Localization.t("title"), 52, UITheme.GOLD)
	titles.add_child(title)
	var sub := UITheme.label(Localization.t("subtitle"), 17, UITheme.DIM)
	titles.add_child(sub)
	var tagline := UITheme.label("REAL TILT PHYSICS · 2 MAZES AT ONCE", 14, Color(0.5, 0.63, 0.58))
	titles.add_child(tagline)

	vbox.add_child(_spacer(18))

	var b_play := UITheme.button(Localization.t("play"), Vector2(360, 60))
	b_play.pressed.connect(_on_play)
	vbox.add_child(b_play)
	var b_single := UITheme.button(Localization.t("single"), Vector2(360, 56))
	b_single.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_level_select("single"))
	vbox.add_child(b_single)
	var b_dual := UITheme.button(Localization.t("dual"), Vector2(360, 56))
	b_dual.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_level_select("dual"))
	vbox.add_child(b_dual)
	var b_levels := UITheme.button(Localization.t("levels"), Vector2(360, 56))
	b_levels.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_level_select(""))
	vbox.add_child(b_levels)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	vbox.add_child(row)
	var b_settings := UITheme.small_button(Localization.t("settings"), Vector2(168, 48))
	b_settings.pressed.connect(func() -> void:
		AudioManager.ui_click()
		GameManager.goto_settings(get_tree().current_scene.scene_file_path))
	row.add_child(b_settings)
	var b_how := UITheme.small_button(Localization.t("how"), Vector2(168, 48))
	b_how.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_how_to())
	row.add_child(b_how)
	var b_exit := UITheme.small_button(Localization.t("exit"), Vector2(168, 48))
	b_exit.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.quit_game())
	row.add_child(b_exit)

	var scale_factor := UITheme.responsive_scale(get_viewport_rect().size)
	vbox.pivot_offset = vbox.get_combined_minimum_size() * 0.5
	vbox.scale = Vector2(scale_factor, scale_factor)

	var footer := UITheme.label("v1.0 · GODOT 4.7 · ANDROID", 13, Color(0.42, 0.38, 0.32))
	footer.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	footer.offset_bottom = -12
	footer.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(footer)

	for child in vbox.get_children():
		if child is Button:
			_animate_button(child as Button)

func _spacer(h: int) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(1, h)
	return c

func _animate_button(b: Button) -> void:
	var tween := create_tween().set_loops()
	tween.tween_interval(randf_range(0.1, 0.6))
	tween.tween_property(b, "modulate:a", 0.82, 1.6)
	tween.tween_property(b, "modulate:a", 1.0, 1.6)

func _on_play() -> void:
	AudioManager.ui_click()
	var mode := String(SaveManager.get_setting("last_mode", "single"))
	var level := clampi(int(SaveManager.get_setting("last_level", 0)), 0, LevelManager.level_count(mode) - 1)
	if not LevelManager.is_unlocked(mode, level):
		level = 0
	GameManager.start_level(mode, level)
