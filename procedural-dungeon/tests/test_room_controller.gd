extends "res://tests/test_case.gd"
## RoomController: room states, door locking via the DungeonGrid overlay.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")

var dungeon: Dictionary
var grid: DungeonGrid
var types: Array
var controller
var events: Array


func before_each() -> void:
	dungeon = RoomGridGenerator.generate_dungeon(321, RoomGridGenerator.DEFAULT_CONFIG)
	grid = GridScript.from_dungeon(dungeon)["grid"]
	types = RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(321))
	controller = RoomController.new()
	controller.setup(dungeon, grid, types)
	events = []
	controller.room_entered.connect(func(i: int) -> void: events.append(["entered", i]))
	controller.room_locked.connect(func(i: int) -> void: events.append(["locked", i]))
	controller.room_cleared.connect(func(i: int) -> void: events.append(["cleared", i]))


func _first_room_of(type: int) -> int:
	return types.find(type)


func _center(room_index: int) -> Vector2i:
	var rect: Rect2i = controller.get_room_rect(room_index)
	return rect.position + rect.size / 2


func test_doors_come_from_generator() -> void:
	var total := 0
	for doors in controller.room_doors:
		total += doors.size()
	check_eq(total, dungeon["doors"].size(), "each corridor door belongs to the room it opens into")
	for door in dungeon["doors"]:
		check(controller.room_doors[door["room"]].has(door["cell"]), "door %s listed for its room" % door["cell"])


func test_shared_wall_doors_belong_to_both_rooms() -> void:
	var config: Dictionary = RoomGridGenerator.DEFAULT_CONFIG.duplicate()
	config.erase("corridor_length")
	config.erase("corridor_width")
	var shared: Dictionary = RoomGridGenerator.generate_dungeon(321, config)
	var shared_controller = RoomController.new()
	shared_controller.setup(shared, GridScript.from_dungeon(shared)["grid"],
		RoomTypes.assign_room_types(shared, RoomTypes.room_rng(321)))
	var total := 0
	for doors in shared_controller.room_doors:
		total += doors.size()
	check_eq(total, shared["doors"].size() * 2, "each shared-wall door belongs to two rooms")
	check(shared_controller.corridors.is_empty(), "no corridors without corridor_length")


func test_corridor_cells_join_their_two_rooms() -> void:
	check(not controller.corridors.is_empty(), "default floor has corridors")
	for corridor in controller.corridors:
		var rect: Rect2i = corridor["rect"]
		var middle: Vector2i = rect.position + rect.size / 2
		check(controller.is_corridor(middle), "corridor cell %s" % middle)
		check(not controller.is_door(middle), "corridor floor is not a door")
		check_eq(controller.room_at(middle), -1, "corridor is outside every room")
		check_eq(controller.rooms_of_passage(middle), corridor["rooms"], "corridor joins its rooms")
	check(controller.rooms_of_passage(_center(0)).is_empty(), "room interior is no passage")


func test_combat_lock_closes_only_the_rooms_own_corridor_ends() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.register_enemy(1, room)
	controller.on_player_moved(_center(room))
	for door in dungeon["doors"]:
		check_eq(grid.is_cell_locked(door["cell"]), door["room"] == room,
			"door %s of room %d locked only with its own room" % [door["cell"], door["room"]])


func test_entering_combat_room_locks_its_doors_until_cleared() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	check(room != -1, "fixture needs a combat room")
	controller.register_enemy(1, room)
	controller.register_enemy(2, room)
	controller.on_player_moved(_center(room))

	check_eq(controller.get_state(room), RoomController.State.IN_COMBAT, "state after entering")
	check_eq(controller.get_locked_cells().size(), controller.room_doors[room].size(), "exactly the room's doors lock")
	for door in controller.room_doors[room]:
		check(not grid.is_walkable(door), "locked door %s must block movement" % door)
		check(grid.is_floor(door), "locking must not change generator tile data")
	check(events.has(["locked", room]), "room_locked emitted")

	controller.on_enemy_died(1)
	check_eq(controller.get_state(room), RoomController.State.IN_COMBAT, "one enemy left")
	controller.on_enemy_died(1)
	check_eq(controller.get_living_enemy_count(room), 1, "dying twice counts once")
	controller.on_enemy_died(2)
	check_eq(controller.get_state(room), RoomController.State.CLEARED, "all enemies dead")
	check(controller.get_locked_cells().is_empty(), "doors unlock when cleared")
	for door in controller.room_doors[room]:
		check(grid.is_walkable(door), "door %s walkable again" % door)
	check(events.has(["cleared", room]), "room_cleared emitted")


func test_cleared_room_does_not_relock() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.register_enemy(7, room)
	controller.on_player_moved(_center(room))
	controller.on_enemy_died(7)
	controller.on_player_moved(_center(0))
	controller.register_enemy(8, room)
	controller.on_player_moved(_center(room))
	check_eq(controller.get_state(room), RoomController.State.CLEARED, "cleared stays cleared")
	check(controller.get_locked_cells().is_empty(), "no relock")


func test_peaceful_and_empty_rooms_never_lock() -> void:
	for type in [RoomTypes.Type.START, RoomTypes.Type.TREASURE]:
		var room := _first_room_of(type)
		controller.register_enemy(100 + type, room)
		controller.on_player_moved(_center(room))
		check_eq(controller.get_state(room), RoomController.State.CLEARED, "%s room is cleared on entry" % RoomTypes.type_name(type))
	var empty_combat := -1
	for i in types.size():
		if types[i] == RoomTypes.Type.COMBAT:
			empty_combat = i
	controller.on_player_moved(_center(empty_combat))
	check_eq(controller.get_state(empty_combat), RoomController.State.CLEARED, "combat room with no enemies is cleared")
	check(controller.get_locked_cells().is_empty(), "nothing locked")


func test_door_and_corridor_cells_are_not_rooms() -> void:
	var door: Vector2i = dungeon["doors"][0]["cell"]
	check_eq(controller.room_at(door), -1, "door is not inside a room")
	controller.on_player_moved(door)
	check(events.is_empty(), "standing in a doorway enters no room")


func test_setup_clears_previous_locks() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.register_enemy(1, room)
	controller.on_player_moved(_center(room))
	check(not controller.get_locked_cells().is_empty(), "locked before reset")
	controller.setup(dungeon, grid, types)
	check(controller.get_locked_cells().is_empty(), "setup for a new run clears locks")


func test_bsp_find_doors_returns_cells_touching_rooms() -> void:
	var bsp := DungeonGenerator.generate_dungeon(42, {
		"width": 50, "height": 50, "min_rooms": 4, "max_rooms": 8, "min_room_size": 4, "max_room_size": 8,
	})
	var doors := RoomController.find_doors(bsp)
	check(not doors.is_empty(), "BSP corridors meet rooms somewhere")
	for door in doors:
		var cell: Vector2i = door["cell"]
		var room: Dictionary = bsp["rooms"][door["rooms"][0]]
		var rect := Rect2i(room["position"], room["size"])
		check(not rect.has_point(cell), "door %s is outside the room" % cell)
		check(rect.grow(1).has_point(cell), "door %s touches the room" % cell)
		check_eq(bsp["tiles"][cell.y][cell.x], 1, "door is a floor tile")


func test_rooms_of_door_lists_both_rooms() -> void:
	var door: Dictionary = dungeon["doors"][0]
	check_eq(controller.rooms_of_door(door["cell"]), door["rooms"], "door joins its two rooms")
	check(controller.rooms_of_door(_center(0)).is_empty(), "room interior is not a door")


func test_get_neighbors_matches_generator_graph() -> void:
	for i in dungeon["rooms"].size():
		var expected: Array = dungeon["room_neighbors"][i].duplicate()
		expected.sort()
		check_eq(controller.get_neighbors(i), expected, "neighbours of room %d" % i)


func test_hold_keeps_doors_locked_between_waves() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.hold_room_clear(room)
	controller.hold_room_clear(room)
	check(controller.is_room_clear_held(room), "hold is set")
	controller.register_enemy(1, room)
	controller.on_player_moved(_center(room))
	controller.on_enemy_died(1)
	check_eq(controller.get_state(room), RoomController.State.IN_COMBAT, "wave 1 dead but room held")
	check_eq(controller.get_locked_cells().size(), controller.room_doors[room].size(), "doors stay locked")
	check(not events.has(["cleared", room]), "no room_cleared while held")

	controller.register_enemy(2, room)
	controller.release_room_clear(room)
	check(not controller.is_room_clear_held(room), "one release drops a double hold")
	check_eq(controller.get_state(room), RoomController.State.IN_COMBAT, "wave 2 still alive")
	controller.on_enemy_died(2)
	check_eq(controller.get_state(room), RoomController.State.CLEARED, "cleared after last wave")
	check(controller.get_locked_cells().is_empty(), "doors open after last wave")


func test_release_with_no_enemy_left_clears_at_once() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.hold_room_clear(room)
	controller.register_enemy(1, room)
	controller.on_player_moved(_center(room))
	controller.on_enemy_died(1)
	controller.release_room_clear(room)
	check_eq(controller.get_state(room), RoomController.State.CLEARED, "release clears an empty room")
	check(events.has(["cleared", room]), "room_cleared emitted on release")


func test_held_empty_room_still_locks_on_entry() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.hold_room_clear(room)
	controller.on_player_moved(_center(room))
	check_eq(controller.get_state(room), RoomController.State.IN_COMBAT, "held room with 0 enemies fights")
	check(events.has(["locked", room]), "room_locked emitted")


func test_peaceful_room_ignores_hold() -> void:
	var room := _first_room_of(RoomTypes.Type.TREASURE)
	check(room != -1, "fixture needs a treasure room")
	controller.hold_room_clear(room)
	controller.on_player_moved(_center(room))
	check_eq(controller.get_state(room), RoomController.State.CLEARED, "treasure room stays peaceful")


func test_hold_is_reset_by_setup_and_unlock_all() -> void:
	var room := _first_room_of(RoomTypes.Type.COMBAT)
	controller.hold_room_clear(room)
	controller.unlock_all_rooms()
	check(not controller.is_room_clear_held(room), "unlock_all_rooms drops holds")
	controller.hold_room_clear(room)
	controller.setup(dungeon, grid, types)
	check(not controller.is_room_clear_held(room), "setup drops holds")
	controller.hold_room_clear(-1)
	controller.hold_room_clear(999)
	controller.release_room_clear(999)
	check(not controller.is_room_clear_held(999), "out-of-range index is ignored")
