class_name MazeBuilder
extends Node3D
## Builds a physical wooden labyrinth from an ASCII layout.
##
## One StaticBody3D holds every floor / wall collision shape; visuals are
## batched into MultiMeshInstance3D draws. Holes are real openings in the
## floor with circular-looking rims and Area3D fall detectors.

const CELL := 2.0
const WALL_H := 1.15
const FLOOR_T := 0.34
const HOLE_GAP := 1.10
const LAYER_STATIC := 1
const LAYER_OBSTACLE := 2
const LAYER_MARBLE := 4

var _wood_floor: StandardMaterial3D
var _wood_wall: StandardMaterial3D
var _wood_dark: StandardMaterial3D
var _brass: StandardMaterial3D
var _target_mat: StandardMaterial3D
var _hazard_mat: StandardMaterial3D
var _shaft_mat: StandardMaterial3D

func _ready() -> void:
	_wood_floor = _make_wood("res://assets/textures/wood_cherry.png", Color(1.0, 0.96, 0.9), 0.24)
	_wood_wall = _make_wood("res://assets/textures/wood_walnut.png", Color(1.0, 0.97, 0.93), 0.32)
	_wood_dark = _make_wood("res://assets/textures/wood_dark.png", Color(0.9, 0.88, 0.86), 0.42)
	_brass = StandardMaterial3D.new()
	_brass.metallic = 0.85
	_brass.roughness = 0.28
	_brass.albedo_color = Color(0.62, 0.45, 0.2)
	_target_mat = StandardMaterial3D.new()
	_target_mat.albedo_color = Color(0.12, 0.42, 0.38)
	_target_mat.emission_enabled = true
	_target_mat.emission = Color(0.1, 0.95, 0.72)
	_target_mat.emission_energy_multiplier = 2.2
	_target_mat.metallic = 0.4
	_target_mat.roughness = 0.25
	_hazard_mat = StandardMaterial3D.new()
	_hazard_mat.albedo_color = Color(0.16, 0.05, 0.04)
	_hazard_mat.emission_enabled = true
	_hazard_mat.emission = Color(0.6, 0.08, 0.03)
	_hazard_mat.emission_energy_multiplier = 0.6
	_shaft_mat = StandardMaterial3D.new()
	_shaft_mat.albedo_color = Color(0.045, 0.03, 0.022)
	_shaft_mat.roughness = 1.0

func _make_wood(path: String, tint: Color, roughness: float) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	var tex: Texture2D = load(path)
	mat.albedo_texture = tex
	mat.albedo_color = tint
	mat.texture_repeat = true
	mat.roughness = roughness
	mat.metallic = 0.0
	var normal_path := path.replace(".png", "_normal.png")
	if ResourceLoader.exists(normal_path):
		mat.normal_enabled = true
		mat.normal_texture = load(normal_path)
		mat.normal_scale = 0.45
	return mat

func _clear() -> void:
	for child in get_children():
		child.queue_free()

## target_cb(body, board_id, hole_position); hazard_cb(body, board_id, hole_position)
func build(map: PackedStringArray, board_center: Vector3, board_id: int,
		target_cb: Callable, hazard_cb: Callable) -> Dictionary:
	_clear()
	if _wood_floor == null:
		_ready()
	var rows := map.size()
	var cols := 0
	for line in map:
		cols = maxi(cols, (line as String).length())

	var spawn := board_center
	var target_positions: Array[Vector3] = []
	var floor_xforms: Array[Transform3D] = []
	var wall_xforms: Array[Transform3D] = []
	var strip_xforms: Array[Transform3D] = []

	var body := StaticBody3D.new()
	body.name = "BoardCollision_%d" % board_id
	body.collision_layer = LAYER_STATIC
	body.collision_mask = 0
	add_child(body)

	for r in range(rows):
		var line: String = map[r]
		for c in range(cols):
			var ch := " "
			if c < line.length():
				ch = line[c]
			var pos := Vector3(
				board_center.x + (float(c) - float(cols - 1) / 2.0) * CELL,
				0.0,
				board_center.z + (float(r) - float(rows - 1) / 2.0) * CELL)
			match ch:
				"#":
					floor_xforms.append(_xform(Vector3(CELL, FLOOR_T, CELL), pos + Vector3(0, -FLOOR_T / 2.0, 0)))
					wall_xforms.append(_xform(Vector3(CELL, WALL_H, CELL), pos + Vector3(0, WALL_H / 2.0, 0)))
					_add_box(body, Vector3(CELL, WALL_H, CELL), pos + Vector3(0, WALL_H / 2.0, 0))
				".", "S", "M":
					floor_xforms.append(_xform(Vector3(CELL, FLOOR_T, CELL), pos + Vector3(0, -FLOOR_T / 2.0, 0)))
					_add_box(body, Vector3(CELL, FLOOR_T, CELL), pos + Vector3(0, -FLOOR_T / 2.0, 0))
					if ch == "S":
						spawn = pos + Vector3(0, 0.38, 0)
					elif ch == "M":
						_add_moving_obstacle(pos, r + c)
				"T", "O":
					_add_hole_floor(body, strip_xforms, pos)
					target_positions.append(pos)
					_add_hole_visual(pos, ch == "T", board_id, target_cb, hazard_cb)
				_:
					pass

	_add_box(body, Vector3(cols * CELL + 0.4, 0.2, rows * CELL + 0.4),
			board_center + Vector3(0, -1.75, 0)) # safety catch under holes
	_add_multimesh("Floor", floor_xforms, _wood_floor)
	_add_multimesh("Walls", wall_xforms, _wood_wall)
	_add_multimesh("HoleRim", strip_xforms, _wood_dark)
	_add_frame(board_center, float(cols) * CELL, float(rows) * CELL)

	return {
		"spawn": spawn,
		"targets": target_positions,
		"width": float(cols) * CELL,
		"depth": float(rows) * CELL,
		"board_center": board_center,
		"rows": rows,
		"cols": cols,
	}

func _xform(size: Vector3, pos: Vector3) -> Transform3D:
	return Transform3D(Basis.IDENTITY.scaled(size), pos)

func _add_box(body: StaticBody3D, size: Vector3, pos: Vector3) -> void:
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	cs.transform = Transform3D(Basis.IDENTITY, pos)
	body.add_child(cs)

func _add_multimesh(name: String, transforms: Array[Transform3D], material: Material) -> void:
	if transforms.is_empty() or not Visual.enabled():
		return
	var mesh := BoxMesh.new()
	mesh.size = Vector3.ONE
	var mmi := MultiMeshInstance3D.new()
	mmi.name = name
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = transforms.size()
	for i in range(transforms.size()):
		mm.set_instance_transform(i, transforms[i])
	mmi.multimesh = mm
	mmi.material_override = material
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	add_child(mmi)

func _add_hole_floor(body: StaticBody3D, strips: Array[Transform3D], pos: Vector3) -> void:
	var half := CELL / 2.0
	var gap := HOLE_GAP / 2.0
	var band := half - gap
	# Four rectangular plates leave a real square opening in the board.
	var plates := [
		[Vector3(CELL, FLOOR_T, band), Vector3(pos.x, -FLOOR_T / 2.0, pos.z - gap - band / 2.0)],
		[Vector3(CELL, FLOOR_T, band), Vector3(pos.x, -FLOOR_T / 2.0, pos.z + gap + band / 2.0)],
		[Vector3(band, FLOOR_T, HOLE_GAP), Vector3(pos.x - gap - band / 2.0, -FLOOR_T / 2.0, pos.z)],
		[Vector3(band, FLOOR_T, HOLE_GAP), Vector3(pos.x + gap + band / 2.0, -FLOOR_T / 2.0, pos.z)],
	]
	for plate in plates:
		var size: Vector3 = plate[0]
		var center: Vector3 = plate[1]
		strips.append(_xform(size, center))
		_add_box(body, size, center)

func _add_hole_visual(pos: Vector3, is_target: bool, board_id: int,
		target_cb: Callable, hazard_cb: Callable) -> void:
	if Visual.enabled():
		var shaft := MeshInstance3D.new()
		var cylinder := CylinderMesh.new()
		cylinder.top_radius = HOLE_GAP * 0.52
		cylinder.bottom_radius = HOLE_GAP * 0.52
		cylinder.height = 1.3
		cylinder.radial_segments = 24
		shaft.mesh = cylinder
		shaft.position = pos + Vector3(0, -0.75, 0)
		shaft.material_override = _shaft_mat
		add_child(shaft)

		var torus := MeshInstance3D.new()
		var ring := TorusMesh.new()
		ring.inner_radius = HOLE_GAP * 0.46
		ring.outer_radius = HOLE_GAP * 0.70
		ring.rings = 8
		ring.ring_segments = 32
		torus.mesh = ring
		torus.position = pos + Vector3(0, 0.012, 0)
		torus.material_override = _target_mat if is_target else _hazard_mat
		add_child(torus)

	if is_target:
		var light := OmniLight3D.new()
		light.light_color = Color(0.2, 1.0, 0.75)
		light.light_energy = 1.6
		light.omni_range = 3.2
		light.position = pos + Vector3(0, 0.7, 0)
		add_child(light)

	var area := Area3D.new()
	area.name = "TargetArea" if is_target else "HazardArea"
	area.position = pos + Vector3(0, -0.35, 0)
	area.collision_layer = 0
	area.collision_mask = LAYER_MARBLE
	area.monitoring = true
	var shape := CylinderShape3D.new()
	shape.radius = HOLE_GAP * 0.5
	shape.height = 0.5
	var cs := CollisionShape3D.new()
	cs.shape = shape
	area.add_child(cs)
	if is_target:
		area.body_entered.connect(target_cb.bind(board_id, pos))
	else:
		area.body_entered.connect(hazard_cb.bind(board_id, pos))
	add_child(area)

func _add_moving_obstacle(pos: Vector3, seed_value: int) -> void:
	var obstacle := preload("res://scenes/game/moving_obstacle.tscn").instantiate()
	obstacle.position = pos + Vector3(0, 0.42, 0)
	obstacle.collision_layer = LAYER_OBSTACLE
	obstacle.collision_mask = LAYER_MARBLE
	obstacle.setup(Vector2(0.62, 0.85), 0.85 + float(seed_value % 5) * 0.11,
			seed_value % 2 == 0)
	add_child(obstacle)

func _add_frame(center: Vector3, width: float, depth: float) -> void:
	if not Visual.enabled():
		return
	var frame_h := 0.42
	var frame_t := 0.36
	var specs := [
		[Vector3(width + frame_t * 2, frame_h, frame_t), Vector3(center.x, 0.06, center.z - depth / 2.0 - frame_t / 2.0)],
		[Vector3(width + frame_t * 2, frame_h, frame_t), Vector3(center.x, 0.06, center.z + depth / 2.0 + frame_t / 2.0)],
		[Vector3(frame_t, frame_h, depth), Vector3(center.x - width / 2.0 - frame_t / 2.0, 0.06, center.z)],
		[Vector3(frame_t, frame_h, depth), Vector3(center.x + width / 2.0 + frame_t / 2.0, 0.06, center.z)],
	]
	for spec in specs:
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = spec[0]
		mi.mesh = box
		mi.position = spec[1]
		mi.material_override = _wood_dark
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
	# Brass corner caps.
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var cap := MeshInstance3D.new()
			var sphere := SphereMesh.new()
			sphere.radius = 0.19
			sphere.rings = 8
			sphere.radial_segments = 16
			cap.mesh = sphere
			cap.position = Vector3(center.x + sx * (width / 2.0 + frame_t / 2.0), 0.28,
					center.z + sz * (depth / 2.0 + frame_t / 2.0))
			cap.material_override = _brass
			add_child(cap)

## A solid partition used by dual mode. Extends through walls and frame.
func add_partition(center_x: float, depth: float, width: float) -> void:
	var size := Vector3(width, 2.6, depth)
	var body := StaticBody3D.new()
	body.name = "CenterPartition"
	body.collision_layer = LAYER_STATIC
	var shape := BoxShape3D.new()
	shape.size = size
	var cs := CollisionShape3D.new()
	cs.shape = shape
	body.position = Vector3(center_x, 1.0, 0)
	body.add_child(cs)
	add_child(body)
	if Visual.enabled():
		var mi := MeshInstance3D.new()
		var box := BoxMesh.new()
		box.size = size
		mi.mesh = box
		mi.position = body.position
		mi.material_override = _wood_dark
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		add_child(mi)
		var trim := MeshInstance3D.new()
		var trim_box := BoxMesh.new()
		trim_box.size = Vector3(width + 0.08, 0.1, depth + 0.08)
		trim.mesh = trim_box
		trim.position = Vector3(center_x, 2.32, 0)
		trim.material_override = _brass
		add_child(trim)
