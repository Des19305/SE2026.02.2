extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const PlayerScript := preload("res://scenes/player/player.gd")
const SettingsUIScene := preload("res://scenes/ui/settings_ui.tscn")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")


func _open_grid(w: int = 12, h: int = 10, walls: Array = []) -> DungeonGrid:
	var tiles: Array = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			row.append(0 if (x == 0 or y == 0 or x == w - 1 or y == h - 1) else 1)
		tiles.append(row)
	for wcell in walls:
		tiles[wcell.y][wcell.x] = 0
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": w,
		"height": h,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(2, 2),
		"boss_cell": Vector2i(w - 2, h - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _spawn_main(records_dir: String) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	await tree.process_frame
	return main


func test_default_auto_aim_off_and_settings_toggle_persistence_and_focus() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_settings_aim_%d" % Time.get_ticks_usec()
	var cfg_path := temp_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(temp_dir)

	# Pre-populate a stale cfg file with auto_aim = true to verify headless Main ignores local user cfg by default.
	var stale := ConfigFile.new()
	stale.set_value(SettingsUIScript.SECTION_GAMEPLAY, SettingsUIScript.KEY_AUTO_AIM, true)
	stale.save(cfg_path)

	var main: Main = await _spawn_main(temp_dir.path_join("runs"))

	check(not main.player.is_auto_target_enabled(), "Player must default to Auto-Aim OFF (false)")
	check(not main.settings_ui.is_auto_aim_enabled(), "SettingsUI must start with Auto-Aim OFF in headless tests")
	check(not main.settings_ui.is_panel_open(), "SettingsPanel must start closed")

	var settings_btn := main.settings_ui.get_node("SettingsButton") as Button
	var toggle_btn := main.settings_ui.get_node("SettingsPanel/MarginContainer/VBoxContainer/AutoAimToggle") as Button
	check_eq(settings_btn.focus_mode, Control.FOCUS_NONE, "SettingsButton must not steal gameplay focus")
	check_eq(toggle_btn.focus_mode, Control.FOCUS_NONE, "AutoAimToggle must not steal gameplay focus")
	check_eq(toggle_btn.text, "Tự ngắm: TẮT", "AutoAimToggle label should show OFF by default")

	# Point SettingsUI to temp cfg_path to test real persistence.
	main.settings_ui.settings_path = cfg_path

	# Esc opens PauseMenu first; SettingsPanel opens from its button and Esc closes it.
	var esc_event := InputEventKey.new()
	esc_event.keycode = KEY_ESCAPE
	esc_event.pressed = true
	main._unhandled_input(esc_event)
	check(main.pause_menu.is_pause_open(), "Pressing Esc should open PauseMenu")
	check(main.get_tree().paused, "PauseMenu should pause gameplay")
	check(not main.settings_ui.is_panel_open(), "Esc pause should not open SettingsPanel")
	check(main.get_viewport().gui_get_focus_owner() == null, "Opening Settings must not steal keyboard focus")

	main._unhandled_input(esc_event)
	check(not main.pause_menu.is_pause_open(), "Pressing Esc again should close PauseMenu")
	main.settings_ui.open_panel()
	check(main.settings_ui.is_panel_open(), "SettingsPanel should open from its UI control")

	# Toggle Auto-Aim ON -> updates Player immediately & persists to cfg_path.
	toggle_btn.button_pressed = true
	check(main.settings_ui.is_auto_aim_enabled(), "Toggling AutoAimToggle ON updates SettingsUI")
	check(main.player.is_auto_target_enabled(), "Toggling Auto-Aim ON updates Player immediately")
	check_eq(toggle_btn.text, "Tự ngắm: BẬT", "AutoAimToggle label should update to ON")

	# Verify persistence into a fresh SettingsUI instance.
	var reloaded_ui := SettingsUIScene.instantiate() as SettingsUIScript
	reloaded_ui.settings_path = cfg_path
	tree.root.add_child(reloaded_ui)
	var fresh_player := PlayerScript.new()
	reloaded_ui.setup(fresh_player, true)
	check(reloaded_ui.is_auto_aim_enabled(), "SettingsUI must reload persisted Auto-Aim ON from settings.cfg")
	check(fresh_player.is_auto_target_enabled(), "Reloaded SettingsUI must apply Auto-Aim ON to Player")

	# Toggle back OFF via toggle_auto_aim and close via Esc.
	main.settings_ui.toggle_auto_aim()
	check(not main.player.is_auto_target_enabled(), "Toggling Auto-Aim OFF updates Player immediately")
	main._unhandled_input(esc_event)
	check(not main.settings_ui.is_panel_open(), "Pressing Esc again should close SettingsPanel")
	check(main.pause_menu.is_pause_open(), "Esc in Settings returns to PauseMenu")
	check(main.get_tree().paused, "Gameplay stays paused after Settings -> PauseMenu")
	main.handle_escape()
	check(not main.pause_menu.is_pause_open(), "Esc in PauseMenu resumes gameplay")
	check(not main.get_tree().paused, "Gameplay resumes after second Esc")
	main.open_pause_menu()
	main._on_pause_settings_requested()
	check(main.settings_ui.is_panel_open() and main.get_tree().paused, "Pause Settings button opens Settings, stays paused")
	main.settings_ui.close_panel()
	check(main.pause_menu.is_pause_open() and main.pause_menu.visible and main.get_tree().paused, "Settings Back returns to PauseMenu")
	main.close_pause_menu()

	reloaded_ui.queue_free()
	fresh_player.free()
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_off_axis_mouse_free_aim_hits_exact_non_8dir_and_corner_enemies() -> void:
	var grid := _open_grid(12, 10)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(2, 2)
	player.position = grid.cell_center(player.cell)

	# Closer unrelated enemy directly DOWN at (2, 3); off-axis enemy at (6, 3) (delta 4, 1); corner enemy at (1, 1).
	var closer_enemy := CombatDummyScript.new()
	closer_enemy.setup(Vector2i(2, 3), grid, 30)
	var off_axis_enemy := CombatDummyScript.new()
	off_axis_enemy.setup(Vector2i(6, 3), grid, 30)
	var corner_enemy := CombatDummyScript.new()
	corner_enemy.setup(Vector2i(1, 1), grid, 30)

	var targets_by_cell := {
		Vector2i(2, 3): closer_enemy,
		Vector2i(6, 3): off_axis_enemy,
		Vector2i(1, 1): corner_enemy,
	}
	player.set_target_provider(func() -> Array: return [closer_enemy, off_axis_enemy, corner_enemy])
	player.setup_combat(combat, func(c: Vector2i) -> Node: return targets_by_cell.get(c, null))

	# Auto-Aim is OFF by default; explicitly set Aim Assist OFF to test raw mouse vectors.
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_OFF)
	var mouse_world: Vector2 = grid.cell_center(Vector2i(6, 3)) + Vector2(2.0, -1.5)
	player.set_mouse_aim_world_position(mouse_world)
	var expected_vec: Vector2 = (mouse_world - player.position).normalized()

	check(not player.is_auto_target_enabled(), "Auto-Aim must default to false")
	check(player.get_locked_target() == null, "Free mouse aim must NOT auto-lock onto closer enemy")
	check(not player.has_lock_on_reticle(), "Lock-on reticle must stay hidden when Auto-Aim is OFF")
	check(player.get_node_or_null("MouseCrosshair") == null, "MouseCrosshair must not be rendered")
	var weapon := player.get_node("VisualSprite/WeaponSprite") as Sprite2D
	check(weapon != null and weapon.visible, "Ranger bow weapon sprite must be visible")
	if weapon != null:
		check(is_equal_approx(wrapf(weapon.rotation - expected_vec.angle(), -PI, PI), 0.0),
			"Bow sprite must rotate smoothly to match continuous mouse aim angle")
		check_eq(weapon.flip_v, expected_vec.x < 0.0, "Bow vertical flip must match horizontal aim side")
	check(player.get_aim_vector().is_equal_approx(expected_vec), "get_aim_vector() must return exact non-8-dir mouse vector")

	var fire_res: Dictionary = player.fire_projectile()
	check(fire_res.get("ok", false), "Off-axis mouse shot should fire")
	var proj: Node2D = fire_res.get("projectile", null)
	check(proj != null, "Projectile should be created")
	if proj != null:
		check(proj.velocity_dir.is_equal_approx(expected_vec), "Projectile velocity_dir must match exact mouse aim vector")
		for _i in range(45):
			if not is_instance_valid(proj) or not proj.is_active():
				break
			proj.step_tick(1.0 / 60.0)
		check_eq(off_axis_enemy.get_current_hp(), 20, "Off-axis mouse shot must hit enemy at (6, 3)")
		check_eq(closer_enemy.get_current_hp(), 30, "Off-axis mouse shot must NOT lock onto closer enemy at (2, 3)")
		if is_instance_valid(proj):
			proj.free()

	# Also verify diagonal/corner mouse shot hits (1, 1) cleanly.
	player._attack_cooldown = 0.0
	player.set_mouse_aim_world_position(grid.cell_center(Vector2i(1, 1)))
	var corner_res: Dictionary = player.fire_projectile()
	check(corner_res.get("ok", false), "Corner mouse shot should fire")
	var corner_proj: Node2D = corner_res.get("projectile", null)
	if corner_proj != null:
		for _i in range(25):
			if not is_instance_valid(corner_proj) or not corner_proj.is_active():
				break
			corner_proj.step_tick(1.0 / 60.0)
		check_eq(corner_enemy.get_current_hp(), 20, "Corner mouse shot must hit enemy at (1, 1)")
		if is_instance_valid(corner_proj):
			corner_proj.free()

	# Toggle Auto-Aim ON: now player auto-locks onto closer_enemy at (2, 3) and weapon tracks locked target.
	player.set_auto_target_enabled(true)
	check_eq(player.get_locked_target(), closer_enemy, "Turning Auto-Aim ON must lock onto nearest visible enemy")
	check(player.has_lock_on_reticle(), "Turning Auto-Aim ON must show lock-on reticle")
	check(player.get_node_or_null("MouseCrosshair") == null, "MouseCrosshair must not be rendered in Auto-Aim mode")
	if weapon != null:
		check(is_equal_approx(wrapf(weapon.rotation - Vector2.DOWN.angle(), -PI, PI), 0.0),
			"Bow sprite must rotate toward auto-aim locked target")

	closer_enemy.free()
	off_axis_enemy.free()
	corner_enemy.free()
	player.free()
	combat.free()


func test_mouse_crosshair_independent_of_fog_of_war_without_revealing_enemies() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_crosshair_fog_%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(temp_dir)

	# Find an UNVISITED room with a living enemy hidden in Fog of War.
	var found := {}
	for room_idx in main.room_controller.rooms.size():
		if main.room_controller.get_state(room_idx) != RoomControllerScript.State.UNVISITED:
			continue
		if main.room_types[room_idx] == RoomTypesScript.Type.TREASURE:
			continue
		var enemies: Array = main._enemies_by_room.get(room_idx, [])
		if not enemies.is_empty():
			found = {"room_idx": room_idx, "enemy": enemies[0]}
			break

	check(not found.is_empty(), "Seed 42 must provide an unvisited room with a fog-hidden enemy")
	if not found.is_empty():
		var room_idx: int = found["room_idx"]
		var enemy: Enemy = found["enemy"]
		var enemy_world: Vector2 = main.dungeon_grid.cell_center(enemy.get_cell())

		# Hover mouse directly onto the fog-hidden enemy while standing in the start room.
		main.player.set_mouse_aim_world_position(enemy_world)
		await tree.process_frame

		var weapon := main.player.get_node("VisualSprite/WeaponSprite") as Sprite2D
		var expected_angle := (enemy_world - main.player.position).angle()
		check(main.player.get_node_or_null("MouseCrosshair") == null, "MouseCrosshair must not be rendered")
		check(weapon != null and weapon.visible, "Ranger bow weapon sprite must be visible")
		if weapon != null:
			check(is_equal_approx(wrapf(weapon.rotation - expected_angle, -PI, PI), 0.0),
				"Bow weapon must rotate toward hovered point even inside Fog of War")

		# Fog of War and hidden enemy must remain completely hidden & unrevealed!
		check_eq(main.room_controller.get_state(room_idx), RoomControllerScript.State.UNVISITED,
			"Hovering mouse aim over unvisited room must NOT reveal the room")
		check(not main.dungeon_renderer.is_cell_visible_in_fog(enemy.get_cell()),
			"Enemy cell must remain hidden by Fog of War")
		check(not enemy.is_visible_in_tree(),
			"Hidden enemy inside Fog of War must remain invisible while mouse hovers over it")
		check(main.player.get_locked_target() == null,
			"Hovering mouse aim over fogged enemy must NOT auto-lock")

	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_per_tick_free_mouse_aim_recorded_and_replayed_deterministically() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_free_aim_replay_%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(temp_dir)

	# Place an enemy at an off-axis offset from start cell inside the safe start room.
	var p_cell: Vector2i = main.player.cell
	var off_axis_cell := Vector2i(-1, -1)
	for offset in [Vector2i(3, 2), Vector2i(-3, 2), Vector2i(3, -2), Vector2i(-3, -2), Vector2i(2, 1), Vector2i(-2, -1)]:
		var candidate: Vector2i = p_cell + offset
		if main.dungeon_grid.in_bounds(candidate) and main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null:
			off_axis_cell = candidate
			break

	check(off_axis_cell != Vector2i(-1, -1), "Start room must have an off-axis walkable cell")
	if off_axis_cell != Vector2i(-1, -1):
		var spawn_res: Dictionary = main.spawn_enemy(off_axis_cell, 50)
		check(spawn_res.get("ok", false), "Off-axis test enemy must spawn")
		var enemy: Enemy = spawn_res.get("enemy")
		if enemy != null:
			enemy._move_cooldown = 10.0
			enemy._attack_cooldown = 10.0
			main.player._invulnerability_timer = 10.0

			# Aim with mouse at an arbitrary sub-cell off-axis point toward the enemy and fire across 50 ticks.
			var target_world: Vector2 = main.dungeon_grid.cell_center(off_axis_cell) + Vector2(2.5, -1.5)
			main.player.set_mouse_aim_world_position(target_world)
			main.player.set_facing_direction(Vector2i.LEFT)

			var live_shot_vectors: Array[Vector2] = []
			var live_conn := func(proj: Node, _dir: Vector2i) -> void:
				live_shot_vectors.append(proj.velocity_dir)
			main.player.projectile_fired.connect(live_conn)

			Input.action_press("attack")
			main.advance_fixed_ticks(50)
			Input.action_release("attack")
			main.player.projectile_fired.disconnect(live_conn)

			var live_enemy_hp: int = enemy.get_current_hp()
			var live_player_pos: Vector2 = main.player.position
			check(live_enemy_hp < 50, "Live off-axis mouse aim shots must hit off-axis enemy (hp=%d)" % live_enemy_hp)
			check(not live_shot_vectors.is_empty(), "Live play must fire projectiles")

			var end_res: Dictionary = main.run_manager.end_run(false, "free aim replay test")
			check(end_res.get("ok", false), "Run record should save cleanly")

			# Verify JSON round-trip & per-tick quantized aim_vec + auto_aim fields.
			var saved_path: String = temp_dir.path_join(main.run_manager.last_run["run_id"] + ".json")
			# Read through the repository so JSON numbers get their integer types back.
			check(FileAccess.file_exists(saved_path), "Run record file exists")
			var parsed_record: Dictionary = RunManagerScript.RunRecordRepository.new(temp_dir).load_run(main.run_manager.last_run["run_id"])
			check(main.run_manager.validate_replay_record(parsed_record).get("ok", false),
				"JSON-parsed replay record with aim_vec and auto_aim must validate")
			var inputs: Array = parsed_record["inputs_by_tick"]
			check_eq(inputs.size(), 50, "All 50 ticks should be recorded")
			check(inputs[0].has("aim_vec") and inputs[0]["aim_vec"] is Array and inputs[0]["aim_vec"].size() == 2,
				"Tick 0 must record quantized [x, y] aim_vec")
			check_eq(bool(inputs[0].get("auto_aim", false)), false,
				"Tick 0 must record auto_aim = false")

			# Start replay, move live mouse override away to opposite direction, and step at irregular frame rates.
			var replay_res: Dictionary = main.replay_last_run()
			check(replay_res.get("ok", false), "Replay should start cleanly")
			var replay_spawn: Dictionary = main.spawn_enemy(off_axis_cell, 50)
			var replay_enemy: Enemy = replay_spawn.get("enemy")
			check(replay_enemy != null, "Replay off-axis enemy must spawn")
			if replay_enemy != null:
				replay_enemy._move_cooldown = 10.0
				replay_enemy._attack_cooldown = 10.0
				main.player._invulnerability_timer = 10.0
				# Sabotage live mouse aim in opposite direction to ensure replay uses recorded aim_vec!
				main.player.set_mouse_aim_world_position(main.player.position + Vector2(-500.0, 500.0))

				var replay_shot_vectors: Array[Vector2] = []
				var replay_conn := func(proj: Node, _dir: Vector2i) -> void:
					replay_shot_vectors.append(proj.velocity_dir)
				main.player.projectile_fired.connect(replay_conn)

				var units := [1, 3, 2, 4, 2, 1, 3]
				var idx := 0
				while main.tick_counter < 50:
					var step_ticks := mini(units[idx % units.size()], 50 - main.tick_counter)
					main._process(Main.FIXED_TICK_SECONDS * step_ticks)
					idx += 1

				main.player.projectile_fired.disconnect(replay_conn)
				check_eq(replay_shot_vectors.size(), live_shot_vectors.size(),
					"Replay must fire the exact same number of shots as live play")
				for i in mini(replay_shot_vectors.size(), live_shot_vectors.size()):
					check(replay_shot_vectors[i].is_equal_approx(live_shot_vectors[i]),
						"Replay shot %d vector %s must match live %s" % [i, str(replay_shot_vectors[i]), str(live_shot_vectors[i])])
				check_eq(replay_enemy.get_current_hp(), live_enemy_hp,
					"Replay enemy HP must match live enemy HP 100%")
				check_eq(main.player.position, live_player_pos,
					"Replay player position must match live player position")

	Input.action_release("attack")
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_legacy_8dir_aim_dir_and_no_aim_replay_compatibility() -> void:
	var rm := RunManagerScript.new()
	var legacy_no_aim := {
		"status": "completed",
		"config": Main.DEFAULT_RUN_CONFIG.duplicate(true),
		"seed": 42,
		"gameplay_version": RunManagerScript.GAMEPLAY_VERSION,
		"generation_version": rm._generation_version(Main.DEFAULT_RUN_CONFIG),
		"tick_rate": 60,
		"tick_count": 1,
		"inputs_by_tick": [{"move": {"x": 1, "y": 0}, "attack": true}],
	}
	check(rm.validate_replay_record(legacy_no_aim).get("ok", false),
		"Legacy record without aim_vec/auto_aim must still validate")

	var legacy_aim_dir := {
		"status": "completed",
		"config": Main.DEFAULT_RUN_CONFIG.duplicate(true),
		"seed": 42,
		"gameplay_version": RunManagerScript.GAMEPLAY_VERSION,
		"generation_version": rm._generation_version(Main.DEFAULT_RUN_CONFIG),
		"tick_rate": 60,
		"tick_count": 1,
		"inputs_by_tick": [{"move": {"x": 0, "y": 0}, "attack": true, "aim_dir": {"x": 1, "y": -1}}],
	}
	check(rm.validate_replay_record(legacy_aim_dir).get("ok", false),
		"Legacy record with 8-dir aim_dir must validate")
	rm.free()

	# Verify Player.step_tick also accepts explicit 8-directional Vector2i aim_input.
	var grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var fired: Array = []
	player.projectile_fired.connect(func(p: Node, _d: Vector2i) -> void: fired.append(p))
	player.step_tick(1.0 / 60.0, Vector2i.ZERO, true, false, Vector2i.ZERO, Vector2i(1, -1))
	check_eq(fired.size(), 1, "step_tick with explicit Vector2i aim_dir should fire")
	if fired.size() == 1:
		check(fired[0].velocity_dir.is_equal_approx(Vector2(1, -1).normalized()),
			"step_tick with explicit Vector2i aim_dir should fire along normalized diagonal")
		fired[0].free()
	player.free()
