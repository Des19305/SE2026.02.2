extends "res://tests/test_case.gd"

const ResultPopupScene := preload("res://scenes/ui/result_popup.tscn")
const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")

var popup


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	popup = ResultPopupScene.instantiate()
	tree.root.add_child(popup)
	await tree.process_frame


func after_each() -> void:
	if is_instance_valid(popup):
		popup.queue_free()
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame
	popup = null


func test_victory_result_presents_reason_and_seed() -> void:
	popup.show_result(true, "boss defeated", 42, 125.8, 7, 3, 29)

	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/TitleLabel").text,
		"Chiến thắng",
		"Victory title"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/ReasonLabel").text,
		"Lý do: Đã hạ boss",
		"Victory reason"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/SeedLabel").text,
		"Seed: 42",
		"Victory seed"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/PlayTimeLabel").text,
		"Thời gian chơi: 02:05",
		"Victory play time"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/EnemiesDefeatedLabel").text,
		"Kẻ địch hạ gục: 7",
		"Victory enemies defeated"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/ItemsCollectedLabel").text,
		"Vật phẩm nhặt được: 3",
		"Victory items collected"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/CoinsLabel").text,
		"Xu: 29",
		"Victory coins"
	)
	check(popup.visible, "Popup becomes visible")
	check_eq(
		popup.get_display_state(),
		{
			"won": true,
			"outcome": "Victory",
			"reason": "boss defeated",
			"seed": "42",
			"play_time": "02:05",
			"play_time_seconds": 125.8,
			"play_time_text": "02:05",
			"enemies_defeated": 7,
			"items_collected": 3,
			"coins": 29,
			"visible": true,
		},
		"Victory display state"
	)


func test_hour_play_time_formats_with_three_components() -> void:
	popup.show_result(false, "player died", 73, 3661.0, 2, 4, 31)

	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/PlayTimeLabel").text,
		"Thời gian chơi: 01:01:01",
		"Hour play time"
	)
	check_eq(popup.get_enemies_defeated(), 2, "Enemies defeated getter")
	check_eq(popup.get_items_collected(), 4, "Items collected getter")
	check_eq(popup.get_display_state()["coins"], 31, "Coins display state")


func test_reason_follows_the_language_and_keeps_unknown_text() -> void:
	var label: Label = popup.get_node("PanelContainer/VBoxContainer/ReasonLabel")
	popup.show_result(false, "player died", 73)
	L10nScript.set_locale(L10nScript.LOCALE_EN, false)
	check_eq(label.text, "Reason: You died", "English reason")
	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	check_eq(label.text, "Lý do: Bạn đã gục ngã", "Vietnamese reason")
	check_eq(popup.get_display_state()["reason"], "player died", "the recorded reason stays as it was")
	popup.show_result(false, "Floor 2 failed: no room", 73)
	check_eq(label.text, "Lý do: Floor 2 failed: no room", "an error without a translation is still shown")


func test_defeat_result_presents_reason_and_seed() -> void:
	popup.show_result(false, "player died", 73)

	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/TitleLabel").text,
		"Thất bại",
		"Defeat title"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/ReasonLabel").text,
		"Lý do: Bạn đã gục ngã",
		"Defeat reason"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/SeedLabel").text,
		"Seed: 73",
		"Defeat seed"
	)
	check_eq(popup.get_display_state()["coins"], 0, "Omitted coins default to zero")


func test_result_buttons_emit_existing_action_signals() -> void:
	var replay_events: Array = []
	var new_run_events: Array = []
	var back_events: Array = []
	popup.replay_requested.connect(func() -> void: replay_events.append(true))
	popup.new_run_requested.connect(func() -> void: new_run_events.append(true))
	popup.back_to_menu_requested.connect(func() -> void: back_events.append(true))

	popup.get_node("PanelContainer/VBoxContainer/Buttons/ReplayButton").emit_signal("pressed")
	popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton").emit_signal("pressed")
	popup.get_node("PanelContainer/VBoxContainer/Buttons/BackToMenuButton").emit_signal("pressed")

	check_eq(replay_events.size(), 1, "Replay button emits replay request")
	check_eq(new_run_events.size(), 1, "Play Again button emits new-run request")
	check_eq(back_events.size(), 1, "Back to Menu button emits back-to-menu request")
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton").text,
		"Chơi lại",
		"Second action is labeled Play Again"
	)


func test_error_state_keeps_popup_visible() -> void:
	popup.show_result(false, "player died", 73)
	popup.set_error("Generation failed")

	var error_label: Label = popup.get_node("PanelContainer/VBoxContainer/ErrorLabel")
	check(popup.visible, "Error does not hide popup")
	check(error_label.visible, "Error label becomes visible")
	check_eq(error_label.text, "Generation failed", "Error text")


func test_main_instantiates_hidden_result_popup() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	check(main.result_popup != null, "Main instantiates ResultPopup")
	check(main.result_popup is ResultPopup, "Main ResultPopup resolves to the popup script")
	check(not main.result_popup.visible, "ResultPopup starts hidden")

	main.queue_free()
	await tree.process_frame


func test_main_tracks_enemy_and_item_result_values() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var enemy := EnemyScript.new()
	main.dungeon_renderer.add_child(enemy)
	var enemy_setup: Dictionary = enemy.setup(main.dungeon_grid, main.dungeon_grid.start_cell, 20)
	check(enemy_setup["ok"], "Enemy result fixture is initialized")
	main._combat_targets_by_cell[enemy.cell] = enemy
	enemy.died.connect(main._on_combat_target_died.bind(enemy.cell, enemy))
	enemy.take_damage(20, null)
	main._on_combat_target_died(null, enemy.cell, enemy)

	var dummy := CombatDummyScript.new()
	main.dungeon_renderer.add_child(dummy)
	var dummy_cell: Vector2i = main.dungeon_grid.start_cell + Vector2i.RIGHT
	dummy.setup(dummy_cell, main.dungeon_grid, 20)
	main._combat_targets_by_cell[dummy_cell] = dummy
	dummy.died.connect(main._on_combat_target_died.bind(dummy_cell, dummy))
	dummy.take_damage(20, null)

	main._on_equipment_collected("iron_helm")
	main._on_chest_items_taken([
		{"item_id": "potion", "amount": 2},
		{"item_id": "sword", "amount": 1},
	])

	check_eq(main.get_enemies_defeated(), 1, "Enemy defeat is counted")
	check_eq(main.get_items_collected(), 4, "Reward and chest item pickups are counted")

	main.queue_free()
	await tree.process_frame


func test_enemy_death_callback_counts_once() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var enemy := EnemyScript.new()
	main.dungeon_renderer.add_child(enemy)
	check(enemy.setup(main.dungeon_grid, main.dungeon_grid.start_cell, 20)["ok"], "Enemy fixture is initialized")
	main._combat_targets_by_cell[enemy.cell] = enemy
	enemy.died.connect(main._on_combat_target_died.bind(enemy.cell, enemy))

	enemy.take_damage(20, null)
	main._on_combat_target_died(null, enemy.cell, enemy)
	check_eq(main.get_enemies_defeated(), 1, "Actual Enemy death increments exactly once")

	main.queue_free()
	await tree.process_frame


func test_combat_dummy_death_does_not_count_as_enemy() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var dummy := CombatDummyScript.new()
	main.dungeon_renderer.add_child(dummy)
	var dummy_cell: Vector2i = main.dungeon_grid.start_cell + Vector2i.RIGHT
	dummy.setup(dummy_cell, main.dungeon_grid, 20)
	main._combat_targets_by_cell[dummy_cell] = dummy
	dummy.died.connect(main._on_combat_target_died.bind(dummy_cell, dummy))

	dummy.take_damage(20, null)
	check_eq(main.get_enemies_defeated(), 0, "CombatDummy death is excluded")

	main.queue_free()
	await tree.process_frame


func test_play_time_resets_on_new_run_and_stops_after_completion() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	main.play_time_seconds = 99.0
	var restart_result: Dictionary = main.start_run_with_seed(43)
	check(restart_result["ok"], "New run starts")
	check_eq(main.get_play_time_seconds(), 0.0, "New run resets play time")

	main.advance_fixed_ticks(60)
	check(is_equal_approx(
		main.get_play_time_seconds(),
		60.0 * Main.FIXED_TICK_SECONDS
	), "direct fixed-tick batches advance by fixed tick duration")

	main._process(10.0)
	check(is_equal_approx(
		main.get_play_time_seconds(),
		70.0 * Main.FIXED_TICK_SECONDS
	), "frame delta does not add wall-clock play time")

	main.step_fixed_tick(Main.FIXED_TICK_SECONDS * 5.0)
	var live_play_time := main.get_play_time_seconds()
	check(is_equal_approx(
		live_play_time,
		75.0 * Main.FIXED_TICK_SECONDS
	), "step_fixed_tick advances play time by fixed ticks")

	check(main.run_manager.end_run(false, "player died")["ok"], "Run completes")
	main._process(0.5)
	main.advance_fixed_ticks(20)
	main.step_fixed_tick()
	check(is_equal_approx(
		main.get_play_time_seconds(),
		live_play_time
	), "Completed run stops all fixed-tick play-time advancement")

	check(main.replay_last_run()["ok"], "Replay starts")
	check_eq(main.get_play_time_seconds(), 0.0, "Replay reset preserves new-run reset behavior")
	main.advance_fixed_ticks(75)
	check(is_equal_approx(
		main.get_play_time_seconds(),
		live_play_time
	), "Replay play time matches live fixed-tick execution")

	main.queue_free()
	await tree.process_frame


func test_rejected_chest_and_reward_collection_do_not_count_items() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	main._on_chest_items_taken([])
	main._on_reward_collected(RoomReward.Kind.COIN, 2)
	check_eq(main.get_items_collected(), 0, "Rejected or non-item collection stays at zero")

	main.queue_free()
	await tree.process_frame


func test_main_save_failure_does_not_show_result_popup() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var record_path: String = main.run_manager.records_dir.path_join(
		main.run_manager.current_run["run_id"] + ".json"
	)
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)

	var defeat_result: Dictionary = main.run_manager.end_run(false, "player died")
	check(not defeat_result["ok"], "save failure keeps the run in progress")
	await tree.process_frame
	check(not main.result_popup.visible, "run_ended-only integration does not show a failed result")

	main.queue_free()
	await tree.process_frame


func test_main_run_ended_displays_popup_and_run_started_hides_it() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	main.play_time_seconds = 125.0
	main.enemies_defeated = 7
	main.items_collected = 3
	main.room_reward_manager.add_coins(29)
	var victory_result: Dictionary = main.run_manager.end_run(true, "boss defeated")
	check(victory_result["ok"], "victory run ends successfully")
	await tree.process_frame

	check(main.result_popup.visible, "Victory run shows ResultPopup")
	check_eq(main.result_popup.get_display_state()["outcome"], "Victory", "Victory outcome")
	check_eq(main.result_popup.get_display_state()["reason"], "boss defeated", "Victory reason")
	check_eq(main.result_popup.get_display_state()["seed"], "42", "Victory seed")
	check_eq(main.result_popup.get_display_state()["play_time"], "02:05", "Victory play time")
	check_eq(main.result_popup.get_display_state()["enemies_defeated"], 7, "Victory enemies defeated")
	check_eq(main.result_popup.get_display_state()["items_collected"], 3, "Victory items collected")
	check_eq(main.result_popup.get_display_state()["coins"], 29, "Victory coins")

	var replay_result: Dictionary = main.replay_last_run()
	check(replay_result["ok"], "Replay starts a fresh run")
	await tree.process_frame
	check(not main.result_popup.visible, "run_started hides ResultPopup")

	main.play_time_seconds = 80.0
	main.enemies_defeated = 4
	main.items_collected = 2
	main.room_reward_manager.add_coins(31)
	var defeat_result: Dictionary = main.run_manager.end_run(false, "player died")
	check(defeat_result["ok"], "defeat run ends successfully")
	await tree.process_frame

	check(main.result_popup.visible, "Defeat run shows ResultPopup")
	check_eq(main.result_popup.get_display_state()["outcome"], "Defeat", "Defeat outcome")
	check_eq(main.result_popup.get_display_state()["reason"], "player died", "Defeat reason")
	check_eq(main.result_popup.get_display_state()["seed"], "42", "Defeat seed")
	check_eq(main.result_popup.get_display_state()["play_time"], "01:20", "Defeat play time")
	check_eq(main.result_popup.get_display_state()["enemies_defeated"], 4, "Defeat enemies defeated")
	check_eq(main.result_popup.get_display_state()["items_collected"], 2, "Defeat items collected")
	check_eq(main.result_popup.get_display_state()["coins"], 31, "Defeat coins")

	main.queue_free()
	await tree.process_frame


func test_replay_button_replays_same_seed_and_hides_popup() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	check(main.run_manager.end_run(true, "boss defeated")["ok"], "victory run ends")
	await tree.process_frame
	check(main.result_popup.visible, "popup visible before replay")

	var replay_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/ReplayButton"
	)
	replay_button.emit_signal("pressed")
	await tree.process_frame

	check(not main.result_popup.visible, "successful replay hides popup")
	check_eq(main.run_manager.last_run["seed"], 42, "replay retains the exact seed")
	check_eq(main.run_manager.last_run["config"]["layout"], Main.DEFAULT_RUN_CONFIG["layout"], "replay retains the layout")
	check_eq(main.run_manager.last_run["config"]["grid_cols"], Main.DEFAULT_RUN_CONFIG["grid_cols"], "replay retains grid_cols")
	check_eq(main.run_manager.last_run["config"]["grid_rows"], Main.DEFAULT_RUN_CONFIG["grid_rows"], "replay retains grid_rows")
	check_eq(main.run_manager.last_run["config"]["room_width"], Main.DEFAULT_RUN_CONFIG["room_width"], "replay retains room_width")
	check_eq(main.run_manager.last_run["config"]["room_height"], Main.DEFAULT_RUN_CONFIG["room_height"], "replay retains room_height")

	main.queue_free()
	await tree.process_frame


func test_back_to_menu_button_abandons_result_and_opens_main_menu() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	check(main.run_manager.end_run(true, "boss defeated")["ok"], "victory run ends")
	await tree.process_frame

	var back_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/BackToMenuButton"
	)
	back_button.emit_signal("pressed")
	await tree.process_frame
	await tree.process_frame

	check(tree.current_scene is MainMenu, "Back to Menu opens the Main Menu")
	# Leave nothing behind: a live game would keep running and take later tests' input.
	tree.unload_current_scene()
	main.queue_free()
	var overlay := tree.root.get_node_or_null("ScreenTransitionOverlay")
	if overlay != null:
		overlay.queue_free()
	await tree.process_frame
	await tree.process_frame
	check(tree.current_scene == null and not is_instance_valid(main), "No scene left running")


func test_replay_button_failure_keeps_popup_and_shows_error() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	check(main.run_manager.end_run(false, "player died")["ok"], "defeat run ends")
	await tree.process_frame
	main.run_manager.last_run = {}

	var replay_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/ReplayButton"
	)
	replay_button.emit_signal("pressed")
	await tree.process_frame

	check(main.result_popup.visible, "failed replay keeps popup visible")
	check_eq(
		main.result_popup.get_node("PanelContainer/VBoxContainer/ErrorLabel").text,
		"No previous run to replay",
		"failed replay displays returned error"
	)

	main.queue_free()
	await tree.process_frame


func test_play_again_button_starts_same_seed_with_default_config() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	check(main.run_manager.end_run(true, "boss defeated")["ok"], "victory run ends")
	await tree.process_frame

	var new_run_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/NewRunButton"
	)
	new_run_button.emit_signal("pressed")
	await tree.process_frame

	var play_again_seed: int = int(main.run_manager.current_run["seed"])
	check(SeedUtils.is_valid_seed(play_again_seed), "Play Again uses a supported seed")
	check_eq(play_again_seed, 42, "Play Again preserves the exact completed-run seed")
	check_eq(main.run_manager.current_run["config"]["layout"], Main.DEFAULT_RUN_CONFIG["layout"], "Play Again uses the room-grid layout")
	check_eq(main.run_manager.current_run["config"]["grid_cols"], Main.DEFAULT_RUN_CONFIG["grid_cols"], "Play Again uses default grid_cols")
	check_eq(main.run_manager.current_run["config"]["grid_rows"], Main.DEFAULT_RUN_CONFIG["grid_rows"], "Play Again uses default grid_rows")
	check_eq(main.run_manager.current_run["config"]["room_width"], Main.DEFAULT_RUN_CONFIG["room_width"], "Play Again uses default room_width")
	check_eq(main.run_manager.current_run["config"]["room_height"], Main.DEFAULT_RUN_CONFIG["room_height"], "Play Again uses default room_height")
	check_eq(main.run_manager.current_run["status"], "in_progress", "Play Again starts successfully")
	check(not main.result_popup.visible, "successful Play Again hides popup")

	main.queue_free()
	await tree.process_frame


func test_play_again_button_failure_keeps_popup_and_shows_error() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_result_popup/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	expect_error("Could not create directory")

	check(main.run_manager.end_run(false, "player died")["ok"], "defeat run ends")
	await tree.process_frame

	var blocker_path := "user://test_result_popup/%d/blocker" % Time.get_ticks_usec()
	DirAccess.make_dir_recursive_absolute(blocker_path.get_base_dir())
	var write_result := FileAccess.open(blocker_path, FileAccess.WRITE)
	if write_result != null:
		write_result.store_string("{}")
		write_result.close()
	main.run_manager.records_dir = blocker_path.path_join("runs")

	var new_run_button: Button = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/Buttons/NewRunButton"
	)
	new_run_button.emit_signal("pressed")
	await tree.process_frame

	check(main.result_popup.visible, "failed Play Again keeps popup visible")
	var error_label: Label = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/ErrorLabel"
	)
	check(error_label.visible, "failed Play Again shows error label")
	check(error_label.text.begins_with("Cannot save run record"), "failed Play Again displays returned storage error")

	main.queue_free()
	await tree.process_frame
