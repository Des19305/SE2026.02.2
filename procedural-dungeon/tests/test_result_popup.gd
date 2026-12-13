extends "res://tests/test_case.gd"

const ResultPopupScene := preload("res://scenes/ui/result_popup.tscn")
const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")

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
	popup.show_result(true, "boss defeated", 42)

	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/TitleLabel").text,
		"Victory",
		"Victory title"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/ReasonLabel").text,
		"Reason: boss defeated",
		"Victory reason"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/SeedLabel").text,
		"Seed: 42",
		"Victory seed"
	)
	check(popup.visible, "Popup becomes visible")
	check_eq(
		popup.get_display_state(),
		{
			"won": true,
			"outcome": "Victory",
			"reason": "boss defeated",
			"seed": "42",
			"visible": true,
		},
		"Victory display state"
	)


func test_defeat_result_presents_reason_and_seed() -> void:
	popup.show_result(false, "player died", 73)

	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/TitleLabel").text,
		"Defeat",
		"Defeat title"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/ReasonLabel").text,
		"Reason: player died",
		"Defeat reason"
	)
	check_eq(
		popup.get_node("PanelContainer/VBoxContainer/SeedLabel").text,
		"Seed: 73",
		"Defeat seed"
	)


func test_result_buttons_emit_existing_action_signals() -> void:
	var replay_events: Array = []
	var new_run_events: Array = []
	popup.replay_requested.connect(func() -> void: replay_events.append(true))
	popup.new_run_requested.connect(func() -> void: new_run_events.append(true))

	popup.get_node("PanelContainer/VBoxContainer/Buttons/ReplayButton").emit_signal("pressed")
	popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton").emit_signal("pressed")

	check_eq(replay_events.size(), 1, "Replay button emits replay request")
	check_eq(new_run_events.size(), 1, "New Run button emits new-run request")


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

	var victory_result: Dictionary = main.run_manager.end_run(true, "boss defeated")
	check(victory_result["ok"], "victory run ends successfully")
	await tree.process_frame

	check(main.result_popup.visible, "Victory run shows ResultPopup")
	check_eq(main.result_popup.get_display_state()["outcome"], "Victory", "Victory outcome")
	check_eq(main.result_popup.get_display_state()["reason"], "boss defeated", "Victory reason")
	check_eq(main.result_popup.get_display_state()["seed"], "42", "Victory seed")

	var replay_result: Dictionary = main.replay_last_run()
	check(replay_result["ok"], "Replay starts a fresh run")
	await tree.process_frame
	check(not main.result_popup.visible, "run_started hides ResultPopup")

	var defeat_result: Dictionary = main.run_manager.end_run(false, "player died")
	check(defeat_result["ok"], "defeat run ends successfully")
	await tree.process_frame

	check(main.result_popup.visible, "Defeat run shows ResultPopup")
	check_eq(main.result_popup.get_display_state()["outcome"], "Defeat", "Defeat outcome")
	check_eq(main.result_popup.get_display_state()["reason"], "player died", "Defeat reason")
	check_eq(main.result_popup.get_display_state()["seed"], "42", "Defeat seed")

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


func test_new_run_button_starts_new_seed_with_default_config() -> void:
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

	var new_seed: int = int(main.run_manager.last_run["seed"])
	check(SeedUtils.is_valid_seed(new_seed), "New Run uses a supported seed")
	check_eq(main.run_manager.last_run["config"]["layout"], Main.DEFAULT_RUN_CONFIG["layout"], "New Run uses the room-grid layout")
	check_eq(main.run_manager.last_run["config"]["grid_cols"], Main.DEFAULT_RUN_CONFIG["grid_cols"], "New Run uses default grid_cols")
	check_eq(main.run_manager.last_run["config"]["grid_rows"], Main.DEFAULT_RUN_CONFIG["grid_rows"], "New Run uses default grid_rows")
	check_eq(main.run_manager.last_run["config"]["room_width"], Main.DEFAULT_RUN_CONFIG["room_width"], "New Run uses default room_width")
	check_eq(main.run_manager.last_run["config"]["room_height"], Main.DEFAULT_RUN_CONFIG["room_height"], "New Run uses default room_height")
	check_eq(main.run_manager.current_run["status"], "in_progress", "New Run starts successfully")
	check(not main.result_popup.visible, "successful New Run hides popup")

	main.queue_free()
	await tree.process_frame


func test_new_run_button_failure_keeps_popup_and_shows_error() -> void:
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

	check(main.result_popup.visible, "failed New Run keeps popup visible")
	var error_label: Label = main.result_popup.get_node(
		"PanelContainer/VBoxContainer/ErrorLabel"
	)
	check(error_label.visible, "failed New Run shows error label")
	check(error_label.text.begins_with("Cannot save run record"), "failed New Run displays returned storage error")

	main.queue_free()
	await tree.process_frame
