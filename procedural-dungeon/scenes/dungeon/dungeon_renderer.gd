class_name DungeonRenderer
extends Node2D
## Draws a DungeonGrid. It only reads the grid: all walkable/wall decisions come from
## DungeonGrid.is_walkable() / is_floor(), the same data the player's collision uses.
##
## Uses 0x72's "16x16 DungeonTileset II v1.7" (CC0) bundled at TILESET_PATH;
## falls back cleanly to flat colours if the texture is unavailable.

const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const RoomObstacles := preload("res://scripts/rooms/room_obstacles.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const TreasureChestScript := preload("res://scripts/rooms/treasure_chest.gd")

const TILESET_PATH := Atlas.SHEET_PATH
const TILE := 32

const FLOOR_COLOR := Color("#3b4252")
const WALL_COLOR := Color("#11141a")
const VOID_COLOR := Color("#0b0d11")
const START_COLOR := Color("#a3be8c")
const DOOR_OPEN_COLOR := Color("#8f6a3a")
const DOOR_LOCKED_COLOR := Color("#bf616a")
const WALL_TOP_MODULATE := Color(0.56, 0.54, 0.62, 1.0)
const TYPE_TINTS := {
	RoomTypes.Type.START: Color(0.64, 0.75, 0.55, 0.14),
	RoomTypes.Type.TREASURE: Color(0.92, 0.78, 0.42, 0.16),
	RoomTypes.Type.BOSS: Color(0.80, 0.28, 0.34, 0.22),
}

var grid: DungeonGrid = null
## Optional RoomController: room types, doors and lock state.
var rooms = null
var tileset: Texture2D = null
var decor: Array = []
var managed_chest_cells: Dictionary = {}
## RoomObstacles.build() entries (shared with Main, which marks broken crates).
var obstacles: Array = []
## Tiles the camera shows. In room view everything outside is covered by fog;
## in overview the rooms around stay visible, unvisited ones dimmed.
## An empty rect means no fog (BSP runs).
var view_rect := Rect2i()
var view_is_overview := false
var _terrain: Node2D = null
var _fog: Node2D = null

const FOG_COLOR := Color(0.03, 0.035, 0.05, 0.96)
const UNVISITED_DIM := Color(0.03, 0.035, 0.05, 0.6)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_terrain = Node2D.new()
	_terrain.name = "Terrain"
	_terrain.show_behind_parent = true
	_terrain.draw.connect(_draw_terrain)
	add_child(_terrain)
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


## Returns true when [param cell] is currently revealed (not hidden by Fog of War).
func is_cell_visible_in_fog(cell: Vector2i) -> bool:
	if grid == null or not grid.in_bounds(cell):
		return false
	if rooms != null:
		var room_index: int = rooms.room_at(cell)
		if room_index != -1 and (
			rooms.get_state(room_index) == 0
			or not rooms.has_visited_room(room_index)
		):
			return false
	if view_rect.size != Vector2i.ZERO and not view_is_overview:
		return view_rect.has_point(cell)
	return true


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
## [param room_obstacles] comes from RoomObstacles.build(): solid pillars/crates.
func setup(new_grid: DungeonGrid, room_controller = null, room_decor: Array = [],
		room_obstacles: Array = []) -> void:
	grid = new_grid
	rooms = room_controller
	decor = room_decor
	managed_chest_cells.clear()
	obstacles = room_obstacles
	view_rect = Rect2i()
	view_is_overview = false
	if _fog != null:
		_fog.queue_redraw()
	if tileset == null:
		tileset = Atlas.get_texture()
	if _terrain != null:
		_terrain.queue_redraw()
	queue_redraw()


func has_tileset() -> bool:
	return tileset != null


func _draw() -> void:
	if grid == null:
		return
	_draw_decor()
	_draw_doors()
	_draw_room_props()
	_draw_obstacles()
	if _fog != null:
		_fog.queue_redraw()


## Floor and wall tiles only change when a new grid is loaded. Doors and
## destructible obstacles redraw independently on this node.
func _draw_terrain() -> void:
	if grid == null:
		return
	var room_of := _room_lookup()
	for y in range(grid.height):
		for x in range(grid.width):
			var cell := Vector2i(x, y)
			if grid.is_floor(cell):
				_draw_floor(cell, room_of.get(cell, -1))
			else:
				_draw_wall(cell, room_of)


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
		_terrain.draw_rect(_cell_rect(cell), FLOOR_COLOR)
		if TYPE_TINTS.has(type) and room_index >= 0:
			_terrain.draw_rect(_cell_rect(cell), TYPE_TINTS[type])
		return
	# Mostly plain stone floor with subtle weathered tile variants (deterministic hash).
	var h := _cell_hash(cell) % 24
	var tile_index := h if h < Atlas.FLOOR_TILES.size() else 0
	_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), Atlas.FLOOR_TILES[tile_index])
	if TYPE_TINTS.has(type) and room_index >= 0:
		_terrain.draw_rect(_cell_rect(cell), TYPE_TINTS[type])


func _draw_wall(cell: Vector2i, room_of: Dictionary) -> void:
	if not _touches_floor(cell):
		_terrain.draw_rect(_cell_rect(cell), VOID_COLOR)
		return
	if tileset == null:
		_terrain.draw_rect(_cell_rect(cell), WALL_COLOR)
		return
	var below := cell + Vector2i.DOWN
	if grid.is_floor(below):
		var below_room: int = room_of.get(below, -1)
		var region := _pick_north_wall_region(cell, below_room)
		_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), region)
	else:
		# Side / south / corner walls use darkened stone brick so room bounds stay crisp.
		_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), Atlas.WALL_MID, WALL_TOP_MODULATE)


func _pick_north_wall_region(cell: Vector2i, room_index: int) -> Rect2:
	if room_index >= 0 and rooms != null:
		var rect: Rect2i = rooms.get_room_rect(room_index)
		var dx := cell.x - (rect.position.x + rect.size.x / 2)
		if absi(dx) == 3:
			match _room_type(room_index):
				RoomTypes.Type.START:
					return Atlas.WALL_BANNER_BLUE
				RoomTypes.Type.TREASURE:
					return Atlas.WALL_BANNER_YELLOW
				RoomTypes.Type.BOSS:
					return Atlas.WALL_BANNER_RED
	var h := _cell_hash(cell) % 17
	if h == 0:
		return Atlas.WALL_HOLE_1
	if h == 1:
		return Atlas.WALL_HOLE_2
	return Atlas.WALL_MID


## Decorations need the sprite sheet; without it the flat-colour map stays clean.
func _draw_decor() -> void:
	if tileset == null:
		return
	for item in decor:
		var sprite: Variant = item.get("sprite")
		if sprite is Rect2:
			_draw_fitted_region(item["cell"], sprite as Rect2)


const OBSTACLE_SHADOW := Color(0.0, 0.0, 0.0, 0.35)
const PILLAR_FALLBACK := Color("#6b7280")
const CRATE_FALLBACK := Color("#a0703c")
const CRATE_DAMAGED := Color(1.0, 0.7, 0.6, 1.0)


## Pillars and crates, top rows first so a tall pillar overlaps the row above it.
## A pillar is drawn one tile wide and three tall (sprite ratio), standing on its cell.
func _draw_obstacles() -> void:
	var ordered := obstacles.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["cell"].y < b["cell"].y or (a["cell"].y == b["cell"].y and a["cell"].x < b["cell"].x))
	for entry in ordered:
		if entry.get("broken", false):
			continue
		var cell: Vector2i = entry["cell"]
		var rect := _cell_rect(cell)
		var is_pillar: bool = entry["kind"] == RoomObstacles.Kind.PILLAR
		draw_rect(Rect2(rect.position + Vector2(3, TILE - 8), Vector2(TILE - 6, 6)), OBSTACLE_SHADOW)
		var damaged: bool = not is_pillar and entry["hits"] < RoomObstacles.CRATE_HITS
		if tileset == null:
			draw_rect(rect.grow(-3.0), PILLAR_FALLBACK if is_pillar else CRATE_FALLBACK)
			continue
		var region := RoomObstacles.sprite_region(entry["kind"])
		if is_pillar:
			var size := Vector2(TILE, TILE * region.size.y / region.size.x)
			draw_texture_rect_region(tileset, Rect2(rect.end - size, size), region)
		else:
			var size := region.size * (float(TILE) / region.size.y)
			var pos := Vector2(rect.position.x + (TILE - size.x) * 0.5, rect.end.y - size.y)
			draw_texture_rect_region(tileset, Rect2(pos, size), region,
				CRATE_DAMAGED if damaged else Color.WHITE)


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
				var region := Atlas.DOOR_CLOSED if locked else Atlas.DOOR_OPEN
				var mod := Color(1.0, 0.72, 0.72, 1.0) if locked else Color.WHITE
				draw_texture_rect_region(tileset, _cell_rect(door), region, mod)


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
				# Ladder sits above the spawn cell so the player is not drawn over it.
				_draw_prop(center + Vector2i(0, -2), Atlas.FLOOR_LADDER, START_COLOR)
			RoomTypes.Type.TREASURE:
				var chest_cell: Vector2i = get_treasure_chest_cell_for_room(i)
				if chest_cell.x >= 0 and chest_cell.y >= 0 and not managed_chest_cells.has(chest_cell):
					_draw_prop(chest_cell, Atlas.CHEST_CLOSED, Color("#ebcb8b"))
			RoomTypes.Type.BOSS:
				var cell_rect := _cell_rect(center)
				if tileset != null:
					draw_arc(cell_rect.get_center(), TILE * 0.48, 0.0, TAU, 24, Color(0.85, 0.25, 0.30, 0.75), 2.0)
				_draw_prop(center, Atlas.SKULL, Color("#bf616a"))


func get_treasure_chest_cell_for_room(room_index: int) -> Vector2i:
	var rect: Rect2i = rooms.get_room_rect(room_index)
	return TreasureChestScript.get_chest_cell_for_room(rect, grid)


func _draw_prop(cell: Vector2i, region: Rect2, fallback: Color) -> void:
	if tileset == null:
		draw_rect(_cell_rect(cell).grow(-8.0), fallback)
	else:
		_draw_fitted_region(cell, region)


## Draws a sprite region scaled proportionally inside the cell (bottom-aligned for tall props).
func _draw_fitted_region(cell: Vector2i, region: Rect2) -> void:
	var cell_rect := _cell_rect(cell)
	if is_equal_approx(region.size.x, region.size.y):
		draw_texture_rect_region(tileset, cell_rect, region)
		return
	var scale_factor := float(TILE) / maxf(region.size.x, region.size.y)
	var draw_size := region.size * scale_factor
	var pos := Vector2(
		cell_rect.position.x + (float(TILE) - draw_size.x) * 0.5,
		cell_rect.end.y - draw_size.y
	)
	draw_texture_rect_region(tileset, Rect2(pos, draw_size), region)


func _touches_floor(cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if grid.is_floor(cell + Vector2i(dx, dy)):
				return true
	return false


func _cell_rect(cell: Vector2i) -> Rect2:
	return Rect2(Vector2(cell * DungeonGrid.CELL_SIZE), Vector2.ONE * DungeonGrid.CELL_SIZE)


static func _cell_hash(cell: Vector2i) -> int:
	return absi((cell.x * 73856093) ^ (cell.y * 19349663))
