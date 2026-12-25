extends "res://tests/test_case.gd"
## Regression tests for Active Skills (`fan_shot` Q, `explosive_arrow` E),
## shared HUD/Shop schema, Warrior compatibility, hurtboxes, and 60 Hz replay (Issue #130).

const MainScene := preload("res://main.tscn")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")

var main: Main
var records_dir: String = ""


class MultiCellBossMock extends Node2D:
	var cell: Vector2i = Vector2i.ZERO
	var _occupied: Array[Vector2i] = []
	var _hp: int = 200
	var _max_hp: int = 200

	func setup_cells(cells: Array[Vector2i], hp: int = 200) -> void:
		_occupied = cells.duplicate()
		cell = cells[0]
		_hp = hp
		_max_hp = hp

	func get_cell() -> Vector2i:
		return cell

	func get_occupied_cells() -> Array[Vector2i]:
		return _occupied.duplicate()

	func is_alive() -> bool:
		return _hp > 0

	func get_current_hp() -> int:
		return _hp

	func get_max_hp() -> int:
		return _max_hp

	func take_damage(amount: int, _source: Node = null) -> Dictionary:
		if amount <= 0 or _hp <= 0:
			return {"ok": false, "hp": _hp, "error": "invalid"}
		_hp = maxi(_hp - amount, 0)
		return {"ok": true, "hp": _hp, "error": ""}


func before_each() -> void:
	records_dir = "user://test_active_skills_%d" % Time.get_ticks_usec()


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null
	if not records_dir.is_empty():
		_remove_dir(records_dir)
		records_dir = ""


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _spawn_main(run_seed: int = 42, character: String = PlayerCharacters.RANGER) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	var config := PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, character)
	var started: Dictionary = main.start_run(run_seed, config)
	check(bool(started.get("ok", false)), "test run starts: %s" % str(started.get("error", "")))


func _prepare_boss_arena(character: String = PlayerCharacters.RANGER) -> Vector2i:
	await _spawn_main(42, character)
	var room := main.room_types.find(RoomTypes.Type.BOSS)
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			main._obstacle_at.erase(at)
			if main.dungeon_grid.is_cell_solid(at):
				main.dungeon_grid.set_cell_solid(at, false)
	if is_instance_valid(main.boss):
		main.boss.cell = rect.position
		main.boss.position = main.dungeon_grid.cell_center(rect.position)
		main.boss.process_mode = Node.PROCESS_MODE_DISABLED
	var origin := rect.get_center()
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main.room_controller.on_player_moved(origin)
	main._finish_boss_intro()
	main.camera_director.intro_active = false
	main.player.auto_target_enabled = false
	main.player.set_facing_direction(Vector2i.RIGHT)
	return origin


func _spawn_arena_enemy(at: Vector2i, hp: int = 100) -> Enemy:
	var res: Dictionary = main.spawn_enemy(at, hp)
	check(bool(res.get("ok", false)), "spawn enemy at %s" % [at])
	var enemy: Enemy = res["enemy"]
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy._move_cooldown = 999.0
	enemy._attack_cooldown = 999.0
	return enemy


func _press_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	main._unhandled_input(ev)


func test_schema_fields_and_read_only_getters() -> void:
	await _spawn_main()
	var skills: Array[Dictionary] = main.player.get_active_skills()
	check_eq(skills.size(), 3, "ranger exposes 3 active skills")
	var expected_keys := [
		"id", "name", "description", "key",
		"cooldown_ticks", "cooldown_seconds", "icon", "charges", "target_type",
	]
	for entry in skills:
		check(entry.is_read_only(), "schema dictionary is read-only for HUD/Shop")
		for k in expected_keys:
			check(entry.has(k), "schema includes %s" % k)
		check(entry["id"] is StringName, "id is StringName")
		check(entry["name"] is String and not str(entry["name"]).is_empty(), "name is non-empty String")
		check(entry["description"] is String and not str(entry["description"]).is_empty(), "description is non-empty String")
		check(entry["key"] is String, "key is String")
		check(typeof(entry["cooldown_ticks"]) == TYPE_INT and int(entry["cooldown_ticks"]) > 0, "cooldown_ticks > 0")
		check(typeof(entry["cooldown_seconds"]) == TYPE_FLOAT, "cooldown_seconds is float")
		check(is_equal_approx(float(entry["cooldown_seconds"]), float(entry["cooldown_ticks"]) / 60.0),
			"cooldown_seconds matches cooldown_ticks / 60")
		check(entry["icon"] is Texture2D and entry["icon"] != null, "icon Texture2D is populated")
		check(typeof(entry["charges"]) == TYPE_INT and int(entry["charges"]) >= 1, "charges >= 1")
		check(entry["target_type"] is StringName, "target_type is StringName")

	check_eq(skills[0]["id"], ActiveSkillsScript.FAN_SHOT_ID, "skill 1 is fan_shot")
	check_eq(skills[0]["key"], "Q", "fan_shot bound to Q")
	check_eq(skills[1]["id"], ActiveSkillsScript.EXPLOSIVE_ARROW_ID, "skill 2 is explosive_arrow")
	check_eq(skills[1]["key"], "E", "explosive_arrow bound to E")
	check_eq(skills[2]["id"], ActiveSkillsScript.ARROW_RAIN_ID, "skill 3 is arrow_rain")
	check_eq(skills[2]["key"], "C", "arrow_rain bound to C")
	check_eq(main.player.get_skill_cooldown_remaining(&"fan_shot"), 0.0, "fan_shot starts ready")
	check_eq(main.player.get_skill_cooldown_ratio(&"fan_shot"), 0.0, "fan_shot cooldown ratio starts at 0.0")
	check(main.player.is_skill_ready(&"fan_shot"), "fan_shot is_skill_ready true")
	check(main.player.is_skill_ready(&"explosive_arrow"), "explosive_arrow is_skill_ready true")
	check(main.player.is_skill_ready(&"arrow_rain"), "arrow_rain is_skill_ready true")


func test_fan_shot_q_fires_three_and_stacks_with_triple_shot() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER)
	var fired: Array = []
	main.player.projectile_fired.connect(func(proj: Node, _dir: Vector2i) -> void:
		fired.append(proj)
	)
	var sounds: Array[int] = []
	main.player.attack_succeeded.connect(func(step: int) -> void: sounds.append(step))
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_Q)
	main.advance_fixed_tick()
	check_eq(fired.size(), 3, "Q fires 3 projectiles without triple_shot")
	check_eq(sounds, [-1] as Array[int], "one skill use asks for one shot sound")

	var angles: Array[float] = []
	for proj in fired:
		angles.append(Vector2.RIGHT.angle_to((proj as Projectile).get_flight_direction()))
	angles.sort()
	check(absf(angles[0] - deg_to_rad(-15.0)) < 0.01, "left arrow angled -15 deg")
	check(absf(angles[1]) < 0.01, "center arrow angled 0 deg")
	check(absf(angles[2] - deg_to_rad(15.0)) < 0.01, "right arrow angled +15 deg")

	# Stack with Triple Shot chest boon -> 5 distinct arrows in controlled +/-24 deg fan.
	main.player.reset_active_skill_cooldowns()
	var offer_res: Dictionary = TreasureChoiceScript.apply_offer("triple_shot", {"player": main.player})
	check(bool(offer_res.get("ok", false)), "triple_shot boon applies")
	fired.clear()
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_Q)
	main.advance_fixed_tick()
	check_eq(fired.size(), 5, "Q with triple_shot boon fires 5 projectiles")

	var stacked_angles: Array[float] = []
	for proj in fired:
		stacked_angles.append(Vector2.RIGHT.angle_to((proj as Projectile).get_flight_direction()))
	stacked_angles.sort()
	for i in range(stacked_angles.size() - 1):
		check(stacked_angles[i + 1] - stacked_angles[i] > deg_to_rad(8.0),
			"stacked fan arrows do not overlap")
	check(absf(stacked_angles[0] - deg_to_rad(-24.0)) < 0.01, "outermost stacked arrow at -24 deg")
	check(absf(stacked_angles[4] - deg_to_rad(24.0)) < 0.01, "outermost stacked arrow at +24 deg")


func test_explosive_arrow_e_detonates_on_hit_and_wall_and_ignores_player() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER)
	# 1) Point-blank enemy at 1 tile right + bystander 1 tile above it (within 1.5 radius).
	var enemy_a := _spawn_arena_enemy(origin + Vector2i(1, 0), 100)
	var enemy_b := _spawn_arena_enemy(origin + Vector2i(1, -1), 100)
	var far_enemy := _spawn_arena_enemy(origin + Vector2i(4, 0), 100)
	var detonation_cells: Array[Vector2i] = []
	var fired: Array = []
	main.player.projectile_fired.connect(func(proj: Node, _dir: Vector2i) -> void:
		fired.append(proj)
		(proj as Projectile).detonated.connect(func(c: Vector2i) -> void:
			detonation_cells.append(c)
		)
	)
	var start_hp: int = main.player.get_current_hp()
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_E)
	main.advance_fixed_ticks(8)
	check_eq(fired.size(), 1, "E fires 1 explosive projectile")
	check_eq(detonation_cells.size(), 1, "explosive arrow detonates exactly once (no infinite chaining)")
	check_eq(main.player.get_current_hp(), start_hp, "explosive arrow never damages the player")
	check(enemy_a.get_current_hp() < 100, "direct target takes explosive AoE damage")
	check_eq(enemy_a.get_current_hp(), enemy_b.get_current_hp(), "bystander within 1.5 tiles takes equal AoE damage")
	check_eq(far_enemy.get_current_hp(), 100, "enemy outside 1.5-tile radius is unharmed")

	# 2) Solid wall/pillar detonation damages adjacent enemy within 1.5 tiles.
	main.player.reset_active_skill_cooldowns()
	var wall_cell := origin + Vector2i(3, 0)
	main.dungeon_grid.set_cell_solid(wall_cell, true)
	var wall_adjacent := _spawn_arena_enemy(origin + Vector2i(2, 1), 100)
	detonation_cells.clear()
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_E)
	main.advance_fixed_ticks(16)
	check_eq(detonation_cells.size(), 1, "wall impact triggers single detonation")
	check(wall_adjacent.get_current_hp() < 100, "enemy near wall impact takes AoE damage")
	check_eq(main.player.get_current_hp(), start_hp, "wall detonation ignores player")

	# 3) Multi-cell Boss hurtbox (simulating #147 Boss scaling).
	main.player.reset_active_skill_cooldowns()
	main.dungeon_grid.set_cell_solid(wall_cell, false)
	var scaled_boss := MultiCellBossMock.new()
	main.dungeon_renderer.add_child(scaled_boss)
	# Anchor cell is (origin + 3, 2) out of 1.5 range, but hurtbox extends to (origin + 2, 0).
	scaled_boss.setup_cells([
		origin + Vector2i(3, 2),
		origin + Vector2i(2, 0),
		origin + Vector2i(3, 0),
	], 200)
	main._combat_group.append(scaled_boss)
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_E)
	main.advance_fixed_ticks(16)
	check(scaled_boss.get_current_hp() < 200, "scaled multi-cell boss hurtbox takes explosive arrow damage")


func test_cooldown_steps_strictly_on_fixed_ticks_and_resets_on_floor_advance() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER)
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_Q)
	main.advance_fixed_tick()

	var total_cd := ActiveSkillsScript.FAN_SHOT_COOLDOWN_TICKS
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), total_cd,
		"fan_shot enters full tick cooldown")
	check(is_equal_approx(main.player.get_skill_cooldown_ratio(&"fan_shot"), 1.0),
		"cooldown ratio starts at 1.0")
	check(not main.player.is_skill_ready(&"fan_shot"), "fan_shot not ready on cooldown")

	# Wall-clock _process must NOT decrement skill cooldowns.
	main.player._process(2.0)
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), total_cd,
		"wall-clock _process does not step skill cooldown")

	# Pressing Q while on cooldown is ignored.
	var fired_while_cd: Array = []
	main.player.projectile_fired.connect(func(proj: Node, _dir: Vector2i) -> void:
		fired_while_cd.append(proj)
	)
	_press_key(KEY_Q)
	main.advance_fixed_tick()
	check_eq(fired_while_cd.size(), 0, "pressing Q while on cooldown fires nothing")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), total_cd - 1,
		"one fixed tick decrements cooldown by 1 tick")

	# Complete the remaining cooldown ticks at 60 Hz.
	main.advance_fixed_ticks(total_cd - 1)
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), 0,
		"cooldown reaches 0 after remaining ticks")
	check_eq(main.player.get_skill_cooldown_ratio(&"fan_shot"), 0.0,
		"cooldown ratio returns to 0.0 when ready")
	check(main.player.is_skill_ready(&"fan_shot"), "fan_shot is ready again")

	# Trigger both skills, then transition to floor 2 -> cooldowns reset to 0.
	_press_key(KEY_Q)
	_press_key(KEY_E)
	main.advance_fixed_tick()
	check(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot") > 0, "Q on cooldown before floor change")
	check(main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow") > 0, "E on cooldown before floor change")
	var floor_res: Dictionary = main.run_manager.start_next_floor()
	check(bool(floor_res.get("ok", false)), "advance to floor 2")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), 0,
		"Q cooldown resets to 0 on floor transition")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow"), 0,
		"E cooldown resets to 0 on floor transition")


func test_skills_work_for_both_ranger_and_warrior() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.WARRIOR)
	check(main.player.is_melee(), "warrior is melee")
	var close_enemy := _spawn_arena_enemy(origin + Vector2i(2, 0), 100)
	var fired: Array = []
	var spawned_pierce: Array[int] = []
	main.player.projectile_fired.connect(func(proj: Node, _dir: Vector2i) -> void:
		fired.append(proj)
		spawned_pierce.append((proj as Projectile).pierce_count)
	)
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_Q)
	main.advance_fixed_ticks(12)
	check_eq(fired.size(), 3, "Warrior Q fires 3 short-range blade fan projectiles")
	var first_fan := fired[0] as Projectile
	check_eq(first_fan.vfx_style, &"blade_fan", "Warrior Q uses blade_fan style")
	check(is_equal_approx(ActiveSkillsScript.FAN_SHOT_WARRIOR_RANGE_CELLS, 5.0), "Warrior Q range is 5.0 cells")
	check_eq(spawned_pierce[0], 1, "Warrior blade_fan pierces 1 enemy")
	check(is_equal_approx(ActiveSkillsScript.EXPLOSIVE_ARROW_WARRIOR_DAMAGE_MULT, 2.0), "Warrior E damage mult is 2.0")
	check(close_enemy.get_current_hp() < 100, "Warrior Q damages enemy in range")

	fired.clear()
	var bomb_enemy := _spawn_arena_enemy(origin + Vector2i(3, 0), 100)
	var warrior_hp := main.player.get_current_hp()
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_E)
	main.advance_fixed_ticks(16)
	check_eq(fired.size(), 1, "Warrior E throws 1 explosive bomb projectile")
	check_eq((fired[0] as Projectile).vfx_style, &"bomb", "Warrior E uses bomb style")
	check(bomb_enemy.get_current_hp() < 100, "Warrior E deals AoE damage to enemy")
	check_eq(main.player.get_current_hp(), warrior_hp, "Warrior E ignores Warrior")


func test_deterministic_60hz_replay_parity() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER)
	var dummy := _spawn_arena_enemy(origin + Vector2i(3, 0), 120)
	check_eq(RunManagerScript.GAMEPLAY_VERSION, 23, "GAMEPLAY_VERSION bumped to 23")

	# Tick 0: press Q (fan_shot) aimed right, step right.
	main.set_tick_input(Vector2i.RIGHT, false, false, Vector2i.RIGHT, Vector2.RIGHT, [&"fan_shot"])
	main.advance_fixed_tick()
	# Tick 1..5: fly projectiles.
	main.clear_tick_input()
	main.advance_fixed_ticks(5)
	# Tick 6: press E (explosive_arrow) aimed right.
	main.set_tick_input(Vector2i.ZERO, false, false, Vector2i.RIGHT, Vector2.RIGHT, [&"explosive_arrow"])
	main.advance_fixed_tick()
	main.clear_tick_input()
	main.advance_fixed_ticks(15)

	var live_cell := main.player.cell
	var live_hp := main.player.get_current_hp()
	var live_dummy_hp := dummy.get_current_hp()
	var live_q_cd := main.player.get_skill_cooldown_ticks_remaining(&"fan_shot")
	var live_e_cd := main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow")
	var total_ticks := main.tick_counter
	check(live_dummy_hp < 120, "live run damaged target with skills")

	var inputs: Array = main.run_manager.current_run["inputs_by_tick"]
	check_eq(inputs[0].get("skills", []), ["fan_shot"], "tick 0 recorded fan_shot")
	check_eq(inputs[6].get("skills", []), ["explosive_arrow"], "tick 6 recorded explosive_arrow")

	check(main.run_manager.end_run(false, "skill replay test")["ok"], "live run ends")
	var replay_res: Dictionary = main.replay_last_run()
	check(bool(replay_res.get("ok", false)), "replay starts: %s" % str(replay_res.get("error", "")))

	# Recreate the same arena conditions at tick 0 before advancing replay ticks.
	var room := main.room_types.find(RoomTypes.Type.BOSS)
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			main._obstacle_at.erase(at)
			if main.dungeon_grid.is_cell_solid(at):
				main.dungeon_grid.set_cell_solid(at, false)
	if is_instance_valid(main.boss):
		main.boss.cell = rect.position
		main.boss.position = main.dungeon_grid.cell_center(rect.position)
		main.boss.process_mode = Node.PROCESS_MODE_DISABLED
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main.room_controller.on_player_moved(origin)
	main._finish_boss_intro()
	main.camera_director.intro_active = false
	main.player.auto_target_enabled = false
	main.player.set_facing_direction(Vector2i.RIGHT)
	var replay_dummy := _spawn_arena_enemy(origin + Vector2i(3, 0), 120)

	main.advance_fixed_ticks(total_ticks)
	check_eq(main.player.cell, live_cell, "replay matches player cell")
	check_eq(main.player.get_current_hp(), live_hp, "replay matches player HP")
	check_eq(replay_dummy.get_current_hp(), live_dummy_hp, "replay matches enemy HP after Q + E")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"), live_q_cd,
		"replay matches Q cooldown ticks")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow"), live_e_cd,
		"replay matches E cooldown ticks")

	# _exit_replay_mode_safely clears pending skill presses.
	main._queue_pending_skill(&"fan_shot")
	main._exit_replay_mode_safely()
	check(main._skills_pressed_pending.is_empty(), "_exit_replay_mode_safely clears pending skills")


class HurtboxRadiusMock extends Node2D:
	var cell: Vector2i = Vector2i.ZERO
	var _hurtbox_radius_px: float = 0.0
	var _hp: int = 200

	func setup_radius(target_cell: Vector2i, radius_px: float, world_pos: Vector2) -> void:
		cell = target_cell
		_hurtbox_radius_px = radius_px
		position = world_pos

	func get_cell() -> Vector2i:
		return cell

	func get_hurtbox_radius_px() -> float:
		return _hurtbox_radius_px

	func is_alive() -> bool:
		return _hp > 0

	func get_current_hp() -> int:
		return _hp

	func take_damage(amount: int, _source: Node = null) -> Dictionary:
		if amount <= 0 or _hp <= 0:
			return {"ok": false, "hp": _hp, "error": "invalid"}
		_hp = maxi(_hp - amount, 0)
		return {"ok": true, "hp": _hp, "error": ""}


func test_unified_skill_localization_and_offset_explosion_coordinates() -> void:
	var prev_locale := L10n.get_locale()
	for loc in [L10n.LOCALE_VI, L10n.LOCALE_EN]:
		L10n.set_locale(loc, false)
		for skill_id in [ActiveSkillsScript.FAN_SHOT_ID, ActiveSkillsScript.EXPLOSIVE_ARROW_ID]:
			var def := ActiveSkillsScript.get_definition(skill_id)
			var info := HudIcons.item_info(String(skill_id))
			check_eq(str(def["name"]), str(info[0]), "ActiveSkills and HudIcons share localized name (%s/%s)" % [loc, skill_id])
			check_eq(str(def["description"]), str(info[2]), "ActiveSkills and HudIcons share localized description (%s/%s)" % [loc, skill_id])
	L10n.set_locale(prev_locale, false)

	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER)
	# Offset dungeon_renderer far from world origin to prove coordinate-space consistency.
	main.dungeon_renderer.position = Vector2(320.0, 240.0)
	var target_cell := origin + Vector2i(3, 0)
	var target_mock := HurtboxRadiusMock.new()
	main.dungeon_renderer.add_child(target_mock)
	target_mock.setup_radius(target_cell, float(DungeonGrid.CELL_SIZE) * 1.1, main.dungeon_grid.cell_center(target_cell))

	var proj := Projectile.new()
	var setup_res := proj.setup(main.player, Vector2.RIGHT, main.dungeon_grid, main.combat_manager, 25, 8.0)
	check(bool(setup_res.get("ok", false)), "mock projectile setup succeeds")
	proj.cell = origin + Vector2i(1, 0)
	check(Vector2(target_cell - proj.cell).length() > 1.5, "cell center distance exceeds 1.5 so hurtbox radius path is exercised")
	check(main._is_target_in_explosion_radius(proj, target_mock, proj.cell, 1.5),
		"hurtbox radius check converts blast center into global space when dungeon_renderer is offset")
	proj.free()
