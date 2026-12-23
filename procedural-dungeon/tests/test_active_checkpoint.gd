extends "res://tests/test_case.gd"

const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const ActiveCheckpointRepositoryScript := preload("res://scripts/run_management/active_checkpoint_repository.gd")
const MainScene := preload("res://main.tscn")
const PlayerScript := preload("res://scenes/player/player.gd")

const TEST_CONFIG := Main.DEFAULT_RUN_CONFIG


func _make_dir() -> String:
	return "user://test_active_checkpoint/%d" % Time.get_ticks_usec()


func _make_run_manager(dir: String) -> Node:
	var rm = RunManagerScript.new()
	rm.records_dir = dir
	return rm


func test_save_load_and_tick_trimming() -> void:
	var dir := _make_dir()
	var rm = _make_run_manager(dir)
	var started: Dictionary = rm.start_new_run(1000, TEST_CONFIG)
	check(bool(started["ok"]), "run should start")

	# Record inputs and actions at tick 0, 1, 2 (where T=1 -> checkpoint_tick=2).
	rm.record_input(0, {"move": {"x": 1, "y": 0}, "attack": false})
	rm.record_input(1, {"move": {"x": 0, "y": 1}, "attack": true})
	rm.record_input(2, {"move": {"x": -1, "y": 0}, "attack": true})
	rm.record_action(1, {"type": "use", "item": "health_potion"})
	rm.record_action(2, {"type": "use", "item": "mana_potion"})

	var save_res: Dictionary = rm.save_floor_checkpoint(2, {"floor": 1, "hp": 80, "coins": 15, "seed": 1000})
	check(bool(save_res["ok"]), "checkpoint save should succeed")

	var info: Dictionary = rm.get_continue_info()
	check(bool(info["available"]), "continue info should report available")
	check_eq(int(info["summary"]["floor"]), 1, "summary floor should match")
	check_eq(int(info["summary"]["hp"]), 80, "summary hp should match")
	check_eq(int(info["summary"]["coins"]), 15, "summary coins should match")
	check_eq(int(info["summary"]["seed"]), 1000, "summary seed should match")

	var saved_cp: Dictionary = save_res["checkpoint"]
	check_eq((saved_cp["inputs_by_tick"] as Array).size(), 2, "inputs at tick >= checkpoint_tick must be trimmed")
	check_eq((saved_cp["actions"] as Array).size(), 1, "actions at tick >= checkpoint_tick must be trimmed")
	check_eq(int(saved_cp["actions"][0]["tick"]), 1, "action at tick T must be retained")
	rm.free()


func test_corrupt_primary_falls_back_to_backup() -> void:
	var dir := _make_dir()
	var rm = _make_run_manager(dir)
	check(bool(rm.start_new_run(4242, TEST_CONFIG)["ok"]), "run should start")

	var first: Dictionary = rm.save_floor_checkpoint(0, {"floor": 1, "hp": 100, "coins": 0, "seed": 4242})
	check(bool(first["ok"]), "first checkpoint should save")
	var second: Dictionary = rm.save_floor_checkpoint(0, {"floor": 1, "hp": 90, "coins": 10, "seed": 4242})
	check(bool(second["ok"]), "second checkpoint should save and back up first")

	# Corrupt primary file.
	expect_error("Parse JSON failed")
	var primary := FileAccess.open(dir.path_join(ActiveCheckpointRepositoryScript.CHECKPOINT_FILE), FileAccess.WRITE)
	primary.store_string("{corrupt_json")
	primary.close()

	var info: Dictionary = rm.get_continue_info()
	check(bool(info["available"]), "should recover from valid backup checkpoint")
	check_eq(int(info["summary"]["hp"]), 100, "backup hp should match previous valid checkpoint")
	rm.free()


func test_end_run_and_discard_clear_active_checkpoint() -> void:
	var dir := _make_dir()
	var rm = _make_run_manager(dir)
	check(bool(rm.start_new_run(777, TEST_CONFIG)["ok"]), "run should start")
	check(bool(rm.save_floor_checkpoint(0, {"floor": 1, "hp": 100, "coins": 0, "seed": 777})["ok"]), "checkpoint saved")
	check(bool(rm.get_continue_info()["available"]), "checkpoint should be available")

	var end_res: Dictionary = rm.end_run(false, "player defeated")
	check(bool(end_res["ok"]), "end_run should succeed")
	check(not bool(rm.get_continue_info()["available"]), "death must clear active checkpoint")

	check(bool(rm.start_new_run(888, TEST_CONFIG)["ok"]), "second run should start")
	check(bool(rm.save_floor_checkpoint(0, {"floor": 1, "hp": 100, "coins": 0, "seed": 888})["ok"]), "second checkpoint saved")
	check(bool(rm.get_continue_info()["available"]), "second checkpoint should be available")

	check(bool(rm.start_new_run(999, TEST_CONFIG, true)["ok"]), "discarding run should start new run")
	check(not bool(rm.get_continue_info()["available"]), "confirmed new game discard must clear old checkpoint")
	rm.free()


func test_continue_from_checkpoint_replays_and_exits_replay_mode() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var dir := _make_dir()
	var main := MainScene.instantiate() as Main
	main.records_dir = dir
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame

	var started := main.start_run_with_seed(1000)
	check(bool(started["ok"]), "run should start in main")
	var initial_hp := main.player.get_current_hp()
	var initial_coins: int = main.room_reward_manager.coins if main.room_reward_manager != null else 0

	# Step 3 ticks, save checkpoint at tick 3.
	for _i in range(3):
		main.step_fixed_tick()
	var cp_res: Dictionary = main.run_manager.save_floor_checkpoint(
		main.current_tick,
		{"floor": main.current_floor, "hp": main.player.get_current_hp(), "coins": main.room_reward_manager.coins if main.room_reward_manager != null else 0, "seed": 1000}
	)
	check(bool(cp_res["ok"]), "floor checkpoint should save")

	var progress_values: Array[float] = []
	var suppressed_during_replay := true
	var cont := main.continue_from_checkpoint(func(p: float) -> void:
		progress_values.append(p)
		if main.sound_manager != null and not main.sound_manager.is_gameplay_sfx_suppressed():
			suppressed_during_replay = false
	)
	check(bool(cont["ok"]), "continue_from_checkpoint should succeed")
	check(suppressed_during_replay, "gameplay SFX must be suppressed during Continue fast-forward replay")
	check(not main.sound_manager.is_gameplay_sfx_suppressed(), "gameplay SFX must be restored after Continue succeeds")
	check_eq(int(cont["floor"]), 1, "should restore floor 1")
	check_eq(int(cont["tick"]), 3, "should replay to checkpoint_tick")
	check_eq(progress_values.size(), 3, "progress callback should report each replayed tick")
	check_eq(main.player.get_current_hp(), initial_hp, "hp should match checkpoint")
	check_eq(main.room_reward_manager.coins if main.room_reward_manager != null else 0, initial_coins, "coins should match checkpoint")
	check(main.run_manager.replay_source_record.is_empty(), "replay source should be cleared for live mode")
	check_eq(str(main.run_manager.current_run.get("replay_source_run_id", "x")), "", "current run must no longer be marked as a replay after Continue")
	check(not main.player._replay_aim_locked, "replay aim lock must be released after Continue")
	check_eq(main.player.is_auto_target_enabled(), main.settings_ui.is_auto_aim_enabled(), "Auto-Aim must be restored from settings")
	check_eq(main.player.aim_assist_mode, main.settings_ui.get_aim_assist_mode(), "Aim Assist must be restored from settings")
	check(not main._attack_pressed_pending and not main._dash_pressed_pending, "pending inputs must be cleared after Continue")

	# Ending the continued run must persist an empty replay_source_run_id.
	main.run_manager.end_run(false, "test end")
	check_eq(str(main.run_manager.last_run.get("replay_source_run_id", "x")), "", "saved last run must not carry a replay source id")

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame


func test_continue_failure_restores_previous_audio_state() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var dir := _make_dir()
	var main := MainScene.instantiate() as Main
	main.records_dir = dir
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame

	# Case 1: no checkpoint, previous state was unsuppressed.
	main.sound_manager.set_gameplay_sfx_suppressed(false)
	var fail_res := main.continue_from_checkpoint()
	check(not bool(fail_res["ok"]), "continue without checkpoint should fail")
	check(not main.sound_manager.is_gameplay_sfx_suppressed(), "unsuppressed state must be restored on failure")

	# Case 2: summary mismatch failure restores previous state too.
	check(bool(main.start_run_with_seed(1000)["ok"]), "run should start")
	check(bool(main.run_manager.save_floor_checkpoint(0, {"floor": 1, "hp": 1, "coins": 999, "seed": 1000})["ok"]), "mismatched checkpoint saved")
	var mismatch_res := main.continue_from_checkpoint()
	check(not bool(mismatch_res["ok"]), "mismatched checkpoint should fail")
	check(not main.sound_manager.is_gameplay_sfx_suppressed(), "audio state must be restored on mismatch failure")

	# Case 3: suppression does not alter UI sound, mute, or volume.
	main.sound_manager.set_gameplay_sfx_suppressed(true)
	check(main.sound_manager.is_ui_sound_enabled(), "UI sounds must remain enabled while gameplay SFX are suppressed")
	check(not main.sound_manager.muted, "mute state must not be altered by suppression")
	main.sound_manager.set_gameplay_sfx_suppressed(false)

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame

func _kill_boss_and_open_stairs(main: Main) -> void:
	var boss_cell: Vector2i = main.boss.get_cell()
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var adj: Vector2i = boss_cell + dir
		if main.dungeon_grid.is_walkable(adj) and main._get_attack_target_at_cell(adj) == null \
				and main.room_controller.room_at(adj) == main.room_controller.room_at(boss_cell):
			main.player.cell = adj
			main.player.position = main.dungeon_grid.cell_center(adj)
			main.player.facing_direction = boss_cell - adj
			main.player.moved.emit(adj)
			break
	main.combat_manager.resolve_attack(main.player, main.boss, main.boss.get_current_hp())


## Floor 2 checkpoint is written by the real descent (T + 1 tick cut). The test
## harness teleports the player, which is not part of the recorded inputs, so a
## deterministic input replay cannot reach Floor 2; Continue must therefore fail
## verification safely and leave a clean Live state (no replay lock/flags).
func test_floor_2_checkpoint_tick_cut_and_continue_verification_failure_is_clean() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = _make_dir()
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame
	check(bool(main.start_run_with_seed(42)["ok"]), "run should start")
	await tree.process_frame
	check_eq(main.current_floor, 1, "run starts on floor 1")
	check_eq(int(main.run_manager.get_continue_info()["summary"]["floor"]), 1, "floor 1 checkpoint exists")

	_kill_boss_and_open_stairs(main)
	var stairs: Vector2i = main.get_staircase_cell()
	check(stairs.x >= 0, "stairs are open after the boss dies")
	main.player.take_damage(40, null)
	var hp_before: int = main.player.get_current_hp()
	main.player.cell = stairs
	main.player.position = main.dungeon_grid.cell_center(stairs)
	main.player.moved.emit(stairs)
	var tick_before_descent: int = main.current_tick
	main.advance_fixed_tick()

	check_eq(main.current_floor, 2, "player descended to floor 2")
	var expected_hp := mini(main.player.get_max_hp(), hp_before + int(ceil(main.player.get_max_hp() * Main.FLOOR_HEAL_FRACTION)))
	check_eq(main.player.get_current_hp(), expected_hp, "player is healed on the stairs")

	var checkpoint: Dictionary = main.run_manager._checkpoint_repository().load_checkpoint(RunManagerScript.GAMEPLAY_VERSION, -1)
	check(not checkpoint.is_empty(), "floor 2 checkpoint should be saved")
	check_eq(int(checkpoint.get("checkpoint_tick", -1)), tick_before_descent + 1, "checkpoint_tick is T + 1 (after heal and floor creation)")
	check_eq(int(checkpoint["summary"]["floor"]), 2, "checkpoint summary is floor 2")
	check_eq(int(checkpoint["summary"]["hp"]), expected_hp, "checkpoint summary stores the healed HP")

	var cont := main.continue_from_checkpoint()
	check(not bool(cont["ok"]), "teleported descent is not replayable, so verification must fail")
	check(str(cont.get("error", "")).contains("floor"), "failure reports the floor mismatch")
	check(not main.sound_manager.is_gameplay_sfx_suppressed(), "gameplay SFX restored after failed Continue")
	check(not main._replay_mode, "replay mode ended after failed Continue")
	check(main.run_manager.replay_source_record.is_empty(), "replay_source_record cleared after failed Continue")
	check_eq(str(main.run_manager.current_run.get("replay_source_run_id", "x")), "", "replay_source_run_id cleared when failed Continue returns to Live")
	check(not main.player._replay_aim_locked, "replay aim lock released after failed Continue")
	check(not main._attack_pressed_pending and not main._dash_pressed_pending, "pending inputs cleared after failed Continue")

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame

## Run-start fixture: runs for the live run and again for the Continue replay, so both start from the same state.
func _boost_player_for_bot(_seed: int, _dungeon: Dictionary) -> void:
	_bot_main.player._max_hp = 10000
	_bot_main.player._current_hp = 3000


var _bot_main: Main = null


## Plays through the real input path: every tick is injected with set_tick_input and
## recorded by advance_fixed_tick. Stops once the player stands on `floor_number`.
func _bot_play_until_floor(main: Main, floor_number: int, max_ticks: int) -> int:
	var tree := Engine.get_main_loop() as SceneTree
	var ticks := 0
	while main.current_floor < floor_number and ticks < max_ticks:
		if main.camera_director.intro_active:
			main._finish_boss_intro()
		var pc: Vector2i = main.player.cell
		var goal := pc
		var stairs: Vector2i = main.get_staircase_cell()
		if stairs.x >= 0:
			goal = stairs
		elif is_instance_valid(main.boss) and main.boss.is_alive():
			goal = main.boss.get_cell()
		var step := _bot_next_step(main, pc, goal)
		var aim := Vector2.ZERO
		var best := 1.0e9
		for target in main._get_auto_target_candidates():
			if not is_instance_valid(target) or not target.has_method("get_cell"):
				continue
			var d: float = Vector2(target.get_cell() - pc).length()
			if d < best and d <= 7.0:
				best = d
				aim = Vector2(target.get_cell() - pc)
		main.set_tick_input(step, aim != Vector2.ZERO, false, Vector2i.ZERO, aim)
		main.advance_fixed_tick()
		await tree.process_frame
		ticks += 1
	return ticks


func _bot_next_step(main: Main, start: Vector2i, goal: Vector2i) -> Vector2i:
	if start == goal:
		return Vector2i.ZERO
	var prev := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cur: Vector2i = queue[head]
		head += 1
		if cur == goal:
			break
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var nxt: Vector2i = cur + dir
			if prev.has(nxt) or not main.dungeon_grid.is_walkable(nxt) or main.room_controller.is_cell_locked(nxt):
				continue
			prev[nxt] = cur
			queue.append(nxt)
	if not prev.has(goal):
		return Vector2i.ZERO
	var node := goal
	while prev[node] != start:
		node = prev[node]
	return node - start


## Plays Floor 1 with real recorded inputs (movement + attacks, no teleporting), descends
## through descend_stairs(), then verifies Continue replays those inputs back to Floor 2.
func test_continue_from_floor_2_checkpoint_replays_real_inputs_and_goes_live() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	_bot_main = main
	main.records_dir = _make_dir()
	main.auto_start_run = false
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	main.run_manager.run_started.connect(_boost_player_for_bot)
	check(bool(main.start_run_with_seed(42)["ok"]), "run should start")

	var ticks: int = await _bot_play_until_floor(main, 2, 20000)
	check_eq(main.current_floor, 2, "bot reached floor 2 through real inputs")
	check(ticks < 20000, "bot finished within the tick budget")
	var live_tick: int = main.current_tick
	var live_hp: int = main.player.get_current_hp()
	var live_coins: int = main.room_reward_manager.coins
	check(live_hp < main.player.get_max_hp(), "HP is not trivially at max, so HP drift would be visible")
	check_eq(main.run_manager.get_continue_info()["summary"]["floor"], 2, "floor 2 checkpoint is the active one")
	var checkpoint: Dictionary = main.run_manager._checkpoint_repository().load_checkpoint(RunManagerScript.GAMEPLAY_VERSION, -1)
	check_eq(int(checkpoint.get("checkpoint_tick", -1)), live_tick, "checkpoint_tick is T + 1: the tick counter right after the descending tick")
	check_eq(int(checkpoint["summary"]["hp"]), live_hp, "checkpoint stores the live floor 2 HP")
	check_eq((checkpoint["inputs_by_tick"] as Array).size(), live_tick, "checkpoint carries every recorded input before T + 1")

	# Non-default settings must come back after Continue (replay overrides them per tick).
	main.settings_ui.set_auto_aim_enabled(true, false)
	main.settings_ui.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG, false)
	main.player._replay_aim_locked = false
	main._attack_pressed_pending = true
	main._dash_pressed_pending = true

	var cont := main.continue_from_checkpoint()
	check(bool(cont["ok"]), "Continue replays the real inputs and verifies floor 2: %s" % cont.get("error", ""))
	check_eq(main.current_floor, 2, "restored floor")
	check_eq(main.dungeon_renderer.theme, "crypt", "restored floor keeps its look")
	check_eq(int(cont["floor"]), 2, "result reports floor 2")
	check_eq(main.player.get_current_hp(), live_hp, "no HP drift across replay fast-forward")
	check_eq(main.room_reward_manager.coins, live_coins, "coins restored")
	check_eq(main.current_tick, live_tick, "tick equals the T + 1 checkpoint tick")
	check_eq(int(cont["tick"]), live_tick, "result reports the checkpoint tick")
	check(not main._replay_mode, "replay mode ended")
	check(main.run_manager.replay_source_record.is_empty(), "replay_source_record cleared")
	check_eq(str(main.run_manager.current_run.get("replay_source_run_id", "x")), "", "current run is no longer marked as a replay")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "run continues live")
	check(not main.player._replay_aim_locked, "replay aim lock released")
	check(main.player.is_auto_target_enabled(), "Auto-Aim restored from settings")
	check_eq(main.player.get_aim_assist_mode(), PlayerScript.AIM_ASSIST_STRONG, "Aim Assist restored from settings")
	check(not main._attack_pressed_pending and not main._dash_pressed_pending, "pending inputs cleared")
	check(not main._live_input_override_active, "scripted input override cleared")
	check(not main.sound_manager.is_gameplay_sfx_suppressed(), "gameplay SFX suppression disabled")

	# Live play resumes: the next tick is recorded after the checkpoint and the run can end cleanly.
	main.clear_tick_input()
	main.advance_fixed_tick()
	check_eq(main.current_tick, live_tick + 1, "live ticks continue after Continue")
	main.run_manager.end_run(false, "test end")
	check_eq(str(main.run_manager.last_run.get("replay_source_run_id", "x")), "", "saved run has no replay source id")

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame