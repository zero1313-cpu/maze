extends BaseGame
## Signature mode: two independent boards sharing one tilt input.
## A full-depth solid partition is placed between them; each marble is
## restricted to its own board by outer walls plus that partition.

const PARTITION_GAP := 1.4
const PARTITION_WIDTH := PARTITION_GAP + 0.4

func build_world() -> void:
	var map_a := level.dual_map_a
	var map_b := level.dual_map_b
	if map_a.is_empty() or map_b.is_empty():
		map_a = level.single_map
		map_b = level.single_map
	var width_a := float(map_a[0].length()) * MazeBuilder.CELL
	var width_b := float(map_b[0].length()) * MazeBuilder.CELL
	var depth_a := float(map_a.size()) * MazeBuilder.CELL
	var depth_b := float(map_b.size()) * MazeBuilder.CELL
	var offset := width_a * 0.5 + PARTITION_GAP * 0.5

	var builder_a := MazeBuilder.new()
	builder_a.name = "MazeBuilder_A"
	world.add_child(builder_a)
	var info_a: Dictionary = builder_a.build(map_a, Vector3(-offset, 0, 0), 0, _on_target, _on_hazard)

	var builder_b := MazeBuilder.new()
	builder_b.name = "MazeBuilder_B"
	world.add_child(builder_b)
	var info_b: Dictionary = builder_b.build(map_b, Vector3(offset, 0, 0), 1, _on_target, _on_hazard)

	builder_a.add_partition(0.0, maxf(depth_a, depth_b) + 1.2, PARTITION_WIDTH)

	_add_marble(0, info_a["spawn"])
	_add_marble(1, info_b["spawn"])
	_frame_camera(width_a + width_b + PARTITION_GAP + 3.0, maxf(depth_a, depth_b) + 3.0, Vector3.ZERO)
	if hud != null:
		hud.set_mode("dual", level.display_name)
		hud.set_gyro_status(GyroController.using_touch_fallback())
