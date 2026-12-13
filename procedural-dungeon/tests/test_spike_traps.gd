extends "res://tests/test_case.gd"
## Spike traps: deterministic layout, rhythm driven by the fixed tick, never
## block a door, hurt the player only while raised, replay-safe.

const RoomGridGenerator := preload("res://scripts/generation/room_grid_generator.gd")
const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const SpikeTrapsScript := preload("res://scripts/rooms/spike_traps.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const MainScene := preload("res://main.tscn")

const BSP_CONFIG := {
	"width": 40,
	"height": 40,
	"min_rooms": 4,
	"max_rooms": 6,
	"min_room_size": 4,
	"max_room_size": 9,
}


func _build(seed_value: int, config: Dictionary = RoomGridGenerator.DEFAULT_CONFIG) -> Dictionary:
	var dungeon: Dictionary
	if config.get("layout", "") == RoomGridGenerator.LAYOUT:
		dungeon = RoomGridGenerator.generate_dungeon(seed_value, config)
	else:
		dungeon = DungeonGenerator.generate_dungeon(seed_value, config)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(seed_value))
	var obstacles := RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(seed_value))
	return {"dungeon": dungeon, "types": types, "obstacles": obstacles,
		"traps": SpikeTrapsScript.build(dungeon, types, obstacles, SpikeTrapsScript.trap_rng(seed_value))}


## Cells of [param rect] reachable from [param from] (4-way), never entering
## a cell in [param blocked] or a non-floor tile.
func _reachable_in_room(dungeon: Dictionary, rect: Rect2i, blocked: Dictionary, from: Vector2i) -> Dictionary:
	var tiles: Array = dungeon["tiles"]
	var seen := {from: true}
	var queue: Array[Vector2i] = [from]
	var head := 0
	while head < queue.size():
		var c: Vector2i = queue[head]
		head += 1
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			var n: Vector2i = c + d
			if not rect.has_point(n) or seen.has(n) or blocked.has(n) or tiles[n.y][n.x] != 1:
				continue
			seen[n] = true
			queue.append(n)
	return seen


func _door_cells_of(dungeon: Dictionary, rect: Rect2i) -> Array:
	# A door sits on the room edge or just outside it; take the room cell next to it.
	var result: Array = []
	for door in dungeon.get("doors", []):
		var cell: Vector2i = door["cell"]
		if rect.has_point(cell):
			result.append(cell)
			continue
		for d in [Vector2i.LEFT, Vector2i.RIGHT, Vector2i.UP, Vector2i.DOWN]:
			if rect.has_point(cell + d):
				result.append(cell + d)
				break
	return result


func test_same_seed_gives_same_traps() -> void:
	check_eq(_build(77)["traps"], _build(77)["traps"], "traps for the same seed")
	check(_build(77)["traps"] != _build(78)["traps"], "different seeds should differ")


func test_traps_do_not_change_other_layouts() -> void:
	var dungeon := RoomGridGenerator.generate_dungeon(9, RoomGridGenerator.DEFAULT_CONFIG)
	var types := RoomTypes.assign_room_types(dungeon, RoomTypes.room_rng(9))
	var obstacles := RoomObstacles.build(dungeon, types, RoomObstacles.obstacle_rng(9))
	var before := dungeon.duplicate(true)
	var obstacles_before := obstacles.duplicate(true)
	SpikeTrapsScript.build(dungeon, types, obstacles, SpikeTrapsScript.trap_rng(9))
	check(dungeon == before, "traps must not modify the dungeon")
	check(obstacles == obstacles_before, "traps must not modify obstacles")


## Property over many seeds and both layouts: traps only in combat rooms, off
## obstacles, doors and the centre cross, and inside every room each door
## reaches every other door and the centre without stepping on a spike.
func test_property_traps_never_block_doors() -> void:
	var bad := 0
	var runs: Array = []
	for seed_value in 300:
		runs.append([seed_value, RoomGridGenerator.DEFAULT_CONFIG])
	for seed_value in 60:
		runs.append([seed_value, BSP_CONFIG])
	var total_traps := 0
	for run in runs:
		var data := _build(run[0], run[1])
		var dungeon: Dictionary = data["dungeon"]
		if not dungeon.get("ok", false):
			continue
		var solid := {}
		for entry in data["obstacles"]:
			solid[entry["cell"]] = true
		var trap_cells := {}
		for entry in data["traps"]:
			var cell: Vector2i = entry["cell"]
			var room: Dictionary = dungeon["rooms"][entry["room"]]
			var rect := Rect2i(room["position"], room["size"])
			var center := rect.position + rect.size / 2
			var ok: bool = dungeon["tiles"][cell.y][cell.x] == 1 and not solid.has(cell) \
				and not trap_cells.has(cell) and data["types"][entry["room"]] == RoomTypes.Type.COMBAT \
				and cell.x > rect.position.x and cell.y > rect.position.y \
				and cell.x < rect.end.x - 1 and cell.y < rect.end.y - 1 \
				and cell != center and cell != dungeon["start_cell"] \
				and entry["offset"] >= 0 and entry["offset"] < SpikeTrapsScript.PERIOD_TICKS
			for door in dungeon.get("doors", []):
				if absi(door["cell"].x - cell.x) + absi(door["cell"].y - cell.y) <= 2:
					ok = false
			for dy in range(-1, 2):
				for dx in range(-1, 2):
					if solid.has(cell + Vector2i(dx, dy)):
						ok = false
			if not ok:
				bad += 1
				if bad <= 3:
					check(false, "seed %d: bad trap at %s" % [run[0], cell])
			trap_cells[cell] = true
		total_traps += data["traps"].size()
		var blocked := solid.duplicate()
		blocked.merge(trap_cells)
		for i in dungeon["rooms"].size():
			var rect := Rect2i(dungeon["rooms"][i]["position"], dungeon["rooms"][i]["size"])
			var doors := _door_cells_of(dungeon, rect)
			if doors.is_empty():
				continue
			var reached := _reachable_in_room(dungeon, rect, blocked, doors[0])
			var targets: Array = doors.duplicate()
			var center := rect.position + rect.size / 2
			if not solid.has(center):
				targets.append(center)
			for target in targets:
				if not reached.has(target):
					bad += 1
					if bad <= 3:
						check(false, "seed %d room %d: %s unreachable without crossing spikes" % [
							run[0], i, target])
	check_eq(bad, 0, "trap placement problems")
	check(total_traps > 300, "combat rooms get traps (%d placed)" % total_traps)


func test_rhythm_cycle_is_a_function_of_the_tick() -> void:
	var S := SpikeTrapsScript.State
	check_eq(SpikeTrapsScript.state_at(0, 0), S.DOWN, "cycle starts down")
	check_eq(SpikeTrapsScript.state_at(SpikeTrapsScript.WARNING_START, 0), S.WARNING, "warning before rising")
	check_eq(SpikeTrapsScript.state_at(SpikeTrapsScript.UP_START, 0), S.UP, "then up")
	check_eq(SpikeTrapsScript.state_at(SpikeTrapsScript.PERIOD_TICKS - 1, 0), S.UP, "up until the end")
	check_eq(SpikeTrapsScript.state_at(SpikeTrapsScript.PERIOD_TICKS, 0), S.DOWN, "and down again")
	check_eq(SpikeTrapsScript.state_at(0, SpikeTrapsScript.UP_START), S.UP, "offset shifts the beat")
	for tick in range(0, 600, 7):
		check_eq(SpikeTrapsScript.state_at(tick, 33),
			SpikeTrapsScript.state_at(tick + SpikeTrapsScript.PERIOD_TICKS, 33), "periodic at %d" % tick)
	var up := 0
	for tick in SpikeTrapsScript.PERIOD_TICKS:
		if SpikeTrapsScript.state_at(tick, 0) == S.UP:
			up += 1
	check(up > 0 and up < SpikeTrapsScript.PERIOD_TICKS / 2, "spikes are down most of the time")


func test_raised_spike_hurts_player_once_per_rise() -> void:
	var tiles := []
	for y in 5:
		var row := []
		for x in 5:
			row.append(0 if x == 0 or y == 0 or x == 4 or y == 4 else 1)
		tiles.append(row)
	var grid: DungeonGrid = GridScript.from_dungeon({"ok": true, "width": 5, "height": 5,
		"tiles": tiles, "start_cell": Vector2i(2, 2)})["grid"]
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var traps: SpikeTraps = SpikeTrapsScript.new()
	traps.setup([{"cell": Vector2i(2, 2), "room": 0, "offset": 0}])
	var hp := player.get_current_hp()
	var hits := 0
	for tick in SpikeTrapsScript.PERIOD_TICKS:
		player.step_tick(1.0 / 60.0)
		if traps.step_tick(tick, player):
			hits += 1
			check(tick >= SpikeTrapsScript.UP_START, "no damage before the spikes are up (tick %d)" % tick)
	check_eq(hits, 1, "one hit per rise")
	check_eq(player.get_current_hp(), hp - SpikeTrapsScript.SPIKE_DAMAGE, "spike damage applied")
	var next_hit := false
	for tick in range(SpikeTrapsScript.PERIOD_TICKS, SpikeTrapsScript.PERIOD_TICKS * 2):
		player.step_tick(1.0 / 60.0)
		next_hit = traps.step_tick(tick, player) or next_hit
	check(next_hit, "the next rise hurts again")
	player.cell = Vector2i(1, 1)
	check(not traps.step_tick(SpikeTrapsScript.UP_START + 300, player), "no damage off the trap")
	traps.free()
	player.free()


func test_main_run_places_traps_and_hurts_on_beat() -> void:
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = "user://test_spike_traps_runs"
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	await tree.process_frame
	await tree.process_frame
	var traps: Array = main.spike_traps.traps
	check(not traps.is_empty(), "seed 42 has spike traps")
	for entry in traps:
		check(main.dungeon_grid.is_walkable(entry["cell"]), "trap cell %s stays walkable" % entry["cell"])
		for item in main.room_decor:
			check(item["cell"] != entry["cell"], "no decor on a trap")
	if traps.is_empty():
		main.queue_free()
		return
	# Stand the player on a trap and run a full beat: exactly one hit, at the
	# tick the trap's state says.
	var trap: Dictionary = traps[0]
	main.player.cell = trap["cell"]
	var hp := main.player.get_current_hp()
	var hit_tick := -1
	for _i in SpikeTrapsScript.PERIOD_TICKS:
		var tick := main.current_tick
		main.advance_fixed_tick()
		if hit_tick == -1 and main.player.get_current_hp() < hp:
			hit_tick = tick
	check(hit_tick != -1, "standing on a trap for a full beat hurts")
	if hit_tick != -1:
		check_eq(SpikeTrapsScript.state_at(hit_tick, trap["offset"]), SpikeTrapsScript.State.UP,
			"hit lands while the trap is up")
	main.queue_free()
	await tree.process_frame
