extends Control

func _ready() -> void:
	UITheme.backdrop(self)
	var center := CenterContainer.new()
	center.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(center)
	var panel := UITheme.panel(Color(0.05, 0.04, 0.03, 0.96))
	panel.custom_minimum_size = Vector2(860, 520)
	center.add_child(panel)
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 12)
	panel.add_child(vbox)
	vbox.add_child(UITheme.label(Localization.t("how"), 36, UITheme.GOLD))
	var text := RichTextLabel.new()
	text.bbcode_enabled = true
	text.custom_minimum_size = Vector2(780, 360)
	text.add_theme_font_size_override("normal_font_size", 19)
	text.text = "[color=#e8dcc4]" + Localization.t("instructions") + "[/color]\n\n" \
		+ "[color=#d1a45c]CONTROLS[/color]\n" \
		+ "• Hold the phone in landscape. Tilt left/right or forward/back — both marbles follow the real sensor tilt.\n" \
		+ "• Calibrate while holding the phone in your neutral grip (HUD button or Settings).\n" \
		+ "• No sensors? The on-screen D-pad or arrow keys take over automatically.\n\n" \
		+ "[color=#d1a45c]HOLES[/color]\n" \
		+ "• The glowing green centre hole is the goal. Dark red holes cost you a fall and respawn.\n" \
		+ "• In DUAL MAZE, a secured marble stays locked in place while you finish the other one.\n\n" \
		+ "[color=#d1a45c]TIPS[/color]\n" \
		+ "• Small tilts give fine control. Use low sensitivity for tight corridors.\n" \
		+ "• ESC pauses, R restarts the current level."
	vbox.add_child(text)
	var back := UITheme.small_button(Localization.t("back"), Vector2(170, 46))
	back.pressed.connect(func() -> void: AudioManager.ui_click(); GameManager.goto_main_menu())
	vbox.add_child(back)
