extends "res://tests/test_case.gd"
## Regression tests for deterministic 60 Hz Hitstop and input buffering (#130).

const MainScene := preload("res://main.tscn")
const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")

const TEST_CONFIG_30X30 := {
	"width": 30,
	"height": 30,
	"min_rooms": 3,
	"max_rooms": 4,
	"min_room_size": 3,
	"max_room_size": 6,
}

var main: Main
var records_dir: String = ""


func before_each() -> void:
	records_dir = "user://test_hitstop_%d" % Time.get_ticks_usec()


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


func _spawn_main(run_seed: int = 42, config: Dictionary = TEST_CONFIG_30X30) -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var instance := MainScene.instantiate() as Main
	instance.records_dir = records_dir
	instance.auto_start_run = false
	tree.root.add_child(instance)
	await tree.process_frame
	instance.set_process(false)
	var started: Dictionary = instance.start_run(run_seed, config)
	check(bool(started.get("ok", false)), "test run starts: %s" % str(started.get("error", "")))
	main = instance
	return instance


func _find_clear_direction() -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var next_cell: Vector2i = main.player.cell + dir
		var two_steps: Vector2i = main.player.cell + dir * 2
		if main.player.is_cell_passable(next_cell) \
				and main.player.is_cell_passable(two_steps) \
				and main._get_attack_target_at_cell(next_cell) == null \
				and main._get_attack_target_at_cell(two_steps) == null:
			return dir
	return Vector2i.ZERO


func _spawn_adjacent_enemy(hp: int = 40, preferred_dir: Vector2i = Vector2i.ZERO) -> Node:
	var dirs: Array[Vector2i] = []
	if preferred_dir != Vector2i.ZERO:
		dirs.append(preferred_dir)
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		if not dirs.has(dir):
			dirs.append(dir)
	for dir in dirs:
		var cell: Vector2i = main.player.cell + dir
		if main.player.is_cell_passable(cell) and main._get_attack_target_at_cell(cell) == null:
			var res: Dictionary = main.spawn_enemy(cell, hp)
			if bool(res.get("ok", false)):
				var enemy: Node = res["enemy"]
				enemy.process_mode = Node.PROCESS_MODE_DISABLED
				return enemy
	return null


func _fire_along(direction: Vector2i) -> void:
	main.player.auto_target_enabled = false
	main.player.set_facing_direction(direction)
	main.set_tick_input(Vector2i.ZERO, true, false, direction)
	main.advance_fixed_tick()
	main.clear_tick_input()
	for _i in range(4):
		if main.is_hitstop_active():
			return
		main.advance_fixed_tick()


func test_hitstop_durations_and_tick_freeze_counts() -> void:
	check_eq(HitstopControllerScript.duration_to_ticks(0.033), 2, "0.033s converts to 2 ticks at 60 Hz")
	check_eq(HitstopControllerScript.duration_to_ticks(HitstopControllerScript.NORMAL_HIT_DURATION_SECONDS), 2, "normal hit duration converts to 2 ticks")
	check_eq(HitstopControllerScript.duration_to_ticks(0.05), 3, "0.05s converts to 3 ticks at 60 Hz")
	check_eq(HitstopControllerScript.duration_to_ticks(HitstopControllerScript.HEAVY_HIT_DURATION_SECONDS), 3, "heavy hit duration converts to 3 ticks")

	await _spawn_main()
	var move_dir: Vector2i = _find_clear_direction()
	check(move_dir != Vector2i.ZERO, "need clear movement direction")
	var enemy_dir: Vector2i = -move_dir
	var enemy: Node = _spawn_adjacent_enemy(20, enemy_dir)
	check(enemy != null, "need adjacent enemy")
	if enemy == null or move_dir == Vector2i.ZERO:
		return

	var actual_enemy_dir: Vector2i = enemy.get_cell() - main.player.cell
	# Normal hit (10 dmg, non-lethal) via projectile inside fixed tick -> 2 ticks (~0.033s).
	_fire_along(actual_enemy_dir)
	check_eq(enemy.get_current_hp(), 10, "first arrow deals 10 normal damage")
	check_eq(main.get_hitstop_ticks_remaining(), 2, "normal hit sets 2 hitstop ticks")
	check(main.is_hitstop_active(), "hitstop is active after normal hit")

	# Wall-clock _process with sub-tick delta must NOT consume hitstop ticks.
	main._process(0.005)
	check_eq(main.get_hitstop_ticks_remaining(), 2, "wall-clock delta below fixed tick does not step hitstop")

	var start_cell: Vector2i = main.player.cell
	main.set_tick_input(move_dir)
	main.advance_fixed_tick()
	check_eq(main.get_hitstop_ticks_remaining(), 1, "first fixed tick decrements normal hitstop to 1")
	check_eq(main.player.cell, start_cell, "player remains frozen on hitstop tick 1")

	main.clear_tick_input()
	main.advance_fixed_tick()
	check_eq(main.get_hitstop_ticks_remaining(), 0, "second fixed tick finishes normal hitstop")
	check(not main.is_hitstop_active(), "hitstop ends after 2 frozen ticks")
	check_eq(main.player.cell, start_cell, "player remains frozen on hitstop tick 2")

	# Unfrozen tick processes the buffered move input.
	main.advance_fixed_tick()
	check_eq(main.player.cell, start_cell + move_dir, "gameplay resumes immediately on tick 3")

	# Step back to the enemy and wait out attack/move cooldowns, then deliver killing shot (3 ticks).
	main.advance_fixed_ticks(25)
	main.set_tick_input(-move_dir)
	main.advance_fixed_tick()
	main.clear_tick_input()
	check_eq(main.player.cell, start_cell, "player steps back beside enemy")

	_fire_along(actual_enemy_dir)
	check(not enemy.is_alive(), "second arrow kills the enemy")
	check_eq(main.get_hitstop_ticks_remaining(), 3, "killing hit sets 3 hitstop ticks")

	var cell_before_heavy: Vector2i = main.player.cell
	main.player._cooldown = 0.0
	main.set_tick_input(move_dir)
	for frozen_idx in range(3):
		main.advance_fixed_tick()
		check_eq(main.player.cell, cell_before_heavy, "player stays frozen during heavy hitstop tick %d" % (frozen_idx + 1))
		main.clear_tick_input()
	check_eq(main.get_hitstop_ticks_remaining(), 0, "3 fixed ticks clear heavy hitstop")
	main.advance_fixed_tick()
	check_eq(main.player.cell, cell_before_heavy + move_dir, "gameplay resumes after 3 frozen ticks")


func test_rapid_multi_hits_do_not_stack_additively_beyond_cap() -> void:
	var controller := HitstopControllerScript.new()
	for _i in range(6):
		controller.trigger_hit(false)
	check_eq(controller.get_remaining_ticks(), HitstopControllerScript.NORMAL_HIT_TICKS,
		"repeated normal hits do not stack additively")

	controller.trigger_hit(true)
	check_eq(controller.get_remaining_ticks(), HitstopControllerScript.HEAVY_HIT_TICKS,
		"heavy hit refreshes up to heavy duration")

	controller.trigger_hit(false)
	check_eq(controller.get_remaining_ticks(), HitstopControllerScript.HEAVY_HIT_TICKS,
		"subsequent normal hit never shortens an active heavy hitstop")

	controller.trigger_ticks(99)
	check_eq(controller.get_remaining_ticks(), HitstopControllerScript.MAX_HITSTOP_TICKS,
		"explicit trigger is capped at MAX_HITSTOP_TICKS")

	await _spawn_main()
	var move_dir: Vector2i = _find_clear_direction()
	check(move_dir != Vector2i.ZERO, "need clear direction")
	if move_dir == Vector2i.ZERO:
		return
	var enemy_a: Node = _spawn_adjacent_enemy(50, move_dir)
	check(enemy_a != null, "need enemy along fire line")
	if enemy_a == null:
		return
	var second_cell: Vector2i = main.player.cell + move_dir * 2
	var res_b: Dictionary = main.spawn_enemy(second_cell, 50)
	check(bool(res_b.get("ok", false)), "need second enemy behind first for piercing rapid hit")
	var enemy_b: Node = res_b.get("enemy")
	if enemy_b == null:
		return
	enemy_b.process_mode = Node.PROCESS_MODE_DISABLED

	# Grant piercing so a single shot hits two enemies on consecutive ticks without additive stacking.
	main.player.add_run_boon("pierce", 1)
	_fire_along(move_dir)
	check_eq(enemy_a.get_current_hp(), 40, "piercing arrow hits first enemy")
	check_eq(main.get_hitstop_ticks_remaining(), 2, "first hit triggers 2 ticks")

	# Advance through remaining hitstop + travel to second enemy; rapid hits never exceed cap.
	main.advance_fixed_ticks(4)
	check(main.get_hitstop_ticks_remaining() <= HitstopControllerScript.MAX_HITSTOP_TICKS,
		"in-tick multi-hits never exceed MAX_HITSTOP_TICKS")

	# Rapidly trigger hitstop on multiple targets via heavy damage in a single tick context.
	main._in_fixed_tick = true
	enemy_a.take_damage(25, main.player)
	enemy_b.take_damage(enemy_b.get_current_hp(), main.player)
	main._in_fixed_tick = false
	check_eq(main.get_hitstop_ticks_remaining(), HitstopControllerScript.MAX_HITSTOP_TICKS,
		"rapid heavy and kill hits cap at 3 ticks")


func test_inputs_pressed_during_hitstop_are_buffered_and_executed_after_freeze() -> void:
	await _spawn_main()
	var move_dir: Vector2i = _find_clear_direction()
	check(move_dir != Vector2i.ZERO, "need clear direction for buffered movement and dash")
	var enemy: Node = _spawn_adjacent_enemy(25, -move_dir)
	check(enemy != null, "need adjacent enemy outside dash path")
	if move_dir == Vector2i.ZERO or enemy == null:
		return
	var enemy_dir: Vector2i = enemy.get_cell() - main.player.cell
	if enemy_dir == move_dir:
		# Ensure dash target cells remain unoccupied by choosing perpendicular or clearing.
		enemy.take_damage(enemy.get_current_hp())
		enemy = _spawn_adjacent_enemy(25, -move_dir)
		if enemy == null:
			return
		enemy_dir = enemy.get_cell() - main.player.cell

	main.player.auto_target_enabled = false
	var fired_projectiles: Array = []
	main.player.projectile_fired.connect(func(proj: Node, _dir: Vector2i) -> void:
		fired_projectiles.append(proj)
	)
	var dash_count: Array[int] = [0]
	main.player.dash_started.connect(func(_dir: Vector2i) -> void:
		dash_count[0] += 1
	)

	# Fire a heavy (25 dmg) shot so projectile impact on tick 1 triggers 3-tick hitstop.
	main.player._attack_damage_bonus = 15
	_fire_along(enemy_dir)
	check_eq(main.get_hitstop_ticks_remaining(), 3, "heavy/kill hit initiates 3-tick freeze")
	fired_projectiles.clear()
	main.player._attack_cooldown = 0.0

	var start_cell: Vector2i = main.player.cell
	# Tick 1 of hitstop: press move + attack, then release before tick 2.
	main.set_tick_input(move_dir, true, false, move_dir)
	main.advance_fixed_tick()
	main.clear_tick_input()
	check_eq(main.player.cell, start_cell, "movement does not happen during hitstop tick 1")
	check_eq(fired_projectiles.size(), 0, "attack does not fire during hitstop tick 1")

	# Tick 2 of hitstop: press dash, then release before tick 3.
	main.set_tick_input(Vector2i.ZERO, false, true, move_dir)
	main.advance_fixed_tick()
	main.clear_tick_input()
	check_eq(dash_count[0], 0, "dash does not trigger during hitstop tick 2")
	check_eq(fired_projectiles.size(), 0, "attack still buffered during hitstop tick 2")

	# Tick 3 of hitstop finishes freeze without executing buffered actions early.
	main.advance_fixed_tick()
	check_eq(main.get_hitstop_ticks_remaining(), 0, "hitstop expires after 3 ticks")
	check_eq(dash_count[0], 0, "dash waits for unfrozen tick")

	# First unfrozen tick executes buffered dash + attack.
	main.advance_fixed_tick()
	check_eq(dash_count[0], 1, "buffered dash executes once hitstop ends")
	check_eq(main.player.cell, start_cell + move_dir * Player.DASH_DISTANCE_CELLS,
		"buffered dash moves player along buffered direction")
	check_eq(fired_projectiles.size(), 1, "buffered attack fires once hitstop ends")


func test_hitstop_and_buffered_inputs_match_under_60hz_replay() -> void:
	await _spawn_main(42)
	var move_dir: Vector2i = _find_clear_direction()
	check(move_dir != Vector2i.ZERO, "need clear direction")
	if move_dir == Vector2i.ZERO:
		return

	var target_cell: Vector2i = main.player.cell + move_dir
	main.player.auto_target_enabled = false
	main.player.set_facing_direction(move_dir)

	var spawn_res: Dictionary = main.spawn_enemy(target_cell, 30)
	check(bool(spawn_res.get("ok", false)), "enemy spawns along fire direction")
	var live_enemy: Node = spawn_res.get("enemy")
	if live_enemy == null:
		return
	live_enemy.process_mode = Node.PROCESS_MODE_DISABLED

	var recording_live: Array[bool] = [true]
	var live_shots: Array[int] = []
	var replay_shots: Array[int] = []
	main.player.projectile_fired.connect(func(_p: Node, _d: Vector2i) -> void:
		if recording_live[0]:
			live_shots.append(main.current_tick)
		else:
			replay_shots.append(main.current_tick)
	)

	# Tick 0: fire shot; Tick 1: projectile enters adjacent cell and hits enemy (2-tick hitstop).
	main.set_tick_input(Vector2i.ZERO, true, false, move_dir)
	main.advance_fixed_tick()
	main.clear_tick_input()
	main.advance_fixed_tick()
	check_eq(live_enemy.get_current_hp(), 20, "projectile hits enemy on tick 1")
	check_eq(main.get_hitstop_ticks_remaining(), 2, "hit triggers 2-tick hitstop in live run")

	# Tick 2 (frozen): tap retreat movement + attack, then release.
	var retreat_dir: Vector2i = -move_dir
	if not main.player.is_cell_passable(main.player.cell + retreat_dir):
		retreat_dir = Vector2i.ZERO
	main.set_tick_input(retreat_dir, true, false, move_dir)
	main.advance_fixed_tick()
	main.clear_tick_input()
	check_eq(main.get_hitstop_ticks_remaining(), 1, "hitstop steps deterministically on tick 2")

	# Tick 3 (frozen) -> Tick 4 (unfrozen, executes buffered retreat).
	main.advance_fixed_ticks(2)
	check_eq(main.get_hitstop_ticks_remaining(), 0, "hitstop finished by tick 4")
	var live_cell: Vector2i = main.player.cell
	var live_pos: Vector2 = main.player.position
	var live_enemy_hp: int = live_enemy.get_current_hp()
	if retreat_dir != Vector2i.ZERO:
		check_eq(live_cell, main.dungeon_grid.start_cell + retreat_dir, "buffered move executed after hitstop")

	check(main.run_manager.end_run(false, "hitstop replay test")["ok"], "live run saves")
	var source: Dictionary = main.run_manager.last_run.duplicate(true)
	check_eq(int(source["gameplay_version"]), RunManagerScript.GAMEPLAY_VERSION,
		"saved run uses bumped GAMEPLAY_VERSION")
	check_eq(RunManagerScript.GAMEPLAY_VERSION, 19, "GAMEPLAY_VERSION is 19")

	recording_live[0] = false
	var replay_res: Dictionary = main.replay_last_run()
	check(bool(replay_res.get("ok", false)), "replay starts: %s" % str(replay_res.get("error", "")))
	if not bool(replay_res.get("ok", false)):
		return

	var replay_spawn: Dictionary = main.spawn_enemy(target_cell, 30)
	check(bool(replay_spawn.get("ok", false)), "replay enemy spawns at same cell")
	var replay_enemy: Node = replay_spawn.get("enemy")
	replay_enemy.process_mode = Node.PROCESS_MODE_DISABLED

	var replay_hitstop_trace: Array[int] = []
	for _tick in range(int(source["tick_count"])):
		main.advance_fixed_tick()
		replay_hitstop_trace.append(main.get_hitstop_ticks_remaining())

	check_eq(replay_hitstop_trace, [0, 2, 1, 0, 0] as Array[int],
		"replay reproduces exact per-tick hitstop trace")
	check_eq(main.player.cell, live_cell, "replay reaches identical player cell")
	check_eq(main.player.position, live_pos, "replay reaches identical player position")
	check_eq(replay_enemy.get_current_hp(), live_enemy_hp, "replay deals identical enemy damage")
	check_eq(replay_shots, live_shots, "replay fires on identical ticks")


## Issue #175: during hitstop the whole picture holds, not only the simulation.
func test_hitstop_holds_combat_visuals_for_exactly_the_frozen_ticks() -> void:
	await _spawn_main()
	main.set_process(false)
	var tick: float = Main.FIXED_TICK_SECONDS
	var number: Control = main.spawn_damage_number(5, main.player.position)
	main.hitstop_controller.trigger_ticks(2)
	main._tick_accumulator = 0.0

	for frame in 2:
		main._process(tick)
		check_eq(HitstopControllerScript.visual_scale, 0.0, "frozen frame %d holds the picture" % frame)
		number._process(tick)
	check_eq(number.get_elapsed(), 0.0, "damage number does not move during hitstop")

	main._process(tick)
	check_eq(HitstopControllerScript.visual_scale, 1.0, "picture moves again with the simulation")
	number._process(tick)
	check(number.get_elapsed() > 0.0, "damage number resumes after hitstop")


func test_hitstop_hold_does_not_depend_on_frame_rate() -> void:
	await _spawn_main()
	main.set_process(false)
	var tick: float = Main.FIXED_TICK_SECONDS
	for frames_per_tick in [1, 2, 4]:
		main.hitstop_controller.reset()
		main._tick_accumulator = 0.0
		main.hitstop_controller.trigger_ticks(3)
		var delta: float = tick / float(frames_per_tick)
		var held := 0.0
		for _frame in 6 * frames_per_tick:
			main._process(delta)
			held += delta * (1.0 - HitstopControllerScript.visual_scale)
		check(absf(held - 3.0 * tick) < 0.0005,
			"three ticks are held at %d frames per tick, got %f" % [frames_per_tick, held])


func test_finished_run_never_holds_the_picture() -> void:
	await _spawn_main()
	main.set_process(false)
	main.hitstop_controller.trigger_ticks(3)
	main._pending_run_result = {"won": false}
	check(not main._is_picture_held(), "a finished run no longer steps hitstop, so it must not hold")
	main._pending_run_result = {}
	check(main._is_picture_held(), "an active run holds")


func test_new_effects_burst_during_hitstop_then_hold() -> void:
	var CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")
	var effect: Node = CombatVfxScript.new()
	HitstopControllerScript.visual_scale = 0.0
	effect._process(0.03)
	check(effect.age > 0.0, "an effect born on the hit tick still bursts out")
	effect._process(0.03)
	var held_age: float = effect.age
	effect._process(0.03)
	check_eq(effect.age, held_age, "an older effect holds still")
	HitstopControllerScript.visual_scale = 1.0
	effect.free()
