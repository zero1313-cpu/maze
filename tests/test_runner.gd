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

	# ---------- SINGLE MAZE ----------
	GameManager.mode = "single"
	GameManager.level_index = 0
	GameManager.set_state(GameManager.State.PLAYING)
	var single: Node = load("res://scenes/single_maze/single_maze.tscn").instantiate()
	add_child(single)
	await _wait(10)
	var marble: RigidBody3D = _find(single, "Marble_0") as RigidBody3D
	_log(marble != null, "single maze spawns one marble")
	if marble != null:
		var start_x := marble.global_position.x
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
			var spawn_pos := marble.global_position
			marble.global_position = hazard.global_position + Vector3(0, 0.05, 0)
			await _wait(50)
			_log(not marble.secured and marble.global_position.distance_to(spawn_pos) < 1.2,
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
	get_tree().quit(1 if not failures.is_empty() else 0)
