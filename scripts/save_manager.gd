extends Node
## Local JSON save: settings, unlocked levels, best times, star ratings.

const SAVE_PATH := "user://marble_maze_save.json"
const VERSION := 2
# v1 used a slower sensor time constant. Preserve the user's relative choice
# while making the shipped default responsive.
const LEGACY_SMOOTHING := 0.18
const SMOOTHING := 0.08

signal data_changed

var data: Dictionary = {}

func _ready() -> void:
	load_game()

func default_data() -> Dictionary:
	return {
		"version": VERSION,
		"settings": {
			"sensitivity_preset": "medium",
			"sensitivity_custom": 1.0,
			"dead_zone": 0.08,
			"smoothing": SMOOTHING,
			"control_mode": "auto",          # auto | gyro | touch
			"invert_x": false,
			"invert_z": false,
			"sound_volume": 0.8,
			"music_volume": 0.5,
			"vibration": true,
			"graphics_quality": "high",      # low | medium | high
			"language": "en",
			"music_enabled": true,
		},
		"progress": {},
		"calibration": {
			"x": 0.0, "y": 0.0, "z": -9.81,
			"gyro_x": 0.0, "gyro_y": 0.0,
		},
		"last_mode": "single",
		"last_level": 0,
	}

func load_game() -> void:
	data = default_data()
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	if file == null:
		push_warning("Could not open save file for reading: %s" % error_string(FileAccess.get_open_error()))
		return
	var text := file.get_as_text()
	file.close()
	var parsed: Variant = JSON.parse_string(text)
	if typeof(parsed) != TYPE_DICTIONARY:
		push_warning("Save file was not valid JSON; using defaults.")
		return
	var loaded: Dictionary = parsed
	var loaded_version := int(loaded.get("version", 1))
	# Shallow merge keeps forward compatibility with older saves.
	for key in data.keys():
		if not loaded.has(key):
			continue
		if typeof(data[key]) == TYPE_DICTIONARY and typeof(loaded[key]) == TYPE_DICTIONARY:
			var merged := (data[key] as Dictionary).duplicate()
			for subkey in (loaded[key] as Dictionary).keys():
				merged[subkey] = (loaded[key] as Dictionary)[subkey]
			data[key] = merged
		else:
			data[key] = loaded[key]
	_migrate(loaded_version)

func _migrate(from_version: int) -> void:
	if from_version < 2:
		var settings: Dictionary = data.get("settings", {})
		var old_smoothing := float(settings.get("smoothing", LEGACY_SMOOTHING))
		if old_smoothing > 0.0 and is_finite(old_smoothing):
			settings["smoothing"] = clampf(old_smoothing * (SMOOTHING / LEGACY_SMOOTHING), 0.01, 1.0)
		else:
			settings["smoothing"] = SMOOTHING
		# Preset names are unchanged; custom sensitivity is kept verbatim.
		data["settings"] = settings
	var calibration: Dictionary = data.get("calibration", {})
	if not calibration.has("gyro_x"):
		calibration["gyro_x"] = 0.0
	if not calibration.has("gyro_y"):
		calibration["gyro_y"] = 0.0
	data["calibration"] = calibration
	data["version"] = VERSION

func save_game() -> void:
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file == null:
		push_warning("Could not open save file for writing: %s" % error_string(FileAccess.get_open_error()))
		return
	file.store_string(JSON.stringify(data, "\t"))
	file.close()
	data_changed.emit()

func get_setting(key: String, fallback: Variant = null) -> Variant:
	var settings: Dictionary = data.get("settings", {})
	return settings.get(key, fallback)

func set_setting(key: String, value: Variant) -> void:
	var settings: Dictionary = data.get("settings", {})
	settings[key] = value
	data["settings"] = settings
	save_game()

## Live updates for continuous controls (volume sliders): keep listeners in
## sync without serializing JSON on every value_changed event. The caller must
## call save_game() when the interaction ends.
func set_setting_live(key: String, value: Variant) -> void:
	var settings: Dictionary = data.get("settings", {})
	settings[key] = value
	data["settings"] = settings
	data_changed.emit()

func get_calibration() -> Vector3:
	var c: Dictionary = data.get("calibration", {})
	return Vector3(float(c.get("x", 0.0)), float(c.get("y", 0.0)), float(c.get("z", -9.81)))

func get_gyro_bias() -> Vector2:
	var c: Dictionary = data.get("calibration", {})
	return Vector2(float(c.get("gyro_x", 0.0)), float(c.get("gyro_y", 0.0)))

func set_calibration(v: Vector3, gyro_bias: Variant = null) -> void:
	var c: Dictionary = data.get("calibration", {}).duplicate()
	c["x"] = v.x
	c["y"] = v.y
	c["z"] = v.z
	if gyro_bias is Vector2:
		c["gyro_x"] = (gyro_bias as Vector2).x
		c["gyro_y"] = (gyro_bias as Vector2).y
	elif not c.has("gyro_x"):
		c["gyro_x"] = 0.0
	elif not c.has("gyro_y"):
		c["gyro_y"] = 0.0
	data["calibration"] = c
	save_game()

func _progress_key(mode: String, level: int) -> String:
	return "%s_%d" % [mode, level]

func get_progress(mode: String, level: int) -> Dictionary:
	var progress: Dictionary = data.get("progress", {})
	var entry: Variant = progress.get(_progress_key(mode, level), {})
	return entry if typeof(entry) == TYPE_DICTIONARY else {}

func is_unlocked(mode: String, level: int) -> bool:
	if level <= 0:
		return true
	return bool(get_progress(mode, level - 1).get("completed", false))

func record_completion(mode: String, level: int, time_sec: float, stars: int) -> void:
	var progress: Dictionary = data.get("progress", {})
	var key := _progress_key(mode, level)
	var entry: Dictionary = progress.get(key, {})
	entry["completed"] = true
	entry["stars"] = maxi(int(entry.get("stars", 0)), stars)
	var best := float(entry.get("best", 0.0))
	if best <= 0.0 or time_sec < best:
		entry["best"] = time_sec
	progress[key] = entry
	data["progress"] = progress
	data["last_mode"] = mode
	data["last_level"] = level
	save_game()

func reset_progress() -> void:
	data["progress"] = {}
	save_game()

func highest_unlocked(mode: String) -> int:
	var progress: Dictionary = data.get("progress", {})
	var highest := 0
	for level in range(64):
		var key := _progress_key(mode, level)
		if progress.has(key) and bool((progress[key] as Dictionary).get("completed", false)):
			highest = maxi(highest, level + 1)
		else:
			break
	return highest
