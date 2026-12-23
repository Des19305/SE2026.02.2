extends "res://tests/test_case.gd"
## New runs have no gear: rooms drop none, the bag hides its slots and a
## treasure chest gives one upgrade core.

const MainScene := preload("res://main.tscn")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const Translations := preload("res://scripts/localization/translations.gd")
const SLOTS := "MarginContainer/VBoxContainer/EquipmentSection"

var main: Main


func _config(character: String = PlayerCharacters.RANGER) -> Dictionary:
	return PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true), character)


func _start(run_seed: int = 42, config: Dictionary = _config()) -> void:
	if not is_instance_valid(main):
		main = MainScene.instantiate()
		main.auto_start_run = false
		main.records_dir = "user://test_core_chest/%d" % Time.get_ticks_usec()
		main.settings_path = ""
		var tree := Engine.get_main_loop() as SceneTree
		tree.root.add_child(main)
		main.set_process(false)
		await tree.process_frame
	if main.run_manager.current_run.get("status", "") == "in_progress":
		check(main.run_manager.abandon_run()["ok"], "Leave the previous run")
	check(main.start_run(run_seed, config)["ok"], "Start run")


func after_each() -> void:
	if is_instance_valid(main):
		var tree := main.get_tree()
		tree.paused = false
		main.queue_free()
		await tree.process_frame


func _stand_by_chest() -> TreasureChest:
	var chest: TreasureChest = main.get_treasure_chests()[0]
	for step in [Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP]:
		if main.dungeon_grid.is_walkable(chest.cell + step):
			main.player.cell = chest.cell + step
			break
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main.player.moved.emit(main.player.cell)
	return chest


func test_chest_gives_one_core_to_both_characters() -> void:
	for character in PlayerCharacters.IDS:
		await _start(42, _config(character))
		var chest := _stand_by_chest()
		check(chest.holds_core and chest.loot_items.is_empty(), "Chest holds a core, no items")
		check(main.try_interact_with_chest()["ok"], "Open chest")
		check(main.level_up_ui.visible and main.get_tree().paused, "Cards shown and game paused")
		check(not main.chest_loot_ui.visible, "Old chest window stays closed")
		check_eq(main.level_up_ui.get_node("%Title").text, L10nScript.t("core.chest"), "Chest title")
		var offers := main._chest_core_offers(chest)
		check_eq(offers.size(), 3, "Three cards")
		for id in offers:
			check(UpgradeCores.CORES[id]["character"] in ["", character], "Card fits %s" % character)
		main.level_up_ui._process(1.0)
		main.level_up_ui._select(1)
		main.level_up_ui._process(0.5)
		check_eq(main.player.get_core_levels(), {offers[1]: 1}, "Exactly the chosen core")
		check(not main.level_up_ui.visible and not main.get_tree().paused, "Game resumes")
		check_eq([main.level_progress.level, main.level_progress.pending], [1, 0], "Chest does not use up a level")
		check_eq(main.run_manager.current_run["actions"].size(), 1, "One recorded action")
		check(not main.try_interact_with_chest()["ok"], "Empty chest does not open again")
		var again := {"type": "offer", "chest": chest.room_index, "index": 0}
		check_eq(main.apply_chest_action(again)["error"], "already_chosen", "No second core")
		check_eq(main.player.get_core_levels().size(), 1, "Still one core")


func test_chest_rejects_bad_actions() -> void:
	await _start()
	var chest: TreasureChest = main.get_treasure_chests()[0]
	var action := {"type": "offer", "chest": chest.room_index, "index": 0}
	check_eq(main.apply_chest_action(action)["error"], "out_of_range", "Too far away")
	_stand_by_chest()
	action["index"] = 3
	check_eq(main.apply_chest_action(action)["error"], "invalid_index", "No fourth card")
	action["type"] = "take_all"
	check_eq(main.apply_chest_action(action)["error"], "choose_one", "Cannot take everything")
	check(main.player.get_core_levels().is_empty() and not chest.is_opened(), "Nothing changed")


func test_chest_with_every_core_maxed_heals() -> void:
	await _start()
	_stand_by_chest()
	for id in UpgradeCores.CORE_IDS:
		main.player._core_levels[id] = UpgradeCores.max_level(id)
	main.player._current_hp = 40
	check(main.try_interact_with_chest()["ok"], "Open chest")
	check_eq(main.level_up_ui._offers, ["heal"], "Only the heal card")
	main.level_up_ui._process(1.0)
	main.level_up_ui._select(0)
	main.level_up_ui._process(0.5)
	check_eq(main.player.get_current_hp(), 70, "Heals 30")
	check(not main.level_up_ui.visible, "Closed")


func test_chest_core_selection_preserves_across_pause_and_settings() -> void:
	await _start()
	_stand_by_chest()
	check(main.try_interact_with_chest()["ok"], "Open chest")
	main.level_up_ui._process(1.0)
	var offers_before: Array[String] = main.level_up_ui._offers.duplicate()
	check(main.level_up_ui.visible and main.level_up_ui.is_open() and main.get_tree().paused, "Chest core modal open")
	# ESC opens PauseMenu and hides Chest Core modal
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.level_up_ui._input(esc)
	check(main.pause_menu.is_pause_open() and main.pause_menu.visible, "PauseMenu open")
	check(not main.level_up_ui.visible and main.level_up_ui.is_open() and main.get_tree().paused, "Chest core modal hidden and paused")
	# Open Settings -> Chest core modal stays hidden
	main._on_pause_settings_requested()
	check(main.settings_ui.is_panel_open() and not main.level_up_ui.visible and main.get_tree().paused, "Settings open, chest core hidden")
	# Close Settings -> PauseMenu visible, Chest core modal stays hidden
	main.handle_escape()
	check(main.pause_menu.visible and not main.level_up_ui.visible and main.get_tree().paused, "Back to PauseMenu")
	# Continue -> Chest core modal restored with exact same offers
	main._on_pause_continue_requested()
	check(main.level_up_ui.visible and main.level_up_ui.is_open() and main.get_tree().paused, "Chest core modal restored")
	check_eq(main.level_up_ui._offers, offers_before, "Chest offers unchanged")
	# Select core 0 -> applies once and resumes
	main.level_up_ui._select(0)
	main.level_up_ui._process(0.5)
	check_eq(main.player.get_core_levels(), {offers_before[0]: 1}, "Chosen chest core applied once")
	check(not main.level_up_ui.visible and not main.get_tree().paused, "Game resumes after chest core choice")


func test_chest_cards_are_seeded_and_differ_from_level_up() -> void:
	var same := 0
	for run_seed in 200:
		var chest := UpgradeCores.roll(run_seed, 2, "ranger", {}, "treasure_chest_1")
		check_eq(UpgradeCores.roll(run_seed, 2, "ranger", {}, "treasure_chest_1"), chest, "Repeatable")
		same += int(chest == UpgradeCores.roll(run_seed, 2, "ranger", {}))
		same += int(chest == UpgradeCores.roll(run_seed, 2, "ranger", {}, "treasure_chest_2"))
	check(same < 20, "Independent streams, %d of 400 equal" % same)


func _clear_rooms() -> Dictionary:
	var kinds := {}
	for room in main.room_types.size():
		if main.room_types[room] != RoomTypes.Type.COMBAT:
			continue
		main.room_reward_manager._drops.clear()
		main.room_reward_manager._fought_rooms[room] = true
		main.room_reward_manager._on_room_cleared(room, main.room_controller.get_instance_id())
		for drop in main.room_reward_manager.get_drops().values():
			kinds[drop["kind"]] = int(kinds.get(drop["kind"], 0)) + 1
	return kinds


func test_rooms_drop_no_gear() -> void:
	var legacy := _config()
	legacy.erase("equipment")
	var old_total := {}
	var new_total := {}
	for run_seed in 12:
		for pair in [[legacy, old_total], [_config(), new_total]]:
			await _start(run_seed, pair[0])
			var kinds := _clear_rooms()
			for kind in kinds:
				pair[1][kind] = int(pair[1].get(kind, 0)) + kinds[kind]
	check(old_total.get(RoomReward.Kind.EQUIPMENT, 0) > 0, "Fixture seeds drop gear under the old rule")
	check(not new_total.has(RoomReward.Kind.EQUIPMENT), "No gear in new runs")
	old_total.erase(RoomReward.Kind.EQUIPMENT)
	check_eq(new_total, old_total, "Coins, hearts and potions are unchanged")


func test_bag_hides_gear_slots_only_in_new_runs() -> void:
	await _start()
	var section: Control = main.inventory_ui.get_node(SLOTS)
	check(not section.visible, "Slots hidden")
	check(main.inventory_manager.add_item("healing_potion", 1), "Flasks still go in the bag")
	check(main.inventory_ui.open_inventory(), "Bag opens")
	check(main.inventory_ui.select_item("healing_potion"), "Flask can be selected")
	check(not section.visible, "Slots stay hidden after a refresh")
	main.inventory_ui.close_inventory()
	await _start(42, Main.DEFAULT_RUN_CONFIG)
	check(section.visible, "Old runs keep the slots")
	check(not main.get_treasure_chests()[0].holds_core, "Old runs keep item chests")
	for bad in [0, "false", null]:
		var config := _config()
		config["equipment"] = bad
		check(RunConfigValidator.validate(42, config).contains("equipment"), "Flag must be a boolean")


func test_chest_choice_replays_from_disk() -> void:
	await _start()
	# Both timelines start next to the chest, then the choice comes from the record.
	main.run_manager.run_started.connect(func(_seed: int, _dungeon: Dictionary) -> void: _stand_by_chest())
	check(main.run_manager.abandon_run()["ok"], "Restart with the fixture")
	check(main.start_run(42, _config())["ok"], "Start")
	main.advance_fixed_ticks(20)
	check(main.try_interact_with_chest()["ok"], "Open chest")
	main.level_up_ui._process(1.0)
	main.level_up_ui._select(2)
	main.level_up_ui._process(0.5)
	main.advance_fixed_ticks(20)
	var cores := main.player.get_core_levels()
	check_eq(cores.size(), 1, "Got a core")
	check(main.run_manager.end_run(false, "test")["ok"], "Finish")
	main.get_tree().paused = false
	main.run_manager.last_run = {}
	main.run_manager.load_last_run()
	check_eq(main.run_manager.last_run["config"]["equipment"], false, "Flag saved")
	check(main.replay_last_run()["ok"], "Replay from disk")
	check(main.player.get_core_levels().is_empty(), "Replay starts without cores")
	main.advance_fixed_ticks(30)
	check_eq(main.player.get_core_levels(), cores, "Same core at the same moment")
	check(not main.level_up_ui.visible, "Replay does not ask again")


## Contract for anyone adding a core (docs/upgrade-cores-design.md): a missing
## name, icon or character ID fails here with the core's ID in the message.
func test_every_core_is_complete() -> void:
	var ids := UpgradeCores.CORE_IDS.duplicate()
	ids.sort()
	var keys: Array[String] = []
	keys.assign(UpgradeCores.CORES.keys())
	keys.sort()
	check_eq(ids, keys, "CORE_IDS and CORES list the same cores")
	for id in UpgradeCores.CORES:
		var core: Dictionary = UpgradeCores.CORES[id]
		check(core["max_level"] is int and core["max_level"] > 0, "%s: max_level" % id)
		check(core["character"] == "" or PlayerCharacters.has(core["character"]), "%s: unknown character" % id)
		check(core["attack"] is bool, "%s: attack flag" % id)
		check(HudIcons.CORE_SYMBOLS.has(id) or id == "wide_slash", "%s: icon in HudIcons.CORE_SYMBOLS" % id)
		for locale in ["vi", "en"]:
			for field in ["name", "description"]:
				check(Translations.CATALOG[locale].has("core.%s.%s" % [id, field]), "%s: %s %s" % [id, locale, field])
			L10nScript.set_locale(locale, false)
			for level in range(1, core["max_level"] + 1):
				check(not UpgradeCores.describe(id, level).contains("%d"), "%s: description placeholder" % id)
	L10nScript.set_locale("vi", false)
	for character in PlayerCharacters.IDS:
		check(UpgradeCores.available(character, {}).size() >= 3, "%s has enough cores" % character)
