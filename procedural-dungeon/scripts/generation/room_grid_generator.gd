extends RefCounted
## Seeded room-grid floor generator ("room by room" layout).
##
## The floor is a grid of rooms with aligned column widths and row heights.
## Without "corridor_length" (old
## configs) neighbouring rooms share one wall and connect through a single door
## tile in the middle of that wall. With "corridor_length" > 0 every room has its
## own walls, rooms sit apart and each pair of neighbours is joined by a narrow
## walled corridor ("corridor_width" tiles wide) with a door at each end.
## The result uses the same keys as the BSP generator
## (docs/architecture.md §7.2) so DungeonGrid, Player and enemy spawning work
## unchanged, plus room-grid extras (layout, doors, room_neighbors, ...).
## Pure data: no scenes or nodes.

const DungeonGenerator := preload("res://scripts/generation/dungeon_generator.gd")

const WALL := 0
const FLOOR := 1
const LAYOUT := "room_grid"
## Bump when a change can alter the layout produced for an existing seed + config.
const GENERATOR_VERSION := 2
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
## Optional: "min_boss_distance" (room steps from start to boss, default 0),
## "corridor_length" (floor tiles between the two door walls, default 0 = shared
## wall), "corridor_width" (odd, default 3) and "max_attempts". Leaving a key out
## keeps the layout of older configs. Corridors draw no random numbers, so the
## room graph of a seed is the same with or without them.
const MIN_GRID := 3
const MIN_ROOM_SIDE := 3
## Start + boss + one more dead end need at least three rooms.
const MIN_ROOMS := 3
const DEFAULT_CORRIDOR_WIDTH := 3
const MAX_CORRIDOR_LENGTH := 12
const SHAPE_RNG_SALT := 8_391_713
const SHAPE_CONFIG_KEY := "variable_room_shapes"
const SHAPES := ["rectangle", "octagon", "L", "T", "Z", "cross"]
## Shaped runs widen the dead-end Boss arena to 15x11 so pillars sit >= 3 tiles
## inside the border while leaving clean lanes for Phase 2 Room Charge baiting.
const BOSS_SHAPED_SIZE := Vector2i(15, 11)

## Default floor: 7-9 rooms (start, treasure, shop, boss + 3-5 combat), so one run
## lasts a few minutes instead of ~30 seconds. min_boss_distance 3 keeps at
## least two rooms between start and boss. A 5x5 grid still leaves room for
## branchy layouts; old run records keep their own config, so replay is unchanged.
## Rooms are joined by 2-tile walled corridors, 3 tiles wide.
const DEFAULT_CONFIG := {
	"layout": LAYOUT,
	"grid_cols": 5,
	"grid_rows": 5,
	"room_width": 13,
	"room_height": 9,
	"min_rooms": 7,
	"max_rooms": 9,
	"min_boss_distance": 3,
	"corridor_length": 2,
	"corridor_width": 3,
	"variable_room_shapes": true,
	"shop_rooms": true,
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
			if config.get("shop_rooms", false):
				dungeon["shop_rooms"] = true
			if config.has("merchants"):
				dungeon["merchants"] = config["merchants"]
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
	if config.has("corridor_length") and (typeof(config["corridor_length"]) != TYPE_INT
			or config["corridor_length"] < 0 or config["corridor_length"] > MAX_CORRIDOR_LENGTH):
		return "corridor_length must be an integer from 0 to %d" % MAX_CORRIDOR_LENGTH
	if config.has("corridor_width"):
		var configured_width: Variant = config["corridor_width"]
		if typeof(configured_width) != TYPE_INT or configured_width < 1 or configured_width % 2 == 0:
			return "corridor_width must be an odd positive integer"
		# Keep a wall tile on each side of the doorway (room corners stay solid).
		if configured_width > mini(config["room_width"], config["room_height"]) - 2:
			return "corridor_width must leave a wall tile on each side of the door"
	if config.has(SHAPE_CONFIG_KEY) and typeof(config[SHAPE_CONFIG_KEY]) != TYPE_BOOL:
		return "variable_room_shapes must be a boolean"
	if config.has("shop_rooms") and typeof(config["shop_rooms"]) != TYPE_BOOL:
		return "shop_rooms must be a boolean"
	if config.has("merchants") and typeof(config["merchants"]) != TYPE_BOOL:
		return "merchants must be a boolean"
	if config.get(SHAPE_CONFIG_KEY, false):
		if config["room_width"] != 13 or config["room_height"] != 9:
			return "variable_room_shapes requires a 13x9 boss room size"
		if corridor_width(config) > 3:
			return "variable_room_shapes requires corridor_width <= 3"
	return ""


## Floor tiles between the two door walls of a corridor; 0 = shared wall.
static func corridor_length(config: Dictionary) -> int:
	return config.get("corridor_length", 0)


static func corridor_width(config: Dictionary) -> int:
	return config.get("corridor_width", DEFAULT_CORRIDOR_WIDTH) if corridor_length(config) > 0 else 1


## Distance in tiles between the origins of adjacent room interiors.
static func _room_pitch(config: Dictionary) -> Vector2i:
	var gap := corridor_length(config)
	var spacing := gap + 2 if gap > 0 else 1
	return Vector2i(config["room_width"], config["room_height"]) + Vector2i.ONE * spacing


## Exact dimensions for legacy rooms; a conservative upper bound when room
## dimensions depend on the seed and boss slot.
static func grid_dimensions(config: Dictionary) -> Vector2i:
	var slots := Vector2i(config["grid_cols"], config["grid_rows"])
	var room_size := Vector2i(config["room_width"], config["room_height"])
	if config.get(SHAPE_CONFIG_KEY, false):
		var gap := corridor_length(config)
		var spacing := gap + 2 if gap > 0 else 1
		return (slots - Vector2i.ONE) * Vector2i(13 + spacing, 11 + spacing) + BOSS_SHAPED_SIZE + Vector2i(2, 2)
	return (slots - Vector2i.ONE) * _room_pitch(config) + room_size + Vector2i.ONE * 2


## Runs the shared BSP validity rules (tiles, rooms in bounds / walkable /
## non-overlapping, full connectivity) plus the room-grid rules: room count,
## doors only between adjacent rooms, boss room is a dead end.
static func validate_dungeon(dungeon: Dictionary, config: Dictionary = {}) -> Dictionary:
	var shaped := dungeon.has("room_shapes")
	var base: Dictionary = DungeonGenerator.validate_dungeon(dungeon, {}, shaped)
	var errors: Array = base["errors"].duplicate()
	if not errors.is_empty():
		return {"valid": false, "errors": errors}
	if not config.is_empty():
		var config_error := check_config(config)
		if config_error != "":
			return {"valid": false, "errors": ["invalid config: %s" % config_error]}
		if shaped != config.get(SHAPE_CONFIG_KEY, false):
			return {"valid": false, "errors": ["room shape metadata does not match config"]}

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
	if shaped:
		if not (dungeon["room_shapes"] is Array) or dungeon["room_shapes"].size() != rooms.size():
			return {"valid": false, "errors": ["room_shapes must contain one shape per room"]}
		var column_geometry := {}
		var row_geometry := {}
		for i in rooms.size():
			var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
			var center := rect.get_center()
			var slot: Variant = rooms[i].get("slot")
			if not (slot is Vector2i):
				continue
			var column := Vector2i(rect.position.x, rect.size.x)
			var row := Vector2i(rect.position.y, rect.size.y)
			if column_geometry.get(slot.x, column) != column or row_geometry.get(slot.y, row) != row:
				errors.append("room %d is not aligned to its row and column" % i)
			column_geometry[slot.x] = column
			row_geometry[slot.y] = row
			if rect.size.x not in [11, 13, BOSS_SHAPED_SIZE.x] or rect.size.y not in [9, 11, BOSS_SHAPED_SIZE.y]:
				errors.append("room %d has invalid shaped-room dimensions" % i)
			if not SHAPES.has(dungeon["room_shapes"][i]):
				errors.append("room %d has an unknown shape" % i)
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					if (absi(x - center.x) <= 1 or absi(y - center.y) <= 1) and tiles[y][x] != FLOOR:
						errors.append("room %d has a blocked central lane" % i)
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
		if not Rect2i(0, 0, dungeon["width"], dungeon["height"]).has_point(cell) or tiles[cell.y][cell.x] != FLOOR:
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
	if shaped and boss_room >= 0 and start_room >= 0:
		if rooms[boss_room]["size"] != BOSS_SHAPED_SIZE:
			errors.append("boss room must be %dx%d" % [BOSS_SHAPED_SIZE.x, BOSS_SHAPED_SIZE.y])
		for i in [start_room, boss_room]:
			if dungeon["room_shapes"][i] not in ["rectangle", "octagon"]:
				errors.append("start and boss rooms must have open shapes")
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

	var gap := corridor_length(config)
	var shaped: bool = config.get(SHAPE_CONFIG_KEY, false)
	var shape_rng := RandomNumberGenerator.new()
	shape_rng.seed = dungeon_seed + SHAPE_RNG_SALT
	var spacing := gap + 2 if gap > 0 else 1
	var widths: Array[int] = []
	var heights: Array[int] = []
	for col in cols:
		if shaped:
			widths.append(BOSS_SHAPED_SIZE.x if col == slots[boss_room].x else shape_rng.randi_range(0, 1) * 2 + 11)
		else:
			widths.append(room_w)
	for row_index in rows:
		if shaped:
			heights.append(BOSS_SHAPED_SIZE.y if row_index == slots[boss_room].y else shape_rng.randi_range(0, 1) * 2 + 9)
		else:
			heights.append(room_h)
	var column_origins := _axis_origins(widths, spacing)
	var row_origins := _axis_origins(heights, spacing)
	var width := column_origins[-1] + widths[-1] + 1
	var height := row_origins[-1] + heights[-1] + 1
	var tiles := []
	for y in height:
		var row := []
		row.resize(width)
		row.fill(WALL)
		tiles.append(row)

	var rooms := []
	for slot in slots:
		var position := Vector2i(column_origins[slot.x], row_origins[slot.y])
		var size := Vector2i(widths[slot.x], heights[slot.y])
		rooms.append({"position": position, "size": size, "slot": slot})
		for y in range(position.y, position.y + size.y):
			for x in range(position.x, position.x + size.x):
				tiles[y][x] = FLOOR

	var room_shapes: Array[String] = []
	if shaped:
		for i in rooms.size():
			var choices: Array = ["rectangle", "octagon", "octagon", "octagon"] if i == 0 or i == boss_room \
				else ["rectangle", "octagon", "L", "L", "T", "T", "Z", "Z", "cross", "cross"]
			var distinct := choices.filter(func(shape: String) -> bool:
				for neighbor in neighbors[i]:
					if neighbor < i and room_shapes[neighbor] == shape:
						return false
				return true)
			if not distinct.is_empty():
				choices = distinct
			var shape: String = choices[shape_rng.randi_range(0, choices.size() - 1)]
			room_shapes.append(shape)
			_carve_room_shape(tiles, Rect2i(rooms[i]["position"], rooms[i]["size"]), shape, shape_rng)

	var doors := []
	var corridors := []
	var lane := corridor_width(config)
	for i in slots.size():
		for j in neighbors[i]:
			if j <= i:
				continue
			var step: Vector2i = slots[j] - slots[i]
			if gap == 0:
				var cell := _door_cell(rooms[i], step)
				tiles[cell.y][cell.x] = FLOOR
				doors.append({"cell": cell, "rooms": [i, j]})
				continue
			# Carve from the left / upper room of the pair.
			var ends: Array = [i, j] if step.x + step.y > 0 else [j, i]
			var corridor := _carve_corridor(tiles, rooms[ends[0]], rooms[ends[1]],
				Vector2i(absi(step.x), absi(step.y)), gap, lane)
			corridor["rooms"] = [i, j]
			corridors.append(corridor)
			# Each end of the corridor is a door of the room it opens into, so
			# a fight only closes that room's own doors.
			for k in 2:
				var owner: int = ends[k]
				for cell in corridor["door_cells"][k]:
					doors.append({"cell": cell, "rooms": [i, j], "room": owner})

	var dungeon := {
		"ok": true,
		"error": "",
		"seed": dungeon_seed,
		"layout": LAYOUT,
		"width": width,
		"height": height,
		"tiles": tiles,
		"rooms": rooms,
		"doors": doors,
		"corridors": corridors,
		"room_neighbors": neighbors,
		"room_distance": distance,
		"start_room": 0,
		"boss_room": boss_room,
		"start_cell": _center(rooms[0]),
		"boss_cell": _center(rooms[boss_room]),
		"generator_version": GENERATOR_VERSION,
	}
	if shaped:
		dungeon["room_shapes"] = room_shapes
	return dungeon


static func _axis_origins(sizes: Array[int], spacing: int) -> Array[int]:
	var origins: Array[int] = []
	var origin := 1
	for size in sizes:
		origins.append(origin)
		origin += size + spacing
	return origins


## Corners are numbered clockwise from the top left. Carves stay outside
## the central three rows and columns, leaving all door approaches connected.
static func _carve_room_shape(tiles: Array, rect: Rect2i, shape: String, rng: RandomNumberGenerator) -> void:
	if shape == "rectangle":
		return
	var rotation := rng.randi_range(0, 3)
	var corners: Array = []
	match shape:
		"octagon", "cross": corners = [0, 1, 2, 3]
		"L": corners = [rotation]
		"T": corners = [rotation, (rotation + 1) % 4]
		"Z": corners = [rotation, (rotation + 2) % 4]
	var max_depth := (rect.size - Vector2i(3, 3)) / 2
	var cut := Vector2i(rng.randi_range(maxi(2, max_depth.x - 1), max_depth.x),
		rng.randi_range(maxi(2, max_depth.y - 1), max_depth.y))
	if shape == "octagon":
		var bevel := rng.randi_range(2, mini(3, max_depth.y))
		cut = Vector2i(bevel, bevel)
	for corner in corners:
		var left: bool = corner == 0 or corner == 3
		var top: bool = corner == 0 or corner == 1
		for dy in cut.y:
			for dx in cut.x:
				if shape == "octagon" and dx + dy >= cut.x:
					continue
				var x := rect.position.x + dx if left else rect.end.x - 1 - dx
				var y := rect.position.y + dy if top else rect.end.y - 1 - dy
				tiles[y][x] = WALL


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


## Carves the corridor from [param room_a] to its neighbour [param room_b] in
## direction [param step] (right or down): [param lane] tiles wide, centred on the
## wall, door cells in both rooms' walls and [param gap] floor tiles between them.
## The tiles around the corridor stay walls, so it is closed on both sides.
## Returns {"rect": Rect2i (floor between the doors), "horizontal": bool,
## "door_cells": [[a], [b]]}.
static func _carve_corridor(tiles: Array, room_a: Dictionary, room_b: Dictionary, step: Vector2i,
		gap: int, lane: int) -> Dictionary:
	var a_pos: Vector2i = room_a["position"]
	var a_size: Vector2i = room_a["size"]
	var half := lane / 2
	var rect: Rect2i
	var door_a: Array[Vector2i] = []
	var door_b: Array[Vector2i] = []
	if step.x != 0:
		var mid_y := a_pos.y + a_size.y / 2
		var wall_a := a_pos.x + a_size.x
		var wall_b: int = room_b["position"].x - 1
		rect = Rect2i(wall_a + 1, mid_y - half, gap, lane)
		for y in range(mid_y - half, mid_y + half + 1):
			door_a.append(Vector2i(wall_a, y))
			door_b.append(Vector2i(wall_b, y))
	else:
		var mid_x := a_pos.x + a_size.x / 2
		var wall_a := a_pos.y + a_size.y
		var wall_b: int = room_b["position"].y - 1
		rect = Rect2i(mid_x - half, wall_a + 1, lane, gap)
		for x in range(mid_x - half, mid_x + half + 1):
			door_a.append(Vector2i(x, wall_a))
			door_b.append(Vector2i(x, wall_b))
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			tiles[y][x] = FLOOR
	for cell in door_a + door_b:
		tiles[cell.y][cell.x] = FLOOR
	return {"rect": rect, "horizontal": step.x != 0, "door_cells": [door_a, door_b]}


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
		"corridors": [],
		"start_cell": Vector2i.ZERO,
		"boss_cell": Vector2i.ZERO,
		"generator_version": GENERATOR_VERSION,
	}
