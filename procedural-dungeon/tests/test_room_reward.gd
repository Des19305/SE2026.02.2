extends "res://tests/test_case.gd"
## Room-clear rewards (Issue #69): seeded rolls, drop placement, pickups, and
## the Main wiring that drops them when a combat room is cleared.

const RoomReward := preload("res://scripts/loot/room_reward.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const MainScene := preload("res://main.tscn")
const EquipmentRewards := preload("res://scripts/loot/equipment_rewards.gd")
const RoomRewardManager := preload("res://scripts/loot/room_reward_manager.gd")

var main: Main
var records_dir: String


func after_each() -> void:
	if is_instance_valid(main):
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		_remove_dir(records_dir)
	main = null


func _start_main(run_seed: int, config: Dictionary = Main.DEFAULT_RUN_CONFIG) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_room_reward/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	await _restart(run_seed, config)


## Main starts seed 42 in _ready; a run in progress must end before another starts.
func _restart(run_seed: int, config: Dictionary = Main.DEFAULT_RUN_CONFIG) -> void:
	main.run_manager.end_run(true, "test restart")
	var result: Dictionary = main.start_run(run_seed, config)
	check(bool(result.get("ok", false)), "run %d starts: %s" % [run_seed, result.get("error", "")])
	await (Engine.get_main_loop() as SceneTree).process_frame


func test_room_reward_manager_replaces_controller_connections() -> void:
	var reward_manager: RoomRewardManager = RoomRewardManager.new()
	var controller_script := _controller_signal_script()
	var first: Object = controller_script.new()
	var second: Object = controller_script.new()

	reward_manager.setup(42, first, null, null, false)
	check_eq(first.room_locked.get_connections().size(), 1,
		"first setup connects one room_locked callback")
	check_eq(first.room_cleared.get_connections().size(), 1,
		"first setup connects one room_cleared callback")

	reward_manager.setup(43, second, null, null, false)
	check_eq(first.room_locked.get_connections().size(), 0,
		"replacement disconnects old room_locked callback")
	check_eq(first.room_cleared.get_connections().size(), 0,
		"replacement disconnects old room_cleared callback")
	check_eq(second.room_locked.get_connections().size(), 1,
		"replacement connects exactly one room_locked callback")
	check_eq(second.room_cleared.get_connections().size(), 1,
		"replacement connects exactly one room_cleared callback")

	reward_manager.setup(43, second, null, null, false)
	check_eq(second.room_locked.get_connections().size(), 1,
		"same-controller setup does not duplicate room_locked callbacks")
	check_eq(second.room_cleared.get_connections().size(), 1,
		"same-controller setup does not duplicate room_cleared callbacks")

	reward_manager.free()


func _controller_signal_script() -> GDScript:
	var script := GDScript.new()
	script.source_code = """
extends RefCounted
signal room_locked(room_index: int)
signal room_cleared(room_index: int)
signal room_entered(room_index: int)
var room_types: Array = []
func get_state(_room_index: int) -> int:
	return 0
enum State { UNVISITED, IN_COMBAT, CLEARED }
"""
	script.reload()
	return script


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file in dir.get_files():
		dir.remove(file)
	DirAccess.remove_absolute(path)


# --- Pure functions ----------------------------------------------------------

func test_same_seed_and_room_give_same_reward() -> void:
	for run_seed in [0, 42, 1000, 2_147_483_647]:
		for room in 6:
			check_eq(RoomReward.room_reward(run_seed, room), RoomReward.room_reward(run_seed, room),
				"seed %d room %d" % [run_seed, room])


func test_reward_does_not_depend_on_clear_order() -> void:
	var forward: Array = []
	for room in 6:
		forward.append(RoomReward.room_reward(77, room))
	var backward: Array = []
	for room in range(5, -1, -1):
		backward.push_front(RoomReward.room_reward(77, room))
	check_eq(forward, backward, "each room has its own stream")


func test_every_reward_has_coins_in_range_and_at_most_one_heal() -> void:
	var heals := 0
	var equipment := 0
	for run_seed in 200:
		var drops: Array = RoomReward.room_reward(run_seed, run_seed % 7)
		check(drops.size() >= 1 and drops.size() <= 3, "one to three drops")
		check_eq(drops[0]["kind"], RoomReward.Kind.COIN, "coins first")
		var amount: int = drops[0]["amount"]
		check(amount >= RoomReward.COIN_RANGE.x and amount <= RoomReward.COIN_RANGE.y, "coin amount %d" % amount)
		var room_heals := 0
		for drop in drops.slice(1):
			if drop["kind"] == RoomReward.Kind.EQUIPMENT:
				equipment += 1
				check(EquipmentRewards.is_reward_item(drop["item_id"]), "known item %s" % drop["item_id"])
			else:
				room_heals += 1
				check(drop["kind"] in [RoomReward.Kind.HEART, RoomReward.Kind.POTION], "other drops heal or give a potion")
				if drop["kind"] == RoomReward.Kind.POTION:
					check_eq(drop["amount"], 1, "room-clear reward gives one potion item")
		check(room_heals <= 1, "at most one heal per room")
		heals += room_heals
	# 45% and 20% expected; wide bands keep the test stable if the table is retuned a little.
	check(heals > 50 and heals < 140, "heal drop rate looks sane (%d / 200)" % heals)
	check(equipment > 15 and equipment < 70, "equipment drop rate looks sane (%d / 200)" % equipment)


func test_equipment_roll_does_not_change_coin_and_heal_rolls() -> void:
	# The equipment roll is the last draw, so earlier drops match a stream
	# that stops before it.
	for run_seed in 50:
		var rng := RoomReward.loot_rng(run_seed, 2)
		var coins := rng.randi_range(RoomReward.COIN_RANGE.x, RoomReward.COIN_RANGE.y)
		var drops: Array = RoomReward.room_reward(run_seed, 2)
		check_eq(drops[0]["amount"], coins, "coins come from the first draw (seed %d)" % run_seed)


func test_equipment_definitions_register_once_and_equip_as_helmet_or_armor() -> void:
	var database := ItemDatabase.new()
	check_eq(EquipmentRewards.register_all(database), EquipmentRewards.ITEMS.size(), "all registered")
	check_eq(EquipmentRewards.register_all(database), 0, "second call adds nothing")
	for item in EquipmentRewards.ITEMS:
		var definition: ItemData = database.get_item_definition(item["id"])["definition"]
		check_eq(definition.item_type, "equipment", "%s is equipment" % item["id"])
		check(definition.allowed_slot_types[0] in ["helmet", "armor"], "%s goes on head or body" % item["id"])
		check_eq(definition.effects[0]["value"], item["max_hp"], "%s max HP" % item["id"])


func test_loot_stream_is_separate_from_room_type_stream() -> void:
	check(RoomReward.loot_rng(5, 0).seed != RoomTypes.room_rng(5).seed, "different salts")


func test_drop_cells_are_free_nearest_centre_and_stable() -> void:
	var rect := Rect2i(10, 10, 5, 5)
	var blocked := Vector2i(12, 12)  # centre
	var free := func(cell: Vector2i) -> bool: return cell != blocked
	var cells := RoomReward.drop_cells(rect, 3, free)
	check_eq(cells.size(), 3, "three cells")
	check(not cells.has(blocked), "blocked centre skipped")
	check_eq(cells, [Vector2i(12, 11), Vector2i(11, 12), Vector2i(13, 12)], "distance 1, then y, then x")
	check_eq(RoomReward.drop_cells(rect, 3, free), cells, "same input, same cells")
	check_eq(RoomReward.drop_cells(Rect2i(0, 0, 1, 1), 3, free).size(), 1, "never more cells than exist")


# --- Main wiring ----------------------------------------------------------------

func _first_fight_room() -> int:
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.COMBAT:
			var rect: Rect2i = main.room_controller.get_room_rect(i)
			var center: Vector2i = rect.position + rect.size / 2
			main.player.cell = center
			main.player.position = main.dungeon_grid.cell_center(center)
			main.player.moved.emit(center)
			if main.room_controller.get_living_enemy_count(i) > 0:
				return i
			if main.room_controller.get_state(i) == RoomController.State.IN_COMBAT:
				return i
	return -1


func _clear_room(room: int) -> void:
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	main.room_controller.on_player_moved(rect.position + rect.size / 2)
	var attempts: int = 0
	while main.room_controller.get_state(room) != RoomController.State.CLEARED and attempts < 20:
		attempts += 1
		var killed_any := false
		for enemy in main._enemies_by_room.get(room, []).duplicate():
			if is_instance_valid(enemy) and enemy.is_alive():
				enemy.take_damage(9999, main.player)
				killed_any = true
		if not killed_any:
			break


func test_clearing_a_combat_room_drops_its_seeded_reward() -> void:
	await _start_main(1234)
	var room := _first_fight_room()
	check(room != -1, "seed 1234 needs a combat room with enemies")
	if room == -1:
		return
	check(main.room_reward_manager.get_drops().is_empty(), "nothing on the floor before the fight")
	var placed: Array = []
	main.room_reward_manager.rewards_dropped.connect(func(_room: int, entries: Array) -> void:
		placed.append_array(entries), CONNECT_ONE_SHOT)
	_clear_room(room)
	check_eq(main.room_controller.get_state(room), RoomController.State.CLEARED, "room cleared")
	var drops: Dictionary = main.room_reward_manager.get_drops()
	var expected: Array = RoomReward.room_reward(1234, room)
	check_eq(placed.size(), expected.size(), "one floor drop per rolled room-clear reward")
	for i in placed.size():
		check_eq(drops.get(placed[i]["cell"]), expected[i], "room-clear reward is present on the floor")
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for cell in drops:
		check(rect.has_point(cell), "drop %s inside the room" % cell)
		check(cell != main.player.cell, "never under the player")
	check(main.sound_manager.history.has("door_close"), "door close sound when the fight starts")
	check(main.sound_manager.history.has("door_open"), "door open sound when the room is cleared")


func test_start_and_treasure_rooms_drop_nothing() -> void:
	await _start_main(1234)
	for i in main.room_types.size():
		if main.room_types[i] in [RoomTypes.Type.START, RoomTypes.Type.TREASURE, RoomTypes.Type.SHOP]:
			var rect: Rect2i = main.room_controller.get_room_rect(i)
			main.room_controller.on_player_moved(rect.position + rect.size / 2)
	check(main.room_reward_manager.get_drops().is_empty(), "peaceful rooms give no room-clear reward")


func test_walking_over_drops_collects_coins_and_heals() -> void:
	var config := Main.DEFAULT_RUN_CONFIG.duplicate()
	config.erase("shop_rooms")
	await _start_main(1234, config)
	var room := _first_fight_room()
	if room == -1:
		check(false, "fixture needs a combat room")
		return
	_clear_room(room)
	main.player.take_damage(50, null)
	var hp_before: int = main.player.get_current_hp()
	var drops: Dictionary = main.room_reward_manager.get_drops()
	var expected_coins := 0
	var expected_heal := 0
	var expected_potions := 0
	for cell in drops:
		if drops[cell]["kind"] == RoomReward.Kind.COIN:
			expected_coins += drops[cell]["amount"]
		elif drops[cell]["kind"] == RoomReward.Kind.EQUIPMENT:
			pass
		elif drops[cell]["kind"] == RoomReward.Kind.POTION:
			expected_potions += drops[cell]["amount"]
		else:
			expected_heal += drops[cell]["amount"]
		main.player.moved.emit(cell)
	check_eq(main.room_reward_manager.coins, expected_coins, "coins added")
	check_eq(main.player.get_current_hp(), hp_before + expected_heal, "HP healed")
	check_eq(main.inventory_manager.get_item_count(TreasureLoot.HEALING_POTION_ID), expected_potions,
		"potions go into the inventory")
	check(main.room_reward_manager.get_drops().is_empty(), "all drops picked up")
	check(main.sound_manager.history.has("coin"), "coin sound")


func test_heal_stays_on_floor_at_full_hp() -> void:
	await _start_main(1234)
	var manager = main.room_reward_manager
	manager._drops[Vector2i(1, 1)] = {"kind": RoomReward.Kind.HEART, "amount": 15}
	main.player.moved.emit(Vector2i(1, 1))
	check(manager.get_drops().has(Vector2i(1, 1)), "heart not wasted at full HP")


func test_new_run_resets_coins_and_drops() -> void:
	await _start_main(1234)
	var room := _first_fight_room()
	if room == -1:
		check(false, "fixture needs a combat room")
		return
	_clear_room(room)
	main.room_reward_manager.coins = 9
	await _restart(1234)
	check_eq(main.room_reward_manager.coins, 0, "coins reset")
	check(main.room_reward_manager.get_drops().is_empty(), "drops cleared")


func test_same_seed_gives_same_drop_cells_across_runs() -> void:
	await _start_main(4321)
	var room := _first_fight_room()
	if room == -1:
		check(false, "fixture needs a combat room")
		return
	_clear_room(room)
	var first: Dictionary = main.room_reward_manager.get_drops()
	await _restart(4321)
	var restarted_room := _first_fight_room()
	check(restarted_room != -1, "restarted fixture needs a combat room")
	if restarted_room == -1:
		return
	_clear_room(restarted_room)
	check_eq(main.room_reward_manager.get_drops(), first, "same seed, same room, same drops")


func test_equipment_pickup_goes_to_inventory_and_can_be_equipped() -> void:
	await _start_main(1234)
	var manager = main.room_reward_manager
	manager._drops[Vector2i(1, 1)] = {"kind": RoomReward.Kind.EQUIPMENT, "amount": 1, "item_id": "iron_helm"}
	main.player.moved.emit(Vector2i(1, 1))
	check(not manager.get_drops().has(Vector2i(1, 1)), "picked up")
	check_eq(main.inventory_manager.get_item_count("iron_helm"), 1, "in the Inventory")
	check_eq(main.get_items_collected(), 1, "successful equipment pickup is counted")
	main.player.end_combat()
	var result: Dictionary = main.equipment_manager.equip_item("iron_helm", "helmet")
	check(bool(result.get("ok", false)), "equips in the helmet slot: %s" % result.get("error", ""))
	check_eq(main.player.get_max_hp(), 120, "+20 Max HP")


func test_equipment_stays_on_floor_when_inventory_is_full() -> void:
	await _start_main(1234)
	var manager = main.room_reward_manager
	var guard := 0
	while main.inventory_manager.add_item("chain_mail", 1) and guard < 100:
		guard += 1
	manager._drops[Vector2i(1, 1)] = {"kind": RoomReward.Kind.EQUIPMENT, "amount": 1, "item_id": "leather_cap"}
	main.player.moved.emit(Vector2i(1, 1))
	check(manager.get_drops().has(Vector2i(1, 1)), "nowhere to put it, so it stays")
	check_eq(main.inventory_manager.get_item_count("leather_cap"), 0, "not added")
	check_eq(main.get_items_collected(), 0, "rejected equipment pickup is not counted")
