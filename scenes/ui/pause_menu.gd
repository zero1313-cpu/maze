extends Control
## Pause overlay (works while the SceneTree is paused).

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	set_anchors_preset(Control.PRESET_FULL_RECT)
	var shade := ColorRect.new()
	shade.color = Color(0.0, 0.0, 0.0, 0.68)
	shade.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(shade)

	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UITheme.panel(Color(0.06, 0.048, 0.036, 0.98))
	panel.custom_minimum_size = Vector2(430, 430)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 14)
	panel.add_child(vbox)

	var title := UITheme.label(Localization.t("pause"), 42, UITheme.GOLD)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(title)

	var tip := UITheme.label("ESC · " + Localization.t("resume"), 15, UITheme.DIM)
	tip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vbox.add_child(tip)

	var b_resume := UITheme.button(Localization.t("resume"))
	b_resume.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.resume_game())
	vbox.add_child(b_resume)
	var b_restart := UITheme.button(Localization.t("restart"))
	b_restart.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.restart_level())
	vbox.add_child(b_restart)
	var b_settings := UITheme.button(Localization.t("settings"))
	b_settings.pressed.connect(func() -> void:
		AudioManager.ui_click()
		get_tree().paused = false
		GameManager.goto_settings(get_tree().current_scene.scene_file_path))
	vbox.add_child(b_settings)
	var b_menu := UITheme.button(Localization.t("main_menu"))
	b_menu.pressed.connect(func() -> void:
		AudioManager.ui_click()
		get_tree().paused = false
		GameManager.goto_main_menu())
	vbox.add_child(b_menu)
