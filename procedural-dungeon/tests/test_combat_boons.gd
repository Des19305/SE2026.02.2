extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")
const RoomControllerScript := preload("res://scripts/rooms/room_controller.gd")
const RoomObstaclesScript := preload("res://scripts/rooms/room_obstacles.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const OFFERS := ["piercing_arrows", "triple_shot", "ricochet_arrows", "poison_arrows", "victors_respite"]

var main: Main
var arena: Node2D
var player: Player


func after_each() -> void:
	if is_instance_valid(arena):
		arena.free()
	if is_instance_valid(main):
		var records_dir := main.records_dir
		main.get_tree().paused = false
		main.free()
		var dir := DirAccess.open(records_dir)
		if dir != null:
			for file in dir.get_files():
				dir.remove(file)
			DirAccess.remove_absolute(records_dir)


func _setup_arena(walls: Array = []) -> DungeonGrid:
	var tiles: Array = []
	for y in 11:
		var row: Array = []
		for x in 11:
			row.append(int(x > 0 and x < 10 and y > 0 and y < 10 and not walls.has(Vector2i(x, y))))
		tiles.append(row)
	var grid: DungeonGrid = DungeonGrid.from_dungeon({
		"ok": true, "width": 11, "height": 11, "start_cell": Vector2i(2, 5), "tiles": tiles,
	})["grid"]
	arena = Node2D.new()
	player = Player.new()
	arena.add_child(player)
	player.setup(grid)
	player.auto_target_enabled = false
	player.set_facing_direction(Vector2i.RIGHT)
	return grid


func _choose(offer_id: String) -> void:
	check(TreasureChoiceScript.apply_offer(offer_id, {"player": player}).get("ok", false),
		"Can choose %s" % offer_id)


func _check_corner_impact(
	walls: Array, crates: Array, hit_cell: Vector2i, reflected_dir: Vector2i, has_boon: bool
) -> void:
	var grid := _setup_arena(walls)
	var crate_handler := Main.new()
	arena.add_child(crate_handler)
	crate_handler.dungeon_grid = grid
	player.projectile_fired.connect(crate_handler._on_player_projectile_fired)
	for cell in crates:
		grid.set_cell_solid(cell, true)
		crate_handler._obstacle_at[cell] = {
			"kind": RoomObstaclesScript.Kind.CRATE, "hits": RoomObstaclesScript.CRATE_HITS, "loot": {},
		}
	player.cell = Vector2i(4, 5)
	player.set_facing_direction(Vector2i(1, 1))
	if has_boon:
		_choose("ricochet_arrows")
	var shot: Projectile = player.fire_projectile()["projectile"]
	var collisions: Array[Vector2i] = []
	shot.hit_obstacle.connect(func(cell: Vector2i) -> void: collisions.append(cell))
	for _tick in 4:
		shot.step_tick(Main.FIXED_TICK_SECONDS)
	check_eq(collisions, [hit_cell], "The corner reports one impact at %s" % str(hit_cell))
	for cell in crates:
		var crate: Dictionary = crate_handler._obstacle_at.get(cell, {})
		check_eq(crate.get("hits", 0), RoomObstaclesScript.CRATE_HITS - int(cell == hit_cell),
			"Crate at %s takes one hit only when it blocked the shot" % str(cell))
	check_eq(shot.is_active(), reflected_dir != Vector2i.ZERO, "Only a successful bounce continues")
	if reflected_dir != Vector2i.ZERO:
		check_eq(shot.direction, reflected_dir, "Ricochet reflects along the blocked axes")
	arena.free()


func test_corner_impact_damages_only_the_blocking_crate() -> void:
	var x_side := Vector2i(5, 5)
	var y_side := Vector2i(4, 6)
	var diagonal := Vector2i(5, 6)
	_check_corner_impact([x_side], [diagonal], x_side, Vector2i.ZERO, false)
	_check_corner_impact([], [y_side, diagonal], y_side, Vector2i.ZERO, false)
	_check_corner_impact([], [x_side, y_side, diagonal], x_side, Vector2i.ZERO, false)
	_check_corner_impact([], [diagonal], diagonal, Vector2i.ZERO, false)


func test_ricochet_reports_the_wall_and_only_damages_crates_it_hits() -> void:
	var x_side := Vector2i(5, 5)
	var y_side := Vector2i(4, 6)
	var diagonal := Vector2i(5, 6)
	_check_corner_impact([x_side], [diagonal], x_side, Vector2i(-1, 1), true)
	_check_corner_impact([y_side], [diagonal], y_side, Vector2i(1, -1), true)
	_check_corner_impact([x_side, y_side], [diagonal], x_side, Vector2i(-1, -1), true)
	_check_corner_impact([], [y_side, diagonal], y_side, Vector2i.ZERO, true)
	_check_corner_impact([], [diagonal], diagonal, Vector2i.ZERO, true)


func test_ricochet_and_pierce_cannot_cross_a_blocked_room_corner() -> void:
	_setup_arena([Vector2i(5, 5)])
	player.cell = Vector2i(4, 5)
	player.set_facing_direction(Vector2i(1, 1))
	var blocked_side := Vector2i(4, 6)
	player.set_projectile_boundary_checker(func(origin: Vector2i, cell: Vector2i) -> bool:
		return origin == Vector2i(4, 5) and cell != blocked_side
	)
	_choose("piercing_arrows")
	_choose("ricochet_arrows")
	var shot: Projectile = player.fire_projectile()["projectile"]
	var collisions: Array[Vector2i] = []
	shot.hit_obstacle.connect(func(cell: Vector2i) -> void: collisions.append(cell))
	shot.step_tick(1.0)
	check_eq(collisions, [blocked_side], "The forbidden side tile stops the shot at the corner")
	check(not shot.is_active(), "A room boundary stops a piercing, bouncing shot")
	check_eq(shot.bounce_count, 1, "A room boundary consumes no wall bounce")
	check_eq(shot.pierce_count, 1, "A room boundary consumes no enemy pierce")


func test_angled_shot_skips_the_side_tile_it_does_not_enter() -> void:
	var grid := _setup_arena()
	var missed_side := Vector2i(4, 6)
	var diagonal := Vector2i(5, 6)
	grid.set_cell_solid(missed_side, true)
	grid.set_cell_solid(diagonal, true)
	player.cell = Vector2i(4, 5)
	var shot := Projectile.new()
	arena.add_child(shot)
	shot.setup(player, Vector2(1.0, 0.9), grid)
	var collisions: Array[Vector2i] = []
	shot.hit_obstacle.connect(func(cell: Vector2i) -> void: collisions.append(cell))
	shot.step_tick(4.0 * Main.FIXED_TICK_SECONDS)
	check_eq(collisions, [diagonal], "An angled shot crosses X first and misses the Y-side crate")


func _start_main(floors: int = 3, corridor_length: int = Main.DEFAULT_RUN_CONFIG["corridor_length"], variable_shapes: bool = true) -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_combat_boons/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	player = main.player
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config["floors"] = floors
	config["corridor_length"] = corridor_length
	config["variable_room_shapes"] = variable_shapes
	check(main.start_run(42, config).get("ok", false), "Start seeded run")


func _stand_on(cell: Vector2i) -> void:
	player.cell = cell
	player.position = main.dungeon_grid.cell_center(cell)


func _stand_next_to(target: Node, room_index: int) -> bool:
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var cell: Vector2i = target.cell - direction
		if player.is_cell_passable(cell) and main.room_controller.room_at(cell) == room_index:
			_stand_on(cell)
			player.set_facing_direction(direction)
			player.auto_target_enabled = false
			return true
	check(false, "Fixture needs a clear adjacent tile in room %d" % room_index)
	return false


func _fire_adjacent_on_fixed_tick() -> void:
	main.set_tick_input(Vector2i.ZERO, true)
	main.advance_fixed_tick()
	main.clear_tick_input()
	main.advance_fixed_tick()


## Enters a combat room through the real entry path and clears its first wave,
## so the room holds its final wave (rooms spawn two waves on entry).
func _enter_final_wave(room_index: int) -> void:
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if player.is_cell_passable(cell) and main._get_attack_target_at_cell(cell) == null:
				_stand_on(cell)
				player.moved.emit(cell)
				break
		if main._wave_states_by_room.has(room_index):
			break
	for _attempt in 8:
		var state: Dictionary = main._wave_states_by_room.get(room_index, {})
		if int(state.get("phase", 0)) >= 2 and not main._enemies_by_room.get(room_index, []).is_empty():
			return
		for enemy in main._enemies_by_room.get(room_index, []).duplicate():
			if is_instance_valid(enemy) and enemy.is_alive():
				enemy.take_damage(enemy.get_current_hp())
		main.advance_fixed_ticks(2)


func _last_enemy(room_index: int) -> Node:
	_enter_final_wave(room_index)
	var enemies: Array = main._enemies_by_room.get(room_index, []).duplicate()
	check(not enemies.is_empty(), "Combat room should have enemies")
	if enemies.is_empty():
		return null
	var last: Node = enemies.pop_front()
	for enemy in enemies:
		enemy.take_damage(enemy.get_current_hp())
	if not _stand_next_to(last, room_index):
		return null
	player.moved.emit(player.cell)
	last.process_mode = Node.PROCESS_MODE_DISABLED
	return last


func _spawn_adjacent_poison_target() -> Node:
	for direction in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var cell: Vector2i = player.cell + direction
		if player.is_cell_passable(cell):
			var target: Node = main.spawn_enemy(cell, 100).get("enemy")
			if target != null:
				player.auto_target_enabled = false
				player.set_facing_direction(direction)
				target.process_mode = Node.PROCESS_MODE_DISABLED
				return target
	check(false, "Spawn a durable target beside the player")
	return null


func test_poison_ticks_at_a_fixed_rate_refreshes_and_expires() -> void:
	_start_main()
	_choose("poison_arrows")
	var target := _spawn_adjacent_poison_target()
	if target == null:
		return
	_fire_adjacent_on_fixed_tick()
	check_eq(target.get_current_hp(), 90, "Impact deals the normal arrow damage")
	main.advance_fixed_ticks(29)
	check_eq(target.get_current_hp(), 90, "Poison waits 30 fixed ticks after impact")
	main.advance_fixed_tick()
	check_eq(target.get_current_hp(), 87, "The first poison tick deals 3 damage")
	_fire_adjacent_on_fixed_tick()
	check_eq(target.get_current_hp(), 77, "Refreshing poison applies only the second arrow's direct damage")
	main.advance_fixed_ticks(27)
	check_eq(target.get_current_hp(), 77, "Refresh neither stacks a timer nor speeds up the next tick")
	main.advance_fixed_tick()
	check_eq(target.get_current_hp(), 74, "The next tick keeps the original cadence")
	main.advance_fixed_ticks(60)
	check_eq(target.get_current_hp(), 68, "The refreshed effect lasts for three poison ticks total after the new hit")
	main.advance_fixed_ticks(120)
	check_eq(target.get_current_hp(), 68, "Poison expires after its last tick")


func test_poison_can_kill_the_last_enemy_and_clear_its_room() -> void:
	_start_main()
	_choose("poison_arrows")
	var room_index := main.room_types.find(RoomTypesScript.Type.COMBAT)
	var target := _last_enemy(room_index)
	if target == null:
		return
	target.take_damage(target.get_current_hp() - 13)
	var deaths: Array = []
	target.died.connect(func(source: Node) -> void: deaths.append(source))
	_fire_adjacent_on_fixed_tick()
	check_eq(target.get_current_hp(), 3, "The direct hit leaves the enemy alive")
	check_eq(main.room_controller.get_state(room_index), RoomControllerScript.State.IN_COMBAT, "Room is still in combat")
	main.advance_fixed_ticks(30)
	check_eq(deaths, [player], "Poison reports a single death with the player as source")
	check_eq(main.room_controller.get_state(room_index), RoomControllerScript.State.CLEARED, "Poison clears the room through the usual death signal")
	for cell in main.room_controller.room_doors[room_index]:
		check(not main.dungeon_grid.is_cell_locked(cell), "The cleared room opens its doors")
	check(not main.room_reward_manager.get_drops().is_empty(), "The usual room rewards still drop")


func test_poison_can_defeat_the_final_boss_and_record_victory() -> void:
	_start_main(1)
	_choose("poison_arrows")
	_choose("victors_respite")
	player.take_damage(30)
	var boss := main.boss
	var room_index: int = main.room_controller.room_at(boss.cell)
	if not _stand_next_to(boss, room_index):
		return
	player.moved.emit(player.cell)
	main._finish_boss_intro()
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	boss.take_damage(boss.get_current_hp() - 13)
	_fire_adjacent_on_fixed_tick()
	check_eq(boss.get_current_hp(), 3, "The direct hit leaves the boss alive")
	# Phase 2 summons minions; clear them so the boss is the last enemy of the room.
	for minion in main.get_boss_minions():
		minion.take_damage(minion.get_current_hp())
	main.advance_fixed_ticks(30)
	check_eq(boss.get_current_hp(), 0, "Poison kills the boss on its first tick")
	check_eq(player.get_current_hp(), 80, "Clearing the active boss room heals before recording victory")
	check(main.run_manager.last_run.get("won", false), "The boss death saves a victory")
	check_eq(main.run_manager.last_run.get("reason", ""), "boss defeated", "Victory uses the normal end-run path")


func test_room_clear_heal_applies_only_after_combat_and_caps_at_max_hp() -> void:
	_start_main()
	_choose("victors_respite")
	_choose("victors_respite")
	player.set_invulnerability_duration(0.0)
	player.take_damage(30)
	var treasure_room := main.room_types.find(RoomTypesScript.Type.TREASURE)
	main.room_controller.on_player_moved(main.room_controller.get_room_rect(treasure_room).get_center())
	check_eq(player.get_current_hp(), 70, "Entering a peaceful room does not heal")
	var room_index := main.room_types.find(RoomTypesScript.Type.COMBAT)
	var enemy := _last_enemy(room_index)
	if enemy == null:
		return
	enemy.take_damage(enemy.get_current_hp(), player)
	check_eq(player.get_current_hp(), 80, "A combat clear restores 10 HP once")
	player.heal(16)
	room_index = main.room_types.find(RoomTypesScript.Type.COMBAT, room_index + 1)
	enemy = _last_enemy(room_index)
	if enemy == null:
		return
	enemy.take_damage(enemy.get_current_hp(), player)
	check_eq(player.get_current_hp(), player.get_max_hp(), "Room healing caps at Max HP")
	player.take_damage(15)
	main.room_controller.unlock_all_rooms()
	check_eq(player.get_current_hp(), 85, "Forcibly opening other rooms does not heal")


func _check_volley(has_boons: bool) -> void:
	var shot_result := player.fire_projectile()
	check(shot_result.get("ok", false), "Can fire on the current floor")
	var shots: Array = shot_result.get("projectiles", [])
	check_eq(shots.size(), 3 if has_boons else 1, "Volley size matches the current run boons")
	for shot in shots:
		check_eq(shot.pierce_count, int(has_boons), "Pierce matches the current run boons")
		check_eq(shot.bounce_count, int(has_boons), "Ricochet matches the current run boons")
		check_eq(shot.poisonous, has_boons, "Poison matches the current run boons")
		shot.free()
	player.take_damage(30)
	player.heal_after_room_clear()
	check_eq(player.get_current_hp(), 80 if has_boons else 70, "Room healing matches the current run boons")


func test_boons_carry_to_the_next_floor_and_reset_on_replay_and_new_run() -> void:
	_start_main()
	for offer in OFFERS:
		_choose(offer)
	main.boss.take_damage(main.boss.get_current_hp(), player)
	var old_target := _spawn_adjacent_poison_target()
	if old_target == null:
		return
	_fire_adjacent_on_fixed_tick()
	check_eq(old_target.get_current_hp(), 90, "The volley hits the old-floor target once")
	check(main._arrow_poison_by_target.has(old_target), "The old-floor target is alive and poisoned at the stairs")
	var old_shots := main.get_tree().get_nodes_in_group(Projectile.GROUP_NAME)
	check(not old_shots.is_empty(), "At least one arrow is still in flight at the stairs")
	for shot in old_shots:
		check(shot.is_active() and shot.traveled_px > 0.0, "The departing floor has a live arrow in flight")
	check(main.descend_stairs().get("ok", false), "The run advances to the next floor")
	check_eq(main.current_floor, 2, "The same run reaches floor 2")
	check(main._arrow_poison_by_target.is_empty(), "Floor transition clears pending arrow poison")
	for shot in old_shots:
		check(shot.is_queued_for_deletion(), "Floor transition queues old arrows for deletion")
	var new_targets := main._combat_targets_by_cell.values()
	new_targets.append(main.boss)
	var new_floor_hp := {player: player.get_current_hp()}
	for target in new_targets:
		target.process_mode = Node.PROCESS_MODE_DISABLED
		new_floor_hp[target] = target.get_current_hp()
	main.advance_fixed_ticks(Main.ARROW_POISON_INTERVAL_TICKS)
	check(main.get_tree().get_nodes_in_group(Projectile.GROUP_NAME).is_empty(), "No old arrow persists into the new floor's ticks")
	check(main._arrow_poison_by_target.is_empty(), "No arrow poison remains after its next scheduled tick")
	check_eq(old_target.get_current_hp(), 90, "Pending poison does not damage the old target after taking the stairs")
	for target in new_floor_hp:
		check_eq(target.get_current_hp(), new_floor_hp[target], "Old attacks do not damage actors on the new floor")
	_check_volley(true)
	main.advance_fixed_tick()
	check(main.run_manager.end_run(false, "test").get("ok", false), "End the original run")
	check(main.replay_last_run().get("ok", false), "Replay starts a clean floor 1")
	_check_volley(false)
	for offer in OFFERS:
		_choose(offer)
	check(main.run_manager.end_run(false, "test").get("ok", false), "End the replay")
	check(main.start_run(43, Main.DEFAULT_RUN_CONFIG).get("ok", false), "Start a new run")
	_check_volley(false)


func test_enemy_arrows_do_not_inherit_player_boons() -> void:
	_start_main()
	for offer in OFFERS:
		_choose(offer)
	var room_index := main.room_types.find(RoomTypesScript.Type.COMBAT)
	_enter_final_wave(room_index)
	var spitter: Enemy = null
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if spitter == null and cell != player.cell and player.is_cell_passable(cell) \
					and main._get_attack_target_at_cell(cell) == null:
				spitter = main._spawn_enemy_for_archetype(cell, 20, Enemy.Archetype.SPITTER, room_index).get("enemy")
	check(spitter != null, "A Spitter can be placed in the combat room")
	if spitter == null:
		return
	# A freshly spawned wave enemy may not have turned yet.
	if spitter.facing_direction == Vector2i.ZERO:
		spitter.facing_direction = Vector2i.RIGHT
	check(spitter._fire_spitter_projectile(player, main.combat_manager), "An enemy can fire its usual arrow")
	var shots := main.get_tree().get_nodes_in_group(Enemy.ENEMY_PROJECTILE_GROUP)
	check_eq(shots.size(), 1, "The enemy fires one arrow even while the player has Triple Shot")
	if shots.size() == 1:
		check_eq(shots[0].pierce_count, 0, "Enemy arrows do not pierce")
		check_eq(shots[0].bounce_count, 0, "Enemy arrows do not ricochet")
		check(not shots[0].poisonous, "Enemy arrows do not use the player's poison boon")


func test_recorded_boon_choice_replays_the_same_seeded_offer_and_shot() -> void:
	# Preserve the original seed and chest location of this replay fixture.
	_start_main(3, 4, false)
	var chest: TreasureChest = main.get_treasure_chests()[0]
	var offers := chest.get_loot_items()
	var poison_slot := -1
	for index in offers.size():
		if offers[index]["offer_id"] == "poison_arrows":
			poison_slot = index
	check(poison_slot >= 0, "Seed 42 offers Poison Arrows")
	if poison_slot < 0:
		return
	# Seed 42 connects the start and treasure rooms straight north along the corridor.
	main.set_tick_input(Vector2i.UP)
	for _tick in 150:
		if chest.can_interact(player.cell):
			break
		main.advance_fixed_tick()
	main.clear_tick_input()
	check(chest.can_interact(player.cell), "Recorded movement reaches the treasure chest")
	if not chest.can_interact(player.cell):
		return
	var trace: Array = []
	player.projectile_fired.connect(func(shot: Projectile, _direction: Vector2i) -> void:
		trace.append([main.current_tick, shot.cell, shot.velocity_dir, shot.poisonous])
	)
	main.try_interact_with_chest()
	check(main.chest_loot_ui.choose_offer_at(poison_slot).get("ok", false), "Choose the seeded poison offer")
	main.chest_loot_ui.close_chest()
	var choice_tick := main.current_tick
	_fire_adjacent_on_fixed_tick()
	main.advance_fixed_ticks(40)
	var original_trace := trace.duplicate(true)
	var original_state := [player.cell, player.get_current_hp(), chest.get_chosen_offer_id()]
	check_eq(original_trace.size(), 1, "The original input fires one arrow")
	if original_trace.size() == 1:
		check(original_trace[0][3], "The original arrow has the chosen poison boon")
	check(main.run_manager.end_run(false, "test").get("ok", false), "Save the original inputs and chest choice")
	check(main.replay_last_run().get("ok", false), "Replay the saved run")
	trace.clear()
	chest = main.get_treasure_chests()[0]
	check_eq(chest.get_loot_items(), offers, "Replay rolls the same three offers in the same order")
	main.advance_fixed_ticks(choice_tick)
	check_eq(chest.get_chosen_offer_id(), "", "The boon has not applied before the recorded tick")
	main.advance_fixed_ticks(42)
	check_eq(trace, original_trace, "Replay applies the boon before firing on the recorded tick")
	check_eq([player.cell, player.get_current_hp(), chest.get_chosen_offer_id()], original_state,
		"Replay reaches the same position, HP and chosen reward using the saved inputs")
