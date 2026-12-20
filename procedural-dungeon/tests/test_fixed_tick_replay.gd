extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const RunRecordRepository := preload("res://scripts/run_management/run_record_repository.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")

var main: Main
var records_dir: String


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_fixed_tick_replay/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame


func after_each() -> void:
	if is_instance_valid(main):
		main.queue_free()
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame
	_remove_dir(records_dir)
	main = null


func test_t_toggles_a_dummy_in_a_live_debug_run() -> void:
	var target_cell := _face_open_cell()
	_press_test_target_key()
	var target := main._get_attack_target_at_cell(target_cell)
	if OS.is_debug_build():
		check(target is CombatDummy, "T should spawn a CombatDummy in a live debug run")
		_press_test_target_key()
		check_eq(main._get_attack_target_at_cell(target_cell), null, "T should unregister the dummy")
		check(is_instance_valid(target) and target.is_queued_for_deletion(), "T should free the dummy")
	else:
		check_eq(target, null, "T should leave the cell empty in a release build")


func test_t_preserves_enemies_and_boss() -> void:
	var target_cell := _face_open_cell()
	var spawn := main.spawn_enemy(target_cell)
	check(spawn.get("ok", false), "fixture should spawn a real enemy")
	if not spawn.get("ok", false):
		return
	var enemy: Enemy = spawn["enemy"]
	var room_index: int = main.room_controller.room_at(target_cell)
	var living_count: int = main.room_controller.get_living_enemy_count(room_index)
	_press_test_target_key()
	check_eq(main._get_attack_target_at_cell(target_cell), enemy, "T should keep the enemy registered")
	check(enemy.is_alive() and not enemy.is_queued_for_deletion(), "T should leave the enemy alive")
	check_eq(main.room_controller.get_living_enemy_count(room_index), living_count,
		"T should preserve the room's living enemy count")

	var boss_cell: Vector2i = main.boss.get_cell()
	main.player.cell = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	main.player.facing_direction = boss_cell - main.player.cell
	var boss: Boss = main.boss
	_press_test_target_key()
	check_eq(main._get_attack_target_at_cell(boss_cell), boss, "T should keep the boss targetable")
	check(boss.is_alive() and not boss.is_queued_for_deletion(), "T should leave the boss alive")
	check_eq(main.run_manager.current_run.get("status"), "in_progress", "T should leave the run active")


func test_t_is_ignored_during_replay() -> void:
	var target_cell := _face_open_cell()
	var dummy := main.spawn_test_target(target_cell)
	main.set_replay_input_sequence([])
	_press_test_target_key()
	check_eq(main._get_attack_target_at_cell(target_cell), dummy, "T should preserve a dummy during replay")
	check(is_instance_valid(dummy) and not dummy.is_queued_for_deletion(),
		"replay should leave the dummy alive")


func test_t_is_ignored_without_an_active_run() -> void:
	var target_cell := _face_open_cell()
	check(main.run_manager.end_run(false, "test")["ok"], "fixture should end the run")
	_press_test_target_key()
	check_eq(main._get_attack_target_at_cell(target_cell), null, "T should be ignored after the run ends")


func _face_open_cell() -> Vector2i:
	var target_cell := _find_adjacent_walkable(main.dungeon_grid, main.player.cell)
	main.player.facing_direction = target_cell - main.player.cell
	return target_cell


func _press_test_target_key() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_T
	event.pressed = true
	main._unhandled_input(event)


func test_fixed_tick_accumulator_consumes_ticks_and_preserves_remainder() -> void:
	main._process(Main.FIXED_TICK_SECONDS * 1.5)
	check_eq(main.tick_counter, 1, "one fixed tick consumes 1.5 tick delta")
	check(main._tick_accumulator >= Main.FIXED_TICK_SECONDS * 0.49,
		"remaining accumulator time must be preserved")

	main._process(Main.FIXED_TICK_SECONDS * 0.5)
	check_eq(main.tick_counter, 2, "preserved remainder reaches the next fixed tick")


func test_live_attack_hold_respects_fixed_tick_cooldown() -> void:
	var fired: Array = []
	main.player.projectile_fired.connect(func(projectile: Node, _direction: Vector2i) -> void:
		fired.append(projectile)
	)
	main.clear_tick_input()

	Input.action_press("attack")
	main.advance_fixed_tick()
	check_eq(fired.size(), 1, "Holding attack fires on the first live fixed tick")

	main.advance_fixed_tick()
	check_eq(fired.size(), 1, "Holding attack does not fire again while cooldown is active")

	main.player._attack_cooldown = 0.0
	main.advance_fixed_tick()
	check_eq(fired.size(), 2, "Holding attack fires again after cooldown expires")

	Input.action_release("attack")


func test_fixed_tick_catch_up_budget_does_not_drop_elapsed_ticks() -> void:
	main._process(1.0)
	check_eq(main.tick_counter, Main.MAX_FIXED_STEPS_PER_FRAME,
		"bounded catch-up processes only the configured frame budget")
	check(main._tick_accumulator > 0.0,
		"elapsed overflow remains in the accumulator")

	var remaining: float = main._tick_accumulator
	main._process(0.0)
	check(main._tick_accumulator <= remaining,
		"zero-delta catch-up does not discard preserved ticks")


func test_run_record_persists_tick_indexed_input() -> void:
	check(main.run_manager.record_tick_input(0, Vector2i.RIGHT, true),
		"tick 0 input should record")
	check(main.run_manager.record_tick_input(2, Vector2i.ZERO, false),
		"tick 2 input should record")

	var end_result: Dictionary = main.run_manager.end_run(false, "fixed tick test")
	check(end_result.get("ok", false), "input run should save")
	var record: Dictionary = JSON.parse_string(
		FileAccess.get_file_as_string(
			records_dir.path_join(main.run_manager.last_run["run_id"] + ".json")
		)
	)
	check_eq(int(record["tick_rate"]), 60, "saved tick rate")
	check_eq(int(record["tick_count"]), 3, "saved tick count")
	var inputs: Array = record["inputs_by_tick"]
	check_eq(int(inputs.size()), 3, "three tick-indexed entries")
	check_eq(int(inputs[0]["move"]["x"]), 1, "tick 0 held movement")
	check_eq(bool(inputs[0]["attack"]), true, "tick 0 attack edge")
	check_eq(int(inputs[1]["move"]["x"]), 0, "missing tick 1 is neutral")
	check_eq(bool(inputs[1]["attack"]), false, "missing tick 1 has no attack")

	var reloader := RunManager.new()
	reloader.records_dir = records_dir
	var load_result: Dictionary = reloader.load_last_run()
	check(load_result.get("ok", false), "completed last run should load")
	check_eq(reloader.last_run["tick_count"], 3, "loaded tick count")
	reloader.free()


func test_replay_from_disk_restores_config_and_tick_inputs() -> void:
	main.set_process(false)
	check(main.start_run_with_seed(42)["ok"], "disk test starts at tick zero")
	var original_shots := _observe_projectiles()
	main.set_tick_input(Vector2i.LEFT)
	main.advance_fixed_ticks(3)
	main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_ticks(2)
	check_eq(original_shots.size(), 1, "original run actually fires once")
	if not original_shots.is_empty():
		check_eq(original_shots[0]["tick"], 3, "original projectile fires at tick 3")
	var expected_cell := main.player.cell
	var expected_position := main.player.position
	var expected_hp := main.player.get_current_hp()
	var expected_grid := main.dungeon_grid
	check(main.run_manager.end_run(false, "disk replay test")["ok"], "source run saves")
	var source: Dictionary = main.run_manager.last_run.duplicate(true)
	var repo := RunRecordRepository.new(records_dir)
	check_eq(repo.load_run(source["run_id"]), source, "separate repository reads the completed run file")

	await _reload_main(false)
	var replay := main.replay_last_run()
	check(replay["ok"], "replay after reload: %s" % replay["error"])
	if not replay["ok"]:
		return
	check_eq(replay["replay_source_run_id"], source["run_id"], "replay uses the saved source")
	check_eq(replay["seed"], source["seed"], "replay uses the saved seed")
	check_eq(main.dungeon_grid.start_cell, expected_grid.start_cell, "replay keeps the start cell")
	check_eq(main.dungeon_grid.boss_cell, expected_grid.boss_cell, "replay keeps the boss cell")
	check_eq(main.dungeon_grid._cells, expected_grid._cells, "replay regenerates the saved tiles")
	check_eq(main.floor_count, 3, "disk replay keeps all three floors")
	var replay_shots := _observe_projectiles()
	main.advance_fixed_ticks(source["tick_count"])
	check_eq(main.player.cell, expected_cell, "replay applies the saved movement")
	check_eq(main.player.position, expected_position, "replay movement follows the same tick")
	check_eq(main.player.get_current_hp(), expected_hp, "disk replay reaches the original HP")
	check_eq(replay_shots, original_shots, "disk replay fires at the same tick, position and HP")
	check_eq(main.run_manager.current_run["inputs_by_tick"], source["inputs_by_tick"],
		"replay records the same movement and attack input")


func test_shaped_room_combat_replays_from_disk() -> void:
	main.set_process(false)
	check(main.start_run_with_seed(42)["ok"], "shaped replay starts a fresh run")
	check(main.room_controller.has_variable_shapes, "default run enables room shapes")
	main.player.set_auto_target_enabled(true)
	var spawn_cells := []
	main.dungeon_renderer.child_entered_tree.connect(func(node: Node) -> void:
		if node is Enemy and not node is Boss:
			spawn_cells.append([node.cell, main.player.cell, main.room_controller.room_at(node.cell)])
	)
	var path := _path_to_combat_room()
	check(not path.is_empty(), "a combat room is reachable from the start")
	if path.is_empty():
		return
	for cell in path:
		var direction := cell - main.player.cell
		for _tick in 60:
			if main.player.cell == cell:
				break
			main.set_tick_input(direction)
			main.advance_fixed_tick()
		check_eq(main.player.cell, cell, "walk the recorded path into combat")
		if main.player.cell != cell:
			return
	var room_index: int = main.room_controller.room_at(main.player.cell)
	var wave: Array = main._enemies_by_room.get(room_index, [])
	check(wave.size() >= 2 and wave.size() <= 4, "first wave spawns on entry")
	for enemy in wave:
		check(main.dungeon_grid.is_walkable(enemy.cell), "enemy spawns on walkable floor")
	for spawn in spawn_cells:
		check(main.room_controller.has_spawn_clearance(spawn[0], spawn[2], spawn[1]),
			"enemy starts outside the player's dodge space")
	for _tick in 420:
		if main.enemies_defeated > 0 or main.run_manager.current_run["status"] != "in_progress":
			break
		main.set_tick_input(Vector2i.ZERO, true)
		main.advance_fixed_tick()
	check(main.enemies_defeated > 0, "the recorded fight defeats at least one enemy")
	var expected := _combat_snapshot(room_index)
	if main.run_manager.current_run["status"] == "in_progress":
		check(main.run_manager.end_run(false, "combat replay test")["ok"], "record the completed fight")
	var source: Dictionary = main.run_manager.last_run.duplicate(true)
	await _reload_main(false)
	check(main.replay_last_run()["ok"], "replay the fight from disk")
	main.advance_fixed_ticks(source["tick_count"])
	check_eq(_combat_snapshot(room_index), expected, "same cell, HP, enemies, loot and wave state after replay")


func _path_to_combat_room() -> Array[Vector2i]:
	var start := main.player.cell
	var seen := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var room_index: int = main.room_controller.room_at(cell)
		if room_index >= 0 and main.room_types[room_index] == RoomTypes.Type.COMBAT:
			var path: Array[Vector2i] = []
			while cell != start:
				path.push_front(cell)
				cell = seen[cell]
			return path
		for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + step
			if not seen.has(next) and main.dungeon_grid.is_walkable(next):
				seen[next] = cell
				queue.append(next)
	return []


func _combat_snapshot(room_index: int) -> Array:
	var enemies := []
	for enemy in main._enemies_by_room.get(room_index, []):
		if is_instance_valid(enemy) and enemy.is_alive():
			enemies.append([enemy.cell, enemy.get_current_hp(), enemy._archetype])
	var state: Dictionary = main._wave_states_by_room.get(room_index, {})
	return [main.player.cell, main.player.get_current_hp(), main.enemies_defeated,
		enemies, state.get("phase"), state.get("wave1_remaining"), state.get("wave2_remaining"),
		main.room_reward_manager.get_drops(), main.room_controller.get_state(room_index)]


func test_restart_auto_start_keeps_completed_run_available_for_replay() -> void:
	main.set_process(false)
	check(main.start_run_with_seed(777)["ok"], "source uses a different seed from auto-start")
	main.advance_fixed_tick()
	check(main.run_manager.end_run(false, "restart test")["ok"], "source is completed")
	var source: Dictionary = main.run_manager.last_run.duplicate(true)

	await _reload_main(true)
	check_eq(main.get_current_seed(), Main.DEFAULT_START_SEED, "reopened game auto-starts a new run")
	check_eq(main.run_manager.last_run, source, "auto-start keeps the previously completed run")
	var reloader := RunManager.new()
	reloader.records_dir = records_dir
	check(reloader.load_last_run()["ok"], "fresh RunManager reads the persisted last run")
	var replay := reloader.replay_last_run()
	check(replay["ok"], "fresh RunManager can replay the completed run")
	check_eq(replay["seed"], 777, "restart retained the completed run's seed")
	reloader.free()


func test_inventory_actions_replay_in_order_across_floors_and_disk() -> void:
	main.set_process(false)
	main.run_manager.run_started.connect(_prepare_inventory_replay)
	check(main.start_run_with_seed(42)["ok"], "inventory replay source starts")
	main.advance_fixed_ticks(2)
	var original_health := _observe_inventory_health()
	check(main.inventory_ui.open_inventory(), "inventory opens")
	check(main.inventory_ui.select_item("healing_potion"), "select potion")
	check(main.inventory_ui.use_selected_item(main.player)["queued"], "inventory queues a potion")
	check_eq(main.player.get_current_hp(), 10, "queued healing waits for the inventory to close")
	check(main.inventory_ui.select_item("vital_helm"), "select helmet")
	check(main.inventory_ui.equip_selected_item("helmet")["ok"], "equip helmet")
	check(main.inventory_ui.select_item("vital_armor"), "select armor")
	check(main.inventory_ui.equip_selected_item("armor")["ok"], "equip armor")
	check(main.inventory_ui.select_item("healing_potion"), "select potion for hotbar")
	check(main.inventory_ui.assign_selected_item_to_hotbar(0)["ok"], "assign a hotbar slot")
	check(main.hotbar_ui.use_slot(0)["queued"], "inventory hotbar use also queues")
	check_eq(main.player.get_current_hp(), 60, "equipment applies before queued healing")
	check(main.inventory_ui.close_inventory(), "closing inventory flushes queued uses")
	var original_floor_one := _inventory_snapshot()
	var original_health_changes: Array = original_health.duplicate(true)
	check_eq(original_floor_one["hp"], 130, "both queued potions heal")
	check_eq(original_floor_one["max_hp"], 150, "helmet and armor both increase max HP")

	_take_stairs_for_inventory_replay()
	check_eq(main.hotbar_ui.get_slot_item_id(0), "healing_potion", "slots carry across floors")
	check(main.inventory_manager.use_item("healing_potion", main.player)["ok"], "use potion directly")
	check(main.hotbar_ui.use_slot(0)["ok"], "use hotbar on floor two")
	check(main.inventory_ui.unequip_selected_slot("helmet")["ok"], "unequip helmet")
	check(main.inventory_ui.select_item("vital_helm"), "select the unequipped helmet")
	check(main.inventory_ui.remove_selected_item()["ok"], "drop the helmet")
	var original_floor_two := _inventory_snapshot()
	_finish_inventory_replay(true)
	var completed: Dictionary = main.run_manager.last_run.duplicate(true)
	check_eq(completed["reason"], "player died", "recorded attack triggers fixture damage and run defeat")
	var timeline: Array = []
	for action in completed["actions"]:
		timeline.append([action["tick"], action["type"]])
	check_eq(timeline, [
		[2, "queue_use"], [2, "equip"], [2, "equip"], [2, "hotbar_assign"],
		[2, "hotbar_use"], [2, "flush_uses"], [3, "use"], [3, "hotbar_use"],
		[3, "unequip"], [3, "drop"],
	], "actions keep their call order on a continuous tick timeline")

	for from_disk in [false, true]:
		if from_disk:
			await _reload_main(false)
			main.run_manager.run_started.connect(_prepare_inventory_replay)
			main.run_manager.last_run = RunRecordRepository.new(records_dir).load_run(completed["run_id"])
			check_eq(main.run_manager.last_run, completed, "read the original inventory run from its file")
		var replay: Dictionary = main.run_manager.replay_last_run()
		check(replay["ok"], "inventory replay starts (from disk: %s)" % from_disk)
		check_eq(main.hotbar_ui.get_slot_item_id(0), "", "replay clears old hotbar slots")
		main.advance_fixed_ticks(2)
		check_eq(main.player.get_current_hp(), 10, "no action happens before its tick")
		var replay_health := _observe_inventory_health()
		_take_stairs_for_inventory_replay(original_floor_one)
		check_eq(replay_health, original_health_changes, "equip and deferred healing affect HP in recorded order")
		check_eq(main.hotbar_ui.get_slot_item_id(0), "healing_potion", "replay retains slot across stairs")
		check(not main.inventory_ui.open_inventory(), "live inventory cannot open in replay")
		var floor_two_before_input := _inventory_snapshot()
		_press_hotbar_key(KEY_1)
		check_eq(_inventory_snapshot(), floor_two_before_input, "live hotbar shortcut is ignored in replay")
		check(not main.hotbar_ui.use_slot(0)["ok"], "live hotbar use is blocked")
		check(not main.inventory_manager.use_item("healing_potion", main.player)["ok"], "live direct use is blocked")
		check(not main.inventory_manager.queue_consumable_use("healing_potion", main.player)["ok"], "live queued use is blocked")
		check(not main.inventory_manager.remove_item("healing_potion"), "live dropping is blocked")
		check(not main.equipment_manager.unequip_item("armor")["ok"], "live unequip is blocked")
		check(not main.hotbar_ui.assign_item(1, "healing_potion")["ok"], "live assignment is blocked")
		_finish_inventory_replay(false, original_floor_two)
		check_eq(main.run_manager.last_run["won"], completed["won"], "replay result matches")
		check_eq(main.run_manager.last_run["reason"], completed["reason"], "replay reason matches")
		check_eq(main.run_manager.last_run["actions"], completed["actions"], "replay records no live actions")


func test_hotbar_keys_work_during_play_and_inventory_only() -> void:
	main.set_process(false)
	for slot in range(4):
		main.inventory_manager.add_item("healing_potion", 1)
		check(main.hotbar_ui.assign_item(slot, "healing_potion")["ok"], "assign shortcut %d" % (slot + 1))
	main.player.take_damage(95)
	var chest: TreasureChest = main.get_treasure_chests()[0]
	main.chest_loot_ui.open_chest(chest)
	_press_hotbar_key(KEY_1)
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 4, "chest blocks hotbar keys")
	main.chest_loot_ui.close_chest()
	main.result_popup.show_result(false, "test", 42)
	_press_hotbar_key(KEY_1)
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 4, "result blocks hotbar keys")
	main.result_popup.hide_result()
	_press_hotbar_key(KEY_1)
	_press_hotbar_key(KEY_2)
	check_eq(main.inventory_manager.get_item_count("healing_potion"), 2, "shortcuts consume during play")
	check_eq(main.player.get_current_hp(), 75, "shortcuts heal immediately during play")
	check(main.inventory_ui.open_inventory(), "inventory opens")
	_press_hotbar_key(KEY_3)
	_press_hotbar_key(KEY_4)
	check_eq(main.inventory_manager.get_deferred_effect_count(), 2, "shortcuts still queue while inventory is open")
	check_eq(main.player.get_current_hp(), 75, "queued shortcuts wait for inventory close")
	main.inventory_ui.close_inventory()
	check_eq(main.player.get_current_hp(), 100, "closing inventory applies queued shortcut healing")
	check(main.start_run_with_seed(43)["ok"], "start another run")
	check_eq(main.hotbar_ui.get_slot_item_id(0), "", "new run clears hotbar assignments")


func _observe_projectiles() -> Array:
	var shots: Array = []
	main.player.projectile_fired.connect(func(projectile: Node, _direction: Vector2i) -> void:
		shots.append({"tick": main.current_tick, "position": projectile.position,
			"player_position": main.player.position, "hp": main.player.get_current_hp()})
	)
	return shots


func _observe_inventory_health() -> Array:
	var changes: Array = []
	main.player.health_changed.connect(func(hp: int, max_hp: int) -> void:
		if main.current_floor == 1:
			changes.append([hp, max_hp])
	)
	return changes


func _reload_main(auto_start: bool) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	main.queue_free()
	await tree.process_frame
	main = MainScene.instantiate() as Main
	main.auto_start_run = auto_start
	main.records_dir = records_dir
	tree.root.add_child(main)
	main.set_process(false)


func _prepare_inventory_replay(_seed: int, _dungeon: Dictionary) -> void:
	main.inventory_manager.add_item("healing_potion", 5)
	main.inventory_manager.add_item("vital_helm")
	main.inventory_manager.add_item("vital_armor")
	main.player.take_damage(90)


func _take_stairs_for_inventory_replay(floor_one: Dictionary = {}) -> void:
	main._open_staircase()
	main._descend_pending = true
	if not floor_one.is_empty():
		main.run_manager.floor_started.connect(func(_floor: int, _seed: int, _dungeon: Dictionary):
			check_eq(main.player.get_max_hp(), floor_one["max_hp"], "first-floor equipment applies before stairs")
		, CONNECT_ONE_SHOT)
	main.advance_fixed_tick()
	check_eq(main.current_floor, 2, "fixed tick takes the stairs to floor two")
	if not floor_one.is_empty():
		check_eq(main.inventory_manager.get_items(), floor_one["items"], "first-floor inventory is replayed")
	main.player._current_hp = 55
	main.player._invulnerability_timer = 0.0


func _finish_inventory_replay(live: bool, expected: Dictionary = {}) -> void:
	main.player.projectile_fired.connect(func(_projectile: Node, _direction: Vector2i) -> void:
		if not expected.is_empty():
			check_eq(_inventory_snapshot(), expected, "inventory actions apply before the recorded attack")
		main.player.take_damage(200)
	, CONNECT_ONE_SHOT)
	if live:
		main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_tick()
	check_eq(main.player.get_current_hp(), 0, "fixture damage ends both runs through Player death")


func _inventory_snapshot() -> Dictionary:
	return {
		"hp": main.player.get_current_hp(),
		"max_hp": main.player.get_max_hp(),
		"items": main.inventory_manager.get_items(),
		"equipment": main.equipment_manager.get_equipment(),
		"hotbar": main.hotbar_ui.get_slot_item_id(0),
	}


func _press_hotbar_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.pressed = true
	event.keycode = key
	main.get_viewport().push_input(event)


func test_fixed_tick_replay_matches_intermediate_and_final_state() -> void:
	var boss_cell: Vector2i = main.boss.get_cell()
	var adjacent: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adjacent != Vector2i(-1, -1), "combat replay needs an adjacent walkable Player cell")
	if adjacent == Vector2i(-1, -1):
		return

	main.player.cell = adjacent
	main.player.position = main.dungeon_grid.cell_center(adjacent)
	main.player.facing_direction = boss_cell - adjacent

	var checkpoints: Array[int] = [60, 120, 180, 240]
	var original_checkpoints: Dictionary = {}
	_advance_original(main, checkpoints, original_checkpoints)

	check(main.run_manager.current_run.is_empty() or main.run_manager.end_run(false, "fixed replay test")["ok"],
		"original run should finish or already have a recorded result")
	var original_final: Dictionary = _snapshot(main)
	var original_result: Dictionary = main.run_manager.last_run

	var replay_30: Dictionary = main.replay_last_run()
	check(replay_30.get("ok", false), "30 FPS replay should start")
	_prepare_combat(main)
	var replay_30_checkpoints: Dictionary = {}
	_advance_by_frame_units(main, checkpoints, replay_30_checkpoints, [2])
	check(main.run_manager.current_run.is_empty() or main.run_manager.end_run(false, str(original_result["reason"]))["ok"],
		"30 FPS replay should finish or already have a recorded result")
	var replay_30_final: Dictionary = _snapshot(main)

	for tick in checkpoints:
		_assert_combat_checkpoint(original_checkpoints[int(tick)], replay_30_checkpoints[int(tick)], int(tick))
	check_eq(replay_30_final["hp"], original_final["hp"], "30 FPS replay Player HP matches original")
	check_eq(replay_30_final["position"], original_final["position"], "30 FPS replay Player position matches original")
	check_eq(replay_30_final["boss_hp"], original_final["boss_hp"], "30 FPS replay Boss HP matches original")
	check_eq(replay_30_final["boss_cell"], original_final["boss_cell"], "30 FPS replay Boss position matches original")
	check_eq(replay_30_final["won"], original_result["won"], "30 FPS replay result matches original")
	check_eq(replay_30_final["reason"], original_result["reason"], "30 FPS replay reason matches original")
	check(is_equal_approx(
		replay_30_final["play_time"],
		original_final["play_time"]
	), "30 FPS replay final play time matches live fixed-tick play time")

	var replay_irregular: Dictionary = main.replay_last_run()
	check(replay_irregular.get("ok", false), "irregular replay should start")
	_prepare_combat(main)
	var irregular_checkpoints: Dictionary = {}
	_advance_by_frame_units(
		main,
		checkpoints,
		irregular_checkpoints,
		[1, 3, 2, 4, 1, 2, 5, 3]
	)
	check(main.run_manager.current_run.is_empty() or main.run_manager.end_run(false, str(original_result["reason"]))["ok"],
		"irregular replay should finish or already have a recorded result")
	var irregular_final: Dictionary = _snapshot(main)

	for tick in checkpoints:
		_assert_combat_checkpoint(original_checkpoints[int(tick)], irregular_checkpoints[int(tick)], int(tick))
	check_eq(irregular_final["hp"], original_final["hp"], "irregular replay Player HP matches original")
	check_eq(irregular_final["position"], original_final["position"], "irregular replay Player position matches original")
	check_eq(irregular_final["boss_hp"], original_final["boss_hp"], "irregular replay Boss HP matches original")
	check_eq(irregular_final["boss_cell"], original_final["boss_cell"], "irregular replay Boss position matches original")
	check_eq(irregular_final["won"], original_result["won"], "irregular replay result matches original")
	check_eq(irregular_final["reason"], original_result["reason"], "irregular replay reason matches original")
	check(is_equal_approx(
		irregular_final["play_time"],
		original_final["play_time"]
	), "Irregular replay final play time matches live fixed-tick play time")


func test_watch_replay_button_label() -> void:
	var replay_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/ReplayButton"
	)
	check_eq(replay_button.text, "Watch Replay", "result popup names the replay action")


func test_dash_aim_set_tick_input_is_recorded_and_consumed_once() -> void:
	var start_cell: Vector2i = main.player.cell
	main.set_tick_input(
		Vector2i.RIGHT,
		false,
		true,
		Vector2i(1, 1)
	)
	main.advance_fixed_tick()
	var live_tick_index: int = maxi(main.tick_counter - 1, 0)
	var tick_input: Dictionary = main.run_manager.current_run["inputs_by_tick"][live_tick_index]
	check_eq(tick_input["move"], {"x": 1, "y": 0}, "movement is recorded")
	check_eq(tick_input["dash"], true, "Dash is recorded")
	check_eq(tick_input["aim"], {"x": 1, "y": 1}, "Aim is recorded")
	check(main.player.cell != start_cell, "Dash or movement should advance the Player")

	var cell_after_dash: Vector2i = main.player.cell
	main.set_tick_input(Vector2i.ZERO, false, true, Vector2i.ZERO)
	main.clear_tick_input()
	main.advance_fixed_tick()
	check_eq(main.player.cell, cell_after_dash, "cleared Dash edge is not replayed")


func test_legacy_replay_inputs_get_neutral_dash_and_aim() -> void:
	main.set_replay_input_sequence([
		{
			"move": {"x": 0, "y": 0},
			"attack": false,
		}
	])
	main.advance_fixed_tick()
	var replay_tick_index: int = maxi(main.tick_counter - 1, 0)
	check_eq(main.run_manager.current_run["inputs_by_tick"][replay_tick_index]["move"], {"x": 0, "y": 0},
		"legacy replay movement injects safely")
	check_eq(main.run_manager.current_run["inputs_by_tick"][replay_tick_index].get("dash", false), false,
		"legacy replay default Dash is false")
	check_eq(main.run_manager.current_run["inputs_by_tick"][replay_tick_index].get("aim", {"x": 0, "y": 0}),
		{"x": 0, "y": 0}, "legacy replay default Aim is neutral")


func test_recorded_dash_aim_replay_matches_live_fixed_tick_state() -> void:
	main.clear_tick_input()
	main.set_tick_input(Vector2i.ZERO, false, true, Vector2i.RIGHT)
	main.advance_fixed_tick()
	var live_tick_index: int = maxi(main.tick_counter - 1, 0)
	var recorded: Dictionary = main.run_manager.current_run["inputs_by_tick"][live_tick_index].duplicate(true)
	var live_cell: Vector2i = main.player.cell
	var live_aim: Vector2i = main.player.get_aim_direction()

	main.clear_tick_input()
	main.player.setup(main.dungeon_grid)
	main.tick_counter = 0
	main.current_tick = 0
	main.set_replay_input_sequence([recorded])
	main.advance_fixed_tick()

	check_eq(main.player.cell, live_cell,
		"replay Dash/Aim reproduce the live fixed-tick Player cell")
	check_eq(main.player.get_aim_direction(), live_aim,
		"replay Aim reproduces the live fixed-tick Aim")
	check_eq(main.run_manager.current_run["inputs_by_tick"][0]["dash"], true,
		"replay tick preserves recorded Dash")
	check_eq(main.run_manager.current_run["inputs_by_tick"][0]["aim"], {"x": 1, "y": 0},
		"replay tick preserves recorded Aim")


func _advance_original(target: Main, checkpoints: Array[int], snapshots: Dictionary) -> void:
	var next_index: int = 0
	while target.tick_counter < checkpoints[checkpoints.size() - 1]:
		var tick: int = target.tick_counter
		var attack := tick % 21 == 0
		target.set_tick_input(Vector2i.ZERO, attack)
		target._process(Main.FIXED_TICK_SECONDS)
		if next_index < checkpoints.size() and target.tick_counter >= checkpoints[next_index]:
			snapshots[checkpoints[next_index]] = _snapshot(target)
			next_index += 1


func _advance_by_frame_units(
	target: Main,
	checkpoints: Array[int],
	snapshots: Dictionary,
	frame_tick_units: Array
) -> void:
	var next_index: int = 0
	var schedule_index: int = 0
	var final_tick: int = checkpoints[checkpoints.size() - 1]
	while target.tick_counter < final_tick:
		var remaining: int = final_tick - target.tick_counter
		var unit_count: int = int(frame_tick_units[schedule_index % frame_tick_units.size()])
		var frame_ticks: int = mini(unit_count, remaining)
		target._process(Main.FIXED_TICK_SECONDS * frame_ticks)
		schedule_index += 1
		while next_index < checkpoints.size() and target.tick_counter >= checkpoints[next_index]:
			snapshots[checkpoints[next_index]] = _snapshot(target)
			next_index += 1


func _assert_combat_checkpoint(original: Dictionary, replay_snapshot: Dictionary, tick: int) -> void:
	check_eq(replay_snapshot["hp"], original["hp"], "Replay Player HP at tick %d" % tick)
	check_eq(replay_snapshot["position"], original["position"], "Replay Player position at tick %d" % tick)
	check_eq(replay_snapshot["boss_hp"], original["boss_hp"], "Replay Boss HP at tick %d" % tick)
	check_eq(replay_snapshot["boss_cell"], original["boss_cell"], "Replay Boss position at tick %d" % tick)
	check(is_equal_approx(
		original["play_time"],
		original["tick"] * Main.FIXED_TICK_SECONDS
	), "Live snapshot play time is derived from fixed tick count")
	check(is_equal_approx(
		replay_snapshot["play_time"],
		replay_snapshot["tick"] * Main.FIXED_TICK_SECONDS
	), "Replay snapshot play time is derived from fixed tick count")


func _find_adjacent_walkable(grid: DungeonGrid, center: Vector2i) -> Vector2i:
	for direction in [
		Vector2i.RIGHT,
		Vector2i.LEFT,
		Vector2i.DOWN,
		Vector2i.UP,
	]:
		var candidate: Vector2i = center + direction
		if grid.in_bounds(candidate) and grid.is_walkable(candidate):
			return candidate
	return Vector2i(-1, -1)


func _prepare_combat(target: Main) -> void:
	var boss_cell: Vector2i = target.boss.get_cell()
	var adjacent: Vector2i = _find_adjacent_walkable(target.dungeon_grid, boss_cell)
	if adjacent == Vector2i(-1, -1):
		return
	target.player.cell = adjacent
	target.player.position = target.dungeon_grid.cell_center(adjacent)
	target.player.facing_direction = boss_cell - adjacent


func _snapshot(target: Main) -> Dictionary:
	var boss_hp: int = 0
	var boss_cell: Vector2i = Vector2i(-1, -1)
	if is_instance_valid(target.boss) and target.boss.has_method("get_current_hp"):
		boss_hp = int(target.boss.get_current_hp())
		boss_cell = target.boss.get_cell()
	var won: bool = false
	var reason: String = ""
	if target.run_manager.last_run.get("status", "") == "completed":
		won = bool(target.run_manager.last_run.get("won", false))
		reason = str(target.run_manager.last_run.get("reason", ""))
	return {
		"hp": target.player.get_current_hp(),
		"cell": target.player.cell,
		"position": target.player.position,
		"tick": target.tick_counter,
		"play_time": target.play_time_seconds,
		"boss_hp": boss_hp,
		"boss_cell": boss_cell,
		"won": won,
		"reason": reason,
		"dungeon_start": target.dungeon_grid.start_cell,
		"dungeon_boss": target.dungeon_grid.boss_cell,
	}


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)
