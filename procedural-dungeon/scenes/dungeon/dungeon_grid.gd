class_name DungeonGrid
extends RefCounted
## Read-only tile grid built from a generator result (docs/architecture.md, section 7.2).
##
## This is the single source of truth for BOTH rendering and collision, so the
## picture and the walkable area cannot drift apart. It keeps its own copy of the
## tiles, so nobody can change the layout by editing the generator's dictionary.

const WALL: int = 0
const FLOOR: int = 1
const CELL_SIZE: int = 32

var width: int = 0
var height: int = 0
var start_cell: Vector2i = Vector2i.ZERO
var boss_cell: Vector2i = Vector2i(-1, -1)
var _cells: PackedByteArray = PackedByteArray()
var _locked: Dictionary = {}
## Room obstacles (pillars, crates). Separate from _locked so opening doors never
## removes them; see RoomObstacles.
var _solid: Dictionary = {}


## Builds a grid from a dungeon dictionary returned by generate_dungeon().
## Returns {"ok": bool, "error": String, "grid": DungeonGrid or null}.
## Convention used here: tiles[y][x] (row-major) -- confirm with the Generation owner.
static func from_dungeon(dungeon: Dictionary) -> Dictionary:
	for key in ["ok", "width", "height", "tiles", "start_cell"]:
		if not dungeon.has(key):
			return _fail("missing key: %s" % key)
	if dungeon["ok"] != true:
		return _fail("dungeon is not valid: %s" % str(dungeon.get("error", "")))
	if typeof(dungeon["width"]) != TYPE_INT or typeof(dungeon["height"]) != TYPE_INT:
		return _fail("width and height must be int")
	if typeof(dungeon["start_cell"]) != TYPE_VECTOR2I:
		return _fail("start_cell must be Vector2i")
	if not (dungeon["tiles"] is Array):
		return _fail("tiles must be an Array")

	var w: int = dungeon["width"]
	var h: int = dungeon["height"]
	var tiles: Array = dungeon["tiles"]
	if w <= 0 or h <= 0:
		return _fail("width and height must be positive")
	if tiles.size() != h:
		return _fail("tiles has %d rows, expected %d" % [tiles.size(), h])

	var grid := DungeonGrid.new()
	grid.width = w
	grid.height = h
	grid._cells.resize(w * h)
	for y in range(h):
		var row = tiles[y]
		if not (row is Array) or row.size() != w:
			return _fail("row %d must be an Array of %d tiles" % [y, w])
		for x in range(w):
			var value = row[x]
			if typeof(value) != TYPE_INT or (value != WALL and value != FLOOR):
				return _fail("invalid tile at (%d, %d): %s" % [x, y, str(value)])
			grid._cells[y * w + x] = value

	grid.start_cell = dungeon["start_cell"]
	if not grid.is_walkable(grid.start_cell):
		return _fail("start_cell %s is not a walkable tile" % str(grid.start_cell))
	if dungeon.has("boss_cell"):
		if typeof(dungeon["boss_cell"]) != TYPE_VECTOR2I:
			return _fail("boss_cell must be Vector2i")
		grid.boss_cell = dungeon["boss_cell"]
		if not grid.is_walkable(grid.boss_cell):
			return _fail("boss_cell %s is not a walkable tile" % str(grid.boss_cell))
	return {"ok": true, "error": "", "grid": grid}


func in_bounds(cell: Vector2i) -> bool:
	return cell.x >= 0 and cell.y >= 0 and cell.x < width and cell.y < height


## Out-of-bounds cells, runtime-locked cells (closed doors) and solid obstacles
## are never walkable. Projectiles and line of sight use this too.
func is_walkable(cell: Vector2i) -> bool:
	return in_bounds(cell) and _cells[cell.y * width + cell.x] == FLOOR \
		and not _locked.has(cell) and not _solid.has(cell)


## FLOOR/WALL from the generator data, ignoring runtime locks.
func is_floor(cell: Vector2i) -> bool:
	return in_bounds(cell) and _cells[cell.y * width + cell.x] == FLOOR


## Runtime overlay used by the room logic to close doors. The tile data from the
## generator is never changed; only FLOOR cells can be locked.
func set_cell_locked(cell: Vector2i, locked: bool) -> void:
	if locked and is_floor(cell):
		_locked[cell] = true
	else:
		_locked.erase(cell)


func is_cell_locked(cell: Vector2i) -> bool:
	return _locked.has(cell)


func clear_locks() -> void:
	_locked.clear()


## Runtime overlay for room obstacles. Only FLOOR cells can be solid; the
## generator's tile data is never changed. clear_locks() keeps solid cells.
func set_cell_solid(cell: Vector2i, solid: bool) -> void:
	if solid and is_floor(cell):
		_solid[cell] = true
	else:
		_solid.erase(cell)


func is_cell_solid(cell: Vector2i) -> bool:
	return _solid.has(cell)


## Centre of a cell in the local space of the node that draws the grid.
func cell_center(cell: Vector2i) -> Vector2:
	return Vector2(cell * CELL_SIZE) + Vector2.ONE * (CELL_SIZE * 0.5)


static func _fail(message: String) -> Dictionary:
	return {"ok": false, "error": message, "grid": null}
