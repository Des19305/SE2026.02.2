extends "res://tests/test_case.gd"

const MainMenuScene := preload("res://scenes/ui/main_menu.tscn")
const MainScene := preload("res://main.tscn")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")


func before_each() -> void:
	Main.take_queued_start_seed()
	Main.take_queued_continue()


func after_each() -> void:
	Main.take_queued_start_seed()
	Main.take_queued_continue()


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


func test_default_uses_random_seed_when_manual_disabled() -> void:
	var menu := await _spawn_menu()
	check(not menu.is_manual_seed_enabled(), "manual seed should be disabled by default")
	check(not menu.seed_input.visible, "seed input should be hidden when manual seed is disabled")
	check(menu.validate_and_queue_seed(), "random seed should be accepted when manual seed is disabled")
	check_eq(menu.error_label.text, "", "error label should be empty")
	check(Main.has_queued_start_seed(), "random seed should be queued")

	var main := await _spawn_main()
	var seed_value := main.get_current_seed()
	check(seed_value >= 0, "random seed should be in supported range")
	check(SeedUtils.is_valid_seed(seed_value), "random seed should start a valid run")
	await _cleanup_menu(menu)
	await _cleanup_main(main)


func test_manual_seed_text_ignored_when_toggle_disabled() -> void:
	var menu := await _spawn_menu()
	var started_seeds: Array[int] = []
	menu.new_game_handler = func(s: int) -> Dictionary:
		started_seeds.append(s)
		return {"ok": true}

	# Even with invalid text in the hidden input, disabled toggle uses random seed.
	menu.seed_input.text = "not_a_seed"
	menu._on_start_pressed()
	check_eq(started_seeds.size(), 1, "handler should be called once")
	check_eq(started_seeds[0], Main.RANDOM_SEED, "random seed should be passed when toggle is off")
	check_eq(menu.error_label.text, "", "no validation error when manual seed is disabled")
	check(not Main.has_queued_start_seed(), "Main queued seed should not be mutated when handler is set")
	await _cleanup_menu(menu)


func test_valid_manual_seed_bounds_and_1000() -> void:
	var menu := await _spawn_menu()
	menu.manual_seed_toggle.button_pressed = true
	menu._on_manual_seed_toggled(true)

	menu.seed_input.text = "0"
	check(menu.validate_and_queue_seed(), "seed 0 should be accepted")
	check_eq(Main.take_queued_start_seed(), 0, "seed 0 should be queued verbatim")

	menu.seed_input.text = str(SeedUtils.MAX_SEED)
	check(menu.validate_and_queue_seed(), "max seed should be accepted")
	check_eq(Main.take_queued_start_seed(), SeedUtils.MAX_SEED, "max seed should be queued verbatim")

	menu.seed_input.text = "1000"
	check(menu.validate_and_queue_seed(), "seed 1000 should be accepted")
	check_eq(menu.error_label.text, "", "valid seed should clear the error")
	check(Main.has_queued_start_seed(), "valid seed should be queued")

	var main := await _spawn_main()
	check_eq(main.get_current_seed(), 1000, "seed 1000 should start")
	await _cleanup_menu(menu)
	await _cleanup_main(main)


func test_valid_seed_passed_to_handler_exactly_once() -> void:
	var menu := await _spawn_menu()
	var started_seeds: Array[int] = []
	menu.new_game_handler = func(s: int) -> Dictionary:
		started_seeds.append(s)
		return {"ok": true}

	menu.manual_seed_toggle.button_pressed = true
	menu._on_manual_seed_toggled(true)
	menu.seed_input.text = "12345"
	menu._on_start_pressed()

	check_eq(started_seeds.size(), 1, "handler should be called exactly once")
	check_eq(started_seeds[0], 12345, "handler should receive validated seed verbatim")
	check(not Main.has_queued_start_seed(), "Main queued seed should remain untouched when handler is assigned")
	await _cleanup_menu(menu)


func test_invalid_manual_seed_values_are_rejected() -> void:
	var menu := await _spawn_menu()
	menu.manual_seed_toggle.button_pressed = true
	menu._on_manual_seed_toggled(true)

	menu.seed_input.text = ""
	check(not menu.validate_and_queue_seed(), "empty manual seed should be rejected")
	check_eq(menu.error_label.text, MainMenu.ERR_INVALID_SEED_EMPTY, "empty manual seed should show error")
	check(not Main.has_queued_start_seed(), "empty manual seed should not queue a run")

	menu.seed_input.text = "-5"
	check(not menu.validate_and_queue_seed(), "negative seed should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_NOT_DIGITS, "negative seed should show SeedUtils error")
	check(not Main.has_queued_start_seed(), "negative seed should not queue a run")

	menu.seed_input.text = "12.5"
	check(not menu.validate_and_queue_seed(), "decimal seed should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_NOT_DIGITS, "decimal seed should show SeedUtils error")

	menu.seed_input.text = "alphabetic"
	check(not menu.validate_and_queue_seed(), "alphabetic seed should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_NOT_DIGITS, "alphabetic seed should show SeedUtils error")

	menu.seed_input.text = "2147483648"
	check(not menu.validate_and_queue_seed(), "seed above max should be rejected")
	check_eq(menu.error_label.text, SeedUtils.ERR_TOO_LARGE, "too-large seed should show SeedUtils error")
	check(not Main.has_queued_start_seed(), "too-large seed should not queue a run")
	await _cleanup_menu(menu)


func test_new_game_confirmation_and_state_clearing() -> void:
	var menu := await _spawn_menu()
	var started_seeds: Array[int] = []
	menu.new_game_handler = func(s: int) -> Dictionary:
		started_seeds.append(s)
		return {"ok": true}

	# No unfinished run: starts immediately without confirmation dialog.
	menu._on_start_pressed()
	check(not menu.confirm_new_game_overlay.visible, "no confirmation when there is no unfinished run")
	check_eq(started_seeds.size(), 1, "new game should start immediately when no unfinished run")

	# Unfinished run exists: shows confirmation dialog without invoking handler.
	menu.set_unfinished_run_state(true, {"floor": 2, "hp": 80, "coins": 35, "seed": 1000})
	menu._on_start_pressed()
	check(menu.confirm_new_game_overlay.visible, "confirmation should appear when unfinished run exists")
	check_eq(started_seeds.size(), 1, "opening dialog must not invoke new game handler")

	# Cancel preserves unfinished run and does not invoke handler.
	menu._on_cancel_new_game_pressed()
	check(not menu.confirm_new_game_overlay.visible, "cancel should hide confirmation dialog")
	check(menu.has_valid_unfinished_run(), "cancel should preserve unfinished run")
	check_eq(started_seeds.size(), 1, "cancel must not invoke new game handler")

	# Confirm invokes handler exactly once and clears stale Continue state on success.
	menu._on_start_pressed()
	menu._on_confirm_new_game_pressed()
	check(not menu.confirm_new_game_overlay.visible, "confirm should close confirmation dialog")
	check_eq(started_seeds.size(), 2, "confirm should invoke new game handler exactly once")
	check(not menu.has_valid_unfinished_run(), "successful new game should clear stale unfinished run state")
	check(menu.continue_button.disabled, "continue should be disabled after new game clears stale state")
	check(not menu.continue_summary_panel.visible, "summary panel should be hidden after new game succeeds")
	await _cleanup_menu(menu)


func test_new_game_failure_and_malformed_return_preserve_state() -> void:
	var menu := await _spawn_menu()
	menu.set_unfinished_run_state(true, {"floor": 2, "hp": 80, "coins": 35, "seed": 1000})

	# Dict failure with message.
	menu.new_game_handler = func(_s: int) -> Dictionary:
		return {"ok": false, "error": "Không thể ghi checkpoint."}
	menu._on_start_pressed()
	menu._on_confirm_new_game_pressed()
	check_eq(menu.error_label.text, "Không thể ghi checkpoint.", "dict failure should show backend error")
	check(menu.has_valid_unfinished_run(), "failed new game must preserve unfinished run state")
	check(not menu.continue_button.disabled, "continue should remain available after failed new game")

	# Bool failure.
	menu.new_game_handler = func(_s: int) -> bool:
		return false
	menu._on_start_pressed()
	menu._on_confirm_new_game_pressed()
	check_eq(menu.error_label.text, MainMenu.ERR_NEW_GAME_FAILED, "bool false should show generic failure")
	check(menu.has_valid_unfinished_run(), "bool failure must preserve unfinished run state")

	# Malformed/null return must NOT silently look successful.
	menu.new_game_handler = func(_s: int) -> Variant:
		return null
	menu._on_start_pressed()
	menu._on_confirm_new_game_pressed()
	check_eq(menu.error_label.text, MainMenu.ERR_NEW_GAME_HANDLER_INVALID_RESULT, "null return must be treated as failure")
	check(menu.has_valid_unfinished_run(), "malformed return must preserve unfinished run state")
	await _cleanup_menu(menu)


func test_continue_summary_validation_and_formatting() -> void:
	var menu := await _spawn_menu()
	check(menu.continue_button.disabled, "continue should be disabled when no unfinished run")
	check(not menu.continue_summary_panel.visible, "summary panel should be hidden when no unfinished run")

	# Incomplete summary must keep Continue disabled.
	menu.set_unfinished_run_state(true, {"floor": 2, "hp": 50})
	check(menu.continue_button.disabled, "incomplete summary must keep continue disabled")
	check(not menu.continue_summary_panel.visible, "incomplete summary must stay hidden")

	# Valid summary enables Continue and displays floor, HP, coins, seed.
	menu.set_unfinished_run_state(true, {"floor": 2.0, "hp": 75.0, "coins": 120.0, "seed": 4242.0})
	check(not menu.continue_button.disabled, "valid JSON whole-float summary should enable continue")
	check(menu.continue_summary_panel.visible, "summary panel should be visible")
	check_eq(menu.summary_floor_label.text, "Tầng: 2", "floor should format cleanly as int")
	check_eq(menu.summary_hp_label.text, "HP: 75", "hp should format cleanly as int")
	check_eq(menu.summary_coins_label.text, "Xu: 120", "coins should format cleanly as int")
	check_eq(menu.summary_seed_label.text, "Seed: 4242", "seed should format cleanly as int")

	# Malformed refreshed summary types must disable Continue and hide stale data.
	var bad_summaries: Array[Dictionary] = [
		{"floor": "2", "hp": 75, "coins": 120, "seed": 4242},
		{"floor": 0, "hp": 75, "coins": 120, "seed": 4242},
		{"floor": 2, "hp": -1, "coins": 120, "seed": 4242},
		{"floor": 2, "hp": 75, "coins": -5, "seed": 4242},
		{"floor": 2, "hp": 75, "coins": 120, "seed": 2147483648},
		{"floor": 2.5, "hp": 75, "coins": 120, "seed": 4242},
		{"floor": true, "hp": 75, "coins": 120, "seed": 4242},
	]
	for bad in bad_summaries:
		menu.set_unfinished_run_state(true, bad)
		check(menu.continue_button.disabled, "malformed summary must disable continue: %s" % str(bad))
		check(not menu.continue_summary_panel.visible, "malformed summary must hide stale panel: %s" % str(bad))

	menu.clear_unfinished_run_state()
	check(menu.continue_button.disabled, "clearing state should disable continue")
	check(not menu.continue_summary_panel.visible, "clearing state should hide summary")
	await _cleanup_menu(menu)


func test_continue_malformed_return_and_missing_completed() -> void:
	var menu := await _spawn_menu()
	menu.set_unfinished_run_state(true, {"floor": 3, "hp": 60, "coins": 90, "seed": 777})

	# Malformed return must exit loading safely instead of hanging forever.
	menu.continue_handler = func() -> Variant:
		return null
	menu._on_continue_pressed()
	check(not menu.is_continue_loading(), "malformed return must exit loading state")
	check(not menu.continue_loading_overlay.visible, "loading overlay must hide on malformed return")
	check_eq(menu.error_label.text, MainMenu.ERR_CONTINUE_HANDLER_INVALID_RESULT, "malformed return must show error")
	check(not menu.continue_button.disabled, "menu must return to usable state")

	# {"ok": true} without boolean "completed" must also fail safely.
	menu.continue_handler = func() -> Dictionary:
		return {"ok": true}
	menu._on_continue_pressed()
	check(not menu.is_continue_loading(), "missing completed flag must exit loading state")
	check_eq(menu.error_label.text, MainMenu.ERR_CONTINUE_HANDLER_INVALID_RESULT, "missing completed must show error")
	check(not menu.continue_button.disabled, "menu must return to usable state after missing completed")
	await _cleanup_menu(menu)


func test_continue_loading_lifecycle_and_completion() -> void:
	var menu := await _spawn_menu()
	var continue_calls: Array[int] = [0]
	menu.set_unfinished_run_state(true, {"floor": 3, "hp": 60, "coins": 90, "seed": 777})
	menu.continue_handler = func() -> Dictionary:
		continue_calls[0] += 1
		return {"ok": true, "completed": false}

	menu._on_continue_pressed()
	check_eq(continue_calls[0], 1, "first continue call should run")
	check(menu.is_continue_loading(), "loading state should be active")
	check(menu.continue_loading_overlay.visible, "loading overlay should be visible")
	check(menu.loading_progress_bar.indeterminate, "progress should be indeterminate by default")
	check(menu.continue_button.disabled, "continue button should be disabled while loading")

	# Duplicate request while loading is blocked.
	menu._on_continue_pressed()
	check_eq(continue_calls[0], 1, "duplicate continue request should be blocked while loading")

	# Backend reports explicit progress.
	menu.set_continue_loading(true, "Đang phát lại...", 50.0)
	check(not menu.loading_progress_bar.indeterminate, "explicit progress should disable indeterminate mode")
	check_eq(menu.loading_progress_bar.value, 50.0, "progress value should match backend update")

	# Backend reports failure -> return to safe menu state with readable error.
	menu.finish_continue_loading(false, "Bản lưu không hợp lệ.")
	check(not menu.is_continue_loading(), "loading should stop on failure")
	check(not menu.continue_loading_overlay.visible, "loading overlay should hide on failure")
	check_eq(menu.error_label.text, "Bản lưu không hợp lệ.", "failure error should be shown")
	check(not menu.continue_button.disabled, "menu should return to safe interactable state")
	check(menu.has_valid_unfinished_run(), "failure should preserve state until backend refreshes it")

	# Backend reports success -> hides loading and clears stale menu state.
	menu._on_continue_pressed()
	menu.finish_continue_loading(true)
	check(not menu.is_continue_loading(), "loading should stop on success")
	check(not menu.continue_loading_overlay.visible, "loading overlay should hide on success")
	check_eq(menu.error_label.text, "", "success should clear stale error text")
	check(not menu.has_valid_unfinished_run(), "success should clear stale unfinished run state")
	check(menu.continue_button.disabled, "continue should be disabled after stale state cleared")
	await _cleanup_menu(menu)


func test_repeated_runs_with_same_seed_have_identical_dungeon_data() -> void:
	var main := await _spawn_main()
	var first := main.start_run_with_seed(1000)
	var second := main.start_run_with_seed(1000)

	check(first["ok"] and second["ok"], "both repeated runs should start")
	check_eq(second["dungeon"]["tiles"], first["dungeon"]["tiles"], "same seed should produce identical tiles")
	check_eq(second["dungeon"]["boss_cell"], first["dungeon"]["boss_cell"], "same seed should produce identical boss cells")
	await _cleanup_main(main)
