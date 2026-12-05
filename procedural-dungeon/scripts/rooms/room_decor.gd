extends RefCounted
## Decoration layout for rooms (visual only: bones, rocks, blood, jars, coffins...).
##
## Pure function of the dungeon, the room types and the run seed. It uses its own
## RNG stream (seed + DECOR_RNG_SALT), so it never changes layouts, room types,
## spawns or loot. Decorations do not block movement; they are drawn by
## DungeonRenderer with the 32rogues sheet (sheet cells below, see tiles.txt).

const RoomTypes := preload("res://scripts/rooms/room_types.gd")

const DECOR_RNG_SALT := 3_571_000

## Sheet cells (column, row) of tiles.png.
const ROCKS := [Vector2i(0, 18), Vector2i(1, 18)]                 # 19.a-b large rocks
const MUSHROOMS := [Vector2i(0, 20), Vector2i(1, 20)]             # 21.a-b mushrooms
const BONES := [Vector2i(0, 21), Vector2i(1, 21)]                 # 22.a-b corpse bones
const BLOOD := [Vector2i(0, 22), Vector2i(1, 22)]                 # 23.a-b blood spatter
const SLIME := [Vector2i(2, 22), Vector2i(3, 22)]                 # 23.c-d slime
const JARS := [Vector2i(2, 17), Vector2i(3, 17), Vector2i(4, 17), Vector2i(5, 17)]  # 18.c-f jars, barrel, sack
const COFFINS := [Vector2i(0, 23), Vector2i(1, 23), Vector2i(2, 23), Vector2i(3, 23)]  # 24.a-d coffins, sarcophagus

## Per room type: sprites along the walls ("edge") and anywhere ("floor"),
## each with an inclusive [min, max] count.
const STYLE := {
	RoomTypes.Type.START: {
		"edge": MUSHROOMS, "edge_count": [2, 3],
		"floor": ROCKS, "floor_count": [1, 2],
	},
	RoomTypes.Type.COMBAT: {
		"edge": ROCKS + MUSHROOMS, "edge_count": [3, 5],
		"floor": BONES + BLOOD, "floor_count": [4, 6],
	},
	RoomTypes.Type.TREASURE: {
		"edge": JARS, "edge_count": [4, 6],
		"floor": ROCKS, "floor_count": [0, 1],
	},
	RoomTypes.Type.BOSS: {
		"edge": COFFINS, "edge_count": [4, 6],
		"floor": BONES + BLOOD + SLIME, "floor_count": [6, 9],
	},
}


static func decor_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + DECOR_RNG_SALT
	return rng


## Returns [{"cell": Vector2i, "sprite": Vector2i, "room": int}], rooms in index
## order. Cells are room interior cells, never next to a door, never on the
## room centre cross (spawn, stairs, chest, boss marker), at most one per cell.
static func build(dungeon: Dictionary, types: Array, rng: RandomNumberGenerator) -> Array:
	var rooms: Array = dungeon.get("rooms", [])
	var door_cells: Array = []
	for door in dungeon.get("doors", []):
		door_cells.append(door["cell"])
	var decor: Array = []
	for i in rooms.size():
		var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
		var style: Dictionary = STYLE.get(types[i] if i < types.size() else RoomTypes.Type.COMBAT,
			STYLE[RoomTypes.Type.COMBAT])
		var edge: Array[Vector2i] = []
		var inner: Array[Vector2i] = []
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				var cell := Vector2i(x, y)
				if not _is_free(cell, rect, door_cells):
					continue
				var on_edge := x == rect.position.x or y == rect.position.y \
					or x == rect.end.x - 1 or y == rect.end.y - 1
				if on_edge:
					edge.append(cell)
				else:
					inner.append(cell)
		_place(decor, i, edge, style["edge"], style["edge_count"], rng)
		_place(decor, i, inner, style["floor"], style["floor_count"], rng)
	return decor


static func _is_free(cell: Vector2i, rect: Rect2i, door_cells: Array) -> bool:
	var center := rect.position + rect.size / 2
	if (cell.x == center.x and absi(cell.y - center.y) <= 2) or (cell.y == center.y and absi(cell.x - center.x) <= 1):
		return false
	for door in door_cells:
		if absi(door.x - cell.x) + absi(door.y - cell.y) <= 2:
			return false
	return true


static func _place(decor: Array, room_index: int, cells: Array[Vector2i], sprites: Array,
		count_range: Array, rng: RandomNumberGenerator) -> void:
	var count := mini(rng.randi_range(count_range[0], count_range[1]), cells.size())
	# Partial Fisher-Yates: the first [count] cells become a random sample.
	for k in count:
		var j := rng.randi_range(k, cells.size() - 1)
		var picked := cells[j]
		cells[j] = cells[k]
		cells[k] = picked
		decor.append({
			"cell": picked,
			"sprite": sprites[rng.randi_range(0, sprites.size() - 1)],
			"room": room_index,
		})
