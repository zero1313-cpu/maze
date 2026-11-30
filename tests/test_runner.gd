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

func _map_cells(map: PackedStringArray) -> Array[String]:
	var cells: Array[String] = []
	for line in map:
		cells.append(String(line))
	return cells

func _is_open(ch: String) -> bool:
	return ch == "." or ch == "S" or ch == "M" or ch == "T"

func _analyze_map(map: PackedStringArray) -> Dictionary:
	var cells := _map_cells(map)
	if cells.is_empty():
		return {"valid": false, "route_len": 0, "junctions": 0, "dead_ends": 0,
			"holes": 0, "movers": 0, "turns": 0, "signature": ""}
	var rows := cells.size()
	var cols := cells[0].length()
	var start := Vector2i(1, 1)
	var goal := Vector2i(cols - 2, rows - 2)
	var steps: Array[Vector2i] = [
		Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]
	var queue: Array[Vector2i] = [start]
	var previous := {start: Vector2i(-1, -1)}
	var route: Array[Vector2i] = []
	while not queue.is_empty():
		var cur: Vector2i = queue.pop_front()
		if cur == goal:
			var walk := cur
			while walk != Vector2i(-1, -1):
				route.append(walk)
				walk = previous[walk]
			break
		for step in steps:
			var next: Vector2i = cur + step
			if next.x < 0 or next.x >= cols or next.y < 0 or next.y >= rows:
				continue
			if previous.has(next) or not _is_open(cells[next.y][next.x]):
				continue
			previous[next] = cur
			queue.append(next)
	route.reverse()

	var junctions := 0
	var dead_ends := 0
	var holes := 0
	var movers := 0
	for y in range(rows):
		for x in range(cols):
			var ch := cells[y][x]
			if ch == "O":
				holes += 1
			elif ch == "M":
				movers += 1
			elif not _is_open(ch):
				continue
			var degree := 0
			for step in steps:
				var nx := x + step.x
				var ny := y + step.y
				if nx >= 0 and nx < cols and ny >= 0 and ny < rows and _is_open(cells[ny][nx]):
					degree += 1
			if degree >= 3:
				junctions += 1
			elif degree == 1:
				dead_ends += 1
	var turns := 0
	for i in range(2, route.size()):
		var a := route[i - 1] - route[i - 2]
		var b := route[i] - route[i - 1]
		if a != b:
			turns += 1
	return {
		"valid": not route.is_empty(),
		"route_len": route.size(),
		"junctions": junctions,
		"dead_ends": dead_ends,
		"holes": holes,
		"movers": movers,
		"turns": turns,
		"signature": "|".join(cells),
	}

func _set_tilt(x: float, y: float) -> void:
	var g := Vector3(x * 9.81, y * 9.81, -9.81)
	Input.set_gravity(g)
	Input.set_accelerometer(g)

# Reproduce Godot 4.7's Android sensor path: rotate raw sensor values into the
# locked landscape display, then negate gravity/acceleration but not gyroscope.
func _rotate_android(raw: Vector3, rotation: int) -> Vector3:
	match rotation:
		90:
			return Vector3(-raw.y, raw.x, raw.z)
		180:
			return Vector3(-raw.x, -raw.y, raw.z)
		270:
			return Vector3(raw.y, -raw.x, raw.z)
		_:
			return raw

func _android_gravity(raw: Vector3, rotation: int) -> Vector3:
	return -_rotate_android(raw, rotation)

func _android_gyro(raw: Vector3, rotation: int) -> Vector3:
	return _rotate_android(raw, rotation)

# Device rotation axis for a physical tilt direction in each landscape pose.
# The phone's +X/+Y sensor axes are rotated by 90/270 degrees relative to the
# display, so left/right and forward/back use different device axes.
func _android_axis(rotation: int, direction: String) -> Vector3:
	var right := Vector3.RIGHT if rotation == 90 else -Vector3.RIGHT
	var top := Vector3.UP if rotation == 90 else -Vector3.UP
	match direction:
		"right": return right
		"left": return -right
		"top": return top
		"bottom": return -top
	return Vector3.RIGHT

func _raw_tilt_gravity(axis: Vector3, angle: float) -> Vector3:
	# Sensor values are expressed in the rotating device frame, hence the
	# inverse active rotation.
	return Vector3(0.0, 0.0, GyroController.G).rotated(axis.normalized(), -angle)

func _set_android_motion(rotation: int, axis: Vector3, angle: float, rate: float,
		accelerometer_only: bool = false) -> void:
	var gravity := _android_gravity(_raw_tilt_gravity(axis, angle), rotation)
	if accelerometer_only:
		Input.set_gravity(Vector3.ZERO)
		Input.set_accelerometer(gravity)
	else:
		Input.set_gravity(gravity)
		Input.set_accelerometer(gravity)
	Input.set_gyroscope(_android_gyro(axis.normalized() * rate, rotation))

func _tilt_matches(actual: Vector2, expected: Vector2) -> bool:
	if actual.length() < 0.05:
		return false
	return actual.normalized().dot(expected.normalized()) > 0.75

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

	# ---------- MAZE COMPLEXITY / SOLVABILITY ----------
	var all_single_solvable := true
	var all_single_harder := true
	var all_dual_solvable := true
	var dual_layouts_distinct := true
	var dual_routes_distinct := true
	for mode in ["single", "dual"]:
		for i in range(LevelManager.level_count(mode)):
			var level_data = LevelManager.get_level(mode, i)
			if level_data == null:
				continue
			var single_stats := _analyze_map(level_data.single_map)
			all_single_solvable = all_single_solvable and bool(single_stats.valid)
			var complexity_ok := int(single_stats.route_len) >= 30 \
					and int(single_stats.junctions) >= 6 \
					and int(single_stats.dead_ends) >= 4 \
					and int(single_stats.holes) >= i \
					and int(single_stats.turns) >= 10
			all_single_harder = all_single_harder and complexity_ok
			if mode == "dual":
				var stats_a := _analyze_map(level_data.dual_map_a)
				var stats_b := _analyze_map(level_data.dual_map_b)
				all_dual_solvable = all_dual_solvable and bool(stats_a.valid) and bool(stats_b.valid)
				dual_layouts_distinct = dual_layouts_distinct and String(stats_a.signature) != String(stats_b.signature)
				dual_routes_distinct = dual_routes_distinct \
						and absi(int(stats_a.route_len) - int(stats_b.route_len)) >= 5
	_log(all_single_solvable, "every single-board layout has a hazard-free start-to-target route")
	_log(all_single_harder, "single boards add junctions, dead ends, holes and turns by difficulty")
	_log(all_dual_solvable, "both boards of every dual level are independently solvable")
	_log(dual_layouts_distinct, "left and right dual boards use genuinely different layouts")
	_log(dual_routes_distinct, "dual boards have meaningfully different solution routes")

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
	_log(int(export_cfg.get_value("preset.0.options", "version/code", 0)) == 2
		and int(export_cfg.get_value("preset.1.options", "version/code", 0)) == 2
		and String(export_cfg.get_value("preset.0.options", "version/name", "")) == "1.0.1"
		and String(export_cfg.get_value("preset.1.options", "version/name", "")) == "1.0.1",
		"Android builds carry version name 1.0.1 and version code 2")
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
	var saved_gyro_bias := SaveManager.get_gyro_bias()
	var saved_calibration_data: Dictionary = (SaveManager.data.get("calibration", {}) as Dictionary).duplicate()
	SaveManager.set_setting("control_mode", "auto")
	SaveManager.set_setting("sensitivity_preset", "medium")
	SaveManager.set_setting("dead_zone", 0.0)
	SaveManager.set_setting("smoothing", 0.02)
	SaveManager.set_setting("invert_x", false)
	SaveManager.set_setting("invert_z", false)
	_log(is_equal_approx(GyroController.sensitivity_value(), 1.0)
		and is_equal_approx(GyroController.dead_zone_value(), 0.0),
		"cached tilt settings refresh when save data changes")

	# Raw accelerometer fallback (gravity sensor unavailable).
	GyroController.reset_orientation()
	GyroController._sensor_seen = false
	_set_android_motion(90, Vector3.RIGHT, 0.35, 0.0, true)
	await _wait(10)
	_log(GyroController.has_motion_sensor(), "raw accelerometer fallback is detected")
	_log(_tilt_matches(GyroController.get_tilt(), Vector2.RIGHT),
		"accelerometer drives board tilt with the landscape mapping")

	# Controlled four-direction checks for both Android landscape rotations.
	# Raw sensor vectors are transformed exactly like Godot's Java input layer.
	for rotation in [90, 270]:
		for direction in ["right", "left", "top", "bottom"]:
			var expected := Vector2.ZERO
			match direction:
				"right": expected = Vector2.RIGHT
				"left": expected = Vector2.LEFT
				"top": expected = Vector2.UP
				"bottom": expected = Vector2.DOWN
			var axis := _android_axis(rotation, direction)

			# Gravity (fused sensor) path.
			GyroController.reset_orientation()
			_set_android_motion(rotation, axis, 0.35, 0.0)
			await _wait(10)
			_log(_tilt_matches(GyroController.get_tilt(), expected),
				"gravity: %s tilt is correct in ROTATION_%d" % [direction, rotation])

			# Predictive gyroscope path, independent of a held gravity angle.
			GyroController.reset_orientation()
			_set_android_motion(rotation, axis, 0.0, 3.0)
			await _wait(7)
			_log(_tilt_matches(GyroController.get_tilt(), expected),
				"gyroscope: %s lead is correct in ROTATION_%d" % [direction, rotation])

	# Accelerometer-only mapping must agree with the fused path.
	GyroController.reset_orientation()
	_set_android_motion(90, Vector3.UP, 0.35, 0.0, true)
	await _wait(10)
	_log(_tilt_matches(GyroController.get_tilt(), Vector2.UP),
		"accelerometer-only top tilt rolls toward the screen top")
	GyroController.reset_orientation()
	_set_android_motion(270, -Vector3.RIGHT, 0.35, 0.0, true)
	await _wait(10)
	_log(_tilt_matches(GyroController.get_tilt(), Vector2.RIGHT),
		"accelerometer-only right tilt agrees in the opposite landscape rotation")

	# Neutral calibration, gyro-bias suppression and safe persistence.
	SaveManager.set_setting("dead_zone", 0.08)
	GyroController.reset_orientation()
	_set_android_motion(90, Vector3.RIGHT, 0.01, 0.0)
	await _wait(10)
	_log(is_zero_approx(GyroController.get_tilt().x),
		"dead zone rejects sub-threshold sensor noise (tilt %.3f)" % GyroController.get_tilt().x)

	SaveManager.set_setting("dead_zone", 0.0)
	GyroController.reset_orientation()
	_set_android_motion(90, Vector3.RIGHT, 0.35, 0.4)
	await _wait(10)
	GyroController.calibrate()
	await _wait(10)
	_log(GyroController.get_tilt().length() < 0.05,
		"calibration stores the current phone pose and gyro bias as neutral")
	SaveManager.save_game()
	SaveManager.data = {}
	SaveManager.load_game()
	GyroController.neutral = SaveManager.get_calibration()
	GyroController._gyro_bias = SaveManager.get_gyro_bias()
	GyroController.refresh_settings()
	await _wait(4)
	_log(GyroController.get_tilt().length() < 0.07,
		"calibration and gyro bias survive a restart")

	GyroController.reset_orientation()
	_set_android_motion(90, Vector3.RIGHT, 0.0, 0.6)
	await _wait(10)
	GyroController.calibrate()
	await _wait(10)
	_log(GyroController.get_tilt().length() < 0.02,
		"a stationary phone with gyro bias stays drift-free")
	GyroController.reset_orientation()

	GyroController.reset_orientation()
	_set_android_motion(90, Vector3.RIGHT, 0.35, 0.0)
	await _wait(10)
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
	GyroController._gyro_bias = saved_gyro_bias
	SaveManager.data["settings"] = saved_settings
	SaveManager.data["calibration"] = saved_calibration_data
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
	if marble != null:
		var collision := marble.find_child("SphereCollision", true, false) as CollisionShape3D
		var sphere_shape: SphereShape3D = null
		if collision != null:
			sphere_shape = collision.shape as SphereShape3D
		var shape_ok := sphere_shape != null and absf(sphere_shape.radius - 0.40) < 0.001
		if Visual.enabled():
			var sphere_mesh_instance := marble.find_child("SteelSphere", true, false) as MeshInstance3D
			var sphere_mesh: SphereMesh = null
			if sphere_mesh_instance != null:
				sphere_mesh = sphere_mesh_instance.mesh as SphereMesh
			shape_ok = shape_ok and sphere_mesh != null and absf(sphere_mesh.radius - 0.40) < 0.001
		_log(shape_ok, "marble collision and rendered sphere share the 0.40 radius")
		_log(absf(marble.global_position.y - 0.40) < 0.05,
			"marble settles at the correct height for the 0.40 radius (y %.2f)" % marble.global_position.y)
		var physics_material := marble.physics_material_override
		_log(physics_material != null and physics_material.friction > 0.2
				and physics_material.bounce < 0.3 and marble.linear_damp > 0.5,
			"rolling friction, low bounce and damping replace hard velocity clamping")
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
		# Roll down the open corridor first: the cell below the spawn is a wall,
		# so measuring spin there would only measure wall contact.
		_set_tilt(1.0, 0.0)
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
		var x_before_reverse := marble.global_position.x
		_set_tilt(-1.0, 0.0)
		await _wait(70)
		_log(marble.linear_velocity.x < -0.5 and marble.global_position.x < x_before_reverse - 0.5,
			"left tilt reverses single marble")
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

	# v1 save migration: old default smoothing becomes responsive without
	# discarding custom sensitivity, progress or calibration.
	var legacy_save := {
		"version": 1,
		"settings": {
			"smoothing": 0.18,
			"sensitivity_preset": "custom",
			"sensitivity_custom": 2.5,
			"dead_zone": 0.11,
		},
		"progress": {"single_0": {"completed": true, "best": 12.0, "stars": 3}},
		"calibration": {"x": 0.1, "y": -0.2, "z": -9.6},
		"last_mode": "single",
		"last_level": 0,
	}
	var legacy_file := FileAccess.open(save_path, FileAccess.WRITE)
	if legacy_file != null:
		legacy_file.store_string(JSON.stringify(legacy_save))
		legacy_file.close()
	SaveManager.data = {}
	SaveManager.load_game()
	_log(absf(float(SaveManager.get_setting("smoothing", 0.0)) - 0.08) < 0.001,
		"legacy smoothing migrates from 0.18 to 0.08")
	_log(is_equal_approx(float(SaveManager.get_setting("sensitivity_custom", 0.0)), 2.5)
			and is_equal_approx(float(SaveManager.get_setting("dead_zone", 0.0)), 0.11)
			and String(SaveManager.get_setting("sensitivity_preset", "")) == "custom",
		"user-selected sensitivity and dead zone survive migration")
	_log(bool(SaveManager.get_progress("single", 0).get("completed", false))
			and absf(float(SaveManager.get_progress("single", 0).get("best", 0.0)) - 12.0) < 0.01
			and absf(SaveManager.get_calibration().x - 0.1) < 0.001
			and is_equal_approx(SaveManager.get_gyro_bias().length(), 0.0),
		"progress and calibration survive migration with new gyro-bias fields")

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
