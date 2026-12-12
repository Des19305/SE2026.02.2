extends "res://tests/test_case.gd"
## Room-clear rewards (Issue #69): seeded rolls, drop placement, pickups, and
## the Main wiring that drops them when a combat room is cleared.

const RoomReward := preload("res://scripts/loot/room_reward.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomController := preload("res://scripts/rooms/room_controller.gd")
const MainScene := preload("res://main.tscn")

var main: Main
var records_dir: String


func after_each() -> void:
	if is_instance_valid(main):
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
		_remove_dir(records_dir)
	main = null


func _start_main(run_seed: int) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_room_reward/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	await _restart(run_seed)


## Main starts seed 42 in _ready; a run in progress must end before another starts.
func _restart(run_seed: int) -> void:
	main.run_manager.end_run(true, "test restart")
	var result: Dictionary = main.start_run(run_seed, Main.DEFAULT_RUN_CONFIG)
	check(bool(result.get("ok", false)), "run %d starts: %s" % [run_seed, result.get("error", "")])
	await (Engine.get_main_loop() as SceneTree).process_frame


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
	for run_seed in 200:
		var drops: Array = RoomReward.room_reward(run_seed, run_seed % 7)
		check(drops.size() == 1 or drops.size() == 2, "one or two drops")
		check_eq(drops[0]["kind"], RoomReward.Kind.COIN, "coins first")
		var amount: int = drops[0]["amount"]
		check(amount >= RoomReward.COIN_RANGE.x and amount <= RoomReward.COIN_RANGE.y, "coin amount %d" % amount)
		if drops.size() == 2:
			heals += 1
			check(drops[1]["kind"] in [RoomReward.Kind.HEART, RoomReward.Kind.POTION], "second drop heals")
	# 45% expected; a wide band keeps the test stable if the table is retuned a little.
	check(heals > 50 and heals < 140, "heal drop rate looks sane (%d / 200)" % heals)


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
		if main.room_types[i] == RoomTypes.Type.COMBAT and main.room_controller.get_living_enemy_count(i) > 0:
			return i
	return -1


func _clear_room(room: int) -> void:
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	main.room_controller.on_player_moved(rect.position + rect.size / 2)
	for enemy in main._enemies_by_room.get(room, []).duplicate():
		if is_instance_valid(enemy) and enemy.is_alive():
			enemy.take_damage(9999, main.player)


func test_clearing_a_combat_room_drops_its_seeded_reward() -> void:
	await _start_main(1234)
	var room := _first_fight_room()
	check(room != -1, "seed 1234 needs a combat room with enemies")
	if room == -1:
		return
	check(main.room_reward_manager.get_drops().is_empty(), "nothing on the floor before the fight")
	_clear_room(room)
	check_eq(main.room_controller.get_state(room), RoomController.State.CLEARED, "room cleared")
	var drops: Dictionary = main.room_reward_manager.get_drops()
	var expected: Array = RoomReward.room_reward(1234, room)
	check_eq(drops.size(), expected.size(), "one floor drop per rolled reward")
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for cell in drops:
		check(rect.has_point(cell), "drop %s inside the room" % cell)
		check(cell != main.player.cell, "never under the player")
	check(main.sound_manager.history.has("door_close"), "door close sound when the fight starts")
	check(main.sound_manager.history.has("door_open"), "door open sound when the room is cleared")


func test_start_and_treasure_rooms_drop_nothing() -> void:
	await _start_main(1234)
	for i in main.room_types.size():
		if main.room_types[i] in [RoomTypes.Type.START, RoomTypes.Type.TREASURE]:
			var rect: Rect2i = main.room_controller.get_room_rect(i)
			main.room_controller.on_player_moved(rect.position + rect.size / 2)
	check(main.room_reward_manager.get_drops().is_empty(), "peaceful rooms give no room-clear reward")


func test_walking_over_drops_collects_coins_and_heals() -> void:
	await _start_main(1234)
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
	for cell in drops:
		if drops[cell]["kind"] == RoomReward.Kind.COIN:
			expected_coins += drops[cell]["amount"]
		else:
			expected_heal += drops[cell]["amount"]
		main.player.moved.emit(cell)
	check_eq(main.room_reward_manager.coins, expected_coins, "coins added")
	check_eq(main.player.get_current_hp(), hp_before + expected_heal, "HP healed")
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
	_clear_room(room)
	check_eq(main.room_reward_manager.get_drops(), first, "same seed, same room, same drops")
