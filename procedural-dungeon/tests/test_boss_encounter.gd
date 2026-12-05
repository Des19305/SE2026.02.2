extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const BossScript := preload("res://scenes/enemies/boss.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")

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
	check(not main._combat_targets_by_cell.values().has(main.boss), "Boss must not be registered in regular enemy registry")

	var dup_res: Dictionary = main.spawn_boss(main.boss.get_cell(), BossScript.BOSS_MAX_HP)
	check(not dup_res.get("ok", true), "Second spawn_boss must fail while boss is alive")
	check_eq(dup_res.get("error", ""), "boss_already_spawned", "Duplicate boss error")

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

	# Boss detects player, enters aggro, and attacks via CombatManager.
	var hp_before: int = main.player.get_current_hp()
	boss_ref.step_ai(0.1)
	check(boss_ref.is_aggro(), "Boss should aggro when player is within detection range")
	check(main.player.is_in_combat(), "Player should enter combat when boss aggros")
	check_eq(main.player.get_current_hp(), hp_before - BossScript.BOSS_ATTACK_DAMAGE, "Boss attack must deal BOSS_ATTACK_DAMAGE")

	# Player attacks Boss through Player/CombatManager pipeline.
	var atk_res: Dictionary = main.player.try_attack()
	check(atk_res.get("ok", false), "Player attack against boss should succeed")
	check_eq(boss_ref.get_current_hp(), BossScript.BOSS_MAX_HP - main.player.get_attack_damage(), "Boss HP should decrease after player attack")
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


func test_boss_defeat_retries_cleanly_when_end_run_fails() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_boss_end_run_retry/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(func(won: bool, reason: String) -> void: ended_events.append([won, reason]))

	var boss_ref: Node = main.boss
	var run_id: String = main.run_manager.current_run["run_id"]
	var record_path := records_dir.path_join(run_id + ".json")
	DirAccess.remove_absolute(record_path)
	DirAccess.make_dir_recursive_absolute(record_path)

	# First Boss defeat attempt fails during end_run persistence.
	boss_ref.take_damage(BossScript.BOSS_MAX_HP, main.player)
	await tree.process_frame

	check(is_instance_valid(boss_ref) and boss_ref.is_inside_tree(), "Boss must remain valid and in scene when end_run fails")
	check(main.boss == boss_ref, "Main.boss reference must stay intact when end_run fails")
	check(not main._boss_defeat_handled, "_boss_defeat_handled must remain false when end_run fails")
	check_eq(main.run_manager.current_run.get("status", ""), "in_progress", "Run must stay in_progress when end_run fails")
	check(ended_events.is_empty(), "run_ended must not emit when end_run fails")

	# Remove persistence blocker and retry Boss defeat.
	DirAccess.remove_absolute(record_path)
	main._on_boss_died(main.player)

	check(main._boss_defeat_handled, "_boss_defeat_handled must become true once end_run succeeds")
	check(main.boss == null, "Main.boss reference must be cleared after end_run succeeds")
	check_eq(ended_events, [[true, "boss defeated"]], "run_ended must emit once on successful retry")
	check_eq(main.run_manager.last_run.get("won", false), true, "last_run must record won = true")
	check_eq(main.run_manager.last_run.get("reason", ""), "boss defeated", "last_run must record boss defeated")

	# Subsequent calls must be ignored so victory never fires more than once.
	main._on_boss_died(main.player)
	check_eq(ended_events.size(), 1, "Victory must not fire more than once")

	await tree.process_frame
	check(not is_instance_valid(boss_ref), "Boss node must be freed after successful end_run")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
