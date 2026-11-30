extends Node
## Explicitly preload levels so Android exports never depend on runtime
## directory scanning inside the PCK.

const SINGLE_LEVEL_FILES = [
	preload("res://resources/levels/single_0.tres"),
	preload("res://resources/levels/single_1.tres"),
	preload("res://resources/levels/single_2.tres"),
	preload("res://resources/levels/single_3.tres"),
	preload("res://resources/levels/single_4.tres"),
	preload("res://resources/levels/single_5.tres"),
]

const DUAL_LEVEL_FILES = [
	preload("res://resources/levels/dual_0.tres"),
	preload("res://resources/levels/dual_1.tres"),
	preload("res://resources/levels/dual_2.tres"),
	preload("res://resources/levels/dual_3.tres"),
	preload("res://resources/levels/dual_4.tres"),
	preload("res://resources/levels/dual_5.tres"),
]

var single_levels: Array[LevelData] = []
var dual_levels: Array[LevelData] = []

func _ready() -> void:
	reload()

func reload() -> void:
	single_levels.clear()
	dual_levels.clear()
	for resource in SINGLE_LEVEL_FILES:
		if resource is LevelData:
			single_levels.append(resource)
	for resource in DUAL_LEVEL_FILES:
		if resource is LevelData:
			dual_levels.append(resource)

func levels_for(mode: String) -> Array[LevelData]:
	return dual_levels if mode == "dual" else single_levels

func get_level(mode: String, index: int) -> LevelData:
	var list := levels_for(mode)
	if index < 0 or index >= list.size():
		return null
	return list[index]

func level_count(mode: String) -> int:
	return levels_for(mode).size()

func is_unlocked(mode: String, index: int) -> bool:
	return SaveManager.is_unlocked(mode, index)
