extends "res://tests/test_case.gd"
## A boss can die with its shots still in the air. They used to ask the freed
## boss about walls and the player, which read freed memory.

const MainScene := preload("res://main.tscn")

var main: Main


func after_each() -> void:
	if is_instance_valid(main):
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func _start(floor_number: int) -> void:
	main = MainScene.instantiate()
	main.records_dir = "user://test_boss_shots/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true))["ok"], "run starts")
	for _i in floor_number - 1:
		check(main.run_manager.start_next_floor()["ok"], "next floor")


func _shots() -> Array:
	return main.get_tree().get_nodes_in_group("projectiles").filter(
		func(shot: Node) -> bool: return main.is_ancestor_of(shot) and not shot.is_queued_for_deletion())


func test_shots_never_ask_the_boss_that_fired_them() -> void:
	for floor_number in [1, 2, 3]:
		_start(floor_number)
		var boss := main.boss
		boss._fire_energy_burst(main.player, null)
		boss._fire_ranged_spread(main.player, main.player.cell, null)
		if boss is CryptWarden:
			boss._spawn_slam_projectiles(main.player, main.combat_manager)
		var shots := _shots()
		check(shots.size() >= 9, "floor %d boss fired" % floor_number)
		for shot in shots:
			for checker: Callable in [shot._target_provider, shot._cell_passable_checker]:
				check(not checker.is_valid() or checker.get_object() != boss,
					"floor %d: a shot does not depend on its boss" % floor_number)
		await after_each()


func test_shots_fly_on_and_hit_after_the_boss_is_freed() -> void:
	for floor_number in [1, 2, 3]:
		_start(floor_number)
		var boss := main.boss
		var cell: Vector2i = boss.get_cell()
		boss._fire_energy_burst(main.player, null)
		var shots := _shots()
		check_eq(shots.size(), 6, "floor %d burst" % floor_number)
		boss.free()
		main.boss = null
		var shot: Projectile = shots[0]
		var target: Vector2i = cell + shot.direction * 2
		main.player.cell = target
		main.player.position = main.dungeon_grid.cell_center(target)
		var hp := main.player.get_current_hp()
		for _i in 60:
			for flying in shots:
				if is_instance_valid(flying) and not flying.is_queued_for_deletion():
					flying.step_tick(1.0 / 60.0)
		check(main.player.get_current_hp() < hp, "floor %d: the shot still finds the player" % floor_number)
		await after_each()
