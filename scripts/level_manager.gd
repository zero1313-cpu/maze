extends Node
## Discovers and sorts authored LevelData resources from resources/levels.

var single_levels: Array[LevelData] = []
var dual_levels: Array[LevelData] = []

func _ready() -> void:
	reload()

func reload() -> void:
	single_levels.clear()
	dual_levels.clear()
	var dir := DirAccess.open("res://resources/levels")
	if dir == null:
		push_error("Level resource directory missing")
		return
	var files: Array[String] = []
	for f in dir.get_files():
		if f.ends_with(".tres"):
			files.append(f)
	files.sort()
	for f in files:
		var res: Resource = load("res://resources/levels/" + f)
		if res is LevelData:
			if f.begins_with("dual_"):
				dual_levels.append(res)
			else:
				single_levels.append(res)

func levels_for(mode: String) -> Array[LevelData]:
	return dual_levels if mode == &"dual" else single_levels

func get_level(mode: String, index: int) -> LevelData:
	var list := levels_for(mode)
	if index < 0 or index >= list.size():
		return null
	return list[index]

func level_count(mode: String) -> int:
	return levels_for(mode).size()

func is_unlocked(mode: String, index: int) -> bool:
	return SaveManager.is_unlocked(mode, index)
