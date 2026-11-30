extends Node
## Centralisedsound playback. Music and SFX use separate buses.

const SFX := {
	"click": "res://assets/sounds/click.wav",
	"collide": "res://assets/sounds/collide.wav",
	"roll": "res://assets/sounds/roll.wav",
	"fall": "res://assets/sounds/fall.wav",
	"success": "res://assets/sounds/success.wav",
}
const MUSIC := "res://assets/music/ambient_loop.wav"

var _music: AudioStreamPlayer
var _roll: AudioStreamPlayer
var _pool: Array[AudioStreamPlayer] = []
var _streams: Dictionary = {}
var _roll_target := 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for key in SFX.keys():
		_streams[key] = load(SFX[key])
	_music = AudioStreamPlayer.new()
	_music.name = "Music"
	_music.bus = &"Music"
	_music.stream = load(MUSIC)
	add_child(_music)
	_roll = AudioStreamPlayer.new()
	_roll.name = "Rolling"
	_roll.bus = &"SFX"
	_roll.stream = _streams["roll"]
	add_child(_roll)
	for i in range(6):
		var player := AudioStreamPlayer.new()
		player.bus = &"SFX"
		add_child(player)
		_pool.append(player)
	apply_settings()
	SaveManager.data_changed.connect(apply_settings)

func apply_settings() -> void:
	var master_db := linear_to_db(maxf(0.0001, float(SaveManager.get_setting("sound_volume", 0.8))))
	var music_db := linear_to_db(maxf(0.0001, float(SaveManager.get_setting("music_volume", 0.5))))
	var music_idx := AudioServer.get_bus_index(&"Music")
	var sfx_idx := AudioServer.get_bus_index(&"SFX")
	if music_idx >= 0:
		AudioServer.set_bus_volume_db(music_idx, music_db)
	if sfx_idx >= 0:
		AudioServer.set_bus_volume_db(sfx_idx, master_db)
	if _music != null:
		_music.stream_paused = not bool(SaveManager.get_setting("music_enabled", true))

func play_music() -> void:
	if _music == null:
		return
	if not _music.playing:
		_music.play()

func stop_music() -> void:
	if _music != null:
		_music.stop()

func play_sfx(name: String, volume_db: float = 0.0) -> void:
	if not _streams.has(name) or _pool.is_empty():
		return
	for player in _pool:
		if not player.playing:
			player.stream = _streams[name]
			player.volume_db = volume_db
			player.play()
			return

## amount: 0..1 based on marble speed. Called every frame by the game scene.
func set_rolling(amount: float) -> void:
	_roll_target = clampf(amount, 0.0, 1.0)

func _process(delta: float) -> void:
	if _roll == null:
		return
	# Idle is the common case. Avoid a linear_to_db() call and a volume write
	# on every frame while no marble is rolling.
	if _roll_target <= 0.001 and _roll.volume_db <= -79.9:
		# A looping silent stream still costs mixer time; park it when faded out.
		if _roll.playing:
			_roll.stop()
		return
	var current := _roll.volume_db
	var target := linear_to_db(maxf(0.0001, _roll_target * 0.5))
	if absf(target - current) < 0.01 and (_roll_target <= 0.03 or _roll.playing):
		return
	var next := current + (target - current) * minf(1.0, delta * 8.0)
	_roll.volume_db = next
	if _roll_target > 0.03 and not _roll.playing:
		_roll.play()

func stop_rolling() -> void:
	_roll_target = 0.0
	if _roll != null:
		_roll.stop()
		_roll.volume_db = -80.0

func ui_click() -> void:
	play_sfx("click", -4.0)

## Stops every player and drops stream references. Audio playback objects are
## released by the AudioServer on the next audio frame, so callers that quit
## should wait one or two frames afterwards.
func shutdown() -> void:
	stop_music()
	stop_rolling()
	if _music != null and is_instance_valid(_music):
		_music.stream = null
	if _roll != null and is_instance_valid(_roll):
		_roll.stream = null
	for player in _pool:
		if is_instance_valid(player):
			player.stop()
			player.stream = null
	_streams.clear()

## Full teardown used immediately before quitting. Freeing the player nodes
## releases their AudioStreamPlayback objects synchronously, so no WAV resource
## is left referenced when the engine shuts the AudioServer down.
func finalize_audio() -> void:
	shutdown()
	for player in _pool:
		if is_instance_valid(player):
			player.free()
	_pool.clear()
	if _roll != null and is_instance_valid(_roll):
		_roll.free()
	if _music != null and is_instance_valid(_music):
		_music.free()
	_roll = null
	_music = null

## Release audio streams/playbacks before the engine tears autoloads down.
## A playing AudioStreamPlayer otherwise leaves an AudioStreamPlayback instance
## alive at exit and keeps its WAV resource referenced.
func _notification(what: int) -> void:
	if what != NOTIFICATION_EXIT_TREE and what != NOTIFICATION_PREDELETE:
		return
	shutdown()
