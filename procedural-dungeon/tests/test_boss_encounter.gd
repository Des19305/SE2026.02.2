extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const BossScript := preload("res://scenes/enemies/boss.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")

const TEST_CONFIG_30X30 := {
	"width": 30,
	"height": 30,
	"min_rooms": 3,
	"max_rooms": 4,
	"min_room_size": 3,
	"max_room_size": 6,
}


func _spawn_main_with_config(run_seed: int, config: Dictionary, records_dir: String) -> Main:
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	main.run_manager.end_run(true, "switch_config")
	main.start_run(run_seed, config)
	await tree.process_frame
	return main


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _find_adjacent_walkable(grid: DungeonGrid, origin: Vector2i) -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = origin + dir
		if grid.is_walkable(candidate):
			return candidate
	return Vector2i(-1, -1)


func test_boss_uses_big_demon_atlas_frames() -> void:
	var boss := BossScript.new()
	boss._ready()
	check_eq(boss._sprite_sheet, Atlas.get_texture(), "Boss should load the shared atlas")
	check_eq(boss.texture_filter, CanvasItem.TEXTURE_FILTER_NEAREST, "Boss should use nearest filtering")
	check_eq(boss._get_archetype_frames(), Atlas.BIG_DEMON_IDLE_FRAMES, "A stationary Boss should use big demon idle frames")

	boss._move_cooldown = Enemy.MOVE_INTERVAL
	check_eq(boss._get_archetype_frames(), Atlas.BIG_DEMON_RUN_FRAMES, "A moving Boss should use big demon run frames")
	boss._set_facing(Vector2i.LEFT)
	check(boss._facing_left, "Boss should flip its sprite when facing left")
	boss.free()


func test_boss_visual_sprite_reuses_enemy_interpolation_and_bobbing() -> void:
	var grid := _create_open_boss_test_grid(
		12,
		9,
		Vector2i(1, 4),
		Vector2i(8, 4)
	)
	var boss := BossScript.new()
	var setup_result: Dictionary = boss.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP)
	check(setup_result.get("ok", false), "Boss visual interpolation test setup should succeed")
	if not setup_result.get("ok", false):
		boss.free()
		return

	boss._move_cooldown = Enemy.MOVE_INTERVAL
	boss._set_facing(Vector2i.LEFT)
	boss._anim_frame = 0
	boss._update_visual_sprite()

	check(boss._visual_sprite != null,
		"Boss should use the inherited Enemy VisualSprite")
	check(boss._visual_sprite.region_rect in Atlas.BIG_DEMON_RUN_FRAMES,
		"Boss VisualSprite should use BIG_DEMON_RUN_FRAMES")
	check(boss._visual_sprite.flip_h,
		"Boss VisualSprite should preserve left-facing")

	var side: float = DungeonGrid.CELL_SIZE * BossScript.BOSS_VISUAL_SIZE_CELLS
	var region: Rect2 = boss._visual_sprite.region_rect
	var expected_draw_size := region.size * (side / maxf(region.size.x, region.size.y))
	check(
		absf(boss._visual_sprite.scale.x - expected_draw_size.x / region.size.x) < 0.001
			and absf(boss._visual_sprite.scale.y - expected_draw_size.y / region.size.y) < 0.001,
		"Boss VisualSprite should scale proportionally to 2.25 cells"
	)

	var gameplay_position: Vector2 = grid.cell_center(Vector2i(6, 4))
	var previous_visual_world: Vector2 = grid.cell_center(Vector2i(7, 4))
	boss.position = gameplay_position
	boss.cell = Vector2i(6, 4)
	boss._visual_world_position = previous_visual_world
	boss._visual_move_active = true
	boss._visual_bob_time = 0.125
	boss._update_visual_sprite()

	var bob_offset: float = boss._get_visual_bob_offset()
	check(absf(bob_offset) > 0.1,
		"Boss movement bobbing should produce a non-zero visual offset")
	var health_offset: Vector2 = boss._get_visual_health_bar_offset()
	check(health_offset.x == previous_visual_world.x - gameplay_position.x,
		"Boss health bar should follow interpolation horizontally")
	check(absf(health_offset.y - bob_offset) < 0.001,
		"Boss health bar should follow movement bobbing vertically")

	var rendered_position: Vector2 = boss._get_rendered_movement_world_position()
	boss._start_visual_move(rendered_position, gameplay_position, 0.5)
	boss._update_visual_move(0.25)
	boss._update_visual_sprite()

	check(
		boss._visual_world_position != previous_visual_world
			and boss._visual_world_position != gameplay_position,
		"Boss VisualSprite should interpolate between rendered and gameplay positions"
	)
	check(boss.position == gameplay_position,
		"Boss gameplay position must remain tick-driven")
	check(boss.cell == Vector2i(6, 4),
		"Boss gameplay cell must remain unchanged by visual interpolation")

	boss._update_visual_move(0.25)
	boss._update_visual_sprite()
	check(boss._visual_world_position == gameplay_position,
		"Boss visual interpolation should finish at the gameplay cell center")
	check(not boss._visual_move_active,
		"Boss visual interpolation should become inactive at completion")

	boss.free()


func test_boss_hitbox_tracks_enlarged_sprite_and_accepts_edge_hits() -> void:
	var grid := _create_open_boss_test_grid(
		12,
		9,
		Vector2i(1, 4),
		Vector2i(8, 4)
	)
	var boss := BossScript.new()
	check(boss.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP).get("ok", false),
		"Boss hitbox fixture initializes")
	check(boss.covers_target_cell(boss.cell + Vector2i.UP * 2),
		"top edge of enlarged boss is targetable")
	check(boss.covers_target_cell(boss.cell + Vector2i.RIGHT),
		"side of enlarged boss is targetable")
	check(not boss.covers_target_cell(boss.cell + Vector2i.RIGHT * 2),
		"cells beyond the rendered body are not targetable")
	check(not boss.covers_target_cell(boss.cell + Vector2i.DOWN * 2),
		"cells below the rendered body are not targetable")

	var projectile := ProjectileScript.new()
	check(projectile.setup(null, Vector2i.RIGHT, grid).get("ok", false),
		"edge-hit projectile initializes")
	projectile.cell = boss.cell + Vector2i.UP * 2
	var combat := CombatManagerScript.new()
	var hp_before: int = boss.get_current_hp()
	var hit_result: Dictionary = combat.resolve_attack(projectile, boss, 1)
	check(hit_result.get("ok", false), "projectile touching the enlarged hitbox is accepted")
	check_eq(boss.get_current_hp(), hp_before - 1, "edge hit damages boss")
	projectile.free()
	combat.free()
	boss.free()


func test_phase_two_burst_has_a_seeded_safe_gap_and_fires() -> void:
	var grid := _create_open_boss_test_grid(
		12,
		9,
		Vector2i(1, 4),
		Vector2i(8, 4)
	)
	var boss := BossScript.new()
	check(boss.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP).get("ok", false),
		"Burst fixture initializes")
	boss.set_encounter_seed(42)
	check(not boss.start_energy_burst(), "burst is unavailable in phase one")
	boss.take_damage(BossScript.BOSS_MAX_HP / 2 + 1)
	# The integrated burst obeys its initial cooldown like the other AI abilities.
	boss._burst_cooldown = 0.0
	check(boss.start_energy_burst(), "burst telegraph starts in phase two")
	var safe_direction: Vector2i = BossScript.BURST_DIRECTIONS[boss._burst_gap_start()]
	var second_safe_direction: Vector2i = BossScript.BURST_DIRECTIONS[
		(boss._burst_gap_start() + 1) % BossScript.BURST_DIRECTIONS.size()
	]
	var danger_directions := boss.get_burst_danger_directions()
	check_eq(danger_directions.size(), 6, "six projectiles leave a two-lane safe gap")
	check(not danger_directions.has(safe_direction), "first telegraphed lane is safe")
	check(not danger_directions.has(second_safe_direction), "second telegraphed lane is safe")
	var replay_boss := BossScript.new()
	replay_boss.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP)
	replay_boss.set_encounter_seed(42)
	replay_boss.take_damage(BossScript.BOSS_MAX_HP / 2 + 1)
	replay_boss._burst_cooldown = 0.0
	replay_boss.start_energy_burst()
	check_eq(replay_boss.get_burst_danger_directions(), danger_directions,
		"the same encounter seed replays the same burst lanes")
	replay_boss.free()
	var fired: Array = []
	boss.burst_attack_fired.connect(func(projectiles: Array) -> void: fired.append_array(projectiles))
	boss._fire_energy_burst(null, null)
	check_eq(fired.size(), 6, "burst fires the six warned projectiles")
	for projectile in fired:
		projectile.free()
	boss.free()


func test_boss_spawns_at_boss_cell_and_is_not_regular_enemy() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_spawn/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	check(main.boss != null, "Main should spawn a Boss on run start")
	check(main.boss is BossScript, "Spawned boss should be an instance of Boss")
	check(main.boss.is_alive(), "Boss should start alive")
	check_eq(main.boss.get_max_hp(), BossScript.BOSS_MAX_HP, "Boss max HP")
	check_eq(main.boss.get_attack_damage(), BossScript.BOSS_ATTACK_DAMAGE, "Boss attack damage")
	check_eq(main.boss.get_cell(), main.dungeon_grid.boss_cell, "Boss must spawn at dungeon boss_cell")
	check(main._get_attack_target_at_cell(main.boss.get_cell()) == main.boss, "Boss must be targetable at its cell")
	var melee_edge := Vector2i(-1, -1)
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN]:
		var candidate: Vector2i = main.boss.get_cell() + direction
		if main.dungeon_grid.is_walkable(candidate) and main.boss.covers_target_cell(candidate):
			melee_edge = candidate
			break
	if melee_edge != Vector2i(-1, -1):
		check(main._get_attack_target_at_cell(melee_edge) == main.boss,
			"the enlarged body can be attacked at melee distance")
		check(not main._is_cell_blocked_for_player(melee_edge),
			"the visual hitbox does not prevent standing at the melee edge")
	check(not main._combat_targets_by_cell.values().has(main.boss), "Boss must not be registered in regular enemy registry")

	var boss_enemy := main.boss as Boss
	var anim_before := boss_enemy._anim_time
	main.advance_fixed_tick()
	check(is_equal_approx(boss_enemy._anim_time - anim_before, Main.FIXED_TICK_SECONDS),
		"a Boss registered with its room should step exactly once per fixed tick")

	var dup_res: Dictionary = main.spawn_boss(main.boss.get_cell(), BossScript.BOSS_MAX_HP)
	check(not dup_res.get("ok", true), "Second spawn_boss must fail while boss is alive")
	check_eq(dup_res.get("error", ""), "boss_already_spawned", "Duplicate boss error")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_auto_target_locks_and_projectile_attacks_boss() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_auto_target/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var boss_cell: Vector2i = main.boss.get_cell()
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Boss cell should have an adjacent walkable cell")
	if adj == Vector2i(-1, -1):
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main._on_player_moved(adj)

	var expected_aim: Vector2i = main.player.snap_vector_to_8dir(
		Vector2(boss_cell - adj)
	)
	var fallback_aim: Vector2i = Vector2i.DOWN
	if expected_aim == fallback_aim:
		fallback_aim = Vector2i.UP
	main.player.set_facing_direction(fallback_aim)

	main.player.set_auto_target_enabled(true)
	var candidates: Array = main._get_auto_target_candidates()
	check(candidates.has(main.boss), "Boss must be included in auto-target candidates")

	var aim: Vector2i = main.player.get_aim_direction()
	check(main.player.get_locked_target() == main.boss, "Player must lock onto the Boss")
	check_eq(aim, expected_aim, "Player aim must point toward the Boss")

	var hp_before: int = main.boss.get_current_hp()
	var fire_result: Dictionary = main.player.fire_projectile()
	check(fire_result.get("ok", false), "Projectile should fire toward the Boss")
	var projectile: Node2D = fire_result.get("projectile", null)
	if projectile != null:
		check_eq(projectile.direction, expected_aim, "Projectile must use the auto-target direction")
		projectile.advance(0.5)
		if is_instance_valid(projectile):
			projectile.free()
	check(main.boss.get_current_hp() < hp_before, "Auto-targeted projectile must damage the Boss")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_live_fixed_ticks_keep_auto_target_without_manual_mouse_aim() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_live_auto_target/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var boss_cell: Vector2i = main.boss.get_cell()
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Live auto-target test needs an adjacent walkable Player cell")
	if adj == Vector2i(-1, -1):
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main._on_player_moved(adj)
	# The encounter intro freezes fixed ticks until it is skipped or finishes.
	if main.camera_director.intro_active:
		main._finish_boss_intro()
	main.clear_tick_input()
	main.player.set_auto_target_enabled(true)
	main.get_viewport().warp_mouse(Vector2.ZERO)

	for _i in range(3):
		main.advance_fixed_tick()

	check(main.player.get_locked_target() == main.boss,
		"Multiple live fixed ticks with mouse at (0, 0) must keep the Boss auto-target lock")
	check_eq(main.player.get_aim_direction(), main.player.snap_vector_to_8dir(Vector2(boss_cell - adj)),
		"Live neutral input must retain the auto-targeted 8-direction aim")

	main.set_tick_input(Vector2i.ZERO, false, false, Vector2i.RIGHT)
	main.advance_fixed_tick()
	check(main.player.get_locked_target() == null,
		"Explicit manual aim must clear the stale auto-target lock")
	check_eq(main.player.get_aim_direction(), Vector2i.RIGHT,
		"Explicit manual aim must remain authoritative")

	main.clear_tick_input()
	main.advance_fixed_tick()
	check(main.player.get_locked_target() == main.boss,
		"Clearing manual aim must restore live auto-target")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_reaching_boss_cell_while_boss_alive_does_not_win() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_no_premature_win/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended_events.append([won, reason]))

	var boss_cell: Vector2i = main.dungeon_grid.boss_cell
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Boss cell should have an adjacent walkable cell")

	# Place player adjacent to boss_cell; boss is alive, run must stay in_progress.
	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	await tree.process_frame
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Reaching boss room must not end run")
	check(ended_events.is_empty(), "run_ended must not fire while boss is alive")

	# Move boss aside and place player directly on boss_cell while boss is still alive.
	var other_adj := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = boss_cell + dir
		if c != adj and main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			other_adj = c
			break
	if other_adj != Vector2i(-1, -1):
		main.boss.cell = other_adj
		main.boss.position = main.dungeon_grid.cell_center(other_adj)
		main.player.cell = boss_cell
		main.player.position = main.dungeon_grid.cell_center(boss_cell)
		await tree.process_frame
		check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Standing on boss_cell while boss is alive must not win")
		check(ended_events.is_empty(), "run_ended must not fire when player steps on boss_cell with living boss")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_combat_and_victory_on_defeat() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_victory/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended_events.append([won, reason]))

	var boss_ref: Node = main.boss
	var died_count := [0]
	boss_ref.died.connect(func(_src: Node) -> void: died_count[0] += 1)

	var boss_cell: Vector2i = boss_ref.get_cell()
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Boss cell should have an adjacent walkable cell")

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main.player.facing_direction = boss_cell - adj

	# Boss detects player, enters aggro, and does not instant-melee in Phase 1.
	var hp_before: int = main.player.get_current_hp()
	boss_ref._ranged_cooldown = 10.0
	boss_ref.step_ai(0.1)
	check(boss_ref.is_aggro(), "Boss should aggro when player is within detection range")
	check(main.player.is_in_combat(), "Player should enter combat when boss aggros")
	check_eq(main.player.get_current_hp(), hp_before, "Phase 1 Boss must not deal instant melee damage")

	# Drop Boss to Phase 2 -> adjacent Boss starts 18-tick Melee telegraph and hits via CombatManager.
	boss_ref.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, main.player)
	boss_ref._slam_cooldown = 10.0
	boss_ref.set_fixed_tick_managed(true)
	boss_ref.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_ref.is_melee_telegraphing(), "Phase 2 Boss must telegraph melee before dealing damage")
	for _i in range(BossScript.BOSS_MELEE_TELEGRAPH_TICKS):
		boss_ref.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(main.player.get_current_hp(), hp_before - BossScript.BOSS_ATTACK_DAMAGE, "Phase 2 Boss melee must deal BOSS_ATTACK_DAMAGE after telegraph")

	# Player attacks Boss through Player/CombatManager pipeline.
	var hp_before_player_attack: int = boss_ref.get_current_hp()
	var atk_res: Dictionary = main.player.try_attack()
	check(atk_res.get("ok", false), "Player attack against boss should succeed")
	check_eq(boss_ref.get_current_hp(), hp_before_player_attack - main.player.get_attack_damage(), "Boss HP should decrease after player attack")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Non-lethal hit must keep run in progress")

	# Deal remaining lethal damage through CombatManager.
	var remaining_hp: int = boss_ref.get_current_hp()
	var lethal_res: Dictionary = main.combat_manager.resolve_attack(main.player, boss_ref, remaining_hp)
	check(lethal_res.get("ok", false), "Lethal attack on boss should succeed")
	check_eq(died_count[0], 1, "Boss died signal must emit exactly once")
	check_eq(ended_events.size(), 1, "run_ended must emit exactly once on boss defeat")
	check_eq(ended_events[0], [true, "boss defeated"], "run_ended payload must indicate victory")
	check(main.run_manager.current_run.is_empty(), "current_run must be cleared after victory")
	check_eq(main.run_manager.last_run.get("won", false), true, "last_run must record won = true")
	check_eq(main.run_manager.last_run.get("reason", ""), "boss defeated", "last_run must record boss defeated reason")
	check(not main.player.is_in_combat(), "Combat must end on run victory")

	await tree.process_frame
	check(not is_instance_valid(boss_ref), "Defeated boss node must be freed")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_player_death_before_boss_defeat_ends_run_as_defeat() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_player_defeat/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended_events.append([won, reason]))

	var boss_ref: Node = main.boss
	var player_hp: int = main.player.get_current_hp()
	var dmg_res: Dictionary = main.player.take_damage(player_hp, boss_ref)
	check(dmg_res.get("ok", false), "Lethal damage to player should succeed")
	check_eq(ended_events.size(), 1, "run_ended should emit once on player death")
	check_eq(ended_events[0], [false, "player died"], "Player death must end run as defeat")
	check_eq(main.run_manager.last_run.get("won", true), false, "last_run must record won = false")

	# Even if boss death handler is triggered afterward, defeat outcome must hold.
	main._on_boss_died(main.player)
	check_eq(ended_events.size(), 1, "Victory must not fire after player already died")
	check_eq(main.run_manager.last_run.get("won", true), false, "Defeat must not flip to victory")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_resets_and_respawns_on_replay() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_replay/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var first_boss: Node = main.boss
	first_boss.take_damage(BossScript.BOSS_MAX_HP, main.player)
	check_eq(main.run_manager.last_run.get("won", false), true, "First run should end in victory")

	var replay_res: Dictionary = main.replay_last_run()
	check(replay_res.get("ok", false), "replay_last_run should succeed after victory")
	await tree.process_frame

	check(not is_instance_valid(first_boss), "Previous boss must be freed on replay")
	check(main.boss != null and is_instance_valid(main.boss), "Replay must spawn a fresh boss")
	check(main.boss.is_alive(), "Replayed boss must be alive")
	check_eq(main.boss.get_current_hp(), BossScript.BOSS_MAX_HP, "Replayed boss must have full HP")
	check_eq(main.boss.get_cell(), main.dungeon_grid.boss_cell, "Replayed boss must spawn at boss_cell")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Replayed run must be in progress")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_visibility_follows_room_entry() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_fog/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, Main.DEFAULT_RUN_CONFIG, records_dir)
	var boss := main.boss as Boss
	check(main.is_room_grid_run() and boss != null, "Fog test requires a room-grid Boss")
	if boss != null:
		check(not boss.is_visible_in_tree(), "Unentered Boss room should hide the sprite and HP label")
		var entry_cell := _find_adjacent_walkable(main.dungeon_grid, boss.get_cell())
		check(
			main.room_controller.room_at(entry_cell) == main.room_controller.room_at(boss.get_cell()),
			"Entry cell should be inside the Boss room"
		)
		main.player.cell = entry_cell
		main.player.position = main.dungeon_grid.cell_center(entry_cell)
		main.player.moved.emit(entry_cell)
		check(boss.is_visible_in_tree(), "Entering the Boss room should reveal the sprite and HP label")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_room_locks_on_entry_and_unlocks_on_boss_defeat() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_room_controller/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var boss_cell: Vector2i = main.boss.get_cell()
	var boss_room_idx: int = main.room_controller.room_at(boss_cell)
	check(boss_room_idx != -1, "Boss must be placed inside a valid room")
	check_eq(main.room_controller.get_living_enemy_count(boss_room_idx), 1, "Boss must be registered with RoomController")
	check_eq(main.room_controller.get_state(boss_room_idx), RoomControllerScript.State.UNVISITED, "Boss room starts UNVISITED")

	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1) and main.room_controller.room_at(adj) == boss_room_idx, "Adjacent cell should be inside boss room")

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main._on_player_moved(adj)
	check_eq(main.room_controller.get_state(boss_room_idx), RoomControllerScript.State.IN_COMBAT, "Entering Boss room must lock room in IN_COMBAT")

	var atk_res: Dictionary = main.combat_manager.resolve_attack(main.player, main.boss, BossScript.BOSS_MAX_HP)
	check(atk_res.get("ok", false), "Lethal combat attack against boss should succeed")
	check_eq(main.room_controller.get_living_enemy_count(boss_room_idx), 0, "Boss death must decrement RoomController living enemy count")
	check_eq(main.room_controller.get_state(boss_room_idx), RoomControllerScript.State.CLEARED, "Boss death must mark Boss room CLEARED")
	check(main.room_controller.get_locked_cells().is_empty(), "Boss death must unlock Boss room doors")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_defeat_retries_automatically_via_process_when_end_run_fails() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_end_run_retry/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended_events.append([won, reason]))

	var boss_ref: Node = main.boss
	var boss_cell: Vector2i = boss_ref.get_cell()
	var boss_room_idx: int = main.room_controller.room_at(boss_cell)
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Boss cell should have an adjacent walkable cell")

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main._on_player_moved(adj)

	var run_id: String = main.run_manager.current_run["run_id"]
	var record_path := records_dir.path_join(run_id + ".json")
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)

	# Boss dies through CombatManager while end_run persistence fails.
	var atk_res: Dictionary = main.combat_manager.resolve_attack(main.player, boss_ref, BossScript.BOSS_MAX_HP)
	check(atk_res.get("ok", false), "Combat attack defeating boss should succeed")
	await tree.process_frame

	check(main._boss_defeat_handled, "_boss_defeat_handled must be true once boss dies")
	check(is_instance_valid(boss_ref) and boss_ref.is_inside_tree(), "Defeated boss must remain valid in scene until end_run succeeds")
	check(main._get_attack_target_at_cell(boss_cell) == null, "Defeated boss must not block or remain targetable while retry is pending")
	check_eq(main.room_controller.get_state(boss_room_idx), RoomControllerScript.State.CLEARED, "Boss room must unlock on boss death even if end_run fails")
	check(main._pending_boss_victory_retry, "_pending_boss_victory_retry must be armed when end_run fails")
	check(not main._boss_victory_recorded, "_boss_victory_recorded must stay false when end_run fails")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Run must stay in_progress when end_run fails")
	check(ended_events.is_empty(), "run_ended must not emit when end_run fails")
	check(main.result_popup.visible, "victory is visible while the save is pending")
	check_eq(main.result_popup.get_display_state()["outcome"], "Victory", "pending result keeps the victory")
	var error_label: Label = main.result_popup.get_node("PanelContainer/VBoxContainer/ErrorLabel")
	check(error_label.visible and error_label.text.contains("Cannot save run record"), "pending victory reports the save error")

	# Remove persistence blocker and let SceneTree frames drive Main._process(delta) naturally.
	DirAccess.remove_absolute(record_path)
	var deadline_ms: int = Time.get_ticks_msec() + 2000
	while not main._boss_victory_recorded and Time.get_ticks_msec() < deadline_ms:
		await tree.process_frame

	check(main._boss_victory_recorded, "_boss_victory_recorded must become true after automatic retry succeeds")
	check(not main._pending_boss_victory_retry, "_pending_boss_victory_retry must clear after success")
	check_eq(ended_events, [[true, "boss defeated"]], "run_ended must emit once on automatic retry")
	check_eq(main.run_manager.last_run.get("won", false), true, "last_run must record won = true")
	check_eq(main.run_manager.last_run.get("reason", ""), "boss defeated", "last_run must record boss defeated")
	check(not error_label.visible, "automatic retry clears the save error")

	await tree.process_frame
	check(not is_instance_valid(boss_ref), "Defeated boss must be freed once end_run succeeds")

	# Subsequent natural frames must never record duplicate run results.
	for _i in 5:
		await tree.process_frame
	check_eq(ended_events.size(), 1, "Subsequent frames must not emit duplicate run_ended events")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_player_can_explore_all_rooms_freely_after_boss_victory() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_post_victory_explore/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var boss_room_idx: int = main.room_controller.room_at(main.boss.get_cell())
	var other_room_idx: int = -1
	for i in main.room_controller.rooms.size():
		if i != boss_room_idx \
				and main.room_types[i] == RoomTypesScript.Type.COMBAT \
				and main.room_controller.get_state(i) == RoomControllerScript.State.UNVISITED:
			other_room_idx = i
			break
	check(other_room_idx != -1, "Should find an unvisited combat room")

	# Defeat Boss via combat.
	var boss_cell: Vector2i = main.boss.get_cell()
	var adj: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_cell)
	check(adj != Vector2i(-1, -1), "Boss cell should have an adjacent walkable cell")
	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main._on_player_moved(adj)
	var atk_res: Dictionary = main.combat_manager.resolve_attack(main.player, main.boss, BossScript.BOSS_MAX_HP)
	check(atk_res.get("ok", false), "Lethal combat attack against boss should succeed")
	check_eq(main.run_manager.last_run.get("won", false), true, "Run should end in victory")
	await tree.process_frame

	# Player remains able to move and can enter the previously unvisited combat room without locking doors.
	check(main.player.is_alive(), "Player must remain alive after boss victory")
	var other_rect: Rect2i = main.room_controller.get_room_rect(other_room_idx)
	var other_center: Vector2i = other_rect.position + other_rect.size / 2
	main.player.cell = other_center
	main.player.position = main.dungeon_grid.cell_center(other_center)
	main._on_player_moved(other_center)

	check_eq(main.room_controller.get_state(other_room_idx), RoomControllerScript.State.CLEARED, "Other room must remain CLEARED after boss victory")
	check(main.room_controller.get_locked_cells().is_empty(), "All doors must remain unlocked after boss victory")
	for door_cell in main.room_controller.room_doors[other_room_idx]:
		check(not main.room_controller.is_cell_locked(door_cell), "Door %s must not be locked after boss victory" % str(door_cell))

	# Verify player can actually step through a door cell of that room with try_move.
	var moved_out := false
	for door_cell in main.room_controller.room_doors[other_room_idx]:
		for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
			var inside_cell: Vector2i = door_cell - dir
			if other_rect.has_point(inside_cell) and main.dungeon_grid.is_walkable(inside_cell):
				main.player.cell = inside_cell
				main.player.position = main.dungeon_grid.cell_center(inside_cell)
				main.player._cooldown = 0.0
				var move_res: Dictionary = main.player.try_move(dir)
				check(move_res.get("ok", false), "Player must be able to move freely through room door %s after boss victory" % str(door_cell))
				moved_out = true
				break
		if moved_out:
			break
	check(moved_out, "Should test stepping through at least one room door")

	# Starting a new run must reset room locking back to normal.
	var replay_res: Dictionary = main.replay_last_run()
	check(replay_res.get("ok", false), "replay_last_run should succeed")
	await tree.process_frame
	check_eq(main.room_controller.get_state(other_room_idx), RoomControllerScript.State.UNVISITED, "New run must reset other room to UNVISITED")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func _create_open_boss_test_grid(width: int, height: int, start_cell: Vector2i, boss_cell: Vector2i) -> DungeonGrid:
	var tiles := []
	for y in height:
		var row := []
		for x in width:
			var is_border: bool = (x == 0 or y == 0 or x == width - 1 or y == height - 1)
			row.append(0 if is_border else 1)
		tiles.append(row)
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": width,
		"height": height,
		"tiles": tiles,
		"rooms": [],
		"start_cell": start_cell,
		"boss_cell": boss_cell,
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func test_boss_detects_player_from_boss_room_entrance() -> void:
	const PlayerScript := preload("res://scenes/player/player.gd")
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")

	check(BossScript.BOSS_DETECTION_RANGE >= 16, "BOSS_DETECTION_RANGE must cover full 13x9 Boss Room")

	# Boss at center of a 13x9 room (offset +1 border): center (7, 5), far entrance/corner at (1, 1) (distance = 10).
	var grid := _create_open_boss_test_grid(15, 11, Vector2i(1, 1), Vector2i(7, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(7, 5))
	boss.setup_ai(player, combat)

	var aggro_events: Array = []
	boss.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	check_eq(boss.get_detection_range(), BossScript.BOSS_DETECTION_RANGE, "Boss must use BOSS_DETECTION_RANGE")
	boss.step_ai(0.5)
	check(boss.get_state() == BossScript.State.AGGRO, "Boss must enter AGGRO when player is at 13x9 Boss Room entrance (distance 10)")
	check(aggro_events == [boss], "Boss must emit aggro_entered on detection")

	boss.free()
	player.free()
	combat.free()


func test_boss_aggros_when_damaged_from_range() -> void:
	const PlayerScript := preload("res://scenes/player/player.gd")
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")

	# Place player 18 cells away (> BOSS_DETECTION_RANGE = 16) so Boss starts IDLE.
	var grid := _create_open_boss_test_grid(24, 11, Vector2i(2, 5), Vector2i(20, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(20, 5))
	boss.setup_ai(player, combat)

	var aggro_events: Array = []
	boss.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	boss.step_ai(0.5)
	check(boss.get_state() == BossScript.State.IDLE, "Boss beyond BOSS_DETECTION_RANGE should start IDLE")
	check(aggro_events.is_empty(), "IDLE boss must not emit aggro_entered before damage")

	var dmg_res: Dictionary = boss.take_damage(10, player)
	check(dmg_res.get("ok", false), "Ranged damage against Boss should succeed")
	check(boss.get_state() == BossScript.State.AGGRO, "Boss must transition to AGGRO when damaged while IDLE")
	check(boss.is_aggro(), "Boss is_aggro() should be true after ranged hit")
	check(aggro_events == [boss], "Boss must emit aggro_entered when damaged from range")

	boss.step_ai(0.5)
	check(boss.get_cell().x < 20, "Aggroed Boss must pursue player after taking ranged damage")
	check_eq(aggro_events.size(), 1, "aggro_entered must not re-emit on subsequent AI step")

	boss.free()
	player.free()
	combat.free()


func test_boss_ranged_spread_attack_respects_iframes() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	var PlayerScript := preload("res://scenes/player/player.gd")

	var tiles: Array = []
	for y in range(11):
		var row: Array = []
		for x in range(11):
			row.append(0 if (x == 0 or y == 0 or x == 10 or y == 10) else 1)
		tiles.append(row)
	var grid: DungeonGrid = GridScript.from_dungeon({
		"ok": true,
		"error": "",
		"seed": 1,
		"width": 11,
		"height": 11,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(1, 5),
		"boss_cell": Vector2i(6, 5),
	})["grid"]

	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(2, 5)
	player.position = grid.cell_center(player.cell)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(6, 5), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)

	var fired_batches: Array = []
	boss_actor.ranged_attack_fired.connect(func(projs: Array) -> void: fired_batches.append(projs))
	var telegraphed := [false]
	boss_actor.ranged_telegraph_started.connect(func(_c: Vector2i) -> void: telegraphed[0] = true)

	# Step 1: Aggro & start telegraph (distance = 4, clear LOS).
	boss_actor.step_ai(0.05)
	check(boss_actor.is_aggro(), "Boss must enter AGGRO within BOSS_DETECTION_RANGE")
	check(telegraphed[0] and boss_actor.is_ranged_telegraphing(), "Boss must start ranged telegraph at range 4 with LOS")

	# Step 2: Finish telegraph -> fires 3-way fan spread.
	boss_actor.step_ai(BossScript.BOSS_RANGED_TELEGRAPH_DURATION + 0.05)
	check(not boss_actor.is_ranged_telegraphing(), "Boss telegraph must complete")
	check_eq(fired_batches.size(), 1, "Boss should fire one 3-way spread batch")
	var projs: Array = fired_batches[0]
	check_eq(projs.size(), 3, "Boss ranged attack must spawn 3 spread projectiles")

	var hp_before: int = player.get_current_hp()
	for p in projs:
		if is_instance_valid(p):
			p.advance(0.6)
	check_eq(player.get_current_hp(), hp_before - BossScript.BOSS_RANGED_DAMAGE, "Center projectile must hit player via CombatManager")
	check(player.is_invulnerable(), "Player must gain 0.5s i-frames after Boss projectile hit")

	# Second hit during i-frames must be blocked.
	var hp_after_first: int = player.get_current_hp()
	var extra_res: Dictionary = combat.resolve_attack(boss_actor, player, BossScript.BOSS_RANGED_DAMAGE)
	check(not extra_res.get("ok", true), "Damage during i-frames must be rejected by CombatManager")
	check_eq(player.get_current_hp(), hp_after_first, "Player HP must not drop during i-frames")

	for p in projs:
		if is_instance_valid(p):
			p.free()
	boss_actor.free()
	player.free()
	combat.free()


func test_boss_phase_two_and_health_bar_lifecycle() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_phase2_hud/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var boss_ref: Node = main.boss
	var banner: Control = main.hud.get_node("BossHealthBanner")
	var title_label: Label = main.hud.get_node("BossHealthBanner/VBoxContainer/BossTitleLabel")
	var bar: ProgressBar = main.hud.get_node("BossHealthBanner/VBoxContainer/BossHPBar")
	var hp_label: Label = main.hud.get_node("BossHealthBanner/VBoxContainer/BossHPLabel")

	check(not banner.visible, "BossHealthBanner must start hidden before Boss aggro")
	check(not boss_ref.is_phase_two(), "Boss must start in Phase 1")
	check_eq(main.hud.get_boss_bar_phase(), 1, "HUD Boss bar must start in Phase 1")
	check_eq(main.hud.get_boss_bar_fill_color(), HUD.BOSS_PHASE1_FILL_COLOR, "HUD Boss bar must start with Phase 1 fill color")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "BossHPBar StyleBox fill must start in Phase 1 color")
	check_eq(title_label.text, "Brood Mother", "BossTitleLabel must start in Phase 1 text")
	check_eq(main.hud.get_display_state()["boss_phase"], 1, "HUD display state must report boss_phase 1")
	check_eq(main.hud.get_display_state()["boss_bar_color"], HUD.BOSS_PHASE1_FILL_COLOR, "HUD display state must report Phase 1 bar color")
	var p1_move: float = boss_ref.get_effective_move_interval()
	var p1_atk: float = boss_ref.get_effective_attack_interval()

	# Trigger Boss aggro.
	boss_ref._state = boss_ref.State.AGGRO
	boss_ref.aggro_entered.emit(boss_ref)
	check(banner.visible, "BossHealthBanner must appear when Boss enters AGGRO")
	check_eq(hp_label.text, "%d / %d" % [BossScript.BOSS_MAX_HP, BossScript.BOSS_MAX_HP], "BossHPLabel must show full HP")
	check_eq(main.hud.get_boss_bar_phase(), 1, "HUD Boss bar stays in Phase 1 on initial aggro")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "BossHPBar fill stays Phase 1 color on aggro")

	# At exactly 50% HP, Boss must remain in Phase 1.
	var phase_events: Array = []
	boss_ref.phase_changed.connect(func(p: int) -> void: phase_events.append(p))
	var exact_half_dmg: int = BossScript.BOSS_MAX_HP / 2
	var half_hp: int = BossScript.BOSS_MAX_HP - exact_half_dmg
	boss_ref.take_damage(exact_half_dmg, main.player)
	check_eq(boss_ref.get_current_hp(), half_hp, "Boss HP should be half after 50% damage")
	check(not boss_ref.is_phase_two(), "Boss must stay in Phase 1 at exactly 50% HP")
	check(phase_events.is_empty(), "phase_changed must not emit at exactly 50% HP")
	check_eq(main.hud.get_boss_bar_phase(), 1, "HUD Boss bar stays in Phase 1 at exactly 50% HP")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "BossHPBar fill stays Phase 1 at 50% HP")
	check_eq(title_label.text, "Brood Mother", "BossTitleLabel stays Phase 1 at 50% HP")

	# Drop Boss strictly below 50% HP -> Phase 2 + HUD color & title update.
	boss_ref.take_damage(1, main.player)
	var expected_hp: int = half_hp - 1

	check(boss_ref.is_phase_two(), "Boss must enter Phase 2 strictly below 50% HP")
	check_eq(phase_events, [2], "phase_changed(2) must emit once")
	check(is_equal_approx(BossScript.BOSS_PHASE2_COOLDOWN_SCALE, 0.80), "BOSS_PHASE2_COOLDOWN_SCALE must be 0.80")
	check(is_equal_approx(boss_ref.get_effective_move_interval(), p1_move * 0.80), "Phase 2 move interval must be scaled by 0.80")
	check(is_equal_approx(boss_ref.get_effective_attack_interval(), p1_atk * 0.80), "Phase 2 attack interval must be scaled by 0.80")
	check_eq(int(bar.value), expected_hp, "BossHPBar value must update on health_changed")
	check_eq(hp_label.text, "%d / %d" % [expected_hp, BossScript.BOSS_MAX_HP], "BossHPLabel must update on health_changed")
	check(HUD.BOSS_PHASE2_FILL_COLOR != HUD.BOSS_PHASE1_FILL_COLOR, "Phase 2 fill color must differ from Phase 1 fill color")
	check_eq(main.hud.get_boss_bar_phase(), 2, "HUD Boss bar must switch to Phase 2")
	check_eq(main.hud.get_boss_bar_fill_color(), HUD.BOSS_PHASE2_FILL_COLOR, "HUD Boss bar fill getter must report Phase 2 color")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE2_FILL_COLOR, "BossHPBar StyleBox fill must switch to Phase 2 color")
	check_eq(title_label.text, "Brood Mother [GIAI ĐOẠN 2]", "BossTitleLabel must display Phase 2 indicator")
	check_eq(main.hud.get_display_state()["boss_phase"], 2, "HUD display state must report boss_phase 2")
	check_eq(main.hud.get_display_state()["boss_bar_color"], HUD.BOSS_PHASE2_FILL_COLOR, "HUD display state must report Phase 2 bar color")

	# Defeat Boss -> BossHealthBanner hides and resets to Phase 1 styling.
	boss_ref.take_damage(expected_hp, main.player)
	check(not banner.visible, "BossHealthBanner must hide when Boss dies")
	check_eq(main.hud.get_boss_bar_phase(), 1, "HUD Boss bar phase must reset to Phase 1 after Boss dies")
	check_eq(main.hud.get_boss_bar_fill_color(), HUD.BOSS_PHASE1_FILL_COLOR, "HUD Boss bar color must reset to Phase 1 after Boss dies")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "BossHPBar StyleBox fill must reset to Phase 1 after Boss dies")
	check_eq(title_label.text, "Brood Mother", "BossTitleLabel must reset to Phase 1 text after Boss dies")

	# Replay -> BossHealthBanner remains hidden and Phase 1 styling stays intact until aggro again.
	var replay_res: Dictionary = main.replay_last_run()
	check(replay_res.get("ok", false), "replay_last_run should succeed")
	await tree.process_frame
	check(not banner.visible, "BossHealthBanner must stay hidden after run replay until aggro")
	check_eq(main.hud.get_boss_bar_phase(), 1, "HUD Boss bar must stay Phase 1 after replay")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "BossHPBar StyleBox fill must stay Phase 1 after replay")
	check_eq(title_label.text, "Brood Mother", "BossTitleLabel must stay Phase 1 after replay")

	# Replayed Boss aggro starts in Phase 1, then transitions cleanly to Phase 2 again.
	main.boss._state = main.boss.State.AGGRO
	main.boss.aggro_entered.emit(main.boss)
	check(banner.visible, "BossHealthBanner must appear for replayed Boss")
	check_eq(main.hud.get_boss_bar_phase(), 1, "Replayed Boss aggro must start in Phase 1")
	main.boss.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, main.player)
	check_eq(main.hud.get_boss_bar_phase(), 2, "Replayed Boss crossing below 50% HP must trigger Phase 2 HUD bar")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE2_FILL_COLOR, "Replayed Boss must switch bar fill color to Phase 2")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_bar_rebind_syncs_phase_and_disconnects_old_signals() -> void:
	const HUDScene := preload("res://scenes/hud/hud.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	var grid := _create_open_boss_test_grid(12, 9, Vector2i(1, 4), Vector2i(8, 4))

	var hud := HUDScene.instantiate() as HUD
	tree.root.add_child(hud)
	await tree.process_frame

	var title_label: Label = hud.get_node("BossHealthBanner/VBoxContainer/BossTitleLabel")
	var bar: ProgressBar = hud.get_node("BossHealthBanner/VBoxContainer/BossHPBar")

	var old_boss := BossScript.new()
	old_boss.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP)
	hud.bind_boss(old_boss)
	check_eq(hud.get_boss_bar_phase(), 1, "Initial bound boss starts in Phase 1")

	# Damage old boss below 50% to enter Phase 2.
	old_boss.take_damage(BossScript.BOSS_MAX_HP / 2 + 5)
	check_eq(hud.get_boss_bar_phase(), 2, "Bound boss below 50% triggers Phase 2 on HUD")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE2_FILL_COLOR, "Bar fill switches to Phase 2")

	# Rebind to a fresh Phase 1 boss -> HUD resets cleanly and disconnects old boss signals.
	var fresh_boss := BossScript.new()
	fresh_boss.setup(grid, Vector2i(8, 4), BossScript.BOSS_MAX_HP)
	hud.bind_boss(fresh_boss)
	check_eq(hud.get_boss_bar_phase(), 1, "Rebinding a fresh boss resets HUD phase to 1")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "Rebinding fresh boss resets bar fill color")
	check_eq(title_label.text, "BOSS", "Rebinding fresh boss resets title label")
	check(not old_boss.phase_changed.is_connected(hud._on_boss_phase_changed), "Old boss phase_changed signal must be disconnected on rebind")

	# Old boss emitting phase_changed(2) must not affect HUD bound to fresh_boss.
	old_boss.phase_changed.emit(2)
	check_eq(hud.get_boss_bar_phase(), 1, "Old boss phase_changed must not mutate rebound HUD")

	# Binding a boss that is already in Phase 2 must sync immediately.
	var enraged_boss := BossScript.new()
	enraged_boss.setup(grid, Vector2i(6, 4), BossScript.BOSS_MAX_HP)
	enraged_boss.take_damage(BossScript.BOSS_MAX_HP / 2 + 10)
	check(enraged_boss.is_phase_two(), "Pre-damaged boss should already be in Phase 2")
	hud.bind_boss(enraged_boss)
	check_eq(hud.get_boss_bar_phase(), 2, "Binding an already Phase 2 boss must sync HUD to Phase 2")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE2_FILL_COLOR, "Already Phase 2 boss must apply Phase 2 bar fill")
	check_eq(title_label.text, "BOSS [GIAI ĐOẠN 2]", "Already Phase 2 boss must apply Phase 2 title")

	# Direct set_boss_phase(1) / set_boss_phase(2) helper support.
	hud.set_boss_phase(1)
	check_eq(hud.get_boss_bar_phase(), 1, "set_boss_phase(1) resets phase")
	hud.set_boss_phase(2)
	check_eq(hud.get_boss_bar_phase(), 2, "set_boss_phase(2) sets Phase 2")

	# Hiding clears Phase 2 styling.
	hud.hide_boss_health_bar()
	check_eq(hud.get_boss_bar_phase(), 1, "hide_boss_health_bar resets phase to 1")
	check_eq((bar.get_theme_stylebox("fill") as StyleBoxFlat).bg_color, HUD.BOSS_PHASE1_FILL_COLOR, "hide_boss_health_bar resets fill color")
	check_eq(title_label.text, "BOSS", "hide_boss_health_bar resets title label")

	old_boss.free()
	fresh_boss.free()
	enraged_boss.free()
	hud.queue_free()
	await tree.process_frame


func test_boss_diagonal_corner_walls_block_los_and_ranged_attack() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var tiles := []
	for y in 9:
		var row := []
		for x in 9:
			var is_border: bool = (x == 0 or y == 0 or x == 8 or y == 8)
			row.append(0 if is_border else 1)
		tiles.append(row)
	# Place a single wall on one orthogonal corner cell (4, 5) between (5, 5) and (4, 4).
	tiles[5][4] = 0
	var grid: DungeonGrid = GridScript.from_dungeon({
		"ok": true,
		"error": "",
		"seed": 1,
		"width": 9,
		"height": 9,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(3, 3),
		"boss_cell": Vector2i(5, 5),
	})["grid"]

	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(5, 5), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)

	var telegraphed := [false]
	boss_actor.ranged_telegraph_started.connect(func(_c: Vector2i) -> void: telegraphed[0] = true)

	check(not boss_actor._has_line_of_sight(player.cell), "Diagonal corner wall at (4, 5) must block Boss LOS to (3, 3)")
	boss_actor.step_ai(0.05)
	check(boss_actor.is_aggro(), "Boss should still aggro within BOSS_DETECTION_RANGE")
	check(not telegraphed[0] and not boss_actor.is_ranged_telegraphing(), "Boss must not start ranged telegraph when diagonal corner wall blocks LOS")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_ground_slam_telegraphs_42_ticks_and_respects_area_and_invulnerability() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 11, Vector2i(5, 5), Vector2i(7, 5))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(7, 5), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)

	var slam_telegraphs: Array = []
	var slam_impacts: Array = []
	boss_actor.ground_slam_telegraph_started.connect(func(c: Vector2i) -> void: slam_telegraphs.append(c))
	boss_actor.ground_slam_impacted.connect(
		func(c: Vector2i, hit: bool, dmg: int) -> void:
			slam_impacts.append({"center": c, "hit": hit, "damage": dmg})
	)

	# Ready slam cooldown and step 1 fixed tick at distance 2 -> begins 42-tick (0.7s) Ground Slam telegraph.
	boss_actor._slam_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_slam_telegraphing(), "Boss must start Ground Slam telegraph when within slam range")
	check_eq(slam_telegraphs, [Vector2i(5, 5)], "Ground Slam must center on player cell at telegraph start")
	check_eq(boss_actor.get_slam_telegraph_ticks_remaining(), BossScript.BOSS_SLAM_TELEGRAPH_TICKS, "42 telegraph ticks must remain when telegraph starts")

	# Step 41 telegraph ticks -> 1 tick remaining, still telegraphing, 0 damage so far.
	for _i in range(BossScript.BOSS_SLAM_TELEGRAPH_TICKS - 1):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_slam_telegraphing(), "Ground Slam must remain telegraphing through telegraph tick 41")
	check_eq(boss_actor.get_slam_telegraph_ticks_remaining(), 1, "1 tick should remain after 41 telegraph ticks")
	check(slam_impacts.is_empty(), "Ground Slam must not impact before 42 telegraph ticks")
	check_eq(player.get_current_hp(), 100, "Player takes no damage during telegraph")

	# Telegraph tick 42 (0.7s elapsed) -> slam impacts and hits player inside 3x3 zone.
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_slam_telegraphing(), "Ground Slam telegraph must end on telegraph tick 42")
	check_eq(slam_impacts.size(), 1, "Ground Slam must emit ground_slam_impacted on telegraph tick 42")
	check(slam_impacts[0]["hit"], "Player standing inside 3x3 zone must be hit")
	check_eq(slam_impacts[0]["damage"], BossScript.BOSS_SLAM_DAMAGE, "Slam must deal BOSS_SLAM_DAMAGE")
	check_eq(player.get_current_hp(), 100 - BossScript.BOSS_SLAM_DAMAGE, "Player HP must decrease by slam damage")

	# Let player i-frames expire, then move outside the 3x3 zone before impact.
	for _i in range(35):
		player.step_tick(Main.FIXED_TICK_SECONDS)
	check(not player.is_invulnerable(), "Player i-frames should expire before second slam test")

	var slam_center := Vector2i(5, 5)
	player.cell = slam_center
	player.position = grid.cell_center(slam_center)
	boss_actor.start_ground_slam(slam_center)
	player.cell = Vector2i(3, 5) # Outside 3x3 (|3 - 5| = 2)
	player.position = grid.cell_center(player.cell)
	var hp_outside_before: int = player.get_current_hp()
	for _i in range(BossScript.BOSS_SLAM_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(slam_impacts.size(), 2, "Second Ground Slam must complete after 42 ticks")
	check(not slam_impacts[1]["hit"], "Ground Slam must miss when player steps outside 3x3 zone")
	check_eq(player.get_current_hp(), hp_outside_before, "Player outside 3x3 takes 0 damage")

	# Invulnerable player inside 3x3 zone must take 0 damage.
	player.cell = Vector2i(6, 6) # Inside 3x3 around (5, 5)
	player.position = grid.cell_center(player.cell)
	player._invulnerability_timer = 1.0
	check(player.is_invulnerable(), "Player should be invulnerable during dash/i-frames")
	var hp_invuln_before: int = player.get_current_hp()
	boss_actor.start_ground_slam(slam_center)
	for _i in range(BossScript.BOSS_SLAM_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(slam_impacts.size(), 3, "Third Ground Slam must complete after 42 ticks")
	check(not slam_impacts[2]["hit"], "Ground Slam must deal 0 damage while player is invulnerable")
	check_eq(player.get_current_hp(), hp_invuln_before, "Invulnerable player HP must stay unchanged")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_room_charge_telegraphs_traverses_to_wall_and_hits_player() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 9, Vector2i(6, 4), Vector2i(2, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(2, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)

	var charge_telegraphs: Array = []
	var charge_started_dirs: Array = []
	var charge_stops: Array = []
	boss_actor.charge_telegraph_started.connect(
		func(dir: Vector2i, path: Array[Vector2i]) -> void:
			charge_telegraphs.append({"dir": dir, "path": path})
	)
	boss_actor.charge_started.connect(func(dir: Vector2i) -> void: charge_started_dirs.append(dir))
	boss_actor.charge_finished.connect(func(stop_cell: Vector2i) -> void: charge_stops.append(stop_cell))

	# Enter Phase 2 and ready charge cooldown while slam/ranged are on cooldown -> Boss initiates Across-Room Charge.
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 10.0
	boss_actor._charge_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)

	check(boss_actor.is_charge_telegraphing(), "Boss must telegraph Across-Room Charge when aligned")
	check_eq(charge_telegraphs.size(), 1, "charge_telegraph_started must emit once")
	check_eq(charge_telegraphs[0]["dir"], Vector2i.RIGHT, "Charge direction must aim toward aligned player")
	var expected_path: Array[Vector2i] = []
	for x in range(3, 14):
		expected_path.append(Vector2i(x, 4))
	check_eq(charge_telegraphs[0]["path"], expected_path, "Charge telegraph path must extend across room to wall")

	# Step through charge telegraph (0.5s = 30 ticks) -> begins charging.
	var telegraph_ticks: int = ceili(BossScript.BOSS_CHARGE_TELEGRAPH_DURATION * 60.0)
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_charge_telegraphing(), "Charge telegraph must finish")
	check(boss_actor.is_charging(), "Boss must enter charging phase after telegraph")
	check_eq(charge_started_dirs, [Vector2i.RIGHT], "charge_started must emit with charge direction")

	# Step until charge completes at the far wall (x = 13).
	var hp_before: int = player.get_current_hp()
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Boss charge must stop upon hitting wall")
	check_eq(boss_actor.get_cell(), Vector2i(13, 4), "Boss must traverse across room up to cell before wall")
	check_eq(charge_stops, [Vector2i(13, 4)], "charge_finished must emit stop cell")
	check_eq(player.get_current_hp(), hp_before - BossScript.BOSS_CHARGE_DAMAGE, "Charge must deal contact damage to player along path")

	# Second charge past an invulnerable player must deal 0 damage and still stop at wall (x = 1).
	player.cell = Vector2i(8, 4)
	player.position = grid.cell_center(player.cell)
	player._invulnerability_timer = 2.0
	var hp_invuln_before: int = player.get_current_hp()
	check(boss_actor.start_room_charge(Vector2i.LEFT), "Manual room charge left should start")
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	safety = 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check_eq(boss_actor.get_cell(), Vector2i(1, 4), "Return charge must traverse to opposite wall")
	check_eq(player.get_current_hp(), hp_invuln_before, "Charge must deal 0 damage when player is invulnerable")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_phase_two_summons_two_seeded_minions_deterministically() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_a := "user://test_boss_summon_a/%d" % Time.get_ticks_usec()
	var main_a: Main = await _spawn_main_with_config(123, Main.DEFAULT_RUN_CONFIG, records_a)

	var boss_a: Boss = main_a.boss as Boss
	var boss_room_idx: int = main_a.room_controller.room_at(boss_a.get_cell())
	var entry_a: Vector2i = _find_adjacent_walkable(main_a.dungeon_grid, boss_a.get_cell())
	main_a.player.cell = entry_a
	main_a.player.position = main_a.dungeon_grid.cell_center(entry_a)
	main_a._on_player_moved(entry_a)

	var summon_events: Array = []
	boss_a.summon_minions_requested.connect(
		func(cells: Array[Vector2i], seed_val: int) -> void:
			summon_events.append({"cells": cells, "seed": seed_val})
	)

	var threshold_dmg: int = BossScript.BOSS_MAX_HP / 2 + 1
	boss_a.take_damage(threshold_dmg, main_a.player)
	check(boss_a.is_phase_two(), "Boss must enter Phase 2 below 50% HP")
	check_eq(summon_events.size(), 1, "Phase 2 must emit summon_minions_requested once")

	var minions_a: Array = main_a.get_boss_minions()
	check_eq(minions_a.size(), 2, "Phase 2 must summon 2 minions")
	var cells_a: Array[Vector2i] = []
	var archetypes_a: Array[int] = []
	var auto_targets: Array = main_a._get_auto_target_candidates()
	for minion in minions_a:
		var m_cell: Vector2i = minion.get_cell()
		cells_a.append(m_cell)
		archetypes_a.append(int(minion._archetype))
		check_eq(main_a.room_controller.room_at(m_cell), boss_room_idx, "Summoned minion must spawn inside Boss room")
		check(main_a.dungeon_grid.is_walkable(m_cell), "Summoned minion cell must be walkable")
		check(main_a.room_controller.has_spawn_clearance(m_cell, boss_room_idx, main_a.player.cell),
			"Shaped-room minions leave the player and door approach clear")
		check(m_cell != boss_a.get_cell() and m_cell != main_a.player.cell, "Minion must not overlap Boss or Player")
		check(main_a._get_attack_target_at_cell(m_cell) == minion, "Minion must be registered in Main combat targets")
		check(auto_targets.has(minion), "Minion must be registered as a valid Player target")
	if cells_a.size() == 2:
		check(cells_a[0] != cells_a[1], "Summoned minions must occupy distinct cells")
	check_eq(main_a.room_controller.get_living_enemy_count(boss_room_idx), 3, "RoomController must track Boss + 2 minions")

	# Defeating the Boss must still unlock/clear the Boss room without soft-locking.
	var finish_res: Dictionary = main_a.combat_manager.resolve_attack(
		main_a.player,
		boss_a,
		boss_a.get_current_hp()
	)
	check(finish_res.get("ok", false), "Defeating Boss while minions exist must succeed")
	check_eq(main_a.room_controller.get_state(boss_room_idx), RoomControllerScript.State.CLEARED, "Boss defeat must clear Boss room")
	check(main_a.room_controller.get_locked_cells().is_empty(), "Boss defeat must unlock Boss room doors")

	main_a.queue_free()
	await tree.process_frame
	_remove_dir(records_a)

	# Second run with the same seed must summon identical cells and minion archetypes.
	var records_b := "user://test_boss_summon_b/%d" % Time.get_ticks_usec()
	var main_b: Main = await _spawn_main_with_config(123, Main.DEFAULT_RUN_CONFIG, records_b)
	var boss_b: Boss = main_b.boss as Boss
	var entry_b: Vector2i = _find_adjacent_walkable(main_b.dungeon_grid, boss_b.get_cell())
	main_b.player.cell = entry_b
	main_b.player.position = main_b.dungeon_grid.cell_center(entry_b)
	main_b._on_player_moved(entry_b)
	boss_b.take_damage(threshold_dmg, main_b.player)

	var minions_b: Array = main_b.get_boss_minions()
	var cells_b: Array[Vector2i] = []
	var archetypes_b: Array[int] = []
	for minion in minions_b:
		cells_b.append(minion.get_cell())
		archetypes_b.append(int(minion._archetype))
	check_eq(cells_b, cells_a, "Same seed must summon minions on identical cells")
	check_eq(archetypes_b, archetypes_a, "Same seed must summon identical minion archetypes")

	main_b.queue_free()
	await tree.process_frame
	_remove_dir(records_b)


func test_boss_phase_two_summons_only_in_its_room_when_space_is_limited() -> void:
	var boss_cell := Vector2i(3, 3)
	var free_cell := Vector2i(4, 3)
	var corridor_cell := Vector2i(5, 3)
	var other_room_cell := Vector2i(6, 3)
	var grid := _create_open_boss_test_grid(10, 7, Vector2i(2, 1), boss_cell)
	var main := Main.new()
	main.dungeon_grid = grid
	main.dungeon_renderer = DungeonRenderer.new()
	main.add_child(main.dungeon_renderer)
	main.room_controller = RoomControllerScript.new()
	var rooms := [
		{"position": boss_cell, "size": Vector2i(2, 1)},
		{"position": other_room_cell, "size": Vector2i(2, 1)},
	]
	main.room_controller.setup({"rooms": rooms, "doors": []}, grid, [0, 0])
	var boss_actor: Boss = main.spawn_boss(boss_cell, BossScript.BOSS_MAX_HP, 123)["boss"]
	var requested_cells: Array[Vector2i] = []
	boss_actor.summon_minions_requested.connect(
		func(cells: Array[Vector2i], _seed_value: int) -> void: requested_cells.append_array(cells)
	)

	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1)
	check_eq(requested_cells, [free_cell], "Boss must request only the free cell inside its room")
	var minions: Array = main.get_boss_minions()
	check_eq(minions.size(), 1, "Phase 2 must summon fewer minions when space runs out")
	check(minions.has(main._get_attack_target_at_cell(free_cell)), "Minion must occupy the free cell")

	var outside_cells: Array[Vector2i] = [corridor_cell, other_room_cell]
	boss_actor.summon_minions_requested.emit(outside_cells, 123)
	check_eq(main.get_boss_minions().size(), 1, "Main must reject spawn requests outside the Boss room")
	check_eq(main._get_attack_target_at_cell(corridor_cell), null, "Corridor must remain empty")
	check_eq(main._get_attack_target_at_cell(other_room_cell), null, "Other room must remain empty")
	check_eq(main.room_controller.get_living_enemy_count(0), 2, "Boss room must track only Boss and its in-room minion")

	boss_actor.cell = other_room_cell + Vector2i.RIGHT
	boss_actor.summon_minions_requested.emit(outside_cells, 123)
	check_eq(main.get_boss_minions().size(), 1, "Leaving the room must not change the Boss's summon room")

	main.free()


func test_boss_hp_tuned_for_40_to_90s_encounter() -> void:
	const PlayerScript := preload("res://scenes/player/player.gd")
	var baseline_dps: float = float(PlayerScript.BASE_ATTACK_DAMAGE) / PlayerScript.ATTACK_INTERVAL
	var baseline_ttk: float = float(BossScript.BOSS_MAX_HP) / baseline_dps
	check(
		baseline_ttk >= 40.0 and baseline_ttk <= 90.0,
		"Boss Max HP (%d) at baseline DPS (%.2f) should yield 40-90s TTK, got %.2fs" % [
			BossScript.BOSS_MAX_HP,
			baseline_dps,
			baseline_ttk,
		]
	)


## Every attack must leave time to see it and step out: 0.25 s to react and
## two cells of walking for the area ones, a dash for the quick melee.
func test_every_boss_attack_warns_long_enough() -> void:
	check(BossScript.BOSS_RANGED_TELEGRAPH_DURATION >= 0.5, "ranged spread, also fired at point-blank")
	check(BossScript.BOSS_SLAM_TELEGRAPH_DURATION >= 0.5, "ground slam")
	check(BossScript.BOSS_CHARGE_TELEGRAPH_DURATION >= 0.5, "room charge")
	check(BossScript.BOSS_BURST_TELEGRAPH_DURATION >= 0.5, "energy burst")
	check(BossScript.BOSS_MELEE_TELEGRAPH_TICKS >= 18, "melee")


func test_boss_room_charge_stops_before_a_cell_occupied_during_telegraph() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(10, 7, Vector2i(2, 1), Vector2i(2, 3))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var occupied: Dictionary = {}
	var occ_checker := func(c: Vector2i) -> bool: return occupied.has(c)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(2, 3), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat, occ_checker)
	boss_actor.set_fixed_tick_managed(true)

	var moved_cells: Array[Vector2i] = []
	var charge_stops: Array[Vector2i] = []
	boss_actor.moved.connect(func(_from: Vector2i, to: Vector2i) -> void: moved_cells.append(to))
	boss_actor.charge_finished.connect(func(stop_cell: Vector2i) -> void: charge_stops.append(stop_cell))

	check(boss_actor.start_room_charge(Vector2i.RIGHT), "Charge right should start")
	occupied[Vector2i(5, 3)] = true
	var telegraph_ticks: int = ceili(BossScript.BOSS_CHARGE_TELEGRAPH_DURATION * 60.0)
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)

	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Charge must finish on contact with the occupant")
	check_eq(boss_actor.get_cell(), Vector2i(4, 3), "Boss must stop on the cell before the occupant")
	check_eq(moved_cells, [Vector2i(3, 3), Vector2i(4, 3)], "Charge must never enter or pass the occupied cell")
	check_eq(charge_stops, [Vector2i(4, 3)], "Charge must emit its stop cell once")

	# An occupant entering the Boss's current cell before a wall collision still triggers settling.
	occupied.clear()
	check(boss_actor.start_room_charge(Vector2i.LEFT), "Charge left should start")
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	safety = 0
	while boss_actor.is_charging() and boss_actor.get_cell() != Vector2i(1, 3) and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	occupied[Vector2i(1, 3)] = true
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Return charge must finish at wall")
	check_eq(boss_actor.get_cell(), Vector2i(2, 3), "Boss must settle back to nearest free cell (2, 3)")
	check_eq(boss_actor.position, grid.cell_center(Vector2i(2, 3)), "Boss position must match settled cell center")
	check_eq(boss_actor._visual_world_position, boss_actor.position, "Visual world position must sync immediately on settle")
	check(not boss_actor._visual_move_active, "Visual move interpolation must deactivate on settle")

	# Pre-existing occupied cell caps telegraph path and refuses an adjacent 0-cell charge.
	occupied.clear()
	occupied[Vector2i(5, 3)] = true
	check(boss_actor.start_room_charge(Vector2i.RIGHT), "Charge right with space ahead should start")
	check_eq(
		boss_actor.get_charge_telegraph_path(),
		[Vector2i(3, 3), Vector2i(4, 3)],
		"Charge telegraph path must stop before an already-occupied cell"
	)
	occupied[Vector2i(3, 3)] = true
	check(not boss_actor.start_room_charge(Vector2i.RIGHT), "Charge right must not start when adjacent cell is occupied")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_room_charge_stays_bounded_within_room_bounds() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 9, Vector2i(6, 4), Vector2i(3, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(3, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	var room_bounds := Rect2i(2, 2, 6, 5) # x: 2..7, y: 2..6
	boss_actor.set_room_bounds(room_bounds)

	check(boss_actor.start_room_charge(Vector2i.RIGHT), "Bounded room charge should start")
	check_eq(
		boss_actor.get_charge_telegraph_path(),
		[Vector2i(4, 4), Vector2i(5, 4), Vector2i(6, 4), Vector2i(7, 4)],
		"Charge telegraph path must stop at _room_bounds edge"
	)
	var telegraph_ticks: int = ceili(BossScript.BOSS_CHARGE_TELEGRAPH_DURATION * 60.0)
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Bounded charge must finish at room boundary")
	check_eq(boss_actor.get_cell(), Vector2i(7, 4), "Boss must not charge outside _room_bounds")
	check(room_bounds.has_point(boss_actor.get_cell()), "Boss cell must remain inside _room_bounds")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_replay_cleans_up_overlapping_unregistered_minions() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_replay_minion_cleanup/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(123, Main.DEFAULT_RUN_CONFIG, records_dir)

	var boss_ref: Boss = main.boss as Boss
	var entry: Vector2i = _find_adjacent_walkable(main.dungeon_grid, boss_ref.get_cell())
	main.player.cell = entry
	main.player.position = main.dungeon_grid.cell_center(entry)
	main._on_player_moved(entry)

	boss_ref.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, main.player)
	var minions: Array = main.get_boss_minions()
	check_eq(minions.size(), 2, "Phase 2 must summon 2 minions before replay")

	# Simulate one minion temporarily missing from _combat_targets_by_cell (e.g., overlapping cell).
	if minions.size() >= 1:
		main._combat_targets_by_cell.erase(minions[0].get_cell())

	main.run_manager.end_run(false, "prepare replay")
	await tree.process_frame

	for m in minions:
		check(not is_instance_valid(m), "All Phase 2 minions must be freed on combat reset even if absent from _combat_targets_by_cell")
	check(main.get_boss_minions().is_empty(), "get_boss_minions must be empty after combat reset")

	var replay_res: Dictionary = main.replay_last_run()
	check(replay_res.get("ok", false), "replay_last_run should succeed")
	await tree.process_frame

	check(main.boss != null and is_instance_valid(main.boss), "Replayed run must spawn a fresh Boss")
	check_eq(main.boss.get_current_hp(), BossScript.BOSS_MAX_HP, "Replayed Boss must have full HP")
	check(not main.boss.is_phase_two(), "Replayed Boss must start in Phase 1")
	check(main.get_boss_minions().is_empty(), "Replayed run must start with no leftover minions")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_phase_one_only_uses_slam_and_ranged_with_45_tick_recovery() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 9, Vector2i(6, 4), Vector2i(7, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	var fired_projectiles: Array = []
	boss_actor.ranged_attack_fired.connect(func(projs: Array) -> void:
		fired_projectiles.append_array(projs)
	)

	# Adjacent in Phase 1 with slam and ranged on cooldown: must NOT melee.
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 10.0
	var hp_start: int = player.get_current_hp()
	for _i in range(25):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_melee_telegraphing(), "Phase 1 Boss must not start melee telegraph")
	check_eq(player.get_current_hp(), hp_start, "Phase 1 Boss must not deal melee damage")

	# Aligned at range 4 with slam & ranged on cooldown: must NOT room charge in Phase 1.
	player.cell = Vector2i(3, 4)
	player.position = grid.cell_center(player.cell)
	boss_actor._ranged_cooldown = 10.0
	boss_actor._charge_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_charge_telegraphing() and not boss_actor.is_charging(), "Phase 1 Boss must not room charge")

	# Phase 1 Ground Slam enters 45-tick recovery after impact.
	boss_actor.cell = Vector2i(5, 4)
	boss_actor.position = grid.cell_center(boss_actor.cell)
	boss_actor._slam_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_slam_telegraphing(), "Phase 1 Boss must trigger Ground Slam")
	for _i in range(BossScript.BOSS_SLAM_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_recovering(), "Phase 1 Slam must enter recovery")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 45, "Phase 1 Slam recovery must be 45 ticks (0.75s)")

	var cell_before_rec := boss_actor.get_cell()
	player.cell = Vector2i(1, 4)
	player.position = grid.cell_center(player.cell)
	boss_actor._ranged_cooldown = 0.0
	for _i in range(44):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_recovering(), "Boss must stay in recovery through tick 44")
	check_eq(boss_actor.get_cell(), cell_before_rec, "Boss must not move during recovery")
	check(not boss_actor.is_ranged_telegraphing(), "Boss must not start ranged attack during recovery")
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_recovering(), "Phase 1 recovery must finish on tick 45")

	# Phase 1 Ranged Spread also enters 45-tick recovery.
	player.cell = Vector2i(1, 4)
	player.position = grid.cell_center(player.cell)
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_ranged_telegraphing(), "Phase 1 Boss must trigger Ranged Spread")
	var ranged_ticks: int = ceili(BossScript.BOSS_RANGED_TELEGRAPH_DURATION * 60.0)
	for _i in range(ranged_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(boss_actor.get_recovery_ticks_remaining(), 45, "Phase 1 Ranged Spread must enter 45-tick recovery")

	for p in fired_projectiles:
		if is_instance_valid(p):
			p.free()
	boss_actor.free()
	player.free()
	combat.free()


func test_boss_phase_two_melee_telegraph_and_21_tick_recovery() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 9, Vector2i(6, 4), Vector2i(7, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(7, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)
	check(boss_actor.is_phase_two(), "Boss enters Phase 2")

	boss_actor._slam_cooldown = 10.0
	boss_actor._attack_cooldown = 0.0
	var hp_before: int = player.get_current_hp()
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_melee_telegraphing(), "Phase 2 Boss must start 18-tick Melee telegraph when adjacent")
	check_eq(boss_actor.get_melee_telegraph_ticks_remaining(), 18, "Melee telegraph starts at 18 ticks")

	for _i in range(17):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_melee_telegraphing(), "Melee telegraph stays active at tick 17")
	check_eq(player.get_current_hp(), hp_before, "No damage before tick 18")

	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_melee_telegraphing(), "Melee telegraph completes on tick 18")
	check_eq(player.get_current_hp(), hp_before - BossScript.BOSS_ATTACK_DAMAGE, "Melee deals damage on tick 18")
	check(boss_actor.is_recovering(), "Phase 2 Melee enters recovery")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Phase 2 recovery must be 21 ticks (0.35s)")

	for _i in range(21):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_recovering(), "Phase 2 recovery completes in 21 ticks")

	# Stepping away during the 18-tick telegraph avoids the melee hit, while Boss still recovers 21 ticks.
	for _i in range(60):
		player.step_tick(Main.FIXED_TICK_SECONDS)
	boss_actor._attack_cooldown = 0.0
	boss_actor._slam_cooldown = 10.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_melee_telegraphing(), "Second Phase 2 Melee telegraph starts")
	player.cell = Vector2i(4, 4)
	player.position = grid.cell_center(player.cell)
	var hp_dodge_before: int = player.get_current_hp()
	for _i in range(18):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(player.get_current_hp(), hp_dodge_before, "Dodging out of melee range avoids Phase 2 Melee damage")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Whiffed Phase 2 Melee still enters 21-tick recovery")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_charge_stuns_on_internal_obstacle_not_room_border() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(15, 9, Vector2i(2, 2), Vector2i(3, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(3, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	var room_bounds := Rect2i(2, 2, 9, 5) # x: 2..10, y: 2..6
	boss_actor.set_room_bounds(room_bounds)
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)

	# Place an internal obstacle (pillar) at (7, 4) inside room bounds.
	var pillar := Vector2i(7, 4)
	grid.set_cell_solid(pillar, true)
	var stunned_events: Array = []
	boss_actor.charge_stunned.connect(
		func(stop_c: Vector2i, obs_c: Vector2i, ticks: int) -> void:
			stunned_events.append([stop_c, obs_c, ticks])
	)

	check(boss_actor.start_room_charge(Vector2i.RIGHT), "Charge toward internal obstacle starts")
	var telegraph_ticks: int = ceili(BossScript.BOSS_CHARGE_TELEGRAPH_DURATION * 60.0)
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check_eq(boss_actor.get_cell(), Vector2i(6, 4), "Boss stops before internal obstacle")
	check(boss_actor.is_stunned(), "Hitting internal obstacle must stun Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 90, "Obstacle stun must last 90 ticks (1.5s)")
	check(not boss_actor.is_recovering(), "Stunned Boss does not double-stack recovery")
	check_eq(stunned_events, [[Vector2i(6, 4), pillar, 90]], "charge_stunned must emit once with obstacle details")

	for _i in range(89):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_stunned(), "Boss stays stunned through tick 89")
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_stunned(), "Stun ends after 90 ticks")

	# Charge left into the outer room border (x = 1, outside room_bounds): NO stun, enters 21-tick recovery.
	check(boss_actor.start_room_charge(Vector2i.LEFT), "Charge toward room border starts")
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	safety = 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check_eq(boss_actor.get_cell(), Vector2i(2, 4), "Boss stops at room border")
	check(not boss_actor.is_stunned(), "Hitting room border must NOT stun Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 0, "Stun ticks must remain 0 on border collision")
	check(boss_actor.is_recovering(), "Border charge finish must enter normal Phase 2 recovery")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Border charge recovery must be 21 ticks")
	check_eq(stunned_events.size(), 1, "charge_stunned must not emit on room border")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_ranged_spread_scales_damage_across_floors() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(11, 11, Vector2i(2, 5), Vector2i(6, 5))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)

	var expected_by_mult := [
		[1.0, 10],
		[1.25, 12],
		[1.50, 15],
	]
	for pair in expected_by_mult:
		var mult: float = pair[0]
		var expected_dmg: int = pair[1]
		var boss_actor := BossScript.new()
		boss_actor.setup(grid, Vector2i(6, 5), BossScript.BOSS_MAX_HP)
		boss_actor._damage_multiplier = mult
		boss_actor.setup_ai(player, combat)
		var spawned: Array = boss_actor._fire_ranged_spread(player, player.cell, combat)
		check_eq(spawned.size(), 3, "Ranged spread spawns 3 projectiles")
		for p in spawned:
			check_eq(p.damage, expected_dmg, "Ranged damage scales to %d at %.2fx" % [expected_dmg, mult])
			if is_instance_valid(p):
				p.free()
		boss_actor.free()

	player.free()
	combat.free()


func test_boss_room_dimensions_and_spaced_pillars() -> void:
	const RoomGridGen := preload("res://scripts/generation/room_grid_generator.gd")
	const RoomObs := preload("res://scripts/rooms/room_obstacles.gd")

	for run_seed in range(1, 51):
		var dungeon := RoomGridGen.generate_dungeon(run_seed, Main.DEFAULT_RUN_CONFIG)
		check(dungeon["ok"], "Seed %d must generate cleanly" % run_seed)
		if not dungeon["ok"]:
			continue
		var boss_room_idx: int = dungeon["boss_room"]
		var rect := Rect2i(dungeon["rooms"][boss_room_idx]["position"], dungeon["rooms"][boss_room_idx]["size"])
		check_eq(rect.size, Vector2i(15, 11), "Boss room on seed %d must be 15x11" % run_seed)
		var types := RoomTypesScript.assign_room_types(dungeon, RoomTypesScript.room_rng(run_seed))
		var obstacles := RoomObs.build(dungeon, types, RoomObs.obstacle_rng(run_seed))
		var boss_pillars: Array[Vector2i] = []
		for entry in obstacles:
			if entry["room"] == boss_room_idx and entry["kind"] == RoomObs.Kind.PILLAR:
				boss_pillars.append(entry["cell"])
		check(
			boss_pillars.size() >= 2 and boss_pillars.size() <= 4,
			"Boss room on seed %d must spawn 2-4 pillars, got %d" % [run_seed, boss_pillars.size()]
		)
		var inner := rect.grow(-2)
		for p_cell in boss_pillars:
			check(
				inner.has_point(p_cell),
				"Boss pillar %s on seed %d must sit >= 2 tiles inside border %s" % [p_cell, run_seed, rect]
			)


func test_boss_phase_two_charge_bait_behind_pillar_and_telegraph_lock() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(17, 13, Vector2i(2, 6), Vector2i(8, 4))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(8, 4), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	boss_actor.set_room_bounds(Rect2i(1, 1, 15, 11))
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)

	var pillar := Vector2i(4, 4)
	grid.set_cell_solid(pillar, true)

	# 1) Player stands directly behind pillar: Boss still triggers Room Charge LEFT and stuns on pillar.
	player.cell = Vector2i(2, 4)
	player.position = grid.cell_center(player.cell)
	boss_actor._slam_cooldown = 0.0
	boss_actor._ranged_cooldown = 0.0
	boss_actor._charge_cooldown = 0.0
	var hp_a: int = player.get_current_hp()
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_charge_telegraphing(), "Boss must trigger Room Charge when baited behind a pillar")
	check_eq(boss_actor.get_charge_direction(), Vector2i.LEFT, "Charge must lock toward the baited direction")

	var telegraph_ticks: int = BossScript.BOSS_CHARGE_TELEGRAPH_TICKS
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check_eq(boss_actor.get_cell(), Vector2i(5, 4), "Boss stops in front of pillar")
	check(boss_actor.is_stunned(), "Charging into baited pillar must stun Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 90, "Baited pillar stun lasts 90 ticks")
	check_eq(player.get_current_hp(), hp_a, "Player behind pillar takes 0 damage")

	# Clear 90-tick stun and re-place an intact pillar for the second bait check.
	for _i in range(90):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_stunned(), "Stun expires cleanly")
	grid.set_cell_solid(pillar, true)

	# 2) Player stands in front of pillar at chebyshev distance 3, triggers Charge, then steps behind/beside during telegraph.
	boss_actor.cell = Vector2i(8, 4)
	boss_actor.position = grid.cell_center(boss_actor.cell)
	boss_actor._slam_cooldown = 0.0
	boss_actor._charge_cooldown = 0.0
	player.cell = Vector2i(5, 4)
	player.position = grid.cell_center(player.cell)
	var hp_b: int = player.get_current_hp()
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_charge_telegraphing(), "Phase 2 Room Charge triggers cleanly at distance 3 in front of pillar")
	check_eq(boss_actor.get_charge_direction(), Vector2i.LEFT, "Charge direction locks LEFT at telegraph start")

	# Step 10 ticks into telegraph, then player dodges perpendicular to (5, 3) (off the charge line).
	for _i in range(10):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	player.cell = Vector2i(5, 3)
	player.position = grid.cell_center(player.cell)
	for _i in range(telegraph_ticks - 10):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(boss_actor.get_charge_direction(), Vector2i.LEFT, "Charge direction stays locked during telegraph")
	safety = 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check_eq(boss_actor.get_cell(), Vector2i(5, 4), "Locked charge continues straight into pillar")
	check(boss_actor.is_stunned(), "Locked charge hitting pillar triggers 90-tick stun")
	check_eq(boss_actor.get_stun_ticks_remaining(), 90, "Stun is 90 ticks")
	check_eq(player.get_current_hp(), hp_b, "Sidestepping player avoids charge damage")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_phase_two_free_angle_diagonal_charge_hits_pillar() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(17, 13, Vector2i(2, 5), Vector2i(1, 1))
	var room_bounds := Rect2i(1, 1, 15, 11)
	var room_origin := room_bounds.position
	var boss_cell := room_origin + Vector2i(0, 0)
	var player_cell := room_origin + Vector2i(1, 4)
	var pillar := room_origin + Vector2i(1, 6)
	grid.set_cell_solid(pillar, true)

	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, boss_cell, BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	boss_actor.set_room_bounds(room_bounds)
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)

	var stunned_events: Array = []
	boss_actor.charge_stunned.connect(
		func(stop_c: Vector2i, obs_c: Vector2i, ticks: int) -> void:
			stunned_events.append([stop_c, obs_c, ticks])
	)

	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 10.0
	boss_actor._charge_cooldown = 0.0

	var expected_vec: Vector2 = (grid.cell_center(player_cell) - grid.cell_center(boss_cell)).normalized()
	var hp_before: int = player.get_current_hp()
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_charge_telegraphing(), "Phase 2 diagonal charge must trigger at relative (0, 0) -> (1, 4)")
	check(
		boss_actor.get_charge_vector().distance_to(expected_vec) < 0.001,
		"Charge must lock free-angle unit vector toward player world position"
	)

	# Player steps aside after 10 ticks; Boss must keep locked vector (no homing).
	var telegraph_ticks: int = BossScript.BOSS_CHARGE_TELEGRAPH_TICKS
	for _i in range(10):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	player.cell = room_origin + Vector2i(4, 4)
	player.position = grid.cell_center(player.cell)
	for _i in range(telegraph_ticks - 10):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(
		boss_actor.get_charge_vector().distance_to(expected_vec) < 0.001,
		"Charge vector must stay locked after player steps aside during telegraph"
	)

	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Diagonal charge must stop cleanly upon pillar impact")
	check_eq(boss_actor.get_cell(), room_origin + Vector2i(1, 5), "Boss must snap to open cell (1, 5) before pillar (1, 6)")
	check(grid.is_walkable(boss_actor.get_cell()), "Snapped Boss cell must be walkable")
	check_eq(boss_actor.position, grid.cell_center(boss_actor.get_cell()), "Snapped Boss world position must match cell center")
	check(boss_actor.is_stunned(), "Diagonal charge into internal pillar must stun Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 90, "Internal pillar stun must last 90 ticks")
	check_eq(stunned_events, [[room_origin + Vector2i(1, 5), pillar, 90]], "charge_stunned must report pillar impact")
	check_eq(player.get_current_hp(), hp_before, "Player who stepped aside takes 0 damage")

	# Clear stun and verify diagonal charge across player deals swept damage once and recovers without stun on border.
	for _i in range(90):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_stunned(), "Stun clears after 90 ticks")
	boss_actor.cell = room_origin + Vector2i(1, 1)
	boss_actor.position = grid.cell_center(boss_actor.cell)
	player.cell = room_origin + Vector2i(5, 3)
	player.position = grid.cell_center(player.cell)
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 10.0
	boss_actor._charge_cooldown = 0.0
	var hp_sweep_before: int = player.get_current_hp()
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_charge_telegraphing(), "Second diagonal charge must start")
	for _i in range(telegraph_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	safety = 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(not boss_actor.is_charging(), "Border diagonal charge must finish")
	check(room_bounds.has_point(boss_actor.get_cell()) and grid.is_walkable(boss_actor.get_cell()), "Boss must snap inside open room cell at border")
	check(not boss_actor.is_stunned(), "Diagonal charge hitting room border must NOT stun")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Border hit enters 21-tick recovery")
	check_eq(player.get_current_hp(), hp_sweep_before - BossScript.BOSS_CHARGE_DAMAGE, "Swept charge deals damage once to player in path")

	boss_actor.free()
	player.free()
	combat.free()


func test_boss_charge_collapses_pillar_into_walkable_rubble_and_passes_through_later() -> void:
	const RoomObs := preload("res://scripts/rooms/room_obstacles.gd")

	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_collapse_pillar/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(123, Main.DEFAULT_RUN_CONFIG, records_dir)

	var boss_actor: Boss = main.boss as Boss
	var boss_room_idx: int = main.room_controller.room_at(boss_actor.get_cell())
	var pillar_entry: Dictionary = {}
	for entry in main.room_obstacles:
		if entry["room"] == boss_room_idx and entry["kind"] == RoomObs.Kind.PILLAR:
			pillar_entry = entry
			break
	check(not pillar_entry.is_empty(), "Boss room must contain an internal pillar")
	var pillar_cell: Vector2i = pillar_entry["cell"]
	var boss_room_rect: Rect2i = main.room_controller.get_room_rect(boss_room_idx)

	# Clear any other solid/occupant along the test lane so the second charge continues cleanly past collapsed rubble.
	var lane_y: int = pillar_cell.y
	var start_x: int = pillar_cell.x - 2
	if not boss_room_rect.has_point(Vector2i(start_x, lane_y)):
		start_x = pillar_cell.x + 2
	var charge_dir := Vector2i(signi(pillar_cell.x - start_x), 0)
	for entry in main.room_obstacles:
		if entry["room"] == boss_room_idx and entry["cell"].y == lane_y and entry["cell"] != pillar_cell:
			var other_cell: Vector2i = entry["cell"]
			main._obstacle_at.erase(other_cell)
			main.dungeon_grid.set_cell_solid(other_cell, false)
			entry["broken"] = true

	boss_actor.cell = Vector2i(start_x, lane_y)
	boss_actor.position = main.dungeon_grid.cell_center(boss_actor.cell)
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, main.player)
	for minion in main.get_boss_minions():
		if is_instance_valid(minion):
			minion.take_damage(99999, main.player)

	# Move player out of the Boss room lane, then charge directly into the intact pillar.
	main.player.cell = main.dungeon_grid.start_cell
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	boss_actor.set_room_bounds(boss_room_rect)
	check(not main.dungeon_grid.is_walkable(pillar_cell), "Pillar starts solid before charge impact")
	check(boss_actor._is_internal_charge_obstacle(pillar_cell), "Intact pillar counts as internal charge obstacle")

	check(boss_actor.start_room_charge(charge_dir), "Charge toward intact Boss pillar must start")
	for _i in range(BossScript.BOSS_CHARGE_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1

	check_eq(boss_actor.get_cell(), pillar_cell - charge_dir, "Boss snaps to open cell before pillar")
	check(boss_actor.is_stunned(), "Hitting intact Boss pillar stuns Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 90, "Collapsed pillar stun lasts 90 ticks (1.5s)")
	check(main.dungeon_grid.is_walkable(pillar_cell), "Collapsed pillar tile becomes walkable floor")
	check(not boss_actor._is_internal_charge_obstacle(pillar_cell), "Collapsed pillar no longer triggers internal charge obstacle")
	check(not main._obstacle_at.has(pillar_cell), "Collapsed pillar is removed from live _obstacle_at blockers")
	check(bool(pillar_entry.get("collapsed", false)), "Collapsed pillar entry keeps collapsed flag")
	var obs_node := main.dungeon_renderer.get_obstacle_node_at(pillar_cell)
	check(obs_node != null and obs_node.visible, "Collapsed pillar rubble node stays visible on the floor")
	check_eq(obs_node.z_index, -1, "Collapsed pillar rubble draws on ground layer below entities")

	# Player can walk onto the collapsed pillar and fire projectiles straight across it without obstruction.
	main.player.cell = pillar_cell - charge_dir
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	main.player.set_facing_direction(charge_dir)
	var move_res: Dictionary = main.player.try_move(charge_dir)
	check(move_res.get("ok", false) and main.player.cell == pillar_cell, "Player can step onto collapsed pillar rubble")
	main.player.cell = pillar_cell - charge_dir
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	var shot: Projectile = main.player.fire_projectile()["projectile"]
	var obstacle_hits: Array = []
	shot.hit_obstacle.connect(func(c: Vector2i) -> void: obstacle_hits.append(c))
	shot.advance(0.15)
	check(not obstacle_hits.has(pillar_cell), "Projectile passes through collapsed pillar without hitting obstacle")
	if is_instance_valid(shot):
		shot.free()

	# Clear stun, reset charge position, and charge through the collapsed pillar cell again.
	for _i in range(90):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_stunned(), "Stun finishes cleanly after 90 ticks")
	main.player.cell = main.dungeon_grid.start_cell
	main.player.position = main.dungeon_grid.cell_center(main.player.cell)
	boss_actor.cell = Vector2i(start_x, lane_y)
	boss_actor.position = main.dungeon_grid.cell_center(boss_actor.cell)
	var crossed_cells: Array[Vector2i] = []
	boss_actor.moved.connect(func(_from: Vector2i, to: Vector2i) -> void:
		crossed_cells.append(to)
	)
	check(boss_actor.start_room_charge(charge_dir), "Second charge along same lane must start")
	for _i in range(BossScript.BOSS_CHARGE_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	safety = 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1
	check(crossed_cells.has(pillar_cell), "Second charge must sweep straight through the collapsed pillar cell")
	check(not boss_actor.is_stunned(), "Passing through collapsed pillar and hitting border must NOT stun")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Border stop after collapsed pillar enters 21-tick recovery")

	# Starting a fresh run resets collapsed pillars cleanly back to solid intact obstacles.
	check(main.start_run_with_seed(123)["ok"], "Restart run with same seed")
	check(not main.dungeon_grid.is_walkable(pillar_cell), "Fresh run restores solid intact pillar")
	var reset_node := main.dungeon_renderer.get_obstacle_node_at(pillar_cell)
	check(reset_node != null and reset_node.z_index == 0 and not bool(reset_node.entry.get("collapsed", false)),
		"Fresh run rebuilds intact standing pillar node")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_boss_phase_one_ranged_spread_triggers_at_adjacent_range() -> void:
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var grid := _create_open_boss_test_grid(11, 11, Vector2i(4, 5), Vector2i(5, 5))
	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, Vector2i(5, 5), BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)

	var fired_batches: Array = []
	boss_actor.ranged_attack_fired.connect(func(projs: Array) -> void: fired_batches.append(projs))

	# Orthogonal point-blank (chebyshev == 1) with Ground Slam on cooldown triggers Ranged Spread.
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 0.0
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_phase_two(), "Boss remains in Phase 1")
	check(boss_actor.is_ranged_telegraphing(), "Phase 1 Ranged Spread must trigger at adjacent orthogonal range (chebyshev == 1)")

	var ranged_ticks: int = ceili(BossScript.BOSS_RANGED_TELEGRAPH_DURATION * 60.0)
	for _i in range(ranged_ticks):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_ranged_telegraphing(), "Point-blank Ranged Spread finishes telegraph cleanly")
	check_eq(fired_batches.size(), 1, "Point-blank Ranged Spread fires 3-way batch")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 45, "Point-blank Phase 1 Ranged Spread enters 45-tick recovery")

	for _i in range(45):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_recovering(), "Phase 1 recovery finishes after 45 ticks")

	# Diagonal adjacent (chebyshev == 1) also triggers unless LOS is blocked by corner obstacle.
	player.cell = Vector2i(4, 4)
	player.position = grid.cell_center(player.cell)
	boss_actor._slam_cooldown = 10.0
	boss_actor._ranged_cooldown = 0.0
	grid.set_cell_solid(Vector2i(4, 5), true)
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(not boss_actor.is_ranged_telegraphing(), "LOS block must prevent diagonal adjacent Ranged Spread")

	grid.set_cell_solid(Vector2i(4, 5), false)
	boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	check(boss_actor.is_ranged_telegraphing(), "Diagonal adjacent player with clear LOS triggers Phase 1 Ranged Spread")

	for batch in fired_batches:
		for p in batch:
			if is_instance_valid(p):
				p.free()
	boss_actor.free()
	player.free()
	combat.free()


func test_boss_phase_two_charge_into_octagon_bevel_wall_does_not_stun() -> void:
	const RoomGridGen := preload("res://scripts/generation/room_grid_generator.gd")
	const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
	const PlayerScript := preload("res://scenes/player/player.gd")

	var dungeon: Dictionary = {}
	var boss_rect := Rect2i()
	var bevel_wall := Vector2i(-1, -1)
	for run_seed in range(1, 100):
		var candidate := RoomGridGen.generate_dungeon(run_seed, Main.DEFAULT_RUN_CONFIG)
		if not candidate.get("ok", false):
			continue
		var boss_room_idx: int = candidate["boss_room"]
		var shapes: Array = candidate.get("room_shapes", [])
		if boss_room_idx < 0 or boss_room_idx >= shapes.size() or shapes[boss_room_idx] != "octagon":
			continue
		var rect := Rect2i(candidate["rooms"][boss_room_idx]["position"], candidate["rooms"][boss_room_idx]["size"])
		var inner_corner := rect.position + Vector2i(1, 1)
		if candidate["tiles"][inner_corner.y][inner_corner.x] == 0:
			dungeon = candidate
			boss_rect = rect
			bevel_wall = inner_corner
			break

	check(not dungeon.is_empty(), "Seeded octagon Boss room with bevel-3 inner corner wall must exist")
	if dungeon.is_empty():
		return

	var grid_res := GridScript.from_dungeon(dungeon)
	check(grid_res.get("ok", false), "Octagon Boss dungeon converts to DungeonGrid")
	var grid: DungeonGrid = grid_res["grid"]
	check(boss_rect.grow(-1).has_point(bevel_wall), "Bevel corner wall lies inside _room_bounds.grow(-1)")
	check(not grid.is_floor(bevel_wall) and not grid.is_walkable(bevel_wall), "Bevel corner tile is permanent WALL")

	var combat := CombatManagerScript.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_fixed_tick_managed(true)

	var boss_start := boss_rect.position + Vector2i(3, 3)
	player.cell = boss_rect.position + Vector2i(5, 5)
	player.position = grid.cell_center(player.cell)

	var boss_actor := BossScript.new()
	boss_actor.setup(grid, boss_start, BossScript.BOSS_MAX_HP)
	boss_actor.setup_ai(player, combat)
	boss_actor.set_fixed_tick_managed(true)
	boss_actor.set_room_bounds(boss_rect)
	boss_actor.take_damage(BossScript.BOSS_MAX_HP / 2 + 1, player)

	check(
		not boss_actor._is_internal_charge_obstacle(bevel_wall),
		"Octagon beveled wall inside _room_bounds.grow(-1) must NOT count as internal obstacle"
	)

	var stunned_events: Array = []
	boss_actor.charge_stunned.connect(
		func(stop_c: Vector2i, obs_c: Vector2i, ticks: int) -> void:
			stunned_events.append([stop_c, obs_c, ticks])
	)

	var aim_to_bevel: Vector2 = (grid.cell_center(bevel_wall) - grid.cell_center(boss_start)).normalized()
	check(boss_actor.start_room_charge(Vector2i.ZERO, aim_to_bevel), "Diagonal charge into octagon bevel wall starts")
	for _i in range(BossScript.BOSS_CHARGE_TELEGRAPH_TICKS):
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
	var safety := 0
	while boss_actor.is_charging() and safety < 120:
		boss_actor.step_tick(Main.FIXED_TICK_SECONDS)
		safety += 1

	check(not boss_actor.is_charging(), "Charge stops cleanly upon hitting octagon beveled corner wall")
	check(boss_rect.has_point(boss_actor.get_cell()) and grid.is_walkable(boss_actor.get_cell()), "Boss snaps to open floor cell inside room")
	check(not grid.is_floor(bevel_wall) and not grid.is_walkable(bevel_wall), "Beveled wall remains non-walkable WALL tile")
	check(not boss_actor.is_stunned(), "Hitting octagon beveled wall must NOT stun Boss")
	check_eq(boss_actor.get_stun_ticks_remaining(), 0, "Stun ticks must remain 0 on octagon beveled wall impact")
	check(boss_actor.is_recovering(), "Beveled wall impact must enter normal Phase 2 recovery")
	check_eq(boss_actor.get_recovery_ticks_remaining(), 21, "Beveled wall recovery must be 21 ticks")
	check_eq(stunned_events.size(), 0, "charge_stunned must not emit on octagon beveled wall")

	boss_actor.free()
	player.free()
	combat.free()
