extends "res://tests/test_case.gd"
## Multiple floors: the boss of a floor that is not the last opens stairs on
## its cell; the stairs build the next floor from a seed derived from the run
## seed; the boss of the last floor wins the run.

const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")

var main: Main
var records_dir: String


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	if is_instance_valid(main):
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		_remove_dir(records_dir)
	main = null


func _start_main(run_seed: int, config: Dictionary = Main.DEFAULT_RUN_CONFIG) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_floors/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame
	var result: Dictionary = main.start_run(run_seed, config)
	check(bool(result.get("ok", false)), "run %d starts: %s" % [run_seed, result.get("error", "")])
	await tree.process_frame


func _kill_boss() -> void:
	check(is_instance_valid(main.boss), "floor %d has a boss" % main.current_floor)
	if is_instance_valid(main.boss):
		var boss_cell: Vector2i = main.boss.get_cell()
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var adj: Vector2i = boss_cell + dir
			var occupant: Node = main._get_attack_target_at_cell(adj)
			if main.dungeon_grid.is_walkable(adj) and (occupant == null or occupant == main.boss) \
					and main.room_controller.room_at(adj) == main.room_controller.room_at(boss_cell):
				main.player.cell = adj
				main.player.position = main.dungeon_grid.cell_center(adj)
				main.player.facing_direction = boss_cell - adj
				main.player.moved.emit(adj)
				break
		var res: Dictionary = main.combat_manager.resolve_attack(main.player, main.boss, main.boss.get_current_hp())
		check(bool(res.get("ok", false)), "boss hit: %s" % res.get("error", ""))


## Puts the player on the stairs and runs one fixed tick (the tick takes them).
func _take_stairs() -> void:
	var stairs: Vector2i = main.get_staircase_cell()
	check(stairs.x >= 0, "stairs are open")
	main.player.cell = stairs
	main.player.position = main.dungeon_grid.cell_center(stairs)
	main.player.moved.emit(stairs)
	main.advance_fixed_tick()


func test_floor_seed_is_run_seed_on_floor_one_and_derived_after() -> void:
	for run_seed in [0, 42, 1000, SeedUtils.MAX_SEED]:
		check_eq(SeedUtils.floor_seed(run_seed, 1), run_seed, "floor 1 keeps the run seed")
		var second := SeedUtils.floor_seed(run_seed, 2)
		var third := SeedUtils.floor_seed(run_seed, 3)
		check(SeedUtils.is_valid_seed(second) and SeedUtils.is_valid_seed(third), "floor seeds are valid seeds")
		check(second != run_seed and third != run_seed and second != third, "each floor gets its own seed")
		check_eq(SeedUtils.floor_seed(run_seed, 2), second, "floor seed is deterministic")
	check(SeedUtils.floor_seed(42, 2) != SeedUtils.floor_seed(43, 2), "different runs get different floors")


func test_default_config_is_generator_default_plus_three_floors() -> void:
	for key in RoomGridGenerator.DEFAULT_CONFIG:
		check_eq(Main.DEFAULT_RUN_CONFIG.get(key), RoomGridGenerator.DEFAULT_CONFIG[key], "same %s as the generator" % key)
	check_eq(Main.DEFAULT_RUN_CONFIG["floors"], 3, "default run has 3 floors")
	check_eq(RunConfigValidator.validate(1, Main.DEFAULT_RUN_CONFIG), "", "default config is valid")


func test_validator_checks_floors() -> void:
	for bad in [0, 10, "3", 2.0]:
		var config: Dictionary = Main.DEFAULT_RUN_CONFIG.duplicate()
		config["floors"] = bad
		check(RunConfigValidator.validate(1, config) != "", "floors = %s is rejected" % str(bad))
	var no_floors: Dictionary = Main.DEFAULT_RUN_CONFIG.duplicate()
	no_floors.erase("floors")
	check_eq(RunConfigValidator.validate(1, no_floors), "", "floors is optional")
	check_eq(RunManagerScript.floor_count_of(no_floors), 1, "missing floors means one floor (old records)")


func test_floor_config_adds_one_room_per_floor() -> void:
	var base: Dictionary = Main.DEFAULT_RUN_CONFIG
	check_eq(RunManagerScript.floor_config(base, 1), base, "floor 1 uses the run config")
	var third: Dictionary = RunManagerScript.floor_config(base, 3)
	check_eq(third["min_rooms"], base["min_rooms"] + 2, "floor 3 min_rooms")
	check_eq(third["max_rooms"], base["max_rooms"] + 2, "floor 3 max_rooms")
	var huge: Dictionary = RunManagerScript.floor_config(base, 30)
	check(huge["max_rooms"] <= base["grid_cols"] * base["grid_rows"], "rooms stay within the grid")
	check(huge["min_rooms"] <= huge["max_rooms"], "min_rooms never exceeds max_rooms")


func test_start_rejects_seed_when_later_floor_cannot_generate() -> void:
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.duplicate()
	config["floors"] = 2
	config["max_attempts"] = 1
	var run_seed := 7
	check(RoomGridGenerator.generate_dungeon(run_seed, config)["ok"], "floor 1 is valid")
	var next_config := RunManagerScript.floor_config(config, 2)
	check(not RoomGridGenerator.generate_dungeon(SeedUtils.floor_seed(run_seed, 2), next_config)["ok"],
		"floor 2 cannot be generated with this seed and attempt limit")

	var manager := RunManagerScript.new()
	var dir := "user://test_floor_preflight/%d" % Time.get_ticks_usec()
	manager.records_dir = dir
	var starts: Array[int] = []
	manager.run_started.connect(func(seed: int, _dungeon: Dictionary) -> void: starts.append(seed))
	var result := manager.start_new_run(run_seed, config)
	check(not result["ok"], "reject the whole run before playing floor 1")
	check(str(result["error"]).contains("Floor 2"), "error identifies the failing floor")
	check(starts.is_empty(), "do not emit run_started")
	check(manager.current_run.is_empty(), "do not start a run")
	check(not DirAccess.dir_exists_absolute(dir), "do not write a run record")
	manager.free()
	_remove_dir(dir)


func test_failed_descent_ends_run_with_floor_error() -> void:
	await _start_main(42)
	main.set_process(false)
	_kill_boss()
	# Simulate a generation failure after a valid run has already started.
	main.run_manager.current_run["config"]["grid_cols"] = 2
	var result := main.descend_stairs()
	check(not result["ok"], "the next floor failed to generate")
	var saved: Dictionary = main.run_manager.last_run
	check_eq(saved.get("won"), false, "a failed descent must never record a victory")
	check(str(saved.get("reason", "")).contains("Floor 2"), "result identifies the failing floor")
	check(str(saved.get("reason", "")).contains(str(result["error"])), "result explains the generation failure")
	check(main.run_manager.current_run.is_empty(), "failed descent ends the run")
	check(main.result_popup.visible, "failed descent shows the result")
	check_eq(main.get_staircase_cell(), Vector2i(-1, -1), "failed stairs are removed")


func test_non_final_boss_opens_stairs_instead_of_winning() -> void:
	await _start_main(42)
	var ended: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended.append([won, reason]))
	check_eq(main.current_floor, 1, "run starts on floor 1")
	check_eq(main.floor_count, 3, "default run has 3 floors")
	check_eq(main.hud.get_floor_text(), "Floor 1/3", "HUD shows the floor")
	var boss_cell: Vector2i = main.boss.get_cell()
	_kill_boss()
	check(ended.is_empty(), "floor 1 boss does not end the run")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "run goes on")
	check_eq(main.get_staircase_cell(), boss_cell, "stairs open on the boss cell")
	check(main.room_controller.get_locked_cells().is_empty(), "doors unlock after the boss")


func test_stairs_build_next_floor_and_keep_progress() -> void:
	await _start_main(42)
	var floor_events: Array = []
	main.floor_changed.connect(func(f: int, n: int) -> void: floor_events.append([f, n]))
	var floor_one_rooms: Array = main.room_controller.rooms.duplicate()
	main.player.add_run_boon("attack_damage", 3)
	main.room_reward_manager.add_coins(7)
	main.player.take_damage(40, null)
	var hp_before: int = main.player.get_current_hp()
	var damage_before: int = main.player.get_attack_damage()
	_kill_boss()
	main.player.set_facing_direction(Vector2i.UP)
	var tick_before: int = main.get_fixed_tick_count()
	_take_stairs()
	check_eq(main.current_floor, 2, "stairs lead to floor 2")
	check_eq(main.run_manager.current_floor, 2, "RunManager tracks the floor")
	check_eq(main.run_manager.current_run.get("floor", 0), 2, "record stores the floor")
	check_eq(floor_events, [[2, 3]], "floor_changed fires once")
	check_eq(main.get_fixed_tick_count(), tick_before + 1, "tick timeline continues (replay stays aligned)")
	check_eq(main.get_staircase_cell(), Vector2i(-1, -1), "new floor starts without stairs")
	check(main.room_controller.rooms != floor_one_rooms, "floor 2 has another layout")
	check_eq(main.player.cell, main.dungeon_grid.start_cell, "player starts on the new start cell")
	check_eq(main.player.facing_direction, Vector2i.UP, "facing direction carries over to the next floor")
	check_eq(main.player.get_aim_direction(), Vector2i.UP, "aim falls back to that direction on the new floor")
	check_eq(main.player.get_attack_damage(), damage_before, "run boons carry over")
	check_eq(main.room_reward_manager.coins, 17, "coins and ten boss coins carry over")
	check(main.player.get_current_hp() >= hp_before, "player heals on the stairs")
	check_eq(main.boss.get_max_hp(), 1625, "floor 2 boss has 1625 effective HP")
	check_eq(main.hud.get_floor_text(), "Floor 2/3", "HUD shows floor 2")


func test_seed_1_floor_2_clears_with_crypt_enemies() -> void:
	# This floor-2 seed exercises the crypt roster and clears both combat waves.
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config["corridor_length"] = 4
	config.erase("variable_room_shapes")
	config["shop_rooms"] = false
	await _start_main(1, config)
	main.set_process(false)
	_kill_boss()
	_take_stairs()
	await (Engine.get_main_loop() as SceneTree).process_frame
	var room := 1
	var start := Vector2i(45, 20)
	check_eq(main.room_controller.room_at(start), room, "seed 1 floor 2 combat room")
	main.player._max_hp = 10000
	main.player._current_hp = 10000
	main.player.cell = start
	main.player.position = main.dungeon_grid.cell_center(start)
	main.player.facing_direction = Vector2i.DOWN
	main.player.set_auto_target_enabled(true)
	main.player.moved.emit(start)
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.IN_COMBAT, "room locks")
	main.dungeon_renderer.set_view(Rect2i(0, 0, 1, 1), false)
	var saw_crypt_enemy := false
	for wave in [1, 2]:
		for _tick in 600:
			main.set_tick_input(Vector2i.ZERO, true)
			main.advance_fixed_tick()
			for enemy in main._enemies_by_room.get(room, []):
				if enemy.get_archetype() in [Enemy.Archetype.CRYPT_GUARD, Enemy.Archetype.BONE_ARCHER]:
					saw_crypt_enemy = true
			if main.room_controller.get_living_enemy_count(room) == 0:
				break
			if int(main._wave_states_by_room[room]["phase"]) > wave:
				break
		if wave == 1:
			check_eq(main._wave_states_by_room[room]["phase"], 2, "first wave clears within its tick budget")
	check(saw_crypt_enemy, "the seed spawns a floor-specific crypt enemy")
	check_eq(main.room_controller.get_living_enemy_count(room), 0, "floor 2 enemies can be defeated")
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.CLEARED, "room clears")
	check(main.room_controller.get_locked_cells().is_empty(), "doors open")


func test_seed_1_floor_2_clears_after_rusher_charges_through_enemy() -> void:
	# A seed, room and entry cell where a Rusher charges through another enemy.
	# Found by scanning seeds; scan again when GAMEPLAY_VERSION changes the waves.
	# Floor 2 in the shipped roster has crypt enemies; restore the old enemy pool only for this regression.
	var roster: Dictionary = FloorRoster.FLOORS.duplicate(true)
	roster[2]["enemies"] = FloorRoster.DEFAULT["enemies"]
	FloorRoster.floors = roster
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config["corridor_length"] = 4
	config.erase("variable_room_shapes")
	config["shop_rooms"] = false
	await _start_main(1, config)
	main.set_process(false)
	_kill_boss()
	_take_stairs()
	await (Engine.get_main_loop() as SceneTree).process_frame
	var room := 5
	var start := Vector2i(21, 47)
	check_eq(main.room_controller.room_at(start), room, "seed 1 floor 2 combat room")
	main.player._max_hp = 10000
	main.player._current_hp = 10000
	main.player.cell = start
	main.player.position = main.dungeon_grid.cell_center(start)
	main.player.facing_direction = Vector2i.DOWN
	main.player.set_auto_target_enabled(true)
	main.player.moved.emit(start)
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.IN_COMBAT, "room locks")
	main.dungeon_renderer.set_view(Rect2i(0, 0, 1, 1), false)
	var saw_overlap := false
	for wave in [1, 2]:
		for _tick in 600:
			main.set_tick_input(Vector2i.ZERO, true)
			main.advance_fixed_tick()
			for enemy in main._enemies_by_room.get(room, []):
				if enemy._rusher_overlapping:
					saw_overlap = true
			if main.room_controller.get_living_enemy_count(room) == 0:
				break
			if int(main._wave_states_by_room[room]["phase"]) > wave:
				break
		if wave == 1:
			check_eq(main._wave_states_by_room[room]["phase"], 2, "first wave clears within its tick budget")
	check(saw_overlap, "the seed reproduces a charge through another enemy")
	check_eq(main.room_controller.get_living_enemy_count(room), 0, "the overlapping Rusher can be defeated")
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.CLEARED, "room clears")
	check(main.room_controller.get_locked_cells().is_empty(), "doors open")


func test_room_rejects_wrong_spawn_room_and_clears_when_enemies_are_removed() -> void:
	await _start_main(42)
	main.set_process(false)
	var room := main.room_types.find(Main.RoomTypesScript.Type.COMBAT)
	var start_room: int = main.room_controller.get_current_room()
	var foreign_cell: Vector2i = main.room_controller.get_room_rect(start_room).position
	var outside := main._spawn_enemy_for_archetype(foreign_cell, 20, Enemy.Archetype.RUSHER, room)
	check_eq(outside.get("error", ""), "cell_outside_spawn_room", "a room cannot count a foreign spawn")
	var entry: Vector2i = main.room_controller.get_room_rect(room).position
	while main._get_attack_target_at_cell(entry) != null:
		entry.x += 1
	main.player.cell = entry
	main.player.position = main.dungeon_grid.cell_center(entry)
	main.player.moved.emit(entry)
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.IN_COMBAT, "room locks")
	var tree := Engine.get_main_loop() as SceneTree
	for wave in [1, 2]:
		var enemies: Array = main._enemies_by_room.get(room, []).duplicate()
		check(not enemies.is_empty(), "wave %d has enemies to remove" % wave)
		for enemy in enemies:
			enemy.queue_free()
		await tree.process_frame
		await tree.process_frame
		if wave == 1:
			check_eq(main.room_controller.get_state(room), RoomControllerScript.State.IN_COMBAT,
				"the first wave's removal starts the next wave without opening the doors")
	check_eq(main.room_controller.get_living_enemy_count(room), 0, "removed enemies leave the count")
	check_eq(main.room_controller.get_state(room), RoomControllerScript.State.CLEARED, "no ghost enemies block the door")


func test_repeated_floors_release_old_room_controllers_and_nodes() -> void:
	await _start_main(42)
	main.set_process(false)
	var tree := Engine.get_main_loop() as SceneTree
	var initial_nodes := tree.get_node_count()
	var initial_orphans := Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT)
	for _run in 3:
		for _floor in 2:
			var old_controller: WeakRef = weakref(main.room_controller)
			_kill_boss()
			_take_stairs()
			await tree.process_frame
			check(old_controller.get_ref() == null, "the previous floor controller is freed")
		var last_controller: WeakRef = weakref(main.room_controller)
		check(main.start_run_with_seed(42)["ok"], "restart with the same seed")
		await tree.process_frame
		check(last_controller.get_ref() == null, "the last floor controller is freed on restart")
		check_eq(tree.get_node_count(), initial_nodes, "restarting the same floor keeps the node count")
		check_eq(Performance.get_monitor(Performance.OBJECT_ORPHAN_NODE_COUNT), initial_orphans, "no new orphan nodes")
		check_eq(main.room_controller.room_cleared.get_connections().size(), 3, "one connection per listener")


func test_play_time_carries_to_the_next_floor() -> void:
	await _start_main(42)
	main.play_time_seconds = 123.4
	_kill_boss()
	_take_stairs()
	check_eq(main.current_floor, 2, "stairs reach floor 2")
	check(is_equal_approx(
		main.get_play_time_seconds(),
		123.4 + Main.FIXED_TICK_SECONDS
	), "Floor transition preserves play time and advances the stairs fixed tick")


func test_floors_are_reproducible_from_the_run_seed() -> void:
	await _start_main(777)
	_kill_boss()
	_take_stairs()
	var first_rooms: Array = main.room_controller.rooms.duplicate(true)
	var first_boss: Vector2i = main.boss.get_cell()
	main.run_manager.end_run(false, "test restart")
	main.start_run(777, Main.DEFAULT_RUN_CONFIG)
	_kill_boss()
	_take_stairs()
	check_eq(main.room_controller.rooms, first_rooms, "same seed gives the same floor 2")
	check_eq(main.boss.get_cell(), first_boss, "same boss cell on floor 2")


func test_new_run_and_replay_reset_facing_and_first_shot() -> void:
	await _start_main(42)
	main.set_process(false)
	main.player.auto_target_enabled = false
	var shots: Array[Vector2i] = []
	main.player.projectile_fired.connect(
		func(_projectile: Node, direction: Vector2i) -> void: shots.append(direction)
	)
	main.player.set_facing_direction(Vector2i.LEFT)
	main.player.update_aim()
	main.run_manager.end_run(false, "test restart")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "start a new run")
	check_eq(main.player.facing_direction, Vector2i.DOWN, "new run resets facing")
	check_eq(main.player.get_aim_direction(), Vector2i.DOWN, "new run resets aim")
	main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_tick()
	main.player.set_facing_direction(Vector2i.RIGHT)
	main.player.update_aim()
	main.run_manager.end_run(false, "test replay")

	check(main.replay_last_run()["ok"], "replay the recorded attack")
	check_eq(main.player.facing_direction, Vector2i.DOWN, "replay resets facing")
	check_eq(main.player.get_aim_direction(), Vector2i.DOWN, "replay resets aim")
	main.advance_fixed_tick()
	check_eq(shots, [Vector2i.DOWN, Vector2i.DOWN], "same first attack fires down in live play and replay")


func test_last_floor_boss_wins_the_run() -> void:
	await _start_main(42)
	var ended: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended.append([won, reason]))
	for _floor in 2:
		_kill_boss()
		_take_stairs()
	check_eq(main.current_floor, 3, "reached floor 3")
	check(main.is_last_floor(), "floor 3 is the last")
	_kill_boss()
	check_eq(ended, [[true, "boss defeated"]], "last boss wins the run")
	check_eq(main.get_staircase_cell(), Vector2i(-1, -1), "no stairs after the last boss")
	check_eq(main.run_manager.last_run.get("floor", 0), 3, "record keeps the floor reached")


func test_one_floor_config_still_wins_on_first_boss() -> void:
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.duplicate()
	config.erase("floors")
	await _start_main(42, config)
	var ended: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended.append([won, reason]))
	check_eq(main.hud.get_floor_text(), "", "one-floor runs show no floor counter")
	_kill_boss()
	check_eq(ended, [[true, "boss defeated"]], "configs without floors keep the old one-floor run")


func test_player_death_on_floor_two_loses() -> void:
	await _start_main(42)
	_kill_boss()
	_take_stairs()
	var ended: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended.append([won, reason]))
	main._on_player_died(null)
	check_eq(ended, [[false, "player died"]], "dying on floor 2 ends the run as a defeat")


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func test_floor_tutorial_icons_are_drawn_on_floor_one_start_room_only() -> void:
	await _start_main(42)
	var tutorial: Node2D = main.floor_tutorial
	check(is_instance_valid(tutorial), "floor 1 has the floor tutorial")
	if is_instance_valid(tutorial):
		check(tutorial.get_parent() == main.dungeon_renderer, "tutorial is drawn in the world, on the floor")
		var icons: PackedStringArray = tutorial.get_icons()
		for id in ["move", "attack", "dash"]:
			check(id in icons, "tutorial shows the %s icon: %s" % [id, icons])
		var start_room: int = main.room_controller.room_at(main.player.cell)
		for entry in tutorial.placed:
			var world: Vector2 = tutorial.position + entry[1]
			var cell := Vector2i(floor(world.x / DungeonGrid.CELL_SIZE), floor(world.y / DungeonGrid.CELL_SIZE))
			check(main.dungeon_grid.is_walkable(cell), "%s icon is drawn on floor" % entry[0])
			check_eq(main.room_controller.room_at(cell), start_room, "%s icon is in the start room" % entry[0])
			check(world.y >= tutorial.position.y + DungeonGrid.CELL_SIZE, "%s icon is a cell below the y-sort anchor" % entry[0])
	_kill_boss()
	_take_stairs()
	check_eq(main.current_floor, 2, "reached floor 2")
	check(not is_instance_valid(main.floor_tutorial), "floor 2 has no floor tutorial")
