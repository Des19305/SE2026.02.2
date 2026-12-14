extends "res://tests/test_case.gd"

const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const MainScene := preload("res://main.tscn")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const PoisonPoolScript := preload("res://scenes/enemies/poison_pool.gd")

const TEST_CONFIG_30X30 := {
	"width": 30,
	"height": 30,
	"min_rooms": 3,
	"max_rooms": 4,
	"min_room_size": 3,
	"max_room_size": 6,
}


func _create_open_grid(size: int, start_cell: Vector2i, wall_cells: Array[Vector2i] = []) -> DungeonGrid:
	var tiles := []
	for y in size:
		var row := []
		for x in size:
			var is_border: bool = (x == 0 or y == 0 or x == size - 1 or y == size - 1)
			row.append(0 if is_border else 1)
		tiles.append(row)
	for w in wall_cells:
		tiles[w.y][w.x] = 0

	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": size,
		"height": size,
		"tiles": tiles,
		"rooms": [],
		"start_cell": start_cell,
		"boss_cell": Vector2i(size - 2, size - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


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


func test_detection_boundary_and_sticky_aggro() -> void:
	var grid := _create_open_grid(30, Vector2i(2, 2))
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(8, 2), 30)  # Manhattan distance = 6 (> 5)
	enemy.setup_ai(player, combat)

	var aggro_events: Array = []
	enemy.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	enemy.step_ai(0.5)
	check(enemy.get_state() == EnemyScript.State.IDLE, "distance 6 should remain IDLE")
	check(aggro_events.is_empty(), "distance 6 must not emit aggro_entered")
	check(enemy.get_cell() == Vector2i(8, 2), "IDLE enemy must not move")

	# Move player to (3, 2): Manhattan distance = 5 (<= 5)
	player.try_move(Vector2i.RIGHT)
	enemy.step_ai(0.5)
	check(enemy.get_state() == EnemyScript.State.AGGRO, "distance 5 must transition to AGGRO")
	check(aggro_events == [enemy], "aggro_entered should emit once on transition")

	# Move player back to (2, 2): distance > 5 again, enemy must stay AGGRO (sticky)
	player.try_move(Vector2i.LEFT)
	enemy.step_ai(0.5)
	check(enemy.get_state() == EnemyScript.State.AGGRO, "AGGRO must remain sticky when player leaves range")
	check(aggro_events.size() == 1, "aggro_entered must not re-emit while already AGGRO")

	enemy.free()
	player.free()
	combat.free()


func test_grid_movement_pursuit_and_obstacle_avoidance() -> void:
	# Wall directly between enemy (6, 2) and player (2, 2) at (5, 2)
	var walls: Array[Vector2i] = [Vector2i(5, 2)]
	var grid := _create_open_grid(30, Vector2i(2, 2), walls)
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()

	var blocker := EnemyScript.new()
	blocker.setup(grid, Vector2i(6, 1), 30)  # Blocks UP detour from (6, 2)

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 2), 30)
	var occ_check := func(c: Vector2i) -> bool:
		return c == blocker.get_cell()
	enemy.setup_ai(player, combat, occ_check)

	# Distance = 4 <= 5 -> aggros immediately; LEFT=(5,2) is wall, UP=(6,1) is blocker -> must pick DOWN=(6,3)
	enemy.step_ai(0.5)
	check(enemy.is_aggro(), "enemy should aggro at distance 4")
	check(enemy.get_cell() == Vector2i(6, 3), "blocked enemy should pick valid alternative direction (6,3)")
	check(enemy.get_cell() != blocker.get_cell(), "enemy must not stack onto another enemy")

	# Cooldown prevents immediate second step
	enemy.step_ai(0.2)
	check(enemy.get_cell() == Vector2i(6, 3), "enemy must respect move interval cooldown")

	# After remaining 0.3s, enemy steps closer toward player (LEFT to 5,3)
	enemy.step_ai(0.3)
	check(enemy.get_cell() == Vector2i(5, 3), "enemy should reduce Manhattan distance around obstacle")

	# Walk enemy adjacent to player and verify it never steps onto player's tile
	for _i in 6:
		enemy.step_ai(0.5)
	var final_dist: int = absi(enemy.get_cell().x - player.cell.x) + absi(enemy.get_cell().y - player.cell.y)
	check(final_dist == 1, "enemy should stop adjacent to player without occupying player's tile")
	check(enemy.get_cell() != player.cell, "enemy must never occupy player's tile")

	enemy.free()
	blocker.free()
	player.free()
	combat.free()


func test_melee_attack_cooldown_and_combat_manager_integration() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()
	var resolved_hits: Array = []
	combat.attack_resolved.connect(
		func(attacker: Node, target: Node, dmg: int) -> void:
			resolved_hits.append([attacker, target, dmg])
	)

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)  # distance = 2
	enemy.setup_ai(player, combat)

	var initial_hp: int = player.get_current_hp()
	enemy.step_ai(0.5)  # Aggros and moves to (6, 5), now distance == 1
	check(enemy.get_cell() == Vector2i(6, 5), "enemy should step adjacent to player")
	check(player.get_current_hp() == initial_hp, "enemy should not attack on the same step it was at distance 2")

	# Now adjacent (distance == 1): should attack via CombatManager
	enemy.step_ai(0.1)
	check(player.get_current_hp() == initial_hp - EnemyScript.BASE_ATTACK_DAMAGE, "adjacent enemy must damage player")
	check(resolved_hits.size() == 1, "enemy attack must go through CombatManager.resolve_attack")

	# Cooldown enforcement: 0.5s < ATTACK_INTERVAL (1.0s)
	enemy.step_ai(0.5)
	check(player.get_current_hp() == initial_hp - EnemyScript.BASE_ATTACK_DAMAGE, "attack cooldown must block early second hit")

	# Complete cooldown
	enemy.step_ai(0.5)
	check(player.get_current_hp() == initial_hp - 2 * EnemyScript.BASE_ATTACK_DAMAGE, "enemy should attack again after cooldown")
	check(resolved_hits.size() == 2, "second hit should resolve through CombatManager")

	enemy.free()
	player.free()
	combat.free()


func test_crawler_faces_player_and_attacks_forward_tile() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(enemy.facing_direction == Vector2i.LEFT, "Crawler should face toward the Player")
	check(player.get_current_hp() == 100 - EnemyScript.BASE_ATTACK_DAMAGE,
		"Crawler should attack the Player tile in front of it")

	enemy.free()
	player.free()
	combat.free()


func _active_projectiles(parent: Node) -> Array:
	var active: Array = []
	for child in parent.get_children():
		if child is Projectile and child.is_active():
			active.append(child)
	return active


func test_spitter_shot_is_fixed_tick_from_spawn() -> void:
	var main := _create_spitter_test_main()
	main._process(Main.FIXED_TICK_SECONDS)
	var shots := _active_projectiles(main.dungeon_renderer)
	check_eq(shots.size(), 1, "Spitter should fire on the first tick")
	if shots.size() == 1:
		var shot: Projectile = shots[0]
		var spawn_position := shot.position
		shot._process(Main.FIXED_TICK_SECONDS)
		check_eq(shot.position, spawn_position, "render processing on the spawn frame must leave the shot still")
		main._process(Main.FIXED_TICK_SECONDS)
		check(shot.position != spawn_position, "the next fixed tick should move the shot")
	main.free()


func test_spitter_shot_hits_after_shooter_is_freed_at_same_tick_across_frames() -> void:
	var single_ticks := await _run_spitter_shot([1])
	for schedule in [[2], [3, 1, 4, 2]]:
		var result := await _run_spitter_shot(schedule)
		check_eq(result, single_ticks, "position and hit should match for frame schedule %s" % [schedule])


func _create_spitter_test_main() -> Main:
	var main := MainScene.instantiate() as Main
	main.auto_start_run = false
	main.process_mode = Node.PROCESS_MODE_DISABLED
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.dungeon_grid = _create_open_grid(12, Vector2i(7, 5))
	main.player.setup(main.dungeon_grid)
	main.set_tick_input(Vector2i.ZERO, false)
	var spawn := main._spawn_enemy_for_archetype(Vector2i(5, 5), 20, EnemyScript.Archetype.SPITTER)
	check(spawn.get("ok", false), "fixture should spawn a Spitter")
	return main


func _run_spitter_shot(schedule: Array) -> Dictionary:
	var main := _create_spitter_test_main()
	var enemy := main._get_attack_target_at_cell(Vector2i(5, 5)) as Enemy
	var hits: Array = []
	main.combat_manager.attack_resolved.connect(
		func(attacker: Node, target: Node, damage: int) -> void:
			if target == main.player:
				check(attacker is Projectile, "the in-flight projectile should resolve its own hit")
				hits.append([main.tick_counter, damage])
	)
	_advance_spitter_frames(main, 4, schedule)
	var shots := _active_projectiles(main.dungeon_renderer)
	check_eq(shots.size(), 1, "shot should still be in flight when the Spitter dies")
	var position_at_death: Vector2 = shots[0].position if shots.size() == 1 else Vector2.ZERO
	var initial_hp := main.player.get_current_hp()
	var death := enemy.take_damage(enemy.get_current_hp(), main.player)
	check(death.get("defeated", false), "fixture should kill the Spitter")
	var tree := main.get_tree()
	await tree.process_frame
	await tree.process_frame
	check(not is_instance_valid(enemy), "the Spitter must be freed before the shot lands")
	check(hits.is_empty(), "the shot must land after the Spitter is freed")
	_advance_spitter_frames(main, 30, schedule)
	check_eq(main.player.get_current_hp(), initial_hp - 8, "the shot should still damage the player")
	check_eq(hits.size(), 1, "CombatManager should resolve exactly one hit")
	var result := {"position_at_death": position_at_death, "hits": hits, "hp": main.player.get_current_hp()}
	main.free()
	return result


func _advance_spitter_frames(main: Main, end_tick: int, schedule: Array) -> void:
	var frame_index := 0
	while main.tick_counter < end_tick:
		var ticks := mini(schedule[frame_index % schedule.size()], end_tick - main.tick_counter)
		var delta := Main.FIXED_TICK_SECONDS * ticks
		main._process(delta)
		for shot in _active_projectiles(main.dungeon_renderer):
			shot._process(delta)
		frame_index += 1


func test_spitter_shot_hits_with_freed_shooter_and_combat_manager() -> void:
	var grid := _create_open_grid(12, Vector2i(7, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var parent := Node2D.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(5, 5), 20)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)
	enemy.step_tick(Main.FIXED_TICK_SECONDS)
	enemy.free()
	combat.free()

	var shots := _active_projectiles(parent)
	check_eq(shots.size(), 1, "the shot should outlive its shooter and combat manager")
	if shots.size() == 1:
		for tick in 30:
			shots[0].step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(player.get_current_hp(), 92, "the shot should safely apply damage directly")
	parent.free()
	player.free()


func test_spitter_keeps_square_range_and_independent_attack_speed() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()
	var parent := Node2D.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(9, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)
	check(enemy.get_attack_speed() == 0.5,
		"Spitter should retain a 0.50 AS attack speed")
	check(enemy.get_attack_interval() == 2.0,
		"0.50 AS should derive the existing 1-AS-per-second interval convention")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Spitter should aggro within detection range")
	check(enemy.get_cell() == Vector2i(8, 5),
		"Spitter should move closer on activation if outside shooting range")

	enemy.step_ai(0.6)
	check(enemy.get_cell() == Vector2i(7, 5),
		"Spitter should keep moving until it reaches square shooting range")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.SHOOTING,
		"Spitter should remain in shooting state while in range")
	check(player.get_current_hp() == 100,
		"Spitter shot must not damage the Player instantly")
	var shots: Array = _active_projectiles(parent)
	check(shots.size() == 1, "Spitter should fire one projectile within 5x5 square range")
	if shots.size() == 1:
		check(shots[0].direction == Vector2i.LEFT,
			"Spitter projectile should fly toward the Player")
		shots[0].advance(0.5)
	check(player.get_current_hp() == 92,
		"Spitter projectile should deal its balanced 8 damage when it hits")

	enemy.step_ai(1.0)
	check(_active_projectiles(parent).is_empty(),
		"Spitter should not fire before the 2.0 s attack interval elapses")

	enemy.step_ai(1.0)
	shots = _active_projectiles(parent)
	check(shots.size() == 1,
		"Spitter should shoot again after its independent interval")
	if shots.size() == 1:
		shots[0].advance(0.5)
	check(player.get_current_hp() == 84,
		"Second Spitter projectile should also deal its balanced 8 damage")

	parent.free()
	player.free()
	combat.free()


func test_spitter_projectile_can_be_dodged() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()
	var parent := Node2D.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)

	enemy.step_ai(0.1)
	var shots: Array = _active_projectiles(parent)
	check(shots.size() == 1, "Spitter should fire a projectile at an aligned Player")
	if shots.size() == 1:
		var projectile: Projectile = shots[0]
		check(projectile.speed < Projectile.SPEED,
			"Spitter projectile should be slower than the Player's")
		projectile.advance(0.1)
		check(projectile.is_active(),
			"Spitter projectile should still be in flight after 0.1s")
		player.cell = Vector2i(5, 4)
		projectile.advance(1.0)
		check(player.get_current_hp() == 100,
			"Player who stepped out of the line of fire should not be hit")
		check(not projectile.is_active(),
			"Dodged projectile should expire at the end of its range")

	parent.free()
	player.free()
	combat.free()


func test_spitter_projectile_stops_at_wall() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_invulnerability_duration(0.0)
	var combat := CombatManagerScript.new()
	var parent := Node2D.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)

	enemy.step_ai(0.1)
	var shots: Array = _active_projectiles(parent)
	check(shots.size() == 1, "Spitter should fire a projectile at an aligned Player")
	if shots.size() == 1:
		# Wall appears between the Spitter and the Player after the shot leaves.
		grid.set_cell_locked(Vector2i(6, 5), true)
		shots[0].advance(1.0)
		check(player.get_current_hp() == 100,
			"Projectile must be blocked by a locked door in its path")
		check(not shots[0].is_active(),
			"Projectile blocked by a locked door should despawn")

	parent.free()
	player.free()
	combat.free()


func test_spitter_flips_sprite_when_shooting_left() -> void:
	var grid := _create_open_grid(10, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var parent := Node2D.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(5, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)

	check(not enemy._facing_left, "Spitter should start with an unflipped sprite")
	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.SHOOTING, "Spitter should shoot in place")
	check(_active_projectiles(parent).size() == 1, "Spitter should fire a projectile to its left")
	check(enemy.facing_direction == Vector2i.LEFT, "Spitter should aim left")
	check(enemy._facing_left, "A leftward shot should flip the Spitter sprite")

	parent.free()
	player.free()
	combat.free()


func test_spitter_square_range_uses_chebyshev_distance() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 7), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)

	check(enemy.is_attack_target_in_range(player),
		"5x5 square should include the diagonal at Chebyshev distance 2")
	var outside_player: Player = PlayerScript.new()
	outside_player.setup(grid)
	outside_player.cell = Vector2i(10, 10)
	outside_player.position = grid.cell_center(outside_player.cell)
	check(not enemy.is_attack_target_in_range(outside_player),
		"5x5 square should exclude Chebyshev distance 3")

	enemy.free()
	outside_player.free()
	player.free()
	combat.free()


func test_spitter_cannot_shoot_through_walls_or_locked_doors() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5), [Vector2i(6, 5)])
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)

	check(not enemy.is_attack_target_in_range(player),
		"Spitter must not shoot through a wall")
	enemy.step_ai(0.1)
	check(player.get_current_hp() == 100,
		"Wall obstruction must prevent Spitter damage")

	var open_grid := _create_open_grid(30, Vector2i(5, 5))
	open_grid.set_cell_locked(Vector2i(6, 5), true)
	var locked_player := PlayerScript.new()
	locked_player.setup(open_grid)
	var locked_enemy := EnemyScript.new()
	locked_enemy.setup(open_grid, Vector2i(7, 5), 30)
	locked_enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	locked_enemy.setup_ai(locked_player, combat)
	check(not locked_enemy.is_attack_target_in_range(locked_player),
		"Spitter must not shoot through a locked door")

	locked_enemy.free()
	locked_player.free()
	enemy.free()
	player.free()
	combat.free()


func test_locked_door_blocks_normal_movement_rusher_and_occupancy() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_locked_door/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG,
		records_dir
	)

	var locked_door := Vector2i(-1, -1)
	for i in main.room_controller.rooms.size():
		if main.room_controller.room_doors[i].is_empty():
			continue
		locked_door = main.room_controller.room_doors[i][0]
		break
	check(locked_door != Vector2i(-1, -1),
		"room-grid fixture should provide a door")
	if locked_door != Vector2i(-1, -1):
		main.dungeon_grid.set_cell_locked(locked_door, true)
		check(main._is_cell_occupied_for_enemy(locked_door),
			"Main occupancy callback should block locked doors")
		check(not main.dungeon_grid.is_walkable(locked_door),
			"locked door must remain non-walkable")
		main.dungeon_grid.set_cell_locked(locked_door, false)

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_normal_enemy_movement_blocks_locked_door() -> void:
	var grid := _create_open_grid(30, Vector2i(2, 5))
	grid.set_cell_locked(Vector2i(7, 5), true)
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(8, 5), 30)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(enemy.get_cell() != Vector2i(7, 5),
		"normal Enemy movement must not enter a locked door")
	check(not grid.is_walkable(Vector2i(7, 5)),
		"locked door should remain unavailable to grid movement")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_telegraphs_charges_and_stuns() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should telegraph when Player is in the same row")

	enemy.step_ai(0.6)
	check(enemy.get_state() == EnemyScript.State.CHARGING,
		"Rusher should begin charging after 0.6 seconds")

	enemy.step_ai(0.1)
	enemy.step_ai(0.05)
	enemy.step_ai(0.05)
	check(player.get_current_hp() == 85,
		"Rusher charge should deal 15 damage on hitting the Player")
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should become stunned after its charge")

	enemy.step_ai(0.9)
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should remain stunned for 1 second")
	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Rusher should resume hunting after the stun ends")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_keeps_chasing_after_stun_when_player_is_far() -> void:
	var grid := _create_open_grid(20, Vector2i(3, 3))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(15, 15), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	enemy._begin_rusher_stun()
	enemy.step_ai(EnemyScript.RUSHER_STUN_DURATION)
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Stunned Rusher should return to AGGRO even with the Player out of detection range")
	var start_cell := enemy.cell
	enemy.step_ai(0.1)
	check(enemy.cell != start_cell, "Rusher should keep closing in on a distant Player")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_flips_sprite_when_charging_left() -> void:
	var grid := _create_open_grid(10, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, null)

	check(not enemy._facing_left, "Rusher should start with an unflipped sprite")
	enemy.step_ai(0.1)
	check(enemy._facing_left, "A leftward telegraph should flip the Rusher sprite")
	enemy.step_ai(EnemyScript.RUSHER_TELEGRAPH_DURATION)
	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.CHARGING, "Rusher should be charging")
	check(enemy.get_cell() == Vector2i(5, 5), "Rusher should have charged one cell left")
	check(enemy.facing_direction == Vector2i.LEFT, "Rusher should face left")
	check(enemy._facing_left, "Charging left should keep the Rusher sprite flipped")

	enemy.free()
	player.free()


func test_rusher_charge_stops_at_locked_door() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	grid.set_cell_locked(Vector2i(5, 5), true)
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should telegraph before charging")
	enemy.step_ai(0.6)
	check(enemy.get_state() == EnemyScript.State.CHARGING,
		"Rusher should enter charge after telegraph")
	enemy.step_ai(0.1)
	check(enemy.get_cell() == Vector2i(6, 5),
		"Rusher must not enter a locked door")
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should stun when blocked by a locked door")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_pursues_diagonally_aligns_and_charges() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 7))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	var aggro_events: Array = []
	enemy.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	enemy.step_ai(0.5)
	check(enemy.get_cell() == Vector2i(5, 5),
		"Rusher should pursue diagonally instead of remaining idle")
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Rusher should use AGGRO while pursuing alignment")
	check(aggro_events == [enemy],
		"Rusher should emit aggro_entered once when pursuit begins")

	for _i in 5:
		if enemy.get_cell().x == player.cell.x or enemy.get_cell().y == player.cell.y:
			break
		enemy.step_ai(0.5)
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Rusher should remain in pursuit until alignment")
	check(
		enemy.get_cell().x == player.cell.x or enemy.get_cell().y == player.cell.y,
		"Rusher should align on the Player row or column"
	)

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should telegraph after alignment")
	check(aggro_events.size() == 1,
		"Alignment should not re-emit aggro_entered")

	enemy.step_ai(0.6)
	check(
		enemy.get_state() == EnemyScript.State.CHARGING
			or enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should begin charging after the alignment telegraph")

	if enemy.get_state() == EnemyScript.State.CHARGING:
		enemy.step_ai(0.05)
	check(player.get_current_hp() == 85,
		"Aligned Rusher charge should deal 15 damage")
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Aligned Rusher charge should preserve stun behavior")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_telegraph_path_stops_at_blocked_cell() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	grid.set_cell_locked(Vector2i(4, 5), true)
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	check(enemy.get_rusher_charge_path().is_empty(),
		"Rusher should have no telegraph path before it telegraphs")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should telegraph when Player is in the same row")
	var path: Array[Vector2i] = enemy.get_rusher_charge_path()
	check(path == [Vector2i(6, 5), Vector2i(5, 5)],
		"Telegraph path should run toward the Player and stop before the locked door")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_telegraph_path_stops_before_player() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	var path: Array[Vector2i] = enemy.get_rusher_charge_path()
	check(path == [Vector2i(6, 5), Vector2i(5, 5), Vector2i(4, 5)],
		"Telegraph path should stop on the cell before the Player, not run past them")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_charge_passes_through_other_enemies_and_stops_at_wall() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	grid.set_cell_locked(Vector2i(4, 5), true)
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var occupied := func(target_cell: Vector2i) -> bool:
		return target_cell == Vector2i(6, 5) or target_cell == Vector2i(5, 5)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(8, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat, occupied)

	enemy.step_ai(0.1)
	check(enemy.get_rusher_charge_path() == [Vector2i(7, 5), Vector2i(6, 5), Vector2i(5, 5)],
		"Telegraph path should cross other entities and stop only at the locked door")
	enemy.step_ai(0.6)
	enemy.step_ai(0.1)
	enemy.step_ai(0.1)
	check(enemy.get_cell() == Vector2i(6, 5) and enemy.get_state() == EnemyScript.State.CHARGING,
		"Charge should pass through an occupied cell without stopping")

	enemy.free()
	player.free()
	combat.free()


func test_rusher_settles_on_free_cell_when_stopping_on_occupied_cell() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	grid.set_cell_locked(Vector2i(4, 5), true)
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var occupied := func(target_cell: Vector2i) -> bool:
		return target_cell == Vector2i(5, 5)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.setup_ai(player, combat, occupied)

	enemy.step_ai(0.1)
	enemy.step_ai(0.6)
	for _i in 4:
		enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should stun when it reaches the locked door")
	check(enemy.get_cell() == Vector2i(6, 5),
		"Rusher should not stay stacked on another entity after the charge ends")

	enemy.free()
	player.free()
	combat.free()


func test_exploder_warning_and_square_explosion() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var resolved_hits: Array = []
	combat.attack_resolved.connect(
		func(attacker: Node, target: Node, dmg: int) -> void:
			resolved_hits.append([attacker, target, dmg])
	)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.WARNING,
		"Exploder should begin its 1.5-second warning adjacent to the Player")

	enemy.step_ai(1.5)
	check(player.get_current_hp() == 90,
		"Exploder should deal the base 10 damage outside lost-HP scaling")
	check(resolved_hits.size() == 1,
		"Exploder damage should resolve through CombatManager")
	check(resolved_hits[0] == [enemy, player, 10],
		"Exploder CombatManager hit should report the enemy, Player, and 10 damage")
	check(not enemy.is_alive(),
		"Exploder should disappear after exploding")

	enemy.free()
	player.free()
	combat.free()


func test_exploder_chebyshev_range_and_player_iframes() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var resolved_hits: Array = []
	combat.attack_resolved.connect(
		func(attacker: Node, target: Node, dmg: int) -> void:
			resolved_hits.append([attacker, target, dmg])
	)

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 6), 30)
	enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	enemy.setup_ai(player, combat)

	check(enemy.is_attack_target_in_range(player),
		"Exploder should include a diagonal target in its 3x3 explosion radius")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.WARNING,
		"Exploder should begin warning on diagonal adjacency")

	enemy._explode(player)
	check(player.get_current_hp() == 90,
		"Exploder should deal 10 damage on the first diagonal explosion")
	check(resolved_hits.size() == 1,
		"First explosion should emit one CombatManager attack_resolved hit")

	var invulnerable_enemy := EnemyScript.new()
	invulnerable_enemy.setup(grid, Vector2i(6, 6), 30)
	invulnerable_enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	invulnerable_enemy.setup_ai(player, combat)
	invulnerable_enemy._explode(player)
	check(player.get_current_hp() == 90,
		"Repeated explosion damage during Player i-frames should be ignored")
	check(resolved_hits.size() == 1,
		"Invulnerable repeated damage should not emit attack_resolved")

	player._process(0.6)
	check(not player.is_invulnerable(),
		"Player invulnerability should expire after 0.6 seconds")

	var post_iframe_enemy := EnemyScript.new()
	post_iframe_enemy.setup(grid, Vector2i(6, 6), 30)
	post_iframe_enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	post_iframe_enemy.setup_ai(player, combat)
	post_iframe_enemy._explode(player)
	check(player.get_current_hp() == 78,
		"Explosion should deal lost-HP-scaled damage after i-frames expire")
	check(resolved_hits.size() == 2,
		"Post-iframe explosion should emit a second CombatManager attack_resolved hit")

	player.cell = Vector2i(8, 8)
	player.position = grid.cell_center(player.cell)
	check(not enemy.is_attack_target_in_range(player),
		"Exploder should exclude targets outside the 3x3 explosion radius")

	var out_of_range_enemy := EnemyScript.new()
	out_of_range_enemy.setup(grid, Vector2i(5, 5), 30)
	out_of_range_enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	out_of_range_enemy.setup_ai(player, combat)
	out_of_range_enemy._explode(player)
	check(resolved_hits.size() == 2,
		"Out-of-range explosion should not emit CombatManager attack_resolved")

	enemy.free()
	invulnerable_enemy.free()
	post_iframe_enemy.free()
	out_of_range_enemy.free()
	player.free()
	combat.free()


func test_poison_slime_does_not_resolve_zero_damage_attack() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var resolved_hits: Array = []
	combat.attack_resolved.connect(
		func(attacker: Node, target: Node, dmg: int) -> void:
			resolved_hits.append([attacker, target, dmg])
	)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.POISON_SLIME)
	enemy.setup_ai(player, combat)

	enemy.step_ai(0.1)
	check(player.get_current_hp() == 100,
		"Poison Slime should not deal melee damage")
	check(resolved_hits.is_empty(),
		"Poison Slime should not resolve a zero-damage melee attack")

	enemy.step_ai(1.0)
	check(player.get_current_hp() == 100,
		"Repeated Poison Slime melee ticks should not resolve damage")
	check(resolved_hits.is_empty(),
		"Repeated Poison Slime melee ticks should not emit attack_resolved")

	enemy.free()
	player.free()
	combat.free()


func test_poison_pool_damage_slow_leave_and_clear() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.POISON_SLIME)
	enemy.setup_ai(player, combat)

	var container := Node2D.new()
	tree.root.add_child(container)
	container.add_child(enemy)

	enemy.take_damage(30, player)
	var pool: Node = null
	for child in container.get_children():
		if child is PoisonPoolScript:
			pool = child
			break
	check(pool != null, "Poison Slime should create a pool on death")
	if pool != null:
		pool.step_tick(1.0)
		check(player.get_current_hp() == 95,
			"Poison pool should deal 5 damage after one full second")
		check(player.get_movement_speed_multiplier() == 0.7,
			"Poison pool should apply 30% movement slow")

		player.cell = Vector2i(1, 1)
		player.position = grid.cell_center(player.cell)
		pool.step_tick(0.1)
		check(player.get_movement_speed_multiplier() == 1.0,
			"Leaving the poison pool should remove poison and slow immediately")

		pool.queue_free()
	container.queue_free()
	await tree.process_frame
	player.free()
	combat.free()


func test_poison_pool_only_draws_walkable_cells() -> void:
	var walls: Array[Vector2i] = [Vector2i(6, 5), Vector2i(4, 4)]
	var grid := _create_open_grid(30, Vector2i(5, 5), walls)
	var player := PlayerScript.new()
	player.setup(grid)
	var pool := PoisonPoolScript.new()
	var result: Dictionary = pool.setup(grid, Vector2i(5, 5), player, "test_pool")
	check(result.get("ok", false), "pool setup should succeed on a walkable center")
	var cells: Array[Vector2i] = pool.get_visible_cells()
	check(cells.size() == 7, "pool should skip the 2 wall cells in its 3x3 area")
	check(not cells.has(Vector2i(6, 5)) and not cells.has(Vector2i(4, 4)),
		"pool should not cover wall cells")

	# Pool at the map edge must not cover the border walls.
	var edge_pool := PoisonPoolScript.new()
	edge_pool.setup(grid, Vector2i(1, 1), player, "test_edge_pool")
	check(edge_pool.get_visible_cells().size() == 4,
		"pool next to the border should only cover the 2x2 walkable corner")

	pool.free()
	edge_pool.free()
	player.free()


func test_run_reset_clears_poison_pool_and_slow() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_poison_reset/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var p_cell: Vector2i = main.player.cell
	var spawn_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null:
			spawn_cell = candidate
			break
	check(spawn_cell != Vector2i(-1, -1),
		"run-reset poison test should find an adjacent spawn cell")

	var spawn_result: Dictionary = main.spawn_enemy(spawn_cell, 30)
	check(spawn_result.get("ok", false),
		"Poison Slime should spawn successfully")
	var enemy: Enemy = spawn_result["enemy"]
	enemy._set_archetype(EnemyScript.Archetype.POISON_SLIME)
	enemy.take_damage(30, main.player)

	var pool: Node = null
	for child in main.dungeon_renderer.get_children():
		if child is PoisonPoolScript:
			pool = child
			break
	check(pool != null,
		"Poison Slime death should create a pool under the dungeon renderer")
	if pool != null:
		pool._process(1.0)
		check(main.player.get_movement_speed_multiplier() == 1.0,
			"Fixed-tick poison pool must not advance through legacy _process")
		pool.step_tick(1.0)
		check(main.player.get_movement_speed_multiplier() == 0.7,
			"Poison pool should slow the Player before run reset")

	var end_result: Dictionary = main.run_manager.end_run(true, "poison_reset_test")
	check(end_result.get("ok", false),
		"run end should complete successfully")
	await tree.process_frame
	check(main.player.get_movement_speed_multiplier() == 1.0,
		"Run reset should clear active poison slow")
	check(pool == null or not is_instance_valid(pool),
		"Run reset should free active poison pools")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_main_spawn_registers_enemy_with_room_and_dormant_activation() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_room_integration/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG,
		records_dir
	)

	var room_index := -1
	var spawn_cell := Vector2i(-1, -1)
	for i in main.room_controller.rooms.size():
		if main.room_types[i] != RoomTypes.Type.COMBAT:
			continue
		var rect: Rect2i = main.room_controller.get_room_rect(i)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var candidate := Vector2i(x, y)
				if main.dungeon_grid.is_walkable(candidate) \
						and candidate != main.player.cell \
						and main._get_attack_target_at_cell(candidate) == null:
					room_index = i
					spawn_cell = candidate
					break
			if room_index != -1:
				break
		if room_index != -1:
			break

	check(room_index != -1,
		"room-grid fixture should provide a combat room")
	if room_index == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var living_before: int = main.room_controller.get_living_enemy_count(room_index)
	var spawn_result: Dictionary = main.spawn_enemy(spawn_cell, 30)
	check(spawn_result.get("ok", false),
		"Room-registered Enemy spawn should succeed")
	var enemy: Enemy = spawn_result["enemy"]
	if enemy == null:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return
	check(main.room_controller.get_living_enemy_count(room_index) == living_before + 1,
		"RoomController should register the spawned Enemy")
	check(enemy.process_mode == Node.PROCESS_MODE_DISABLED,
		"room-grid Enemy should start dormant outside the entered room")
	var room_enemies: Array = main._enemies_by_room[room_index]
	for room_enemy: Enemy in room_enemies:
		check(not room_enemy.is_visible_in_tree(),
			"an unentered room should hide each Enemy sprite and HP label")

	var center: Vector2i = main.room_controller.get_room_rect(room_index).position \
		+ main.room_controller.get_room_rect(room_index).size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)
	check(enemy.process_mode == Node.PROCESS_MODE_INHERIT,
		"entering the room should activate its dormant Enemy")
	for room_enemy: Enemy in room_enemies:
		check(room_enemy.is_visible_in_tree(),
			"entering the room should reveal each Enemy sprite and HP label")

	var hp_before := enemy.get_current_hp()
	enemy.take_damage(hp_before, main.player)
	await tree.process_frame
	check(main.room_controller.get_living_enemy_count(room_index) == living_before,
		"Enemy death should decrement the correct RoomController count")
	if living_before == 0:
		check(main.room_controller.get_state(room_index) == RoomController.State.CLEARED,
			"the room should clear after its registered Enemy dies")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_combat_lifecycle_group_grace_period_and_equipment_lock() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_ai_lifecycle/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)
	main._reset_combat_state()

	# Register a sword item and put it in inventory to test EquipmentManager combat lock
	var sword := ItemDataScript.new()
	sword.id = "test_sword"
	sword.name = "Test Sword"
	sword.category = "Equipment"
	sword.item_type = "equipment"
	sword.slots_required = 1
	sword.allowed_slot_types = ["weapon"]
	sword.stackable = false
	sword.max_stack = 1
	var reg_res: Dictionary = main.register_item_definition(sword)
	check(reg_res.get("ok", false), "register_item_definition should succeed")
	var add_ok: bool = main.inventory_manager.add_item("test_sword", 1)
	check(add_ok, "add_item should succeed")

	# Find two walkable cells in Start Room: one adjacent to player, one further away
	var p_cell: Vector2i = main.player.cell
	var adj_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			adj_cell = c
			break
	check(adj_cell != Vector2i(-1, -1), "should find adjacent walkable cell")

	var far_cell := Vector2i(-1, -1)
	for y in main.dungeon_grid.height:
		for x in main.dungeon_grid.width:
			var c := Vector2i(x, y)
			var dist: int = absi(c.x - p_cell.x) + absi(c.y - p_cell.y)
			if dist > 8 and main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
				far_cell = c
				break
		if far_cell != Vector2i(-1, -1):
			break
	check(far_cell != Vector2i(-1, -1), "should find far walkable cell")

	var res_a: Dictionary = main.spawn_enemy(adj_cell, 10)
	var res_b: Dictionary = main.spawn_enemy(far_cell, 10)
	check(res_a.get("ok", false) and res_b.get("ok", false), "manual test enemies should spawn")
	var enemy_a: Enemy = res_a["enemy"]
	var enemy_b: Enemy = res_b["enemy"]

	# Before aggro: not in combat
	check(not main.player.is_in_combat(), "player should not be in combat before aggro")
	check(main.get_combat_group().is_empty(), "combat group should be empty before aggro")

	# Trigger aggro on enemy_a only
	enemy_a.step_ai(0.01)
	enemy_b.step_ai(0.01)
	check(main.player.is_in_combat(), "combat must start when first enemy aggros")
	check(main.get_combat_group() == [enemy_a], "only aggroed enemy_a should join combat group")
	check(not enemy_b.is_aggro(), "distant enemy_b must remain IDLE")

	var locked_equip: Dictionary = main.equipment_manager.equip_item("test_sword", "weapon_1")
	check(not locked_equip.get("ok", true), "equipment must be locked during combat")
	check(locked_equip.get("error", "") == "in_combat", "equipment lock should report in_combat")

	# Defeat enemy_a -> 3.0s grace period starts
	enemy_a.take_damage(10, main.player)
	check(main.get_combat_group().is_empty(), "combat group should be empty after enemy_a dies")
	check(main.is_combat_end_countdown_active(), "3-second countdown must start when last group enemy dies")
	check(main.player.is_in_combat(), "player must remain in combat during 3-second grace period")

	main.advance_combat_timer(2.0)
	check(main.player.is_in_combat(), "combat must not end before 3.0 seconds elapse")
	check(main.is_combat_end_countdown_active(), "countdown should still be active at 2.0s")

	# Aggro enemy_b mid-countdown -> cancels/resets countdown
	enemy_b.step_ai(0.01, main.player)  # still >5 away, force aggro by moving player or calling with distance<=5
	# Move enemy_b near player by placing player within 5 or using a third enemy near player
	var near_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			near_cell = c
			break
	var res_c: Dictionary = main.spawn_enemy(near_cell, 10)
	var enemy_c: Enemy = res_c["enemy"]
	enemy_c.step_ai(0.01)
	check(not main.is_combat_end_countdown_active(), "new aggro during grace period must cancel countdown")
	check(main.get_combat_group() == [enemy_c], "newly aggroed enemy must join combat group")
	check(main.player.is_in_combat(), "player must remain in combat")

	# Defeat enemy_c and complete full 3.0s grace period
	enemy_c.take_damage(10, main.player)
	check(main.is_combat_end_countdown_active(), "countdown should restart when enemy_c dies")
	main.advance_combat_timer(3.0)
	check(not main.is_combat_end_countdown_active(), "countdown should finish after 3.0s")
	check(not main.player.is_in_combat(), "combat must end after 3.0s grace period")

	var unlocked_equip: Dictionary = main.equipment_manager.equip_item("test_sword", "weapon_1")
	check(unlocked_equip.get("ok", false), "equipment must unlock after 3.0s grace period")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_target_registry_updates_on_movement_and_defeat_and_run_reset() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_ai_registry/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var p_cell: Vector2i = main.player.cell
	var spawn_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c2: Vector2i = p_cell + dir * 2
		var c1: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c2) and main.dungeon_grid.is_walkable(c1) \
				and main._get_attack_target_at_cell(c2) == null \
				and main._get_attack_target_at_cell(c1) == null:
			spawn_cell = c2
			break
	check(spawn_cell != Vector2i(-1, -1), "should find 2-step walkable line in start room")

	var res: Dictionary = main.spawn_enemy(spawn_cell, 20)
	check(res.get("ok", false), "spawn_enemy should succeed")
	var enemy: Enemy = res["enemy"]
	check(main._get_attack_target_at_cell(spawn_cell) == enemy, "registry must hold enemy at spawn cell")

	enemy.step_ai(0.5)
	var moved_cell: Vector2i = enemy.get_cell()
	check(moved_cell != spawn_cell, "enemy should move 1 step toward player")
	check(main._get_attack_target_at_cell(spawn_cell) == null, "old cell must be cleared from registry after movement")
	check(main._get_attack_target_at_cell(moved_cell) == enemy, "new cell must be registered after movement")

	enemy.take_damage(20, main.player)
	check(main._get_attack_target_at_cell(moved_cell) == null, "defeated enemy must be removed from registry immediately")
	await tree.process_frame
	check(not is_instance_valid(enemy), "defeated enemy node must be freed")

	# Test full reset on run end / replay during active combat
	var res2: Dictionary = main.spawn_enemy(spawn_cell, 20)
	var enemy2: Enemy = res2["enemy"]
	enemy2.step_ai(0.5)
	check(main.player.is_in_combat(), "combat should be active before run end")
	main.run_manager.end_run(true, "reset_test")
	check(not main.player.is_in_combat(), "run end must reset combat state")
	check(main.get_combat_group().is_empty(), "run end must clear combat group")
	check(not main.is_combat_end_countdown_active(), "run end must clear countdown")

	main.replay_last_run()
	await tree.process_frame
	check(not is_instance_valid(enemy2), "replay must free previous enemies")
	check(not main.player.is_in_combat(), "new run must start out of combat")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_seeded_enemy_type_selection() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_types/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(12345, TEST_CONFIG_30X30, records_dir)

	var rng_a := RandomNumberGenerator.new()
	rng_a.seed = 12345 + Main.SPAWN_RNG_SALT * 2
	var rng_b := RandomNumberGenerator.new()
	rng_b.seed = 12345 + Main.SPAWN_RNG_SALT * 2
	var sequence_a: Array = []
	var sequence_b: Array = []
	for i in 100:
		sequence_a.append(main._roll_enemy_archetype(rng_a))
		sequence_b.append(main._roll_enemy_archetype(rng_b))
	check(sequence_a == sequence_b,
		"identical seed and archetype stream should produce identical type sequences")

	check(main._get_archetype_initial_hp(EnemyScript.Archetype.SPITTER) == 20,
		"Spitter should use the balanced HP baseline")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.RUSHER) == 20,
		"Rusher should use the balanced HP baseline")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.POISON_SLIME) == 20,
		"Poison Slime should use approved HP 20")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.EXPLODER) == 20,
		"Exploder should use approved HP 20")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.CRAWLER, true) == 37,
		"Boss-adjacent Crawler HP should use the approved 25% floor scaling")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.RUSHER, true) == 25,
		"Boss-adjacent Rusher HP should use the approved 25% floor scaling")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_archetype_stats_apply_damage_and_move_speed() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var expected_move_intervals := {
		EnemyScript.Archetype.CRAWLER: 0.5,
		EnemyScript.Archetype.SPITTER: 0.6,
		EnemyScript.Archetype.RUSHER: 0.4,
		EnemyScript.Archetype.POISON_SLIME: 0.8,
		EnemyScript.Archetype.EXPLODER: 0.4,
	}
	var expected_damage := {
		EnemyScript.Archetype.CRAWLER: 10,
		EnemyScript.Archetype.SPITTER: 8,
		EnemyScript.Archetype.RUSHER: 15,
		EnemyScript.Archetype.POISON_SLIME: 0,
		EnemyScript.Archetype.EXPLODER: 0,
	}
	for archetype in expected_move_intervals:
		var enemy := EnemyScript.new()
		enemy.setup(grid, Vector2i(9, 9), EnemyScript.get_archetype_base_hp(archetype))
		enemy._set_archetype(archetype)
		check_eq(enemy._move_interval, expected_move_intervals[archetype],
			"archetype %d should use its balanced move interval" % archetype)
		check_eq(enemy.get_attack_damage(), expected_damage[archetype],
			"archetype %d should use its balanced attack damage" % archetype)
		enemy.free()


func test_deterministic_enemy_spawning() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var seed_val := 12345
	var spawn_config: Dictionary = Main.STARTUP_RUN_CONFIG
	var baseline_dungeon: Dictionary = DungeonGenerator.generate_dungeon(seed_val, spawn_config)
	check(baseline_dungeon.get("ok", false), "baseline dungeon should generate")

	var records_dir_1 := "user://test_enemy_spawn_1/%d" % Time.get_ticks_usec()
	var main_1: Main = await _spawn_main_with_config(seed_val, spawn_config, records_dir_1)

	var positions_1: Array[Vector2i] = []
	var seen_1: Dictionary = {}
	var start_rect := Rect2i()
	var boss_rect := Rect2i()
	for r in baseline_dungeon["rooms"]:
		var rect := Rect2i(r["position"], r["size"])
		if rect.has_point(baseline_dungeon["start_cell"]):
			start_rect = rect
		if rect.has_point(baseline_dungeon["boss_cell"]):
			boss_rect = rect

	for cell_key in main_1._combat_targets_by_cell:
		var c: Vector2i = cell_key
		positions_1.append(c)
		check(main_1.dungeon_grid.is_walkable(c), "spawned enemy must be on walkable tile")
		check(c != main_1.player.cell, "spawned enemy must not overlap player")
		check(not seen_1.has(c), "spawned enemies must not overlap each other")
		seen_1[c] = true
		check(not start_rect.has_point(c), "start room must have no spawned enemies")
		check(not boss_rect.has_point(c), "boss room must have no spawned enemies")

	positions_1.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	check(positions_1.size() > 0, "valid non-start/non-boss rooms should spawn enemies")

	# Verify per-room counts match 2-3 (Small), 3-4 (Medium), 4-5 (Large)
	var room_types: Array = RoomTypes.assign_room_types(baseline_dungeon, RoomTypes.room_rng(seed_val))
	for room_index in baseline_dungeon["rooms"].size():
		var r: Dictionary = baseline_dungeon["rooms"][room_index]
		var rect := Rect2i(r["position"], r["size"])
		if rect == start_rect or rect == boss_rect:
			continue
		var count_in_room := 0
		if room_types[room_index] == RoomTypes.Type.TREASURE:
			for c in positions_1:
				if rect.has_point(c):
					count_in_room += 1
			check_eq(count_in_room, 0, "treasure room must have no spawned enemies")
			continue
		for c in positions_1:
			if rect.has_point(c):
				count_in_room += 1
		var area: int = rect.size.x * rect.size.y
		if area <= 36:
			check(count_in_room >= 2 and count_in_room <= 3, "Small room must spawn 2-3 enemies, got %d" % count_in_room)
		elif area <= 64:
			check(count_in_room >= 3 and count_in_room <= 4, "Medium room must spawn 3-4 enemies, got %d" % count_in_room)
		else:
			check(count_in_room >= 4 and count_in_room <= 5, "Large room must spawn 4-5 enemies, got %d" % count_in_room)

	# Second run with same seed must produce identical spawn positions
	var records_dir_2 := "user://test_enemy_spawn_2/%d" % Time.get_ticks_usec()
	var main_2: Main = await _spawn_main_with_config(seed_val, spawn_config, records_dir_2)
	var positions_2: Array[Vector2i] = []
	for cell_key in main_2._combat_targets_by_cell:
		positions_2.append(cell_key)
	positions_2.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.y < b.y or (a.y == b.y and a.x < b.x))
	check(positions_1 == positions_2, "same seed must produce identical enemy spawn positions")

	# Verify DungeonGenerator output itself is unperturbed
	var after_dungeon: Dictionary = DungeonGenerator.generate_dungeon(seed_val, spawn_config)
	check(baseline_dungeon["tiles"] == after_dungeon["tiles"], "dungeon generation must not be perturbed")

	main_1.queue_free()
	main_2.queue_free()
	await tree.process_frame
	_remove_dir(records_dir_1)
	_remove_dir(records_dir_2)


func test_tree_exiting_cleans_registry_and_combat_group_without_death() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_tree_exit/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var p_cell: Vector2i = main.player.cell
	var adj_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			adj_cell = c
			break
	check(adj_cell != Vector2i(-1, -1), "should find adjacent walkable cell")

	var res: Dictionary = main.spawn_enemy(adj_cell, 20)
	check(res.get("ok", false), "spawn_enemy should succeed")
	var enemy: Enemy = res["enemy"]
	enemy.step_ai(0.01)
	check(main.player.is_in_combat(), "player should be in combat after aggro")
	check(main.get_combat_group() == [enemy], "combat group should contain enemy")

	# Free enemy directly without emitting died
	enemy.queue_free()
	await tree.process_frame
	check(main._get_attack_target_at_cell(adj_cell) == null, "tree_exiting must clear target registry")
	check(main.get_combat_group().is_empty(), "tree_exiting must remove enemy from combat group")
	check(main.is_combat_end_countdown_active(), "combat-end grace countdown must start when last group enemy exits tree")

	main.advance_combat_timer(3.0)
	check(not main.player.is_in_combat(), "combat must end after 3.0s grace period")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_simultaneous_detection_on_spawn_via_process_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_spawn_aggro/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var p_cell: Vector2i = main.player.cell
	var near_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			near_cell = c
			break
	check(near_cell != Vector2i(-1, -1), "should find adjacent walkable cell")

	var res: Dictionary = main.spawn_enemy(near_cell, 20)
	check(res.get("ok", false), "spawn_enemy should succeed")
	var enemy: Enemy = res["enemy"]

	# Run exactly one fixed tick. A single headless process_frame can have a
	# delta below FIXED_TICK_SECONDS, in which case no tick runs at all.
	main.step_fixed_tick()
	check(enemy.is_aggro(), "enemy spawned within range <= 5 should aggro on the first fixed tick")
	check(main.get_combat_group().has(enemy), "Main must receive aggro_entered and add enemy to combat group")
	check(main.player.is_in_combat(), "player must enter combat when nearby spawned enemy aggros")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_ranged_damage_triggers_aggro_beyond_detection_range() -> void:
	var grid := _create_open_grid(30, Vector2i(2, 2))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(10, 2), 30)  # Manhattan distance = 8 (> DETECTION_RANGE = 5)
	enemy.setup_ai(player, combat)

	var aggro_events: Array = []
	enemy.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	enemy.step_ai(0.5)
	check(enemy.get_state() == EnemyScript.State.IDLE, "distance 8 should start IDLE")
	check(aggro_events.is_empty(), "distance 8 must not emit aggro_entered before damage")

	var dmg_res: Dictionary = enemy.take_damage(5, player)
	check(dmg_res.get("ok", false), "ranged damage should succeed")
	check(enemy.get_state() == EnemyScript.State.AGGRO, "surviving ranged damage while IDLE must transition to AGGRO")
	check(enemy.is_aggro(), "is_aggro() should be true after taking ranged damage")
	check(aggro_events == [enemy], "aggro_entered should emit once when damaged from range")

	enemy.step_ai(0.5)
	check(enemy.get_cell().x < 10, "aggroed enemy must pursue player even from 8 cells away")
	check_eq(aggro_events.size(), 1, "aggro_entered must not re-emit on subsequent AI step")

	# Lethal hit on an IDLE enemy must transition to DEAD without emitting aggro_entered.
	var lethal_enemy := EnemyScript.new()
	lethal_enemy.setup(grid, Vector2i(9, 2), 10)
	lethal_enemy.setup_ai(player, combat)
	var lethal_aggro: Array = []
	lethal_enemy.aggro_entered.connect(func(e: Node) -> void: lethal_aggro.append(e))
	var lethal_res: Dictionary = lethal_enemy.take_damage(10, player)
	check(lethal_res.get("defeated", false), "lethal hit should defeat enemy")
	check(lethal_enemy.get_state() == EnemyScript.State.DEAD, "lethal hit must leave enemy DEAD")
	check(lethal_aggro.is_empty(), "lethal hit must not emit aggro_entered")

	lethal_enemy.free()
	enemy.free()
	player.free()
	combat.free()


func test_rusher_off_axis_ranged_damage_emits_aggro_once() -> void:
	var grid := _create_open_grid(30, Vector2i(2, 2))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()

	var rusher := EnemyScript.new()
	rusher.setup(grid, Vector2i(8, 4), 10)  # Off-axis (dx=-6, dy=-2), Manhattan distance = 8
	rusher._set_archetype(EnemyScript.Archetype.RUSHER)
	rusher.setup_ai(player, combat)

	var aggro_events: Array = []
	rusher.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	rusher.step_ai(0.5)
	check(rusher.get_state() == EnemyScript.State.IDLE, "off-axis Rusher should start IDLE")
	check_eq(aggro_events.size(), 0, "off-axis IDLE Rusher must not emit aggro_entered")

	var dmg_res: Dictionary = rusher.take_damage(1, player)
	check(dmg_res.get("ok", false), "ranged damage on Rusher should succeed")
	check(rusher.get_state() == EnemyScript.State.AGGRO, "surviving ranged damage must transition Rusher to AGGRO")
	check_eq(aggro_events.size(), 1, "ranged damage must emit aggro_entered exactly once")

	var reached_telegraph := false
	for _i in 12:
		rusher.step_ai(0.5)
		check(rusher.get_state() != EnemyScript.State.IDLE, "AGGRO Rusher must never drop back to IDLE while aligning")
		check_eq(aggro_events.size(), 1, "aggro_entered must remain strictly 1 during off-axis pursuit and alignment")
		if rusher.get_state() == EnemyScript.State.TELEGRAPH:
			reached_telegraph = true
			break

	check(reached_telegraph, "AGGRO Rusher should align with player and enter TELEGRAPH")
	check_eq(aggro_events.size(), 1, "total aggro_entered emissions must remain strictly 1")

	rusher.free()
	player.free()
	combat.free()


func test_smooth_enemy_movement_keeps_cell_and_position_tick_driven() -> void:
	var grid := _create_open_grid(20, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(2, 5)
	player.position = grid.cell_center(player.cell)
	var combat := CombatManagerScript.new()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 30)
	enemy.setup_ai(player, combat)

	var initial_visual_world: Vector2 = enemy._visual_world_position
	enemy.step_ai(0.5)
	check(enemy.get_cell() == Vector2i(5, 5),
		"Enemy gameplay cell should advance exactly one tick-driven step")
	check(enemy.position == grid.cell_center(Vector2i(5, 5)),
		"Enemy gameplay position should snap to the tick's new cell")
	check(enemy._visual_world_position == initial_visual_world,
		"Enemy rendered visual world position should remain at the previous visual position before interpolation")
	check(enemy._visual_move_active,
		"Enemy should have an active visual-only interpolation")

	enemy._update_visual_move(EnemyScript.MOVE_INTERVAL)
	check(not enemy._visual_move_active,
		"Enemy visual interpolation should finish after the existing move duration")
	check(enemy._visual_world_position == enemy.position,
		"Enemy rendered visual position should finish at the gameplay cell center")

	enemy.free()
	player.free()
	combat.free()


func test_enemy_health_bar_offset_tracks_visual_movement_and_bobbing() -> void:
	var grid := _create_open_grid(20, Vector2i(3, 5))
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(5, 5), 30)

	enemy.position = grid.cell_center(Vector2i(4, 5))
	enemy._visual_world_position = grid.cell_center(Vector2i(5, 5))
	enemy._visual_move_active = true
	enemy._visual_bob_time = 0.125

	var visual_offset: Vector2 = enemy._get_visual_health_bar_offset()
	var bob_offset: float = enemy._get_visual_bob_offset()
	check(visual_offset.x == 32.0,
		"Health bar should follow horizontal visual interpolation")
	check(absf(bob_offset) > 0.1,
		"Bobbing should produce a non-zero vertical visual offset")
	check(absf(visual_offset.y - bob_offset) < 0.01,
		"Health bar should follow vertical movement bobbing")

	enemy._update_visual_sprite()
	var sprite_draw_size: Vector2 = enemy._visual_sprite.region_rect.size * enemy._visual_sprite.scale
	var sprite_base_y: float = (
		float(GridScript.CELL_SIZE) * 0.45 - sprite_draw_size.y * 0.5
	)
	var movement_relative_y: float = (
		enemy._visual_world_position - enemy.position
	).y
	var sprite_extra_y: float = (
		enemy._visual_sprite.position.y - sprite_base_y - movement_relative_y
	)
	check(absf(sprite_extra_y - bob_offset) < 0.01,
		"Enemy sprite should apply the bob offset exactly once")

	var actual_rendered: Vector2 = enemy._get_rendered_movement_world_position()
	var retarget_target: Vector2 = grid.cell_center(Vector2i(6, 5))
	enemy._start_visual_move(actual_rendered, retarget_target, 0.5)
	check(enemy._visual_move_from + Vector2(0.0, enemy._get_visual_bob_offset()) == actual_rendered,
		"Enemy retargeting should start from the actual rendered position including bob")

	enemy.position = grid.cell_center(Vector2i(7, 5))
	enemy._sync_visual_position_after_external_reset()
	check(not enemy._visual_move_active,
		"Enemy external reset should clear active visual interpolation")
	check(enemy._visual_world_position == enemy.position,
		"Enemy external reset should snap visual world position")

	enemy.free()


func test_room_lock_aggro_handles_idle_aggro_charging_and_stunned() -> void:
	var grid := _create_open_grid(20, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()

	var idle_enemy := EnemyScript.new()
	idle_enemy.setup(grid, Vector2i(8, 5), 30)
	idle_enemy.setup_ai(player, combat)
	idle_enemy.set_room_lock_aggro(true, false)
	check(idle_enemy.get_state() == EnemyScript.State.IDLE,
		"Room lock outside the Player room must not aggro an enemy")
	idle_enemy.set_room_lock_aggro(true, true)
	check(idle_enemy.get_state() == EnemyScript.State.AGGRO,
		"Room lock with the Player inside must transition IDLE to AGGRO")

	var aggro_enemy := EnemyScript.new()
	aggro_enemy.setup(grid, Vector2i(9, 5), 30)
	aggro_enemy.setup_ai(player, combat)
	aggro_enemy.set_room_lock_aggro(true, true)
	aggro_enemy.set_room_lock_aggro(true, true)
	check(aggro_enemy.get_state() == EnemyScript.State.AGGRO,
		"Room-lock re-evaluation must leave AGGRO unchanged")

	var rusher := EnemyScript.new()
	rusher.setup(grid, Vector2i(6, 5), 30)
	rusher._set_archetype(EnemyScript.Archetype.RUSHER)
	rusher.setup_ai(player, combat)
	rusher.set_room_lock_aggro(true, true)
	rusher.step_ai(0.1)
	check(rusher.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should enter TELEGRAPH normally")
	rusher.set_room_lock_aggro(true, true)
	check(rusher.get_state() == EnemyScript.State.TELEGRAPH,
		"Room-lock re-evaluation must not reset TELEGRAPH")
	rusher.step_ai(EnemyScript.RUSHER_TELEGRAPH_DURATION)
	check(rusher.get_state() == EnemyScript.State.CHARGING,
		"Rusher should continue into CHARGING")
	rusher.set_room_lock_aggro(true, true)
	check(rusher.get_state() == EnemyScript.State.CHARGING,
		"Room-lock re-evaluation must not interrupt CHARGING")

	rusher._begin_rusher_stun()
	rusher.set_room_lock_aggro(true, true)
	check(rusher.get_state() == EnemyScript.State.STUNNED,
		"Room-lock re-evaluation must not interrupt STUNNED")
	rusher.step_ai(EnemyScript.RUSHER_STUN_DURATION)
	check(rusher.get_state() == EnemyScript.State.AGGRO,
		"Rusher should become AGGRO after stun when lock and Player presence remain")

	idle_enemy.free()
	aggro_enemy.free()
	rusher.free()
	player.free()
	combat.free()


func test_main_room_lock_reevaluates_player_entry_and_exit() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_room_lock_entry/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG,
		records_dir
	)

	var room_index: int = -1
	for i in main.room_controller.rooms.size():
		if main.room_types[i] != RoomTypes.Type.COMBAT:
			continue
		if not main.room_controller.room_doors[i].is_empty():
			room_index = i
			break

	check(room_index != -1,
		"room-grid fixture should provide a combat room")
	if room_index == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var door: Vector2i = main.room_controller.room_doors[room_index][0]
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	var inside_cell := Vector2i(-1, -1)
	var outside_cell := Vector2i(-1, -1)
	for direction in [Vector2i.UP, Vector2i.DOWN, Vector2i.LEFT, Vector2i.RIGHT]:
		var candidate: Vector2i = door + direction
		if main.dungeon_grid.is_walkable(candidate):
			if rect.has_point(candidate):
				inside_cell = candidate
			elif main.room_controller.room_at(candidate) != room_index \
					and not main.room_controller.is_door(candidate):
				# Corridor doors are several tiles wide: step out, not sideways.
				outside_cell = candidate

	check(inside_cell != Vector2i(-1, -1) and outside_cell != Vector2i(-1, -1),
		"room-lock fixture should find door-adjacent cells: room=%d door=%s rect=%s inside=%s outside=%s" % [
			room_index,
			str(door),
			str(rect),
			str(inside_cell),
			str(outside_cell),
		])
	if inside_cell == Vector2i(-1, -1) or outside_cell == Vector2i(-1, -1):
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	main.player.cell = outside_cell
	main.player.position = main.dungeon_grid.cell_center(outside_cell)
	main.player._cooldown = 0.0

	var enemy_cell := Vector2i(-1, -1)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var candidate := Vector2i(x, y)
			if candidate != inside_cell \
					and main.dungeon_grid.is_walkable(candidate) \
					and main._get_attack_target_at_cell(candidate) == null:
				enemy_cell = candidate
				break
		if enemy_cell != Vector2i(-1, -1):
			break
	check(enemy_cell != Vector2i(-1, -1),
		"Room-lock fixture should find a walkable room cell separate from inside_cell")

	var enemy_result: Dictionary = main._spawn_enemy_for_archetype(
		enemy_cell,
		30,
		EnemyScript.Archetype.CRAWLER,
		room_index
	)
	check(enemy_result.get("ok", false),
		"Room-lock integration enemy should spawn")
	var enemy: Enemy = enemy_result["enemy"]

	var outside_direction: Vector2i = door - outside_cell
	check(main.player.try_move(outside_direction, true)["ok"],
		"Player should move from outside to the unlocked door")
	check(main.player.try_move(inside_cell - door, true)["ok"],
		"Player should move from the door into the combat room")
	check(main.room_controller.get_state(room_index) == RoomController.State.IN_COMBAT,
		"Normal room entry should lock the combat room")
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Enemy should aggro when the room locks with the Player already inside")

	main.dungeon_grid.set_cell_locked(door, false)
	check(main.player.try_move(door - inside_cell, true)["ok"],
		"Player should move from the locked room back to its door")
	check(main.player.try_move(outside_cell - door, true)["ok"],
		"Player should move outside the combat room through the normal movement callback")

	var other_room_index: int = -1
	var other_enemy_cell := Vector2i(-1, -1)
	for i in main.room_controller.rooms.size():
		if i == room_index or main.room_types[i] != RoomTypes.Type.COMBAT:
			continue
		var other_rect: Rect2i = main.room_controller.get_room_rect(i)
		for y in range(other_rect.position.y, other_rect.end.y):
			for x in range(other_rect.position.x, other_rect.end.x):
				var candidate := Vector2i(x, y)
				if main.dungeon_grid.is_walkable(candidate) \
						and candidate != main.player.cell \
						and main._get_attack_target_at_cell(candidate) == null:
					other_room_index = i
					other_enemy_cell = candidate
					break
			if other_room_index != -1:
				break
		if other_room_index != -1:
			break

	var other_enemy: Enemy = null
	if other_room_index != -1:
		var other_result: Dictionary = main._spawn_enemy_for_archetype(
			other_enemy_cell,
			30,
			EnemyScript.Archetype.CRAWLER,
			other_room_index
		)
		if other_result.get("ok", false):
			other_enemy = other_result["enemy"]

	var idle_enemy: Enemy = null
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var candidate := Vector2i(x, y)
			if main.dungeon_grid.is_walkable(candidate) \
					and candidate != main.player.cell \
					and main._get_attack_target_at_cell(candidate) == null:
				var idle_result: Dictionary = main._spawn_enemy_for_archetype(
					candidate,
					30,
					EnemyScript.Archetype.CRAWLER,
					room_index
				)
				if idle_result.get("ok", false):
					idle_enemy = idle_result["enemy"]
					break
		if idle_enemy != null:
			break

	check(idle_enemy != null,
		"Test should spawn an eligible IDLE enemy in the locked room")
	if idle_enemy != null:
		check(idle_enemy.get_state() == EnemyScript.State.IDLE,
			"Locked-room IDLE enemy must not be forced to AGGRO while the Player is outside")
	check(other_enemy == null or other_enemy.get_state() == EnemyScript.State.IDLE,
		"Enemy in another room must not be affected by the first room's lock")

	check(main.player.try_move(door - outside_cell, true)["ok"],
		"Player should move back to the unlocked door")
	check(main.player.try_move(inside_cell - door, true)["ok"],
		"Player should re-enter the locked combat room through normal movement")
	if idle_enemy != null:
		check(idle_enemy.get_state() == EnemyScript.State.AGGRO,
			"Eligible IDLE enemy should enter AGGRO when the Player re-enters")
	check(other_enemy == null or other_enemy.get_state() == EnemyScript.State.IDLE,
		"Other-room enemy must remain unchanged after Player re-entry")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_player_blocked_from_stepping_onto_living_enemy_until_dead() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_player_enemy_block/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var p_cell: Vector2i = main.player.cell
	var move_dir := Vector2i.ZERO
	var adj_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			move_dir = dir
			adj_cell = c
			break
	check(adj_cell != Vector2i(-1, -1), "should find adjacent walkable cell for enemy")

	var res: Dictionary = main.spawn_enemy(adj_cell, 20)
	check(res.get("ok", false), "spawn_enemy should succeed")
	var enemy: Enemy = res["enemy"]

	check(main._is_cell_blocked_for_player(adj_cell), "living enemy cell must be blocked for player")
	var blocked_move: Dictionary = main.player.try_move(move_dir)
	check(not blocked_move.get("ok", true), "player must not step onto living enemy cell")
	check(main.player.cell == p_cell, "player cell must stay unchanged when blocked by enemy")
	check(main.player.facing_direction == move_dir, "player facing_direction must still update when blocked by enemy")

	enemy.take_damage(20)
	check(not main._is_cell_blocked_for_player(adj_cell), "dead enemy cell must not block player movement")
	var unblocked_move: Dictionary = main.player.try_move(move_dir)
	check(unblocked_move.get("ok", false), "player should step onto cell once enemy is dead")
	check(main.player.cell == adj_cell, "player should move to formerly occupied enemy cell")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_rusher_charge_smooths_only_the_visual_transform() -> void:
	var grid := _create_open_grid(20, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var combat := CombatManagerScript.new()
	var rusher := EnemyScript.new()
	rusher.setup(grid, Vector2i(6, 5), 30)
	rusher._set_archetype(EnemyScript.Archetype.RUSHER)
	rusher.setup_ai(player, combat)

	rusher.step_ai(0.1)
	check(rusher.get_state() == EnemyScript.State.TELEGRAPH,
		"Rusher should enter telegraph before charge")
	rusher.step_ai(EnemyScript.RUSHER_TELEGRAPH_DURATION)
	check(rusher.get_state() == EnemyScript.State.CHARGING,
		"Rusher should enter charging state")

	var initial_visual_world: Vector2 = rusher._visual_world_position
	rusher.step_ai(0.1)
	check(rusher.get_cell() == Vector2i(5, 5),
		"Rusher charge should update its gameplay cell once")
	check(rusher.position == grid.cell_center(Vector2i(5, 5)),
		"Rusher gameplay position should snap to the charged cell")
	check(rusher._visual_world_position == initial_visual_world,
		"Rusher rendered visual position should remain at the previous visual position before interpolation")
	check(rusher._visual_move_active,
		"Rusher charge should activate visual-only interpolation")

	rusher._update_visual_move(0.05)
	check(rusher._visual_world_position == rusher.position,
		"Rusher visual interpolation should finish at the charged cell")
	check(not rusher._visual_move_active,
		"Rusher visual interpolation should end after the charge duration")

	rusher.free()
	player.free()
	combat.free()


func test_player_blocked_from_stepping_onto_living_boss_until_defeated() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_player_boss_block/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	check(main.boss != null and main.boss.is_alive(), "main should have a living boss")
	var boss_cell: Vector2i = main.boss.get_cell()
	var adj_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var c: Vector2i = boss_cell + dir
		if main.dungeon_grid.is_walkable(c) and main._get_attack_target_at_cell(c) == null:
			adj_cell = c
			break
	check(adj_cell != Vector2i(-1, -1), "should find walkable cell adjacent to boss")

	main.player.cell = adj_cell
	main.player.position = main.dungeon_grid.cell_center(adj_cell)
	var step_to_boss: Vector2i = boss_cell - adj_cell

	check(main._is_cell_blocked_for_player(boss_cell), "living boss cell must be blocked for player")
	var blocked_move: Dictionary = main.player.try_move(step_to_boss)
	check(not blocked_move.get("ok", true), "player must not step onto living boss cell")
	check(main.player.cell == adj_cell, "player cell must remain adjacent to living boss")

	main.boss.take_damage(main.boss.get_current_hp())
	check(not main._is_cell_blocked_for_player(boss_cell), "defeated boss cell must not block player movement")
	var unblocked_move: Dictionary = main.player.try_move(step_to_boss)
	check(unblocked_move.get("ok", false), "player should step onto boss cell once boss is defeated")
	check(main.player.cell == boss_cell, "player should move onto defeated boss cell")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
