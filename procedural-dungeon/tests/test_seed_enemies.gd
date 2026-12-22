extends "res://tests/test_case.gd"
## Two players on the same seed must meet the same enemies and find the same loot.
## The first wave of a room is identical from every door. Later spawns may only
## move away from the player; their number and types never change. Loot belongs
## to the enemy or crate that drops it, whatever order they are destroyed in.

const MainScene := preload("res://main.tscn")
const SEEDS := [1, 2, 3, 4]
## Off the map: no spawn cell is ever blocked by the player.
const NOWHERE := Vector2i(-999, -999)

var main: Main
var records_dir: String


func after_each() -> void:
	if is_instance_valid(main):
		main.free()
	main = null
	_remove_dir(records_dir)


func test_player_position_does_not_change_wave_enemies() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		for room in _combat_rooms():
			for wave in [1, 2]:
				var expected := _wave(room, wave, NOWHERE)
				for cell in _floor_cells(room):
					var actual := _wave(room, wave, cell)
					if actual["types"] != expected["types"]:
						failures.append("seed %d room %d wave %d, player at %s: %s instead of %s" % [
							seed_value, room, wave, cell, actual["types"], expected["types"]])
						break


func test_player_away_from_spawn_cells_does_not_move_wave_enemies() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		for room in _combat_rooms():
			var expected := _wave(room, 1, NOWHERE)
			for cell in _floor_cells(room):
				if _blocks_any(cell, expected["cells"]):
					continue
				var actual := _wave(room, 1, cell)
				if actual["cells"] != expected["cells"]:
					failures.append("seed %d room %d, player at %s: spawns %s instead of %s" % [
						seed_value, room, cell, actual["cells"], expected["cells"]])
					break


func test_broken_crates_do_not_change_wave_enemies() -> void:
	for seed_value in range(1, 13):
		await _start(seed_value)
		var expected := {}
		for room in _combat_rooms():
			expected[room] = _wave(room, 2, NOWHERE)["types"]
		for entry in main.room_obstacles:
			main.damage_obstacle(entry["cell"], 99)
		for room in _combat_rooms():
			check_eq(_wave(room, 2, NOWHERE)["types"], expected[room],
				"seed %d room %d wave 2 after breaking crates" % [seed_value, room])


func test_player_position_does_not_change_boss_minion_types() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		var room: int = main.room_controller.room_at(main.boss.get_cell())
		var expected := _minion_types(room, NOWHERE)
		check_eq(expected.size(), 2, "seed %d boss summons two minions" % seed_value)
		for cell in _floor_cells(room):
			if cell == main.boss.get_cell():
				continue
			var actual := _minion_types(room, cell)
			if actual != expected:
				failures.append("seed %d, player at %s: minions %s instead of %s" % [
					seed_value, cell, actual, expected])
				break


func test_boss_requests_same_cells_when_player_is_elsewhere() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		var room: int = main.room_controller.room_at(main.boss.get_cell())
		main.player.cell = NOWHERE
		var expected: Array = main.boss._select_minion_spawn_cells(2, seed_value)
		for cell in _floor_cells(room):
			if expected.has(cell):
				continue
			main.player.cell = cell
			var actual: Array = main.boss._select_minion_spawn_cells(2, seed_value)
			if actual != expected:
				failures.append("seed %d, player at %s: boss asks for %s instead of %s" % [
					seed_value, cell, actual, expected])
				break


func test_first_wave_is_identical_from_every_door() -> void:
	for seed_value in range(1, 21):
		await _start(seed_value)
		for room in _combat_rooms():
			var expected := _wave(room, 1, NOWHERE)
			for entry in _entry_cells(room):
				var actual := _wave(room, 1, entry)
				if actual != expected:
					failures.append("seed %d room %d entered at %s: %s instead of %s" % [
						seed_value, room, entry, actual, expected])
					break


func test_enemy_loot_does_not_depend_on_kill_order() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		var expected := _first_wave_loot(false)
		await _start(seed_value)
		check_eq(_first_wave_loot(true), expected, "seed %d enemy loot, reversed kills" % seed_value)
		check(expected.values().any(func(drops: Array) -> bool: return not drops.is_empty()),
			"seed %d drops something" % seed_value)


func test_crate_loot_does_not_depend_on_break_order() -> void:
	for seed_value in SEEDS:
		await _start(seed_value)
		var expected := _crate_loot(false)
		await _start(seed_value)
		check_eq(_crate_loot(true), expected, "seed %d crate loot, reversed order" % seed_value)


func _start(run_seed: int) -> void:
	after_each()
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_seed_enemies/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame
	var result: Dictionary = main.start_run(run_seed, Main.DEFAULT_RUN_CONFIG)
	check(bool(result.get("ok", false)), "seed %d starts: %s" % [run_seed, result.get("error", "")])


func _combat_rooms() -> Array:
	return range(main.room_controller.rooms.size()).filter(main._is_wave_combat_room)


func _floor_cells(room: int) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			if main.dungeon_grid.is_walkable(Vector2i(x, y)):
				cells.append(Vector2i(x, y))
	return cells


func _blocks_any(player_cell: Vector2i, spawn_cells: Array) -> bool:
	for cell in spawn_cells:
		var delta: Vector2i = (cell - player_cell).abs()
		if maxi(delta.x, delta.y) <= 2:
			return true
	return false


## Spawns a wave with the player on [param player_cell], then removes it.
func _wave(room: int, wave: int, player_cell: Vector2i) -> Dictionary:
	main.player.cell = player_cell
	var result: Dictionary = main._spawn_room_wave(room, wave)
	check(bool(result["ok"]), "room %d wave %d spawns: %s" % [room, wave, result["error"]])
	var types := []
	var cells := []
	for enemy in result["enemies"]:
		types.append(enemy._archetype)
		cells.append(enemy.get_cell())
	main._abort_partial_wave_spawn(result["enemies"], room)
	return {"types": types, "cells": cells}


## Every room cell a player can step on first when coming through a door.
func _entry_cells(room: int) -> Array[Vector2i]:
	return _floor_cells(room).filter(func(cell: Vector2i) -> bool:
		return main.room_controller.room_doors[room].any(func(door: Vector2i) -> bool:
			var delta := (cell - door).abs()
			return maxi(delta.x, delta.y) == 1))


## Kills the first wave of every combat room: [room, spawn cell] -> its drops.
func _first_wave_loot(reversed: bool) -> Dictionary:
	var loot := {}
	var rooms := _combat_rooms()
	if reversed:
		rooms.reverse()
	for room in rooms:
		var center: Vector2i = main.room_controller.get_room_rect(room).get_center()
		main.player.cell = center
		main.player.moved.emit(center)
		var enemies: Array = main._enemies_by_room[room].duplicate()
		if reversed:
			enemies.reverse()
		for enemy in enemies:
			var cell: Vector2i = enemy.get_cell()
			loot[[room, cell]] = _new_drops(func() -> void: enemy.take_damage(99999, main.player))
	return loot


func _crate_loot(reversed: bool) -> Dictionary:
	var loot := {}
	var entries: Array = main.room_obstacles.duplicate()
	if reversed:
		entries.reverse()
	for entry in entries:
		var cell: Vector2i = entry["cell"]
		loot[cell] = _new_drops(func() -> void: main.damage_obstacle(cell, 99))
	return loot


func _new_drops(action: Callable) -> Array:
	var before: Dictionary = main.room_reward_manager.get_drops()
	action.call()
	var after: Dictionary = main.room_reward_manager.get_drops()
	return after.keys().filter(func(cell: Vector2i) -> bool: return not before.has(cell)) \
		.map(func(cell: Vector2i) -> Dictionary: return after[cell])


func _minion_types(room: int, player_cell: Vector2i) -> Array:
	main.player.cell = player_cell
	main.boss._request_phase2_minions()
	var minions: Array = main.get_boss_minions()
	var types := minions.map(func(minion: Enemy) -> int: return minion._archetype)
	main._abort_partial_wave_spawn(minions, room)
	main._boss_minions.clear()
	return types


func _remove_dir(path: String) -> void:
	if path.is_empty() or not DirAccess.dir_exists_absolute(path):
		return
	for file_name in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path.path_join(file_name))
	DirAccess.remove_absolute(path)
