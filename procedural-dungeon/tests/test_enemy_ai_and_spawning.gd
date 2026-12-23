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
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")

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


func _block_wave_spawn_candidates(main: Main, room_index: int, leave_count: int) -> Dictionary:
	var candidates: Array[Vector2i] = []
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var candidate := Vector2i(x, y)
			if not main.dungeon_grid.is_walkable(candidate):
				continue
			if candidate == main.player.cell:
				continue
			if main._get_attack_target_at_cell(candidate) != null:
				continue
			var excluded := false
			for door in main.room_controller.room_doors[room_index]:
				if abs(candidate.x - door.x) + abs(candidate.y - door.y) <= 3:
					excluded = true
					break
			if not excluded:
				candidates.append(candidate)

	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		return a.y < b.y or (a.y == b.y and a.x < b.x)
	)
	var blockers: Array = []
	var blocked_cells: Array[Vector2i] = []
	var block_count: int = maxi(candidates.size() - leave_count, 0)
	for idx in range(block_count):
		var blocker: Node = main.spawn_test_target(candidates[idx], 30)
		if blocker != null:
			blockers.append(blocker)
			blocked_cells.append(candidates[idx])
	return {
		"blockers": blockers,
		"blocked_cells": blocked_cells,
		"candidate_count": maxi(candidates.size() - block_count, leave_count),
	}


func _unblock_wave_spawn_candidates(main: Main, blocked: Dictionary) -> void:
	for blocker in blocked["blockers"]:
		if not is_instance_valid(blocker):
			continue
		if blocker.has_method("get_cell"):
			var blocker_cell: Vector2i = blocker.get_cell()
			main._combat_targets_by_cell.erase(blocker_cell)
		blocker.queue_free()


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


func test_spitter_shot_belongs_to_its_own_run() -> void:
	var main := _create_spitter_test_main()
	var other := _create_spitter_test_main()
	main.advance_fixed_tick()
	var shots := _active_projectiles(main.dungeon_renderer)
	check_eq(shots.size(), 1, "fixture should fire a projectile")
	if shots.size() == 1:
		var shot: Projectile = shots[0]
		var start := shot.position
		other.advance_fixed_tick()
		check_eq(shot.position, start, "another run's tick should leave the shot still")
		other._clear_projectiles()
		other._clear_combat_targets()
		check(not shot.is_queued_for_deletion(), "another run's cleanup should leave the shot active")
		main.advance_fixed_tick()
		check(shot.position != start, "the owning run's next tick should move the shot")
	other.free()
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
	check_eq(main.player.get_current_hp(), initial_hp - 10, "the shot should still damage the player")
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
	check_eq(player.get_current_hp(), 90, "the shot should safely apply damage directly")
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
	enemy.setup(grid, Vector2i(10, 5), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)
	parent.add_child(enemy)
	check(is_equal_approx(enemy.get_attack_speed(), 0.72),
		"Spitter should use a 0.72 AS attack speed")
	check(is_equal_approx(enemy.get_attack_interval(), 1.0 / 0.72),
		"0.72 AS should derive the existing 1-AS-per-second interval convention")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.AGGRO,
		"Spitter should aggro within detection range")
	check(enemy.get_cell() == Vector2i(9, 5),
		"Spitter should move closer on activation if outside shooting range")

	enemy.step_ai(0.1)
	check(enemy.get_state() == EnemyScript.State.SHOOTING,
		"Spitter should remain in shooting state while in range")
	check(player.get_current_hp() == 100,
		"Spitter shot must not damage the Player instantly")
	var shots: Array = _active_projectiles(parent)
	check(shots.size() == 1, "Spitter should fire one projectile within 9x9 square range")
	if shots.size() == 1:
		check(shots[0].direction == Vector2i.LEFT,
			"Spitter projectile should fly toward the Player")
		shots[0].advance(0.8)
	check(player.get_current_hp() == 90,
		"Spitter projectile should deal its balanced 10 damage when it hits")

	enemy.step_ai(1.0)
	check(_active_projectiles(parent).is_empty(),
		"Spitter should not fire before the ~1.39 s attack interval elapses")

	enemy.step_ai(0.5)
	shots = _active_projectiles(parent)
	check(shots.size() == 1,
		"Spitter should shoot again after its independent interval")
	if shots.size() == 1:
		shots[0].advance(0.8)
	check(player.get_current_hp() == 80,
		"Second Spitter projectile should also deal its balanced 10 damage")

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
	enemy.setup(grid, Vector2i(9, 9), 30)
	enemy._set_archetype(EnemyScript.Archetype.SPITTER)
	enemy.setup_ai(player, combat)

	check(enemy.is_attack_target_in_range(player),
		"9x9 square should include the diagonal at Chebyshev distance 4")
	var outside_player: Player = PlayerScript.new()
	outside_player.setup(grid)
	outside_player.cell = Vector2i(14, 14)
	outside_player.position = grid.cell_center(outside_player.cell)
	check(not enemy.is_attack_target_in_range(outside_player),
		"9x9 square should exclude Chebyshev distance 5")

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

	enemy.step_ai(EnemyScript.RUSHER_TELEGRAPH_DURATION)
	check(enemy.get_state() == EnemyScript.State.CHARGING,
		"Rusher should begin charging after telegraph")

	enemy.step_ai(0.1)
	enemy.step_ai(0.05)
	enemy.step_ai(0.05)
	check(player.get_current_hp() == 82,
		"Rusher charge should deal 18 damage on hitting the Player")
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should become stunned after its charge")

	enemy.step_ai(EnemyScript.RUSHER_STUN_DURATION - 0.1)
	check(enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should remain stunned until RUSHER_STUN_DURATION elapses")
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

	enemy.step_ai(EnemyScript.RUSHER_TELEGRAPH_DURATION)
	check(
		enemy.get_state() == EnemyScript.State.CHARGING
			or enemy.get_state() == EnemyScript.State.STUNNED,
		"Rusher should begin charging after the alignment telegraph")

	if enemy.get_state() == EnemyScript.State.CHARGING:
		enemy.step_ai(0.05)
	check(player.get_current_hp() == 82,
		"Aligned Rusher charge should deal 18 damage")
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


func test_rusher_settles_beside_charge_when_reverse_path_is_blocked() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	grid.set_cell_locked(Vector2i(5, 5), true)
	grid.set_cell_solid(Vector2i(7, 5), true)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(6, 5), 20)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy._rusher_charge_direction = Vector2i.LEFT
	enemy._rusher_overlapping = true
	enemy._end_rusher_charge(func(target_cell: Vector2i) -> bool: return target_cell == Vector2i(6, 5))
	check_eq(enemy.get_cell(), Vector2i(6, 4), "Rusher settles on the first open tile beside the charge")
	check_eq(enemy.get_state(), EnemyScript.State.STUNNED, "settling still starts the stun")
	enemy.free()


func test_room_rusher_cannot_charge_out_an_open_entrance() -> void:
	var grid := _create_open_grid(30, Vector2i(3, 5))
	var player := PlayerScript.new()
	player.setup(grid)
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 20)
	enemy._set_archetype(EnemyScript.Archetype.RUSHER)
	enemy.room_bounds = Rect2i(5, 3, 5, 5)
	enemy.setup_ai(player, null)
	enemy.step_ai(0.1)
	check_eq(enemy.get_rusher_charge_path(), [Vector2i(6, 5), Vector2i(5, 5)], "the room bounds the telegraph")
	enemy.step_ai(0.6)
	for _i in 4:
		enemy.step_ai(0.1)
	check_eq(enemy.get_cell(), Vector2i(5, 5), "the charge stops inside the room")
	check_eq(enemy.get_state(), EnemyScript.State.STUNNED, "the charge ends at the entrance")
	enemy.free()
	player.free()


func test_auto_target_candidates_combat_group_fallback_and_deduplication() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_auto_target_candidates/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG,
		records_dir
	)

	var enemy_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = main.player.cell + dir
		if main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null:
			enemy_cell = candidate
			break
	check(enemy_cell != Vector2i(-1, -1),
		"Candidate fallback fixture needs an adjacent walkable cell")
	if enemy_cell == Vector2i(-1, -1):
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var spawn_result: Dictionary = main.spawn_enemy(enemy_cell, 30)
	check(spawn_result.get("ok", false), "Candidate fallback enemy should spawn")
	var enemy: Enemy = spawn_result.get("enemy") as Enemy
	if enemy == null:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	main._on_enemy_aggro_entered(enemy)
	main._combat_targets_by_cell.erase(enemy_cell)

	var combat_group_candidates: Array = main._get_auto_target_candidates()
	check(combat_group_candidates.has(enemy),
		"Alive combat-group enemy absent from the cell registry must remain a candidate")
	var combat_group_enemy_count: int = 0
	for candidate in combat_group_candidates:
		if candidate == enemy:
			combat_group_enemy_count += 1
	check_eq(combat_group_enemy_count, 1,
		"Combat-group-only enemy must appear once")

	main._combat_targets_by_cell[enemy_cell] = enemy
	var duplicate_candidates: Array = main._get_auto_target_candidates()
	var duplicate_enemy_count: int = 0
	for candidate in duplicate_candidates:
		if candidate == enemy:
			duplicate_enemy_count += 1
	check_eq(duplicate_enemy_count, 1,
		"Enemy registered in both sources must appear once")

	var dead_enemy := EnemyScript.new()
	main._combat_group.append(dead_enemy)
	main._combat_targets_by_cell[Vector2i(-2, -2)] = dead_enemy
	main._combat_targets_by_cell[Vector2i(-3, -3)] = null

	var filtered_candidates: Array = main._get_auto_target_candidates()
	check(not filtered_candidates.has(dead_enemy),
		"Dead combat-group and registry candidate must be excluded")
	check(not filtered_candidates.has(null),
		"Null candidate must be excluded")

	dead_enemy.free()
	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_rusher_no_settlement_uses_fixed_tick_fallback_and_recovers() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_rusher_no_settlement/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG,
		records_dir
	)

	var rusher_cell := Vector2i(main.dungeon_grid.start_cell.x + 2, main.dungeon_grid.start_cell.y)
	if main.dungeon_grid.is_walkable(rusher_cell):
		var spawn_result: Dictionary = main._spawn_enemy_for_archetype(
			rusher_cell,
			30,
			EnemyScript.Archetype.RUSHER,
			-1
		)
		check(spawn_result.get("ok", false), "Rusher fixture should spawn")
		var rusher: Enemy = spawn_result.get("enemy") as Enemy
		if rusher != null:
			main._on_enemy_aggro_entered(rusher)
			main._combat_targets_by_cell.erase(rusher_cell)

			rusher._rusher_charge_direction = Vector2i.LEFT
			rusher._rusher_overlapping = true
			var no_free_cell: Callable = Callable()
			no_free_cell = func(_candidate: Vector2i) -> bool:
				return true
			rusher._end_rusher_charge(no_free_cell)

			check(rusher.get_state() == EnemyScript.State.STUNNED,
				"Rusher with no settlement cell should enter stun")
			check(not main._combat_targets_by_cell.has(rusher_cell),
				"occupancy anomaly must not leave a stale Rusher target entry")
			check(main.get_combat_group().has(rusher),
				"combat-group fallback must retain the Rusher")

			main.step_fixed_tick(EnemyScript.RUSHER_STUN_DURATION)
			check(rusher.get_state() == EnemyScript.State.AGGRO,
				"combat-group fixed-tick fallback must advance stun recovery")

			var died_sources: Array = []
			rusher.died.connect(func(source: Node) -> void: died_sources.append(source))
			var damage_result: Dictionary = rusher.take_damage(
				rusher.get_current_hp(),
				main.player
			)
			await tree.process_frame
			check(damage_result.get("defeated", false),
				"Rusher should remain damageable after stun recovery")
			check(died_sources == [main.player],
				"Rusher death should emit exactly once")
			check(not main.get_combat_group().has(rusher),
				"Rusher death should remove it from combat tracking")
			check(main._combat_targets_by_cell.values().has(rusher) == false,
				"Rusher death should remove every target-registry entry")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_rusher_recovery_does_not_block_room_wave_progression() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_rusher_room_wave/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true),
		records_dir
	)

	var combat_room := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")
	if combat_room == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rect: Rect2i = main.room_controller.get_room_rect(combat_room)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)

	var wave1: Array = main._enemies_by_room.get(combat_room, []).duplicate()
	check(wave1.size() >= 2 and wave1.size() <= 4,
		"fixture should start 2-4 Wave 1 enemies")
	if wave1.is_empty():
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rusher: Enemy = wave1[wave1.size() - 1] as Enemy
	rusher._set_archetype(EnemyScript.Archetype.RUSHER)
	rusher._begin_rusher_stun()
	main.step_fixed_tick(EnemyScript.RUSHER_STUN_DURATION)
	check(rusher.get_state() == EnemyScript.State.AGGRO,
		"Rusher should recover through fixed-tick updates")

	var died_sources: Array = []
	rusher.died.connect(func(source: Node) -> void: died_sources.append(source))

	for enemy in wave1:
		var enemy_node: Enemy = enemy as Enemy
		if enemy_node == rusher:
			continue
		main._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)

	rusher.take_damage(rusher.get_current_hp(), main.player)
	await tree.process_frame
	check(died_sources == [main.player],
		"final Wave 1 Rusher death should emit exactly once")

	var wave2: Array = []
	for enemy in main._enemies_by_room.get(combat_room, []):
		if not wave1.has(enemy):
			wave2.append(enemy)
	check(wave2.size() >= 2 and wave2.size() <= 4,
		"Rusher recovery/death should allow a 2-4 enemy Wave 2")
	check_eq(
		main.room_controller.get_living_enemy_count(combat_room),
		wave2.size(),
		"Rusher death should decrement old-wave count and register Wave 2 exactly once"
	)
	check(main.room_controller.get_state(combat_room) == RoomController.State.IN_COMBAT,
		"RoomController should remain held while Wave 2 replaces Wave 1")

	for enemy in wave2:
		var enemy_node: Enemy = enemy as Enemy
		main._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)
	check(main.room_controller.get_state(combat_room) == RoomController.State.CLEARED,
		"room hold should release and doors should clear after Wave 2 dies")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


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
		"Exploder should begin its warning adjacent to the Player")

	enemy.step_ai(EnemyScript.EXPLODER_WARNING_DURATION)
	check(player.get_current_hp() == 86,
		"Exploder should deal the base 14 damage outside lost-HP scaling")
	check(resolved_hits.size() == 1,
		"Exploder damage should resolve through CombatManager")
	check(resolved_hits[0] == [enemy, player, 14],
		"Exploder CombatManager hit should report the enemy, Player, and 14 damage")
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
	check(player.get_current_hp() == 86,
		"Exploder should deal 14 damage on the first diagonal explosion")
	check(resolved_hits.size() == 1,
		"First explosion should emit one CombatManager attack_resolved hit")

	var invulnerable_enemy := EnemyScript.new()
	invulnerable_enemy.setup(grid, Vector2i(6, 6), 30)
	invulnerable_enemy._set_archetype(EnemyScript.Archetype.EXPLODER)
	invulnerable_enemy.setup_ai(player, combat)
	invulnerable_enemy._explode(player)
	check(player.get_current_hp() == 86,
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
	check(player.get_current_hp() == 69,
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
		check(player.get_current_hp() == 93,
			"Poison pool should deal 7 damage after one full second")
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


func test_expired_poison_pool_does_not_deal_damage_across_many_ticks_in_one_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_poison_expired_same_frame/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)
	main.set_process(false)
	main.clear_tick_input()

	var p_cell: Vector2i = main.player.cell
	var spawn_cell := Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = p_cell + dir
		if main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null:
			spawn_cell = candidate
			break
	check(spawn_cell != Vector2i(-1, -1),
		"expired-pool regression test should find an adjacent spawn cell")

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
		var start_tick: int = main.tick_counter
		var start_hp: int = main.player.get_current_hp()
		var ticks_to_expire: int = 0
		# Step within a single frame until the pool expires and queues itself for deletion.
		for _i in 320:
			main.advance_fixed_tick()
			ticks_to_expire += 1
			if pool.is_queued_for_deletion():
				break
		check(main.tick_counter - start_tick == ticks_to_expire,
			"fixed ticks should advance during single-frame stepping")
		check(pool.is_queued_for_deletion(),
			"poison pool should expire and queue for deletion within 320 ticks")

		var hp_at_expiry: int = main.player.get_current_hp()
		check(hp_at_expiry < start_hp,
			"poison pool should deal damage while active before expiring")
		check(main.player.get_movement_speed_multiplier() == 1.0,
			"expired poison pool should clear movement slow immediately")

		# Step 240 more ticks in the exact same frame before queue_free() flushes.
		main.advance_fixed_ticks(240)
		check(is_instance_valid(pool) and pool.is_queued_for_deletion(),
			"expired pool stays queued for deletion until the frame ends")
		check(main.player.get_current_hp() == hp_at_expiry,
			"expired poison pool queued for deletion must not deal extra damage in the same frame")
		check(main.player.get_movement_speed_multiplier() == 1.0,
			"expired poison pool must not re-apply movement slow in the same frame")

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
	var living_after_entry: int = main.room_controller.get_living_enemy_count(room_index)
	enemy.take_damage(hp_before, main.player)
	await tree.process_frame
	check(main.room_controller.get_living_enemy_count(room_index) == living_after_entry - 1,
		"Enemy death should decrement the correct RoomController count")
	check(main.room_controller.get_state(room_index) != RoomController.State.CLEARED
			or main.room_controller.get_living_enemy_count(room_index) == 0,
		"a held room stays in combat until its wave enemies are resolved")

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

	check(main._get_archetype_initial_hp(EnemyScript.Archetype.SPITTER) == 28,
		"Spitter should use the balanced HP baseline")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.RUSHER) == 32,
		"Rusher should use the balanced HP baseline")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.POISON_SLIME) == 34,
		"Poison Slime should use approved HP 34")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.EXPLODER) == 30,
		"Exploder should use approved HP 30")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.CRAWLER, true) == 52,
		"Boss-adjacent Crawler HP should use the approved 25% floor scaling")
	check(main._get_archetype_initial_hp(EnemyScript.Archetype.RUSHER, true) == 40,
		"Boss-adjacent Rusher HP should use the approved 25% floor scaling")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_archetype_stats_apply_damage_and_move_speed() -> void:
	var grid := _create_open_grid(30, Vector2i(5, 5))
	var expected_move_intervals := {
		EnemyScript.Archetype.CRAWLER: 0.42,
		EnemyScript.Archetype.SPITTER: 0.55,
		EnemyScript.Archetype.RUSHER: 0.35,
		EnemyScript.Archetype.POISON_SLIME: 0.65,
		EnemyScript.Archetype.EXPLODER: 0.35,
	}
	var expected_damage := {
		EnemyScript.Archetype.CRAWLER: 12,
		EnemyScript.Archetype.SPITTER: 10,
		EnemyScript.Archetype.RUSHER: 18,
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
func test_real_room_entry_starts_one_held_two_wave_encounter() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_room_entry_waves/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true),
		records_dir
	)

	var combat_room := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")
	if combat_room == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rect: Rect2i = main.room_controller.get_room_rect(combat_room)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)

	check_eq(
		main.room_controller.get_state(combat_room),
		RoomController.State.IN_COMBAT,
		"room entry starts combat instead of clearing a zero-startup room"
	)
	check(main.room_controller.is_room_clear_held(combat_room),
		"room clear is held before RoomController evaluates the entered room")
	check(main.room_controller.get_locked_cells().size() > 0,
		"combat room doors remain locked during Wave 1")

	var wave1: Array = main._enemies_by_room.get(combat_room, []).duplicate()
	check(wave1.size() >= 2 and wave1.size() <= 4,
		"real room entry starts 2-4 Wave 1 enemies")
	check_eq(main.room_controller.get_living_enemy_count(combat_room), wave1.size(),
		"Wave 1 enemies are registered before RoomController lock evaluation completes")

	main.player.moved.emit(center)
	main.room_controller.room_entered.emit(combat_room)
	check_eq(main._enemies_by_room.get(combat_room, []).size(), wave1.size(),
		"repeated room-entry notifications do not duplicate Wave 1")

	for enemy in wave1:
		var enemy_node: Enemy = enemy as Enemy
		main._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)

	check(main.room_controller.get_state(combat_room) == RoomController.State.IN_COMBAT,
		"room stays in combat while Wave 2 replaces Wave 1")
	check(not main.room_controller.is_room_clear_held(combat_room),
		"hold is released only after Wave 2 registration")
	check(main.room_controller.get_locked_cells().size() > 0,
		"doors remain locked between waves and while Wave 2 is alive")

	var wave2: Array = []
	for enemy in main._enemies_by_room.get(combat_room, []):
		if not wave1.has(enemy):
			wave2.append(enemy)
	check(wave2.size() >= 2 and wave2.size() <= 4,
		"Wave 2 contains 2-4 registered enemies")
	check_eq(
		main.room_controller.get_living_enemy_count(combat_room),
		wave2.size(),
		"all Wave 2 enemies are registered before hold release"
	)

	for enemy in wave2:
		var enemy_node: Enemy = enemy as Enemy
		main._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)

	check(main.room_controller.get_state(combat_room) == RoomController.State.CLEARED,
		"room clears after the last Wave 2 enemy dies")
	check(main.room_controller.get_locked_cells().is_empty(),
		"doors unlock after both waves are defeated")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_small_room_without_spawn_cells_keeps_hold_and_can_retry() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_small_room_wave/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true),
		records_dir
	)

	var combat_room := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")
	if combat_room == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rect: Rect2i = main.room_controller.get_room_rect(combat_room)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)

	var blocked: Dictionary = _block_wave_spawn_candidates(main, combat_room, 0)
	check(blocked["candidate_count"] == 0,
		"fixture should leave zero valid spawn candidates")

	main.player.moved.emit(center)
	check(main.room_controller.is_room_clear_held(combat_room),
		"insufficient Wave 1 candidates must keep the room hold")
	check(main.room_controller.get_state(combat_room) == RoomController.State.IN_COMBAT,
		"insufficient candidates must not complete the room")
	check(main._enemies_by_room.get(combat_room, []).is_empty(),
		"insufficient candidates must not silently spawn a partial wave")
	check(main._wave_states_by_room[combat_room]["wave1_pending"],
		"insufficient candidates must leave Wave 1 pending")

	main._retry_pending_room_waves()
	check(main.room_controller.is_room_clear_held(combat_room),
		"retry with no candidates must preserve the hold")
	check(main._enemies_by_room.get(combat_room, []).is_empty(),
		"retry with no candidates must not report Wave 1 complete")

	_unblock_wave_spawn_candidates(main, blocked)
	await tree.process_frame
	main._retry_pending_room_waves()
	var retried_wave: Array = main._enemies_by_room.get(combat_room, []).duplicate()
	check(retried_wave.size() >= 2 and retried_wave.size() <= 4,
		"unblocking creates a valid 2-4 enemy retry for Wave 1")
	check(not main._wave_states_by_room[combat_room]["wave1_pending"],
		"successful retry clears the pending Wave 1 state")
	check(main.room_controller.is_room_clear_held(combat_room),
		"successful Wave 1 retry retains hold through the encounter")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_many_occupied_cells_leave_one_candidate_and_hold() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_occupied_room_wave/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true),
		records_dir
	)

	var combat_room := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")
	if combat_room == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rect: Rect2i = main.room_controller.get_room_rect(combat_room)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)

	var blocked: Dictionary = _block_wave_spawn_candidates(main, combat_room, 1)
	check(blocked["candidate_count"] == 1,
		"fixture should leave exactly one valid spawn candidate")

	main.player.moved.emit(center)
	check(main.room_controller.is_room_clear_held(combat_room),
		"room with only one valid candidate must remain held")
	check(main.room_controller.get_state(combat_room) == RoomController.State.IN_COMBAT,
		"room with only one candidate must stay in combat")
	check(main._enemies_by_room.get(combat_room, []).is_empty(),
		"room must not spawn a partial 1-enemy Wave 1")
	check(main._wave_states_by_room[combat_room]["wave1_pending"],
		"one-candidate condition must leave Wave 1 pending")

	_unblock_wave_spawn_candidates(main, blocked)
	await tree.process_frame
	main._retry_pending_room_waves()
	check(main._enemies_by_room.get(combat_room, []).size() >= 2,
	"unblocking the occupied room should restore a valid Wave 1")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_wave2_candidate_loss_keeps_hold_until_retry() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_wave2_candidate_loss/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(
		321,
		RoomGridGenerator.DEFAULT_CONFIG.merged({"variable_room_shapes": false}, true),
		records_dir
	)

	var combat_room := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")
	if combat_room == -1:
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var rect: Rect2i = main.room_controller.get_room_rect(combat_room)
	var center: Vector2i = rect.position + rect.size / 2
	main.player.cell = center
	main.player.position = main.dungeon_grid.cell_center(center)
	main.player.moved.emit(center)

	var wave1: Array = main._enemies_by_room.get(combat_room, []).duplicate()
	check(wave1.size() >= 2 and wave1.size() <= 4,
		"fixture should start 2-4 Wave 1 enemies")
	if wave1.is_empty():
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var blocked: Dictionary = _block_wave_spawn_candidates(main, combat_room, 0)

	var last_enemy: Enemy = wave1[wave1.size() - 1] as Enemy
	var last_cell: Vector2i = last_enemy.get_cell()

	for idx in range(wave1.size() - 1):
		var enemy_node: Enemy = wave1[idx] as Enemy
		main._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)

	var additional_blocked: Dictionary = _block_wave_spawn_candidates(main, combat_room, 0)
	var last_blocker := CombatDummyScript.new()
	last_blocker.setup(last_cell, main.dungeon_grid, 30)
	main._combat_targets_by_cell[last_cell] = last_blocker
	main._on_combat_target_died(last_enemy, last_cell, last_enemy)

	check(main._wave_states_by_room[combat_room]["phase"] == 2,
		"Wave 1 defeat advances to the Wave 2 phase")
	check(main._wave_states_by_room[combat_room]["wave2_pending"],
		"insufficient Wave 2 candidates leave Wave 2 pending")
	check(main.room_controller.is_room_clear_held(combat_room),
		"Wave 2 candidate failure must keep the room hold")
	check(main.room_controller.get_state(combat_room) == RoomController.State.IN_COMBAT,
		"Wave 2 candidate failure must not clear the room")

	var wave2_before_retry: Array = []
	for enemy in main._enemies_by_room.get(combat_room, []):
		if not wave1.has(enemy):
			wave2_before_retry.append(enemy)
	check(wave2_before_retry.is_empty(),
		"Wave 2 candidate failure must not leave a partial Wave 2")

	_unblock_wave_spawn_candidates(main, blocked)
	_unblock_wave_spawn_candidates(main, additional_blocked)
	main._combat_targets_by_cell.erase(last_cell)
	last_blocker.free()
	await tree.process_frame
	main._retry_pending_room_waves()
	var wave2: Array = []
	for enemy in main._enemies_by_room.get(combat_room, []):
		if not wave1.has(enemy):
			wave2.append(enemy)
	check(wave2.size() >= 2 and wave2.size() <= 4,
		"Wave 2 retry should fully register 2-4 enemies")
	check(not main._wave_states_by_room[combat_room]["wave2_pending"],
		"successful Wave 2 retry clears the pending state")
	check(not main.room_controller.is_room_clear_held(combat_room),
	"successful Wave 2 registration-before-release drops the hold")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_deterministic_enemy_spawning() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var seed_val := 12345
	var spawn_config: Dictionary = Main.DEFAULT_RUN_CONFIG.merged({"variable_room_shapes": false}, true)
	var records_dir_1 := "user://test_enemy_spawn_1/%d" % Time.get_ticks_usec()
	var main_1: Main = await _spawn_main_with_config(seed_val, spawn_config, records_dir_1)

	check(main_1._combat_targets_by_cell.is_empty(),
		"eligible rooms must not spawn startup enemies before room lock")

	var combat_room := -1
	for i in main_1.room_types.size():
		if main_1.room_types[i] != RoomTypes.Type.COMBAT:
			continue
		var candidate_rect: Rect2i = main_1.room_controller.get_room_rect(i)
		var candidate_center: Vector2i = candidate_rect.position + candidate_rect.size / 2
		main_1.player.cell = candidate_center
		main_1.player.position = main_1.dungeon_grid.cell_center(candidate_center)
		main_1.player.moved.emit(candidate_center)
		if main_1._wave_states_by_room.has(i) \
				and int(main_1._wave_states_by_room[i].get("wave1_remaining", 0)) >= 2:
			combat_room = i
			break
	check(combat_room != -1, "fixture needs an eligible combat room")

	var rect_1: Rect2i = main_1.room_controller.get_room_rect(combat_room)
	var center_1: Vector2i = rect_1.position + rect_1.size / 2
	main_1.room_controller.on_player_moved(center_1)

	var wave1_1: Array = main_1._enemies_by_room.get(combat_room, []).duplicate()
	check(wave1_1.size() >= 2 and wave1_1.size() <= 4,
		"Wave 1 must contain 2-4 enemies")
	check(main_1.room_controller.is_room_clear_held(combat_room),
		"Wave 1 keeps room-clear held")

	var wave1_positions_1: Array[Vector2i] = []
	var wave1_archetypes_1: Array = []
	for enemy in wave1_1:
		var enemy_node: Enemy = enemy as Enemy
		check(main_1.dungeon_grid.is_walkable(enemy_node.get_cell()),
			"Wave 1 enemy must be on a walkable cell")
		check(enemy_node.get_cell() != main_1.player.cell,
			"Wave 1 enemy must not overlap the Player")
		for door in main_1.room_controller.room_doors[combat_room]:
			check(
				abs(enemy_node.get_cell().x - door.x) + abs(enemy_node.get_cell().y - door.y) > 3,
				"Wave 1 enemy must respect Door Exclusion"
			)
		wave1_positions_1.append(enemy_node.get_cell())
		wave1_archetypes_1.append(enemy_node._archetype)

	for enemy in wave1_1:
		var enemy_node: Enemy = enemy as Enemy
		main_1._on_combat_target_died(enemy_node, enemy_node.get_cell(), enemy_node)

	check(main_1._wave_states_by_room.has(combat_room),
		"Wave state must exist for the entered combat room")
	check(not main_1._wave_states_by_room.has(combat_room)
			or main_1._wave_states_by_room[combat_room]["phase"] == 2,
		"Wave 2 starts after all Wave 1 enemies die")
	check(not main_1.room_controller.is_room_clear_held(combat_room),
		"room-clear hold releases after Wave 2 registration")
	var wave2_1: Array = []
	for enemy in main_1._enemies_by_room.get(combat_room, []):
		if not wave1_1.has(enemy):
			wave2_1.append(enemy)
	check(wave2_1.size() >= 2 and wave2_1.size() <= 4,
		"Wave 2 must contain 2-4 enemies")

	var records_dir_2 := "user://test_enemy_spawn_2/%d" % Time.get_ticks_usec()
	var main_2: Main = await _spawn_main_with_config(seed_val, spawn_config, records_dir_2)
	check(main_2._combat_targets_by_cell.is_empty(),
		"second run must also start without startup enemies")
	main_2.player.cell = center_1
	main_2.player.position = main_2.dungeon_grid.cell_center(center_1)
	main_2.player.moved.emit(center_1)
	var wave1_2: Array = main_2._enemies_by_room.get(combat_room, []).duplicate()
	var wave1_positions_2: Array[Vector2i] = []
	var wave1_archetypes_2: Array = []
	for enemy in wave1_2:
		var enemy_node: Enemy = enemy as Enemy
		wave1_positions_2.append(enemy_node.get_cell())
		wave1_archetypes_2.append(enemy_node._archetype)
	check(wave1_positions_1 == wave1_positions_2,
		"same seed and room index must produce identical Wave 1 positions")
	check(wave1_archetypes_1 == wave1_archetypes_2,
		"same seed and room index must produce identical Wave 1 archetypes")

	main_1.queue_free()
	main_2.queue_free()
	await tree.process_frame
	_remove_dir(records_dir_1)
	_remove_dir(records_dir_2)


func test_repeated_death_cleanup_removes_all_room_references() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_enemy_repeat_cleanup/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var adjacent: Vector2i = Vector2i(-1, -1)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = main.player.cell + dir
		if main.dungeon_grid.is_walkable(candidate) and main._get_attack_target_at_cell(candidate) == null:
			adjacent = candidate
			break
	check(adjacent != Vector2i(-1, -1), "fixture should find a free adjacent cell")
	if adjacent == Vector2i(-1, -1):
		main.queue_free()
		await tree.process_frame
		_remove_dir(records_dir)
		return

	var result: Dictionary = main.spawn_enemy(adjacent, 20)
	check(result.get("ok", false), "fixture should spawn one enemy")
	var enemy: Enemy = result["enemy"]
	main._enemies_by_room[12345] = [enemy, enemy]
	main._enemies_by_room[12346] = [enemy]

	main._on_combat_target_died(enemy, adjacent, enemy)
	main._on_combat_target_died(enemy, adjacent, enemy)

	var remaining_enemy_refs := false
	for entries in main._enemies_by_room.values():
		if entries.has(enemy):
			remaining_enemy_refs = true
	check(not remaining_enemy_refs, "repeated death cleanup removes every room-array reference")
	check(main._combat_targets_by_cell.values().find(enemy) == -1,
		"repeated death cleanup removes target-registry references")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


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
	main._enemies_by_room[12345] = [enemy, enemy]
	main._enemies_by_room[12346] = [enemy]

	# Free enemy directly without emitting died
	enemy.queue_free()
	await tree.process_frame
	check(main._get_attack_target_at_cell(adj_cell) == null, "tree_exiting must clear target registry")
	check(main.get_combat_group().is_empty(), "tree_exiting must remove enemy from combat group")
	var remaining_enemy_refs := false
	for entries in main._enemies_by_room.values():
		if entries.has(enemy):
			remaining_enemy_refs = true
	check(not remaining_enemy_refs, "tree_exiting must remove every room-array duplicate")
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


func test_rusher_keeps_ticking_while_overlapping_another_enemy() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_rusher_overlap_tick/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main_with_config(42, TEST_CONFIG_30X30, records_dir)

	var rusher_cell := Vector2i(-1, -1)
	var other_cell := Vector2i(-1, -1)
	var p_cell: Vector2i = main.player.cell
	for dy in range(-4, 5):
		for dx in range(-4, 4):
			var a := p_cell + Vector2i(dx, dy)
			var b := a + Vector2i.RIGHT
			if a == p_cell or b == p_cell:
				continue
			if main.dungeon_grid.is_walkable(a) and main.dungeon_grid.is_walkable(b) \
					and main._get_attack_target_at_cell(a) == null \
					and main._get_attack_target_at_cell(b) == null:
				rusher_cell = a
				other_cell = b
				break
		if rusher_cell != Vector2i(-1, -1):
			break
	check(rusher_cell != Vector2i(-1, -1), "should find two adjacent free cells near the Player")

	var rusher: Enemy = main._spawn_enemy_for_archetype(
		rusher_cell, 30, EnemyScript.Archetype.RUSHER
	)["enemy"]
	var other: Enemy = main.spawn_enemy(other_cell, 30)["enemy"]

	# The Rusher charges onto the other enemy's cell and shares it.
	rusher.cell = other_cell
	rusher.position = main.dungeon_grid.cell_center(other_cell)
	main._on_enemy_moved(rusher_cell, other_cell, rusher)
	check(main._get_attack_target_at_cell(other_cell) == other,
		"the enemy it passed through must stay registered at the shared cell")

	var anim_before: float = rusher._anim_time
	main.step_fixed_tick()
	check(is_equal_approx(rusher._anim_time - anim_before, Main.FIXED_TICK_SECONDS),
		"a Rusher overlapping another enemy should step exactly once per fixed tick")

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
