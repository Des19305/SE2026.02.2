extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const MinimapScript := preload("res://scenes/ui/minimap.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")

var controller: RoomController
var minimap: MinimapScript
var room_types: Array


func before_each() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(321, RoomGridGenerator.DEFAULT_CONFIG)
	var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]
	room_types = RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(321))
	controller = RoomController.new()
	controller.setup(dungeon, grid, room_types)
	minimap = MinimapScript.new()
	minimap.setup(controller, Vector2i(grid.width, grid.height))


func after_each() -> void:
	minimap.free()


func test_unvisited_rooms_are_hidden_even_after_unlocking_the_floor() -> void:
	check(minimap.get_room_display_states().is_empty(), "all rooms start hidden")
	controller.on_player_moved(controller.grid.start_cell)
	controller.unlock_all_rooms()
	var rooms := minimap.get_room_display_states()
	check_eq(rooms.size(), 1, "unlocking does not reveal unexplored rooms or the boss")
	if rooms.size() == 1:
		check_eq(rooms[0]["type"], RoomTypes.Type.START, "only the visited start room is shown")


func test_entering_and_clearing_combat_updates_the_display() -> void:
	var start_room := room_types.find(RoomTypes.Type.START)
	var combat_room := room_types.find(RoomTypes.Type.COMBAT)
	controller.register_enemy(1, combat_room)
	controller.on_player_moved(controller.grid.start_cell)
	check(_room_state(start_room).get("is_current", false), "start room is highlighted on entry")

	var combat_rect := controller.get_room_rect(combat_room)
	controller.on_player_moved(combat_rect.position)
	var state := _room_state(combat_room)
	check_eq(state.get("type"), RoomTypes.Type.COMBAT, "visited combat room shows its type")
	check_eq(state.get("rect"), combat_rect, "visited room shows its tile bounds")
	check_eq(state.get("state"), RoomController.State.IN_COMBAT, "combat is still in progress")
	check_eq(state.get("is_current"), true, "entered room is highlighted")
	check_eq(_room_state(start_room).get("is_current"), false, "previous room loses its highlight")

	controller.on_enemy_died(1)
	check_eq(_room_state(combat_room).get("state"), RoomController.State.CLEARED, "cleared room is marked")


func test_m_key_toggles_the_minimap_only_during_room_grid_runs() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	var records_dir := "user://test_minimap_%d" % Time.get_ticks_usec()
	main.records_dir = records_dir
	tree.root.add_child(main)

	check(main.minimap.get_parent() == main.ui_layer, "minimap is under the UI layer")
	check(main.minimap.visible, "room-grid startup shows the minimap")
	check_eq(main.minimap.get_room_display_states().size(), 1, "startup reveals the start room")
	var event := InputEventKey.new()
	event.keycode = KEY_M
	event.physical_keycode = KEY_M
	event.pressed = true
	tree.root.push_input(event)
	check(not main.minimap.visible, "M hides the minimap")
	event.echo = true
	tree.root.push_input(event)
	check(not main.minimap.visible, "holding M leaves the minimap hidden")
	event.echo = false
	event.pressed = false
	tree.root.push_input(event)
	check(not main.minimap.visible, "releasing M leaves the minimap hidden")
	event.pressed = true
	tree.root.push_input(event)
	check(main.minimap.visible, "pressing M again shows the minimap")

	main.run_manager.end_run(false, "switch layout")
	var result := main.start_run(42, Main.STARTUP_RUN_CONFIG)
	check(result["ok"], "BSP run should start: %s" % result["error"])
	check(not main.minimap.visible, "minimap is hidden during BSP runs")
	tree.root.push_input(event)
	check(not main.minimap.visible, "M leaves the minimap hidden during BSP runs")

	main.free()
	var dir := DirAccess.open(records_dir)
	if dir != null:
		for file_name in dir.get_files():
			dir.remove(file_name)
		DirAccess.remove_absolute(records_dir)


func _room_state(room_index: int) -> Dictionary:
	for room in minimap.get_room_display_states():
		if room["room_index"] == room_index:
			return room
	return {}
