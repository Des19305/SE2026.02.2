extends "res://tests/test_case.gd"
## Seed API used by the start menu: Main.start_run_with_seed(),
## start_run_from_seed_text(), queue_start_seed() and auto_start_run.

const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")


func _spawn_main(auto_start: bool = true) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_start_seed_api/%d" % Time.get_ticks_usec()
	main.auto_start_run = auto_start
	tree.root.add_child(main)
	await tree.process_frame
	return main


func _cleanup(main: Main) -> void:
	Main.take_queued_start_seed()
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func test_default_start_still_uses_seed_42() -> void:
	var main := await _spawn_main()
	check_eq(main.get_current_seed(), Main.DEFAULT_START_SEED, "main.tscn alone starts seed 42")
	await _cleanup(main)


func test_auto_start_off_starts_no_run() -> void:
	var main := await _spawn_main(false)
	check_eq(main.get_current_seed(), -1, "no run until the menu starts one")
	var result := main.start_run_with_seed(1234)
	check(result["ok"], "menu can start a run")
	check_eq(main.get_current_seed(), 1234, "run uses the menu seed")
	check_eq(main.run_manager.current_run["config"]["layout"], Main.DEFAULT_RUN_CONFIG["layout"], "default floor")
	await _cleanup(main)


func test_same_seed_gives_same_floor() -> void:
	var main := await _spawn_main(false)
	var first: Dictionary = main.start_run_with_seed(777)
	var second: Dictionary = main.start_run_with_seed(777)
	check(first["ok"] and second["ok"], "both runs start")
	check_eq(first["dungeon"]["tiles"], second["dungeon"]["tiles"], "same seed, same layout")
	await _cleanup(main)


func test_new_seed_mid_run_abandons_without_result_popup() -> void:
	var main := await _spawn_main()
	var old_run_id: String = main.run_manager.current_run["run_id"]
	var result := main.start_run_with_seed(99)
	check(result["ok"], "a new run can start while one is in progress")
	check_eq(main.get_current_seed(), 99, "new seed is running")
	check(not main.result_popup.visible, "abandoning shows no result popup")
	var repo = main.run_manager._repository()
	var old_record: Dictionary = repo.load_run(old_run_id)
	check_eq(old_record.get("status", ""), "abandoned", "old record is saved as abandoned")
	check(not main.run_manager.validate_replay_record(old_record)["ok"], "abandoned runs cannot be replayed")
	await _cleanup(main)


func test_random_seed_is_valid() -> void:
	var main := await _spawn_main(false)
	var result := main.start_run_with_seed(Main.RANDOM_SEED)
	check(result["ok"], "random seed run starts")
	check(SeedUtils.is_valid_seed(result["seed"]), "random seed is in range")
	check_eq(main.get_current_seed(), result["seed"], "reported seed is the running seed")
	await _cleanup(main)


func test_seed_text_parsing() -> void:
	var main := await _spawn_main(false)
	var typed := main.start_run_from_seed_text("  000123 ")
	check(typed["ok"], "typed seed starts")
	check_eq(main.get_current_seed(), 123, "spaces and leading zeros ignored")

	var bad := main.start_run_from_seed_text("12a")
	check(not bad["ok"], "letters are rejected")
	check_eq(bad["error"], SeedUtils.ERR_NOT_DIGITS, "error message comes from SeedUtils")
	check_eq(main.get_current_seed(), 123, "a bad seed keeps the current run")

	var too_big := main.start_run_from_seed_text("99999999999")
	check(not too_big["ok"], "seed above MAX_SEED is rejected")

	var empty := main.start_run_from_seed_text("")
	check(empty["ok"], "empty text starts a random run")
	await _cleanup(main)


func test_start_unpauses_tree() -> void:
	var main := await _spawn_main(false)
	main.get_tree().paused = true
	var result := main.start_run_with_seed(5)
	check(result["ok"], "run starts from a paused menu")
	check(not main.get_tree().paused, "gameplay is unpaused")
	await _cleanup(main)


func test_queued_seed_starts_when_scene_opens() -> void:
	Main.queue_start_seed(2026)
	check(Main.has_queued_start_seed(), "seed is queued")
	var main := await _spawn_main(false)
	check_eq(main.get_current_seed(), 2026, "queued seed wins over auto_start_run and seed 42")
	check(not Main.has_queued_start_seed(), "queue is cleared after use")
	await _cleanup(main)


func test_abandon_without_run_is_ok() -> void:
	var main := await _spawn_main(false)
	check(main.run_manager.abandon_run()["ok"], "nothing to abandon is not an error")
	await _cleanup(main)
