extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const TICK := Main.FIXED_TICK_SECONDS
const STEPS := [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]
const MOVE_KEYS := [KEY_D, KEY_A, KEY_S, KEY_W]
const REPLAY_CONFIG := {
	"layout": "room_grid", "grid_cols": 3, "grid_rows": 3,
	"room_width": 13, "room_height": 9, "min_rooms": 3, "max_rooms": 3,
	"min_boss_distance": 1, "corridor_length": 2, "corridor_width": 3,
	"variable_room_shapes": true,
}

var main: Main
var records_dir: String


func before_each() -> void:
	records_dir = "user://test_pr_integration/%d" % Time.get_ticks_usec()


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.free()
	_remove_dir(records_dir)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)


func _create_main() -> void:
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	main.set_process(false)
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.sound_manager.toggle_mute()


func _tap_key(key: Key) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.keycode = key
	event.pressed = true
	main._unhandled_input(event)
	event.pressed = false
	main._unhandled_input(event)


func _tap_dash() -> void:
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_RIGHT
	event.pressed = true
	main._unhandled_input(event)
	event.pressed = false
	main._unhandled_input(event)


func _open_grid() -> DungeonGrid:
	var tiles: Array = []
	for y in 13:
		var row: Array = []
		for x in 17:
			row.append(0 if x == 0 or y == 0 or x == 16 or y == 12 else 1)
		tiles.append(row)
	return DungeonGrid.from_dungeon({
		"ok": true, "width": 17, "height": 13, "tiles": tiles,
		"start_cell": Vector2i(2, 6), "boss_cell": Vector2i(8, 6), "rooms": [],
	})["grid"]


func test_burst_respects_stun_recovery_and_other_attacks_and_shares_phase_two() -> void:
	var grid := _open_grid()
	var player := Player.new()
	player.setup(grid)
	player._current_hp = 10000
	var combat := CombatManager.new()
	var boss := Boss.new()
	boss.setup(grid, grid.boss_cell)
	boss.setup_ai(player, combat)
	boss.set_room_bounds(Rect2i(1, 1, 15, 11))
	boss.set_fixed_tick_managed(true)
	boss.set_encounter_seed(0)
	var summon_seed := boss._compute_minion_summon_seed()
	boss.take_damage(Boss.BOSS_MAX_HP / 2 + 1)
	boss._damage_multiplier = 1.50
	boss._burst_cooldown = 0.0
	var pillar := Vector2i(4, 6)
	grid.set_cell_solid(pillar, true)
	check(boss.start_room_charge(Vector2i.LEFT), "charge starts toward the pillar")
	check(not boss.start_energy_burst(), "charge warning blocks burst")
	for tick in Boss.BOSS_CHARGE_TELEGRAPH_TICKS:
		boss.step_tick(TICK)
	check(boss.is_charging(), "charge is travelling")
	check(not boss.start_energy_burst(), "active charge blocks burst")
	for tick in 120:
		if not boss.is_charging():
			break
		boss.step_tick(TICK)
	check_eq(boss.get_stun_ticks_remaining(), 90, "pillar collision starts the full stun")
	check_eq(boss._compute_minion_summon_seed(), summon_seed, "seed zero remains independent of Boss position")
	for tick in 90:
		check(not boss.start_energy_burst(), "burst rejected on stun tick %d" % tick)
		boss.step_tick(TICK)
	check(not boss.is_stunned(), "90 ticks exhaust stun")
	check(boss.start_energy_burst(), "burst can start after stun")
	check(not boss.start_ground_slam(player.cell), "slam cannot cancel the burst warning")
	check(not boss.start_room_charge(Vector2i.RIGHT), "charge cannot cancel the burst warning")
	var fired_damage: Array[int] = []
	boss.burst_attack_fired.connect(func(shots: Array) -> void:
		for shot in shots:
			fired_damage.append(shot.damage)
			shot.free()
	)
	for tick in 59:
		boss.step_tick(TICK)
	check(boss.is_burst_telegraphing(), "burst warns throughout the first 59 ticks")
	check(fired_damage.is_empty(), "no projectile during warning")
	boss.step_tick(TICK)
	check_eq(fired_damage, [16, 16, 16, 16, 16, 16], "six burst projectiles scale with floor damage")
	check_eq(boss.get_recovery_ticks_remaining(), 21, "burst enters Phase 2 recovery")
	for tick in 21:
		check(not boss.start_energy_burst(), "burst rejected on recovery tick %d" % tick)
		boss.step_tick(TICK)
	check(not boss.is_recovering(), "burst recovery finishes on tick 21")
	check(not boss.start_energy_burst(), "burst also respects its own cooldown")

	# Continue with the real AI scheduler. A player kiting at the far end of
	# the room exposes both ranged burst and charge opportunities.
	var attacks: Array[String] = []
	boss.burst_telegraph_started.connect(func(_gap: Vector2i) -> void: attacks.append("burst"))
	boss.charge_started.connect(func(_direction: Vector2i) -> void: attacks.append("charge"))
	boss.ranged_attack_fired.connect(func(shots: Array) -> void:
		for shot in shots:
			shot.free()
	)
	for tick in 1500:
		player.cell = Vector2i(14, 6) if boss.cell.x < 8 else Vector2i(2, 6)
		player.position = grid.cell_center(player.cell)
		var was_blocked := boss.is_recovering() or boss.is_stunned() or boss.is_charging() \
			or boss.is_charge_telegraphing() or boss.is_slam_telegraphing() \
			or boss.is_ranged_telegraphing() or boss.is_melee_telegraphing()
		var burst_count := attacks.count("burst")
		boss.step_tick(TICK)
		if was_blocked:
			check_eq(attacks.count("burst"), burst_count, "scheduler cannot start burst during another action")
	check(attacks.count("burst") >= 2, "phase two repeatedly schedules burst: %s" % [attacks])
	check(attacks.count("charge") >= 2, "phase two repeatedly schedules charge: %s" % [attacks])
	boss.free()
	player.free()
	combat.free()


func test_enlarged_boss_edge_melee_arrow_dash_and_explosion_hit_once() -> void:
	_create_main()
	check(main.start_run(42, PlayerCharacters.with_character(Main.DEFAULT_RUN_CONFIG, PlayerCharacters.WARRIOR))["ok"], "start edge fixture")
	var boss: Boss = main.boss
	var room: int = main.room_controller.room_at(boss.cell)
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	# Clear cover from the test lane while retaining the real boss, target
	# provider, movement checker, room boundaries and combat signals.
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			main._obstacle_at.erase(at)
			main.dungeon_grid.set_cell_solid(at, false)
	var origin := boss.cell + Vector2i(-2, -2)
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main._on_player_moved(origin)
	main._finish_boss_intro()
	main.player.set_auto_target_enabled(false)
	main.player.set_facing_direction(Vector2i.RIGHT)
	var edge := boss.cell + Vector2i(-1, -2)
	check(boss.covers_target_cell(edge), "edge lies inside the enlarged hurtbox")
	check(main._get_attack_target_at_cell(edge) == boss, "projectile lookup resolves the edge to Boss")
	check(main.player.is_cell_passable(edge), "edge is still a free movement cell")
	check(not main.player.is_cell_passable(boss.cell), "Boss foot still blocks movement")
	var hp := boss.get_current_hp()
	var swing := main.player.swing_melee()
	check(swing["ok"], "Warrior swing succeeds")
	check(not swing["cells"].has(boss.cell), "swing touches only the edge, not the foot")
	var covered := 0
	for at in swing["cells"]:
		if boss.covers_target_cell(at):
			covered += 1
	check(covered >= 2, "swing overlaps multiple cells of the same Boss")
	check_eq(boss.get_current_hp(), hp - int(swing["damage"]), "one swing damages Boss once")

	main.player.set_facing_direction(Vector2i.RIGHT)
	var dash_cells: Array[Vector2i] = []
	main.player.melee_dashed.connect(func(_from: Vector2i, crossed: Array[Vector2i], _damage: int) -> void:
		dash_cells.append_array(crossed)
	)
	hp = boss.get_current_hp()
	main.player.step_tick(TICK, Vector2i.RIGHT, false, true)
	check(dash_cells.has(edge), "dash crosses the Boss hurtbox")
	check_eq(main.player.cell, origin + Vector2i.RIGHT * 3, "dash travels through walkable hurtbox cells")
	check_eq(boss.get_current_hp(), hp - main.player.get_attack_damage(), "one dash damages Boss once")

	main.player.set_character(PlayerCharacters.RANGER)
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main.player.set_facing_direction(Vector2i.RIGHT)
	main.player._attack_cooldown = 0.0
	hp = boss.get_current_hp()
	var shot := main.player.fire_projectile()
	check(shot["ok"], "Ranger arrow fires along the edge")
	var projectile: Projectile = shot["projectile"]
	projectile.pierce_count = 3
	projectile.advance(0.6)
	check_eq(boss.get_current_hp(), hp - projectile.damage, "piercing arrow crosses multiple hurtbox cells but damages Boss once")

	main.player._attack_cooldown = 0.0
	hp = boss.get_current_hp()
	var skill := main.player.use_active_skill(&"explosive_arrow")
	check(skill["ok"], "explosive skill launches")
	var explosive: Projectile = skill["projectile"]
	explosive.advance(0.6)
	check_eq(boss.get_current_hp(), hp - explosive.damage, "explosion overlapping multiple hurtbox cells damages Boss once")
	main.player.set_auto_target_enabled(true)
	check_eq(main.player.get_locked_target(), boss, "auto-aim locks onto the edge")
	check_eq(main.player.get_lock_on_reticle_cell(), edge, "aim uses the nearest visible hurtbox cell")


func _next_step_toward_boss(room: int) -> Vector2i:
	var origin := main.player.cell
	var queue: Array[Vector2i] = [origin]
	var parents := {origin: origin}
	var head := 0
	while head < queue.size():
		var at := queue[head]
		head += 1
		if at != origin and main.room_controller.room_at(at) == room \
				and Vector2(at - main.boss.cell).length() <= 2.0:
			while parents[at] != origin:
				at = parents[at]
			return at - origin
		for step in STEPS:
			var next: Vector2i = at + step
			if not parents.has(next) and main.player.is_cell_passable(next):
				parents[next] = at
				queue.append(next)
	return Vector2i.ZERO


func _boss_replay_snapshot() -> Array:
	var minions: Array = []
	for enemy in main.get_boss_minions():
		minions.append([enemy.get_cell(), enemy.get_archetype(), enemy.get_current_hp()])
	var shots: Array = []
	for projectile in main.get_tree().get_nodes_in_group(Projectile.GROUP_NAME):
		if main.is_ancestor_of(projectile) and projectile.is_active():
			shots.append([projectile.cell, projectile.position, projectile.velocity_dir, projectile.damage])
	var boss: Boss = main.boss
	return [main.current_tick, main.player.cell, main.player.get_current_hp(),
		main.player.get_skill_cooldown_ticks_remaining(&"fan_shot"),
		main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow"),
		main.player.get_skill_charges(&"fan_shot"), main.player.get_skill_charges(&"explosive_arrow"),
		main.player._dash_cooldown_ticks_remaining, main.player._combo_step,
		boss.cell, boss.get_current_hp(), boss.is_phase_two(), boss.get_recovery_ticks_remaining(),
		boss.get_stun_ticks_remaining(), boss.is_slam_telegraphing(), boss.is_ranged_telegraphing(),
		boss.is_charge_telegraphing(), boss.is_burst_telegraphing(), boss.is_charging(),
		boss.get_charge_vector(), boss._burst_rotation_index, boss.get_slam_cooldown(),
		boss.get_ranged_cooldown(), boss.get_charge_cooldown(), boss._burst_cooldown,
		minions, shots]


func _trace_boss_attacks() -> Array:
	var trace: Array = []
	main.boss.ground_slam_telegraph_started.connect(func(center: Vector2i) -> void:
		trace.append([main.current_tick, "slam", center]))
	main.boss.ranged_telegraph_started.connect(func(target: Vector2i) -> void:
		trace.append([main.current_tick, "ranged", target]))
	main.boss.charge_telegraph_started.connect(func(direction: Vector2i, path: Array[Vector2i]) -> void:
		trace.append([main.current_tick, "charge", direction, path]))
	main.boss.burst_telegraph_started.connect(func(gap: Vector2i) -> void:
		trace.append([main.current_tick, "burst", gap]))
	return trace


func test_disk_replay_with_skills_buffered_dash_and_swing_and_live_boss() -> void:
	_create_main()
	check(main.start_run(42, PlayerCharacters.with_character(REPLAY_CONFIG, PlayerCharacters.WARRIOR))["ok"], "start replay fixture")
	var live_attacks := _trace_boss_attacks()
	main.player.set_auto_target_enabled(true)
	var room: int = main.room_controller.room_at(main.boss.cell)
	# Reach the boss using only recorded movement; the three-room grid fixture
	# has a start, treasure and boss room, with no combat waves to bypass.
	for tick in 1200:
		if main.camera_director.intro_active:
			main._finish_boss_intro()
		if main.room_controller.room_at(main.player.cell) == room \
				and Vector2(main.player.cell - main.boss.cell).length() <= 2.0:
			break
		var step := _next_step_toward_boss(room)
		if step == Vector2i.ZERO:
			break
		_tap_key(MOVE_KEYS[STEPS.find(step)])
		main.advance_fixed_tick()
	check_eq(main.room_controller.room_at(main.player.cell), room, "live movement enters the boss room")
	check(main.player.get_locked_target() == main.boss, "live player targets the boss")
	var hp_before: int = main.boss.get_current_hp()
	var attack_tick := main.current_tick
	_tap_key(KEY_Q)
	_tap_key(KEY_E)
	_tap_key(KEY_SPACE)
	_tap_dash()
	main.advance_fixed_tick()
	check(main._melee_buffer_ticks > 0, "simultaneous dash leaves a real pending melee buffer")
	main.advance_fixed_ticks(100)
	var record: Dictionary = main.run_manager.current_run
	check_eq(record["inputs_by_tick"][attack_tick]["skills"], ["fan_shot", "explosive_arrow"], "both skill taps appear on the recorded tick")
	check(record["inputs_by_tick"][attack_tick]["dash"], "dash has priority on the skill tick")
	check(not record["inputs_by_tick"][attack_tick]["attack"], "swing waits in the live buffer")
	var swing_recorded := false
	for tick in range(attack_tick + 1, main.current_tick):
		if record["inputs_by_tick"][tick]["attack"]:
			swing_recorded = true
			break
	check(swing_recorded, "the buffered swing is recorded on a later tick")
	check(main.boss.get_current_hp() < hp_before, "skill and melee play damage the live boss")
	check(not live_attacks.is_empty(), "the Boss AI telegraphs attacks during the recorded encounter")
	check(main.player.get_skill_cooldown_ticks_remaining(&"fan_shot") > 0, "Q is cooling down at the snapshot")
	check(main.player.get_skill_cooldown_ticks_remaining(&"explosive_arrow") > 0, "E is cooling down at the snapshot")
	var expected := _boss_replay_snapshot()
	var tick_count := main.current_tick
	check(main.run_manager.end_run(false, "integration replay")["ok"], "save complete run to disk")
	main.free()
	_create_main()
	check(main.replay_last_run()["ok"], "fresh Main loads the run from disk")
	var replay_attacks := _trace_boss_attacks()
	for tick in tick_count:
		if main.camera_director.intro_active:
			main._finish_boss_intro()
		main.advance_fixed_tick()
	check_eq(_boss_replay_snapshot(), expected, "disk replay matches player, skill, combo, boss, minion and projectile state")
	check_eq(replay_attacks, live_attacks, "disk replay produces the same Boss telegraphs on the same ticks")
