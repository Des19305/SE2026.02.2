extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const RunManager := preload("res://scripts/run_management/run_manager.gd")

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
