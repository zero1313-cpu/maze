extends AnimatableBody3D
## A sliding wooden block that pushes the marble through physics contacts.

var block_size := Vector2(0.8, 0.85)
var speed := 1.0
var along_x := true
var _origin := Vector3.ZERO
var _phase := 0.0

static var _mesh_cache: Dictionary = {}
static var _shared_material: StandardMaterial3D

func _ready() -> void:
	sync_to_physics = true
	_origin = position
	collision_layer = 2
	collision_mask = 4

	var extent := Vector3(block_size.x, 0.82, block_size.y)
	if Visual.enabled():
		var mi := MeshInstance3D.new()
		mi.name = "BlockMesh"
		mi.mesh = _box_mesh(extent)
		mi.material_override = _obstacle_material()
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)

	var shape := BoxShape3D.new()
	shape.size = extent
	var cs := CollisionShape3D.new()
	cs.shape = shape
	add_child(cs)

	var pm := PhysicsMaterial.new()
	pm.friction = 0.5
	pm.bounce = 0.05
	physics_material_override = pm

func _box_mesh(extent: Vector3) -> BoxMesh:
	if not _mesh_cache.has(extent):
		var box := BoxMesh.new()
		box.size = extent
		_mesh_cache[extent] = box
	return _mesh_cache[extent]

func _obstacle_material() -> StandardMaterial3D:
	if _shared_material == null:
		var mat := StandardMaterial3D.new()
		mat.albedo_texture = load("res://assets/textures/wood_dark.png")
		mat.albedo_color = Color(0.92, 0.9, 0.86)
		mat.roughness = 0.4
		_shared_material = mat
	return _shared_material

func setup(size: Vector2, movement_speed: float, moves_along_x: bool) -> void:
	block_size = size
	speed = movement_speed
	along_x = moves_along_x

func _physics_process(delta: float) -> void:
	_phase += delta * speed
	var offset := sin(_phase) * 0.56
	if along_x:
		position.x = _origin.x + offset
	else:
		position.z = _origin.z + offset
