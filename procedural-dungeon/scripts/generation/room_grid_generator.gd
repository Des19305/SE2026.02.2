extends RefCounted
## Seeded room-grid floor generator ("room by room" layout).
##
## The floor is a grid of equally sized rooms. Neighbouring rooms share one wall
## and connect through a single door tile in the middle of that wall; there are
## no corridors. The result uses the same keys as the BSP generator
## (docs/architecture.md §7.2) so DungeonGrid, Player and enemy spawning work
## unchanged, plus room-grid extras (layout, doors, room_neighbors, ...).
## Pure data: no scenes or nodes.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")

const WALL := 0
const FLOOR := 1
const LAYOUT := "room_grid"
## Bump when a change can alter the layout produced for an existing seed + config.
const GENERATOR_VERSION := 1
const DEFAULT_MAX_ATTEMPTS := 10
## Same retry strategy as the BSP generator: attempt k uses seed + k * stride.
const ATTEMPT_SEED_STRIDE := 1_000_003
## Chance that the expansion skips a free neighbour slot; keeps layouts branchy.
const SKIP_CHANCE := 0.5
## How many times the expansion may restart from the existing rooms when it stalls.
const MAX_EXPANSION_PASSES := 64

const ERR_INVALID_CONFIG := "INVALID_CONFIG"
const ERR_GENERATION_FAILED := "GENERATION_FAILED"

const CONFIG_KEYS := ["grid_cols", "grid_rows", "room_width", "room_height", "min_rooms", "max_rooms"]
## Optional: "min_boss_distance" (room steps from start to boss, default 0) and
## "max_attempts". Leaving a key out keeps the layout of older configs.
const MIN_GRID := 3
const MIN_ROOM_SIDE := 3
## Start + boss + one more dead end need at least three rooms.
const MIN_ROOMS := 3

## Default floor: 7-9 rooms (start, treasure, boss + 4-6 combat), so one run
## lasts a few minutes instead of ~30 seconds. min_boss_distance 3 keeps at
## least two rooms between start and boss. A 5x5 grid still leaves room for
## branchy layouts; old run records keep their own config, so replay is unchanged.
const DEFAULT_CONFIG := {
	"layout": LAYOUT,
	"grid_cols": 5,
	"grid_rows": 5,
	"room_width": 13,
	"room_height": 9,
	"min_rooms": 7,
	"max_rooms": 9,
	"min_boss_distance": 3,
}

## Fixed neighbour order; changing it changes layouts (bump GENERATOR_VERSION).
const DIRECTIONS := [Vector2i(0, -1), Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0)]


## Generates a floor for [param dungeon_seed] and [param config].
## On failure returns ok = false with a stable error code and error_message.
static func generate_dungeon(dungeon_seed: int, config: Dictionary) -> Dictionary:
	var config_error := check_config(config)
	if config_error != "":
		return _failure(dungeon_seed, ERR_INVALID_CONFIG, config_error)

	var max_attempts: int = config.get("max_attempts", DEFAULT_MAX_ATTEMPTS)
	var attempt_errors: Array[String] = []
	for attempt in max_attempts:
		var rng := RandomNumberGenerator.new()
		rng.seed = dungeon_seed + attempt * ATTEMPT_SEED_STRIDE
		var dungeon := _generate_once(rng, dungeon_seed, config)
		if not dungeon["ok"]:
			attempt_errors.append("attempt %d: %s" % [attempt, dungeon["error_message"]])
			continue
		var check := validate_dungeon(dungeon, config)
		if check["valid"]:
			dungeon["attempts"] = attempt + 1
			return dungeon
		attempt_errors.append("attempt %d: %s" % [attempt, "; ".join(check["errors"])])
	return _failure(dungeon_seed, ERR_GENERATION_FAILED,
		"No valid floor after %d attempts (%s)" % [max_attempts, " | ".join(attempt_errors)])


## Empty string when [param config] is usable, otherwise the first problem found.
static func check_config(config: Dictionary) -> String:
	if config.get("layout", LAYOUT) != LAYOUT:
		return "layout must be \"%s\"" % LAYOUT
	for key in CONFIG_KEYS:
		if not config.has(key):
			return "missing config key: %s" % key
		if typeof(config[key]) != TYPE_INT:
			return "config key %s must be an integer" % key
	if config["grid_cols"] < MIN_GRID or config["grid_rows"] < MIN_GRID:
		return "grid must be at least %dx%d rooms" % [MIN_GRID, MIN_GRID]
	if config["room_width"] < MIN_ROOM_SIDE or config["room_height"] < MIN_ROOM_SIDE:
		return "rooms must be at least %dx%d tiles" % [MIN_ROOM_SIDE, MIN_ROOM_SIDE]
	if config["min_rooms"] < MIN_ROOMS:
		return "min_rooms must be at least %d" % MIN_ROOMS
	if config["min_rooms"] > config["max_rooms"]:
		return "min_rooms must not exceed max_rooms"
	if config["max_rooms"] > config["grid_cols"] * config["grid_rows"]:
		return "max_rooms must not exceed the number of grid slots"
	if config.has("min_boss_distance") and (typeof(config["min_boss_distance"]) != TYPE_INT
			or config["min_boss_distance"] < 0 or config["min_boss_distance"] >= config["min_rooms"]):
		return "min_boss_distance must be an integer from 0 to min_rooms - 1"
	if config.has("max_attempts") and (typeof(config["max_attempts"]) != TYPE_INT or config["max_attempts"] <= 0):
		return "max_attempts must be a positive integer"
	return ""


## Runs the shared BSP validity rules (tiles, rooms in bounds / walkable /
## non-overlapping, full connectivity) plus the room-grid rules: room count,
## doors only between adjacent rooms, boss room is a dead end.
static func validate_dungeon(dungeon: Dictionary, config: Dictionary = {}) -> Dictionary:
	var base: Dictionary = DungeonGenerator.validate_dungeon(dungeon, {})
	var errors: Array = base["errors"].duplicate()
	if not errors.is_empty():
		return {"valid": false, "errors": errors}
	if not config.is_empty():
		var config_error := check_config(config)
		if config_error != "":
			return {"valid": false, "errors": ["invalid config: %s" % config_error]}

	for key in ["doors", "room_neighbors"]:
		if not (dungeon.get(key) is Array):
			return {"valid": false, "errors": ["missing key: %s" % key]}
	var rooms: Array = dungeon["rooms"]
	if not config.is_empty() and (rooms.size() < config["min_rooms"] or rooms.size() > config["max_rooms"]):
		errors.append("room count %d is outside %d-%d" % [rooms.size(), config["min_rooms"], config["max_rooms"]])

	var slot_to_room := {}
	for i in rooms.size():
		var slot: Variant = rooms[i].get("slot")
		if typeof(slot) != TYPE_VECTOR2I:
			errors.append("room %d has no slot" % i)
			continue
		if slot_to_room.has(slot):
			errors.append("room %d shares slot %s" % [i, slot])
		slot_to_room[slot] = i

	var tiles: Array = dungeon["tiles"]
	for door in dungeon["doors"]:
		var pair: Array = door.get("rooms", [])
		var cell: Variant = door.get("cell")
		if pair.size() != 2 or typeof(cell) != TYPE_VECTOR2I:
			errors.append("malformed door %s" % str(door))
			continue
		var a: int = pair[0]
		var b: int = pair[1]
		if a < 0 or b < 0 or a >= rooms.size() or b >= rooms.size():
			errors.append("door %s names an unknown room" % cell)
			continue
		var slot_a: Vector2i = rooms[a]["slot"]
		var slot_b: Vector2i = rooms[b]["slot"]
		if absi(slot_a.x - slot_b.x) + absi(slot_a.y - slot_b.y) != 1:
			errors.append("door %s joins rooms %d and %d that are not adjacent" % [cell, a, b])
		if tiles[cell.y][cell.x] != FLOOR:
			errors.append("door %s is not walkable" % cell)

	var boss_room := room_index_at(rooms, dungeon["boss_cell"])
	var start_room := room_index_at(rooms, dungeon["start_cell"])
	if start_room == -1:
		errors.append("start_cell is not inside a room")
	if boss_room == -1:
		errors.append("boss_cell is not inside a room")
	elif boss_room == start_room:
		errors.append("start and boss share a room")
	elif dungeon["room_neighbors"][boss_room].size() != 1:
		errors.append("boss room %d is not a dead end" % boss_room)
	elif not config.is_empty() and dungeon.get("room_distance") is Array:
		var min_distance: int = config.get("min_boss_distance", 0)
		var boss_distance: int = dungeon["room_distance"][boss_room]
		if boss_distance < min_distance:
			errors.append("boss room is %d rooms from start, need at least %d" % [boss_distance, min_distance])
	return {"valid": errors.is_empty(), "errors": errors}


## Index of the room whose interior contains [param cell], or -1.
static func room_index_at(rooms: Array, cell: Vector2i) -> int:
	for i in rooms.size():
		if Rect2i(rooms[i]["position"], rooms[i]["size"]).has_point(cell):
			return i
	return -1


static func _generate_once(rng: RandomNumberGenerator, dungeon_seed: int, config: Dictionary) -> Dictionary:
	var cols: int = config["grid_cols"]
	var rows: int = config["grid_rows"]
	var room_w: int = config["room_width"]
	var room_h: int = config["room_height"]
	var target: int = rng.randi_range(config["min_rooms"], config["max_rooms"])

	var start_slot := Vector2i(cols / 2, rows / 2)
	var slots: Array[Vector2i] = [start_slot]
	var used := {start_slot: 0}
	var queue: Array[Vector2i] = [start_slot]
	var head := 0
	var passes := 0
	while slots.size() < target:
		if head >= queue.size():
			# Stalled: retry expansion from every existing room, in index order.
			passes += 1
			if passes > MAX_EXPANSION_PASSES:
				return {"ok": false, "error_message": "expansion stalled at %d of %d rooms" % [slots.size(), target]}
			queue = slots.duplicate()
			head = 0
		var slot := queue[head]
		head += 1
		for step in DIRECTIONS:
			if slots.size() >= target:
				break
			var next: Vector2i = slot + step
			if next.x < 0 or next.y < 0 or next.x >= cols or next.y >= rows or used.has(next):
				continue
			if rng.randf() < SKIP_CHANCE:
				continue
			if _count_used_neighbors(used, next) > 1:
				continue
			used[next] = slots.size()
			slots.append(next)
			queue.append(next)

	var neighbors: Array = []
	for i in slots.size():
		var list: Array[int] = []
		for step in DIRECTIONS:
			var other: Vector2i = slots[i] + step
			if used.has(other):
				list.append(used[other])
		neighbors.append(list)

	var distance := _bfs_distance(neighbors)
	var dead_ends: Array[int] = []
	for i in range(1, slots.size()):
		if neighbors[i].size() == 1:
			dead_ends.append(i)
	if dead_ends.size() < 2:
		return {"ok": false, "error_message": "only %d dead-end rooms, need 2" % dead_ends.size()}
	var boss_room := dead_ends[0]
	for i in dead_ends:
		if distance[i] > distance[boss_room]:
			boss_room = i
	var min_boss_distance: int = config.get("min_boss_distance", 0)
	if distance[boss_room] < min_boss_distance:
		return {"ok": false, "error_message": "boss room only %d rooms from start, need %d" % [distance[boss_room], min_boss_distance]}

	var width := cols * (room_w + 1) + 1
	var height := rows * (room_h + 1) + 1
	var tiles := []
	for y in height:
		var row := []
		row.resize(width)
		row.fill(WALL)
		tiles.append(row)

	var rooms := []
	for slot in slots:
		var position := Vector2i(1 + slot.x * (room_w + 1), 1 + slot.y * (room_h + 1))
		var size := Vector2i(room_w, room_h)
		rooms.append({"position": position, "size": size, "slot": slot})
		for y in range(position.y, position.y + size.y):
			for x in range(position.x, position.x + size.x):
				tiles[y][x] = FLOOR

	var doors := []
	for i in slots.size():
		for j in neighbors[i]:
			if j <= i:
				continue
			var cell := _door_cell(rooms[i], slots[j] - slots[i])
			tiles[cell.y][cell.x] = FLOOR
			doors.append({"cell": cell, "rooms": [i, j]})

	return {
		"ok": true,
		"error": "",
		"seed": dungeon_seed,
		"layout": LAYOUT,
		"width": width,
		"height": height,
		"tiles": tiles,
		"rooms": rooms,
		"doors": doors,
		"room_neighbors": neighbors,
		"room_distance": distance,
		"start_room": 0,
		"boss_room": boss_room,
		"start_cell": _center(rooms[0]),
		"boss_cell": _center(rooms[boss_room]),
		"generator_version": GENERATOR_VERSION,
	}


static func _count_used_neighbors(used: Dictionary, slot: Vector2i) -> int:
	var count := 0
	for step in DIRECTIONS:
		if used.has(slot + step):
			count += 1
	return count


## Room-graph BFS distance from room 0 (the start room).
static func _bfs_distance(neighbors: Array) -> Array[int]:
	var distance: Array[int] = []
	distance.resize(neighbors.size())
	distance.fill(-1)
	distance[0] = 0
	var queue: Array[int] = [0]
	var head := 0
	while head < queue.size():
		var room := queue[head]
		head += 1
		for other in neighbors[room]:
			if distance[other] == -1:
				distance[other] = distance[room] + 1
				queue.append(other)
	return distance


## Door tile in the middle of the wall between [param room] and its neighbour
## in direction [param step].
static func _door_cell(room: Dictionary, step: Vector2i) -> Vector2i:
	var position: Vector2i = room["position"]
	var size: Vector2i = room["size"]
	if step.x == 1:
		return Vector2i(position.x + size.x, position.y + size.y / 2)
	if step.x == -1:
		return Vector2i(position.x - 1, position.y + size.y / 2)
	if step.y == 1:
		return Vector2i(position.x + size.x / 2, position.y + size.y)
	return Vector2i(position.x + size.x / 2, position.y - 1)


static func _center(room: Dictionary) -> Vector2i:
	return room["position"] + room["size"] / 2


static func _failure(dungeon_seed: int, code: String, message: String) -> Dictionary:
	return {
		"ok": false,
		"error": code,
		"error_message": message,
		"seed": dungeon_seed,
		"layout": LAYOUT,
		"width": 0,
		"height": 0,
		"tiles": [],
		"rooms": [],
		"doors": [],
		"start_cell": Vector2i.ZERO,
		"boss_cell": Vector2i.ZERO,
		"generator_version": GENERATOR_VERSION,
	}
