extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")


func _create_grid() -> DungeonGrid:
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": 5,
		"height": 5,
		"tiles": [
			[0, 0, 0, 0, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 0, 0, 0, 0],
		],
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(3, 3),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _find_adjacent_walkable_cell(grid: DungeonGrid, origin: Vector2i) -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = origin + dir
		if grid.is_walkable(candidate):
			return candidate
	return Vector2i(-1, -1)


func test_valid_initialization_and_reinitialization_rejection() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()

	var result: Dictionary = enemy.setup(grid, Vector2i(2, 1), 35)
	check(result.get("ok", false), "valid Enemy.setup should succeed")
	check(result.get("error", "x") == "", "valid Enemy.setup should return empty error")
	check(enemy.is_initialized(), "Enemy should be marked initialized")
	check(enemy.is_alive(), "Enemy should be alive after valid initialization")
	check(enemy.grid == grid, "Enemy should store its grid reference")
	check(enemy.cell == Vector2i(2, 1), "Enemy should store its target cell")
	check(enemy.get_cell() == Vector2i(2, 1), "Enemy.get_cell() should return target cell")
	check(
		enemy.position == grid.cell_center(Vector2i(2, 1)),
		"Enemy position should match grid.cell_center(cell)"
	)
	check(enemy.get_current_hp() == 35, "Enemy current HP should match initial_hp")
	check(enemy.get_max_hp() == 35, "Enemy max HP should match initial_hp")

	var reinit: Dictionary = enemy.setup(grid, Vector2i(3, 2), 99)
	check(not reinit.get("ok", true), "re-initializing Enemy must fail")
	check(
		reinit.get("error", "") == "already_initialized",
		"re-initialization should return already_initialized"
	)
	check(enemy.cell == Vector2i(2, 1), "failed re-init must not mutate cell")
	check(enemy.get_current_hp() == 35, "failed re-init must not mutate current HP")
	check(enemy.get_max_hp() == 35, "failed re-init must not mutate max HP")

	enemy.free()


func test_invalid_initialization_fails_safely() -> void:
	var grid := _create_grid()
	var cases := [
		{"grid": null, "cell": Vector2i(1, 1), "hp": 20, "label": "null grid"},
		{"grid": grid, "cell": Vector2i(1, 1), "hp": 0, "label": "zero hp"},
		{"grid": grid, "cell": Vector2i(1, 1), "hp": -5, "label": "negative hp"},
		{"grid": grid, "cell": Vector2i(-1, 1), "hp": 20, "label": "out-of-bounds negative"},
		{"grid": grid, "cell": Vector2i(5, 5), "hp": 20, "label": "out-of-bounds positive"},
		{"grid": grid, "cell": Vector2i(0, 0), "hp": 20, "label": "non-walkable wall"},
	]

	for c in cases:
		var enemy := EnemyScript.new()
		var res: Dictionary = enemy.setup(c["grid"], c["cell"], c["hp"])
		check(not res.get("ok", true), "setup must fail for %s" % c["label"])
		check(
			not str(res.get("error", "")).is_empty(),
			"failed setup must return descriptive error for %s" % c["label"]
		)
		check(not enemy.is_initialized(), "failed setup must leave Enemy uninitialized")
		check(not enemy.is_alive(), "failed setup must not mark Enemy alive")
		check(enemy.get_current_hp() == 0, "failed setup must leave current HP at 0")
		check(enemy.get_max_hp() == 0, "failed setup must leave max HP at 0")
		check(enemy.grid == null, "failed setup must leave grid null")

		var dmg_res: Dictionary = enemy.take_damage(5)
		check(not dmg_res.get("ok", true), "uninitialized Enemy must reject take_damage")
		enemy.free()


func test_combat_manager_damage_clamping_signals_and_defeat() -> void:
	var grid := _create_grid()
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 1), 15)
	var far_enemy := EnemyScript.new()
	far_enemy.setup(grid, Vector2i(3, 1), 15)

	var hp_events: Array = []
	var died_sources: Array = []
	enemy.health_changed.connect(
		func(cur: int, mx: int) -> void: hp_events.append([cur, mx])
	)
	enemy.died.connect(func(src: Node) -> void: died_sources.append(src))

	var oob_res: Dictionary = combat.resolve_attack(player, far_enemy, 10)
	check(not oob_res.get("ok", true), "out-of-range Enemy attack must fail")
	check(oob_res.get("error", "") == "target_out_of_range", "should report target_out_of_range")
	check(far_enemy.get_current_hp() == 15, "out-of-range Enemy must not take damage")

	var zero_dmg: Dictionary = enemy.take_damage(0, player)
	var neg_dmg: Dictionary = enemy.take_damage(-4, player)
	var combat_zero: Dictionary = combat.resolve_attack(player, enemy, 0)
	check(not zero_dmg.get("ok", true), "zero damage must be rejected")
	check(not neg_dmg.get("ok", true), "negative damage must be rejected")
	check(not combat_zero.get("ok", true), "CombatManager must reject non-positive damage")
	check(enemy.get_current_hp() == 15, "invalid damage must not change HP")
	check(hp_events.is_empty(), "invalid damage must not emit health_changed")

	var hit1: Dictionary = player.try_attack(enemy, combat)
	check(hit1.get("ok", false), "adjacent Player attack on Enemy should succeed")
	check(hit1.get("damage", -1) == Player.BASE_ATTACK_DAMAGE, "damage should match Player base")
	check(enemy.get_current_hp() == 5, "Enemy HP should decrease from 15 to 5")
	check(enemy.is_alive(), "Enemy with 5 HP should still be alive")
	check(hp_events == [[5, 15]], "health_changed should emit [5, 15]")
	check(died_sources.is_empty(), "non-fatal hit must not emit died")

	player._attack_cooldown = 0.0
	var hit2: Dictionary = player.try_attack(enemy, combat)
	check(hit2.get("ok", false), "fatal attack should succeed")
	check(hit2.get("target_hp", -1) == 0, "fatal hit must clamp HP to 0")
	check(enemy.get_current_hp() == 0, "Enemy HP must be 0 after fatal hit")
	check(not enemy.is_alive(), "Enemy must not be alive at 0 HP")
	check(hp_events == [[5, 15], [0, 15]], "health_changed should emit [0, 15] on fatal hit")
	check(died_sources == [player], "died should emit once with attacker as source")

	player._attack_cooldown = 0.0
	var post_defeat_combat: Dictionary = player.try_attack(enemy, combat)
	var post_defeat_direct: Dictionary = enemy.take_damage(5, player)
	check(not post_defeat_combat.get("ok", true), "CombatManager must reject defeated Enemy")
	check(not post_defeat_direct.get("ok", true), "defeated Enemy must reject take_damage")
	check(hp_events.size() == 2, "post-defeat attempts must not emit health_changed")
	check(died_sources.size() == 1, "died must not emit more than once")

	far_enemy.free()
	enemy.free()
	player.free()
	combat.free()


func test_main_enemy_registration_defeat_cleanup_and_run_reset() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main: Main = MainScene.instantiate() as Main
	var records_dir := "user://test_enemy_actor/%d" % Time.get_ticks_usec()
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame

	var player_cell: Vector2i = main.player.cell
	var adj_cell: Vector2i = _find_adjacent_walkable_cell(main.dungeon_grid, player_cell)
	check(adj_cell != Vector2i(-1, -1), "start_cell should have an adjacent walkable cell")

	var player_cell_spawn: Dictionary = main.spawn_enemy(player_cell, 20)
	check(not player_cell_spawn.get("ok", true), "spawning on player.cell must fail")
	check(
		player_cell_spawn.get("error", "") == "cell_occupied_by_player",
		"spawning on player.cell should return cell_occupied_by_player"
	)
	check(player_cell_spawn.get("enemy") == null, "failed spawn must return null enemy")

	var bad_hp_spawn: Dictionary = main.spawn_enemy(adj_cell, 0)
	check(not bad_hp_spawn.get("ok", true), "spawning with 0 HP must fail")
	check(
		main._get_attack_target_at_cell(adj_cell) == null,
		"failed spawn must not register a target"
	)

	var oob_spawn: Dictionary = main.spawn_enemy(Vector2i(-1, -1), 20)
	check(not oob_spawn.get("ok", true), "spawning out-of-bounds must fail")

	var spawn1: Dictionary = main.spawn_enemy(adj_cell, 20)
	check(spawn1.get("ok", false), "valid spawn_enemy should succeed")
	var enemy1 := spawn1.get("enemy") as Node2D
	check(enemy1 != null and is_instance_valid(enemy1), "spawn_enemy should return Enemy")
	check(
		enemy1.get_parent() == main.dungeon_renderer,
		"spawned Enemy should be a child of dungeon_renderer"
	)
	check(
		main._get_attack_target_at_cell(adj_cell) == enemy1,
		"spawned Enemy should be registered at its cell"
	)

	var dup_spawn: Dictionary = main.spawn_enemy(adj_cell, 20)
	check(not dup_spawn.get("ok", true), "duplicate spawn on occupied cell must fail")
	check(
		dup_spawn.get("error", "") == "cell_already_occupied",
		"duplicate spawn should return cell_already_occupied"
	)

	main.player.set_facing_direction(adj_cell - player_cell)
	var hit1: Dictionary = main.player.try_attack()
	check(hit1.get("ok", false), "Player.try_attack should hit registered Enemy")
	check(enemy1.get_current_hp() == 10, "first hit should reduce Enemy HP to 10")

	main.player._attack_cooldown = 0.0
	var hit2: Dictionary = main.player.try_attack()
	check(hit2.get("ok", false), "second hit should defeat Enemy")
	check(not enemy1.is_alive(), "defeated Enemy should not be alive")
	check(
		main._get_attack_target_at_cell(adj_cell) == null,
		"defeated Enemy must be unregistered immediately"
	)
	await tree.process_frame
	check(not is_instance_valid(enemy1), "defeated Enemy should be freed")

	main.player._attack_cooldown = 0.0
	var post_defeat_swing: Dictionary = main.player.try_attack()
	check(
		post_defeat_swing.get("error", "") == "no_target",
		"attacking cleared cell should return no_target"
	)

	var spawn2: Dictionary = main.spawn_enemy(adj_cell, 25)
	check(spawn2.get("ok", false), "spawning on cleared cell should succeed")
	var enemy2 := spawn2.get("enemy") as Node2D
	var end_res: Dictionary = main.run_manager.end_run(true, "test replay")
	check(end_res.get("ok", false), "end_run before replay should succeed")
	var replay_res: Dictionary = main.replay_last_run()
	check(replay_res.get("ok", false), "replay_last_run should succeed")
	await tree.process_frame
	check(
		not is_instance_valid(enemy2),
		"run reset must free active enemies"
	)
	check(
		main._get_attack_target_at_cell(adj_cell) == null,
		"run reset must clear combat-target registry"
	)

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)
