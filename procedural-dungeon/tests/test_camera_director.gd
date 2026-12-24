extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const Director := preload("res://scripts/visuals/camera_director.gd")
const Shake := preload("res://scripts/visuals/screen_shake.gd")
const SettingsScene := preload("res://scenes/ui/settings_ui.tscn")
const TICK := Main.FIXED_TICK_SECONDS
const CONFIG := {
	"layout": "room_grid", "grid_cols": 3, "grid_rows": 3,
	"room_width": 13, "room_height": 9, "min_rooms": 3, "max_rooms": 3,
	"min_boss_distance": 1, "corridor_length": 2, "corridor_width": 3,
	"floors": 1,
}

var main: Main
var records_dir: String


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_camera_director/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = records_dir.path_join("settings.cfg")
	main.set_process(false)
	tree.root.add_child(main)
	main.sound_manager.toggle_mute()


func after_each() -> void:
	Input.action_release("attack")
	if is_instance_valid(main):
		main.free()
	_remove_dir(records_dir)


func _cleanup() -> void:
	var tree := main.get_tree()
	main.queue_free()
	await tree.process_frame
	main = null


func _start(floors: int = 1) -> void:
	var config := CONFIG.duplicate()
	config["floors"] = floors
	check(main.start_run(42, config).get("ok", false), "camera fixture should start")


func _follow_now() -> void:
	main._cancel_camera_tween()
	main._camera_follow = true
	main._apply_follow_view()
	main.camera_director.snap_follow(main._camera_player_center(), main.get_follow_zoom())


func test_screen_space_look_is_bounded_smooth_and_independent_of_camera_position() -> void:
	_start()
	_follow_now()
	var director := main.camera_director
	var size := Vector2(1000, 715)
	var center := Vector2(size.x, size.y - Director.HOTBAR_RESERVED_HEIGHT) * 0.5
	check_eq(director.mouse_look_target(center + Vector2(10, 0), size), Vector2.ZERO, "small screen displacement is a dead zone")
	var desired := director.mouse_look_target(center + Vector2(800, 100), size)
	check(is_equal_approx(desired.length(), DungeonGrid.CELL_SIZE), "look-ahead is capped at one tile")
	var base := main.get_follow_zoom()
	director.update_follow(0.02, main._camera_player_center(), base, desired)
	check(director.look_offset.length() > 0.0 and director.look_offset.length() < desired.length(), "look eases towards the offset")
	for _i in range(60):
		director.update_follow(TICK, main._camera_player_center(), base, desired)
		check_eq(director.mouse_look_target(center + Vector2(800, 100), size), desired, "camera movement cannot amplify the mouse displacement")
	check(director.look_offset.distance_to(desired) < 0.01, "look converges to the capped offset")

	# Sample the aim from the currently rendered canvas, with the camera displaced.
	main.dungeon_camera.force_update_scroll()
	main.player.set_live_mouse_aim_enabled(true)
	var cursor_world := main.player.get_global_mouse_position()
	var expected := Player.quantize_aim_vector(cursor_world - main.player.position)
	check_eq(main.player.sample_live_mouse_aim(), expected, "free aim still uses the actual cursor world point")
	var shots: Array[Vector2] = []
	main.player.projectile_fired.connect(func(shot: Projectile, _direction: Vector2i) -> void:
		shots.append(shot.velocity_dir))
	main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_tick()
	check_eq(shots.size(), 1, "a free-aim shot should fire with look-ahead active")
	if shots.size() == 1:
		check(shots[0].is_equal_approx(expected), "visual look-ahead must preserve the cursor aim")

	main.player.set_auto_target_enabled(true)
	check_eq(main._camera_look_target(), Vector2.ZERO, "auto-aim ignores the physical mouse")
	main.player.set_auto_target_enabled(false)
	main.settings_ui.open_panel()
	check_eq(main._camera_look_target(), Vector2.ZERO, "open settings ignores the physical mouse")
	main.settings_ui.close_panel()
	main.close_pause_menu()  # closing Settings now returns to the pause menu
	main.set_replay_input_sequence([])
	check_eq(main._camera_look_target(), Vector2.ZERO, "replay uses a centred follow camera")
	await _cleanup()


func test_directional_shake_levels_are_capped_and_decay() -> void:
	var shake := Shake.new(Shake.shake_rng(42))
	for _i in range(30):
		shake.add_impact(Vector2.LEFT, Shake.SHOT_TRAUMA)
	check_eq(shake.get_trauma(), Shake.SHOT_TRAUMA, "rapid and multi-shot recoil never stacks")
	var recoil := shake.advance(0.0)
	check(recoil.x < 0.0 and absf(recoil.y) < absf(recoil.x), "recoil kicks opposite the shot")
	shake.reset()
	shake.add_impact(Vector2.RIGHT, Shake.ENEMY_HIT_TRAUMA)
	check(shake.advance(0.0).x > 0.0, "enemy hit kicks along the impact")
	check(Shake.SHOT_TRAUMA < Shake.ENEMY_HIT_TRAUMA and Shake.ENEMY_HIT_TRAUMA < Shake.PLAYER_HIT_TRAUMA, "shot, hit and hurt intensity increase")
	shake.add_impact(Vector2.DOWN, Shake.SLAM_TRAUMA)
	shake.add_impact(Vector2.UP, Shake.SHOT_TRAUMA)
	check_eq(shake.get_trauma(), Shake.SLAM_TRAUMA, "weak recoil cannot replace strong impact")
	check(shake.advance(0.0).y > 0.0, "slam retains the strong kick")
	shake.advance(1.0)
	check_eq(shake.advance(TICK), Vector2.ZERO, "directional impulses settle")

	_start()
	main.set_tick_input(Vector2i.ZERO, true, false, Vector2i.RIGHT)
	main.advance_fixed_tick()
	check_eq(main.screen_shake.get_trauma(), Shake.SHOT_TRAUMA, "projectile signal triggers recoil")
	check(main.screen_shake.advance(0.0).x < 0.0, "rightward projectile kicks the camera left")
	main.screen_shake.reset()
	main.boss.ground_slam_impacted.emit(main.player.cell, false, 0)
	check_eq(main.screen_shake.get_trauma(), Shake.SLAM_TRAUMA, "slam signal shakes even when the player dodges")
	check(main.screen_shake.advance(0.0).y > 0.0, "a slam centred on the player still kicks downwards")
	await _cleanup()


func test_boss_intro_freezes_every_tick_and_returns_to_player() -> void:
	_start()
	_follow_now()
	_enter_boss()
	var director := main.camera_director
	check(director.intro_active and director.boss_intro_seen, "entering the boss room starts its intro")
	check(director._intro_label.visible and director._intro_label.text == "Brood Mother", "intro shows the boss title")
	check(director._intro_label.anchor_top > 0.2, "boss title sits below the boss health bar")
	var tick := main.tick_counter
	var inputs: Array = main.run_manager.current_run["inputs_by_tick"].duplicate(true)
	var play_time := main.play_time_seconds
	var hp := main.player.get_current_hp()
	var boss_hp: int = main.boss.get_current_hp()
	main.advance_fixed_ticks(20)
	main.step_fixed_tick(0.5)
	main._process(Director.BOSS_PAN_IN)
	check(director.intro_active, "pan holds on the boss")
	var center := director.centered_target(main.boss.position, main.get_follow_zoom())
	check(main.dungeon_camera.position.distance_to(center) < 0.01, "camera reaches the boss")
	main._process(Director.BOSS_INTRO_DURATION - Director.BOSS_PAN_IN)
	check(not director.intro_active and not director._intro_label.visible, "intro ends after 1.8 real seconds")
	check_eq(main.tick_counter, tick, "no direct or frame-driven fixed ticks during the intro")
	check_eq(main.run_manager.current_run["inputs_by_tick"], inputs, "the pan records no tick inputs")
	check_eq(main.play_time_seconds, play_time, "intro does not count as gameplay time")
	check_eq(main.player.get_current_hp(), hp, "player HP is frozen")
	check_eq(main.boss.get_current_hp(), boss_hp, "boss HP is frozen")
	check(main.dungeon_camera.position.distance_to(main.get_follow_camera_target()) < 0.01, "pan returns to the player")
	main._on_room_entered(main.room_controller.room_at(main.boss.cell))
	check(not director.intro_active, "subsequent entries do not repeat the intro")
	main._process(TICK)
	check_eq(main.tick_counter, tick + 1, "the next frame resumes one normal tick")
	await _cleanup()


func test_skip_input_does_not_fire_or_dash() -> void:
	_start()
	_enter_boss()
	main.clear_tick_input()
	var tick := main.tick_counter
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	Input.action_press("attack")
	main._input(click)
	check(not main.camera_director.intro_active, "a click skips the intro")
	main.advance_fixed_tick()
	check(not main.run_manager.current_run["inputs_by_tick"][tick]["attack"], "the held skip click is suppressed")
	Input.action_release("attack")
	main.advance_fixed_tick()
	main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_tick()
	check(main.run_manager.current_run["inputs_by_tick"][tick + 2]["attack"], "a subsequent attack is accepted")

	check(main.run_manager.abandon_run()["ok"], "start another encounter")
	_start()
	_enter_boss()
	main.clear_tick_input()
	tick = main.tick_counter
	click.button_index = MOUSE_BUTTON_RIGHT
	main._input(click)
	main.advance_fixed_tick()
	check(not main.run_manager.current_run["inputs_by_tick"][tick]["dash"], "right-click skip does not become a dash")
	check(not main.player.is_dashing(), "player did not dash")

	check(main.run_manager.abandon_run()["ok"], "start a keyboard skip fixture")
	_start()
	_enter_boss()
	main.clear_tick_input()
	tick = main.tick_counter
	var key := InputEventKey.new()
	key.physical_keycode = KEY_J
	key.pressed = true
	Input.action_press("attack")
	main._input(key)
	main.advance_fixed_tick()
	check(not main.camera_director.intro_active, "a key press also skips the intro")
	check(not main.run_manager.current_run["inputs_by_tick"][tick]["attack"], "keyboard skip cannot become an attack")
	Input.action_release("attack")
	await _cleanup()


func test_boss_defeat_uses_real_time_and_preserves_fixed_tick_delta() -> void:
	_start(2)
	_follow_now()
	var zoom := main.get_follow_zoom()
	var old_tick := main.tick_counter
	var old_time := main.play_time_seconds
	var old_scale := Engine.time_scale
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check_eq(main.camera_director.defeat_remaining, Director.BOSS_DEFEAT_DURATION, "boss defeat starts a 0.7 s effect")
	main._process(0.35)
	check_eq(main.tick_counter - old_tick, 8, "0.35 seconds at 40 percent speed yields 8 fixed ticks")
	check(main.dungeon_camera.zoom.x > zoom, "camera zooms in slightly during defeat")
	main._process(0.35)
	check_eq(main.tick_counter - old_tick, 16, "0.7 seconds yields 16 fixed ticks")
	check(is_equal_approx(main.play_time_seconds - old_time, 16 * TICK), "each fixed tick still has the original delta")
	check(is_zero_approx(main.camera_director.defeat_remaining), "slow motion expires in real time")
	check(is_equal_approx(main.dungeon_camera.zoom.x, zoom), "zoom returns to its base")
	check_eq(Engine.time_scale, old_scale, "the engine clock is untouched")
	var tick := main.tick_counter
	main._process(0.1)
	check_eq(main.tick_counter - tick, 6, "normal tick rate resumes")
	check(main.descend_stairs()["ok"], "defeat effect does not prevent floor progression")
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check(not main.result_popup.visible and main.run_manager.last_run["won"], "final victory is saved before the popup appears")
	main._process(Director.BOSS_DEFEAT_DURATION)
	check(main.result_popup.visible and main.run_manager.last_run["won"], "final boss defeat still shows the victory result")
	check_eq(Engine.time_scale, old_scale, "ending the run does not change engine time")
	await _cleanup()


func test_final_boss_result_waits_for_rendered_zoom_after_immediate_save() -> void:
	_start()
	main.set_process(false)
	_enter_boss()
	main._finish_boss_intro()
	# Even an in-flight overview tween must yield to the defeat camera.
	main.set_floor_overview(true)
	var ended: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void:
		ended.append([won, reason]))
	var before: Dictionary = main.run_manager.current_run.duplicate(true)
	var play_time := main.play_time_seconds
	var tick := main.tick_counter
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check_eq(ended, [[true, "boss defeated"]], "run ends synchronously on the lethal hit")
	check(main.run_manager.current_run.is_empty(), "the run is completed immediately")
	var record: Dictionary = main.run_manager.last_run.duplicate(true)
	check_eq(record["tick_count"], before["tick_count"], "victory keeps its original recorded tick count")
	check_eq(record["inputs_by_tick"], before["inputs_by_tick"], "victory preserves recorded inputs")
	check_eq(record["actions"], before["actions"], "victory preserves recorded actions")
	var saved_path := records_dir.path_join("last_run.json")
	var saved_text := FileAccess.get_file_as_string(saved_path)
	check_eq(JSON.parse_string(saved_text)["status"], "completed", "victory is already saved on disk")
	check(not main.result_popup.visible, "the popup cannot cover the death effect")
	check(main._camera_follow and main._camera_tween == null, "defeat takes control of the camera")
	var base_zoom := main.get_follow_zoom()
	for _i in range(21):
		main._process(TICK)
	check(main.dungeon_camera.zoom.x > base_zoom, "the actual camera zooms after the run has ended")
	check(not main.result_popup.visible, "the popup remains hidden at peak zoom")
	check(not main.open_pause_menu(), "the pending result cannot open the pause menu")
	var tree := main.get_tree()
	await tree.process_frame
	var buttons: HBoxContainer = main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons")
	for button in buttons.get_children():
		check(not button.is_visible_in_tree(), "hidden result buttons cannot receive GUI input")
		for pressed in [true, false]:
			var click := InputEventMouseButton.new()
			click.button_index = MOUSE_BUTTON_LEFT
			click.position = button.get_global_rect().get_center()
			click.pressed = pressed
			tree.root.push_input(click)
			var key := InputEventKey.new()
			key.keycode = KEY_ENTER
			key.pressed = pressed
			tree.root.push_input(key)
	check(main.run_manager.current_run.is_empty() and not main.result_popup.visible, "clicks and keys cannot start a new run during defeat")
	for _i in range(20):
		main._process(TICK)
	check(not main.result_popup.visible, "the popup stays hidden just before 0.7 seconds")
	main._process(2.0 * TICK)
	check(main.result_popup.visible, "the result appears after the effect")
	check(is_equal_approx(main.dungeon_camera.zoom.x, base_zoom), "camera returns to base zoom when the popup appears")
	check_eq(main.result_popup.get_display_state()["outcome"], "Victory", "the delayed result is the saved victory")
	check_eq(main.play_time_seconds, play_time, "presentation does not add recorded play time")
	check_eq(main.tick_counter - tick, 43, "post-run frames retain the normal fixed tick budget")
	check_eq(main.run_manager.last_run, record, "the record remains unchanged during presentation")
	check_eq(FileAccess.get_file_as_string(saved_path), saved_text, "no delayed rewrite of the result")
	check_eq(ended, [[true, "boss defeated"]], "presentation emits no extra end signal")
	await _cleanup()


func test_final_result_immediate_for_reduced_motion_pause_and_defeat() -> void:
	_start()
	main.settings_ui.set_reduced_motion_enabled(true, false)
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check(main.result_popup.visible, "reduced motion shows victory immediately")
	_start()
	main.settings_ui.set_reduced_motion_enabled(false, false)
	var tree := main.get_tree()
	tree.paused = true
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check(main.result_popup.visible, "a victory while paused is immediately visible")
	tree.paused = false
	_start()
	main.camera_director.start_boss_defeat()
	main._on_player_died(null)
	check(main.result_popup.visible and not main.result_popup.get_display_state()["won"], "defeat shows immediately even during a camera effect")
	await _cleanup()


func test_pause_during_final_defeat_reveals_result() -> void:
	_start()
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check(not main.result_popup.visible, "victory is initially hidden")
	var tree := main.get_tree()
	tree.paused = true
	check(main.result_popup.visible, "pausing during the effect reveals the saved result")
	tree.paused = false
	await _cleanup()


func test_room_size_zoom_preserves_13_by_9_and_eases_between_sizes() -> void:
	_start()
	_follow_now()
	var director := main.camera_director
	var height := main.get_viewport().get_visible_rect().size.y
	var old_zoom := maxf((height - Main.HOTBAR_RESERVED_HEIGHT) / (6.0 * DungeonGrid.CELL_SIZE), 0.01)
	check_eq(main.get_follow_zoom(), old_zoom, "13x9 retains the previous follow zoom")
	director.room_size = Vector2i(26, 18)
	var larger := main.get_follow_zoom()
	check(larger < old_zoom and larger >= old_zoom * 0.7 - 0.0001, "large room zooms out within the limit")
	main._update_follow_camera(0.03)
	check(main.dungeon_camera.zoom.x < old_zoom and main.dungeon_camera.zoom.x > larger, "room zoom changes smoothly")
	main._update_follow_camera(2.0)
	check(is_equal_approx(main.dungeon_camera.zoom.x, larger), "large room zoom settles")
	director.room_size = Vector2i(6, 4)
	check(main.get_follow_zoom() > old_zoom and main.get_follow_zoom() <= old_zoom * 1.3 + 0.0001, "small room zooms in within the limit")
	check(main.run_manager.abandon_run()["ok"], "switch to a large-room fixture")
	var config := CONFIG.duplicate()
	config["room_width"] = 19
	config["room_height"] = 12
	check(main.start_run(42, config)["ok"], "large-room floor starts")
	check_eq(director.room_size, Vector2i(19, 12), "Main supplies the actual room size")
	check(main.get_follow_zoom() < old_zoom, "actual large room uses lower zoom")
	await _cleanup()


func test_shaped_room_zoom_fits_actual_room_and_wall_margin() -> void:
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "shaped floor starts")
	var director := main.camera_director
	var room_index: int = main.room_controller.room_at(main.player.cell)
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	check_eq(director.room_size, rect.size, "camera receives the generated room dimensions")
	var viewport := Vector2(1280, 720)
	var zoom := director.follow_zoom(viewport)
	var height := (viewport.y - Director.HOTBAR_RESERVED_HEIGHT) / zoom
	check(height <= Director.SHAPED_TILES_HIGH * DungeonGrid.CELL_SIZE + 0.01, "view stays close to the player")
	director.room_size = Vector2i(15, 11)
	director.boss_view = true
	var boss_zoom := director.follow_zoom(viewport)
	director.boss_view = false
	director.room_size = Vector2i(13, 11)
	var large_zoom := director.follow_zoom(viewport)
	check(large_zoom > boss_zoom, "regular rooms zoom in compared to boss")
	# Regular enemies shoot from 4 tiles; half the view must cover that and their body.
	var half_view := (viewport.y - Director.HOTBAR_RESERVED_HEIGHT) / large_zoom * 0.5
	check(half_view >= 4.5 * DungeonGrid.CELL_SIZE, "ranged enemies stay in the picture")
	director.room_size = Vector2i(9, 7)
	check(director.follow_zoom(viewport) > large_zoom, "compact rooms are framed whole and closer")
	for index in main.room_types.size():
		main._focus_room(index)
		check_eq(director.boss_view, main.room_types[index] == Main.RoomTypesScript.Type.BOSS, "only the boss room uses the wide view")
	await _cleanup()


func test_camera_leans_into_the_room_and_eases_between_rooms() -> void:
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "shaped floor starts")
	var director := main.camera_director
	var room := Rect2(0, 0, 11 * 32, 11 * 32)
	var at_bottom := Vector2(176, 336)
	var bias := director.room_bias_target(at_bottom, room)
	check_eq(bias, Vector2(0.0, -160.0 * Director.ROOM_BIAS), "a player at the bottom wall sees more of the room above")
	check_eq(director.room_bias_target(at_bottom, Rect2()), Vector2.ZERO, "no lean in a passage")
	director.room_offset = Vector2.ZERO
	director.update_follow(TICK, at_bottom, 2.0, Vector2.ZERO, bias)
	check(director.room_offset.length() < bias.length() * 0.1, "changing rooms does not jerk the picture")
	for _i in 120:
		director.update_follow(TICK, at_bottom, 2.0, Vector2.ZERO, bias)
	check(director.room_offset.distance_to(bias) < 0.1, "the lean settles")
	await _cleanup()


func test_heavy_blow_pushes_in_holds_during_hitstop_and_returns() -> void:
	_start()
	_follow_now()
	var director := main.camera_director
	var center := main._camera_player_center()
	var base := main.get_follow_zoom()
	director.punch()
	director.update_follow(0.0, center, base, Vector2.ZERO)
	director.update_follow(0.0, center, base, Vector2.ZERO)
	check(is_equal_approx(director.camera.zoom.x, base * (1.0 + Director.PUNCH_ZOOM)), "push-in holds at its peak in hitstop")
	for _i in 30:
		director.update_follow(TICK, center, base, Vector2.ZERO)
	check(is_equal_approx(director.camera.zoom.x, base), "zoom returns to exactly its base")
	director.set_reduced_motion(true)
	director.punch()
	check_eq(director.punch_zoom_multiplier(), 1.0, "reduced motion has no push-in")
	await _cleanup()


func test_reduce_shake_persists_and_disables_look_and_slow_motion() -> void:
	_start()
	_follow_now()
	var director := main.camera_director
	check(not main.settings_ui.is_reduced_motion_enabled(), "reduced shake defaults to off")
	director.look_offset = Vector2(DungeonGrid.CELL_SIZE, 0)
	director.start_boss_defeat()
	main.settings_ui.set_auto_aim_enabled(true)
	var button: Button = main.settings_ui.get_node("SettingsPanel/MarginContainer/VBoxContainer/ReducedMotionToggle")
	button.button_pressed = true
	check(main.settings_ui.is_reduced_motion_enabled() and director.reduced_motion, "settings signal updates the camera")
	check_eq(button.text, "Giảm rung lắc: BẬT", "toggle label matches localized Vietnamese UI")
	check_eq(director.look_offset, Vector2.ZERO, "reduced motion clears look-ahead")
	check_eq(director.defeat_remaining, 0.0, "reduced motion cancels slow motion")
	director.update_follow(1.0, main._camera_player_center(), main.get_follow_zoom(), Vector2.RIGHT * DungeonGrid.CELL_SIZE)
	check_eq(director.look_offset, Vector2.ZERO, "reduced motion ignores look-ahead requests")
	director.start_boss_defeat()
	check_eq(director.defeat_remaining, 0.0, "reduced motion disables boss defeat slowdown")
	var normal := Shake.new(Shake.shake_rng(42))
	var reduced := Shake.new(Shake.shake_rng(42))
	reduced.reduced_motion = true
	normal.add_impact(Vector2.DOWN, Shake.EXPLOSION_TRAUMA)
	reduced.add_impact(Vector2.DOWN, Shake.EXPLOSION_TRAUMA)
	check(reduced.advance(TICK).is_equal_approx(normal.advance(TICK) * Shake.REDUCED_MOTION_SCALE), "reduced motion scales both jitter and kick")

	var fresh := SettingsScene.instantiate() as SettingsUI
	main.add_child(fresh)
	fresh.settings_path = main.settings_path
	fresh.setup(null)
	check(fresh.is_reduced_motion_enabled(), "reduced shake is restored from settings.cfg")
	check(fresh.is_auto_aim_enabled(), "saving reduced shake preserves auto-aim")
	var legacy := ConfigFile.new()
	legacy.set_value("gameplay", "auto_aim", true)
	legacy.save(main.settings_path)
	fresh.load_settings()
	check(not fresh.is_reduced_motion_enabled(), "older settings files default to normal motion")
	fresh.free()
	await _cleanup()


func test_camera_state_resets_on_floor_pause_and_new_run() -> void:
	_start(2)
	_enter_boss()
	main._finish_boss_intro()
	main.boss.take_damage(main.boss.get_current_hp(), main.player)
	check(main.camera_director.defeat_remaining > 0.0, "defeat effect is active")
	check(main.open_pause_menu(), "pause opens during defeat")
	check_eq(main.camera_director.defeat_remaining, 0.0, "pause cancels the slowdown")
	main.close_pause_menu()
	main.camera_director.start_boss_defeat()
	main.screen_shake.add_impact(Vector2.RIGHT, 1.0)
	main._update_screen_shake(TICK)
	check(main.descend_stairs()["ok"], "take the opened stairs")
	check_eq(main.current_floor, 2, "second floor is loaded")
	check_eq(main.camera_director.defeat_remaining, 0.0, "floor transition cancels slow motion")
	check(not main.camera_director.boss_intro_seen and not main.camera_director.intro_active, "boss intro resets for the next floor")
	check(not main.screen_shake.is_active() and main.dungeon_camera.offset == Vector2.ZERO, "shake resets on the next floor")
	main.player.cell = main.boss.cell + Vector2i.LEFT
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main._on_player_moved(main.player.cell)
	check(main.camera_director.intro_active, "the second floor has its own boss intro")
	check(main.start_run_with_seed(43)["ok"], "new run replaces the intro")
	check(not main.camera_director.intro_active and not main.camera_director.boss_intro_seen, "new run clears the intro and its floor marker")
	check(not main.camera_director._intro_label.visible, "new run hides the intro title")
	await _cleanup()


func test_recorded_boss_encounter_replays_with_different_cinematic_timing() -> void:
	_start()
	main.player.set_auto_target_enabled(true)
	_enter_boss()
	check(main.camera_director.intro_active, "real movement reaches the boss room")
	main._finish_boss_intro()
	# Stay in combat and fire normally until the run ends (victory or defeat).
	for _i in range(2400):
		if main.result_popup.visible:
			break
		main.set_tick_input(Vector2i.ZERO, true)
		main._process(TICK)
	check(main.result_popup.visible, "recorded fight reaches a result")
	var record: Dictionary = main.run_manager.last_run.duplicate(true)
	if record.is_empty():
		await _cleanup()
		return
	var result: Dictionary = main.result_popup.get_display_state()
	var hp := main.player.get_current_hp()
	check(main.replay_last_run()["ok"], "replay starts from the saved seed and input timeline")
	main.settings_ui.set_reduced_motion_enabled(true, false)
	var played_intro := false
	for _i in range(2400):
		if main.result_popup.visible:
			break
		if main.camera_director.intro_active:
			played_intro = true
			var frozen := main.tick_counter
			main._process(Director.BOSS_INTRO_DURATION)
			check_eq(main.tick_counter, frozen, "replay intro also consumes zero ticks")
		else:
			main._process(3.0 * TICK)
	check(played_intro, "replay enters the boss room again")
	check(main.result_popup.visible, "replay reaches a result")
	check_eq(main.run_manager.last_run.get("won"), record["won"], "replay outcome matches")
	check_eq(main.run_manager.last_run.get("reason"), record["reason"], "replay end reason matches")
	check_eq(main.run_manager.last_run.get("tick_count"), record["tick_count"], "replay ends at the same recorded tick")
	check_eq(main.run_manager.last_run.get("inputs_by_tick"), record["inputs_by_tick"], "replay uses the identical tick timeline")
	check_eq(main.player.get_current_hp(), hp, "resulting player HP matches")
	check_eq(main.result_popup.get_display_state(), result, "result popup stats match")
	await _cleanup()


## Walk to the boss room using real recorded fixed-tick movement.
func _enter_boss() -> void:
	var grid := main.dungeon_grid
	var boss_room: int = main.room_controller.room_at(main.boss.cell)
	var start := main.player.cell
	var queue: Array[Vector2i] = [start]
	var parent := {start: start}
	var goal := start
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		if main.room_controller.room_at(cell) == boss_room:
			goal = cell
			break
		for direction in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
			var next: Vector2i = cell + direction
			if grid.is_walkable(next) and not parent.has(next) and main._get_attack_target_at_cell(next) == null:
				parent[next] = cell
				queue.append(next)
	check(goal != start, "fixture has a path from the start into the boss room")
	var path: Array[Vector2i] = []
	while goal != start:
		path.push_front(goal)
		goal = parent[goal]
	for cell in path:
		for _i in range(20):
			if main.player.cell == cell or main.camera_director.intro_active:
				break
			main.set_tick_input(cell - main.player.cell)
			main.advance_fixed_tick()
		check_eq(main.player.cell, cell, "fixture walks to the next path cell")
	main.clear_tick_input()


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)
