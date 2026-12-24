extends "res://tests/test_case.gd"
## Coins are the XP of a run: how they drop, fly to the player and fill the bar.

const MainScene := preload("res://main.tscn")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const CoinFlight := preload("res://scripts/visuals/coin_flight.gd")

var main: Main


func _start() -> void:
	main = MainScene.instantiate()
	main.records_dir = "user://test_coin_feel/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true))["ok"], "run starts")


func after_each() -> void:
	if is_instance_valid(main):
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame


func _coin(amount: int) -> Dictionary:
	return {"kind": RoomReward.Kind.COIN, "amount": amount}


func _land_all() -> void:
	for flight in main.room_reward_manager._coin_flights.duplicate():
		flight.advance(2.0)


func _step_on(cell: Vector2i) -> void:
	main.player.cell = cell
	main.player.moved.emit(cell)


func test_coin_is_tossed_out_and_settles_on_its_own_cell() -> void:
	_start()
	var manager = main.room_reward_manager
	var cell: Vector2i = main.player.cell + Vector2i.RIGHT
	manager.drop_loot(cell, _coin(1))
	manager.drop_loot(cell, _coin(1))
	var second: Vector2i = manager.get_drops().keys()[1]
	check(second != cell, "the second coin lands on a cell nearby")
	var node: Node2D = manager._drop_nodes[second]
	var place := node.position
	check(node.is_popping(), "a new coin is tossed")
	check((node.ground_offset() - Vector2(cell - second) * 32.0).length() < 0.01, "it starts where the enemy died")
	node._process(node.POP_SECONDS * 0.5)
	check(node.height() > 12.0, "it flies up in an arc")
	node._process(1.0)
	check(not node.is_popping() and node.ground_offset() == Vector2.ZERO, "it settles on its cell")
	check_eq(node.position, place, "only the picture moved, so sorting and pickups are unchanged")


func test_flight_bends_and_speeds_up() -> void:
	var to := Vector2(100, 0)
	check_eq(CoinFlight.curve_point(Vector2.ZERO, to, 0.38, 0.0), Vector2.ZERO, "starts at the coin")
	check(CoinFlight.curve_point(Vector2.ZERO, to, 0.38, 1.0).is_equal_approx(to), "ends at the player")
	check(absf(CoinFlight.curve_point(Vector2.ZERO, to, 0.38, 0.7).y) > 5.0, "swings sideways on the way")
	var early := CoinFlight.curve_point(Vector2.ZERO, to, 0.0, 0.3).x
	var late := 100.0 - CoinFlight.curve_point(Vector2.ZERO, to, 0.0, 0.7).x
	check(late > early * 3.0, "slow at first, then sucked in")


func test_xp_is_credited_at_once_but_the_bar_waits_for_the_coins() -> void:
	_start()
	var manager = main.room_reward_manager
	var cell: Vector2i = main.player.cell + Vector2i.RIGHT
	manager.drop_loot(cell, _coin(7))
	_step_on(cell)
	check_eq(manager.coins, 7, "coins are credited on the step")
	check_eq([main.level_progress.level, main.level_progress.xp], [2, 2], "and so is the level")
	check_eq(manager._coin_flights.size(), manager.MAX_FLYING_PIECES, "a rich drop splits into several coins")
	check_eq(manager.get_flying_coins(), 7, "together they are worth the drop")
	check_eq(main.hud.get_node("%XPLabel").text, "0/5", "the bar has not moved yet")
	manager._coin_flights[0].advance(2.0)
	check_eq(main.hud.get_node("%XPLabel").text, "2/5", "the first coin fills its share")
	check(main.hud.get_node("%XPBar").modulate != Color.WHITE or main.hud._xp_tween.is_running(), "and the bar thumps")
	_land_all()
	check_eq(manager.get_flying_coins(), 0, "every coin landed")
	check_eq(main.hud.get_node("%XPLabel").text, "2/7", "the bar ends at the real XP")
	check_eq(manager.coins, 7, "landing grants nothing")


func test_cards_wait_for_the_last_coin() -> void:
	_start()
	var cell: Vector2i = main.player.cell + Vector2i.RIGHT
	main.room_reward_manager.drop_loot(cell, _coin(5))
	_step_on(cell)
	main._core_slowdown = 0.0
	main._advance_core_time_scale(0.4)
	check(not main.level_up_ui.is_open(), "coins are still in the air")
	HitstopController.visual_scale = 0.0
	for _i in 60:
		for flight in main.room_reward_manager._coin_flights.duplicate():
			flight._process(1.0 / 60.0)
	HitstopController.visual_scale = 1.0
	check_eq(main.room_reward_manager.get_flying_coins(), 0, "coins keep flying while time is slowed")
	main._advance_core_time_scale(0.01)
	check(main.level_up_ui.is_open(), "the cards open once they landed")
	main.level_up_ui.close_choices()


func test_next_floor_does_not_leave_the_bar_behind() -> void:
	_start()
	var cell: Vector2i = main.player.cell + Vector2i.RIGHT
	main.room_reward_manager.drop_loot(cell, _coin(3))
	_step_on(cell)
	check(main.run_manager.start_next_floor()["ok"], "stairs taken with coins in the air")
	check_eq(main.room_reward_manager.get_flying_coins(), 0, "flights end with the floor")
	check_eq(main.hud.get_node("%XPLabel").text, "3/5", "the bar shows everything earned")


func test_reduced_motion_keeps_it_plain() -> void:
	_start()
	var manager = main.room_reward_manager
	manager.set_reduced_motion(true)
	main.hud.set_reduced_motion(true)
	var cell: Vector2i = main.player.cell + Vector2i.RIGHT
	manager.drop_loot(cell, _coin(4))
	var node: Node2D = manager._drop_nodes[cell]
	check(not node.is_popping() and node.height() == 0.0, "no toss and no hover")
	_step_on(cell)
	check_eq(manager._coin_flights.size(), 1, "one plain coin")
	check(manager._coin_flights[0].reduced_motion, "without curve or flash")
	_land_all()
	check_eq(main.hud.get_node("%XPLabel").text, "4/5", "the bar still fills")
	check(main.hud._xp_tween == null, "without a thump")
	manager.set_reduced_motion(false)


func test_level_progress_rewinds_across_levels() -> void:
	var progress := LevelProgress.new()
	progress.add(5 + 7 + 3)
	check_eq(progress.before(0), Vector2i(3, 3), "nothing in the air")
	check_eq(progress.before(4), Vector2i(2, 6), "back over one level")
	check_eq(progress.before(15), Vector2i(1, 0), "back to the start")
	check_eq(progress.before(99), Vector2i(1, 0), "never below it")
