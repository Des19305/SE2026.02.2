extends "res://tests/test_case.gd"
## Warrior: character data, swing, combo, dash slash and replay (Issue #146).

const MainScene := preload("res://main.tscn")
const MenuScene := preload("res://scenes/ui/main_menu.tscn")
const RunConfigValidator := preload("res://scripts/run_management/run_config_validator.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const TICK := Main.FIXED_TICK_SECONDS
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var main: Main
var menu: MainMenu
var records_dir: String


func _load_main() -> void:
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	await (Engine.get_main_loop() as SceneTree).process_frame


func _start(seed_value: int = 42, character: String = PlayerCharacters.WARRIOR) -> void:
	records_dir = "user://test_melee/%d" % Time.get_ticks_usec()
	await _load_main()
	var config := PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, character)
	check(main.start_run(seed_value, config)["ok"], "start melee test run")


func after_each() -> void:
	Main.take_queued_start_seed()
	if is_instance_valid(menu):
		menu.queue_free()
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		var dir := DirAccess.open(records_dir)
		if dir != null:
			for file in dir.get_files():
				dir.remove(file)
			DirAccess.remove_absolute(records_dir)


## Moves the player to the middle of the (13x9) boss room, emptied of everything.
func _arena(character: String = PlayerCharacters.WARRIOR) -> Vector2i:
	await _start(42, character)
	var room := main.room_types.find(RoomTypes.Type.BOSS)
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			main._obstacle_at.erase(at)
			if main.dungeon_grid.is_cell_solid(at):
				main.dungeon_grid.set_cell_solid(at, false)
	main.boss.cell = rect.position
	main.boss.process_mode = Node.PROCESS_MODE_DISABLED
	var origin := rect.get_center()
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	return origin


func _dummy(at: Vector2i, hp: int = 500) -> Enemy:
	var enemy: Enemy = main.spawn_enemy(at, hp)["enemy"]
	# The arena room was never entered, so its enemies start dormant.
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	return enemy


func _swing(direction: Vector2i) -> Dictionary:
	main.player._attack_cooldown = 0.0
	return main.player.step_tick(TICK, Vector2i.ZERO, true, false, direction, Vector2(direction))["attack"]


func _dash(direction: Vector2i) -> bool:
	main.player._dash_cooldown_ticks_remaining = 0
	main.player._dash_active_ticks_remaining = 0
	return main.player.step_tick(TICK, direction, false, true)["dashed"]


func test_character_config_is_validated_and_default_is_unchanged() -> void:
	for bad in ["", "mage", 1, true, null]:
		var config := Main.DEFAULT_RUN_CONFIG.duplicate()
		config[PlayerCharacters.CONFIG_KEY] = bad
		check(RunConfigValidator.validate(1, config) != "", "reject character %s" % str(bad))
	for id in PlayerCharacters.IDS:
		check_eq(RunConfigValidator.validate(1, PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, id)), "", "accept %s" % id)
	check_eq(PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, PlayerCharacters.RANGER), Main.DEFAULT_RUN_CONFIG,
		"ranger configs stay identical to older records")
	check_eq(PlayerCharacters.from_config({}), PlayerCharacters.RANGER, "missing key plays as the ranger")


func test_stats_and_look_follow_the_character() -> void:
	await _start()
	check_eq([main.player.get_current_hp(), main.player.get_max_hp(), main.player.get_attack_damage()], [160, 160, 20], "warrior stats")
	check(is_equal_approx(main.player.get_attack_interval(), 0.45), "warrior swings every 0.45 s")
	check_eq(main.player.get_equipment_visual(), {"skin_id": "knight_m", "weapon_id": "sword"}, "knight with a sword")
	main.inventory_manager.add_item("leather_cap", 1)
	check(main.equipment_manager.equip_item("leather_cap", "helmet")["ok"], "warrior wears a helmet")
	check_eq(main.player.get_max_hp(), 170, "equipment adds to the warrior's HP")
	check_eq(main.player.get_equipment_visual()["weapon_id"], "sword", "armour keeps the sword")
	check(main.start_run_with_seed(7)["ok"], "restart from the pause menu")
	check_eq(main.player.player_class, PlayerCharacters.WARRIOR, "restart keeps the character")
	check_eq(main.player.get_max_hp(), 160, "restart resets HP to the warrior's base")
	check(main.start_run_with_seed(7, PlayerCharacters.RANGER)["ok"], "start as the ranger")
	check_eq([main.player.get_max_hp(), main.player.get_attack_damage()], [100, 10], "ranger stats are back")
	check(main.player.get_equipment_visual()["weapon_id"] != "sword", "ranger carries no sword")
	check(not main.run_manager.current_run["config"].has(PlayerCharacters.CONFIG_KEY), "ranger run has no character key")


func test_play_again_keeps_the_character() -> void:
	await _start()
	check(main.run_manager.end_run(false, "test")["ok"], "end run")
	main._on_result_popup_new_run_requested()
	check_eq(main.player.player_class, PlayerCharacters.WARRIOR, "Play Again keeps the warrior")
	check_eq(main.player.get_max_hp(), 160, "Play Again starts with full warrior HP")


func test_swing_hits_every_enemy_in_front_once() -> void:
	var origin := await _arena()
	var front := _dummy(origin + Vector2i(1, 0))
	var up := _dummy(origin + Vector2i(1, -1))
	var down := _dummy(origin + Vector2i(1, 1))
	var side := _dummy(origin + Vector2i(0, -1))
	var behind := _dummy(origin + Vector2i(-1, 0))
	var far := _dummy(origin + Vector2i(2, 0))
	var result := _swing(Vector2i.RIGHT)
	check(result["ok"], "swing starts")
	for enemy in [front, up, down]:
		check_eq(enemy.get_current_hp(), 480, "each enemy in the arc takes 20 once")
	for enemy in [side, behind, far]:
		check_eq(enemy.get_current_hp(), 500, "enemies outside the arc are unharmed")
	check(not main.player.step_tick(TICK, Vector2i.ZERO, true, false, Vector2i.RIGHT)["attack"].get("ok", false), "cooldown blocks the next swing")
	check_eq(front.get_current_hp(), 480, "no damage while on cooldown")
	# Diagonal swing: the front cell and both of its neighbours.
	check(_swing(Vector2i(1, -1))["ok"], "diagonal swing")
	check_eq([side.get_current_hp(), up.get_current_hp(), front.get_current_hp(), down.get_current_hp()], [480, 460, 460, 480], "diagonal arc")


func test_swing_hits_boss_and_an_overlapping_enemy() -> void:
	var origin := await _arena()
	main.boss.process_mode = Node.PROCESS_MODE_INHERIT
	main.boss.cell = origin + Vector2i(0, 1)
	var boss_hp: int = main.boss.get_current_hp()
	var rusher := _dummy(origin + Vector2i(3, 0))
	main._combat_targets_by_cell.erase(rusher.cell)
	rusher.cell = origin
	main._overlapping_enemies[rusher] = true
	check(_swing(Vector2i.DOWN)["ok"], "swing at the boss")
	check_eq(main.boss.get_current_hp(), boss_hp - 20, "boss takes one hit")
	check_eq(rusher.get_current_hp(), 480, "an enemy on the player's cell is hit once")


func test_swing_does_not_cross_walls() -> void:
	var origin := await _arena()
	var target := origin + Vector2i(1, 1)
	var enemy := _dummy(target)
	main.dungeon_grid.set_cell_solid(origin + Vector2i(1, 0), true)
	_swing(Vector2i(1, 1))
	check_eq(enemy.get_current_hp(), 480, "one open side leaves room for the blade")
	main.dungeon_grid.set_cell_solid(origin + Vector2i(0, 1), true)
	_swing(Vector2i(1, 1))
	check_eq(enemy.get_current_hp(), 480, "a closed corner stops the blade")
	var guarded := _dummy(origin + Vector2i(-1, 0))
	main.player.set_locked_doors([guarded.cell])
	_swing(Vector2i.LEFT)
	check_eq(guarded.get_current_hp(), 500, "a locked door stops the blade")


func test_combo_finisher_and_reset() -> void:
	var origin := await _arena()
	var enemy := _dummy(origin + Vector2i(1, 0))
	var damages: Array = []
	for i in 4:
		damages.append(_swing(Vector2i.RIGHT)["damage"])
	check_eq(damages, [20, 20, 30, 20], "every third swing in a row is stronger")
	check_eq(enemy.get_current_hp(), 500 - 90, "combo damage reaches the enemy")
	for i in MeleeAttack.COMBO_WINDOW_TICKS + 1:
		main.player.step_tick(TICK)
	_swing(Vector2i.RIGHT)
	check_eq(_swing(Vector2i.RIGHT)["damage"], 20, "waiting too long restarts the combo")


func test_swing_breaks_crates() -> void:
	var origin := await _arena()
	var at := origin + Vector2i(1, 0)
	main._obstacle_at[at] = {"kind": RoomObstacles.Kind.CRATE, "hits": RoomObstacles.CRATE_HITS, "loot": {}}
	main.dungeon_grid.set_cell_solid(at, true)
	for i in RoomObstacles.CRATE_HITS:
		check(main._obstacle_at.has(at), "crate stands before hit %d" % (i + 1))
		_swing(Vector2i.RIGHT)
	check(not main._obstacle_at.has(at) and main.dungeon_grid.is_walkable(at), "crate breaks like with arrows")


func test_dash_cuts_through_each_enemy_once() -> void:
	var origin := await _arena()
	var first := _dummy(origin + Vector2i(1, 0))
	var second := _dummy(origin + Vector2i(2, 0))
	var aside := _dummy(origin + Vector2i(1, 1))
	var far_aside := _dummy(origin + Vector2i(1, 2))
	check(_dash(Vector2i.RIGHT), "dash through two enemies")
	check_eq(main.player.cell, origin + Vector2i(3, 0), "land behind them")
	check_eq([first.get_current_hp(), second.get_current_hp()], [480, 480], "each enemy on the path takes one hit")
	check_eq(aside.get_current_hp(), 480, "enemy adjacent to the swept path takes one hit")
	check_eq(far_aside.get_current_hp(), 500, "enemy outside dash slash width is unharmed")
	check(main.player.is_invulnerable(), "still invulnerable while dashing")
	for i in 12:
		main.player.step_tick(TICK)
	check_eq(first.get_current_hp(), 480, "no second hit after the dash")


func test_dash_stops_at_walls_and_strikes_without_landing() -> void:
	var origin := await _arena()
	check(_dash(Vector2i.RIGHT), "free dash")
	check_eq(main.player.cell, origin + Vector2i(3, 0), "warrior dashes three cells")
	var at := main.player.cell
	main.dungeon_grid.set_cell_solid(at + Vector2i(0, 2), true)
	var enemy := _dummy(at + Vector2i(0, 1))
	check(_dash(Vector2i.DOWN), "an enemy against a wall is still struck")
	check_eq(main.player.cell, at, "no free cell behind it: stay in place")
	check_eq(enemy.get_current_hp(), 480, "strike lands once")
	main.dungeon_grid.set_cell_solid(at + Vector2i(0, -1), true)
	check(not _dash(Vector2i.UP), "a wall blocks the dash")
	check_eq(main.player.get_dash_cooldown_ticks(), 0, "a blocked dash costs nothing")


func test_ranger_dash_and_attack_are_unchanged() -> void:
	var origin := await _arena(PlayerCharacters.RANGER)
	check(_dash(Vector2i.RIGHT), "ranger dash")
	check_eq(main.player.cell, origin + Vector2i(2, 0), "ranger still dashes two cells")
	var enemy := _dummy(main.player.cell + Vector2i(1, 0))
	check(not _dash(Vector2i.RIGHT), "enemies block the ranger's dash")
	check_eq(enemy.get_current_hp(), 500, "ranger dash deals no damage")
	check(_swing(Vector2i.RIGHT).get("projectile") != null, "ranger attack is still an arrow")


func test_useless_offers_are_not_rolled_for_the_warrior() -> void:
	var excluded: Array = PlayerCharacters.find(PlayerCharacters.WARRIOR)["excluded_offers"]
	for seed_value in 300:
		var rng := RandomNumberGenerator.new()
		rng.seed = seed_value
		var ids := {}
		for offer in TreasureChoice.roll_offers(rng, true, excluded):
			ids[offer["offer_id"]] = true
		check_eq(ids.size(), 3, "three different offers")
		ids[ShopCatalog.roll(seed_value, 3, 1, excluded)[3]["id"]] = true
		for id in excluded:
			check(not ids.has(id), "%s is never offered" % id)


func test_menu_queues_the_selected_character() -> void:
	menu = MenuScene.instantiate()
	menu.records_dir = "user://test_melee_menu/%d" % Time.get_ticks_usec()
	menu.settings_path = ""
	(Engine.get_main_loop() as SceneTree).root.add_child(menu)
	await (Engine.get_main_loop() as SceneTree).process_frame
	menu.open_seed_entry()
	check_eq(menu.selected_character, PlayerCharacters.RANGER, "ranger is preselected")
	menu.character_buttons[PlayerCharacters.WARRIOR].pressed.emit()
	check_eq(menu.selected_character, PlayerCharacters.WARRIOR, "warrior button selects the warrior")
	menu.seed_input.text = "42"
	check(menu.validate_and_queue_seed(), "queue the seed")
	records_dir = "user://test_melee/%d" % Time.get_ticks_usec()
	await _load_main()
	check_eq(main.player.player_class, PlayerCharacters.WARRIOR, "the run starts as the warrior")
	check_eq(Main._queued_character, PlayerCharacters.DEFAULT_ID, "the choice is consumed")


func _walk_to_first_combat() -> int:
	var start := main.player.cell
	var seen := {start: start}
	var queue: Array[Vector2i] = [start]
	while not queue.is_empty():
		var cell: Vector2i = queue.pop_front()
		var room: int = main.room_controller.room_at(cell)
		if room >= 0 and main.room_types[room] == RoomTypes.Type.COMBAT:
			var path: Array[Vector2i] = []
			while cell != start:
				path.push_front(cell)
				cell = seen[cell]
			for next in path:
				for tick in 60:
					if main.player.cell == next:
						break
					main.set_tick_input(next - main.player.cell)
					main.advance_fixed_tick()
			return room if main.player.cell == path[-1] else -1
		for step in STEPS:
			var next: Vector2i = cell + step
			if not seen.has(next) and main.dungeon_grid.is_walkable(next):
				seen[next] = cell
				queue.append(next)
	return -1


func _snapshot() -> Array:
	var enemies: Array = []
	for target in main._get_auto_target_candidates():
		enemies.append([target.get_cell(), target.get_current_hp()])
	return [main.player.cell, main.player.get_current_hp(), main.player._combo_step,
		main.room_reward_manager.coins, main.inventory_manager.get_items(), main.get_enemies_defeated(), enemies]


func test_melee_run_replays_from_disk() -> void:
	await _start(3)
	var room := _walk_to_first_combat()
	check(room >= 0, "reach a combat room")
	if room < 0:
		return
	main.player.set_auto_target_enabled(true)
	var swings := [0]
	var dashes := [0]
	main.player.melee_swung.connect(func(_d, _c, _n, _s) -> void: swings[0] += 1)
	main.player.melee_dashed.connect(func(_f, _c, _n) -> void: dashes[0] += 1)
	for tick in 1800:
		if main.room_controller.get_state(room) == main.room_controller.State.CLEARED or not main.player.is_alive():
			break
		var goal: Vector2i = main.room_controller.get_room_rect(room).get_center()
		var target := main.player.find_nearest_valid_target()
		if target != null:
			goal = target.get_cell()
		var offset := goal - main.player.cell
		var adjacent := target != null and maxi(absi(offset.x), absi(offset.y)) <= 1
		var move := Vector2i.ZERO if adjacent else Vector2i(signi(offset.x), signi(offset.y))
		main.set_tick_input(move, adjacent, tick % 90 == 0)
		main.advance_fixed_tick()
	check_eq(main.room_controller.get_state(room), main.room_controller.State.CLEARED, "warrior clears a real combat room")
	check(swings[0] > 0 and dashes[0] > 0, "the run used swings and dashes")
	var expected := _snapshot()
	check(main.run_manager.end_run(false, "melee replay test")["ok"], "save the run")
	var ticks: int = main.run_manager.last_run["tick_count"]
	main.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await _load_main()
	check(main.replay_last_run()["ok"], "reload the run from disk")
	check_eq(main.player.player_class, PlayerCharacters.WARRIOR, "replay plays as the warrior")
	main.advance_fixed_ticks(ticks)
	check_eq(_snapshot(), expected, "same outcome after replay")


class _MockMultiCellBoss extends Node2D:
	var cell: Vector2i = Vector2i.ZERO
	var occupied: Array[Vector2i] = []
	var hp: int = 200
	var max_hp: int = 200

	func is_alive() -> bool:
		return hp > 0

	func get_cell() -> Vector2i:
		return cell

	func get_occupied_cells() -> Array[Vector2i]:
		return occupied

	func get_current_hp() -> int:
		return hp

	func take_damage(amount: int, _source: Node = null) -> Dictionary:
		hp = maxi(hp - amount, 0)
		return {"ok": true, "hp": hp, "defeated": hp == 0, "error": ""}


func test_warrior_combo_window_90_ticks_and_finisher_2_tile_reach() -> void:
	check_eq(PlayerCharacters.find(PlayerCharacters.WARRIOR)["max_hp"], 160, "warrior base max_hp is 160")
	check_eq(MeleeAttack.COMBO_WINDOW_TICKS, 90, "combo window is 90 ticks (1.5s)")

	var origin := await _arena()
	var far := _dummy(origin + Vector2i(2, 0))
	var res1 := _swing(Vector2i.RIGHT)
	check_eq(res1["combo_step"], 0, "first swing is step 0")
	check_eq(far.get_current_hp(), 500, "step 0 does not hit 2 tiles forward")
	var res2 := _swing(Vector2i.RIGHT)
	check_eq(res2["combo_step"], 1, "second swing is step 1")
	check_eq(far.get_current_hp(), 500, "step 1 does not hit 2 tiles forward")
	var res3 := _swing(Vector2i.RIGHT)
	check_eq(res3["combo_step"], 2, "third swing is finisher step 2")
	check(res3["cells"].has(origin + Vector2i(2, 0)), "finisher reaches 2 tiles straight forward")
	check_eq(far.get_current_hp(), 500 - 30, "finisher deals 30 damage at 2 tiles forward")

	# Wall at distance 1 blocks finisher from reaching distance 2.
	main.dungeon_grid.set_cell_solid(origin + Vector2i(1, 0), true)
	_swing(Vector2i.RIGHT)
	_swing(Vector2i.RIGHT)
	var blocked_res := _swing(Vector2i.RIGHT)
	check(not blocked_res["cells"].has(origin + Vector2i(2, 0)), "wall at 1 tile blocks 2-tile finisher")
	check_eq(far.get_current_hp(), 500 - 30, "enemy behind wall is unharmed")
	main.dungeon_grid.set_cell_solid(origin + Vector2i(1, 0), false)

	# Wall at distance 2 stops the finisher before entering the wall cell.
	main.dungeon_grid.set_cell_solid(origin + Vector2i(0, -2), true)
	_swing(Vector2i.UP)
	_swing(Vector2i.UP)
	var wall_at_two := _swing(Vector2i.UP)
	check(not wall_at_two["cells"].has(origin + Vector2i(0, -2)), "solid obstacle at 2 tiles is not reached")


func test_resolve_melee_hits_supports_multi_cell_hurtboxes() -> void:
	var origin := await _arena()
	var multi := _MockMultiCellBoss.new()
	multi.cell = origin + Vector2i(3, 0)
	multi.occupied = [
		origin + Vector2i(1, 0),
		origin + Vector2i(2, 0),
		origin + Vector2i(3, 0),
	]
	main.dungeon_renderer.add_child(multi)
	main._combat_group.append(multi)

	var swing_res := _swing(Vector2i.RIGHT)
	check(swing_res["ok"], "swing against multi-cell hurtbox succeeds")
	check_eq(multi.get_current_hp(), 200 - 20, "swing hits multi-cell target via get_occupied_cells() once")

	main._combat_group.erase(multi)
	multi.queue_free()


func test_warrior_sweep_angle_and_diagonal_dash_slash() -> void:
	check(is_equal_approx(Player.SLASH_SWEEP_ANGLE_START, -1.15), "sword sweep aligns with -1.15 slash start")
	var origin := await _arena()
	var corner_enemy := _dummy(origin + Vector2i(1, 0))
	var wall_blocked := _dummy(origin + Vector2i(1, -1))
	main.dungeon_grid.set_cell_solid(origin + Vector2i(0, -1), true)
	check(_dash(Vector2i(1, 1)), "diagonal dash succeeds")
	check_eq(corner_enemy.get_current_hp(), 480, "diagonal dash hits corner cell enemy once")
	check_eq(wall_blocked.get_current_hp(), 500, "enemy behind wall is not hit")


func test_dash_vfx_uses_dedicated_trail_and_skips_empty_cells() -> void:
	var origin := await _arena()
	# 1) Empty dash in all 4 directions spawns only 1 dash_trail matching direction and 0 slash/impact VFX.
	for dir: Vector2i in STEPS:
		for node in main.get_tree().get_nodes_in_group(&"combat_vfx"):
			node.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		main.player.cell = origin
		main.player.position = main.dungeon_grid.cell_center(origin)
		check(_dash(dir), "empty dash %s succeeds" % dir)
		var trails := 0
		var slashes := 0
		var impacts := 0
		for node in main.get_tree().get_nodes_in_group(&"combat_vfx"):
			if node.is_queued_for_deletion():
				continue
			var kind: StringName = node.get("effect_kind")
			if kind == &"dash_trail":
				trails += 1
				check((node.get("direction") as Vector2).is_equal_approx(Vector2(dir).normalized()),
					"dash_trail matches dash direction %s" % dir)
			elif kind == &"slash" or kind == &"slash_finisher":
				slashes += 1
			elif kind == &"impact":
				impacts += 1
		check_eq(trails, 1, "empty dash %s spawns exactly 1 dash_trail" % dir)
		check_eq(slashes, 0, "empty dash %s spawns 0 regular slash VFX" % dir)
		check_eq(impacts, 0, "empty dash %s spawns 0 impact VFX" % dir)

	# 2) Dash hitting enemies spawns 1 dash_trail, 0 slash VFX, and 1 impact per actually hit enemy.
	for node in main.get_tree().get_nodes_in_group(&"combat_vfx"):
		node.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	var on_path := _dummy(origin + Vector2i(1, 0))
	var off_axis := _dummy(origin + Vector2i(2, 1))
	check(_dash(Vector2i.RIGHT), "dash through enemies succeeds")
	check_eq(on_path.get_current_hp(), 480, "on-path enemy takes 1 hit")
	check_eq(off_axis.get_current_hp(), 480, "flanking enemy takes 1 hit")
	var hit_trails := 0
	var hit_slashes := 0
	var hit_impacts := 0
	for node in main.get_tree().get_nodes_in_group(&"combat_vfx"):
		if node.is_queued_for_deletion():
			continue
		var kind: StringName = node.get("effect_kind")
		if kind == &"dash_trail":
			hit_trails += 1
		elif kind == &"slash" or kind == &"slash_finisher":
			hit_slashes += 1
		elif kind == &"impact":
			hit_impacts += 1
	check_eq(hit_trails, 1, "hitting dash spawns 1 dash_trail")
	check_eq(hit_slashes, 0, "hitting dash does not reuse regular slash VFX")
	check_eq(hit_impacts, 2, "hitting dash spawns impact VFX only on the 2 hit enemies")


func test_burn_visual_origin_tracks_smooth_visual_position() -> void:
	var origin := await _arena()
	main.player.apply_burn(3.0, 2, 0.5)
	check(main.player.is_burning(), "player is burning")
	check(main.player._burn_fx_node != null and is_instance_valid(main.player._burn_fx_node),
		"burn fx node exists on warrior")
	check_eq(main.player._burn_fx_node.get_parent(), main.player._visual_sprite,
		"burn fx node is attached to visual sprite")
	# Simulate mid-step interpolation between old cell and new cell.
	var old_world := main.dungeon_grid.cell_center(origin)
	var new_world := main.dungeon_grid.cell_center(origin + Vector2i.RIGHT)
	main.player.position = new_world
	main.player._visual_world_position = old_world.lerp(new_world, 0.25)
	main.player._update_visual_sprite()
	var expected_world: Vector2 = main.player._visual_sprite.global_position - main.player.get_sprite_base_offset()
	check(main.player._burn_fx_node.global_position.is_equal_approx(expected_world),
		"burn fx node tracks smooth visual sprite position")
	check(not main.player._burn_fx_node.global_position.is_equal_approx(main.player.global_position),
		"burn fx node does not snap to logical position mid-step")
