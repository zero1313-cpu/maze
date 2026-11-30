extends Node
## Real device tilt input.
##
## Android's TYPE_GRAVITY sensor is a sensor-fused gyroscope + accelerometer
## orientation estimate, which Godot exposes through Input.get_gravity().
##
## Godot rotates sensor values into the locked landscape display, then negates
## gravity/acceleration. In both ROTATION_90 and ROTATION_270 the resulting
## X component points toward screen right while Y points toward screen top.
## The board's +Z is screen bottom, so the Y component must be inverted to
## become forward/back tilt. The gyroscope is rotated the same way but is not
## negated, so its plane mapping is (rate.y, rate.x).
##
## Input.get_gyroscope() supplies angular rate, used as a small predictive term
## so the marble reacts immediately without becoming jittery. Desktop/touch
## fallbacks exist only for devices that do not expose motion sensors.

signal calibrated(neutral: Vector3)

const G := 9.81
const PRESETS := {"low": 0.55, "medium": 1.0, "high": 1.65, "custom": 1.0}
const GYRO_LEAD := 0.035

var filtered_gravity := Vector3.ZERO
var neutral := Vector3(0.0, 0.0, -G)
var touch_vector := Vector2.ZERO

var _gyro_rate := Vector2.ZERO
var _gyro_bias := Vector2.ZERO
var _sensor_seen := false
var _touch_active := false

# Hot-path settings are cached and refreshed only when the save data changes.
# get_tilt() runs once per marble per physics tick, so repeated dictionary
# lookups and type conversions would otherwise cost hundreds of calls/second.
var _smoothing := SaveManager.SMOOTHING
var _control_mode := "auto"
var _sensitivity_preset := "medium"
var _sensitivity_custom := 1.0
var _dead_zone := 0.08
var _invert_x := false
var _invert_z := false

func _ready() -> void:
	_refresh_settings()
	SaveManager.data_changed.connect(_refresh_settings)
	neutral = SaveManager.get_calibration()
	_gyro_bias = SaveManager.get_gyro_bias()
	filtered_gravity = neutral

## Convert a Godot gravity/acceleration vector into board tilt.
## +x rolls the marble right; +y rolls it toward screen bottom.
static func gravity_to_tilt(gravity: Vector3) -> Vector2:
	return Vector2(gravity.x, -gravity.y) / G

## Convert Godot's landscape-rotated gyroscope vector into board-plane rate.
static func gyro_to_tilt(rate: Vector3) -> Vector2:
	return Vector2(rate.y, rate.x)

## Public refresh for callers that update SaveManager.data directly (tests and
## tools). Normal settings changes emit SaveManager.data_changed automatically.
func refresh_settings() -> void:
	_refresh_settings()

func _refresh_settings() -> void:
	_smoothing = clampf(float(SaveManager.get_setting("smoothing", SaveManager.SMOOTHING)), 0.01, 1.0)
	_control_mode = String(SaveManager.get_setting("control_mode", "auto"))
	_sensitivity_preset = String(SaveManager.get_setting("sensitivity_preset", "medium"))
	_sensitivity_custom = clampf(float(SaveManager.get_setting("sensitivity_custom", 1.0)), 0.2, 3.0)
	_dead_zone = clampf(float(SaveManager.get_setting("dead_zone", 0.08)), 0.0, 0.5)
	_invert_x = bool(SaveManager.get_setting("invert_x", false))
	_invert_z = bool(SaveManager.get_setting("invert_z", false))

func _physics_process(delta: float) -> void:
	var gravity := Input.get_gravity()
	var accel := Input.get_accelerometer()
	var rate := Input.get_gyroscope()

	# Some devices expose only the raw accelerometer.
	if gravity.length_squared() < 0.5 and accel.length_squared() > 4.0:
		gravity = accel
	if gravity.length_squared() > 4.0:
		_sensor_seen = true

	var alpha := 1.0 - exp(-delta / _smoothing)
	filtered_gravity = filtered_gravity.lerp(gravity, alpha)

	# Small gyroscopic lead: counteracts sensor fusion latency at fast tilts.
	# The bias is learned by calibration and also trimmed while the phone is
	# genuinely stationary, so an offset gyro cannot create phantom tilt.
	var rate_plane := gyro_to_tilt(rate)
	var unbiased := rate_plane - _gyro_bias
	var near_neutral := (filtered_gravity - neutral).length() < G * 0.012
	if near_neutral and unbiased.length() < 0.08:
		_gyro_bias = _gyro_bias.lerp(rate_plane, clampf(delta * 0.05, 0.0, 1.0))
		unbiased = Vector2.ZERO
	_gyro_rate = _gyro_rate.lerp(unbiased, clampf(delta * 9.0, 0.0, 1.0))

func has_motion_sensor() -> bool:
	return _sensor_seen

func using_touch_fallback() -> bool:
	return _control_mode == "touch" or (_control_mode == "auto" and not _sensor_seen)

func sensitivity_value() -> float:
	if _sensitivity_preset == "custom":
		return _sensitivity_custom
	return PRESETS.get(_sensitivity_preset, 1.0)

func dead_zone_value() -> float:
	return _dead_zone

## Returns board-plane tilt in -1..1: x = left/right, y = back/forward.
func get_tilt() -> Vector2:
	var tilt := Vector2.ZERO
	if using_touch_fallback() or not _sensor_seen:
		tilt = touch_vector
		if not _touch_active:
			tilt += Input.get_vector(&"ui_left", &"ui_right", &"ui_up", &"ui_down")
	else:
		var delta_g := filtered_gravity - neutral
		tilt = gravity_to_tilt(delta_g)
		tilt += _gyro_rate * GYRO_LEAD

	tilt.x = _apply_dead_zone(tilt.x, _dead_zone)
	tilt.y = _apply_dead_zone(tilt.y, _dead_zone)
	if _invert_x:
		tilt.x = -tilt.x
	if _invert_z:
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
	_gyro_bias = gyro_to_tilt(Input.get_gyroscope())
	_gyro_rate = Vector2.ZERO
	SaveManager.set_calibration(neutral, _gyro_bias)
	calibrated.emit(neutral)
	vibrate(45)

func reset_orientation() -> void:
	neutral = Vector3(0.0, 0.0, -G)
	filtered_gravity = neutral
	_gyro_bias = Vector2.ZERO
	_gyro_rate = Vector2.ZERO
	SaveManager.set_calibration(neutral, _gyro_bias)
	calibrated.emit(neutral)
	vibrate(30)

func vibrate(duration_ms: int) -> void:
	if bool(SaveManager.get_setting("vibration", true)):
		Input.vibrate_handheld(duration_ms)
