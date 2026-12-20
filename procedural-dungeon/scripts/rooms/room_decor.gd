extends RefCounted
## Decoration layout for rooms (visual only: skulls and bombs).
## Spikes are real traps now (SpikeTraps), so decor never draws harmless ones.
##
## Pure function of the dungeon, the room types and the run seed. It uses its own
## RNG stream (seed + DECOR_RNG_SALT), so it never changes layouts, room types,
## spawns or loot. Decorations do not block movement; they are drawn by
## DungeonRenderer with 0x72's DungeonTileset II v1.7 sheet (CC0).
## Crates are not decor any more: a crate always means a solid, breakable
## obstacle (RoomObstacles), so the player can trust what they see.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

const DECOR_RNG_SALT := 3_571_000

## Sprite pixel regions in 0x72_DungeonTilesetII_v1.7.png.
const BOMBS: Array[Rect2] = [Atlas.BOMB]
const SKULLS: Array[Rect2] = [Atlas.SKULL]

## Per room type: sprites along the walls ("edge") and anywhere ("floor"),
## each with an inclusive [min, max] count.
const STYLE := {
	RoomTypes.Type.START: {
		"edge": BOMBS, "edge_count": [2, 3],
		"floor": SKULLS, "floor_count": [1, 2],
	},
	RoomTypes.Type.COMBAT: {
		"edge": SKULLS + BOMBS, "edge_count": [3, 5],
		"floor": SKULLS, "floor_count": [3, 5],
	},
	RoomTypes.Type.TREASURE: {
		"edge": SKULLS + BOMBS, "edge_count": [4, 6],
		"floor": SKULLS, "floor_count": [1, 2],
	},
	RoomTypes.Type.BOSS: {
		"edge": SKULLS + BOMBS, "edge_count": [4, 6],
		"floor": SKULLS, "floor_count": [5, 7],
	},
	RoomTypes.Type.SHOP: {
		"edge": [Atlas.FLASK_BLUE, Atlas.FLASK_YELLOW], "edge_count": [2, 3],
		"floor": [], "floor_count": [0, 0],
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
				if dungeon.has("room_shapes") and dungeon["tiles"][y][x] != 1:
					continue
				var on_edge := x == rect.position.x or y == rect.position.y \
					or x == rect.end.x - 1 or y == rect.end.y - 1
				if dungeon.has("room_shapes") and not on_edge:
					for step in [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]:
						if dungeon["tiles"][y + step.y][x + step.x] == 0:
							on_edge = true
							break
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
