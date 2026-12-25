extends "res://tests/test_case.gd"

const Generator := preload("res://scripts/generation/room_grid_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const SpikeTraps := preload("res://scripts/rooms/spike_traps.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const MainScene := preload("res://main.tscn")
const STEPS := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]

var main: Main
var records_dir: String


func _start(seed_value: int = 42, config: Dictionary = Main.DEFAULT_RUN_CONFIG) -> void:
	records_dir = "user://test_shop/%d" % Time.get_ticks_usec()
	await _load_main()
	check(main.start_run(seed_value, config)["ok"], "start shop test run")


func _load_main() -> void:
	main = MainScene.instantiate()
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	await (Engine.get_main_loop() as SceneTree).process_frame


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		var dir := DirAccess.open(records_dir)
		if dir != null:
			for file in dir.get_files():
				dir.remove(file)
			DirAccess.remove_absolute(records_dir)


func test_config_and_legacy_reward_streams() -> void:
	for bad in [1, "true", 0.0, null]:
		var invalid := Generator.DEFAULT_CONFIG.duplicate()
		invalid["shop_rooms"] = bad
		check(Generator.check_config(invalid) != "", "reject invalid shop flag")
	var disabled := Generator.DEFAULT_CONFIG.duplicate()
	disabled["shop_rooms"] = false
	var missing := disabled.duplicate()
	missing.erase("shop_rooms")
	for seed_value in 30:
		var a := Generator.generate_dungeon(seed_value, missing)
		var b := Generator.generate_dungeon(seed_value, disabled)
		check_eq(a, b, "missing and false preserve generator output")
		var old_types := RoomTypes.assign_room_types(a, RoomTypes.room_rng(seed_value))
		var enabled := Generator.generate_dungeon(seed_value, Generator.DEFAULT_CONFIG)
		var new_types := RoomTypes.assign_room_types(enabled, RoomTypes.room_rng(seed_value))
		check_eq(old_types.count(RoomTypes.Type.SHOP), 0, "legacy has no shop")
		check_eq(new_types.find(RoomTypes.Type.TREASURE), old_types.find(RoomTypes.Type.TREASURE), "treasure unchanged")
		for i in old_types.size():
			var old := RoomReward.room_reward(seed_value, i)
			var new := RoomReward.room_reward(seed_value, i, true)
			check_eq(new[0]["amount"], old[0]["amount"], "same room coin reward")
			check_eq(new.slice(1), old.slice(1), "other reward rolls unchanged")
	var small := Generator.DEFAULT_CONFIG.duplicate()
	small["min_rooms"] = 5
	small["max_rooms"] = 5
	var dungeon := Generator.generate_dungeon(42, small)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(42))
	check_eq(types.count(RoomTypes.Type.SHOP), 0, "keep at least two combat rooms")


func test_enemy_drop_probabilities_and_seed() -> void:
	for archetype in Enemy.Archetype.values():
		var counts := [0, 0, 0]
		for seed_value in 200:
			for event in 40:
				var drops := RoomReward.enemy_reward(seed_value, event, archetype)
				check_eq(drops, RoomReward.enemy_reward(seed_value, event, archetype), "same death seed and event")
				var heal_count := 0
				for drop in drops:
					counts[drop["kind"]] += 1
					if drop["kind"] == RoomReward.Kind.COIN:
						var max_amount := 1 if archetype in [Enemy.Archetype.CRAWLER, Enemy.Archetype.SPITTER] else 2
						check(drop["amount"] >= 1 and drop["amount"] <= max_amount, "archetype coin range")
					else:
						heal_count += 1
						if drop["kind"] == RoomReward.Kind.HEART:
							check_eq(drop["amount"], 15, "small heart heals 15 HP")
				check(heal_count <= 1, "at most one healing drop")
		for kind in 3:
			check(absf(counts[kind] / 80.0 - [60, 8, 6][kind]) < 2.0, "enemy drop rate %d: %s" % [kind, counts])
	var crate_potions := 0
	var explosive := 0
	var speed := 0
	for seed_value in 200:
		for event in 40:
			if RoomReward.rolls_potion(seed_value, event, RoomReward.SHOP_CRATE_POTION_CHANCE):
				crate_potions += 1
			else:
				var flask := RoomReward.roll_crate_flask(seed_value, event)
				check_eq(flask, RoomReward.roll_crate_flask(seed_value, event), "repeat crate flask roll")
				explosive += int(flask == TreasureLoot.EXPLOSIVE_FLASK_ID)
				speed += int(flask == TreasureLoot.SPEED_FLASK_ID)
	check(absf(crate_potions / 80.0 - 15.0) < 2.0, "crate potion rate 15%")
	check(absf(explosive / 80.0 - 6.0) < 1.5, "explosive flask rate 6%")
	check(absf(speed / 80.0 - 6.0) < 1.5, "speed flask rate 6%")


func test_exploder_and_boss_minions_do_not_roll_loot() -> void:
	await _start()
	var manager = main.room_reward_manager
	var origin := main.player.cell + Vector2i.RIGHT
	var enemy: Enemy = main._spawn_enemy_for_archetype(origin, 20, Enemy.Archetype.EXPLODER)["enemy"]
	check(is_instance_valid(enemy), "spawn exploder")
	enemy._explode(null)
	check(manager.get_drops().is_empty(), "self-detonation leaves no drops")
	main.boss.take_damage(int(main.boss.get_max_hp() * 0.6), main.player)
	var minions := main.get_boss_minions()
	check_eq(minions.size(), 2, "boss summoned minions")
	for minion in minions:
		minion.take_damage(99999, main.player)
	check(manager.get_drops().is_empty(), "boss minions leave no drops")
	enemy = main._spawn_enemy_for_archetype(origin, 20, Enemy.Archetype.EXPLODER)["enemy"]
	check(is_instance_valid(enemy), "spawn another exploder")
	enemy.take_damage(99999, main.player)
	var actual: Array = manager.get_drops().values()
	check(not actual.is_empty(), "player-killed exploder rolls loot")
	check_eq(actual, RoomReward.enemy_reward(42, 0, Enemy.Archetype.EXPLODER), "kill before blast uses normal reward")


func _enter_combat() -> int:
	var room := main.room_types.find(RoomTypes.Type.COMBAT)
	var cell: Vector2i = main.room_controller.get_room_rect(room).get_center()
	main.player.cell = cell
	main.player.position = main.dungeon_grid.cell_center(cell)
	main.player.moved.emit(cell)
	return room


func _kill_waves(room: int) -> void:
	for wave in 2:
		for enemy in main._enemies_by_room.get(room, []).duplicate():
			enemy.take_damage(99999, main.player)


func test_clear_coin_sweep_and_collision() -> void:
	await _start()
	var room := _enter_combat()
	var manager = main.room_reward_manager
	var cell: Vector2i = main.player.cell + Vector2i.UP
	manager.drop_loot(cell, {"kind": RoomReward.Kind.HEART, "amount": 15})
	manager.drop_loot(cell, {"kind": RoomReward.Kind.COIN, "amount": 2})
	manager.drop_loot(cell, {"kind": RoomReward.Kind.POTION, "amount": 1})
	var outside: Vector2i = main.dungeon_grid.start_cell
	manager.drop_loot(outside, {"kind": RoomReward.Kind.COIN, "amount": 3})
	check_eq(manager.get_drops().size(), 4, "drops sharing an event cell occupy distinct cells")
	_kill_waves(room)
	var coin_total := 0
	var expected: Dictionary = manager.get_drops()
	for drop_cell in expected.keys():
		if main.room_controller.room_at(drop_cell) == room and expected[drop_cell]["kind"] == RoomReward.Kind.COIN:
			coin_total += int(expected[drop_cell]["amount"])
			expected.erase(drop_cell)
	check(coin_total >= 3, "sweep includes existing coins and room reward")
	var sound_count: int = main.sound_manager.history.count("coin")
	main.set_tick_input(Vector2i.ZERO)
	main.advance_fixed_tick()
	check_eq(manager.coins, coin_total, "all room coins credited by tick end")
	check_eq(manager.get_drops(), expected, "other room coins and healing/equipment stay on floor")
	check_eq(main.sound_manager.history.count("coin"), sound_count + 1, "one sound for the entire sweep")
	check(not manager._coin_flights.is_empty(), "coin flight starts after credit")
	main.advance_fixed_ticks(3)
	check_eq(manager.coins, coin_total, "fixed ticks do not credit flights again")


func test_death_in_clear_tick_cancels_coin_sweep() -> void:
	await _start()
	var room := _enter_combat()
	main.player.moved.connect(func(_cell: Vector2i) -> void:
		_kill_waves(room)
		main.player.take_damage(99999, null)
	, CONNECT_ONE_SHOT)
	main.set_tick_input(Vector2i.DOWN)
	main.advance_fixed_tick()
	check(not main.player.is_alive(), "player died during the fixed tick")
	check_eq(main.room_controller.get_state(room), main.room_controller.State.CLEARED, "room cleared during the same tick")
	check_eq(main.room_reward_manager.coins, 0, "death takes precedence over coin sweep")


func test_shop_placement_over_1000_seeds() -> void:
	var shapes := {}
	for seed_value in 1000:
		var dungeon := Generator.generate_dungeon(seed_value, Generator.DEFAULT_CONFIG)
		check(dungeon["ok"], "valid floor %d" % seed_value)
		if not dungeon["ok"]:
			continue
		var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value))
		check_eq(types.count(RoomTypes.Type.SHOP), 1, "one shop per floor")
		check(types.count(RoomTypes.Type.COMBAT) >= 2, "enough combat rooms")
		var shop := types.find(RoomTypes.Type.SHOP)
		if shop < 0:
			continue
		var path := RoomTypes._path_rooms(dungeon["room_neighbors"], types.find(RoomTypes.Type.START), types.find(RoomTypes.Type.BOSS))
		for i in types.size():
			if types[i] != RoomTypes.Type.COMBAT:
				continue
			if not path.has(i):
				check(not path.has(shop), "prefer off-path shop")
				if dungeon["room_neighbors"][i].size() == 1:
					check_eq(dungeon["room_neighbors"][shop].size(), 1, "prefer off-path dead end")
		shapes[dungeon["room_shapes"][shop]] = true
		var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]
		var room: Dictionary = dungeon["rooms"][shop]
		var rect := Rect2i(room["position"], room["size"])
		var seller := ShopMerchant.merchant_cell(rect, grid)
		check(rect.has_point(seller) and grid.is_walkable(seller), "merchant on walkable floor")
		var obstacles := RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(seed_value))
		for obstacle in obstacles:
			check(obstacle["room"] != shop, "no obstacles in shop")
		for trap in SpikeTraps.build(dungeon, types, obstacles, SpikeTraps.trap_rng(seed_value)):
			check(trap["room"] != shop, "no traps in shop")
		grid.set_cell_solid(seller, true)
		var reachable := _reachable(grid, rect, rect.get_center(), seller)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, y)
				if grid.is_walkable(cell):
					check(reachable.has(cell), "shop remains connected at seed %d" % seed_value)
		var goods := ShopCatalog.roll(seed_value, shop)
		check_eq(goods, ShopCatalog.roll(seed_value, shop), "deterministic goods")
		var ids := {}
		for entry in goods:
			ids[entry["id"]] = true
		check_eq(ids.size(), 4, "four distinct products")
		check_eq(goods[0]["id"], TreasureLoot.HEALING_POTION_ID, "healing potion first")
		check_eq(goods[0]["stock"], 2, "two healing potions")
		check(goods[1]["id"] in [TreasureLoot.EXPLOSIVE_FLASK_ID, TreasureLoot.SPEED_FLASK_ID], "one utility flask")
		check_eq(goods[1]["stock"], 2, "two utility flasks")
		check(ShopCatalog.EQUIPMENT.has(goods[2]["id"]), "equipment third")
		check(goods[3].get("offer", false), "one combat boon fourth")
		check(not ids.has("coin_pouch"), "no coin pouch for sale")
	check_eq(shapes.size(), Generator.SHAPES.size(), "all six shapes sampled")


func _reachable(grid: DungeonGrid, rect: Rect2i, start: Vector2i, seller: Vector2i) -> Dictionary:
	if start == seller:
		start += Vector2i.RIGHT
	var seen := {start: true}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		for step in STEPS:
			var next: Vector2i = cell + step
			if rect.has_point(next) and grid.is_walkable(next) and not seen.has(next):
				seen[next] = true
				queue.append(next)
	return seen


func test_economy_200_seeds_three_floors() -> void:
	var totals := [0, 0, 0]
	var potions := [0, 0, 0]
	var explosive_flasks := [0, 0, 0]
	var speed_flasks := [0, 0, 0]
	var hearts := [0, 0, 0]
	var enemies := [0, 0, 0]
	var crates := [0, 0, 0]
	var minimum_income := [100, 100, 100]
	var minimum_combat := [100, 100, 100]
	var purchases := [0, 0, 0]
	var short_floors: Array[String] = []
	var rich_distinct_seeds: Array[int] = []
	var stock_prices := [0, 0, 0]
	var max_pouches := [0, 0, 0]
	records_dir = "user://test_shop/economy_%d" % Time.get_ticks_usec()
	await _load_main()
	main.sound_manager.set_muted(true)
	for seed_value in 200:
		check(main.start_run(seed_value, Main.DEFAULT_RUN_CONFIG)["ok"], "start economy run")
		var run_income := 0
		var run_stock_cost := 0
		var run_distinct_cost := 0
		for i in 3:
			if i > 0:
				check(main.run_manager.start_next_floor()["ok"], "next economy floor")
			var manager = main.room_reward_manager
			var starting_coins: int = manager.coins
			# Use production waves and death callbacks, entering each room at its center.
			# All Exploders are killed before detonation and every crate is broken.
			for room in main.room_types.size():
				if main.room_types[room] != RoomTypes.Type.COMBAT:
					continue
				var cell: Vector2i = main.room_controller.get_room_rect(room).get_center()
				main.player.cell = cell
				main.player.position = main.dungeon_grid.cell_center(cell)
				main.player.moved.emit(cell)
				for wave in 2:
					var living: Array = main._enemies_by_room.get(room, []).duplicate()
					enemies[i] += living.size()
					for enemy in living:
						if is_instance_valid(enemy) and enemy.is_alive():
							enemy.take_damage(99999, main.player)
							if is_instance_valid(enemy) and enemy.has_method("is_resurrecting") and enemy.is_resurrecting():
								enemy.step_tick(2.0)
								if is_instance_valid(enemy) and enemy.is_alive():
									enemy.take_damage(99999, main.player)
				check_eq(main.room_controller.get_state(room), main.room_controller.State.CLEARED, "both waves cleared")
				manager.collect_cleared_room_coins()
			var combat_income: int = manager.coins - starting_coins
			minimum_combat[i] = mini(minimum_combat[i], combat_income)
			for obstacle in main.room_obstacles:
				if obstacle["kind"] == RoomObstacles.Kind.CRATE:
					crates[i] += 1
					for hit in RoomObstacles.CRATE_HITS:
						main.damage_obstacle(obstacle["cell"])
			var income: int = manager.coins - starting_coins
			for drop in manager.get_drops().values():
				match drop["kind"]:
					RoomReward.Kind.COIN: income += int(drop["amount"])
					RoomReward.Kind.POTION:
						match drop.get("item_id", TreasureLoot.HEALING_POTION_ID):
							TreasureLoot.EXPLOSIVE_FLASK_ID: explosive_flasks[i] += int(drop["amount"])
							TreasureLoot.SPEED_FLASK_ID: speed_flasks[i] += int(drop["amount"])
							_: potions[i] += int(drop["amount"])
					RoomReward.Kind.HEART: hearts[i] += 1
			var goods := main.shop_merchant.goods
			var unit_prices: Array[int] = []
			for entry in goods:
				run_distinct_cost += int(entry["price"])
				for unit in entry["stock"]:
					unit_prices.append(entry["price"])
			unit_prices.sort()
			var cost := 0
			var budget := income
			for price in unit_prices:
				cost += price
				if budget >= price:
					budget -= price
					purchases[i] += 1
			check(income >= unit_prices[0], "seed %d floor %d can afford a product before boss (%d coins)" % [seed_value, i + 1, income])
			if combat_income < unit_prices[0]:
				short_floors.append("seed %d floor %d (%d coins)" % [seed_value, i + 1, combat_income])
			minimum_income[i] = mini(minimum_income[i], income)
			totals[i] += income
			stock_prices[i] += cost
			run_stock_cost += cost
			# Include the boss and every optional chest pouch in the run's upper budget.
			run_income += income + (RoomReward.BOSS_COINS if i < 2 else 0)
			potions[i] += 1
			var chest := main.get_treasure_chests()[0]
			for offer in TreasureChoice.roll_offers(TreasureLoot.chest_rng(SeedUtils.floor_seed(seed_value, i + 1), chest.room_index, chest.cell)):
				if offer["offer_id"] == "coin_pouch":
					run_income += 25
					max_pouches[i] += 25
			await (Engine.get_main_loop() as SceneTree).process_frame
		check(run_income < run_stock_cost, "seed %d cannot buy out all shops even with coin pouches and crates" % seed_value)
		if run_income >= run_distinct_cost:
			rich_distinct_seeds.append(seed_value)
		check(main.run_manager.end_run(false, "economy test")["ok"], "finish economy run")
	check(rich_distinct_seeds.size() <= 10, "almost no seeds can buy every distinct product: %s" % [rich_distinct_seeds])
	# Coins are rolled per kill, so a rare floor needs its crates to reach the first price.
	check(short_floors.size() <= 6, "at most 1%% of floors are short from combat alone: %s" % [short_floors])
	for i in 3:
		var mean_purchases: float = purchases[i] / 200.0
		print("SHOP ECONOMY floor %d: coins %.2f, minimum %d, minimum combat %d, potions %.2f, hearts %.2f, enemies %.2f, crates %.2f, optional pouch %.2f, purchases %.2f, stock cost %.2f" % [
			i + 1, totals[i] / 200.0, minimum_income[i], minimum_combat[i], potions[i] / 200.0, hearts[i] / 200.0, enemies[i] / 200.0,
			crates[i] / 200.0, max_pouches[i] / 200.0, mean_purchases, stock_prices[i] / 200.0])
		print("SHOP FLASKS floor %d: explosive %.2f, speed %.2f" % [i + 1, explosive_flasks[i] / 200.0, speed_flasks[i] / 200.0])
		check(mean_purchases >= 1.0 and mean_purchases <= 3.2, "mean floor %d purchases %.2f" % [i + 1, mean_purchases])

func _stand_by_shop() -> void:
	var seller := main.shop_merchant
	var cell := seller.cell + Vector2i.DOWN
	main.player.cell = cell
	main.player.position = main.dungeon_grid.cell_center(cell)
	main.player.moved.emit(cell)


func test_purchase_failures_stock_fog_and_modal() -> void:
	await _start()
	var seller := main.shop_merchant
	check(not seller.visible, "unvisited merchant hidden")
	for entry in main.minimap.get_room_display_states():
		check(entry["type"] != RoomTypes.Type.SHOP, "unvisited shop absent from minimap")
	main.room_reward_manager.add_coins(7)
	var action := {"type": "buy", "shop": seller.room_index, "index": 0}
	check_eq(main.apply_shop_action(action)["error"], "out_of_range", "reject remote buy")
	_stand_by_shop()
	check(seller.visible, "merchant revealed when visited")
	check(main.dungeon_grid.is_cell_solid(seller.cell), "merchant blocks movement")
	check_eq(main.hud.get_interaction_prompt(), "[F] Mua đồ", "Vietnamese prompt")
	check_eq(main.room_controller.get_living_enemy_count(seller.room_index), 0, "peaceful shop")
	check(main.room_controller.get_locked_cells().is_empty(), "doors stay open")
	check(main.try_interact_with_shop()["ok"], "open shop")
	check(main.get_tree().paused, "shop pauses play")
	check(not main.open_pause_menu(), "pause menu excluded")
	check(not main.inventory_ui.open_inventory(), "inventory excluded")
	check(not main.hotbar_ui.can_use_checker.call(), "hotbar excluded")
	check_eq(main._camera_look_target(), Vector2.ZERO, "mouse look disabled while shopping")
	check(main.shop_ui._rows[0]["button"].disabled, "unaffordable button disabled")
	check_eq(main.shop_ui.buy_at(0)["error"], "not_enough_coins", "insufficient funds")
	check_eq(main.room_reward_manager.coins, 7, "failed buy keeps coins")
	main.room_reward_manager.add_coins(100)
	while main.inventory_manager.add_item("chain_mail"):
		pass
	check_eq(main.shop_ui.buy_at(0)["error"], "inventory_full", "full bag refuses potion")
	check_eq(main.room_reward_manager.coins, 107, "full bag refund unnecessary")
	check_eq(seller.goods[0]["stock"], 2, "failed purchase leaves stock")
	main.inventory_manager.remove_item("chain_mail", 12)
	check(main.shop_ui.buy_at(0)["ok"], "buy first potion")
	check(main.shop_ui.buy_at(0)["ok"], "buy second potion")
	check_eq(main.shop_ui.buy_at(0)["error"], "sold_out", "only two potions")
	check_eq(main.room_reward_manager.coins, 87, "pay exactly twice")
	check_eq(main.get_items_collected(), 2, "purchases count as collected items")
	var buys: Array = main.run_manager.current_run["actions"].filter(func(entry: Dictionary) -> bool: return entry["type"] == "buy")
	check_eq(buys.size(), 2, "record only successful buys")
	main.shop_ui.close_shop()
	check(not main.get_tree().paused, "close restores play")
	main.try_interact_with_shop()
	check_eq(seller.goods[0]["stock"], 0, "reopening preserves sold stock")
	# A full-heal offer has the same failure contract as a chest.
	seller.goods[2] = ShopCatalog.BOONS[2].duplicate()
	seller.goods[2]["stock"] = 1
	seller.goods[2]["offer"] = true
	check_eq(main.shop_ui.buy_at(2)["error"], "hp_full", "refuse full health")
	check_eq(main.room_reward_manager.coins, 87, "no charge for full health")
	main.player.take_damage(30, null)
	check(main.shop_ui.buy_at(2)["ok"], "heal when injured")
	check_eq(main.player.get_current_hp(), main.player.get_max_hp(), "full heal applied")
	seller.goods[3] = ShopCatalog.BOONS[6].duplicate()
	seller.goods[3]["stock"] = 1
	seller.goods[3]["offer"] = true
	main.player.add_run_boon("poison", 1)
	var balance: int = main.room_reward_manager.coins
	check_eq(main.shop_ui.buy_at(3)["error"], "boon_full", "refuse already active poison")
	check_eq(main.room_reward_manager.coins, balance, "no charge for redundant boon")


func test_shop_keyboard_and_button_purchase() -> void:
	await _start()
	_stand_by_shop()
	main.room_reward_manager.add_coins(30)
	main.try_interact_with_shop()
	var click := main.shop_ui._rows[0]["button"] as Button
	click.pressed.emit()
	var key := InputEventKey.new()
	key.keycode = KEY_1
	key.pressed = true
	main.shop_ui._input(key)
	check_eq(main.shop_merchant.goods[0]["stock"], 0, "mouse button and keyboard both buy")
	check(click.disabled, "sold stock disables button")
	key.keycode = KEY_ESCAPE
	main.shop_ui._input(key)
	check(not main.shop_ui.is_shop_open() and not main.get_tree().paused, "Esc closes shop")
	main.try_interact_with_shop()
	key.keycode = KEY_F
	main.shop_ui._input(key)
	check(not main.shop_ui.is_shop_open() and not main.get_tree().paused, "F closes shop")


func test_spend_coins_atomic_with_failed_and_reentrant_grants() -> void:
	var manager := preload("res://scripts/loot/room_reward_manager.gd").new()
	manager.add_coins(10)
	check(not manager.spend_coins(11), "reject overdraft")
	check(not manager.spend_coins(0), "reject zero cost")
	check(not manager.spend_coins(6, func() -> bool: return false), "reject failed grant")
	check_eq(manager.coins, 10, "failures leave the balance")
	check(manager.spend_coins(6, func() -> bool:
		check(not manager.spend_coins(6), "reject nested spend")
		return true
	), "outer grant completes")
	check_eq(manager.coins, 4, "single atomic debit")
	manager.free()


func test_floor_change_keeps_coins_and_rolls_new_stock() -> void:
	await _start()
	var first := main.shop_merchant.goods.duplicate(true)
	main.room_reward_manager.add_coins(30)
	_stand_by_shop()
	main.try_interact_with_shop()
	main.shop_ui.buy_at(0)
	main.shop_ui.close_shop()
	check(main.run_manager.start_next_floor()["ok"], "start next floor")
	check_eq(main.room_reward_manager.coins, 20, "carry leftover coins")
	check_eq(main.shop_merchant.goods[0]["stock"], 2, "new stock")
	check_eq(main.shop_merchant.goods, ShopCatalog.roll(SeedUtils.floor_seed(42, 2), main.shop_merchant.room_index, 2), "floor-specific goods")
	check(first != main.shop_merchant.goods, "fixture has different goods next floor")


func test_font_supports_vietnamese_shop_text() -> void:
	var font: FontFile = load("res://assets/fonts/VT323-Regular.ttf")
	var all_text := "CỬA HÀNG Đóng Mua đồ Đã bán Bạn không đủ xu Túi đồ đã đầy Hồi sức Hiệu ứng này đã đạt tối đa. Bạn ở quá xa người bán. Chọn món bạn muốn mua."
	for entry in ShopCatalog.BOONS + [ShopCatalog.POTION] + ShopCatalog.FLASKS:
		all_text += entry["name"] + entry["description"]
	for entry in ShopCatalog.EQUIPMENT.values():
		all_text += entry["name"]
	for character in all_text:
		check(font.has_char(character.unicode_at(0)), "VT323 supports %s" % character)


func _walk_to_neighbor(target: Vector2i) -> bool:
	var start := main.player.cell
	var seen := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	var path: Array[Vector2i] = []
	while head < queue.size():
		var cell := queue[head]
		head += 1
		if (target - cell).abs().x + (target - cell).abs().y == 1:
			while cell != start:
				path.push_front(cell)
				cell = seen[cell]
			break
		for step in STEPS:
			var next: Vector2i = cell + step
			if seen.has(next) or not main.dungeon_grid.is_walkable(next):
				continue
			var room: int = main.room_controller.room_at(next)
			if room >= 0 and main.room_types[room] in [RoomTypes.Type.COMBAT, RoomTypes.Type.BOSS]:
				if main.room_controller.get_state(room) != main.room_controller.State.CLEARED:
					continue
			seen[next] = cell
			queue.append(next)
	if path.is_empty():
		return (target - start).abs().x + (target - start).abs().y == 1
	return _walk_path(path)


func _walk_path(path: Array[Vector2i]) -> bool:
	for cell in path:
		var direction := cell - main.player.cell
		for tick in 60:
			if main.player.cell == cell:
				break
			main.set_tick_input(direction)
			main.advance_fixed_tick()
		if main.player.cell != cell:
			return false
	return true


func _walk_to_first_combat() -> int:
	var start := main.player.cell
	var seen := {start: start}
	var queue: Array[Vector2i] = [start]
	var head := 0
	while head < queue.size():
		var cell := queue[head]
		head += 1
		var room: int = main.room_controller.room_at(cell)
		if room >= 0 and main.room_types[room] == RoomTypes.Type.COMBAT:
			var path: Array[Vector2i] = []
			while cell != start:
				path.push_front(cell)
				cell = seen[cell]
			return room if _walk_path(path) else -1
		for step in STEPS:
			var next: Vector2i = cell + step
			if seen.has(next) or not main.dungeon_grid.is_walkable(next):
				continue
			var next_room: int = main.room_controller.room_at(next)
			if next_room >= 0 and main.room_types[next_room] == RoomTypes.Type.BOSS:
				continue
			seen[next] = cell
			queue.append(next)
	return -1


func test_combat_loot_and_coin_sweep_replay_from_disk() -> void:
	# The first combat room of this seed drops both a heart and a leather vest.
	await _start(4)
	var room := _walk_to_first_combat()
	check(room >= 0, "enter combat through recorded movement")
	if room < 0:
		return
	main.player.set_auto_target_enabled(true)
	for tick in 1800:
		if main.room_controller.get_state(room) == main.room_controller.State.CLEARED or not main.player.is_alive():
			break
		var move := Vector2i.ZERO
		var target := main.player.find_nearest_valid_target()
		if target == null:
			var center: Vector2i = main.room_controller.get_room_rect(room).get_center()
			var offset := center - main.player.cell
			move = Vector2i(signi(offset.x), signi(offset.y))
		main.set_tick_input(move, true)
		main.advance_fixed_tick()
	check_eq(main.room_controller.get_state(room), main.room_controller.State.CLEARED, "clear both waves with recorded shots")
	check(main.player.is_alive(), "survive the fight")
	check(main.room_reward_manager.coins > 0, "earn coins in the same clear tick")
	var dropped: Dictionary = main.room_reward_manager.get_drops()
	var hp_before: int = main.player.get_current_hp()
	for cell in dropped:
		if main.room_controller.room_at(cell) == room:
			check(dropped[cell]["kind"] != RoomReward.Kind.COIN, "sweep leaves no room coins")
			if dropped[cell]["kind"] in [RoomReward.Kind.HEART, RoomReward.Kind.EQUIPMENT, RoomReward.Kind.POTION]:
				if main.room_reward_manager.get_drops().has(cell):
					check(_walk_to_neighbor(cell) and _walk_path([cell]), "walk onto dropped health or equipment")
	check(main.player.get_current_hp() > hp_before, "pick up heart during recorded play")
	check(main.inventory_manager.get_item_count("leather_vest") > 0, "collect dropped equipment during recorded play")
	var expected := _snapshot()
	var floor_drops: Dictionary = main.room_reward_manager.get_drops()
	check(main.run_manager.end_run(false, "loot replay test")["ok"], "write combat timeline to disk")
	var ticks: int = main.run_manager.last_run["tick_count"]
	main.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await _load_main()
	check(main.replay_last_run()["ok"], "reload combat replay from disk")
	main.advance_fixed_ticks(ticks)
	check_eq(_snapshot(), expected, "same balance, HP and inventory after replay")
	check_eq(main.room_reward_manager.get_drops(), floor_drops, "same remaining loot cells on replay")


func _snapshot() -> Array:
	return [
		main.player.cell, main.room_reward_manager.coins, main.inventory_manager.get_items(),
		main.player.get_current_hp(), main.player.get_max_hp(), main.get_items_collected(),
		main.shop_merchant.goods.duplicate(true),
	]


func test_replay_purchase_from_disk_using_real_movement() -> void:
	# Seed 358 has a coin-pouch chest and a shop accessible from the start.
	await _start(358)
	var chest := main.get_treasure_chests()[0]
	check(_walk_to_neighbor(chest.cell), "walk to treasure using recorded inputs")
	check(main.try_interact_with_chest()["ok"], "open chest in range")
	check(main.chest_loot_ui.choose_offer_at(2)["ok"], "choose 25 coins")
	main.chest_loot_ui.close_chest()
	check_eq(main.room_reward_manager.coins, 25, "coins earned in the replay timeline")
	check(_walk_to_neighbor(main.shop_merchant.cell), "walk to shop using recorded inputs")
	check(main.try_interact_with_shop()["ok"], "open merchant in range")
	check(main.shop_ui.buy_at(0)["ok"], "purchase potion")
	check(main.shop_ui.buy_at(2)["ok"], "purchase equipment")
	main.shop_ui.close_shop()
	check(main.equipment_manager.equip_item("leather_cap", "helmet")["ok"], "equip purchase and gain HP")
	main.set_tick_input(Vector2i.ZERO)
	main.advance_fixed_ticks(2)
	var expected := _snapshot()
	check_eq(main.room_reward_manager.coins, 0, "pay both prices")
	check_eq(main.player.get_max_hp(), 110, "equipment raises HP")
	check(main.run_manager.end_run(false, "shop replay test")["ok"], "save original run")
	var ticks: int = main.run_manager.last_run["tick_count"]
	main.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await _load_main()
	check(main.replay_last_run()["ok"], "load replay from disk")
	main.advance_fixed_ticks(ticks)
	check_eq(_snapshot(), expected, "replay restores coins, items, HP, stock and collection count")
	check(not main.shop_ui.is_shop_open(), "replay never opens shop")


func test_buy_action_validation() -> void:
	check(RunManagerScript._is_valid_action({"tick": 1, "type": "buy", "shop": 3, "index": 2}, 2), "valid purchase")
	for bad in [-1, 4, 1.5, "1", null]:
		check(not RunManagerScript._is_valid_action({"tick": 1, "type": "buy", "shop": 3, "index": bad}, 2), "invalid stock index")
	for bad in [-1, 1.5, "3", null]:
		check(not RunManagerScript._is_valid_action({"tick": 1, "type": "buy", "shop": bad, "index": 1}, 2), "invalid room index")


func test_boss_coins_only_with_shops_on_nonfinal_floors() -> void:
	await _start()
	var cell: Vector2i = main.boss.get_cell()
	main.boss.take_damage(99999, main.player)
	var coin_amount := 0
	for drop in main.room_reward_manager.get_drops().values():
		if drop["kind"] == RoomReward.Kind.COIN:
			coin_amount += drop["amount"]
	check_eq(coin_amount, 10, "nonfinal boss drops ten coins")
	check_eq(main.room_reward_manager.get_drops()[cell]["kind"], RoomReward.Kind.POTION, "boss potion retained")
	main.advance_fixed_tick()
	check_eq(main.room_reward_manager.coins, 10, "boss coins swept on tick")
	check_eq(main.room_reward_manager.get_drops().size(), 1, "boss potion stays on floor")
	check(main.run_manager.start_next_floor()["ok"], "floor two")
	check(main.run_manager.start_next_floor()["ok"], "floor three")
	main.boss.take_damage(99999, main.player)
	for drop in main.room_reward_manager.get_drops().values():
		check(drop["kind"] != RoomReward.Kind.COIN, "final boss has no coins")


func test_legacy_config_replays_from_disk_without_shop() -> void:
	var legacy := Main.DEFAULT_RUN_CONFIG.duplicate()
	legacy.erase("shop_rooms")
	await _start(13, legacy)
	check(not is_instance_valid(main.shop_merchant), "legacy run has no merchant")
	var original_types := main.room_types.duplicate()
	main.set_tick_input(Vector2i.RIGHT)
	main.advance_fixed_ticks(20)
	var position_before := main.player.cell
	var balance: int = main.room_reward_manager.coins
	check(main.run_manager.end_run(false, "legacy replay test")["ok"], "save legacy run")
	main.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await _load_main()
	check(main.replay_last_run()["ok"], "current-version record without shop key still loads")
	main.advance_fixed_ticks(20)
	check_eq(main.player.cell, position_before, "legacy movement identical")
	check_eq(main.room_reward_manager.coins, balance, "legacy coins identical")
	check_eq(main.room_types, original_types, "legacy rooms identical")
	check(not is_instance_valid(main.shop_merchant), "legacy replay has no merchant")


func _flask_arena() -> Vector2i:
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config["variable_room_shapes"] = false
	await _start(42, config)
	var rect: Rect2i = main.room_controller.get_room_rect(main.room_types.find(RoomTypes.Type.START))
	var origin := rect.position + Vector2i(1, rect.size.y / 2)
	for at in main._obstacle_at.keys():
		if rect.has_point(at):
			main._obstacle_at.erase(at)
			main.dungeon_grid.set_cell_solid(at, false)
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main.player.set_auto_target_enabled(false)
	return origin


func _throw_flask(aim: Vector2) -> Projectile:
	check(main.inventory_manager.add_item(TreasureLoot.EXPLOSIVE_FLASK_ID), "add flask")
	check(main.inventory_manager.use_item(TreasureLoot.EXPLOSIVE_FLASK_ID, main.player)["ok"], "throw without target requirement")
	main.player.step_tick(Main.FIXED_TICK_SECONDS, Vector2i.ZERO, false, false, Vector2i.ZERO, aim)
	for shot in main.get_tree().get_nodes_in_group(Projectile.GROUP_NAME):
		if main.is_ancestor_of(shot) and shot.is_active() and shot.explosion_radius_cells > 0:
			return shot
	check(false, "fixed tick creates explosive projectile")
	return null


func _fly_flask(shot: Projectile) -> void:
	for i in 60:
		if not shot.is_active():
			break
		shot.step_tick(Main.FIXED_TICK_SECONDS)
	check(not shot.is_active(), "flask detonates once")


func test_flask_impact_area_and_boss() -> void:
	var origin := await _flask_arena()
	var hit := origin + Vector2i(3, 0)
	var enemy: Enemy = main.spawn_enemy(hit, 70)["enemy"]
	var neighbor: Enemy = main.spawn_enemy(hit + Vector2i(1, 1), 70)["enemy"]
	var outside: Enemy = main.spawn_enemy(hit + Vector2i(2, 0), 70)["enemy"]
	var hp := main.player.get_current_hp()
	var flask := _throw_flask(Vector2.RIGHT)
	if flask == null:
		return
	_fly_flask(flask)
	check_eq(enemy.get_current_hp(), 40, "direct hit deals 30 once")
	check_eq(neighbor.get_current_hp(), 40, "diagonal neighbor in radius also takes 30")
	check_eq(outside.get_current_hp(), 70, "outside radius stays unharmed")
	check_eq(main.player.get_current_hp(), hp, "blast never damages player")
	# A boss is damageable by the same projectile and combat manager.
	enemy.take_damage(9999, main.player)
	main.boss.cell = hit
	main.boss.position = main.dungeon_grid.cell_center(hit)
	main.boss.process_mode = Node.PROCESS_MODE_INHERIT
	var boss_hp: int = main.boss.get_current_hp()
	flask = _throw_flask(Vector2.RIGHT)
	_fly_flask(flask)
	check_eq(main.boss.get_current_hp(), boss_hp - 30, "boss takes the same explosive damage")


func test_flask_wall_crate_and_maximum_range() -> void:
	var origin := await _flask_arena()
	var blocker := origin + Vector2i(2, 0)
	var near: Enemy = main.spawn_enemy(origin + Vector2i(1, 1), 70)["enemy"]
	var behind: Enemy = main.spawn_enemy(blocker + Vector2i(1, 0), 70)["enemy"]
	# Adjacent solid side tile prevents diagonal blast propagation.
	var wall_index := blocker.y * main.dungeon_grid.width + blocker.x
	main.dungeon_grid._cells[wall_index] = DungeonGrid.WALL
	var hidden: Enemy = main.spawn_enemy(blocker + Vector2i(0, -1), 70)["enemy"]
	var flask := _throw_flask(Vector2.RIGHT)
	_fly_flask(flask)
	check_eq(near.get_current_hp(), 40, "wall impact hits near-side enemy")
	check_eq(behind.get_current_hp(), 70, "wall shields enemy")
	check_eq(hidden.get_current_hp(), 70, "blast cannot cross a blocked diagonal corner")
	check_eq(main.player.get_current_hp(), main.player.get_max_hp(), "nearby blast harmless to player")
	main.dungeon_grid._cells[wall_index] = DungeonGrid.FLOOR
	main.dungeon_grid.set_cell_solid(blocker, true)
	flask = _throw_flask(Vector2.RIGHT)
	_fly_flask(flask)
	check_eq(behind.get_current_hp(), 70, "pillar blocks projectile and blast")
	check(main.dungeon_grid.is_cell_solid(blocker), "pillar is unbreakable")
	main._obstacle_at[blocker] = {"kind": RoomObstacles.Kind.CRATE, "hits": RoomObstacles.CRATE_HITS, "loot": {}}
	flask = _throw_flask(Vector2.RIGHT)
	_fly_flask(flask)
	check(not main._obstacle_at.has(blocker) and main.dungeon_grid.is_walkable(blocker), "blast breaks crate in one use")
	check_eq(behind.get_current_hp(), 70, "crate blocks blast before breaking")
	behind.take_damage(9999, main.player)
	flask = _throw_flask(Vector2.RIGHT)
	_fly_flask(flask)
	check(is_equal_approx(flask.traveled_px, 6.0 * DungeonGrid.CELL_SIZE), "unobstructed flask expires at six cells")


func test_speed_flask_fixed_ticks_refresh_slow_and_floor_reset() -> void:
	await _start()
	var bag := main.inventory_manager
	var player := main.player
	check(bag.add_item(TreasureLoot.SPEED_FLASK_ID, 3), "three speed flasks stack")
	check_eq(bag.get_used_slots(), 1, "max stack three")
	check(bag.use_item(TreasureLoot.SPEED_FLASK_ID, player)["ok"], "speed flask at full HP")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 1.4), "40 percent movement bonus")
	main.advance_fixed_ticks(479)
	check_eq(player.speed_boost_ticks_remaining, 1, "expires after exactly 480 ticks")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 1.4), "still active at tick 479")
	main.advance_fixed_tick()
	check_eq(player.speed_boost_ticks_remaining, 0, "eight seconds elapsed")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 1.0), "base speed restored")
	check(bag.use_item(TreasureLoot.SPEED_FLASK_ID, player)["ok"], "second speed flask")
	main.advance_fixed_ticks(64)
	check(player.set_movement_speed_multiplier("test_poison", 0.5)["ok"], "poison slow accepted")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 0.7), "boost multiplied by poison slow")
	check(not player.set_movement_speed_multiplier("invalid", 1.4)["ok"], "slow API remains capped at one")
	check(main.inventory_ui.open_inventory(), "open inventory")
	check(main.inventory_ui.select_item(TreasureLoot.SPEED_FLASK_ID), "select speed flask")
	check(main.inventory_ui.use_selected_item(player)["queued"], "speed queues in inventory")
	check_eq(player.speed_boost_ticks_remaining, 416, "paused boost unchanged")
	main.inventory_ui.close_inventory()
	check_eq(player.speed_boost_ticks_remaining, 480, "refreshes full eight seconds")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 0.7), "refresh does not stack boost")
	player.clear_movement_slow("test_poison")
	check(is_equal_approx(player.get_movement_speed_multiplier(), 1.4), "clearing poison keeps boost")
	check(main.run_manager.start_next_floor()["ok"], "next floor")
	check_eq(player.speed_boost_ticks_remaining, 0, "floor reset clears boost")
	check(player.apply_speed_boost(1.4, 480)["ok"], "boost again")
	check(main.run_manager.end_run(false, "speed reset test")["ok"], "end run")
	check(main.start_run(43, Main.DEFAULT_RUN_CONFIG)["ok"], "new run")
	check_eq(player.speed_boost_ticks_remaining, 0, "new run clears boost")


func test_hotbar_auto_assign_click_and_feedback() -> void:
	await _start()
	var bar: HotbarUI = main.hotbar_ui
	var bag := main.inventory_manager
	var player := main.player
	var red := TreasureLoot.HEALING_POTION_ID
	var yellow := TreasureLoot.EXPLOSIVE_FLASK_ID
	var blue := TreasureLoot.SPEED_FLASK_ID
	var manager = main.room_reward_manager
	for id in [red, yellow, blue, red]:
		manager.drop_loot(player.cell, {"kind": RoomReward.Kind.POTION, "amount": 1, "item_id": id})
		manager._on_player_moved(player.cell)
	check_eq(bar.get_slot_item_id(0), red, "healing potion gets first slot")
	check_eq(bar.get_slot_item_id(1), yellow, "explosive flask gets next slot")
	check_eq(bar.get_slot_item_id(2), blue, "speed flask gets next slot")
	check_eq(bar.get_slot_item_id(3), "", "duplicate pickup does not fill another slot")
	bar.use_slot(3)
	check_eq(main.hud.get_loot_status(), "Ô trống.", "empty slot feedback")
	bar.use_slot(0)
	check_eq(main.hud.get_loot_status(), "Máu đang đầy.", "full HP feedback")
	check(main.inventory_ui.open_inventory(), "inventory open")
	var button := bar.get_node("Slots/Slot2Button") as Button
	button.pressed.emit()
	check_eq(bar.get_selected_slot_index(), 1, "click selects slot when paused")
	check_eq(bag.get_item_count(yellow), 1, "selection does not use flask")
	bar.use_slot(1)
	check_eq(main.hud.get_loot_status(), "Đóng túi để ném bình nổ.", "paused throw refused visibly")
	check(main.inventory_ui.select_item(yellow), "select flask in bag")
	check_eq(main.inventory_ui.use_selected_item(player)["error"], "close_inventory", "bag use refused")
	check_eq(bag.get_item_count(yellow), 1, "failed throw does not consume")
	main.inventory_ui.close_inventory()
	button = bar.get_node("Slots/Slot3Button") as Button
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = button.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = click.position
	var viewport := main.get_viewport()
	viewport.push_input(motion, true)
	viewport.push_input(click, true)
	Input.action_press("attack")
	check(main._attack_blocked_until_release, "click suppresses held attack")
	main.advance_fixed_tick()
	check_eq(player.get_attack_cooldown(), 0.0, "held hotbar click does not fire an arrow")
	Input.action_release("attack")
	var release := click.duplicate() as InputEventMouseButton
	release.pressed = false
	viewport.push_input(release, true)
	check_eq(bag.get_item_count(blue), 0, "click during play drinks flask")
	bar.use_slot(2)
	check_eq(main.hud.get_loot_status(), "Hết vật phẩm.", "exhausted slot feedback")
	check_eq(player.speed_boost_ticks_remaining, 480, "click activates boost")


func test_all_three_flasks_replay_from_disk() -> void:
	# Enlarged shaped combat rooms shift generated layouts and crate indices.
	# Seed 1677 has a reachable explosive crate, coin pouch and speed flask merchant.
	await _start(1677)
	var crate := Vector2i(42, 45)
	check(_walk_to_neighbor(crate), "walk to crate")
	var aim := crate - main.player.cell
	for tick in 45:
		main.set_tick_input(Vector2i.ZERO, true, false, aim)
		main.advance_fixed_tick()
		if not main._obstacle_at.has(crate):
			break
	check(not main._obstacle_at.has(crate), "break seeded crate using recorded shots")
	check(_walk_path([crate]), "collect explosive flask")
	check_eq(main.inventory_manager.get_item_count(TreasureLoot.EXPLOSIVE_FLASK_ID), 1, "crate gives explosive flask")
	var chest := main.get_treasure_chests()[0]
	check(_walk_to_neighbor(chest.cell), "walk to chest")
	check(main.try_interact_with_chest()["ok"], "open chest")
	check(main.chest_loot_ui.choose_offer_at(0)["ok"], "take coins")
	main.chest_loot_ui.close_chest()
	check(_walk_to_neighbor(main.shop_merchant.cell), "walk to shop")
	check(main.try_interact_with_shop()["ok"], "open shop")
	check(main.shop_ui.buy_at(0)["ok"], "buy healing potion")
	check(main.shop_ui.buy_at(1)["ok"], "buy speed flask")
	main.shop_ui.close_shop()
	var room := _walk_to_first_combat()
	check(room >= 0, "enter combat")
	if room < 0:
		return
	for tick in 300:
		if main.player.get_current_hp() < main.player.get_max_hp():
			break
		main.set_tick_input(Vector2i.ZERO)
		main.advance_fixed_tick()
	check(main.player.get_current_hp() < main.player.get_max_hp(), "take natural combat damage")
	var bar: HotbarUI = main.hotbar_ui
	var slots: Array[String] = []
	for i in 4:
		slots.append(bar.get_slot_item_id(i))
	check(bar.use_slot(slots.find(TreasureLoot.HEALING_POTION_ID))["ok"], "heal through hotbar")
	check(main.inventory_ui.open_inventory(), "open bag to drink speed flask")
	check(main.inventory_ui.select_item(TreasureLoot.SPEED_FLASK_ID), "select speed flask")
	check(main.inventory_ui.use_selected_item(main.player)["queued"], "queue speed flask")
	main.inventory_ui.close_inventory()
	var launches: Array[Vector2] = []
	main.player.projectile_fired.connect(func(shot: Projectile, _direction: Vector2i) -> void:
		if shot.explosion_radius_cells > 0:
			launches.append(shot.velocity_dir)
	)
	check(bar.use_slot(slots.find(TreasureLoot.EXPLOSIVE_FLASK_ID))["ok"], "throw through hotbar")
	var aim_vector := Vector2(1.0, -0.35).normalized()
	main.set_tick_input(Vector2i.ZERO, false, false, Vector2i.ZERO, aim_vector)
	main.advance_fixed_ticks(8)
	var flight_tick := main.current_tick
	var flight_state := _flask_replay_state()
	main.advance_fixed_ticks(40)
	check_eq(launches.size(), 1, "one explosive projectile launched")
	for item_id in [TreasureLoot.HEALING_POTION_ID, TreasureLoot.EXPLOSIVE_FLASK_ID, TreasureLoot.SPEED_FLASK_ID]:
		check_eq(main.inventory_manager.get_item_count(item_id), 0, "all three flasks spent")
	var expected := _snapshot()
	var blast_state := _flask_replay_state()
	check(main.run_manager.end_run(false, "flask replay test")["ok"], "save three flask uses")
	var ticks: int = main.run_manager.last_run["tick_count"]
	main.queue_free()
	await (Engine.get_main_loop() as SceneTree).process_frame
	await _load_main()
	check(main.replay_last_run()["ok"], "reload record from disk")
	var replay_launches: Array[Vector2] = []
	main.player.projectile_fired.connect(func(shot: Projectile, _direction: Vector2i) -> void:
		if shot.explosion_radius_cells > 0:
			replay_launches.append(shot.velocity_dir)
	)
	main.advance_fixed_ticks(flight_tick)
	check_eq(_flask_replay_state(), flight_state, "replay matches boost, hotbar, targets and flight state")
	main.advance_fixed_ticks(ticks - flight_tick)
	check_eq(_snapshot(), expected, "replay preserves HP, stock, bag and coins")
	check_eq(_flask_replay_state(), blast_state, "replay reconstructs explosion effects on gameplay")
	check_eq(replay_launches, launches, "off-axis throw direction identical after disk replay")


func _flask_replay_state() -> Array:
	var shots: Array = []
	for shot in main.get_tree().get_nodes_in_group(Projectile.GROUP_NAME):
		if main.is_ancestor_of(shot) and shot.is_active():
			shots.append([shot.cell, shot.position, shot.velocity_dir, shot.traveled_px])
	var living: Array = []
	for target in main._get_auto_target_candidates():
		living.append([target.get_cell(), target.get_current_hp()])
	return [main.player.speed_boost_ticks_remaining, main.hotbar_ui.get_hotbar_state(), shots, living, main.room_reward_manager.get_drops()]


# Push physical window coordinates through Viewport so stretch scaling and GUI
# hit testing are exercised together with Main's attack suppression.
func _click_control(control: Control, double_click: bool = false) -> void:
	var viewport := control.get_viewport()
	var local_center := control.get_global_transform_with_canvas() * (control.size * 0.5)
	var window_position := viewport.get_final_transform() * local_center
	var motion := InputEventMouseMotion.new()
	motion.position = window_position
	motion.global_position = window_position
	viewport.push_input(motion, false)
	for pressed in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.position = window_position
		click.global_position = window_position
		click.pressed = pressed
		click.double_click = double_click and pressed
		viewport.push_input(click, false)


func test_scaled_viewport_clicks_hotbar_inventory_assign_and_buy() -> void:
	await _start()
	var tree := main.get_tree()
	var old_size := tree.root.size
	var old_scale_size := tree.root.content_scale_size
	tree.root.content_scale_size = Vector2i(1152, 648)
	var red := TreasureLoot.HEALING_POTION_ID
	var blue := TreasureLoot.SPEED_FLASK_ID
	for resolution in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		tree.root.size = resolution
		await tree.process_frame
		await tree.process_frame
		var bag := main.inventory_manager
		bag.add_item(blue, 1)
		main.hotbar_ui.assign_item(0, blue)
		var slot := main.hotbar_ui.get_node("Slots/Slot1Button") as Button
		_click_control(slot)
		check_eq(bag.get_item_count(blue), 0, "Scaled hotbar click consumes speed flask at %s" % resolution)
		check_eq(main.player.speed_boost_ticks_remaining, 480, "Click applies speed boost")
		check(slot.get_node("Picture").modulate.a < 1.0 and slot.get_node("TimeRemaining").visible, "Exhausted slot fades while active timer remains")
		var outside := slot.get_global_rect().get_center() - Vector2(100, 0)
		check(not main.hotbar_ui.is_pointer_over_slot(outside), "Space outside slots stays playable")
		bag.add_item(red, 1)
		main.inventory_ui.open_inventory()
		await tree.process_frame
		var grid: GridContainer = main.inventory_ui.get_node("MarginContainer/VBoxContainer/ScrollContainer/ItemGrid")
		var item: Button
		for cell in grid.get_children():
			if cell.get_meta("item_id", "") == red:
				item = cell
				break
		check(item != null, "Bag displays the healing flask")
		if item != null:
			_click_control(item)
			check_eq(main.inventory_ui.get_selected_item_id(), red, "Scaled bag click selects item")
			_click_control(main.hotbar_ui.get_node("Slots/Slot4Button"))
			check_eq(main.hotbar_ui.get_selected_slot_index(), 3, "Scaled paused hotbar click selects assignment slot")
			await tree.process_frame
			var assign := main.inventory_ui.get_node("MarginContainer/VBoxContainer/Actions/AssignHotbarButton") as Button
			check_eq(assign.text, "Gán 4", "Assign button follows selected quick slot")
			_click_control(assign)
			check_eq(main.hotbar_ui.get_slot_item_id(3), red, "Scaled assign click stores healing flask")
		main.inventory_ui.close_inventory()
		_stand_by_shop()
		main.room_reward_manager.add_coins(30)
		main.try_interact_with_shop()
		await tree.process_frame
		var old_stock: int = main.shop_merchant.goods[0]["stock"]
		var old_coins: int = main.room_reward_manager.coins
		var price: int = main.shop_merchant.goods[0]["price"]
		_click_control(main.shop_ui._rows[0]["button"])
		check_eq(main.shop_merchant.goods[0]["stock"], old_stock - 1, "Scaled buy button decreases stock")
		check_eq(main.room_reward_manager.coins, old_coins - price, "Scaled buy button charges exact price")
		main.shop_ui.close_shop()
		bag.remove_item(red, bag.get_item_count(red))
	tree.root.content_scale_size = old_scale_size
	tree.root.size = old_size
	await tree.process_frame


func test_inventory_double_click_and_keyboard_use() -> void:
	await _start()
	var tree := main.get_tree()
	var bag := main.inventory_manager
	bag.add_item("vital_helm", 1)
	bag.add_item(TreasureLoot.HEALING_POTION_ID, 2)
	main.player.take_damage(50)
	main.inventory_ui.open_inventory()
	await tree.process_frame
	var grid: GridContainer = main.inventory_ui.get_node("MarginContainer/VBoxContainer/ScrollContainer/ItemGrid")
	var helm: Button
	var potion: Button
	for button in grid.get_children():
		if button.get_meta("item_id", "") == "vital_helm":
			helm = button
		elif button.get_meta("item_id", "") == TreasureLoot.HEALING_POTION_ID:
			potion = button
	_click_control(helm)
	_click_control(helm, true)
	check_eq(main.equipment_manager.get_equipment()["helmet"], "vital_helm", "Double click equips compatible helmet")
	await tree.process_frame
	potion = grid.get_child(0)
	_click_control(potion)
	var enter := InputEventKey.new()
	enter.keycode = KEY_ENTER
	enter.pressed = true
	tree.root.push_input(enter)
	check_eq(bag.get_item_count(TreasureLoot.HEALING_POTION_ID), 1, "Enter queues use for selected potion")
	check_eq(bag.get_deferred_effect_count(), 1, "Keyboard uses existing deferred consumption")
	main.inventory_ui.close_inventory()
	check_eq(bag.get_deferred_effect_count(), 0, "Closing bag flushes the queued effect")


func test_all_registered_items_rewards_and_slots_have_distinct_icons_and_tooltips() -> void:
	await _start()
	var seen := {}
	var ids: Array = main.item_database._definitions.keys()
	for offer_id in TreasureChoice.OFFER_IDS:
		if not ids.has(offer_id):
			ids.append(offer_id)
	for id in ids:
		var definition: ItemData = main.item_database.get_item_definition(id).get("definition")
		var texture := HudIcons.item_icon(id, definition)
		check(texture != null, "%s has an icon" % id)
		check(HudIcons.tooltip(id, definition).contains("\n"), "%s has a name and effect tooltip" % id)
		if texture != null:
			var pixels := texture.get_image()
			check(pixels != null and not pixels.is_empty(), "%s icon contains pixels" % id)
			if pixels != null:
				var signature := pixels.get_data().hex_encode()
				check(not seen.has(signature), "%s has a distinct image from %s" % [id, seen.get(signature, "")])
				seen[signature] = id
	for slot_type in ["weapon", "helmet", "armor", "boots", "accessory"]:
		check(HudIcons.item_icon(slot_type) != null and not HudIcons.tooltip(slot_type).is_empty(), "%s has placeholder and tooltip" % slot_type)
