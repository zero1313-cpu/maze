extends Node
## Real device tilt input.
##
## Android's TYPE_GRAVITY sensor is a sensor-fused gyroscope + accelerometer
## orientation estimate, which Godot exposes through Input.get_gravity().
## Input.get_gyroscope() supplies angular rate, used as a small predictive term
## so the marble reacts immediately without becoming jittery. Desktop/touch
## fallbacks exist only for devices that do not expose motion sensors.

signal calibrated(neutral: Vector3)

const G := 9.81
const PRESETS := {"low": 0.55, "medium": 1.0, "high": 1.65, "custom": 1.0}

var filtered_gravity := Vector3.ZERO
var neutral := Vector3(0.0, 0.0, -G)
var touch_vector := Vector2.ZERO

var _gyro_rate := Vector2.ZERO
var _sensor_seen := false
var _touch_active := false

func _ready() -> void:
	neutral = SaveManager.get_calibration()
	filtered_gravity = neutral

func _physics_process(delta: float) -> void:
	var gravity := Input.get_gravity()
	var accel := Input.get_accelerometer()
	var rate := Input.get_gyroscope()

	# Some devices expose only the raw accelerometer.
	if gravity.length_squared() < 0.5 and accel.length_squared() > 4.0:
		gravity = accel
	if gravity.length_squared() > 4.0:
		_sensor_seen = true

	var tau := clampf(float(SaveManager.get_setting("smoothing", 0.18)), 0.01, 1.0)
	var alpha := 1.0 - exp(-delta / tau)
	filtered_gravity = filtered_gravity.lerp(gravity, alpha)

	# Small gyroscopic lead: counteracts sensor fusion latency at fast tilts.
	var rate_plane := Vector2(rate.y, -rate.x)
	_gyro_rate = _gyro_rate.lerp(rate_plane, clampf(delta * 9.0, 0.0, 1.0))

func has_motion_sensor() -> bool:
	return _sensor_seen

func using_touch_fallback() -> bool:
	var mode := String(SaveManager.get_setting("control_mode", "auto"))
	return mode == "touch" or (mode == "auto" and not _sensor_seen)

func sensitivity_value() -> float:
	var preset := String(SaveManager.get_setting("sensitivity_preset", "medium"))
	if preset == "custom":
		return clampf(float(SaveManager.get_setting("sensitivity_custom", 1.0)), 0.2, 3.0)
	return PRESETS.get(preset, 1.0)

func dead_zone_value() -> float:
	return clampf(float(SaveManager.get_setting("dead_zone", 0.08)), 0.0, 0.5)

## Returns board-plane tilt in -1..1: x = left/right, y = back/forward.
func get_tilt() -> Vector2:
	var tilt := Vector2.ZERO
	if using_touch_fallback() or not _sensor_seen:
		tilt = touch_vector
		if not _touch_active:
			tilt += Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	else:
		var delta_g := filtered_gravity - neutral
		tilt = Vector2(delta_g.x, delta_g.y) / G
		tilt += _gyro_rate * 0.022

	var dead := dead_zone_value()
	tilt.x = _apply_dead_zone(tilt.x, dead)
	tilt.y = _apply_dead_zone(tilt.y, dead)
	if bool(SaveManager.get_setting("invert_x", false)):
		tilt.x = -tilt.x
	if bool(SaveManager.get_setting("invert_z", false)):
		tilt.y = -tilt.y
	return tilt.limit_length(1.0)

func _apply_dead_zone(value: float, dead: float) -> float:
	var a := absf(value)
	if a <= dead:
		return 0.0
	return signf(value) * clampf((a - dead) / maxf(0.001, 1.0 - dead), 0.0, 1.0)

func set_touch_vector(v: Vector2) -> void:
	touch_vector = v.limit_length(1.0)
	_touch_active = touch_vector.length_squared() > 0.001

func calibrate() -> void:
	neutral = filtered_gravity
	_gyro_rate = Vector2.ZERO
	SaveManager.set_calibration(neutral)
	calibrated.emit(neutral)
	vibrate(45)

func reset_orientation() -> void:
	neutral = Vector3(0.0, 0.0, -G)
	filtered_gravity = neutral
	_gyro_rate = Vector2.ZERO
	SaveManager.set_calibration(neutral)
	calibrated.emit(neutral)
	vibrate(30)

func vibrate(duration_ms: int) -> void:
	if bool(SaveManager.get_setting("vibration", true)):
		Input.vibrate_handheld(duration_ms)
