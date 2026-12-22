extends RefCounted
## Assigns a gameplay type to every room of a generated dungeon.
##
## Pure functions over generator output (BSP or room-grid); the dungeon itself is
## never modified. All randomness comes from the RNG passed in, normally
## room_rng(run_seed), so the same seed always gives the same room types and
## adding room types never changes a layout.

enum Type { START, COMBAT, TREASURE, BOSS, SHOP }

## Salt for the room-type RNG stream; distinct from Main.SPAWN_RNG_SALT.
const ROOM_RNG_SALT := 7_919_000
const SHOP_RNG_SALT := 9_138_461


static func room_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + ROOM_RNG_SALT
	return rng


static func type_name(type: int) -> String:
	match type:
		Type.START:
			return "start"
		Type.COMBAT:
			return "combat"
		Type.TREASURE:
			return "treasure"
		Type.BOSS:
			return "boss"
		Type.SHOP:
			return "shop"
	return "unknown"


## Returns one Type per entry of dungeon["rooms"], in the same order.
## Exactly one START (room holding start_cell) and one BOSS (room holding
## boss_cell); one TREASURE when at least three rooms exist, preferring dead
## ends off the start-to-boss path. Optional shops replace one remaining combat room.
static func assign_room_types(dungeon: Dictionary, rng: RandomNumberGenerator, shop_enabled: bool = false, merchants: bool = true) -> Array:
	var rooms: Array = dungeon.get("rooms", [])
	var types: Array = []
	types.resize(rooms.size())
	types.fill(Type.COMBAT)
	var start_room := _room_at(rooms, dungeon.get("start_cell", Vector2i(-1, -1)))
	var boss_room := _room_at(rooms, dungeon.get("boss_cell", Vector2i(-1, -1)))
	if start_room != -1:
		types[start_room] = Type.START
	if boss_room != -1 and boss_room != start_room:
		types[boss_room] = Type.BOSS

	var candidates: Array = []
	for i in rooms.size():
		if types[i] == Type.COMBAT:
			candidates.append(i)
	if candidates.is_empty():
		return types

	var neighbors: Variant = dungeon.get("room_neighbors")
	if neighbors is Array and neighbors.size() == rooms.size() and start_room != -1 and boss_room != -1:
		var on_path := _path_rooms(neighbors, start_room, boss_room)
		var off_path: Array = candidates.filter(func(i: int) -> bool: return not on_path.has(i))
		var dead_ends: Array = off_path.filter(func(i: int) -> bool: return neighbors[i].size() == 1)
		if not dead_ends.is_empty():
			candidates = dead_ends
		elif not off_path.is_empty():
			candidates = off_path

	types[candidates[rng.randi_range(0, candidates.size() - 1)]] = Type.TREASURE
	if merchants and dungeon.get("merchants", true) and (shop_enabled or dungeon.get("shop_rooms", false)):
		_assign_shop(types, neighbors, start_room, boss_room, rng.seed)
	return types


static func _assign_shop(types: Array, neighbors: Variant, start_room: int, boss_room: int, seed_value: int) -> void:
	var candidates: Array = []
	for i in types.size():
		if types[i] == Type.COMBAT:
			candidates.append(i)
	if candidates.size() < 3:
		return
	if neighbors is Array and neighbors.size() == types.size() and start_room >= 0 and boss_room >= 0:
		var path := _path_rooms(neighbors, start_room, boss_room)
		var off_path := candidates.filter(func(i: int) -> bool: return not path.has(i))
		if not off_path.is_empty():
			candidates = off_path
		var dead_ends := candidates.filter(func(i: int) -> bool: return neighbors[i].size() == 1)
		if not dead_ends.is_empty():
			candidates = dead_ends
	var shop_rng := RandomNumberGenerator.new()
	shop_rng.seed = seed_value + SHOP_RNG_SALT
	types[candidates[shop_rng.randi_range(0, candidates.size() - 1)]] = Type.SHOP


static func _room_at(rooms: Array, cell: Variant) -> int:
	if typeof(cell) != TYPE_VECTOR2I:
		return -1
	for i in rooms.size():
		var room: Variant = rooms[i]
		if room is Dictionary and Rect2i(room["position"], room["size"]).has_point(cell):
			return i
	return -1


## Rooms on the shortest room-graph path from [param from] to [param to].
static func _path_rooms(neighbors: Array, from: int, to: int) -> Dictionary:
	var parent := {from: -1}
	var queue: Array[int] = [from]
	var head := 0
	while head < queue.size():
		var room := queue[head]
		head += 1
		if room == to:
			break
		for other in neighbors[room]:
			if not parent.has(other):
				parent[other] = room
				queue.append(other)
	var path := {}
	if not parent.has(to):
		return path
	var current := to
	while current != -1:
		path[current] = true
		current = parent[current]
	return path
