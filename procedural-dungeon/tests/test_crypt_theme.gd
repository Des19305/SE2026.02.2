extends "res://tests/test_case.gd"
## Floor 2 looks like a crypt. The look must never leak into other floors or gameplay.

const MainScene := preload("res://main.tscn")

var main: Main


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	await _close()


func _close() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null


func _start(run_seed: int) -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_crypt_theme/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)
	check(main.start_run(run_seed, config)["ok"], "run starts")


func _check_look(label: String, crypt: bool) -> void:
	var renderer := main.dungeon_renderer
	check_eq(renderer.theme, "crypt" if crypt else "default", label + " theme")
	check_eq(RenderingServer.get_default_clear_color(), DungeonRenderer.THEMES[renderer.theme]["void"], label + " void")
	var found := renderer._terrain.find_children("*", "CryptAmbience", true, false)
	check_eq(found.size(), 1 if crypt else 0, label + " ambience nodes")


func test_only_floor_two_is_a_crypt() -> void:
	_start(42)
	_check_look("floor 1", false)
	check(main.run_manager.start_next_floor()["ok"], "go to floor 2")
	_check_look("floor 2", true)
	check(main.run_manager.start_next_floor()["ok"], "go to floor 3")
	_check_look("floor 3", false)


func test_new_run_from_floor_two_goes_back_to_normal() -> void:
	_start(42)
	main.run_manager.start_next_floor()
	_check_look("floor 2", true)
	check(main.start_run_with_seed(7)["ok"], "new run")
	_check_look("new run", false)
	main.run_manager.start_next_floor()
	await _close()
	check_eq(RenderingServer.get_default_clear_color(), DungeonRenderer.VOID_COLOR, "closing the game resets the void colour")


func test_torches_hang_on_free_north_walls_in_every_room() -> void:
	for run_seed in [1, 42, 777, 9001]:
		_start(run_seed)
		main.run_manager.start_next_floor()
		var grid := main.dungeon_grid
		var rooms = main.room_controller
		var torches: Dictionary = CryptAmbience.pick_torch_cells(grid, rooms)
		check_eq(CryptAmbience.pick_torch_cells(grid, rooms), torches, "same map, same torches")
		var lit := {}
		for cell: Vector2i in torches:
			lit[torches[cell]] = true
			check(not grid.is_floor(cell) and grid.is_floor(cell + Vector2i.DOWN), "seed %d: %s is a north wall" % [run_seed, cell])
			for corridor in rooms.corridors:
				var passage: Rect2i = corridor["rect"]
				check(not passage.has_point(cell + Vector2i.LEFT) and not passage.has_point(cell + Vector2i.RIGHT),
					"seed %d: %s is not a door frame" % [run_seed, cell])
		check_eq(lit.size(), rooms.rooms.size(), "seed %d: every room has a torch" % run_seed)
		await _close()


func test_ambience_sits_under_actors_and_fog() -> void:
	_start(42)
	main.run_manager.start_next_floor()
	var renderer := main.dungeon_renderer
	var ambience := renderer._ambience
	check_eq(ambience.get_parent(), renderer._terrain, "part of the terrain")
	check(renderer._terrain.z_index < main.player.z_index, "mist is under the player")
	check(renderer._terrain.z_index + CryptAmbience.MOTE_Z < renderer._fog.z_index, "motes are under the fog")
	main.dungeon_renderer.set_reduced_motion(true)
	var before := ambience._time
	ambience._process(1.0)
	check_eq(ambience._time, before, "reduced motion freezes the ambience")


func _play_floor_two(run_seed: int) -> Array:
	_start(run_seed)
	main.run_manager.start_next_floor()
	for room_index in main.room_types.size():
		if main._is_wave_combat_room(room_index):
			var rect: Rect2i = main.room_controller.get_room_rect(room_index)
			for cell in _cells(rect):
				if main.dungeon_grid.is_walkable(cell):
					main.player.cell = cell
					main.player.position = main.dungeon_grid.cell_center(cell)
					main.player.moved.emit(cell)
					break
			break
	var log: Array = []
	for tick in 240:
		main.advance_fixed_tick()
		main.dungeon_renderer._process(1.0 / 60.0)
		if tick % 20 == 0:
			log.append([main.player.get_current_hp(), main.player.cell])
			for room_enemies in main._enemies_by_room.values():
				for enemy in room_enemies:
					if is_instance_valid(enemy):
						log.append([enemy.get_cell(), enemy.get_current_hp(), int(enemy.get_archetype())])
	return log


func _cells(rect: Rect2i) -> Array:
	var cells := []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			cells.append(Vector2i(x, y))
	return cells


func test_look_does_not_change_the_fight() -> void:
	var with_crypt := _play_floor_two(42)
	check_eq(main.dungeon_renderer.theme, "crypt", "first run used the crypt")
	await _close()
	# Keep the same Floor 2 boss/roster and switch only the visual theme to "default".
	var plain_row: Dictionary = FloorRoster.FLOORS[2].duplicate()
	plain_row["theme"] = "default"
	FloorRoster.floors = {2: plain_row}
	var plain := _play_floor_two(42)
	check_eq(main.dungeon_renderer.theme, "default", "second run did not")
	check(with_crypt.size() > 24, "enemies took part")
	check_eq(with_crypt, plain, "same fight tick by tick")
