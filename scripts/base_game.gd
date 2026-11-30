class_name BaseGame
extends Node3D
## Shared 3D presentation, camera, lighting, HUD and game-state plumbing.

const HUD_SCENE := preload("res://scenes/ui/hud.tscn")
const PAUSE_SCENE := preload("res://scenes/ui/pause_menu.tscn")
const VICTORY_SCENE := preload("res://scenes/ui/victory_screen.tscn")
const MARBLE_SCENE := preload("res://scenes/game/marble.tscn")

var level: LevelData
var world: Node3D
var camera: Camera3D
var hud: CanvasLayer
var pause_menu: Control
var victory_screen: Control
var marbles: Array[Marble] = []

var _camera_base := Vector3.ZERO
var _camera_target := Vector3.ZERO
var _camera_offset := Vector2.ZERO

signal hazard_hit(board_id: int)

func _ready() -> void:
	level = LevelManager.get_level(GameManager.mode, GameManager.level_index)
	if level == null:
		level = LevelManager.get_level("single", 0)
	world = Node3D.new()
	world.name = "World"
	add_child(world)
	_setup_environment()
	_setup_lights()
	_setup_camera()
	_setup_ui()

	GameManager.timer_updated.connect(_on_timer)
	GameManager.marble_secured_signal.connect(_on_marble_secured)
	GameManager.level_completed.connect(_on_level_completed)
	GameManager.state_changed.connect(_on_state_changed)
	AudioManager.play_music()
	build_world()

func _setup_environment() -> void:
	var we := WorldEnvironment.new()
	we.name = "WorldEnvironment"
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = Color(0.035, 0.055, 0.085)
	sky_mat.sky_horizon_color = Color(0.13, 0.14, 0.16)
	sky_mat.sky_curve = 0.18
	sky_mat.ground_bottom_color = Color(0.03, 0.024, 0.02)
	sky_mat.ground_horizon_color = Color(0.09, 0.07, 0.055)
	sky_mat.sun_angle_max = 12.0
	sky.sky_material = sky_mat
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.7
	env.ambient_light_energy = 1.1
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	var quality := String(SaveManager.get_setting("graphics_quality", "high"))
	env.glow_enabled = quality != "low"
	env.glow_hdr_threshold = 1.05
	env.glow_strength = 0.55
	env.glow_bloom = 0.25
	we.environment = env
	add_child(we)
	# Low quality drops target lights; medium keeps full resolution and glow
	# but skips MSAA, giving mid-range devices a real tier between low/high.
	MazeBuilder.target_lights_enabled = quality != "low"
	var viewport := get_viewport()
	if viewport != null:
		viewport.scaling_3d_scale = 0.8 if quality == "low" else 1.0
		viewport.msaa_3d = Viewport.MSAA_DISABLED if quality != "high" else Viewport.MSAA_2X

func _setup_lights() -> void:
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.light_color = Color(1.0, 0.91, 0.78)
	sun.light_energy = 2.0
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 70.0
	sun.rotation_degrees = Vector3(-52, -35, 0)
	add_child(sun)
	var fill := OmniLight3D.new()
	fill.name = "CoolFill"
	fill.light_color = Color(0.45, 0.65, 1.0)
	fill.light_energy = 0.55
	fill.omni_range = 55.0
	fill.position = Vector3(-12, 14, -10)
	add_child(fill)
	var warm := OmniLight3D.new()
	warm.name = "WarmFill"
	warm.light_color = Color(1.0, 0.68, 0.35)
	warm.light_energy = 0.42
	warm.omni_range = 50.0
	warm.position = Vector3(12, 11, 12)
	add_child(warm)

func _setup_camera() -> void:
	camera = Camera3D.new()
	camera.name = "GameCamera"
	camera.current = true
	camera.fov = 44.0
	camera.near = 0.1
	camera.far = 220.0
	add_child(camera)

func _frame_camera(width: float, depth: float, center: Vector3) -> void:
	var fov := deg_to_rad(camera.fov)
	var aspect := float(get_viewport().size.x) / maxf(1.0, float(get_viewport().size.y))
	var hfov := 2.0 * atan(tan(fov * 0.5) * aspect)
	var dist_v := (depth * 0.5) / tan(fov * 0.5)
	var dist_h := (width * 0.5) / tan(hfov * 0.5)
	var dist := maxf(dist_v, dist_h) * 1.34
	_camera_base = center + Vector3(0.0, dist * 0.88, dist * 0.60)
	_camera_target = center + Vector3(0, 0.15, 0)
	camera.position = _camera_base
	camera.look_at(_camera_target)
	camera.far = dist * 4.0 + 80.0
	# The fixed 70 m shadow range covered empty space around the board.
	# Fit it to the actual framing distance instead.
	var sun := get_node_or_null("Sun") as DirectionalLight3D
	if sun != null:
		sun.directional_shadow_max_distance = dist * 1.35 + 6.0

func _setup_ui() -> void:
	hud = HUD_SCENE.instantiate()
	add_child(hud)
	hud.restart_requested.connect(_restart)
	hud.pause_requested.connect(GameManager.toggle_pause)
	hud.calibrate_requested.connect(_calibrate)
	hazard_hit.connect(hud.flash_penalty)

	pause_menu = PAUSE_SCENE.instantiate()
	add_child(pause_menu)
	pause_menu.hide()

	victory_screen = VICTORY_SCENE.instantiate()
	add_child(victory_screen)
	victory_screen.hide()

func _restart() -> void:
	AudioManager.stop_rolling()
	GameManager.restart_level()

func _calibrate() -> void:
	GyroController.calibrate()
	hud.show_toast(Localization.t("calibrate") + " ✓")

func build_world() -> void:
	push_error("BaseGame.build_world() must be overridden")

func _add_marble(id: int, spawn: Vector3) -> Marble:
	var marble: Marble = MARBLE_SCENE.instantiate()
	marble.name = "Marble_%d" % id
	world.add_child(marble)
	marble.setup(id, spawn)
	GameManager.register_marble(id)
	marble.impact.connect(_on_impact)
	marbles.append(marble)
	return marble

func _on_impact(speed: float) -> void:
	var db := clampf(linear_to_db(clampf(speed / 8.0, 0.05, 1.0)), -24.0, -2.0)
	AudioManager.play_sfx("collide", db)

func _on_timer(time: float) -> void:
	if hud != null:
		hud.set_time(time)

func _on_marble_secured(index: int, count: int) -> void:
	if hud != null:
		hud.set_progress(count, marbles.size())

func _on_level_completed(_mode: String, _level: int, time: float, stars: int) -> void:
	AudioManager.stop_rolling()
	if victory_screen != null:
		victory_screen.show_results(level, time, stars)

func _on_state_changed(next: int) -> void:
	if next == GameManager.State.PAUSED:
		get_tree().paused = true
		AudioManager.stop_rolling()
		pause_menu.show()
	elif next == GameManager.State.PLAYING:
		get_tree().paused = false
		pause_menu.hide()
		victory_screen.hide()

func _process(delta: float) -> void:
	if GameManager.state != GameManager.State.PLAYING:
		return
	var fastest := 0.0
	for marble in marbles:
		if not marble.secured:
			fastest = maxf(fastest, marble.horizontal_speed())
	AudioManager.set_rolling(clampf(fastest / 6.0, 0.0, 1.0))
	var tilt := GyroController.get_tilt()
	_camera_offset = _camera_offset.lerp(Vector2(tilt.x, tilt.y) * 0.42, clampf(delta * 2.2, 0.0, 1.0))
	camera.position = _camera_base + Vector3(_camera_offset.x, 0.0, _camera_offset.y)
	camera.look_at(_camera_target + Vector3(_camera_offset.x * 0.3, 0, _camera_offset.y * 0.3))
	if hud != null:
		hud.set_tilt(tilt)

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_ESCAPE:
			GameManager.toggle_pause()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_R and GameManager.state == GameManager.State.PLAYING:
			_restart()
			get_viewport().set_input_as_handled()

func _on_target(body: Node3D, board_id: int, hole_position: Vector3) -> void:
	if not body is Marble:
		return
	var marble := body as Marble
	if marble.board_id != board_id or marble.secured:
		return
	marble.secure_at(hole_position)
	GameManager.notify_marble_secured(board_id)

func _on_hazard(body: Node3D, board_id: int, _hole_position: Vector3) -> void:
	if not body is Marble:
		return
	var marble := body as Marble
	if marble.board_id != board_id or marble.secured:
		return
	AudioManager.play_sfx("fall", -3.0)
	GyroController.vibrate(140)
	marble.fall_and_respawn()
	hazard_hit.emit(board_id)
