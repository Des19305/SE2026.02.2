extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const POTION_ID := TreasureLoot.HEALING_POTION_ID
const CRATE_SEED := 7
const START_CRATE := Vector2i(42, 35)

var main: Main


func _start_main(run_seed: int, config: Dictionary = Main.DEFAULT_RUN_CONFIG) -> void:
	main = MainScene.instantiate() as Main
	main.records_dir = "user://test_potion_drops/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	check(main.start_run(run_seed, config).get("ok", false), "seeded run starts")


func after_each() -> void:
	if is_instance_valid(main):
		main.free()


func _potions() -> Dictionary:
	var potions := {}
	var drops: Dictionary = main.room_reward_manager.get_drops()
	for cell in drops:
		if drops[cell]["kind"] == RoomReward.Kind.POTION:
			potions[cell] = drops[cell]["amount"]
	return potions


func test_seed_and_event_index_repeat_potion_rolls_at_the_configured_rates() -> void:
	for chance in [RoomReward.ENEMY_POTION_CHANCE, RoomReward.CRATE_POTION_CHANCE]:
		var hits := 0
		for run_seed in 100:
			for event_index in 20:
				var dropped := RoomReward.rolls_potion(run_seed, event_index, chance)
				check_eq(RoomReward.rolls_potion(run_seed, event_index, chance), dropped,
					"same seed and event index repeat the roll")
				hits += int(dropped)
		check(absf(float(hits) / 20.0 - chance) < 4.0, "observed drop rate near %d%%" % chance)


func test_enemy_death_uses_current_cell_and_dummy_does_not_count() -> void:
	# Seed 47 hits on the first enemy event and misses on the second.
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config.erase("shop_rooms")
	_start_main(47, config)
	var start := main.player.cell
	var dummy: Node = main.spawn_test_target(start + Vector2i.UP, 10)
	check(is_instance_valid(dummy), "dummy spawned")
	if not is_instance_valid(dummy):
		return
	dummy.take_damage(10, main.player)
	check(_potions().is_empty(), "a CombatDummy never drops a potion")
	var from := start + Vector2i.RIGHT
	var death_cell := from + Vector2i.RIGHT
	var enemy: Enemy = main.spawn_enemy(from, 10).get("enemy")
	check(is_instance_valid(enemy), "enemy spawned")
	if not is_instance_valid(enemy):
		return
	enemy.cell = death_cell
	enemy.moved.emit(from, death_cell)
	enemy.take_damage(10, main.player)
	check_eq(_potions(), {death_cell: 1}, "first enemy leaves one potion at its death cell")
	for i in range(2):
		main.advance_fixed_tick()
	check_eq(_potions(), {death_cell: 1}, "a defeated enemy only drops once")


func test_boss_always_leaves_one_potion() -> void:
	_start_main(42)
	var boss_cell: Vector2i = main.boss.get_cell()
	main.boss.take_damage(100_000, main.player)
	check_eq(_potions(), {boss_cell: 1}, "boss leaves one potion on its tile")


func test_blocked_drop_goes_to_the_nearest_free_cell_in_stable_order() -> void:
	_start_main(CRATE_SEED)
	var manager = main.room_reward_manager
	var origin := main.player.cell + Vector2i.RIGHT * 2
	main.dungeon_grid.set_cell_solid(origin, true)
	manager.try_drop_potion(origin, RoomReward.BOSS_POTION_CHANCE)
	check_eq(_potions(), {origin + Vector2i.UP: 1}, "closest walkable tile, ties by y then x")
	manager.try_drop_potion(origin, RoomReward.BOSS_POTION_CHANCE)
	check_eq(_potions(), {origin + Vector2i.UP: 1, origin + Vector2i.LEFT: 1},
		"placement preserves the first drop")


func test_potion_visibility_follows_room_fog() -> void:
	_start_main(CRATE_SEED)
	var room_index := 1
	var rect: Rect2i = main.room_controller.get_room_rect(room_index)
	var cell := rect.position + rect.size / 2
	main.dungeon_renderer.set_view(Rect2i(0, 0, main.dungeon_grid.width, main.dungeon_grid.height), true)
	var manager = main.room_reward_manager
	manager.try_drop_potion(cell, RoomReward.BOSS_POTION_CHANCE)
	check(_potions().has(cell), "potion exists in the unvisited room")
	check(not manager._is_drop_visible(cell, RoomReward.Kind.POTION), "hidden even in floor overview")
	main.room_controller.on_player_moved(cell)
	check(manager._is_drop_visible(cell, RoomReward.Kind.POTION), "revealed after entering the room")
	main.room_controller.on_player_moved(main.player.cell)
	main.dungeon_renderer.set_view(Rect2i(0, 0, 1, 1), false)
	check(manager._is_drop_visible(cell, RoomReward.Kind.POTION), "visited room potion stays visible outside the view")
	check(not manager.get_drop_nodes().is_empty(), "the potion sprite stays visible")


func test_full_bag_leaves_potion_until_there_is_room() -> void:
	_start_main(CRATE_SEED)
	var cell := main.player.cell + Vector2i.RIGHT
	var bag := main.inventory_manager
	var bag_size := bag.get_max_slots()
	check(bag.add_item("iron_helm", bag_size), "fill every slot")
	main.room_reward_manager.try_drop_potion(cell, RoomReward.BOSS_POTION_CHANCE)
	main.set_tick_input(Vector2i.RIGHT)
	main.advance_fixed_tick()
	check_eq(main.player.cell, cell, "walk over the potion")
	check_eq(bag.get_item_count(POTION_ID), 0, "full inventory cannot accept it")
	check_eq(_potions(), {cell: 1}, "potion remains on the floor")
	check_eq(main.hud.get_loot_status(), "Túi đầy", "HUD explains the failed pickup")
	check(bag.remove_item("iron_helm", 1), "free a slot")
	_step_until_cell(cell + Vector2i.LEFT, Vector2i.LEFT)
	_step_until_cell(cell, Vector2i.RIGHT)
	check_eq(bag.get_item_count(POTION_ID), 1, "walking back picks it up at full HP")
	check(_potions().is_empty(), "picked-up potion removed")


func _step_until_cell(cell: Vector2i, direction: Vector2i) -> void:
	for i in range(60):
		if main.player.cell == cell:
			return
		main.set_tick_input(direction)
		main.advance_fixed_tick()
	check_eq(main.player.cell, cell, "reached target via fixed-tick movement")


func _fire_at_crate(ticks: int) -> void:
	for i in ticks:
		main.set_tick_input(Vector2i.ZERO, true, false, Vector2i.LEFT)
		main.advance_fixed_tick()


func test_crate_drop_pickup_and_hotbar_use_match_on_replay() -> void:
	# Preserve the legacy crate coordinates and seeded loot in this replay.
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config["corridor_length"] = 4
	config.erase("variable_room_shapes")
	config["shop_rooms"] = false
	_start_main(CRATE_SEED, config)
	main.player.take_damage(50, null)
	check(main.dungeon_grid.is_cell_solid(START_CRATE), "seed 7 has a crate left of spawn")
	_fire_at_crate(20)
	check(main.dungeon_grid.is_cell_solid(START_CRATE), "one arrow leaves the crate intact")
	check(_potions().is_empty(), "no potion before the crate breaks")
	_fire_at_crate(20)
	var drop_tick := main.current_tick
	var dropped := _potions()
	check_eq(dropped, {START_CRATE: 1}, "second arrow breaks the crate and leaves a potion on its tile")
	var drops: Dictionary = main.room_reward_manager.get_drops()
	check_eq(drops.get(START_CRATE + Vector2i.UP), {"kind": RoomReward.Kind.COIN, "amount": 1},
		"the crate's seeded coin remains beside the potion")
	_step_until_cell(START_CRATE, Vector2i.LEFT)
	var pickup_tick := main.current_tick
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 1, "walked into the potion and took it")
	check(_potions().is_empty(), "collected on the entry tick")
	check_eq(main.player.get_current_hp(), 50, "pickup does not heal")
	check_eq(main.hud.get_loot_status(), "Nhặt Bình máu", "HUD names the pickup")
	check_eq(main.hotbar_ui.get_slot_item_id(0), "", "legacy config has no automatic assignment")
	check(main.hotbar_ui.assign_item(0, POTION_ID)["ok"], "registered potion can be assigned to hotbar")
	check(main.hotbar_ui.use_slot(0)["ok"], "registered potion can be consumed normally")
	check_eq(main.player.get_current_hp(), 85, "Healing Potion restores 35 HP")
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 0, "one potion spent")
	main.set_tick_input(Vector2i.ZERO)
	main.advance_fixed_tick()
	check(main.run_manager.end_run(false, "test")["ok"], "record saved")
	check(main.replay_last_run()["ok"], "record opens in replay")
	main.player.take_damage(50, null)
	main.advance_fixed_ticks(drop_tick)
	check_eq(_potions(), dropped, "same replay drop and cell")
	main.advance_fixed_ticks(pickup_tick - drop_tick - 1)
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 0, "no early pickup on replay")
	main.advance_fixed_tick()
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 1, "pickup on the same tick on replay")
	check_eq(main.hotbar_ui.get_slot_item_id(0), "", "legacy replay waits for recorded hotbar_assign")
	check_eq(main.player.get_current_hp(), 50, "potion not applied before its recorded action")
	main.advance_fixed_tick()
	check_eq(main.player.get_current_hp(), 85, "same final HP on replay")
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 0, "same final inventory on replay")


func test_replay_preserves_potions_spent_by_the_paused_inventory() -> void:
	_start_main(CRATE_SEED)
	main.player.take_damage(10, null)
	check(main.inventory_manager.add_item(POTION_ID, 2), "fixture adds two potions")
	check(main.hotbar_ui.assign_item(0, POTION_ID)["ok"], "hotbar is assigned")
	check(main.inventory_ui.open_inventory(), "opens paused inventory")
	for i in 2:
		check(main.hotbar_ui.use_slot(0).get("queued", false), "potion queued while paused")
	check_eq(main.player.get_current_hp(), 90, "healing waits for resume")
	main.inventory_ui.close_inventory()
	check_eq(main.player.get_current_hp(), 100, "first potion fills HP")
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 0, "second queued potion is also spent")
	main.advance_fixed_tick()
	check(main.run_manager.end_run(false, "test")["ok"], "record saved")
	var actions: Array = main.run_manager.last_run["actions"]
	check_eq(actions.size(), 4, "record keeps the hotbar assign, both queued uses and their flush")
	check(main.replay_last_run()["ok"], "record opens in replay")
	main.player.take_damage(10, null)
	main.inventory_manager.add_item(POTION_ID, 2)
	main.advance_fixed_tick()
	check_eq(main.player.get_current_hp(), 100, "replay matches HP")
	check_eq(main.inventory_manager.get_item_count(POTION_ID), 0, "replay spends both potions")
