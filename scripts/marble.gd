class_name Marble
extends RigidBody3D
## A real rigid steel sphere: gravity, friction, angular velocity and impacts
## are all handled by Godot Physics. Tilt is converted to a central force.

const RADIUS := 0.40
const BASE_ACCEL := 18.0
const TERMINAL_SPEED := 11.0
const LAYER_MARBLE := 4
const ROLLING_FRICTION := 0.38
const RESTITUTION := 0.12

signal impact(speed: float)

var board_id: int = 0
var secured: bool = false
var _spawn := Vector3.ZERO
var _falling := false

# Both marbles in dual mode are identical; share their render resources.
static var _shared_sphere_mesh: SphereMesh
static var _shared_steel_material: StandardMaterial3D

func _ready() -> void:
	mass = 1.15
	gravity_scale = 1.0
	# Terminal speed is produced by force/damping, not by rewriting velocity.
	linear_damp = BASE_ACCEL / TERMINAL_SPEED
	angular_damp = 1.25
	can_sleep = false
	# Required for body_entered/impact SFX on RigidBody3D.
	contact_monitor = true
	max_contacts_reported = 4
	collision_layer = LAYER_MARBLE
	collision_mask = 1 | 2

	var shape := SphereShape3D.new()
	shape.radius = RADIUS
	var cs := CollisionShape3D.new()
	cs.name = "SphereCollision"
	cs.shape = shape
	add_child(cs)

	if Visual.enabled():
		if _shared_sphere_mesh == null:
			_shared_sphere_mesh = SphereMesh.new()
			_shared_sphere_mesh.radius = RADIUS
			_shared_sphere_mesh.rings = 24
			_shared_sphere_mesh.radial_segments = 32
		var mesh := MeshInstance3D.new()
		mesh.name = "SteelSphere"
		mesh.mesh = _shared_sphere_mesh
		mesh.material_override = _steel_material()
		mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mesh)

	var pm := PhysicsMaterial.new()
	pm.friction = ROLLING_FRICTION
	pm.bounce = RESTITUTION
	physics_material_override = pm

	body_entered.connect(_on_body_entered)

func _steel_material() -> StandardMaterial3D:
	if _shared_steel_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_color = Color(0.76, 0.81, 0.86)
		mat.metallic = 0.92
		mat.roughness = 0.22
		mat.roughness_texture = load("res://assets/textures/steel_roughness.png")
		mat.clearcoat_enabled = true
		mat.clearcoat_roughness = 0.08
		_shared_steel_material = mat
	return _shared_steel_material

func setup(id: int, spawn_position: Vector3) -> void:
	board_id = id
	_spawn = spawn_position
	global_position = spawn_position

func _physics_process(delta: float) -> void:
	if secured or _falling:
		return
	var tilt := GyroController.get_tilt()
	var force := Vector3(tilt.x, 0.0, tilt.y) * BASE_ACCEL * GyroController.sensitivity_value()
	apply_central_force(force * mass)

	var planar := Vector3(linear_velocity.x, 0.0, linear_velocity.z)
	# Rolling constraint: a sphere on a floor has v = -omega x r with
	# r = (0, -RADIUS, 0). Collisions still own linear/angular integration;
	# this only steers the spin towards the physically correct roll and never
	# rewrites linear velocity.
	if planar.length_squared() > 0.04:
		var rolling := Vector3(planar.z / RADIUS, 0.0, -planar.x / RADIUS)
		angular_velocity = angular_velocity.lerp(rolling, clampf(delta * 18.0, 0.0, 1.0))

func _on_body_entered(_body: Node) -> void:
	if secured or _falling:
		return
	var speed := linear_velocity.length()
	if speed > 1.35:
		impact.emit(speed)

func horizontal_speed() -> float:
	return Vector2(linear_velocity.x, linear_velocity.z).length()

func secure_at(hole_position: Vector3) -> void:
	if secured:
		return
	secured = true
	_falling = false
	freeze = true
	collision_layer = 0
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	AudioManager.stop_rolling()
	var target := Vector3(hole_position.x, -0.42, hole_position.z)
	var tween := create_tween()
	tween.tween_property(self, "global_position", target, 0.24).set_ease(Tween.EASE_IN)
	tween.parallel().tween_property(self, "scale", Vector3(0.72, 0.72, 0.72), 0.24)

func fall_and_respawn() -> void:
	if _falling or secured:
		return
	_falling = true
	freeze = true
	collision_layer = 0
	var down := Vector3(global_position.x, -1.5, global_position.z)
	var tween := create_tween()
	tween.tween_property(self, "global_position", down, 0.34).set_ease(Tween.EASE_IN)
	tween.tween_callback(_respawn)

func _respawn() -> void:
	global_position = _spawn
	linear_velocity = Vector3.ZERO
	angular_velocity = Vector3.ZERO
	rotation = Quaternion.IDENTITY.get_euler()
	scale = Vector3.ONE
	collision_layer = LAYER_MARBLE
	_falling = false
	freeze = false

func reset_marble() -> void:
	_falling = false
	secured = false
	freeze = false
	collision_layer = LAYER_MARBLE
	scale = Vector3.ONE
	_respawn()
