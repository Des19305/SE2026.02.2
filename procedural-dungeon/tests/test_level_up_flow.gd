extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const RunManager := preload("res://scripts/run_management/run_manager.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
var main: Main

func _start(enabled: bool = true) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = "user://level_up_flow/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	if enabled:
		config["upgrade_cores"] = true
	check(main.start_run(42, config)["ok"], "Start run")
	main.camera_director.intro_active = false

func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame

func _coins(amount: int) -> void:
	main.room_reward_manager.drop_loot(main.player.cell, {"kind": RoomReward.Kind.COIN, "amount": amount})
	main.room_reward_manager._on_player_moved(main.player.cell)

func test_two_levels_and_pause() -> void:
	await _start()
	_coins(12)
	main.advance_fixed_tick()
	check_eq(main.level_progress.level, 3, "Level")
	check_eq(main.level_progress.pending, 2, "Two pending")
	check(main.get_tree().paused, "Paused")
	check(main.level_up_ui.visible, "Modal")
	var tick := main.current_tick
	main.advance_fixed_ticks(10)
	check_eq(main.current_tick, tick, "No ticks while paused")
	check(main.apply_core_action({"index": 0})["ok"], "First selection")
	check_eq(main.level_progress.pending, 1, "One remaining")
	check(main.get_tree().paused, "Still paused")
	check(main.apply_core_action({"index": 0})["ok"], "Second selection")
	check_eq(main.level_progress.pending, 0, "All spent")
	check(not main.get_tree().paused, "Resume")
	check_eq(main.run_manager.current_run["actions"].size(), 2, "Recorded")

func test_old_config() -> void:
	await _start(false)
	_coins(12)
	main.advance_fixed_tick()
	check_eq(main.level_progress.level, 1, "No XP in old runs")
	check(not main.level_up_ui.visible, "No modal")
	check(main.player.is_skill_ready("fan_shot"), "Q available")

func test_death_suppresses_level_up() -> void:
	await _start()
	_coins(5)
	main.player.take_damage(999)
	main.advance_fixed_tick()
	check(not main.level_up_ui.visible, "Dead player has no modal")

func test_skill_locked_then_unlocked() -> void:
	await _start()
	check_eq(main.player.use_active_skill("fan_shot")["error"], "skill_locked", "Q locked")
	check(main.player.gain_core("fan_shot")["ok"], "Unlock Q")
	var result := main.player.use_active_skill("fan_shot")
	check(result["ok"], "Q fires")
	check_eq(result["projectiles"].size(), 3, "Three projectiles")

func test_skill_bar_shows_only_unlocked_skills() -> void:
	await _start()
	var bar: Node = main.hud.get_skill_bar()
	bar._process(0.0)
	check(not bar.visible, "Bar hidden while Q and E are locked")
	main.player.gain_core("explosive_arrow")
	bar._process(0.0)
	check(bar.visible, "Bar shown after the first unlock")
	check_eq(bar.get_skill_slot_count(), 1, "One slot")
	check_eq(bar.get_skill_slot_state(0)["key"], "E", "Slot of the unlocked skill")

func test_help_panel_stays_closed_during_core_choice() -> void:
	await _start()
	_coins(5)
	main.advance_fixed_tick()
	check(main.level_up_ui.visible, "Modal")
	var press := InputEventKey.new()
	press.keycode = KEY_H
	press.pressed = true
	main.hud.get_help_panel()._unhandled_key_input(press)
	check(not main.hud.get_help_panel().is_panel_open(), "H ignored while choosing")
	check(main.get_tree().paused, "Still paused")


func test_pause_menu_preserves_core_selection() -> void:
	await _start()
	_coins(5)
	main.advance_fixed_tick()
	check(main.level_up_ui.visible and main.level_up_ui.is_open() and main.get_tree().paused, "Core modal open and paused")
	# Advance past input guard and appear animation
	main.level_up_ui._process(0.5)
	var offers_before: Array[String] = main.level_up_ui._offers.duplicate()
	var appear_before: float = main.level_up_ui._appear_elapsed
	# Verify layer ordering: Settings > PauseMenu > LevelUpUI
	var settings_layer := main.settings_ui.get_parent() as CanvasLayer
	var pause_layer := main.pause_menu.get_parent() as CanvasLayer
	var core_layer := main.level_up_ui.get_parent() as CanvasLayer
	check(settings_layer.layer > pause_layer.layer and pause_layer.layer > core_layer.layer, "Layer order Settings > Pause > Core")
	# 1. Open PauseMenu via ESC on LevelUpUI -> LevelUpUI hides
	var esc := InputEventKey.new()
	esc.keycode = KEY_ESCAPE
	esc.pressed = true
	main.level_up_ui._input(esc)
	check(main.pause_menu.is_pause_open() and main.pause_menu.visible, "PauseMenu opens over core modal")
	check(not main.level_up_ui.visible and main.level_up_ui.is_open(), "Core modal hidden but logically open")
	check(main.get_tree().paused, "Gameplay remains paused")
	# Keys 1/2/3 and mouse clicks must not select a core while PauseMenu is open
	var key1 := InputEventKey.new()
	key1.keycode = KEY_1
	key1.pressed = true
	main.level_up_ui._input(key1)
	main.level_up_ui.get_node("%Cards").get_child(0).pressed.emit()
	main.level_up_ui._process(0.5)
	check_eq(main.level_progress.pending, 1, "Pending core unchanged while PauseMenu open")
	# 2. Open Settings from PauseMenu -> Core modal stays hidden
	main._on_pause_settings_requested()
	check(main.settings_ui.is_panel_open(), "Settings opens from PauseMenu")
	check(not main.pause_menu.visible and not main.level_up_ui.visible, "PauseMenu and Core modal hidden while Settings open")
	check(main.get_tree().paused, "Gameplay remains paused in Settings")
	# Keys 1/2/3 and mouse clicks must not select a core while Settings is open
	main.level_up_ui._input(key1)
	main.level_up_ui.get_node("%Cards").get_child(1).pressed.emit()
	main.level_up_ui._process(0.5)
	check_eq(main.level_progress.pending, 1, "Pending core unchanged while Settings open")
	# Change language in Settings while Core modal is hidden
	var L10nScript := preload("res://scripts/localization/l10n.gd")
	var prev_locale := L10nScript.get_locale()
	var next_locale := "en" if prev_locale != "en" else "vi"
	L10nScript.set_locale(next_locale, false)
	check(not main.level_up_ui.visible, "Locale change does not reveal hidden Core modal")
	# 3. Close Settings -> returns to PauseMenu, Core modal stays hidden
	main.handle_escape()
	check(not main.settings_ui.is_panel_open() and main.pause_menu.is_pause_open() and main.pause_menu.visible, "Settings returns to PauseMenu")
	check(not main.level_up_ui.visible and main.get_tree().paused, "Core modal still hidden and game paused")
	# 4. Close PauseMenu (Continue) -> Core modal reappears with identical offers, updated locale, no animation reset
	main._on_pause_continue_requested()
	check(not main.pause_menu.is_pause_open() and not main.pause_menu.visible, "PauseMenu closed")
	check(main.level_up_ui.visible and main.level_up_ui.is_open() and main.get_tree().paused, "Core modal restored and paused")
	check_eq(main.level_up_ui._offers, offers_before, "Offers unchanged after Pause/Settings round-trip")
	check_eq(main.level_up_ui._appear_elapsed, appear_before, "Appear animation not replayed")
	check_eq(main.level_up_ui.get_node("%Title").text, L10nScript.t("core.level_up", [2]), "Locale updated on hidden Core modal")
	# 5. Now select the core: applies once and resumes gameplay
	main.level_up_ui._input(key1)
	main.level_up_ui._process(0.5)
	check_eq(main.level_progress.pending, 0, "Pending core consumed")
	check(not main.level_up_ui.visible and not main.level_up_ui.is_open() and not main.get_tree().paused, "Resumes after selection")
	L10nScript.set_locale(prev_locale, false)

func test_action_validation() -> void:
	for index in [-1, 3, 0.5]:
		check(not RunManager._is_valid_action({"tick": 1, "type": "core", "index": index}, 2), "Invalid index")
	check(not RunManager._is_valid_action({"tick": 1, "type": "core"}, 2), "Missing index")
	for index in range(3):
		check(RunManager._is_valid_action({"tick": 1, "type": "core", "index": index}, 2), "Valid index")


func _choose_pending() -> void:
	while main.level_progress.pending > 0 and main.level_up_ui.visible:
		var offers := main._core_offers()
		var index := offers.find("fan_shot")
		if index < 0:
			index = offers.find("vitality")
		check(main.apply_core_action({"index": maxi(index, 0)})["ok"], "Choose pending core")


func _path_to(goal: Vector2i, neighbor: bool = false, safe: bool = false) -> Array[Vector2i]:
	var start := main.player.cell
	var previous := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		var diff := (at - goal).abs()
		if (neighbor and diff.x + diff.y == 1) or (not neighbor and at == goal):
			var path: Array[Vector2i] = []
			while at != start:
				path.push_front(at)
				at = previous[at]
			return path
		for dir in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = at + dir
			if previous.has(next) or not main.dungeon_grid.is_walkable(next):
				continue
			var room: int = main.room_controller.room_at(next)
			if safe and room >= 0 and main.room_types[room] in [RoomTypes.Type.COMBAT, RoomTypes.Type.BOSS] and main.room_controller.get_state(room) != main.room_controller.State.CLEARED:
				continue
			previous[next] = at
			queue.append(next)
	return []


func _walk_to(goal: Vector2i, neighbor: bool = false) -> bool:
	var path := _path_to(goal, neighbor, true)
	for at in path:
		for tick in 60:
			if main.player.cell == at:
				break
			_choose_pending()
			if main.camera_director.intro_active:
				main._finish_boss_intro()
			main.set_tick_input(at - main.player.cell)
			main.advance_fixed_tick()
		if main.player.cell != at:
			return false
	var diff := (main.player.cell - goal).abs()
	return diff.x + diff.y == (1 if neighbor else 0)


func _enter_combat() -> bool:
	var shortest: Array[Vector2i] = []
	for room in main.room_types.size():
		if main.room_types[room] != RoomTypes.Type.COMBAT:
			continue
		if main.room_controller.get_state(room) == main.room_controller.State.CLEARED:
			continue
		var path := _path_to(main.room_controller.get_room_rect(room).get_center())
		if not path.is_empty() and (shortest.is_empty() or path.size() < shortest.size()):
			shortest = path
	for at in shortest:
		for tick in range(60):
			var room: int = main.room_controller.get_current_room()
			if room >= 0 and main.room_types[room] == RoomTypes.Type.COMBAT:
				return true
			if main.player.cell == at:
				break
			_choose_pending()
			main.set_tick_input(at - main.player.cell)
			main.advance_fixed_tick()
	return false


func _snapshot() -> Array:
	return [main.player.get_current_hp(), main.room_reward_manager.coins,
		main.level_progress.level, main.level_progress.xp, main.player.get_core_levels(),
		main.player.cell, main.enemies_defeated, main.current_floor]


func test_replay_core_choices_from_disk() -> void:
	await _start()
	# Use a deterministic fixture on both timelines, then collect the actual floor drop by movement.
	var fixture := func(_seed: int, _dungeon: Dictionary) -> void:
		var target := main.player.cell + Vector2i.RIGHT
		main.room_reward_manager.drop_loot(target, {"kind": RoomReward.Kind.COIN, "amount": 110})
	main.run_manager.run_started.connect(fixture)
	check(main.run_manager.abandon_run()["ok"], "Abandon setup run")
	check(main.start_run(13, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Restart fixture")
	var at := main.player.cell + Vector2i.RIGHT
	check(_walk_to(at), "Collect fixture coins through ticks")
	_choose_pending()
	check(main.level_progress.level > 1, "Level gained")
	check(main.player.get_core_level("fan_shot") > 0, "Q unlocked by chosen card")
	check(_walk_to(main.shop_merchant.cell, true), "Walk to shop through recorded inputs")
	check(main.try_interact_with_shop()["ok"], "Open merchant")
	var core_index := -1
	for i in main.shop_merchant.goods.size():
		if main.shop_merchant.goods[i].get("offer", false):
			core_index = i
			break
	check(core_index >= 0, "Merchant sells core")
	check(main.shop_ui.buy_at(core_index)["ok"], "Buy core")
	main.shop_ui.close_shop()
	main.set_tick_input(Vector2i.ZERO, false, false, Vector2i.RIGHT, Vector2.RIGHT, ["fan_shot"])
	main.advance_fixed_tick()
	check(main.player.get_skill_cooldown_ticks_remaining("fan_shot") > 0, "Q was actually used")
	check(_enter_combat(), "Enter combat with recorded movement")
	main.player.set_auto_target_enabled(true)
	for tick in range(8000):
		_choose_pending()
		if not main.player.is_alive():
			break
		var target := main.player.find_nearest_valid_target()
		if target == null and main.room_controller != null:
			for candidate in main._enemies_by_room.get(main.room_controller.get_current_room(), []):
				if is_instance_valid(candidate) and candidate.is_alive():
					target = candidate
					break
		if target == null:
			if not _enter_combat():
				break
			continue
		var move := Vector2i.ZERO
		if target != null:
			var path := _path_to(target.get_cell())
			if not path.is_empty():
				move = path[0] - main.player.cell
		var should_attack: bool = main.enemies_defeated == 0 or (target is Enemy and (target as Enemy).get_archetype() == Enemy.Archetype.POISON_SLIME)
		main.set_tick_input(move, should_attack)
		main.advance_fixed_tick()
	check(not main.player.is_alive(), "Complete the run through combat")
	check(main.enemies_defeated > 0, "Defeated enemies in the recorded run")
	var expected := _snapshot()
	var expected_result: Array = [main.run_manager.last_run["status"], main.run_manager.last_run["won"], main.run_manager.last_run["reason"]]
	var ticks: int = main.run_manager.last_run["tick_count"]
	main.run_manager.last_run = {}
	main.run_manager.load_last_run()
	check(main.replay_last_run()["ok"], "Reload persisted record")
	main.advance_fixed_ticks(ticks)
	check_eq(_snapshot(), expected, "Replay restores core progression")
	check_eq([main.run_manager.last_run["status"], main.run_manager.last_run["won"], main.run_manager.last_run["reason"]], expected_result, "Same completed result")
	check(not main.level_up_ui.visible and not main.get_tree().paused, "Replay does not pause for core choices")

func test_victory_suppresses_level_up() -> void:
	await _start()
	_coins(5)
	check(main.run_manager.end_run(true, "test victory")["ok"], "Win")
	main.advance_fixed_tick()
	check(not main.level_up_ui.visible, "Won run has no modal")

func _boost_for_floor_test(_seed: int, _dungeon: Dictionary) -> void:
	main.player._max_hp = 10000
	main.player._current_hp = 3000


func test_continue_floor_two_keeps_progress() -> void:
	await _start()
	main.run_manager.run_started.connect(_boost_for_floor_test)
	check(main.run_manager.abandon_run()["ok"], "Abandon setup")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Start floor fixture")
	var tree := Engine.get_main_loop() as SceneTree
	for tick in range(20000):
		if main.current_floor == 2:
			break
		_choose_pending()
		if main.camera_director.intro_active:
			main._finish_boss_intro()
		var goal := main.get_staircase_cell()
		if goal.x < 0 and is_instance_valid(main.boss):
			goal = main.boss.get_cell()
		var path := _path_to(goal)
		var direction := path[0] - main.player.cell if not path.is_empty() else Vector2i.ZERO
		var aim := Vector2.ZERO
		var best := 8.0
		for target in main._get_auto_target_candidates():
			if not is_instance_valid(target) or not target.has_method("get_cell"):
				continue
			var offset := Vector2(target.get_cell() - main.player.cell)
			if offset.length() < best:
				best = offset.length()
				aim = offset
		main.set_tick_input(direction, aim != Vector2.ZERO, false, Vector2i.ZERO, aim)
		main.advance_fixed_tick()
		if tick % 30 == 0:
			await tree.process_frame
	check_eq(main.current_floor, 2, "Reached floor 2 by recorded inputs")
	check(main.level_progress.level > 1, "Earned levels on floor 1")
	var before := _snapshot()
	var pending := main.level_progress.pending
	var tick_count := main.current_tick
	var result := main.continue_from_checkpoint()
	check(result["ok"], "Continue checkpoint: %s" % result.get("error", ""))
	check_eq(_snapshot(), before, "Floor 2 progress reconstructed")
	check_eq(main.level_progress.pending, pending, "Pending choices reconstructed")
	check_eq(main.current_tick, tick_count, "Tick restored")

func test_fallback_cards_do_not_gain_xp() -> void:
	await _start()
	for id in UpgradeCores.CORE_IDS:
		main.player._core_levels[id] = UpgradeCores.max_level(id)
	main.player._max_hp = 200
	main.player._current_hp = 160
	_coins(12)
	main.advance_fixed_tick()
	check_eq(main._core_offers(), ["heal"], "All cores capped")
	check(not main.apply_core_action({"index": 1})["ok"], "No second card")
	check(main.apply_core_action({"index": 0})["ok"], "Fallback heal")
	check_eq(main.player.get_current_hp(), 190, "Heals 30")
	check(main.apply_core_action({"index": 0})["ok"], "Second fallback heal")
	check_eq(main.player.get_current_hp(), 200, "Healing respects max HP")
	check_eq(main.room_reward_manager.coins, 12, "Healing grants no coins")
	check_eq(main.level_progress.xp, 0, "Fallback grants no XP")
	check_eq(main.level_progress.pending, 0, "No pending choices")


func test_menu_new_game_enables_cores() -> void:
	Main.queue_start_seed(42)
	main = MainScene.instantiate()
	main.records_dir = "user://level_up_menu/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	check_eq(main.run_manager.current_run["config"].get("upgrade_cores"), true, "New game flag")
	check(main.player.cores_enabled, "New game enables cores")
	check(not main.player.is_skill_ready("fan_shot"), "Initially locked")
	_coins(5)
	main.advance_fixed_tick()
	check(main.sound_manager.history.has("level_up"), "Level-up sound played")
	check(main.get_tree().paused, "Modal paused the game")
	check(main.sound_manager._players.any(func(p: AudioStreamPlayer) -> bool:
		return p.stream == main.sound_manager._streams["level_up"] and p.process_mode == Node.PROCESS_MODE_ALWAYS
	), "Level-up sound continues while paused")
