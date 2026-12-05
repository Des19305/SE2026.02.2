extends "res://tests/test_case.gd"
## Room type assignment: determinism and a 1000-seed property test on both layouts.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")

const BSP_CONFIG := {
	"width": 50, "height": 50, "min_rooms": 4, "max_rooms": 10, "min_room_size": 4, "max_room_size": 8,
}
const PROPERTY_SEEDS := 1000


func test_same_seed_gives_same_types() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(99, RoomGridGenerator.DEFAULT_CONFIG)
	var a := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(99))
	var b := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(99))
	check_eq(a, b, "room types for the same seed")
	check_eq(a.size(), dungeon["rooms"].size(), "one type per room")


func test_assignment_does_not_modify_dungeon() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(5, RoomGridGenerator.DEFAULT_CONFIG)
	var before := dungeon.duplicate(true)
	RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(5))
	check(dungeon == before, "assign_room_types must not change generator output")


func test_treasure_prefers_dead_end_off_boss_path() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(2024, RoomGridGenerator.DEFAULT_CONFIG)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(2024))
	var treasure := types.find(RoomTypes.Type.TREASURE)
	check(treasure != -1, "room-grid floor always has a treasure room")
	check_eq(dungeon["room_neighbors"][treasure].size(), 1, "treasure room is a dead end")


func test_property_room_grid_types() -> void:
	var bad := 0
	for seed_value in PROPERTY_SEEDS:
		var dungeon := RoomGridGenerator.generate_dungeon(seed_value, RoomGridGenerator.DEFAULT_CONFIG)
		var problems := _type_problems(dungeon, RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value)))
		if not problems.is_empty():
			bad += 1
			if bad <= 5:
				check(false, "room_grid seed %d: %s" % [seed_value, "; ".join(problems)])
	check_eq(bad, 0, "room-grid seeds with invalid room types")


func test_property_bsp_types() -> void:
	var bad := 0
	for seed_value in PROPERTY_SEEDS:
		var dungeon := DungeonGenerator.generate_dungeon(seed_value, BSP_CONFIG)
		if not dungeon["ok"]:
			continue
		var problems := _type_problems(dungeon, RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value)))
		if not problems.is_empty():
			bad += 1
			if bad <= 5:
				check(false, "bsp seed %d: %s" % [seed_value, "; ".join(problems)])
	check_eq(bad, 0, "BSP seeds with invalid room types")


func _type_problems(dungeon: Dictionary, types: Array) -> Array:
	var problems: Array = []
	var rooms: Array = dungeon["rooms"]
	if types.size() != rooms.size():
		return ["%d types for %d rooms" % [types.size(), rooms.size()]]
	if types.count(RoomTypes.Type.START) != 1:
		problems.append("start rooms: %d" % types.count(RoomTypes.Type.START))
	if types.count(RoomTypes.Type.BOSS) != 1:
		problems.append("boss rooms: %d" % types.count(RoomTypes.Type.BOSS))
	var treasures := types.count(RoomTypes.Type.TREASURE)
	if treasures > 1 or (rooms.size() >= 3 and treasures != 1):
		problems.append("treasure rooms: %d" % treasures)
	for i in rooms.size():
		var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
		if rect.has_point(dungeon["start_cell"]) and types[i] != RoomTypes.Type.START:
			problems.append("room %d holds start_cell but is %s" % [i, RoomTypes.type_name(types[i])])
		if rect.has_point(dungeon["boss_cell"]) and types[i] != RoomTypes.Type.BOSS:
			problems.append("room %d holds boss_cell but is %s" % [i, RoomTypes.type_name(types[i])])
	return problems
