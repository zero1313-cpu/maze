extends Node
## Global game flow / state machine.

enum State { MENU, PLAYING, PAUSED, VICTORY }

signal state_changed(state: int)
signal marble_secured_signal(index: int, count: int)
signal level_completed(mode: String, level: int, time_sec: float, stars: int)
signal timer_updated(time_sec: float)

const MAIN_MENU := "res://scenes/main_menu/main_menu.tscn"
const LEVEL_SELECT := "res://scenes/ui/level_select.tscn"
const SETTINGS := "res://scenes/ui/settings_screen.tscn"
const HOW_TO := "res://scenes/ui/how_to_play.tscn"
const SINGLE_GAME := "res://scenes/single_maze/single_maze.tscn"
const DUAL_GAME := "res://scenes/dual_maze/dual_maze.tscn"

var state: State = State.MENU
var mode: String = "single"
var level_index: int = 0
var elapsed := 0.0
var secured_count := 0
var marbles_total := 1
var settings_return_path := MAIN_MENU

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mode = String(SaveManager.get_setting("last_mode", "single"))
	level_index = int(SaveManager.get_setting("last_level", 0))

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		handle_back()

## Single entry point for Escape / Android Back so on-screen and hardware
## navigation behave identically.
func handle_back() -> void:
	if state == State.PLAYING:
		pause_game()
		return
	if state == State.PAUSED:
		resume_game()
		return

	var scene := get_tree().current_scene
	if scene == null:
		return
	var path := String(scene.scene_file_path)
	if path == LEVEL_SELECT or path == HOW_TO:
		goto_main_menu()
	elif path == SETTINGS:
		return_from_settings()
	elif path == MAIN_MENU:
		quit_game()
	else:
		goto_main_menu()

func _process(delta: float) -> void:
	if state == State.PLAYING:
		elapsed += delta
		timer_updated.emit(elapsed)

func set_state(next: State) -> void:
	state = next
	state_changed.emit(next)

## Resets all per-run state without changing scenes. Used by start_level()
## and when returning from Settings to a gameplay scene.
func prepare_level(next_mode: String, next_level: int) -> void:
	get_tree().paused = false
	mode = next_mode if next_mode == "dual" else "single"
	level_index = maxi(0, next_level)
	elapsed = 0.0
	secured_count = 0
	marbles_total = 1 if mode == "single" else 2
	SaveManager.set_setting("last_mode", mode)
	SaveManager.set_setting("last_level", level_index)
	AudioManager.play_music()
	set_state(State.PLAYING)

func start_level(next_mode: String, next_level: int) -> void:
	prepare_level(next_mode, next_level)
	get_tree().change_scene_to_file(DUAL_GAME if mode == "dual" else SINGLE_GAME)

func restart_level() -> void:
	start_level(mode, level_index)

func next_level() -> void:
	start_level(mode, level_index + 1)

func register_marble(index: int) -> void:
	secured_count = 0
	marbles_total = maxi(marbles_total, index + 1)

func notify_marble_secured(index: int) -> void:
	if state != State.PLAYING:
		return
	secured_count += 1
	marble_secured_signal.emit(index, secured_count)
	AudioManager.play_sfx("success", -3.0)
	GyroController.vibrate(90)
	if secured_count >= marbles_total:
		_finish_level()

func _finish_level() -> void:
	set_state(State.VICTORY)
	var level := LevelManager.get_level(mode, level_index)
	var stars := 1
	var time := elapsed
	if level != null:
		stars = level.stars_for_time(time)
	SaveManager.record_completion(mode, level_index, time, stars)
	level_completed.emit(mode, level_index, time, stars)
	GyroController.vibrate([0, 40, 60, 120][clampi(stars, 0, 3)])

func pause_game() -> void:
	if state == State.PLAYING:
		set_state(State.PAUSED)

func resume_game() -> void:
	if state == State.PAUSED:
		set_state(State.PLAYING)

func toggle_pause() -> void:
	if state == State.PLAYING:
		pause_game()
	elif state == State.PAUSED:
		resume_game()

func goto_main_menu() -> void:
	get_tree().paused = false
	set_state(State.MENU)
	AudioManager.stop_rolling()
	get_tree().change_scene_to_file(MAIN_MENU)

func goto_level_select(next_mode: String = "") -> void:
	get_tree().paused = false
	if next_mode != "":
		mode = next_mode if next_mode == "dual" else "single"
		SaveManager.set_setting("last_mode", mode)
	set_state(State.MENU)
	get_tree().change_scene_to_file(LEVEL_SELECT)

func goto_settings(return_path: String = MAIN_MENU) -> void:
	get_tree().paused = false
	settings_return_path = return_path
	set_state(State.MENU)
	get_tree().change_scene_to_file(SETTINGS)

## Returns from Settings to whichever screen opened it. A maze scene is
## recreated by the scene change, so its run state must be reset as well;
## otherwise a fresh board would keep the previous timer and secured count.
func return_from_settings() -> void:
	var path := String(settings_return_path)
	if path.is_empty() or path == SETTINGS:
		path = MAIN_MENU
	if path.ends_with("_maze.tscn"):
		prepare_level(mode, level_index)
	else:
		get_tree().paused = false
		set_state(State.MENU)
	get_tree().change_scene_to_file(path)

func goto_how_to() -> void:
	get_tree().paused = false
	set_state(State.MENU)
	get_tree().change_scene_to_file(HOW_TO)

func quit_game() -> void:
	SaveManager.save_game()
	AudioManager.finalize_audio()
	# Give the audio server several mixes to release stopped playback objects.
	for i in range(12):
		await get_tree().process_frame
	get_tree().quit()
