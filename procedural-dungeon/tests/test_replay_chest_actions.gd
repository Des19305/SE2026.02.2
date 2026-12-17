extends "res://tests/test_case.gd"
## Chest takes are recorded in the run record's "actions" and replayed (#71 follow-up).

const MainScene := preload("res://main.tscn")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")

var main: Main


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_replay_chest_actions/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	main.set_process(false)


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null


func _stand_next_to(chest: TreasureChest) -> void:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			var c: Vector2i = chest.cell + Vector2i(dx, dy)
			if (dx != 0 or dy != 0) and main.dungeon_grid.is_walkable(c):
				main.player.cell = c
				return


func test_chest_choice_is_recorded_and_replayed_on_the_same_tick() -> void:
	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(not chests.is_empty(), "seed 42 needs a treasure chest")
	if chests.is_empty():
		return
	main.advance_fixed_ticks(5)
	_stand_next_to(chests[0])
	main.try_interact_with_chest()
	check(main.chest_loot_ui.choose_offer_at(1).get("ok", false), "choosing offer 1 succeeds")
	main.chest_loot_ui.close_chest()
	var chosen: String = chests[0].get_chosen_offer_id()
	var actions: Array = main.run_manager.current_run["actions"]
	check_eq(actions.size(), 1, "one action recorded")
	check_eq(actions[0], {"tick": 5, "type": "offer", "chest": chests[0].room_index, "index": 1},
		"action holds tick, type, chest room and slot")
	main.advance_fixed_ticks(5)
	check(main.run_manager.end_run(false, "test")["ok"], "original run ends")

	check(main.replay_last_run().get("ok", false), "replay starts")
	var replay_chest: TreasureChest = main.get_treasure_chests()[0]
	main.advance_fixed_ticks(5)
	check_eq(replay_chest.get_chosen_offer_id(), "", "nothing chosen before tick 5")
	main.advance_fixed_ticks(1)
	check_eq(replay_chest.get_chosen_offer_id(), chosen, "replay takes the same offer at tick 5")
	check(not main.chest_loot_ui.is_chest_open(), "replay does not open the chest UI")
	check(main.run_manager.end_run(false, "test")["ok"], "replay that ends early saves")
	var replay_record: Dictionary = main.run_manager.last_run
	check_eq(replay_record["tick_count"], 6, "replay record counts its own ticks")
	check_eq(replay_record["inputs_by_tick"].size(), 6, "inputs past the end are dropped")
	check_eq(replay_record["actions"].size(), 1, "action before the end is kept")
	check(main.run_manager.validate_replay_record(replay_record)["ok"],
		"a replay that ended early can itself be replayed")
	var second_replay := main.replay_last_run()
	check(second_replay["ok"], "shorter replay can be used as the next source")
	check_eq(second_replay.get("replay_source_run_id"), replay_record["run_id"],
		"second replay uses the shorter record")


func test_no_action_recorded_while_replaying() -> void:
	main.advance_fixed_ticks(2)
	check(main.run_manager.end_run(false, "test")["ok"], "original run ends")
	main.replay_last_run()
	main.advance_fixed_ticks(1)
	var chests: Array[TreasureChest] = main.get_treasure_chests()
	if chests.is_empty():
		return
	_stand_next_to(chests[0])
	check(not main.try_interact_with_chest()["ok"], "live chest interaction is blocked in replay")
	main.chest_loot_ui.choose_offer_at(0)
	main.chest_loot_ui.close_chest()
	check(main.run_manager.current_run["actions"].is_empty(), "replay never adds actions")


func _record(actions: Variant) -> Dictionary:
	var record := {
		"seed": 42, "config": Main.DEFAULT_RUN_CONFIG,
		"generation_version": RoomGridGenerator.GENERATOR_VERSION,
		"gameplay_version": RunManager.GAMEPLAY_VERSION,
		"status": "completed", "tick_rate": 60, "tick_count": 2,
		"inputs_by_tick": [
			{"move": {"x": 0, "y": 0}, "attack": false},
			{"move": {"x": 0, "y": 0}, "attack": false},
		],
	}
	if actions != null:
		record["actions"] = actions
	return record


func test_validation_of_actions() -> void:
	var rm := RunManager.new()
	check(rm.validate_replay_record(_record(null))["ok"], "old record without actions is fine")
	check(rm.validate_replay_record(_record([{"tick": 1, "type": "offer", "chest": 3, "index": 0}]))["ok"],
		"well-formed action")
	check(rm.validate_replay_record(_record([{"tick": 1.0, "type": "take_all", "chest": 3.0, "index": -1.0}]))["ok"],
		"numbers loaded from JSON as floats are accepted")
	check(not rm.validate_replay_record(_record("x"))["ok"], "actions must be an array")
	check(not rm.validate_replay_record(_record([{"tick": 2, "type": "offer", "chest": 3, "index": 0}]))["ok"],
		"action past tick_count is rejected")
	check(not rm.validate_replay_record(_record([{"tick": 0, "type": "equip", "chest": 3, "index": 0}]))["ok"],
		"unknown type is rejected")
	check(not rm.validate_replay_record(_record([{"tick": 0, "type": "take", "chest": 3, "index": 0.5}]))["ok"],
		"fractional index is rejected")
	check(not rm.record_action(0, {"type": "offer", "chest": 0, "index": 0}), "no run in progress")
	rm.free()


func test_fractional_action_tick_near_one_is_rejected_in_memory_and_on_disk() -> void:
	var rm := RunManager.new()
	rm.records_dir = main.records_dir
	var record := _record([{"tick": 0.999999, "type": "offer", "chest": 3, "index": 0}])
	check(not rm.validate_replay_record(record)["ok"], "action tick 0.999999 is not an integer")
	var file := FileAccess.open(main.records_dir.path_join("last_run.json"), FileAccess.WRITE)
	file.store_string(JSON.stringify(record, "", true, true))
	file.close()
	check(rm.load_last_run()["ok"], "record can be read for validation")
	check(not rm.validate_replay_record(rm.last_run)["ok"], "disk action tick 0.999999 is rejected")
	rm.free()


func test_inventory_action_payloads_and_tick_order_are_validated() -> void:
	var rm := RunManager.new()
	var actions := [
		{"tick": 0, "type": "queue_use", "item": "healing_potion"},
		{"tick": 0, "type": "equip", "item": "vital_helm", "slot": "helmet"},
		{"tick": 0, "type": "unequip", "slot": "helmet"},
		{"tick": 0, "type": "drop", "item": "vital_helm", "amount": 1},
		{"tick": 0, "type": "hotbar_assign", "slot": 3, "item": "healing_potion"},
		{"tick": 0, "type": "hotbar_use", "slot": 3, "deferred": true},
		{"tick": 0, "type": "flush_uses"},
		{"tick": 1, "type": "use", "item": "healing_potion"},
	]
	check(rm.validate_replay_record(_record(actions))["ok"], "supported inventory actions are accepted")
	for change in [[0, "item", ""], [1, "slot", 1], [2, "slot", ""], [3, "amount", 0],
			[3, "amount", 1.1], [4, "slot", 4], [5, "deferred", 1], [7, "item", {}]]:
		var malformed: Array = actions.duplicate(true)
		malformed[change[0]][change[1]] = change[2]
		check(not rm.validate_replay_record(_record(malformed))["ok"], "malformed payload %s" % [change])
	check(not rm.validate_replay_record(_record([actions.back(), actions.front()]))["ok"],
		"actions must be ordered by tick")
	rm.free()
