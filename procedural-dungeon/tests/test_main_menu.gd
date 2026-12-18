extends "res://tests/test_case.gd"

const MainMenuScene := preload("res://scenes/ui/main_menu.tscn")
const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")


func before_each() -> void:
	Main.take_queued_start_seed()


func after_each() -> void:
	Main.take_queued_start_seed()


func _spawn_menu() -> MainMenu:
	var tree := Engine.get_main_loop() as SceneTree
	var menu := MainMenuScene.instantiate() as MainMenu
	tree.root.add_child(menu)
	await tree.process_frame
	return menu


func _cleanup_menu(menu: MainMenu) -> void:
	if is_instance_valid(menu):
		menu.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func _spawn_main() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_main_menu/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame
	return main


func _cleanup_main(main: Main) -> void:
	Main.take_queued_start_seed()
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func test_valid_seed_1000_starts_running_seed_1000() -> void:
	var menu := await _spawn_menu()
	menu.seed_input.text = "1000"

	check(menu.validate_and_queue_seed(), "valid seed should be accepted")
	check_eq(menu.error_label.text, "", "valid seed should clear the error")
	check(Main.has_queued_start_seed(), "valid seed should be queued")

	var main := await _spawn_main()
	check_eq(main.get_current_seed(), 1000, "seed 1000 should start")
	await _cleanup_menu(menu)
	await _cleanup_main(main)


func test_invalid_seed_text_is_rejected_without_starting() -> void:
	var menu := await _spawn_menu()

	menu.seed_input.text = "alphabetic"
	check(not menu.validate_and_queue_seed(), "alphabetic seed should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_NOT_DIGITS, "alphabetic seed should show SeedUtils error")
	check(not Main.has_queued_start_seed(), "invalid seed should not queue a run")

	menu.seed_input.text = "99999999999999999999"
	check(not menu.validate_and_queue_seed(), "excessively long seed should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_TOO_LARGE, "too-large seed should show SeedUtils error")
	check(not Main.has_queued_start_seed(), "too-large seed should not queue a run")
	await _cleanup_menu(menu)


func test_empty_seed_starts_with_random_seed() -> void:
	var menu := await _spawn_menu()
	menu.seed_input.text = ""

	check(menu.validate_and_queue_seed(), "empty seed should start a random run")
	check_eq(menu.error_label.text, "", "empty seed should clear the error")
	check(Main.has_queued_start_seed(), "random seed should be queued")

	var main := await _spawn_main()
	var seed_value := main.get_current_seed()
	check(seed_value >= 0, "random seed should be in supported range")
	check(SeedUtils.is_valid_seed(seed_value), "random seed should start a valid run")
	await _cleanup_menu(menu)
	await _cleanup_main(main)


func test_repeated_runs_with_same_seed_have_identical_dungeon_data() -> void:
	var main := await _spawn_main()
	var first := main.start_run_with_seed(1000)
	var second := main.start_run_with_seed(1000)

	check(first["ok"] and second["ok"], "both repeated runs should start")
	check_eq(second["dungeon"]["tiles"], first["dungeon"]["tiles"], "same seed should produce identical tiles")
	check_eq(second["dungeon"]["boss_cell"], first["dungeon"]["boss_cell"], "same seed should produce identical boss cells")
	await _cleanup_main(main)
