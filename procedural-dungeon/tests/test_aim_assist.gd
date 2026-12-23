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
		"start_cell": Vector2i(2, 5),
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


func test_settings_ui_aim_assist_defaults_to_light_and_cycles_independently_of_auto_aim() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_aim_assist_settings_%d" % Time.get_ticks_usec()
	var cfg_path := temp_dir.path_join("settings.cfg")
	DirAccess.make_dir_recursive_absolute(temp_dir)

	# Stale config must not leak into headless Main startup defaults.
	var stale := ConfigFile.new()
	stale.set_value(SettingsUIScript.SECTION_GAMEPLAY, SettingsUIScript.KEY_AUTO_AIM, true)
	stale.set_value(SettingsUIScript.SECTION_GAMEPLAY, SettingsUIScript.KEY_AIM_ASSIST, "off")
	stale.save(cfg_path)

	var main: Main = await _spawn_main(temp_dir.path_join("runs"))

	check_eq(main.settings_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_LIGHT,
		"SettingsUI must default Aim Assist to Light")
	check_eq(main.player.get_aim_assist_mode(), PlayerScript.AIM_ASSIST_LIGHT,
		"Player must default Aim Assist to Light")
	check(not main.settings_ui.is_auto_aim_enabled(), "Auto-Aim must still default to OFF")
	check(not main.player.is_auto_target_enabled(), "Player Auto-Aim must still default to OFF")

	var assist_btn := main.settings_ui.get_node("SettingsPanel/MarginContainer/VBoxContainer/AimAssistButton") as Button
	check(assist_btn != null, "AimAssistButton must exist in SettingsUI")
	if assist_btn != null:
		check_eq(assist_btn.focus_mode, Control.FOCUS_NONE, "AimAssistButton must not steal gameplay focus")
		check_eq(assist_btn.text, "Hỗ trợ ngắm: Nhẹ", "AimAssistButton must show Light by default")

	main.settings_ui.settings_path = cfg_path
	var observed_modes: Array[String] = []
	main.settings_ui.aim_assist_changed.connect(func(mode: String) -> void: observed_modes.append(mode))

	# Cycle: Light -> Strong -> Off -> Light via button press without toggling Auto-Aim.
	assist_btn.pressed.emit()
	check_eq(main.settings_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_STRONG,
		"First press cycles Light -> Strong")
	check_eq(main.player.get_aim_assist_mode(), PlayerScript.AIM_ASSIST_STRONG,
		"Player Aim Assist updates to Strong")
	check_eq(assist_btn.text, "Hỗ trợ ngắm: Mạnh", "Label updates to Strong")
	check(not main.settings_ui.is_auto_aim_enabled(), "Aim Assist must stay independent of Auto-Aim")

	# Persistence check into a fresh SettingsUI + Player.
	var reloaded_ui := SettingsUIScene.instantiate() as SettingsUIScript
	reloaded_ui.settings_path = cfg_path
	tree.root.add_child(reloaded_ui)
	var fresh_player := PlayerScript.new()
	reloaded_ui.setup(fresh_player, true)
	check_eq(reloaded_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_STRONG,
		"Reloaded SettingsUI must restore persisted aim_assist = strong")
	check_eq(fresh_player.get_aim_assist_mode(), PlayerScript.AIM_ASSIST_STRONG,
		"Reloaded SettingsUI must apply Strong Aim Assist to Player")
	check(not reloaded_ui.is_auto_aim_enabled(), "Reloaded Auto-Aim remains OFF")

	assist_btn.pressed.emit()
	check_eq(main.settings_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_OFF,
		"Second press cycles Strong -> Off")
	check_eq(assist_btn.text, "Hỗ trợ ngắm: Tắt", "Label updates to Off")

	# Toggling Auto-Aim ON/OFF must not overwrite Aim Assist mode.
	main.settings_ui.set_auto_aim_enabled(true, true)
	check_eq(main.settings_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_OFF,
		"Toggling Auto-Aim ON must preserve Aim Assist mode")
	main.settings_ui.set_auto_aim_enabled(false, true)
	assist_btn.pressed.emit()
	check_eq(main.settings_ui.get_aim_assist_mode(), SettingsUIScript.AIM_ASSIST_LIGHT,
		"Third press cycles Off -> Light")
	check_eq(observed_modes, ["strong", "off", "light"], "aim_assist_changed signal must emit on each mode change")
	check_eq(main.settings_ui.get_display_state()["aim_assist"], "light",
		"get_display_state must include aim_assist")

	reloaded_ui.queue_free()
	fresh_player.free()
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_aim_assist_cones_and_off_raw_mouse_vector() -> void:
	var grid := _open_grid(14, 10)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var enemy := CombatDummyScript.new()
	enemy.setup(Vector2i(8, 5), grid, 40)
	var near_enemy := CombatDummyScript.new()
	near_enemy.setup(Vector2i(5, 5), grid, 40)
	var target_list := [enemy]
	var targets_by_cell := {
		Vector2i(8, 5): enemy,
		Vector2i(5, 5): near_enemy,
	}
	player.set_target_provider(func() -> Array: return target_list)
	player.setup_combat(combat, func(c: Vector2i) -> Node: return targets_by_cell.get(c, null))

	var to_enemy := (grid.cell_center(Vector2i(8, 5)) - player.position).normalized()

	# 1. Inside 10-degree cone (7 deg off-axis): Light pulls, Strong pulls more, Off fires raw.
	var raw_7 := to_enemy.rotated(deg_to_rad(7.0)).normalized()
	player.set_mouse_aim_world_position(player.position + raw_7 * 160.0)

	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_OFF)
	var off_vec := player.get_aim_vector()
	check(off_vec.is_equal_approx(raw_7), "Off mode must return exact raw mouse aim vector")
	var off_shot := player.fire_projectile()
	check(off_shot.get("ok", false), "Off mode shot should fire")
	var off_proj: Node2D = off_shot.get("projectile", null)
	if off_proj != null:
		check(off_proj.velocity_dir.is_equal_approx(raw_7), "Off mode projectile must follow exact raw vector")
		off_proj.free()

	player._attack_cooldown = 0.0
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_LIGHT)
	var light_vec := player.get_aim_vector()
	check(player.get_locked_target() == null, "Light Aim Assist must not engage Auto-Aim lock")
	check(not player.has_lock_on_reticle(), "Light Aim Assist must not show Auto-Aim reticle")
	check(player.get_node_or_null("MouseCrosshair") == null, "MouseCrosshair must not be rendered in Light Aim Assist")
	player._process(0.0)
	var weapon := player.get_node("VisualSprite/WeaponSprite") as Sprite2D
	check(weapon != null and weapon.visible, "Ranger bow weapon sprite must be visible in Light Aim Assist")
	if weapon != null:
		check(is_equal_approx(wrapf(weapon.rotation - light_vec.angle(), -PI, PI), 0.0),
			"Bow sprite must rotate to match Light Aim Assist vector")
		check_eq(weapon.flip_v, light_vec.x < 0.0, "Bow flip_v must match assisted aim side")
	check(absf(light_vec.angle_to(to_enemy)) < absf(raw_7.angle_to(to_enemy)) - 0.01,
		"Light Aim Assist must pull aim vector inside 10 deg cone toward visible enemy")
	var light_shot := player.fire_projectile()
	var light_proj: Node2D = light_shot.get("projectile", null)
	if light_proj != null:
		check(light_proj.velocity_dir.is_equal_approx(light_vec),
			"Projectile velocity_dir must match Light assisted aim vector")
		light_proj.free()

	player._attack_cooldown = 0.0
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
	var strong_vec := player.get_aim_vector()
	check(absf(strong_vec.angle_to(to_enemy)) < absf(light_vec.angle_to(to_enemy)),
		"Strong Aim Assist must pull closer to target than Light inside 10 deg cone")

	# 2. Between 10 and 15 degrees (12 deg off-axis): Light does NOT pull; Strong DOES pull.
	var raw_12 := to_enemy.rotated(deg_to_rad(12.0)).normalized()
	player.set_mouse_aim_world_position(player.position + raw_12 * 160.0)
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_LIGHT)
	check(player.get_aim_vector().is_equal_approx(raw_12),
		"Light Aim Assist (~10 deg cone) must NOT pull enemy at 12 deg")
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
	check(absf(player.get_aim_vector().angle_to(to_enemy)) < absf(raw_12.angle_to(to_enemy)) - 0.01,
		"Strong Aim Assist (~15 deg cone) must pull enemy at 12 deg")

	# 3. Outside 15 degrees (18 deg off-axis): neither Light nor Strong pulls.
	var raw_18 := to_enemy.rotated(deg_to_rad(18.0)).normalized()
	player.set_mouse_aim_world_position(player.position + raw_18 * 160.0)
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
	check(player.get_aim_vector().is_equal_approx(raw_18),
		"Strong Aim Assist (~15 deg cone) must NOT pull enemy at 18 deg")

	# 4. Nearest visible enemy inside cone wins when multiple targets are inside cone.
	target_list.append(near_enemy)
	var raw_up_right := Vector2.RIGHT.rotated(deg_to_rad(5.0)).normalized()
	player.set_mouse_aim_world_position(player.position + raw_up_right * 160.0)
	check_eq(player.find_aim_assist_target(raw_up_right), near_enemy,
		"Aim Assist must select the nearest visible enemy inside the cone")

	near_enemy.free()
	enemy.free()
	player.free()
	combat.free()


func test_aim_assist_blocked_by_wall_pillar_and_fog_of_war_unvisited_room() -> void:
	# Part A: Wall and solid pillar block Aim Assist even directly inside cone.
	var grid := _open_grid(12, 10, [Vector2i(5, 5)])
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var wall_enemy := CombatDummyScript.new()
	wall_enemy.setup(Vector2i(7, 5), grid, 30)
	player.set_target_provider(func() -> Array: return [wall_enemy])

	var raw_5 := Vector2.RIGHT.rotated(deg_to_rad(5.0)).normalized()
	player.set_mouse_aim_world_position(player.position + raw_5 * 160.0)
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
	check(player.find_aim_assist_target(raw_5) == null,
		"Aim Assist must ignore enemy behind a wall")
	check(player.get_aim_vector().is_equal_approx(raw_5),
		"Aim vector must remain raw when enemy is behind a wall")

	# Replace wall at (5, 5) with an open floor grid + solid pillar at (5, 5).
	var pillar_grid := _open_grid(12, 10)
	pillar_grid.set_cell_solid(Vector2i(5, 5), true)
	player.setup(pillar_grid)
	wall_enemy.setup(Vector2i(7, 5), pillar_grid, 30)
	player.set_mouse_aim_world_position(player.position + raw_5 * 160.0)
	player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
	check(player.find_aim_assist_target(raw_5) == null,
		"Aim Assist must ignore enemy behind a solid pillar")
	check(player.get_aim_vector().is_equal_approx(raw_5),
		"Aim vector must remain raw when enemy is behind a pillar")

	# Clear pillar, then hide target with Fog of War visibility checker.
	pillar_grid.set_cell_solid(Vector2i(5, 5), false)
	var fog_state := {"visible": false}
	player.set_target_visibility_checker(func(_t: Node) -> bool: return bool(fog_state["visible"]))
	player.update_aim()
	check(player.find_aim_assist_target(raw_5) == null,
		"Aim Assist must ignore enemy hidden by visibility checker")
	check(player.get_aim_vector().is_equal_approx(raw_5),
		"Aim vector must remain raw when target is fog-hidden")
	fog_state["visible"] = true
	player.update_aim()
	check_eq(player.find_aim_assist_target(raw_5), wall_enemy,
		"Aim Assist engages once visibility checker marks target visible")

	wall_enemy.free()
	player.free()

	# Part B: Full Main dungeon test verifying an enemy in an UNVISITED room with doorway LOS is NOT pulled.
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_aim_assist_fog_%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(temp_dir)

	var setup_info := {}
	for room_idx in main.room_controller.rooms.size():
		if main.room_controller.get_state(room_idx) != RoomControllerScript.State.UNVISITED:
			continue
		if main.room_types[room_idx] == RoomTypesScript.Type.TREASURE:
			continue
		var rect: Rect2i = main.room_controller.get_room_rect(room_idx)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var inside_cell := Vector2i(x, y)
				if not main.dungeon_grid.is_walkable(inside_cell):
					continue
				for dir in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
					var outside_cell: Vector2i = inside_cell + dir
					var deep_cell: Vector2i = inside_cell - dir * 2
					if not main.dungeon_grid.in_bounds(outside_cell) or not main.dungeon_grid.is_walkable(outside_cell):
						continue
					if main.room_controller.room_at(outside_cell) == room_idx:
						continue
					if rect.has_point(deep_cell) and main.dungeon_grid.is_walkable(deep_cell) \
							and main._get_attack_target_at_cell(deep_cell) == null \
							and main._get_attack_target_at_cell(inside_cell) == null \
							and main._get_attack_target_at_cell(outside_cell) == null:
						var spawned: Dictionary = main._spawn_enemy_for_archetype(
							deep_cell, 30, Enemy.Archetype.CRAWLER, room_idx
						)
						if spawned.get("ok", false) and spawned.get("enemy") != null:
							setup_info = {
								"room_index": room_idx,
								"outside_cell": outside_cell,
								"enemy": spawned["enemy"],
							}
							break
				if not setup_info.is_empty():
					break
			if not setup_info.is_empty():
				break
		if not setup_info.is_empty():
			break

	check(not setup_info.is_empty(), "Dungeon must provide an unvisited room with doorway LOS")
	if not setup_info.is_empty():
		var room_idx: int = setup_info["room_index"]
		var outside_cell: Vector2i = setup_info["outside_cell"]
		var enemy: Enemy = setup_info["enemy"]
		main.player.set_aim_assist_mode(PlayerScript.AIM_ASSIST_STRONG)
		main.player.cell = outside_cell
		main.player.position = main.dungeon_grid.cell_center(outside_cell)
		main._on_player_moved(outside_cell)

		var to_hidden := (main.dungeon_grid.cell_center(enemy.get_cell()) - main.player.position).normalized()
		var raw_unvisited := to_hidden.rotated(deg_to_rad(6.0)).normalized()
		main.player.set_mouse_aim_world_position(main.player.position + raw_unvisited * 160.0)
		check_eq(main.room_controller.get_state(room_idx), RoomControllerScript.State.UNVISITED,
			"Target room must remain UNVISITED")
		check(main.player.find_aim_assist_target(raw_unvisited) == null,
			"Aim Assist must NOT pull toward enemy inside an unvisited/fogged room")
		check(main.player.get_aim_vector().is_equal_approx(raw_unvisited),
			"Aim vector must remain exact raw mouse vector outside unvisited room")

	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)


func test_aim_assist_deterministic_fixed_tick_replay() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_aim_assist_replay_%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(temp_dir)

	var p_cell: Vector2i = main.player.cell
	var enemy_cell := Vector2i(-1, -1)
	for offset in [Vector2i(3, 1), Vector2i(-3, 1), Vector2i(3, -1), Vector2i(-3, -1), Vector2i(2, 0), Vector2i(-2, 0)]:
		var candidate: Vector2i = p_cell + offset
		if main.dungeon_grid.in_bounds(candidate) and main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null \
				and main.player._has_line_of_sight(p_cell, candidate, true):
			enemy_cell = candidate
			break

	check(enemy_cell != Vector2i(-1, -1), "Start room must provide a clear-LOS cell for replay test")
	if enemy_cell != Vector2i(-1, -1):
		var spawn_res: Dictionary = main.spawn_enemy(enemy_cell, 50)
		check(spawn_res.get("ok", false), "Test enemy must spawn")
		var enemy: Enemy = spawn_res.get("enemy")
		if enemy != null:
			enemy._move_cooldown = 10.0
			enemy._attack_cooldown = 10.0
			main.player._invulnerability_timer = 10.0

			# Aim 7 degrees off-axis with default Light Aim Assist active.
			var to_enemy := (main.dungeon_grid.cell_center(enemy_cell) - main.player.position).normalized()
			var raw_7 := to_enemy.rotated(deg_to_rad(7.0)).normalized()
			main.player.set_mouse_aim_world_position(main.player.position + raw_7 * 160.0)
			var expected_assisted := main.player.resolve_aim_assist_vector(raw_7)
			check(absf(expected_assisted.angle_to(to_enemy)) < absf(raw_7.angle_to(to_enemy)) - 0.01,
				"Precondition: Light Aim Assist bends 7-deg mouse vector toward enemy")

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
			check(not live_shot_vectors.is_empty(), "Live play must fire assisted shots")
			check(live_shot_vectors[0].is_equal_approx(expected_assisted),
				"Live shot must fire along the assisted aim vector")
			check(live_enemy_hp < 50, "Assisted live shot must hit enemy (hp=%d)" % live_enemy_hp)

			var end_res: Dictionary = main.run_manager.end_run(false, "aim assist replay test")
			check(end_res.get("ok", false), "Run record should save cleanly")
			var parsed_record: Dictionary = RunManagerScript.RunRecordRepository.new(temp_dir).load_run(
				main.run_manager.last_run["run_id"]
			)
			check(main.run_manager.validate_replay_record(parsed_record).get("ok", false),
				"Replay record with aim_vec and aim_assist must validate")
			var inputs: Array = parsed_record["inputs_by_tick"]
			check_eq(str(inputs[0].get("aim_assist", "")), "light",
				"Tick 0 must record aim_assist = light")

			# Replay while changing SettingsUI to Off and sabotaging live mouse aim.
			main.settings_ui.set_aim_assist_mode(SettingsUIScript.AIM_ASSIST_OFF, false)
			var replay_res: Dictionary = main.replay_last_run()
			check(replay_res.get("ok", false), "Replay should start cleanly")
			var replay_spawn: Dictionary = main.spawn_enemy(enemy_cell, 50)
			var replay_enemy: Enemy = replay_spawn.get("enemy")
			check(replay_enemy != null, "Replay enemy must spawn")
			if replay_enemy != null:
				replay_enemy._move_cooldown = 10.0
				replay_enemy._attack_cooldown = 10.0
				main.player._invulnerability_timer = 10.0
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
					"Replay must fire exact same number of shots as live play")
				for i in mini(replay_shot_vectors.size(), live_shot_vectors.size()):
					check(replay_shot_vectors[i].is_equal_approx(live_shot_vectors[i]),
						"Replay shot %d vector must match live assisted vector" % i)
				check_eq(replay_enemy.get_current_hp(), live_enemy_hp,
					"Replay enemy HP must match live enemy HP")
				check_eq(main.player.position, live_player_pos,
					"Replay player position must match live player position")

	Input.action_release("attack")
	main.queue_free()
	await tree.process_frame
	_remove_dir(temp_dir)
