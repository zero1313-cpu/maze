extends Node
## Headless integration tests. Run with:
##   godot --headless --path . res://tests/test_scene.tscn
##
## Simulates real sensor input through Input.set_gravity() and checks the
## physics, partition, hole detection and persistence.

var failures: Array[String] = []
var _passed_count := 0
var _saved_bytes: PackedByteArray = PackedByteArray()

func _ready() -> void:
	get_tree().create_timer(180.0).timeout.connect(func() -> void:
		push_error("QA TIMEOUT")
		get_tree().quit(2))
	call_deferred("_run_tests")

func _log(ok: bool, message: String) -> void:
	if ok:
		_passed_count += 1
		print("PASS  ", message)
	else:
		failures.append(message)
		print("FAIL  ", message)

func _wait(frames: int) -> void:
	for i in range(frames):
		await get_tree().physics_frame

func _finite(value: float) -> bool:
	return not is_nan(value) and not is_inf(value)

func _set_tilt(x: float, y: float) -> void:
	var g := Vector3(x * 9.81, y * 9.81, -9.81)
	Input.set_gravity(g)
	Input.set_accelerometer(g)

func _find(root: Node, name: String) -> Node:
	return root.find_child(name, true, false)

func _run_tests() -> void:
	await _wait(2)
	var save_path := "user://marble_maze_save.json"
	if FileAccess.file_exists(save_path):
		var f := FileAccess.open(save_path, FileAccess.READ)
		_saved_bytes = f.get_buffer(int(f.get_length()))
		f.close()

	_log(LevelManager.level_count("single") == 6, "six single levels loaded")
	_log(LevelManager.level_count("dual") == 6, "six dual levels loaded")
	_log(LevelManager.SINGLE_LEVEL_FILES.size() == 6 and LevelManager.DUAL_LEVEL_FILES.size() == 6,
		"all 12 level resources are explicitly preloaded for Android")

	var every_level_resolves := true
	for mode in ["single", "dual"]:
		for i in range(LevelManager.level_count(mode)):
			if LevelManager.get_level(mode, i) == null:
				every_level_resolves = false
	_log(every_level_resolves, "every single and dual level index resolves")

	# ---------- CONFIGURATION / ANDROID SENSOR PATH ----------
	var project_cfg := ConfigFile.new()
	var project_loaded := project_cfg.load("res://project.godot") == OK
	_log(project_loaded and int(project_cfg.get_value("", "config_version", 0)) == 5,
		"project config uses the Godot 4 format")
	var orientation := String(ProjectSettings.get_setting("display/window/handheld/orientation", ""))
	_log(orientation == "landscape", "Android manifest orientation is landscape")
	_log(String(ProjectSettings.get_setting("display/window/stretch/mode", "")) == "canvas_items",
		"UI stretch mode handles different phone aspect ratios")
	_log(is_equal_approx(UITheme.responsive_scale(Vector2(1280, 720)), 1.0),
		"720p landscape UI stays at native scale")
	_log(is_equal_approx(UITheme.responsive_scale(Vector2(800, 480)), 0.68),
		"short landscape UI scales down to fit")
	_log(bool(ProjectSettings.get_setting("input_devices/sensors/enable_accelerometer", false))
		and bool(ProjectSettings.get_setting("input_devices/sensors/enable_gravity", false))
		and bool(ProjectSettings.get_setting("input_devices/sensors/enable_gyroscope", false)),
		"Android accelerometer, gravity and gyroscope sensors are enabled")
	_log(is_equal_approx(BaseGame.safe_viewport_aspect(Vector2.ZERO), 1.0)
		and is_equal_approx(BaseGame.safe_viewport_aspect(Vector2(1280, 720)), 1280.0 / 720.0),
		"camera framing survives a zero-sized mobile viewport")

	var export_cfg := ConfigFile.new()
	var cfg_loaded := export_cfg.load("res://export_presets.cfg") == OK
	_log(cfg_loaded and export_cfg.has_section("preset.1")
		and String(export_cfg.get_value("preset.1", "name", "")) == "Android Release"
		and bool(export_cfg.get_value("preset.1.options", "package/signed", false)),
		"signed Android release preset is configured")
	_log(int(export_cfg.get_value("preset.0", "script_export_mode", 2)) == 0
		and int(export_cfg.get_value("preset.1", "script_export_mode", 2)) == 0,
		"Android presets export text GDScript for runtime compatibility")
	_log(int(project_cfg.get_value("rendering", "anti_aliasing/quality/msaa_3d", 1)) == 0,
		"project does not request MSAA during Android startup")

	var roll_cfg := ConfigFile.new()
	var music_cfg := ConfigFile.new()
	_log(roll_cfg.load("res://assets/sounds/roll.wav.import") == OK
		and music_cfg.load("res://assets/music/ambient_loop.wav.import") == OK
		and int(roll_cfg.get_value("params", "edit/loop_mode", 0)) == 1
		and int(music_cfg.get_value("params", "edit/loop_mode", 0)) == 1,
		"rolling and music samples loop without playback restarts")
	var texture_cfg := ConfigFile.new()
	_log(texture_cfg.load("res://assets/textures/wood_cherry.png.import") == OK
		and int(texture_cfg.get_value("params", "compress/mode", 1)) == 0
		and int(texture_cfg.get_value("params", "detect_3d/compress_to", 1)) == 0
		and bool(texture_cfg.get_value("params", "mipmaps/generate", false)),
		"3D textures use lossless GPU-compatible mipmaps")

	var saved_settings: Dictionary = (SaveManager.data.get("settings", {}) as Dictionary).duplicate()
	var saved_calibration := SaveManager.get_calibration()
	SaveManager.set_setting("control_mode", "auto")
	SaveManager.set_setting("sensitivity_preset", "medium")
	SaveManager.set_setting("dead_zone", 0.0)
	SaveManager.set_setting("smoothing", 0.02)
	SaveManager.set_setting("invert_x", false)
	SaveManager.set_setting("invert_z", false)
	_log(is_equal_approx(GyroController.sensitivity_value(), 1.0)
		and is_equal_approx(GyroController.dead_zone_value(), 0.0),
		"cached tilt settings refresh when save data changes")
	GyroController.reset_orientation()
	GyroController._sensor_seen = false
	Input.set_gravity(Vector3.ZERO)
	Input.set_accelerometer(Vector3(GyroController.G, 0, 0))
	Input.set_gyroscope(Vector3.ZERO)
	await _wait(8)
	_log(GyroController.has_motion_sensor(), "raw accelerometer fallback is detected")
	_log(GyroController.get_tilt().x > 0.5, "accelerometer drives board tilt")

	Input.set_gravity(Vector3(GyroController.G, 0, 0))
	Input.set_accelerometer(Vector3.ZERO)
	await _wait(8)
	_log(GyroController.get_tilt().x > 0.5, "sensor-fused gravity drives board tilt")

	Input.set_gravity(Vector3(GyroController.G * 0.2, 0, -GyroController.G))
	await _wait(8)
	var tilt_before_gyro := GyroController.get_tilt().x
	Input.set_gyroscope(Vector3(0, 2.0, 0))
	await _wait(6)
	_log(GyroController.get_tilt().x > tilt_before_gyro + 0.01,
		"gyroscope rate adds predictive tilt lead")
	Input.set_gyroscope(Vector3.ZERO)

	GyroController.reset_orientation()
	SaveManager.set_setting("dead_zone", 0.08)
	Input.set_gravity(Vector3(GyroController.G * 0.03, 0, -GyroController.G))
	await _wait(8)
	_log(is_zero_approx(GyroController.get_tilt().x),
		"dead zone rejects sub-threshold sensor noise (tilt %.3f)" % GyroController.get_tilt().x)

	Input.set_gravity(Vector3(GyroController.G * 0.5, 0, -GyroController.G))
	await _wait(8)
	GyroController.calibrate()
	await _wait(2)
	_log(absf(GyroController.get_tilt().x) < 0.05,
		"calibration stores the current phone pose as neutral")

	GyroController.reset_orientation()
	Input.set_gravity(Vector3(GyroController.G * 0.5, 0, -GyroController.G))
	await _wait(8)
	SaveManager.set_setting("invert_x", true)
	await _wait(2)
	_log(GyroController.get_tilt().x < -0.1, "invert X flips the sensor axis")
	SaveManager.set_setting("invert_x", false)

	SaveManager.set_setting("control_mode", "touch")
	GyroController.refresh_settings()
	GyroController.set_touch_vector(Vector2(0.6, 0.0))
	_log(GyroController.using_touch_fallback()
		and GyroController.get_tilt().x > 0.5,
		"touch D-pad fallback drives board tilt without a sensor")
	GyroController.set_touch_vector(Vector2.ZERO)
	SaveManager.set_setting("control_mode", "auto")
	GyroController.refresh_settings()

	Input.set_gravity(Vector3(0, 0, -GyroController.G))
	Input.set_accelerometer(Vector3.ZERO)
	Input.set_gyroscope(Vector3.ZERO)
	GyroController._sensor_seen = false
	GyroController.neutral = saved_calibration
	SaveManager.data["settings"] = saved_settings
	SaveManager.data_changed.emit()

	# ---------- ANDROID BACK NAVIGATION ----------
	GameManager.set_state(GameManager.State.PLAYING)
	GameManager.handle_back()
	_log(GameManager.state == GameManager.State.PAUSED,
		"hardware Back pauses active play")
	GameManager.handle_back()
	_log(GameManager.state == GameManager.State.PLAYING,
		"hardware Back resumes from pause")
	GameManager.elapsed = 91.5
	GameManager.secured_count = 2
	GameManager.prepare_level("single", 0)
	_log(is_zero_approx(GameManager.elapsed) and GameManager.secured_count == 0
		and GameManager.marbles_total == 1,
		"level preparation resets timer and secured state")
	GameManager.set_state(GameManager.State.MENU)
	GameManager.settings_return_path = GameManager.MAIN_MENU

	# ---------- SINGLE MAZE ----------
	GameManager.mode = "single"
	GameManager.level_index = 0
	GameManager.set_state(GameManager.State.PLAYING)
	var single: Node = load("res://scenes/single_maze/single_maze.tscn").instantiate()
	add_child(single)
	await _wait(10)
	var marble: RigidBody3D = _find(single, "Marble_0") as RigidBody3D
	_log(marble != null, "single maze spawns one marble")
	_log(marble != null and marble.contact_monitor and marble.max_contacts_reported >= 4,
		"marble contact monitoring is enabled for impact audio")
	var single_world := single.find_child("World", true, false)
	_log(single_world != null and single_world.find_child("MazeBuilder", true, false) != null,
		"single maze geometry is parented under World")
	var single_camera := single.find_child("GameCamera", true, false) as Camera3D
	_log(single_camera != null and single_camera.current
		and _finite(single_camera.position.x) and _finite(single_camera.position.y)
		and _finite(single_camera.position.z) and _finite(single_camera.far),
		"single maze camera is active with a finite transform")
	if marble != null:
		var start_x := marble.global_position.x
		var marble_spawn := marble.global_position
		# Roll down the open corridor first: the cell to the right of the spawn
		# is a wall, so measuring spin there would only measure wall contact.
		_set_tilt(0.0, 1.0)
		await _wait(40)
		_log(marble.linear_velocity.length() > 0.3 and marble.angular_velocity.length() > 0.5,
			"marble rolls with real angular velocity (lin %.2f, ang %.2f)" % [marble.linear_velocity.length(), marble.angular_velocity.length()])
		_log(absf(marble.global_position.x) <= 13.6 and absf(marble.global_position.z) <= 11.6,
			"marble stays inside the single board boundary (%.2f, %.2f)" % [marble.global_position.x, marble.global_position.z])
		# Restore the original start pose so the legacy gameplay checks are
		# unchanged by the extra rolling measurement.
		marble.global_position = marble_spawn
		marble.linear_velocity = Vector3.ZERO
		marble.angular_velocity = Vector3.ZERO
		await _wait(4)
		_set_tilt(1.0, 0.0)
		await _wait(50)
		_log(marble.global_position.x > start_x + 0.15,
			"right tilt rolls single marble right (%.2f -> %.2f)" % [start_x, marble.global_position.x])
		_set_tilt(-1.0, 0.0)
		await _wait(70)
		_log(marble.global_position.x < start_x + 0.4, "left tilt reverses single marble")
		_set_tilt(0.0, 0.0)
		await _wait(30)
		_log(marble.global_position.y > -0.6, "marble stays above the board (no floor tunnelling)")
		var target: Area3D = _find(single, "TargetArea") as Area3D
		_log(target != null, "single maze has a physical target hole")
		var hazard: Area3D = _find(single, "HazardArea") as Area3D
		_log(hazard != null, "single maze has physical penalty holes")
		if hazard != null:
			marble.global_position = hazard.global_position + Vector3(0, 0.05, 0)
			await _wait(50)
			_log(not marble.secured and marble.global_position.distance_to(marble_spawn) < 1.2,
				"penalty hole respawns the marble at its start")
			_log(GameManager.state == GameManager.State.PLAYING,
				"penalty hole does not end the level")
		if target != null:
			GameManager.secured_count = 0
			GameManager.marbles_total = 1
			marble.global_position = target.global_position + Vector3(0, 0.05, 0)
			await _wait(20)
			_log(GameManager.state == GameManager.State.VICTORY,
				"entering target hole triggers victory")
	single.free()
	await _wait(2)

	# ---------- MOVING OBSTACLE (level 2) ----------
	GameManager.mode = "single"
	GameManager.level_index = 2
	GameManager.set_state(GameManager.State.PLAYING)
	var obstacle_scene: Node = load("res://scenes/single_maze/single_maze.tscn").instantiate()
	add_child(obstacle_scene)
	await _wait(6)
	var movers := obstacle_scene.find_children("*MovingObstacle*", "AnimatableBody3D", true, false)
	_log(movers.size() >= 1, "harder levels contain sliding wooden blocks")
	if movers.size() >= 1:
		var block := movers[0] as AnimatableBody3D
		var bx := block.global_position.x
		var bz := block.global_position.z
		await _wait(35)
		_log(absf(block.global_position.x - bx) > 0.1 or absf(block.global_position.z - bz) > 0.1,
			"sliding blocks actually move during play")
	obstacle_scene.free()
	await _wait(2)

	# ---------- DUAL MAZE ----------
	GameManager.mode = "dual"
	GameManager.level_index = 0
	GameManager.set_state(GameManager.State.PLAYING)
	var dual: Node = load("res://scenes/dual_maze/dual_maze.tscn").instantiate()
	add_child(dual)
	await _wait(10)
	var marble_a: RigidBody3D = _find(dual, "Marble_0") as RigidBody3D
	var marble_b: RigidBody3D = _find(dual, "Marble_1") as RigidBody3D
	_log(marble_a != null and marble_b != null, "dual maze spawns two marbles")
	_log(_find(dual, "CenterPartition") != null, "solid center partition exists")
	var dual_world := dual.find_child("World", true, false)
	_log(dual_world != null
		and dual_world.find_child("MazeBuilder_A", true, false) != null
		and dual_world.find_child("MazeBuilder_B", true, false) != null,
		"both dual boards are parented under World")
	var dual_camera := dual.find_child("GameCamera", true, false) as Camera3D
	_log(dual_camera != null and dual_camera.current, "dual maze camera is active")
	if marble_a != null and marble_b != null:
		var xa0 := marble_a.global_position.x
		var xb0 := marble_b.global_position.x
		_log(xa0 < 0.0 and xb0 > 0.0, "marbles start on opposite boards")
		_set_tilt(1.0, 0.0)
		await _wait(45)
		var xa1 := marble_a.global_position.x
		var xb1 := marble_b.global_position.x
		_log(xa1 > xa0 + 0.05, "right tilt rolls marble A right")
		_log(xb1 > xb0 + 0.05, "right tilt rolls marble B right simultaneously")
		_set_tilt(-2.0, 0.0)
		await _wait(150)
		_log(marble_a.global_position.x < -0.4, "marble A cannot cross the partition")
		_set_tilt(2.0, 0.0)
		await _wait(180)
		_log(marble_b.global_position.x > 0.4, "marble B cannot cross the partition")
		_log(marble_a.global_position.x < 0.0 and marble_b.global_position.x > 0.0,
			"both marbles remain in their own maze")
		_set_tilt(0.0, 0.0)
		await _wait(20)
		GameManager.secured_count = 0
		GameManager.marbles_total = 2
		var target_a: Area3D = null
		var target_b: Area3D = null
		for area in dual.find_children("*TargetArea*", "Area3D", true, false):
			if (area as Area3D).global_position.x < 0.0 and target_a == null:
				target_a = area as Area3D
			elif (area as Area3D).global_position.x > 0.0 and target_b == null:
				target_b = area as Area3D
		_log(target_a != null and target_b != null, "each board has its own target hole")
		if target_a != null:
			marble_a.global_position = target_a.global_position + Vector3(0, 0.05, 0)
			await _wait(20)
			_log(marble_a.secured, "marble A secures in its own target")
			_log(GameManager.state == GameManager.State.PLAYING,
				"game continues after only one dual marble finishes")
			var locked_x := marble_a.global_position.x
			_set_tilt(1.0, 0.0)
			await _wait(40)
			_log(absf(marble_a.global_position.x - locked_x) < 0.05,
				"secured marble A does not move again")
			_set_tilt(0.0, 0.0)
		if target_b != null:
			marble_b.global_position = target_b.global_position + Vector3(0, 0.05, 0)
			await _wait(20)
			_log(GameManager.state == GameManager.State.VICTORY,
				"both dual targets trigger victory")
	dual.free()
	await _wait(2)

	# ---------- SAVE / LOAD ----------
	SaveManager.record_completion("single", 0, 30.0, 3)
	_log(LevelManager.is_unlocked("single", 1), "winning unlocks the next level")
	_log(not LevelManager.is_unlocked("single", 5) or SaveManager.get_progress("single", 4).get("completed", false),
		"later levels stay locked until earned")
	SaveManager.record_completion("single", 3, 42.5, 2)
	SaveManager.save_game()
	SaveManager.data = {}
	SaveManager.load_game()
	var progress: Dictionary = SaveManager.get_progress("single", 3)
	_log(bool(progress.get("completed", false)), "completion persists across reload")
	_log(absf(float(progress.get("best", 0.0)) - 42.5) < 0.01, "best time persists across reload")
	_log(int(progress.get("stars", 0)) == 2, "star rating persists across reload")

	if _saved_bytes.is_empty():
		DirAccess.open("user://").remove("marble_maze_save.json")
	else:
		var f := FileAccess.open(save_path, FileAccess.WRITE)
		if f != null:
			f.store_buffer(_saved_bytes)
			f.close()

	print("\n==== %d / %d checks passed ====" % [_passed_count, _passed_count + failures.size()])
	for failure in failures:
		print("  - ", failure)
	AudioManager.finalize_audio()
	# Give the audio server several mixes to release stopped playback objects.
	for i in range(12):
		await get_tree().process_frame
	get_tree().quit(1 if not failures.is_empty() else 0)
