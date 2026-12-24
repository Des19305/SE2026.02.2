extends "res://tests/test_case.gd"
## Smooth Dash Visuals (Issue #150): poses, ease-out over 9 ticks, ghosts, dust,
## Reduce Shake integration, and unchanged gameplay/replay determinism.

const MainScene := preload("res://main.tscn")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const DashVisualsScript := preload("res://scripts/visuals/dash_visuals.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const TICK := 1.0 / 60.0

var main: Main = null
var _records_dir: String = ""


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.free()
		main = null
	if not _records_dir.is_empty():
		var dir := DirAccess.open(_records_dir)
		if dir != null:
			for file_name in dir.get_files():
				dir.remove(file_name)
			DirAccess.remove_absolute(_records_dir)
		_records_dir = ""


func _open_grid(width: int = 12, height: int = 12) -> DungeonGrid:
	var tiles: Array = []
	for y in height:
		var row: Array = []
		for x in width:
			var is_border := x == 0 or y == 0 or x == width - 1 or y == height - 1
			row.append(0 if is_border else 1)
		tiles.append(row)
	var res: Dictionary = GridScript.from_dungeon({
		"ok": true,
		"error": "",
		"seed": 1,
		"width": width,
		"height": height,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(2, 5),
		"boss_cell": Vector2i(width - 2, 5),
	})
	return res["grid"] as DungeonGrid


func _start_main(character: String = PlayerCharacters.RANGER) -> void:
	_records_dir = "user://test_smooth_dash/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = _records_dir
	main.settings_path = ""
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	var config := PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, character)
	check(main.start_run(42, config)["ok"], "start run for %s" % character)


func test_dash_poses_replace_hit_blink_for_archer_and_warrior_and_all_skins() -> void:
	for character in [PlayerCharacters.RANGER, PlayerCharacters.WARRIOR]:
		var grid := _open_grid()
		var player: Player = PlayerScript.new()
		player.set_character(character)
		player.setup(grid)
		var visual_sprite := player.get_node("VisualSprite") as Sprite2D
		var dash_visuals: DashVisuals = player.get_dash_visuals()

		var res := player.step_tick(TICK, Vector2i.RIGHT, false, true)
		check(bool(res.get("dashed", false)), "%s dash starts" % character)
		check_eq(player.get_animation_state(), "dash", "%s uses dash animation state, not hit" % character)
		check(is_equal_approx(player.modulate.a, 1.0), "%s dash does not apply 25%% hit blink" % character)
		check_eq(dash_visuals.get_pose_name(), "windup", "%s starts in windup pose" % character)

		var seen_poses: Array[String] = []
		var hit_regions: Array = Atlas.PLAYER_SKIN_FRAMES[player.get_equipment_visual()["skin_id"]]["hit"]
		for _i in 10:
			if dash_visuals.is_dash_active():
				var pose_name := dash_visuals.get_pose_name()
				if not seen_poses.has(pose_name):
					seen_poses.append(pose_name)
				check(not hit_regions.has(visual_sprite.region_rect),
					"%s must never draw hit frame during dash (%s)" % [character, pose_name])
				check(is_equal_approx(player.modulate.a, 1.0),
					"%s alpha stays 1.0 during dash (%s)" % [character, pose_name])
			player._process(0.015)

		check(seen_poses.size() >= 4 and seen_poses.size() <= 6,
			"%s visits 4-6 dash poses, got %s" % [character, str(seen_poses)])
		check(seen_poses.has("windup") and seen_poses.has("streak") and seen_poses.has("landing"),
			"%s includes windup, streak, and landing poses" % character)

		# Advance past recovery blend so VisualSprite returns cleanly to neutral.
		player._process(0.1)
		check(not dash_visuals.is_dash_active(), "%s dash visual ends after duration" % character)
		check_eq(player.get_animation_state(), "idle", "%s restores idle state on landing" % character)
		check(visual_sprite.scale.is_equal_approx(Vector2.ONE), "%s VisualSprite scale restores to ONE" % character)
		check(is_equal_approx(visual_sprite.rotation, 0.0), "%s VisualSprite rotation restores to 0" % character)
		check(visual_sprite.self_modulate.is_equal_approx(Color.WHITE), "%s tint restores to WHITE" % character)
		player.free()

	# Verify compatibility with every PR #120 skin tier (elf_m, dwarf_m, knight_m).
	for skin in ["elf_m", "dwarf_m", "knight_m"]:
		var grid := _open_grid()
		var player: Player = PlayerScript.new()
		player.setup(grid)
		player.set_equipment_visual(skin, "bow" if skin == "elf_m" else "sword")
		var visual_sprite := player.get_node("VisualSprite") as Sprite2D
		player.step_tick(TICK, Vector2i.RIGHT, false, true)
		player._process(0.07)
		var skin_run: Array = Atlas.PLAYER_SKIN_FRAMES[skin]["run"]
		check(skin_run.has(visual_sprite.region_rect),
			"dash pose uses skin %s run/idle frames, got %s" % [skin, str(visual_sprite.region_rect)])
		player.free()


func test_damage_hit_blink_remains_intact_independently_of_dash() -> void:
	var grid := _open_grid()
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var dmg := player.take_damage(10)
	check(bool(dmg.get("ok", false)), "player takes damage")
	check(player.modulate.a < 0.5, "damage immediately triggers 25%% invulnerability blink")
	player._process(0.125)
	check_eq(player.get_animation_state(), "hit", "damage still uses hit sprite")
	check(player.modulate.a < 0.5, "damage blink continues pulsing at 25%% alpha during i-frames")

	player._process(0.6)
	check(is_equal_approx(player.modulate.a, 1.0), "damage blink resets to 1.0 after i-frames")
	check_eq(player.get_animation_state(), "idle", "state returns to idle after damage i-frames")
	player.free()


func test_ease_out_motion_runs_over_9_ticks_and_stops_cleanly_at_obstacle() -> void:
	var grid := _open_grid()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var start_world := grid.cell_center(player.cell)
	var expected_end := grid.cell_center(player.cell + Vector2i(2, 0))

	player.step_tick(TICK, Vector2i.RIGHT, false, true)
	check(is_equal_approx(player._visual_move_duration, 9.0 / 60.0),
		"dash visual move duration should match 9 ticks (0.15s), got %f" % player._visual_move_duration)
	check(player._visual_move_ease_out, "dash visual move uses ease-out curve")

	# Halfway through (0.075s), ease-out must have travelled more than linear 50% without jittering in Y.
	player._process(0.075)
	var mid_center := player.get_visual_center()
	var mid_progress := (player._visual_world_position.x - start_world.x) / (expected_end.x - start_world.x)
	check(mid_progress > 0.8 and mid_progress < 1.0,
		"cubic ease-out at t=0.5 should be ~0.875, got %f" % mid_progress)

	# At 0.12s (old duration), motion is near completion but cleanly monotonic; at 0.15s it lands.
	player._process(0.045)
	check(player._visual_world_position.x <= expected_end.x + 0.001, "ease-out never overshoots target")
	player._process(0.03)
	check(player._visual_world_position.is_equal_approx(expected_end), "dash lands cleanly at target cell")
	check(is_equal_approx(player.get_visual_center().y, mid_center.y),
		"horizontal dash visual center has zero vertical jitter")

	# Partial obstacle: wall 2 tiles away stops a 2-tile Archer (or 3-tile Warrior) cleanly at 1 tile.
	var wall_grid := _open_grid()
	wall_grid.set_cell_solid(Vector2i(4, 5), true)
	var blocked_player: Player = PlayerScript.new()
	blocked_player.set_character(PlayerCharacters.WARRIOR)
	blocked_player.setup(wall_grid)
	var blocked_start := wall_grid.cell_center(blocked_player.cell)
	var blocked_end := wall_grid.cell_center(Vector2i(3, 5))

	blocked_player.step_tick(TICK, Vector2i.RIGHT, false, true)
	check_eq(blocked_player.cell, Vector2i(3, 5), "partial obstacle stops dash at 1 tile")
	blocked_player._process(0.075)
	check(blocked_player._visual_world_position.x > blocked_start.x and blocked_player._visual_world_position.x <= blocked_end.x,
		"partial dash visual interpolates cleanly between start and 1-tile stop")
	blocked_player._process(0.075)
	check(blocked_player._visual_world_position.is_equal_approx(blocked_end),
		"partial dash stops at 1-tile obstacle without wall penetration")

	blocked_player.free()
	player.free()


func test_afterimage_ghosts_dust_and_reduce_shake_setting() -> void:
	_start_main(PlayerCharacters.RANGER)
	var player := main.player
	var dash_visuals := player.get_dash_visuals()

	# Place player in open space by clearing neighbors.
	var origin := player.cell
	for dx in range(1, 5):
		main.dungeon_grid.set_cell_solid(origin + Vector2i(dx, 0), false)
		main._obstacle_at.erase(origin + Vector2i(dx, 0))

	player.step_tick(TICK, Vector2i.RIGHT, false, true)
	for _i in 10:
		player._process(0.015)

	var normal_ghosts := dash_visuals.get_total_ghosts_spawned_this_dash()
	check(normal_ghosts >= 3 and normal_ghosts <= 4,
		"normal dash spawns 3-4 afterimage ghosts, got %d" % normal_ghosts)
	check(dash_visuals.get_start_dust_count() > 0, "start dust puffs spawn on dash start")
	check(dash_visuals.get_stop_dust_count() > 0, "stop dust puffs spawn on dash landing")

	# Reset cooldown/position and enable Reduce Shake through SettingsUI.
	for _i in Player.DASH_COOLDOWN_TICKS + 1:
		player.step_tick(TICK)
	player._process(0.3)
	player.cell = origin
	player.position = main.dungeon_grid.cell_center(origin)
	player._visual_world_position = player.position

	main.settings_ui.set_reduced_motion_enabled(true, false)
	check(player.is_reduced_motion() and dash_visuals.is_reduced_motion(),
		"Reduce Shake setting propagates to Player and DashVisuals")

	player.step_tick(TICK, Vector2i.RIGHT, false, true)
	for _i in 10:
		player._process(0.015)

	var reduced_ghosts := dash_visuals.get_total_ghosts_spawned_this_dash()
	check(reduced_ghosts >= 1 and reduced_ghosts <= 2 and reduced_ghosts < normal_ghosts,
		"Reduce Shake reduces ghosts to 1-2 subtle ghosts (got %d vs normal %d)" % [reduced_ghosts, normal_ghosts])


func test_smooth_transition_into_run_when_movement_held_after_landing() -> void:
	var grid := _open_grid(14, 12)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var dash_visuals := player.get_dash_visuals()

	player.step_tick(TICK, Vector2i.RIGHT, false, true)
	check_eq(player.get_animation_state(), "dash", "starts in dash")

	# Advance 8 active ticks (holding RIGHT); still dashing.
	for _i in 8:
		player.step_tick(TICK, Vector2i.RIGHT, false, false)
		player._process(TICK)
		check_eq(player.get_animation_state(), "dash", "stays in dash during 9 active ticks")

	# Tick 9: normal movement resumes cleanly into run animation.
	var resume := player.step_tick(TICK, Vector2i.RIGHT, false, false)
	check(bool(resume.get("moved", false)), "movement resumes on tick 9 when held")
	check_eq(player.get_animation_state(), "run", "transitions directly to run animation when movement held")
	check(not dash_visuals.is_dash_active(), "dash pose yields cleanly to run animation")
	player._process(0.08)
	var visual_sprite := player.get_node("VisualSprite") as Sprite2D
	check(visual_sprite.scale.is_equal_approx(Vector2.ONE), "recovery blend restores neutral scale in run")
	player.free()


func test_gameplay_version_and_deterministic_dash_behavior_unchanged() -> void:
	check_eq(RunManagerScript.GAMEPLAY_VERSION, 20, "GAMEPLAY_VERSION is 20 with both character skills, floor 2 enemies, Crypt Warden and the room rebalance")
	var grid := _open_grid(12, 12)

	var archer: Player = PlayerScript.new()
	archer.set_character(PlayerCharacters.RANGER)
	archer.setup(grid)
	var archer_start := archer.cell
	archer.step_tick(TICK, Vector2i.RIGHT, false, true)
	check_eq(archer.cell, archer_start + Vector2i(2, 0), "Archer dashes exactly 2 tiles")
	check(archer.is_invulnerable(), "Archer has i-frames on dash")
	check_eq(archer.get_dash_cooldown_ticks(), 48, "Archer cooldown is 48 ticks")
	for _i in 8:
		archer.step_tick(TICK)
		check(archer.is_invulnerable(), "Archer remains invulnerable for 9 ticks")
	archer.step_tick(TICK)
	check(not archer.is_dashing(), "Archer dash active ends after 9 ticks")
	archer.free()

	var warrior: Player = PlayerScript.new()
	warrior.set_character(PlayerCharacters.WARRIOR)
	warrior.setup(grid)
	var warrior_start := warrior.cell
	warrior.step_tick(TICK, Vector2i.RIGHT, false, true)
	check_eq(warrior.cell, warrior_start + Vector2i(3, 0), "Warrior dashes exactly 3 tiles")
	check_eq(warrior.get_dash_cooldown_ticks(), 48, "Warrior cooldown is 48 ticks")
	warrior.free()

	# Visual script RNG isolation check.
	var file := FileAccess.open("res://scripts/visuals/dash_visuals.gd", FileAccess.READ)
	check(file != null, "dash_visuals.gd readable")
	var global_rng := RegEx.create_from_string("(^|[^.\\w])(randf|randi|randf_range|randi_range|randfn|randomize|seed)\\s*\\(")
	for line in file.get_as_text().split("\n"):
		var code := line.split("#")[0]
		check(global_rng.search(code) == null, "dash_visuals.gd must not call global RNG: %s" % line.strip_edges())


func test_real_right_click_dash_flow_in_main_for_archer_and_warrior() -> void:
	_records_dir = "user://test_smooth_dash/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = _records_dir
	main.settings_path = ""
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.set_process(false)
	main.player.set_process(false)
	await tree.process_frame

	for character in [PlayerCharacters.RANGER, PlayerCharacters.WARRIOR]:
		check(main.start_run_with_seed(42, character)["ok"], "start live run for %s" % character)
		main.set_process(false)
		main.player.set_process(false)
		main._tick_accumulator = 0.0
		if main.camera_director.intro_active:
			main._finish_boss_intro()
		check(is_instance_valid(main.settings_ui), "SettingsUI is present for %s" % character)
		main.settings_ui.set_reduced_motion_enabled(character == PlayerCharacters.WARRIOR, false)

		var origin := main.player.cell
		for dx in range(1, 5):
			var target := origin + Vector2i(dx, 0)
			main.dungeon_grid.set_cell_solid(target, false)
			main._obstacle_at.erase(target)
		main.player.set_facing_direction(Vector2i.RIGHT)
		main.player.set_live_mouse_aim_enabled(true)

		var slash_enemy: Enemy = null
		if character == PlayerCharacters.WARRIOR:
			var enemy_res := main.spawn_enemy(origin + Vector2i(1, 0), 100)
			if enemy_res.get("ok", false):
				slash_enemy = enemy_res["enemy"] as Enemy
				slash_enemy.process_mode = Node.PROCESS_MODE_INHERIT

		var right_press := InputEventMouseButton.new()
		right_press.button_index = MOUSE_BUTTON_RIGHT
		right_press.pressed = true
		right_press.position = Vector2(520.0, 300.0)
		main.get_viewport().push_input(right_press)
		# Wait one frame for Viewport input delivery only; _process stays disabled
		# so wall-clock delta cannot advance simulation early.
		await tree.process_frame

		var right_release := InputEventMouseButton.new()
		right_release.button_index = MOUSE_BUTTON_RIGHT
		right_release.pressed = false
		right_release.position = Vector2(520.0, 300.0)

		var expected_steps := 3 if character == PlayerCharacters.WARRIOR else 2
		var saw_dash := false
		for tick_idx in range(12):
			if tick_idx == 2:
				main.get_viewport().push_input(right_release)
			main._process(TICK)
			main.player._process(TICK)
			if main.player.get_animation_state() == "dash" or main.player.is_dashing():
				saw_dash = true

		check_eq(main.player.cell, origin + Vector2i(expected_steps, 0),
			"%s right-click dash moves %d cells" % [character, expected_steps])
		check(saw_dash, "%s right-click triggers dash state" % character)
		if slash_enemy != null and is_instance_valid(slash_enemy):
			check(slash_enemy.get_current_hp() < 100, "Warrior right-click dash-slash damages enemy")
		check(not main.player.get_dash_visuals().is_dash_active(),
			"%s dash visuals finish cleanly after deterministic ticks" % character)


func test_in_place_wall_dash_does_not_snap_back_to_previous_cell() -> void:
	var grid := _open_grid(10, 10)
	var enemy_cell := Vector2i(4, 5)
	grid.set_cell_solid(Vector2i(5, 5), true)

	var dummy := Node2D.new()
	var player: Player = PlayerScript.new()
	player.set_character(PlayerCharacters.WARRIOR)
	player.setup(grid)
	player.setup_combat(null, func(at: Vector2i) -> Node:
		return dummy if at == enemy_cell else null
	)

	var cell_a := player.cell  # (2, 5)
	var cell_b := cell_a + Vector2i(1, 0)  # (3, 5)
	var cell_a_world := grid.cell_center(cell_a)
	var cell_b_world := grid.cell_center(cell_b)

	# Walk from cell A to cell B so _visual_move_from retains cell A's center.
	var move_res := player.step_tick(TICK, Vector2i.RIGHT, false, false)
	check(bool(move_res.get("moved", false)), "player walks from cell A to cell B")
	check_eq(player.cell, cell_b, "player stands at cell B adjacent to enemy/wall")
	for _i in 10:
		player._process(TICK)
	check(player._visual_world_position.is_equal_approx(cell_b_world),
		"player visual settles at cell B before in-place dash")
	check(player._visual_move_from.is_equal_approx(cell_a_world),
		"precondition: _visual_move_from still held previous move start (cell A)")

	# Trigger in-place Warrior dash-slash (enemy at (4, 5), wall at (5, 5) -> cell stays at (3, 5)).
	var dash_res := player.step_tick(TICK, Vector2i.RIGHT, false, true)
	check(bool(dash_res.get("dashed", false)), "in-place dash-slash activates")
	check_eq(player.cell, cell_b, "in-place dash keeps player at cell B")
	check(player.get_dash_visuals().is_dash_active(), "dash visuals activate for in-place lunge")
	check(player._visual_move_from.is_equal_approx(cell_b_world),
		"_visual_move_from updates to cell B instead of keeping cell A")

	for _i in 10:
		player._process(TICK)
		check(player._visual_world_position.x >= cell_b_world.x - 0.001,
			"in-place dash visual must never snap backward toward cell A (got x=%f vs cell_b=%f)" % [
				player._visual_world_position.x, cell_b_world.x
			])
		check(player.get_visual_center().x >= cell_b_world.x - 0.001,
			"in-place dash visual center must never snap backward toward cell A")

	dummy.free()
	player.free()
