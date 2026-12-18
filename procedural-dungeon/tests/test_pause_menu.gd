extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const PauseMenuScene := preload("res://scenes/ui/pause_menu.tscn")

var main: Main


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	tree.paused = false
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_pause_menu/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		var tree := Engine.get_main_loop() as SceneTree
		await tree.process_frame
	main = null


func _press_escape() -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_ESCAPE
	event.pressed = true
	event.echo = false
	main._unhandled_input(event)


func test_escape_opens_and_closes_pause_menu() -> void:
	check(main.open_pause_menu(), "Esc flow opens PauseMenu")
	check(main.pause_menu.is_pause_open(), "PauseMenu is open")
	check(main.pause_menu.visible, "PauseMenu is visible")
	check(main.get_tree().paused, "opening PauseMenu pauses gameplay")

	_press_escape()
	check(not main.pause_menu.is_pause_open(), "second Esc closes PauseMenu")
	check(not main.pause_menu.visible, "PauseMenu becomes hidden")
	check(not main.get_tree().paused, "closing PauseMenu resumes gameplay")


func test_continue_button_resumes_gameplay() -> void:
	main.open_pause_menu()
	main.pause_menu.get_node(
		"PanelContainer/VBoxContainer/Buttons/ContinueButton"
	).emit_signal("pressed")
	check(not main.pause_menu.is_pause_open(), "Continue closes PauseMenu")
	check(not main.get_tree().paused, "Continue resumes gameplay")


func test_replay_button_restarts_with_current_seed() -> void:
	check(main.start_run_with_seed(1000)["ok"], "seed 1000 run starts")
	main.open_pause_menu()
	var tick_before := main.get_fixed_tick_count()

	main.pause_menu.get_node(
		"PanelContainer/VBoxContainer/Buttons/ReplayButton"
	).emit_signal("pressed")

	check_eq(main.get_current_seed(), 1000, "Replay preserves the current seed")
	check_eq(main.get_fixed_tick_count(), tick_before, "Replay starts reset tick state")
	check(not main.pause_menu.is_pause_open(), "Replay closes PauseMenu")
	check(not main.get_tree().paused, "Replay resumes gameplay")


func test_pause_menu_does_not_open_for_inventory_chest_or_result() -> void:
	main.inventory_ui.open_inventory()
	_press_escape()
	check(not main.pause_menu.is_pause_open(), "Inventory blocks PauseMenu")
	check(main.inventory_ui.is_inventory_open(), "Inventory remains open")
	main.inventory_ui.close_inventory()

	var chests: Array[TreasureChest] = main.get_treasure_chests()
	check(chests.size() >= 1, "run fixture has a chest")
	if not chests.is_empty():
		main.chest_loot_ui.open_chest(chests[0])
		_press_escape()
		check(not main.pause_menu.is_pause_open(), "Chest UI blocks PauseMenu")
		check(main.chest_loot_ui.is_chest_open(), "Chest remains open")

		var escape_event := InputEventKey.new()
		escape_event.keycode = KEY_ESCAPE
		escape_event.pressed = true
		main.chest_loot_ui._unhandled_input(escape_event)
		check(not main.chest_loot_ui.is_chest_open(), "Chest Esc still closes ChestLootUI")
		check(not main.pause_menu.is_pause_open(), "Chest Esc does not open PauseMenu")

	main.result_popup.show_result(false, "test", main.get_current_seed())
	_press_escape()
	check(not main.pause_menu.is_pause_open(), "Result popup blocks PauseMenu")
	check(main.result_popup.visible, "Result popup remains visible")


func test_pause_freezes_fixed_ticks() -> void:
	main.open_pause_menu()
	var tick_before := main.get_fixed_tick_count()
	var play_time_before := main.get_play_time_seconds()

	main.advance_fixed_tick()
	main._process(Main.FIXED_TICK_SECONDS)

	check_eq(main.get_fixed_tick_count(), tick_before, "Pause does not advance fixed ticks")
	check_eq(main.get_play_time_seconds(), play_time_before, "Pause does not advance play time")
	check_eq(main._tick_accumulator, 0.0, "Pause clears the fixed-tick accumulator")
