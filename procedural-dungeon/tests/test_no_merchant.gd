extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const MenuScene := preload("res://scenes/ui/main_menu.tscn")
const LevelUpScene := preload("res://scenes/ui/level_up_ui.tscn")
const Generator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const ROW := "MarginContainer/VBoxContainer/CoinsSpeedRow/"
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var main: Main


func _config() -> Dictionary:
	return Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)


func _load_main() -> void:
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = "user://test_no_merchant/%d" % Time.get_ticks_usec()
	main.settings_path = ""
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame


func after_each() -> void:
	Main.take_queued_start_seed()
	L10nScript.set_locale("vi", false)
	if is_instance_valid(main):
		var tree := main.get_tree()
		tree.paused = false
		main.queue_free()
		await tree.process_frame


func test_room_types_300_seeds_three_floors() -> void:
	for seed_value in 300:
		for floor_number in range(1, 4):
			var seed := SeedUtils.floor_seed(seed_value, floor_number)
			var config := RunManager.floor_config(_config(), floor_number)
			var dungeon := Generator.generate_dungeon(seed, config)
			check(dungeon["ok"], "Valid floor %d/%d" % [seed_value, floor_number])
			if not dungeon["ok"]:
				continue
			check_eq(dungeon.get("shop_rooms"), true, "Economy flag retained")
			var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed))
			check_eq(types.count(RoomTypes.Type.SHOP), 0, "No shop from generator flag")
			check_eq(RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed), true),
				types, "No shop even when explicit shop flag is true")
			# Merchant assignment uses the same layout and independent RNG stream.
			var legacy := dungeon.duplicate()
			legacy.erase("merchants")
			var shop_types := RoomTypes.assign_room_types(legacy, RoomTypes.room_rng(seed))
			check_eq(shop_types.count(RoomTypes.Type.SHOP), 1, "Missing merchants retains shop")
			check_eq(types.count(RoomTypes.Type.COMBAT), shop_types.count(RoomTypes.Type.COMBAT) + 1,
				"One extra combat room")
			for index in shop_types.size():
				var expected: int = RoomTypes.Type.COMBAT if shop_types[index] == RoomTypes.Type.SHOP else shop_types[index]
				check_eq(types[index], expected, "Only the shop changes type")
			if seed_value < 3:
				config.erase("merchants")
				check_eq(Generator.generate_dungeon(seed, config), legacy, "Identical legacy layout")


func test_validate_merchants() -> void:
	check(not Main.DEFAULT_RUN_CONFIG.has("merchants"), "Legacy defaults retained")
	for bad in [0, 1, "false", 0.0, null, []]:
		var config := _config()
		config["merchants"] = bad
		check(RunConfigValidator.validate(42, config).contains("merchants"), "Run rejects non-boolean")
		check(Generator.check_config(config).contains("merchants"), "Generator rejects non-boolean")
		check(not Generator.generate_dungeon(42, config)["ok"], "No invalid dungeon")
	for enabled in [true, false]:
		var config := _config()
		config["merchants"] = enabled
		check_eq(RunConfigValidator.validate(42, config), "", "Valid boolean")


func _check_no_merchant() -> void:
	var config: Dictionary = main.run_manager.current_run["config"]
	check_eq(config.get("merchants"), false, "New run disables merchants")
	check_eq(config.get("shop_rooms"), true, "New run keeps economy")
	check_eq(config.get("upgrade_cores"), true, "New run keeps levels")
	check(not main.room_types.has(RoomTypes.Type.SHOP), "No shop room")
	check(not is_instance_valid(main.shop_merchant), "No merchant node")
	check(not main.try_interact_with_shop()["ok"], "Cannot open shop")
	check(main.hud.get_interaction_prompt() != L10nScript.t("hud.prompt_shop"), "No merchant prompt")
	check(not main.hud.get_node(ROW + "CoinGroup").visible, "Coin balance hidden")
	check(main.hud.get_node(ROW + "FloorGroup").visible, "Floor still visible")


func test_menu_and_play_again_with_hud() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var menu := MenuScene.instantiate() as MainMenu
	menu.auto_refresh_continue_state = false
	tree.root.add_child(menu)
	await tree.process_frame
	menu.open_seed_entry()
	menu.seed_input.text = "42"
	check(menu.validate_and_queue_seed(), "Menu accepts seed")
	menu.queue_free()
	await _load_main()
	_check_no_merchant()
	var icon: TextureRect = main.hud.get_node("MarginContainer/VBoxContainer/LevelRow/XPCoinIcon")
	check(icon.is_visible_in_tree() and icon.texture != null, "Level coin icon visible")
	for locale in ["vi", "en"]:
		L10nScript.set_locale(locale, false)
		await tree.process_frame
		var expected := "Nhặt xu để lên cấp" if locale == "vi" else "Collect coins to level up"
		check_eq(icon.tooltip_text, expected, "Localized tooltip")
		main.hud.update_icon_tooltip(icon.get_global_rect().get_center())
		check_eq(main.hud.get_icon_tooltip_state()["text"], expected, "Hover tooltip")
	check(main.run_manager.abandon_run()["ok"], "Leave the menu run")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "Start legacy run")
	check(is_instance_valid(main.shop_merchant), "Legacy merchant exists")
	check(main.hud.get_node(ROW + "CoinGroup").visible, "Legacy balance restored")
	check(main.run_manager.end_run(false, "test result")["ok"], "Finish old run")
	main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton").pressed.emit()
	_check_no_merchant()
	check(main.open_pause_menu(), "Open pause menu")
	main.pause_menu.get_node("PanelContainer/VBoxContainer/Buttons/ReplayButton").pressed.emit()
	_check_no_merchant()


func _coin_total(room: int) -> int:
	var total := 0
	var drops: Dictionary = main.room_reward_manager.get_drops()
	for cell in drops:
		if drops[cell]["kind"] == RoomReward.Kind.COIN and main.room_controller.room_at(cell) == room:
			total += int(drops[cell]["amount"])
	return total


func test_level_runs_pay_more_coins_than_shop_runs() -> void:
	await _load_main()
	var totals := {}
	for config in [_config(), Main.DEFAULT_RUN_CONFIG]:
		if not totals.is_empty():
			check(main.run_manager.abandon_run()["ok"], "Leave the first run")
		check(main.start_run(42, config)["ok"], "Start")
		var room := main.room_types.find(RoomTypes.Type.COMBAT)
		main.room_controller.room_locked.emit(room)
		main.room_controller.room_cleared.emit(room)
		var room_coins := _coin_total(room)
		var boss_cell: Vector2i = main.boss.get_cell()
		main.room_reward_manager.drop_boss_coins(boss_cell, false)
		totals[config.get("merchants", true)] = [room_coins, _coin_total(main.room_controller.room_at(boss_cell))]
	check_eq(totals[true][1], 10, "shop runs keep ten boss coins")
	check_eq(totals[false][1], 15, "level runs get fifteen boss coins")
	check_eq(totals[false][0], totals[true][0] + 1, "same room pays one more coin")


func test_enemy_coins_and_sweep_still_level_up() -> void:
	await _load_main()
	check(main.start_run(42, _config())["ok"], "Start")
	var room := main.room_types.find(RoomTypes.Type.COMBAT)
	var cell: Vector2i = main.room_controller.get_room_rect(room).get_center()
	main.player.cell = cell
	main.player.position = main.dungeon_grid.cell_center(cell)
	main.player.moved.emit(cell)
	var first_wave: Array = main._enemies_by_room[room].duplicate()
	var expected_enemy_coins := 0
	for enemy: Enemy in first_wave:
		for drop in RoomReward.enemy_reward(42, enemy.loot_index, enemy.get_archetype(),
				RoomReward.LEVEL_RUN_ENEMY_COIN_CHANCE):
			if drop["kind"] == RoomReward.Kind.COIN:
				expected_enemy_coins += int(drop["amount"])
		enemy.take_damage(99999, main.player)
	check(expected_enemy_coins > 0, "Fixture rolls enemy coins")
	check_eq(_coin_total(room), expected_enemy_coins, "Actual enemy coins on floor")
	for enemy in main._enemies_by_room[room].duplicate():
		if enemy.is_alive():
			enemy.take_damage(99999, main.player)
	var coins := _coin_total(room)
	check(coins >= 5, "Coins enough to level up")
	main.advance_fixed_tick()
	check_eq(_coin_total(room), 0, "Swept all room coins")
	check_eq(main.room_reward_manager.coins, coins, "Sweep credits coin balance")
	var expected_progress := LevelProgress.new()
	expected_progress.add(coins)
	check_eq(main.level_progress.level, expected_progress.level, "Sweep increases level")
	check_eq(main.level_progress.xp, expected_progress.xp, "Sweep increases XP")
	check(not main.room_reward_manager._coin_flights.is_empty(), "Coin flight animation")
	check(main.level_up_ui.visible, "Level-up modal appears")


func test_one_two_three_cards_and_input() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var ui := LevelUpScene.instantiate() as LevelUpUI
	tree.root.add_child(ui)
	var selected: Array[int] = []
	ui.choice_selected.connect(func(index: int) -> void: selected.append(index))
	var levels := {}
	for id in UpgradeCores.CORE_IDS:
		levels[id] = UpgradeCores.max_level(id)
	for count in range(1, 4):
		if count == 2:
			levels["power"] -= 1
		if count == 3:
			levels["vitality"] -= 1
		var offers := UpgradeCores.roll(42, 9, PlayerCharacters.RANGER, levels)
		check_eq(offers.size(), count, "Correct fallback count")
		ui.open_choices(9, offers, levels)
		await tree.process_frame
		await tree.process_frame
		var cards: HBoxContainer = ui.get_node("%Cards")
		var panel: Control = ui.get_node("%Panel")
		check_eq(cards.get_child_count(), count, "Rendered card count")
		check(tree.root.get_visible_rect().encloses(panel.get_global_rect()), "Panel fits viewport")
		for card in cards.get_children():
			check(panel.get_global_rect().encloses(card.get_global_rect()), "Card fits panel")
		for key in [KEY_1, KEY_2, KEY_3, KEY_4]:
			ui.open_choices(9, offers, levels)
			ui._process(1.0)
			var event := InputEventKey.new()
			event.pressed = true
			event.keycode = key
			ui._input(event)
			ui._process(0.5)
			ui.close_choices()
		check_eq(selected, range(count), "Only existing cards accept number keys")
		selected.clear()
	ui.queue_free()
	await tree.process_frame


func _choose_pending() -> void:
	while main.level_up_ui.visible:
		check(main.apply_core_action({"index": 0})["ok"], "Choose recorded core")


func _path_to_combat() -> Array[Vector2i]:
	var previous := {main.player.cell: main.player.cell}
	var queue: Array[Vector2i] = [main.player.cell]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var room: int = main.room_controller.room_at(cell)
		if room >= 0 and main.room_types[room] == RoomTypes.Type.COMBAT:
			var path: Array[Vector2i] = []
			while cell != main.player.cell:
				path.push_front(cell)
				cell = previous[cell]
			return path
		for direction in STEPS:
			var next: Vector2i = cell + direction
			if not previous.has(next) and main.dungeon_grid.is_walkable(next):
				previous[next] = cell
				queue.append(next)
	return []


func _snapshot() -> Array:
	return [main.room_types.duplicate(), main.player.cell, main.player.get_current_hp(),
		main.room_reward_manager.coins, main.level_progress.level, main.level_progress.xp,
		main.player.get_core_levels(), main.enemies_defeated, main.current_floor]


func test_disk_replay_without_merchants() -> void:
	await _load_main()
	# Both timelines get the same deterministic coin fixture at the start.
	main.run_manager.run_started.connect(func(_seed: int, _dungeon: Dictionary) -> void:
		main.room_reward_manager.drop_loot(main.player.cell + Vector2i.RIGHT,
			{"kind": RoomReward.Kind.COIN, "amount": 5})
	)
	check(main.start_run(42, _config())["ok"], "Start replay fixture")
	var coin_cell := main.player.cell + Vector2i.RIGHT
	for tick in 60:
		if main.player.cell == coin_cell:
			break
		main.set_tick_input(Vector2i.RIGHT)
		main.advance_fixed_tick()
	_choose_pending()
	check_eq(main.level_progress.level, 2, "Earned and selected a core")
	check_eq(main.run_manager.current_run["actions"].size(), 1, "Core choice recorded")
	var path := _path_to_combat()
	check(not path.is_empty(), "Path to combat found")
	for cell in path:
		for tick in 60:
			if main.player.cell == cell:
				break
			main.set_tick_input(cell - main.player.cell)
			main.advance_fixed_tick()
		check_eq(main.player.cell, cell, "Recorded movement")
	main.set_tick_input(Vector2i.ZERO)
	for tick in 4000:
		if not main.player.is_alive():
			break
		_choose_pending()
		main.advance_fixed_tick()
	check(not main.player.is_alive(), "Run completes through gameplay")
	var expected := _snapshot()
	var record: Dictionary = main.run_manager.last_run.duplicate(true)
	check_eq(record.get("status"), "completed", "Completed record saved")
	main.run_manager.last_run = {}
	main.run_manager.load_last_run()
	check_eq(main.run_manager.last_run["config"]["merchants"], false, "Flag persisted on disk")
	check(main.replay_last_run()["ok"], "Replay from disk")
	main.advance_fixed_ticks(int(record["tick_count"]))
	check_eq(_snapshot(), expected, "Same gameplay state after replay")
	check_eq(main.run_manager.last_run["won"], record["won"], "Same outcome")
	check_eq(main.run_manager.last_run["reason"], record["reason"], "Same result reason")
	check(not is_instance_valid(main.shop_merchant), "Replay has no merchant")
	check(not main.hud.get_node(ROW + "CoinGroup").visible, "Replay hides balance")
