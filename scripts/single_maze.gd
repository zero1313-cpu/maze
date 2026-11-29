extends BaseGame
## Single labyrinth: one marble, one board, one target hole.

func build_world() -> void:
	var builder := MazeBuilder.new()
	builder.name = "MazeBuilder"
	world.add_child(builder)
	var info: Dictionary = builder.build(level.single_map, Vector3.ZERO, 0, _on_target, _on_hazard)
	_add_marble(0, info["spawn"])
	_frame_camera(float(info["width"]) + 2.0, float(info["depth"]) + 2.0, Vector3.ZERO)
	if hud != null:
		hud.set_mode("single", level.display_name)
		hud.set_gyro_status(GyroController.using_touch_fallback())
