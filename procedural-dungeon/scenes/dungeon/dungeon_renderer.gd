class_name DungeonRenderer
extends Node2D
## Draws a DungeonGrid. It only reads the grid: all walkable/wall decisions come from
## DungeonGrid.is_walkable() / is_floor(), the same data the player's collision uses.
##
## Uses the "32rogues" tile sheet by Seth Boyles when it is present locally at
## TILESET_PATH. The sheet's licence forbids redistributing it, so it is NOT in the
## repository (see .gitignore and README); without it the renderer falls back to
## flat colours, which is also what headless tests and CI use.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")

const TILESET_PATH := "res://assets/32rogues/tiles.png"
const TILE := 32

const FLOOR_COLOR := Color("#3b4252")
const WALL_COLOR := Color("#11141a")
const VOID_COLOR := Color("#0b0d11")
const START_COLOR := Color("#a3be8c")
const DOOR_OPEN_COLOR := Color("#8f6a3a")
const DOOR_LOCKED_COLOR := Color("#bf616a")
const TYPE_TINTS := {
	RoomTypes.Type.START: Color(0.64, 0.75, 0.55, 0.18),
	RoomTypes.Type.TREASURE: Color(0.92, 0.80, 0.55, 0.22),
	RoomTypes.Type.BOSS: Color(0.75, 0.38, 0.42, 0.25),
}

## Sheet cells (column, row) in tiles.png, named after tiles.txt.
const WALL_TOP := Vector2i(0, 2)        # 3.a stone brick wall (top)
const WALL_SIDE := Vector2i(1, 2)       # 3.b stone brick wall (side 1)
const FLOOR_ROW := {
	RoomTypes.Type.START: 6,             # 7.x grey stone floor
	RoomTypes.Type.COMBAT: 6,
	RoomTypes.Type.TREASURE: 12,         # 13.x blue stone floor
	RoomTypes.Type.BOSS: 11,             # 12.x red stone floor
}
const DOOR_SHUT := Vector2i(2, 16)      # 17.c framed door (shut)
const DOOR_OPEN := Vector2i(3, 16)      # 17.d framed door (open)
const STAIRS_UP := Vector2i(8, 16)      # 17.i staircase up (start)
const PENTAGRAM := Vector2i(14, 16)     # 17.o pentagram (boss room)
const CHEST := Vector2i(0, 17)          # 18.a chest (closed)

var grid: DungeonGrid = null
## Optional RoomController: room types, doors and lock state.
var rooms = null
var tileset: Texture2D = null
var decor: Array = []
## Tiles the camera shows. In room view everything outside is covered by fog;
## in overview the rooms around stay visible, unvisited ones dimmed.
## An empty rect means no fog (BSP runs).
var view_rect := Rect2i()
var view_is_overview := false
var _fog: Node2D = null

const FOG_COLOR := Color(0.03, 0.035, 0.05, 0.92)
const UNVISITED_DIM := Color(0.03, 0.035, 0.05, 0.6)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Fog is a child drawn above the player and enemies (also children).
	_fog = Node2D.new()
	_fog.name = "RoomFog"
	_fog.z_index = 10
	_fog.draw.connect(_draw_fog)
	add_child(_fog)


## Sets what the camera shows; see view_rect.
func set_view(rect: Rect2i, overview: bool) -> void:
	view_rect = rect
	view_is_overview = overview
	if _fog != null:
		_fog.queue_redraw()


func _draw_fog() -> void:
	if grid == null or rooms == null or view_rect.size == Vector2i.ZERO:
		return
	if view_is_overview:
		# Overview: rooms the player has not entered yet are dimmed.
		for i in rooms.rooms.size():
			if rooms.get_state(i) == 0:
				_fog.draw_rect(_tiles_rect(rooms.get_room_rect(i)), UNVISITED_DIM)
		return
	var map := Rect2(Vector2.ZERO, Vector2(grid.width, grid.height) * TILE).grow(TILE * 40.0)
	var shown := _tiles_rect(view_rect)
	_fog.draw_rect(Rect2(map.position, Vector2(map.size.x, shown.position.y - map.position.y)), FOG_COLOR)
	_fog.draw_rect(Rect2(Vector2(map.position.x, shown.end.y), Vector2(map.size.x, map.end.y - shown.end.y)), FOG_COLOR)
	_fog.draw_rect(Rect2(Vector2(map.position.x, shown.position.y), Vector2(shown.position.x - map.position.x, shown.size.y)), FOG_COLOR)
	_fog.draw_rect(Rect2(Vector2(shown.end.x, shown.position.y), Vector2(map.end.x - shown.end.x, shown.size.y)), FOG_COLOR)


func _tiles_rect(rect: Rect2i) -> Rect2:
	return Rect2(Vector2(rect.position * TILE), Vector2(rect.size * TILE))


## [param room_decor] comes from RoomDecor.build(): visual-only decorations.
func setup(new_grid: DungeonGrid, room_controller = null, room_decor: Array = []) -> void:
	grid = new_grid
	rooms = room_controller
	decor = room_decor
	view_rect = Rect2i()
	view_is_overview = false
	if _fog != null:
		_fog.queue_redraw()
	if tileset == null and ResourceLoader.exists(TILESET_PATH):
		tileset = load(TILESET_PATH) as Texture2D
	queue_redraw()


func has_tileset() -> bool:
	return tileset != null


func _draw() -> void:
	if grid == null:
		return
	var room_of := _room_lookup()
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			if grid.is_floor(cell):
				_draw_floor(cell, room_of.get(cell, -1))
			else:
				_draw_wall(cell)
	_draw_decor()
	_draw_doors()
	_draw_room_props()
	if _fog != null:
		_fog.queue_redraw()


## cell -> room index for every room interior cell (empty without rooms).
func _room_lookup() -> Dictionary:
	var lookup := {}
	if rooms == null:
		return lookup
	for i in rooms.rooms.size():
		var rect: Rect2i = rooms.get_room_rect(i)
		for y in range(rect.position.y, rect.end.y):
			for x in range(rect.position.x, rect.end.x):
				lookup[Vector2i(x, y)] = i
	return lookup


func _room_type(room_index: int) -> int:
	if rooms == null or room_index < 0 or room_index >= rooms.room_types.size():
		return RoomTypes.Type.COMBAT
	return rooms.room_types[room_index]


func _draw_floor(cell: Vector2i, room_index: int) -> void:
	var type := _room_type(room_index)
	if tileset == null:
		draw_rect(_cell_rect(cell), FLOOR_COLOR)
		if TYPE_TINTS.has(type) and room_index >= 0:
			draw_rect(_cell_rect(cell), TYPE_TINTS[type])
		return
	# Mostly plain floor with a few stone variants. The variant is a fixed hash
	# of the cell (not an RNG draw), so it never touches gameplay randomness.
	var variant := _cell_hash(cell) % 7
	var column := variant if variant <= 3 else 0
	_draw_sheet(cell, Vector2i(column, FLOOR_ROW.get(type, 6)))


func _draw_wall(cell: Vector2i) -> void:
	if not _touches_floor(cell):
		draw_rect(_cell_rect(cell), VOID_COLOR)
		return
	if tileset == null:
		draw_rect(_cell_rect(cell), WALL_COLOR)
		return
	# Walls with floor right below show their face; the rest show the top.
	var below := cell + Vector2i.DOWN
	_draw_sheet(cell, WALL_SIDE if grid.is_floor(below) else WALL_TOP)


## Decorations need the sprite sheet; without it the flat-colour map stays clean.
func _draw_decor() -> void:
	if tileset == null:
		return
	for item in decor:
		_draw_sheet(item["cell"], item["sprite"])


func _draw_doors() -> void:
	if rooms == null:
		return
	var drawn := {}
	for doors in rooms.room_doors:
		for door in doors:
			if drawn.has(door):
				continue
			drawn[door] = true
			var locked: bool = grid.is_cell_locked(door)
			if tileset == null:
				var inset := _cell_rect(door).grow(-6.0)
				draw_rect(inset, DOOR_LOCKED_COLOR if locked else DOOR_OPEN_COLOR)
			else:
				_draw_sheet(door, DOOR_SHUT if locked else DOOR_OPEN)


func _draw_room_props() -> void:
	if rooms == null:
		var size := Vector2.ONE * TILE
		draw_rect(Rect2(Vector2(grid.start_cell * TILE) + size * 0.4, size * 0.2), START_COLOR)
		return
	for i in rooms.rooms.size():
		var rect: Rect2i = rooms.get_room_rect(i)
		var center := rect.position + rect.size / 2
		match _room_type(i):
			RoomTypes.Type.START:
				# Stairs sit next to the spawn cell so the player is not drawn over them.
				_draw_prop(center + Vector2i(0, -2), STAIRS_UP, START_COLOR)
			RoomTypes.Type.TREASURE:
				_draw_prop(center + Vector2i(0, -2), CHEST, Color("#ebcb8b"))
			RoomTypes.Type.BOSS:
				_draw_prop(center, PENTAGRAM, Color("#bf616a"))


func _draw_prop(cell: Vector2i, sheet_cell: Vector2i, fallback: Color) -> void:
	if tileset == null:
		draw_rect(_cell_rect(cell).grow(-8.0), fallback)
	else:
		_draw_sheet(cell, sheet_cell)


func _touches_floor(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if grid.is_floor(cell + Vector2i(dx, dy)):
				return true
	return false


func _draw_sheet(cell: Vector2i, sheet_cell: Vector2i) -> void:
	draw_texture_rect_region(tileset, _cell_rect(cell), Rect2(Vector2(sheet_cell * TILE), Vector2.ONE * TILE))


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * DungeonGrid.CELL_SIZE), Vector2.ONE * DungeonGrid.CELL_SIZE)


static func _cell_hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663))
