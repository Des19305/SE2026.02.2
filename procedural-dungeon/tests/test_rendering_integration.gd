extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const RendererScript := preload("res://scenes/dungeon/dungeon_renderer.gd")
const RunRecordRepository := preload("res://scripts/run_management/run_record_repository.gd")

const CONFIG := {
	"width": 50,
	"height": 50,
	"min_rooms": 8,
	"max_rooms": 12,
	"min_room_size": 5,
	"max_room_size": 10,
}


func test_startup_rendering_sets_valid_grid_and_player_spawn() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var renderer: DungeonRenderer = _find_renderer(main)
	check(renderer != null, "Main should own a DungeonRenderer")
	if renderer == null:
		await _remove_fixture(fixture)
		return

	check(renderer.grid != null, "renderer should have a valid DungeonGrid")
	check(main.player != null, "Main should own the Player")
	if main.player == null or renderer.grid == null:
		await _remove_fixture(fixture)
		return

	check(main.player.grid == renderer.grid, "Renderer and Player should share the same grid")
	check(
		main.player.cell == renderer.grid.start_cell,
		"Player should spawn on the dungeon start cell"
	)
	check(
		main.player.position == renderer.grid.cell_center(renderer.grid.start_cell),
		"Player position should match its start-cell center"
	)
	check(_find_camera(main) != null, "Main should own a Camera2D")
	check(main.inventory_ui != null, "Main should own one Inventory UI")
	check(main.hotbar_ui != null, "Main should own one Hotbar UI")
	check(main.result_popup != null, "Main should own one ResultPopup")
	check(main.ui_layer != null, "Main should own the production UI CanvasLayer")
	if main.inventory_ui != null:
		check(
			main.inventory_ui.inventory_manager == main.inventory_manager,
			"Inventory UI should reuse Main's InventoryManager"
		)
		check(
			main.inventory_ui.item_database == main.item_database,
			"Inventory UI should reuse Main's ItemDatabase"
		)
		check(
			main.inventory_ui.player == main.player,
			"Inventory UI should reuse Main's Player"
		)
	if main.hotbar_ui != null:
		check(
			main.hotbar_ui.inventory_manager == main.inventory_manager,
			"Hotbar should reuse Main's InventoryManager"
		)
		check(
			main.hotbar_ui.item_database == main.item_database,
			"Hotbar should reuse Main's ItemDatabase"
		)
		check(
			main.hotbar_ui.player == main.player,
			"Hotbar should reuse Main's Player"
		)
		check(
			main.hotbar_ui.get_parent() != main.inventory_ui,
			"Hotbar should not be a child whose visibility depends on Inventory UI"
		)
	check_eq(
		main.ui_layer.get_child_count(),
		4,
		"Main UI layer should contain Minimap, Inventory, Hotbar, and ResultPopup instances"
	)
	check(main.ui_layer.get_children().has(main.minimap), "UI layer should own the Minimap")
	check(main.ui_layer.get_children().has(main.inventory_ui), "UI layer should own Inventory UI")
	check(main.ui_layer.get_children().has(main.hotbar_ui), "UI layer should own Hotbar UI")
	check(main.ui_layer.get_children().has(main.result_popup), "UI layer should own ResultPopup")
	check(not main.result_popup.visible, "ResultPopup should start hidden")

	await _remove_fixture(fixture)


func test_player_movement_keeps_grid_position_synchronized() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var renderer: DungeonRenderer = _find_renderer(main)
	if renderer == null or main.player == null or renderer.grid == null:
		check(false, "rendering setup is required for movement test")
		await _remove_fixture(fixture)
		return

	var start_cell: Vector2i = main.player.cell
	var moved := false
	for direction in [
		Vector2i.RIGHT,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.UP,
	]:
		var move_result: Dictionary = main.player.try_move(direction)
		if move_result["ok"]:
			moved = true
			break

	if moved:
		check(main.player.grid == renderer.grid, "movement should retain shared grid")
		check(
			main.player.position == renderer.grid.cell_center(main.player.cell),
			"movement should update Player position through the shared grid"
		)
	else:
		check(false, "Player should perform at least one successful movement")

	await _remove_fixture(fixture)


func test_failed_start_preserves_existing_rendering_state() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var renderer: DungeonRenderer = _find_renderer(main)
	var camera: Camera2D = _find_camera(main)
	if renderer == null or main.player == null or camera == null:
		check(false, "existing rendering state is required before failed-start test")
		await _remove_fixture(fixture)
		return

	var old_grid: DungeonGrid = renderer.grid
	var old_player_grid: DungeonGrid = main.player.grid
	var old_player_cell: Vector2i = main.player.cell
	var old_player_position: Vector2 = main.player.position
	var old_camera_position: Vector2 = camera.position
	var old_camera_zoom: Vector2 = camera.zoom

	main.run_manager.end_run(true, "test failed start")
	var invalid_config := CONFIG.duplicate()
	invalid_config["width"] = 201
	var failed_result: Dictionary = main.start_run(
		45,
		invalid_config
	)

	check(not failed_result["ok"], "invalid startup should fail")
	await _process_frame()
	check(renderer.grid == old_grid, "failed start preserves renderer grid")
	check(main.player.grid == old_player_grid, "failed start preserves Player grid")
	check(main.player.cell == old_player_cell, "failed start preserves Player cell")
	check(main.player.position == old_player_position, "failed start preserves Player position")
	check(camera.position == old_camera_position, "failed start preserves camera position")
	check(camera.zoom == old_camera_zoom, "failed start preserves camera zoom")

	await _remove_fixture(fixture)


func test_replay_replaces_grid_and_resets_player_spawn() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var renderer: DungeonRenderer = _find_renderer(main)
	if renderer == null or main.player == null:
		check(false, "existing rendering setup is required before replay")
		await _remove_fixture(fixture)
		return

	var old_grid: DungeonGrid = renderer.grid
	var move_succeeded := false
	for direction in [
		Vector2i.RIGHT,
		Vector2i.DOWN,
		Vector2i.LEFT,
		Vector2i.UP,
	]:
		if main.player.try_move(direction)["ok"]:
			move_succeeded = true
			break
	check(move_succeeded, "Player should move away from spawn before replay")

	main.run_manager.end_run(true, "test replay")
	var replay_result: Dictionary = main.replay_last_run()

	check(replay_result["ok"], "replay should start: %s" % replay_result["error"])
	await _process_frame()
	check(renderer.grid != old_grid, "replay should replace the DungeonGrid")
	check(main.player.grid == renderer.grid, "replay Player should use replacement grid")
	check(
		main.player.cell == renderer.grid.start_cell,
		"replay should reset Player to replacement start cell"
	)
	check(
		main.player.position == renderer.grid.cell_center(renderer.grid.start_cell),
		"replay should reset Player position at start-cell center"
	)

	await _remove_fixture(fixture)


func test_player_defeat_ends_run_once_without_hud_result_text() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var ended_events: Array = []
	main.run_manager.run_ended.connect(
		func(won: bool, reason: String) -> void:
			ended_events.append([won, reason])
	)

	var attacker := Node2D.new()
	main.add_child(attacker)
	var damage_result: Dictionary = main.player.take_damage(
		main.player.get_current_hp(),
		attacker
	)
	await _process_frame()

	check(damage_result["ok"], "fatal player damage should succeed")
	check(damage_result["defeated"], "fatal damage should defeat the player")
	check_eq(ended_events, [[false, "player died"]], "player defeat should end the run once")
	check(main.run_manager.current_run.is_empty(), "defeated run should be completed")

	main._on_player_died(attacker)
	main._on_player_died(attacker)
	await _process_frame()
	check_eq(ended_events, [[false, "player died"]], "duplicate player death handling must not end the run again")

	check(main.hud == null or not main.hud.has_node("MarginContainer/VBoxContainer/RunStatusLabel"), "HUD should not contain obsolete run result text")
	check(main.result_popup.visible, "ResultPopup should display defeat outcome")
	check_eq(main.result_popup.get_display_state()["outcome"], "Defeat", "popup defeat outcome")
	check_eq(main.result_popup.get_display_state()["reason"], "player died", "popup defeat reason")

	attacker.queue_free()
	await _remove_fixture(fixture)


func test_player_defeat_save_failure_shows_result_and_retries_same_record() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var ended_events: Array = []
	main.run_manager.run_ended.connect(
		func(won: bool, reason: String) -> void:
			ended_events.append([won, reason])
	)

	var record_path: String = main.run_manager.records_dir.path_join(
		main.run_manager.current_run["run_id"] + ".json"
	)
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)
	main.set_process(false)
	main.set_tick_input(Vector2i.ZERO)
	main.advance_fixed_ticks(3)
	var inputs: Array = main.run_manager.current_run["inputs_by_tick"].duplicate(true)
	var end_tick := inputs.size()

	var attacker := Node2D.new()
	main.add_child(attacker)
	var damage_result: Dictionary = main.player.take_damage(
		main.player.get_current_hp(),
		attacker
	)
	await _process_frame()

	check(damage_result["ok"], "fatal player damage should succeed")
	check(damage_result["defeated"], "fatal damage should defeat the player")
	check_eq(ended_events, [], "failed save must not emit run_ended")
	check_eq(
		main.run_manager.current_run.get("status", ""),
		"in_progress",
		"failed save must leave the run in progress"
	)
	check(main._player_defeat_handled, "player defeat should be handled once")

	main._on_player_died(attacker)
	main._on_player_died(attacker)
	await _process_frame()
	check_eq(ended_events, [], "duplicate player death must not emit run_ended")
	check(main._player_defeat_handled, "duplicate player death must remain protected")

	check(main.hud == null or not main.hud.has_node("MarginContainer/VBoxContainer/RunStatusLabel"), "HUD should not contain obsolete save-failure result text")
	check(main.result_popup.visible, "defeat shows the ResultPopup even when saving fails")
	check_eq(main.result_popup.get_display_state()["reason"], "player died", "popup retains the defeat reason")
	var error_label: Label = main.result_popup.get_node("PanelContainer/VBoxContainer/ErrorLabel")
	check(error_label.visible and error_label.text.contains("Cannot save run record"), "popup reports the save error")
	var retry_button: Button = main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/ReplayButton")
	var new_run_button: Button = main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton")
	check_eq(retry_button.text, "Retry Save", "the result offers a save retry")
	check(not new_run_button.disabled, "the result offers an enabled discard action")
	check_eq(new_run_button.text, "Discard & Play Again", "starting Play Again requires discarding the result")
	retry_button.pressed.emit()
	check(ended_events.is_empty() and error_label.visible, "a failed retry preserves the result and error")
	check(not main.start_run_with_seed(43)["ok"], "a seed change cannot discard the unsaved result")
	main.advance_fixed_ticks(3)
	check_eq(main.run_manager.current_run["tick_count"], end_tick, "waiting for storage must not add replay inputs")

	new_run_button.pressed.emit()
	check_eq(new_run_button.text, "Confirm Discard", "discard asks for confirmation")
	DirAccess.remove_absolute(record_path)
	retry_button.pressed.emit()
	check_eq(ended_events, [[false, "player died"]], "retry emits one saved defeat")
	var saved := RunRecordRepository.new(main.records_dir).load_last_run()
	check_eq(saved.get("inputs_by_tick"), inputs, "retry writes the original timeline to disk")
	check_eq(saved.get("reason"), "player died", "retry writes the original reason to disk")
	check(main.result_popup.visible and not error_label.visible, "saving clears the error and keeps the result")
	check(not new_run_button.disabled, "new run is available again after saving")
	check_eq(retry_button.text, "Watch Replay", "saving restores the replay action")
	check_eq(new_run_button.text, "Play Again", "saving restores the Play Again action")

	attacker.queue_free()
	await _remove_fixture(fixture)


func test_confirmed_discard_replaces_unsaved_run_and_preserves_previous_replay() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	main.set_process(false)
	check(main.run_manager.end_run(false, "previous defeat")["ok"], "save a previous run")
	var repo := RunRecordRepository.new(main.records_dir)
	var last_run_path := main.records_dir.path_join("last_run.json")
	var previous_text := FileAccess.get_file_as_string(last_run_path)
	var previous := repo.load_last_run()
	check(main.start_run_with_seed(43)["ok"], "start the next run")
	var unsaved_id: String = main.run_manager.current_run["run_id"]
	var record_path := main.records_dir.path_join(unsaved_id + ".json")
	DirAccess.remove_absolute(record_path)
	check_eq(DirAccess.make_dir_recursive_absolute(record_path), OK, "block writes to the current record")
	var ended_events: Array = []
	main.run_manager.run_ended.connect(
		func(won: bool, reason: String) -> void: ended_events.append([won, reason])
	)

	main._finish_run(true, "boss defeated")
	var new_run_button: Button = main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton")
	var error_label: Label = main.result_popup.get_node("PanelContainer/VBoxContainer/ErrorLabel")
	check(not new_run_button.disabled, "discard is available during a save failure")
	new_run_button.pressed.emit()
	check_eq(new_run_button.text, "Confirm Discard", "the first press asks for confirmation")
	check(error_label.visible and error_label.text.contains("Discard this unsaved result?"), "confirmation appears on the popup")
	check_eq(main.run_manager.current_run.get("run_id"), unsaved_id, "the first press keeps the current run")
	check_eq(FileAccess.get_file_as_string(last_run_path), previous_text, "the first press keeps the previous file")
	main.advance_fixed_ticks(30)
	check_eq(new_run_button.text, "Confirm Discard", "failed automatic retries keep the confirmation")

	new_run_button.pressed.emit()
	check(not main.result_popup.visible, "confirming discard hides the popup")
	check(main.run_manager.current_run.get("run_id") != unsaved_id, "confirming discard replaces the current run")
	check_eq(main.run_manager.current_run.get("status"), "in_progress", "the replacement run is in progress")
	main.advance_fixed_ticks(1)
	check_eq(main.current_tick, 1, "the replacement run advances gameplay")
	check(ended_events.is_empty(), "discard does not report a completed run")
	check(not main.run_manager.validate_replay_record(repo.load_run(unsaved_id))["ok"], "the discarded run cannot be replayed")
	check_eq(FileAccess.get_file_as_string(last_run_path), previous_text, "discard keeps last_run.json byte for byte")
	check_eq(main.run_manager.last_run, previous, "discard keeps the previous replay in memory")

	check(main.run_manager.abandon_run()["ok"], "leave the replacement run to replay the previous run")
	check(main.run_manager.load_last_run()["ok"], "reload the previous replay from disk")
	var replay: Dictionary = main.replay_last_run()
	check(replay["ok"], "the previous completed run is still playable")
	check_eq(replay.get("replay_source_run_id"), previous.get("run_id"), "replay uses the previous completed run")
	await _remove_fixture(fixture)


func test_confirmed_discard_starts_new_run_while_storage_is_unavailable() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	main.set_process(false)
	var unsaved_id: String = main.run_manager.current_run["run_id"]
	var last_run_path := main.records_dir.path_join("last_run.json")
	var previous_text := FileAccess.get_file_as_string(last_run_path)
	main.run_manager.records_dir = last_run_path.path_join("unavailable")
	expect_error("Could not create directory")
	main._on_player_died(null)
	var new_run_button: Button = main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton")
	new_run_button.pressed.emit()
	new_run_button.pressed.emit()

	check(not main.result_popup.visible, "the player can leave despite the storage failure")
	check(main.run_manager.current_run.get("run_id") != unsaved_id, "a fresh run starts without storage")
	check_eq(FileAccess.get_file_as_string(last_run_path), previous_text, "discard preserves the existing index")
	main.run_manager.records_dir = main.records_dir
	main._on_player_died(null)
	var saved := RunRecordRepository.new(main.records_dir).load_last_run()
	check_eq(saved.get("status"), "completed", "the replacement run can save after storage recovers")
	check(saved.get("run_id") != unsaved_id, "saving after recovery does not complete the discarded run")
	await _remove_fixture(fixture)


func test_camera_zooms_in_and_follows_the_player() -> void:
	# The default run uses the room-grid layout: after the floor intro the
	# camera zooms in on the player and follows them.
	var fixture := await _create_fixture(false)
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var camera: Camera2D = _find_camera(main)
	if camera == null or main.room_controller == null:
		check(false, "camera and room controller are required for follow test")
		await _remove_fixture(fixture)
		return
	check(main.is_room_grid_run(), "default run should use the room-grid layout")

	var room_index: int = main.room_controller.room_at(main.player.cell)
	check(room_index != -1, "player should start inside a room")
	var rect: Rect2i = main.room_controller.get_room_rect(room_index).grow(1)
	check_eq(main.get_camera_focus_rect(), rect, "fog should be heading to the start room")
	var tree := Engine.get_main_loop() as SceneTree
	# Another test may leave the tree paused; the camera only moves unpaused.
	var was_paused := tree.paused
	tree.paused = false
	await tree.create_timer(main.FLOOR_INTRO_HOLD + main.ROOM_ZOOM_TIME * 2.0 + 0.5).timeout

	var follow_zoom: float = main.get_follow_zoom()
	check(absf(camera.zoom.x - follow_zoom) < 0.001, "camera should be zoomed in on the player")
	var viewport_size: Vector2 = main.get_viewport().get_visible_rect().size
	var room_size := Vector2(rect.size) * DungeonGrid.CELL_SIZE
	check(
		viewport_size.y / camera.zoom.y < room_size.y,
		"follow camera should show less than the whole room height"
	)
	check(
		camera.position.distance_to(main.get_follow_camera_target()) < DungeonGrid.CELL_SIZE * 0.5,
		"camera should have caught up with the player"
	)
	# Moving the player moves the camera with them (visual only).
	var before: Vector2 = main.get_follow_camera_target()
	var moved := false
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		for _i in 3:
			if main.player.try_move(direction)["ok"]:
				moved = true
		if moved:
			break
	check(moved, "fixture should allow the player to move")
	if moved:
		await tree.create_timer(0.6).timeout
		check(main.get_follow_camera_target() != before, "follow target should move with the sprite")
		check(
			camera.position.distance_to(main.get_follow_camera_target()) < DungeonGrid.CELL_SIZE * 0.5,
			"camera should follow the player after they move"
		)
	tree.paused = was_paused

	await _remove_fixture(fixture)


func test_camera_centres_the_sprite_at_room_edge_door_and_corridor() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	var tree := main.get_tree()
	var was_paused := tree.paused
	tree.paused = false
	await tree.create_timer(Main.FLOOR_INTRO_HOLD + Main.ROOM_ZOOM_TIME * 2.0).timeout

	# Seed 42's start room has a passage to the right, one row below the spawn.
	var start_room: int = main.room_controller.room_at(main.player.cell)
	var rect: Rect2i = main.room_controller.get_room_rect(start_room)
	_walk_camera_player(main, Vector2i.RIGHT, rect.end.x - 1 - main.player.cell.x)
	await tree.create_timer(0.65).timeout
	_check_camera_player_centred(main, "room edge")
	check_eq(main.dungeon_renderer.view_rect, rect.grow(1), "room edge should keep the room fog bounds")
	check(not main.dungeon_renderer.view_is_overview, "room edge should keep room fog")

	_walk_camera_player(main, Vector2i.DOWN, 1)
	_walk_camera_player(main, Vector2i.RIGHT, 1)
	check(main.room_controller.is_door(main.player.cell), "player should be at the door")
	await tree.create_timer(0.65).timeout
	_check_camera_player_centred(main, "door")
	check(main.dungeon_renderer.view_is_overview, "door should use passage fog")
	for room_index in main.room_controller.rooms_of_passage(main.player.cell):
		var room_rect: Rect2i = main.room_controller.get_room_rect(room_index)
		check(main.dungeon_renderer.view_rect.encloses(room_rect.grow(1)), "passage view should include the joined room")
		if room_index != start_room:
			check(not main.dungeon_renderer.is_cell_visible_in_fog(room_rect.get_center()), "unvisited room should stay hidden from lock-on")

	_walk_camera_player(main, Vector2i.RIGHT, 1)
	check(main.room_controller.is_corridor(main.player.cell), "player should be in the corridor")
	await tree.create_timer(0.65).timeout
	_check_camera_player_centred(main, "corridor")
	check(main.dungeon_renderer.view_is_overview, "corridor should keep passage fog")
	tree.paused = was_paused
	await _remove_fixture(fixture)


func test_camera_tab_returns_to_the_player_after_crossing_a_door() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	var tree := main.get_tree()
	var was_paused := tree.paused
	tree.paused = false
	var camera := main.dungeon_camera
	var start_room: int = main.room_controller.room_at(main.player.cell)
	_set_camera_tab(main, true)
	await tree.create_timer(Main.ROOM_ZOOM_TIME + 0.1).timeout
	check(camera.zoom.x < main.get_follow_zoom(), "Tab should show the whole floor")
	var floor_rect := main.dungeon_renderer.view_rect
	var floor_position := camera.position
	var room_rect: Rect2i = main.room_controller.get_room_rect(start_room)
	_walk_camera_player(main, Vector2i.RIGHT, room_rect.end.x - 1 - main.player.cell.x)
	_walk_camera_player(main, Vector2i.DOWN, 1)
	_walk_camera_player(main, Vector2i.RIGHT, 2)
	await _process_frame()
	check_eq(camera.position, floor_position, "held Tab should keep the floor framed while moving")
	check_eq(main.dungeon_renderer.view_rect, floor_rect, "held Tab should keep floor fog bounds")
	check(main.room_controller.is_corridor(main.player.cell), "player should release Tab in the corridor")

	_set_camera_tab(main, false)
	var return_tween := main._camera_tween
	check(return_tween != null and return_tween.is_valid(), "Tab release should start a return tween")
	_walk_camera_player(main, Vector2i.RIGHT, 5)
	var entered: int = main.room_controller.room_at(main.player.cell)
	check(entered >= 0 and entered != start_room, "player should reach the next room during the return")
	check_eq(main._camera_tween, return_tween, "crossing the door should keep the running return tween")
	await tree.create_timer(Main.ROOM_ZOOM_TIME + 0.45).timeout
	_check_camera_player_centred(main, "Tab release")
	check_eq(main.dungeon_renderer.view_rect, main.room_controller.get_room_rect(entered).grow(1), "release should restore fog for the room reached during the zoom")
	check(not main.dungeon_renderer.view_is_overview, "release should restore room fog")
	tree.paused = was_paused
	await _remove_fixture(fixture)


func test_camera_restarts_the_intro_on_floor_new_run_and_replay() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	var tree := main.get_tree()
	var was_paused := tree.paused
	tree.paused = false
	var camera := main.dungeon_camera
	_set_camera_tab(main, true)
	var previous_tween := main._camera_tween
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	var stairs: Vector2i = main.get_staircase_cell()
	check(stairs.x >= 0, "defeating the boss should open the stairs")
	main.player.cell = stairs + Vector2i.LEFT
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main.set_tick_input(Vector2i.RIGHT)
	main.advance_fixed_tick()
	main.set_tick_input(Vector2i.ZERO)
	check_eq(main.current_floor, 2, "fixed tick on stairs should load the next floor")
	_check_camera_intro_reset(main, previous_tween, "floor two")
	var overview_position := camera.position
	await tree.create_timer(Main.FLOOR_INTRO_HOLD * 0.5).timeout
	check_eq(camera.position, overview_position, "intro should hold the whole floor before zooming")
	var overview_offset := _camera_player_offset(main)
	var largest_offset := overview_offset
	while main._camera_tween != null and main._camera_tween.is_running():
		await _process_frame()
		largest_offset = largest_offset.max(_camera_player_offset(main))
	check(largest_offset.x <= overview_offset.x + 1.0 and largest_offset.y <= overview_offset.y + 1.0,
		"floor intro should move the stationary player towards the screen centre throughout the zoom")
	_check_camera_player_centred(main, "floor two")

	check(main.run_manager.end_run(false, "camera replay fixture").get("ok", false), "fixture run should end before replay")
	_set_camera_tab(main, true)
	previous_tween = main._camera_tween
	check(main.replay_last_run().get("ok", false), "fixture should start replay")
	check_eq(main.current_floor, 1, "replay should return to the first floor")
	_check_camera_intro_reset(main, previous_tween, "replay")
	await tree.create_timer(Main.FLOOR_INTRO_HOLD + Main.ROOM_ZOOM_TIME * 2.0 + 0.25).timeout
	_check_camera_player_centred(main, "replay")
	_set_camera_tab(main, true)
	previous_tween = main._camera_tween
	check(main.start_run_with_seed(777).get("ok", false), "fixture should start a new run")
	_check_camera_intro_reset(main, previous_tween, "new run")
	await tree.create_timer(Main.FLOOR_INTRO_HOLD + Main.ROOM_ZOOM_TIME * 2.0 + 0.25).timeout
	_check_camera_player_centred(main, "new run")
	tree.paused = was_paused
	await _remove_fixture(fixture)


func _walk_camera_player(main: Main, direction: Vector2i, steps: int) -> void:
	main.set_tick_input(direction)
	for _step in steps:
		var target := main.player.cell + direction
		for _tick in 20:
			main.advance_fixed_tick()
			if main.player.cell == target:
				break
		check_eq(main.player.cell, target, "camera fixture should reach %s" % target)
	main.set_tick_input(Vector2i.ZERO)


func _set_camera_tab(main: Main, pressed: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_TAB
	event.pressed = pressed
	main.get_viewport().push_input(event)


func _check_camera_player_centred(main: Main, label: String) -> void:
	var play_size := _camera_play_size(main)
	var offset := _camera_player_offset(main)
	check(offset.x <= play_size.x * 0.15 and offset.y <= play_size.y * 0.15,
		"%s: rendered player should be in the middle of the play area (offset %s)" % [label, offset])
	check(is_equal_approx(main.dungeon_camera.zoom.x, main.get_follow_zoom()), "%s: follow zoom should be restored" % label)


func _camera_player_offset(main: Main) -> Vector2:
	var viewport := main.get_viewport()
	main.dungeon_camera.force_update_scroll()
	var sprite := main.player.get_node("VisualSprite") as Sprite2D
	var screen_point: Vector2 = viewport.get_canvas_transform() * sprite.global_position
	return (screen_point - _camera_play_size(main) * 0.5).abs()


func _camera_play_size(main: Main) -> Vector2:
	return main.get_viewport().get_visible_rect().size - Vector2(0.0, Main.HOTBAR_RESERVED_HEIGHT)


func _check_camera_intro_reset(main: Main, previous_tween: Tween, label: String) -> void:
	check(previous_tween != null and not previous_tween.is_valid(), "%s: previous camera tween should be cancelled" % label)
	check(not main._overview_held, "%s: held Tab should be reset" % label)
	check(main.dungeon_renderer.view_is_overview, "%s: intro should start with floor fog" % label)
	check(main.dungeon_camera.zoom.x < main.get_follow_zoom(), "%s: intro should start zoomed out" % label)


func test_multi_seed_and_multi_config_runs_update_rendering_and_collision() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	var renderer: DungeonRenderer = _find_renderer(main)
	var camera: Camera2D = _find_camera(main)
	if renderer == null or main.player == null or camera == null:
		check(false, "Main should own renderer, player, and camera")
		await _remove_fixture(fixture)
		return

	var configs := [
		CONFIG,
		{
			"width": 30,
			"height": 30,
			"min_rooms": 2,
			"max_rooms": 4,
			"min_room_size": 3,
			"max_room_size": 6,
		},
		{
			"width": 20,
			"height": 20,
			"min_rooms": 2,
			"max_rooms": 4,
			"min_room_size": 3,
			"max_room_size": 5,
		},
		{
			"width": 60,
			"height": 40,
			"min_rooms": 6,
			"max_rooms": 10,
			"min_room_size": 4,
			"max_room_size": 8,
		},
	]
	var seeds := [0, 1, 7, 42, 99, 12345]

	for config in configs:
		for seed_value in seeds:
			main.run_manager.end_run(true, "multi-seed test")
			var start_result: Dictionary = main.start_run(seed_value, config)
			var label := "seed %d (%dx%d)" % [seed_value, config["width"], config["height"]]
			check(start_result["ok"], "%s: start_run failed: %s" % [label, start_result.get("error", "")])
			if not start_result["ok"]:
				continue
			await _process_frame()

			var grid: DungeonGrid = renderer.grid
			check(grid != null, "%s: renderer.grid should be set" % label)
			if grid == null:
				continue
			var dungeon: Dictionary = start_result["dungeon"]
			var generated_start: Vector2i = dungeon["start_cell"]
			check_eq(Vector2i(grid.width, grid.height), Vector2i(config["width"], config["height"]), "%s: grid size" % label)
			check_eq(Vector2i(grid.width, grid.height), Vector2i(dungeon["width"], dungeon["height"]), "%s: generated grid size" % label)
			var mismatch := Vector2i(-1, -1)
			for y in dungeon["height"]:
				for x in dungeon["width"]:
					var cell := Vector2i(x, y)
					# Room obstacles (pillars, crates) are floor tiles that are not walkable.
					var is_floor: bool = dungeon["tiles"][y][x] == GridScript.FLOOR
					if grid.is_floor(cell) != is_floor \
							or grid.is_walkable(cell) != (is_floor and not grid.is_cell_solid(cell)):
						mismatch = cell
						break
				if mismatch != Vector2i(-1, -1):
					break
			check_eq(mismatch, Vector2i(-1, -1), "%s: renderer grid differs from generated tiles" % label)
			check_eq(grid.start_cell, generated_start, "%s: renderer start cell" % label)
			check(main.player.grid == grid, "%s: player and renderer should share grid" % label)
			check_eq(main.player.cell, generated_start, "%s: player spawn cell" % label)
			check_eq(main.player.global_position, renderer.to_global(grid.cell_center(generated_start)), "%s: player spawn position" % label)

			var viewport_size: Vector2 = main.get_viewport().get_visible_rect().size
			var world_width: float = viewport_size.x / maxf(camera.zoom.x, 0.001)
			var world_height: float = viewport_size.y / maxf(camera.zoom.y, 0.001)
			var dungeon_width: float = grid.width * DungeonGrid.CELL_SIZE
			var dungeon_height: float = grid.height * DungeonGrid.CELL_SIZE
			check(world_width >= dungeon_width * 1.05, "%s: camera width coverage" % label)
			check(world_height >= dungeon_height * 1.05, "%s: camera height coverage" % label)

			var moved := false
			for direction in [Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT, Vector2i.UP]:
				var target: Vector2i = main.player.cell + direction
				var before_cell: Vector2i = main.player.cell
				var move_result: Dictionary = main.player.try_move(direction)
				if grid.is_walkable(target):
					check(move_result["ok"], "%s: walkable step to %s should succeed" % [label, target])
					if move_result["ok"]:
						moved = true
						break
				else:
					check(not move_result["ok"], "%s: blocked step to %s should fail" % [label, target])
					check_eq(main.player.cell, before_cell, "%s: blocked step should keep player cell" % label)
			check(moved, "%s: player should have at least one walkable neighbor from start" % label)

	await _remove_fixture(fixture)


func test_switching_layouts_cancels_previous_floor_camera_intro() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	var intro := main._camera_tween
	if intro == null or not intro.is_valid():
		check(false, "the starting room-grid floor should have an active camera intro")
		await _remove_fixture(fixture)
		return
	intro.pause()

	check(main.run_manager.end_run(true, "switch layouts")["ok"], "finish the room-grid run")
	check(main.start_run(12345, CONFIG)["ok"], "start a run with the BSP layout")
	check(not main.is_room_grid_run(), "the replacement run should use the BSP layout")
	var camera := main.dungeon_camera
	var frame_position := camera.position
	var frame_zoom := camera.zoom
	# Check the old animation past its zoom and callback without waiting on frames.
	if intro.is_valid():
		intro.custom_step(Main.FLOOR_INTRO_HOLD + Main.ROOM_ZOOM_TIME * 2.0 + 0.1)
	check_eq(camera.position, frame_position, "the previous intro must not move the BSP camera")
	check_eq(camera.zoom, frame_zoom, "the previous intro must not overwrite the BSP zoom")

	await _remove_fixture(fixture)


func test_hud_remains_compatible_after_rendering_start() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	check(main.hud != null, "Main should retain the existing HUD")
	if main.hud == null:
		await _remove_fixture(fixture)
		return

	check(main.hud.has_method("get_display_state"), "HUD should expose get_display_state")
	if main.hud.has_method("get_display_state"):
		var state: Dictionary = main.hud.get_display_state()
		check_eq(state["current_hp"], 100, "HUD should show initial Current HP")
		check_eq(state["max_hp"], 100, "HUD should show initial Max HP")
		check_eq(state["inventory_capacity"], 12, "HUD should show base Inventory capacity")
		check(state["seed"] != "—", "HUD should receive the successful startup seed")

	await _remove_fixture(fixture)


func test_main_inventory_e_input_opens_once() -> void:
	var fixture := await _create_fixture()
	var main: Main = fixture["main"]
	if main == null:
		await _remove_fixture(fixture)
		return
	await _process_frame()

	check(main.inventory_ui != null, "Main should have a production Inventory UI")
	if main.inventory_ui == null:
		await _remove_fixture(fixture)
		return

	main.get_tree().paused = false
	check(not main.inventory_ui.is_inventory_open(), "Inventory should start closed")
	check(not main.inventory_ui.visible, "Inventory should start hidden")

	var event := InputEventKey.new()
	event.pressed = true
	event.echo = false
	event.keycode = KEY_E
	main.get_viewport().push_input(event)
	await _process_frame()

	check(main.inventory_ui.is_inventory_open(), "viewport E event should open Main Inventory")
	check(main.inventory_ui.visible, "viewport E event should show Main Inventory")
	check(main.get_tree().paused, "viewport E event should pause gameplay")

	var echo_event := event.duplicate() as InputEventKey
	echo_event.echo = true
	main.get_viewport().push_input(echo_event)
	await _process_frame()
	check(main.inventory_ui.is_inventory_open(), "echo event must not toggle Inventory twice")

	var close_event := InputEventKey.new()
	close_event.pressed = true
	close_event.echo = false
	close_event.keycode = KEY_E
	main.get_viewport().push_input(close_event)
	await _process_frame()
	check(not main.inventory_ui.is_inventory_open(), "second physical E event should close Inventory")
	check(not main.inventory_ui.visible, "second physical E event should hide Inventory")
	check(not main.get_tree().paused, "second physical E event should resume gameplay")

	await _remove_fixture(fixture)


func _create_fixture(variable_shapes: bool = true) -> Dictionary:
	var tree := Engine.get_main_loop() as SceneTree
	var main_node: Node = MainScene.instantiate()
	check(main_node is Main, "main.tscn should attach the Main script")
	if not (main_node is Main):
		if is_instance_valid(main_node):
			main_node.queue_free()
			await _process_frame()
		return {
			"main": null,
			"records_dir": "",
		}
	var main: Main = main_node as Main
	# Set the records folder before _ready() starts the first run, so the run
	# and its record live in the same folder (and no file goes to user://runs).
	var records_dir := "user://test_phase75_rendering/%d" % Time.get_ticks_usec()
	main.records_dir = records_dir
	main.auto_start_run = variable_shapes
	tree.root.add_child(main)
	if not variable_shapes:
		var config := Main.DEFAULT_RUN_CONFIG.merged({"variable_room_shapes": false}, true)
		check(main.start_run(Main.DEFAULT_START_SEED, config)["ok"], "legacy camera fixture starts")
	await tree.process_frame
	await tree.process_frame
	return {
		"main": main,
		"records_dir": records_dir,
	}


func _process_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame


func _find_renderer(main: Main) -> DungeonRenderer:
	var renderers: Array = main.find_children("*", "DungeonRenderer", true, false)
	if renderers.is_empty():
		return null
	return renderers[0]


func _find_camera(main: Main) -> Camera2D:
	var cameras: Array = main.find_children("*", "Camera2D", true, false)
	if cameras.is_empty():
		return null
	return cameras[0]


func _remove_fixture(fixture: Dictionary) -> void:
	var main: Main = fixture["main"]
	if is_instance_valid(main):
		main.queue_free()
		await _process_frame()
	if fixture["records_dir"] != "":
		_remove_dir(fixture["records_dir"])


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)
