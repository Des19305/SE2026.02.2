extends "res://tests/test_case.gd"

const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const ActiveCheckpointRepositoryScript := preload("res://scripts/run_management/active_checkpoint_repository.gd")
const MainScene := preload("res://main.tscn")

const TEST_CONFIG := {"width": 40, "height": 24, "min_rooms": 4, "max_rooms": 5, "floors": 2}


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

	var first := rm.save_floor_checkpoint(0, {"floor": 1, "hp": 100, "coins": 0, "seed": 4242})
	check(bool(first["ok"]), "first checkpoint should save")
	var second := rm.save_floor_checkpoint(0, {"floor": 1, "hp": 90, "coins": 10, "seed": 4242})
	check(bool(second["ok"]), "second checkpoint should save and back up first")

	# Corrupt primary file.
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
	var initial_coins := main.room_reward_manager.coins if main.room_reward_manager != null else 0

	# Step 3 ticks, save checkpoint at tick 3.
	for _i in range(3):
		main.step_fixed_tick()
	var cp_res: Dictionary = main.run_manager.save_floor_checkpoint(
		main.current_tick,
		{"floor": main.current_floor, "hp": main.player.get_current_hp(), "coins": main.room_reward_manager.coins if main.room_reward_manager != null else 0, "seed": 1000}
	)
	check(bool(cp_res["ok"]), "floor checkpoint should save")

	var progress_values: Array[float] = []
	var cont := main.continue_from_checkpoint(func(p: float) -> void: progress_values.append(p))
	check(bool(cont["ok"]), "continue_from_checkpoint should succeed")
	check_eq(int(cont["floor"]), 1, "should restore floor 1")
	check_eq(int(cont["tick"]), 3, "should replay to checkpoint_tick")
	check_eq(progress_values.size(), 3, "progress callback should report each replayed tick")
	check_eq(main.player.get_current_hp(), initial_hp, "hp should match checkpoint")
	check_eq(main.room_reward_manager.coins if main.room_reward_manager != null else 0, initial_coins, "coins should match checkpoint")
	check(main.run_manager.replay_source_record.is_empty(), "replay source should be cleared for live mode")

	main.get_tree().paused = false
	main.queue_free()
	await tree.process_frame
