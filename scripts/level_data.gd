class_name LevelData
extends Resource

## Authored labyrinth layout. Maps are ASCII grids:
##   # wooden wall    . floor    S spawn    T target hole
##   O penalty hole   M cell containing a sliding wooden block

@export var display_name: String = "Level"
@export var description: String = ""
@export_range(0, 5) var difficulty: int = 0
@export var single_map: PackedStringArray = PackedStringArray()
@export var dual_map_a: PackedStringArray = PackedStringArray()
@export var dual_map_b: PackedStringArray = PackedStringArray()
@export var three_star_time: float = 30.0
@export var two_star_time: float = 50.0
@export var par_time: float = 70.0

func map_for(mode: String) -> PackedStringArray:
	if mode == &"dual":
		return dual_map_a if dual_map_a.size() > 0 else single_map
	return single_map

func secondary_map() -> PackedStringArray:
	return dual_map_b

func stars_for_time(seconds: float) -> int:
	if seconds <= three_star_time:
		return 3
	if seconds <= two_star_time:
		return 2
	return 1
