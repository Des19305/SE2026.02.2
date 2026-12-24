extends RefCounted
## Solid room obstacles: stone pillars and breakable crates.
##
## Obstacles block movement, enemy line of sight
## and every projectile, so rooms get cover to fight around. Main marks their
## cells solid with DungeonGrid.set_cell_solid(), and everything that already
## asks DungeonGrid.is_walkable() (Player, Projectile, Enemy, PoisonPool,
## enemy spawns, reward drops) respects them without extra code.
##
## Pure function of the dungeon, the room types and the run seed. It uses its own
## RNG stream (seed + OBSTACLE_RNG_SALT), so it never changes layouts, room types,
## spawns or room loot. Crate loot is rolled here too, at build time, so a
## crate drops the same thing whatever order crates are broken in (replay safe).
##
## Placement rules (checked by tests/test_room_obstacles.gd over many seeds):
## - only on room interior cells, never on the ring of cells along the walls, so
##   every door can always reach every other door around the room edge;
## - never within 2 steps of a door and never on the room centre cross
##   (spawn, ladder, chest, stairs, boss);
## - never 8-adjacent to another obstacle, so obstacles cannot form a closed wall
##   and every free cell of the room stays reachable.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomReward := preload("res://scripts/loot/room_reward.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

## Distinct from RoomReward.LOOT_RNG_SALT,
## RoomTypes.ROOM_RNG_SALT and Main.SPAWN_RNG_SALT.
const OBSTACLE_RNG_SALT := 4_219_007

enum Kind { PILLAR, CRATE }

## Player arrows deal 10 damage; a crate breaks on the second hit.
const CRATE_HITS := 2
## Chance in percent that a broken crate leaves a coin / a heart.
const CRATE_COIN_CHANCE := 45
const CRATE_HEART_CHANCE := 15
const CRATE_COIN_AMOUNT := 1

## Sprite regions (0x72 DungeonTileset II v1.7, tile_list: column, crate).
const PILLAR_REGION := Rect2(80, 80, 16, 48)
const CRATE_REGION := Atlas.CRATE

## Pillar layouts as offsets from the room centre. One is picked per room;
## cells that break a placement rule are skipped, so any room size works.
const PILLAR_LAYOUTS: Array = [
	[Vector2i(-3, -2), Vector2i(3, -2), Vector2i(-3, 2), Vector2i(3, 2)],
	[Vector2i(-4, -2), Vector2i(4, -2), Vector2i(-4, 2), Vector2i(4, 2), Vector2i(-2, 0), Vector2i(2, 0)],
	[Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2), Vector2i(-4, 3), Vector2i(4, -3)],
	[Vector2i(-4, -1), Vector2i(4, 1), Vector2i(-2, 3), Vector2i(2, -3)],
]
const BOSS_PILLARS: Array = [
	Vector2i(-4, -2), Vector2i(4, -2), Vector2i(-4, 2), Vector2i(4, 2),
	Vector2i(-3, -2), Vector2i(3, -2), Vector2i(-3, 2), Vector2i(3, 2),
	Vector2i(-2, -2), Vector2i(2, -2), Vector2i(-2, 2), Vector2i(2, 2),
]
## Compact cover leaves the central lanes clear and gives combatants room
## to circle each pillar. Some deeply cut rooms have no suitable corner.
const COMPACT_PILLARS: Array = [
	[Vector2i(-2, -2), Vector2i(2, 2), Vector2i(2, -2), Vector2i(-2, 2)],
	[Vector2i(2, -2), Vector2i(-2, 2), Vector2i(-2, -2), Vector2i(2, 2)],
	[Vector2i(-3, -2), Vector2i(3, 2), Vector2i(2, -2), Vector2i(-2, 2)],
	[Vector2i(3, -2), Vector2i(-3, 2), Vector2i(-2, -2), Vector2i(2, 2)],
]

## Crates per room type, inclusive [min, max]. Rooms not listed get none.
const CRATE_COUNT := {
	RoomTypes.Type.START: [1, 1],
	RoomTypes.Type.COMBAT: [1, 3],
	RoomTypes.Type.TREASURE: [2, 3],
}


static func obstacle_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + OBSTACLE_RNG_SALT
	return rng


## Returns [{"cell": Vector2i, "kind": Kind, "room": int, "hits": int,
## "loot": {"kind": RoomReward.Kind, "amount": int} or {}}], rooms in index order.
## "hits" is how many projectile hits a crate still takes (0 for pillars, which
## never break).
static func build(dungeon: Dictionary, types: Array, rng: RandomNumberGenerator, allow_boss_obstacles: bool = true) -> Array:
	var rooms: Array = dungeon.get("rooms", [])
	var door_cells: Array = []
	for door in dungeon.get("doors", []):
		door_cells.append(door["cell"])
	var reserved := {}
	for key in ["start_cell", "boss_cell"]:
		if dungeon.get(key) is Vector2i:
			reserved[dungeon[key]] = true
	var obstacles: Array = []
	for i in rooms.size():
		var rect := Rect2i(rooms[i]["position"], rooms[i]["size"])
		var type: int = types[i] if i < types.size() else RoomTypes.Type.COMBAT
		var taken := {}
		var pillars: Array = []
		var shaped := dungeon.has("room_shapes")
		if type == RoomTypes.Type.COMBAT:
			var layouts := COMPACT_PILLARS if shaped else PILLAR_LAYOUTS
			pillars = layouts[rng.randi_range(0, layouts.size() - 1)]
		elif type == RoomTypes.Type.BOSS:
			if allow_boss_obstacles:
				pillars = BOSS_PILLARS
		var center := rect.position + rect.size / 2
		var pillar_limit := 4 if type == RoomTypes.Type.BOSS else 2
		var placed_pillars := 0
		for offset in pillars:
			if placed_pillars >= pillar_limit and (shaped or type == RoomTypes.Type.BOSS):
				break
			var cell: Vector2i = center + offset
			if shaped and not can_place_in_shape(dungeon, cell, rect):
				continue
			if not reserved.has(cell) and can_place(cell, rect, door_cells, taken):
				taken[cell] = true
				placed_pillars += 1
				obstacles.append({"cell": cell, "kind": Kind.PILLAR, "room": i, "hits": 0, "loot": {}})
		if not CRATE_COUNT.has(type):
			continue
		var candidates: Array[Vector2i] = []
		for y in range(rect.position.y + 1, rect.end.y - 1):
			for x in range(rect.position.x + 1, rect.end.x - 1):
				candidates.append(Vector2i(x, y))
		var count: int = rng.randi_range(CRATE_COUNT[type][0], CRATE_COUNT[type][1])
		if shaped:
			count = mini(count, 2)
		var placed := 0
		# Seeded Fisher-Yates over the candidates; first cells that fit win.
		for k in candidates.size():
			if placed >= count:
				break
			var j := rng.randi_range(k, candidates.size() - 1)
			var picked := candidates[j]
			candidates[j] = candidates[k]
			candidates[k] = picked
			if reserved.has(picked) or not can_place(picked, rect, door_cells, taken):
				continue
			if shaped and not can_place_in_shape(dungeon, picked, rect):
				continue
			taken[picked] = true
			placed += 1
			obstacles.append({"cell": picked, "kind": Kind.CRATE, "room": i,
				"hits": CRATE_HITS, "loot": _roll_crate_loot(rng)})
	return obstacles


## Keep both three-tile lanes open. A solid cell surrounded by eight floor
## cells can always be bypassed; legacy spacing keeps these bypasses clear.
static func can_place_in_shape(dungeon: Dictionary, cell: Vector2i, rect: Rect2i) -> bool:
	var delta := (cell - rect.get_center()).abs()
	if delta.x <= 1 or delta.y <= 1 or not rect.grow(-1).has_point(cell):
		return false
	var tiles: Array = dungeon["tiles"]
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if tiles[cell.y + dy][cell.x + dx] != 1:
				return false
	return true


## True when [param cell] may hold an obstacle (see the placement rules above).
static func can_place(cell: Vector2i, rect: Rect2i, door_cells: Array, taken: Dictionary) -> bool:
	if cell.x <= rect.position.x or cell.y <= rect.position.y \
			or cell.x >= rect.end.x - 1 or cell.y >= rect.end.y - 1:
		return false
	var center := rect.position + rect.size / 2
	if (cell.x == center.x and absi(cell.y - center.y) <= 2) \
			or (cell.y == center.y and absi(cell.x - center.x) <= 1):
		return false
	for door in door_cells:
		if absi(door.x - cell.x) + absi(door.y - cell.y) <= 2:
			return false
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if taken.has(cell + Vector2i(dx, dy)):
				return false
	return true


static func sprite_region(kind: int) -> Rect2:
	return PILLAR_REGION if kind == Kind.PILLAR else CRATE_REGION


static func _roll_crate_loot(rng: RandomNumberGenerator) -> Dictionary:
	var roll := rng.randi_range(0, 99)
	if roll < CRATE_HEART_CHANCE:
		return {"kind": RoomReward.Kind.HEART, "amount": RoomReward.HEART_HEAL}
	if roll < CRATE_HEART_CHANCE + CRATE_COIN_CHANCE:
		return {"kind": RoomReward.Kind.COIN, "amount": CRATE_COIN_AMOUNT}
	return {}
