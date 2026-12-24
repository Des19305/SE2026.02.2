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
const LockedGate := preload("res://scripts/rendering/locked_gate.gd")
const CryptAmbienceScript := preload("res://scripts/visuals/crypt_ambience.gd")
const InfernalAmbienceScript := preload("res://scripts/visuals/infernal_ambience.gd")

const TILESET_PATH := Atlas.SHEET_PATH
const TILE := 32

const FLOOR_COLOR := Color("#3b4252")
const WALL_COLOR := Color("#11141a")
const VOID_COLOR := Color("#202831")
const START_COLOR := Color("#a3be8c")
const WALL_TOP_MODULATE := Color(0.56, 0.54, 0.62, 1.0)
const TYPE_TINTS := {
	RoomTypes.Type.START: Color(0.64, 0.75, 0.55, 0.14),
	RoomTypes.Type.TREASURE: Color(0.92, 0.78, 0.42, 0.16),
	RoomTypes.Type.BOSS: Color(0.80, 0.28, 0.34, 0.22),
	RoomTypes.Type.SHOP: Color(0.30, 0.73, 0.68, 0.19),
}

## Looks per floor, chosen by FloorRoster. "default" is the plain tileset.
const THEMES := {
	"default": {
		"void": VOID_COLOR,
		"floor": Color.WHITE,
		"north_wall": Color.WHITE,
		"wall": WALL_TOP_MODULATE,
		"mist_dark": Vector3(0.09, 0.13, 0.17),
		"mist_light": Vector3(0.36, 0.43, 0.47),
	},
	"crypt": {
		"void": Color("#141826"),
		"floor": Color(0.60, 0.78, 0.88),
		"north_wall": Color(0.66, 0.68, 0.92),
		"wall": Color(0.36, 0.38, 0.56),
		"mist_dark": Vector3(0.05, 0.08, 0.14),
		"mist_light": Vector3(0.24, 0.33, 0.44),
		"tints": {RoomTypes.Type.BOSS: Color(0.22, 0.32, 0.64, 0.24)},
		"boss_banner": Atlas.WALL_BANNER_BLUE,
	},
	"infernal": {
		"void": Color("#160b0e"),
		"floor": Color(0.60, 0.50, 0.52),
		"north_wall": Color(0.80, 0.50, 0.46),
		"wall": Color(0.46, 0.25, 0.25),
		"mist_dark": Vector3(0.09, 0.04, 0.05),
		"mist_light": Vector3(0.36, 0.20, 0.18),
		"tints": {
			RoomTypes.Type.START: Color(0.62, 0.50, 0.38, 0.10),
			RoomTypes.Type.BOSS: Color(0.32, 0.08, 0.10, 0.22),
		},
	},
}
## Worn floor details, in art pixels. Placed on about one cell in "rarity".
const FLOOR_DECALS := {
	# d = dark crack, l = light bone, m = moss.
	"crypt": {
		"rarity": 13,
		"shapes": [
			["d.......", ".dd.....", "...d....", "...dl...", "....dd..", "......d."],
			["....d...", "...dl...", "..d.....", ".d.d....", ".l..d...", ".....d.."],
			["..mm....", ".mmmm...", "mm.mmm..", ".mm..m..", "...m...."],
			[".l...l..", "lblllbl.", ".l...l.."],
			["..mm....", ".mm.mm..", "..mmm.m.", "....mm.."],
		],
		"colors": {
			"d": Color(0.06, 0.09, 0.14, 0.55),
			"l": Color(0.62, 0.74, 0.78, 0.30),
			"b": Color(0.62, 0.74, 0.78, 0.38),
			"m": Color(0.20, 0.44, 0.40, 0.42),
		},
	},
	# Thin and dim on purpose: glowing cracks must not read as an attack warning.
	# d = scorched stone, r = cooling edge, o = magma, a = ash.
	"infernal": {
		"rarity": 9,
		"shapes": [
			["dr......", ".dor....", "..dor...", "...dod..", "...rod..", "....dord", "......dr"],
			[".....rd.", "....rod.", "...dod..", "..dor...", ".dood...", ".drdor..", "....dod.", ".....dr."],
			["..dd....", ".dddd.d.", "ddddddd.", ".ddddd..", "...dd..."],
			["..a.....", ".aaa..a.", "..aaaa..", "....a..."],
			["d...d...", ".d.d....", "..do....", "..dod...", ".d..rd..", "......d."],
		],
		"colors": {
			"d": Color(0.05, 0.02, 0.03, 0.55),
			"r": Color(0.55, 0.13, 0.07, 0.60),
			"o": Color(0.96, 0.42, 0.12, 0.72),
			"a": Color(0.66, 0.58, 0.56, 0.22),
		},
	},
}

var theme := "default"
var _ambience: CryptAmbience = null
var grid: DungeonGrid = null
## Optional RoomController: room types, doors and lock state.
var rooms = null
var tileset: Texture2D = null
var managed_chest_cells: Dictionary = {}
## RoomObstacles.build() entries (shared with Main, which marks broken crates).
var obstacles: Array = []
## Tiles the camera shows, also used for reticle visibility.
## The visual mist remembers explored rooms independently of the camera.
## An empty rect means no fog (BSP runs).
var view_rect := Rect2i()
var view_is_overview := false
var _terrain: Node2D = null
var _obstacles_layer: Node2D = null
var _obstacle_nodes_by_cell: Dictionary = {}
var _gates: Dictionary = {}
var _fog: Node2D = null
const FogShader := preload("res://scripts/rendering/dungeon_fog.gdshader")
const FOG_TRANSITION_SECONDS := 0.3
static var _cloud_noise: ImageTexture
var _fog_material: ShaderMaterial
var _fog_shade: ImageTexture
var _fog_visited_rooms: Dictionary = {}
var _fog_visited_corridors: Dictionary = {}
var _fog_revealing_room := -1
var _fog_elapsed := FOG_TRANSITION_SECONDS
var _fog_time := 0.0
var _reduced_motion := false
const OCCLUDED_ALPHA := 0.5
const FULL_ALPHA := 1.0


class ObstacleNode:
	extends Node2D

	var cell: Vector2i = Vector2i.ZERO
	var kind: int = RoomObstacles.Kind.PILLAR
	var foot_y: float = 0.0
	var visual_rect: Rect2 = Rect2()
	var entry: Dictionary = {}
	var tileset: Texture2D = null
	var _last_hits: int = -1
	var _last_broken: bool = false
	var _last_collapsed: bool = false

	func configure(p_entry: Dictionary, p_tileset: Texture2D) -> void:
		entry = p_entry
		cell = p_entry["cell"]
		kind = int(p_entry["kind"])
		tileset = p_tileset
		foot_y = float((cell.y + 1) * DungeonRenderer.TILE)
		position = Vector2((float(cell.x) + 0.5) * float(DungeonRenderer.TILE), foot_y)
		visual_rect = _compute_visual_rect()
		z_index = 0
		_last_hits = -1
		_last_broken = false
		_last_collapsed = false
		sync_state()

	func _compute_visual_rect() -> Rect2:
		var tile := float(DungeonRenderer.TILE)
		var cell_x := float(cell.x) * tile
		var region := RoomObstacles.sprite_region(kind)
		if kind == RoomObstacles.Kind.PILLAR:
			var size := Vector2(tile, tile * region.size.y / region.size.x)
			return Rect2(Vector2(cell_x, foot_y - size.y), size)
		var crate_size := region.size * (tile / region.size.y)
		var crate_x := cell_x + (tile - crate_size.x) * 0.5
		return Rect2(Vector2(crate_x, foot_y - crate_size.y), crate_size)

	func sync_state(p_tileset: Texture2D = tileset) -> void:
		if p_tileset != tileset:
			tileset = p_tileset
			queue_redraw()
		var broken := bool(entry.get("broken", false))
		var collapsed := kind == RoomObstacles.Kind.PILLAR and bool(entry.get("collapsed", false))
		var hits := int(entry.get("hits", 0))
		visible = not broken
		z_index = -1 if collapsed else 0
		if broken or collapsed:
			modulate.a = DungeonRenderer.FULL_ALPHA
		if broken != _last_broken or collapsed != _last_collapsed or hits != _last_hits:
			_last_broken = broken
			_last_collapsed = collapsed
			_last_hits = hits
			queue_redraw()

	func _draw() -> void:
		if bool(entry.get("broken", false)):
			return
		var is_pillar: bool = kind == RoomObstacles.Kind.PILLAR
		if is_pillar and bool(entry.get("collapsed", false)):
			_draw_collapsed_pillar_rubble()
			return
		var tile := float(DungeonRenderer.TILE)
		draw_rect(
			Rect2(Vector2(-tile * 0.5 + 3.0, -8.0), Vector2(tile - 6.0, 6.0)),
			DungeonRenderer.OBSTACLE_SHADOW
		)
		var damaged: bool = not is_pillar and int(entry.get("hits", 0)) < RoomObstacles.CRATE_HITS
		if tileset == null:
			draw_rect(
				Rect2(Vector2(-tile * 0.5 + 3.0, -tile + 3.0), Vector2(tile - 6.0, tile - 6.0)),
				DungeonRenderer.PILLAR_FALLBACK if is_pillar else DungeonRenderer.CRATE_FALLBACK
			)
			return
		var region := RoomObstacles.sprite_region(kind)
		if is_pillar:
			var size := Vector2(tile, tile * region.size.y / region.size.x)
			draw_rect(Rect2(-18, -10, 36, 12), Color(0, 0, 0, 0.14))
			draw_rect(Rect2(-16, -8, 32, 10), Color(0, 0, 0, 0.24))
			draw_rect(Rect2(-16, -32, 32, 30), Color("#222222"))
			draw_rect(Rect2(-14, -30, 28, 26), Color("#5f5350"))
			draw_rect(Rect2(-14, -30, 28, 18), Color("#a39a92"))
			draw_rect(Rect2(-14, -30, 28, 2), Color("#d3bfa9"))
			draw_rect(Rect2(-14, -12, 28, 2), Color("#3a302f"))
			var sprite_rect := Rect2(Vector2(-size.x * 0.5, -size.y + 8.0), size)
			for offset in [Vector2(-2, 0), Vector2(2, 0), Vector2(0, -2), Vector2(0, 2),
					Vector2(-2, -2), Vector2(2, -2), Vector2(-2, 2), Vector2(2, 2)]:
				draw_texture_rect_region(tileset, Rect2(sprite_rect.position + offset, size), region, Color("#222222"))
			draw_texture_rect_region(tileset, sprite_rect, region, Color(1.3, 1.45, 1.6))
		else:
			var crate_size := region.size * (tile / region.size.y)
			draw_texture_rect_region(
				tileset,
				Rect2(Vector2(-crate_size.x * 0.5, -crate_size.y), crate_size),
				region,
				DungeonRenderer.CRATE_DAMAGED if damaged else Color.WHITE
			)

	func _draw_collapsed_pillar_rubble() -> void:
		# Flat stone stump + rubble chunks inside the 32x32 tile (walkable floor layer).
		draw_rect(Rect2(-12.0, -24.0, 24.0, 18.0), Color(0.0, 0.0, 0.0, 0.18))
		# Cracked circular/octagonal column base stump.
		draw_rect(Rect2(-9.0, -22.0, 18.0, 11.0), Color("#222222"))
		draw_rect(Rect2(-8.0, -21.0, 16.0, 9.0), Color("#5f5350"))
		draw_rect(Rect2(-7.0, -20.0, 14.0, 6.0), Color("#a39a92"))
		draw_rect(Rect2(-6.0, -20.0, 10.0, 2.0), Color("#d3bfa9"))
		draw_rect(Rect2(-2.0, -19.0, 2.0, 5.0), Color("#3a302f"))
		draw_rect(Rect2(1.0, -17.0, 5.0, 2.0), Color("#3a302f"))
		# Scattered broken stone chunks & dust flecks around the stump.
		for chunk: Rect2 in [
			Rect2(-13.0, -13.0, 6.0, 5.0),
			Rect2(6.0, -26.0, 6.0, 5.0),
			Rect2(7.0, -11.0, 5.0, 4.0),
			Rect2(-11.0, -27.0, 5.0, 4.0),
		]:
			draw_rect(chunk, Color("#222222"))
			var inner: Rect2 = chunk.grow(-1.0)
			draw_rect(inner, Color("#5f5350"))
			draw_rect(Rect2(inner.position, Vector2(inner.size.x, 1.5)), Color("#a39a92"))
		draw_rect(Rect2(-5.0, -9.0, 3.0, 2.0), Color("#5f5350"))
		draw_rect(Rect2(2.0, -25.0, 3.0, 2.0), Color("#a39a92"))
		draw_rect(Rect2(-1.0, -10.0, 2.0, 2.0), Color("#3a302f"))


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	_ensure_terrain()
	_ensure_obstacles_layer()
	_ensure_fog()


func _exit_tree() -> void:
	# The clear colour is global; do not leak a floor's colour into the menu.
	RenderingServer.set_default_clear_color(VOID_COLOR)


## Call before setup(), which redraws everything with the new look.
func set_theme(theme_name: String) -> void:
	theme = theme_name if THEMES.has(theme_name) else "default"
	RenderingServer.set_default_clear_color(THEMES[theme]["void"])
	if _fog_material != null:
		_fog_material.set_shader_parameter("mist_dark", THEMES[theme]["mist_dark"])
		_fog_material.set_shader_parameter("mist_light", THEMES[theme]["mist_light"])


## A child of the terrain, so it stays under actors, drops and attack warnings.
func _sync_ambience() -> void:
	if _ambience != null:
		_ambience.free()
		_ambience = null
	if _terrain == null:
		return
	match theme:
		"crypt":
			_ambience = CryptAmbienceScript.new(_cloud_noise)
		"infernal":
			_ambience = InfernalAmbienceScript.new(_cloud_noise)
		_:
			return
	_terrain.add_child(_ambience)
	_ambience.set_reduced_motion(_reduced_motion)
	_ambience.build(grid, rooms)


func _ensure_terrain() -> void:
	if _terrain != null and is_instance_valid(_terrain):
		return
	_terrain = Node2D.new()
	_terrain.name = "Terrain"
	_terrain.show_behind_parent = true
	# Explicit Z order keeps terrain behind draws on the Y-sorted parent.
	_terrain.z_index = -2
	_terrain.draw.connect(_draw_terrain)
	add_child(_terrain)


func _ensure_obstacles_layer() -> void:
	if _obstacles_layer != null and is_instance_valid(_obstacles_layer):
		return
	_obstacles_layer = Node2D.new()
	_obstacles_layer.name = "Obstacles"
	_obstacles_layer.y_sort_enabled = true
	add_child(_obstacles_layer)


func _ensure_fog() -> void:
	if _fog != null and is_instance_valid(_fog):
		return
	# Fog is a child drawn above the player and enemies (also children).
	_fog = Node2D.new()
	_fog.name = "RoomFog"
	_fog.z_index = 10
	if _cloud_noise == null:
		var noise := FastNoiseLite.new()
		noise.seed = 132
		noise.frequency = 0.018
		noise.fractal_octaves = 3
		_cloud_noise = ImageTexture.create_from_image(noise.get_seamless_image(256, 256))
	_fog_material = ShaderMaterial.new()
	_fog_material.shader = FogShader
	_fog_material.set_shader_parameter("cloud_noise", _cloud_noise)
	_fog.material = _fog_material
	_fog.draw.connect(_draw_fog)
	add_child(_fog)


func _process(delta: float) -> void:
	refresh_obstacles()
	if grid == null or rooms == null or view_rect.size == Vector2i.ZERO:
		return
	if _fog_elapsed < FOG_TRANSITION_SECONDS:
		_fog_elapsed = minf(_fog_elapsed + delta, FOG_TRANSITION_SECONDS)
		_fog_material.set_shader_parameter("reveal_weight", smoothstep(0.0, FOG_TRANSITION_SECONDS, _fog_elapsed))
		if _fog_elapsed >= FOG_TRANSITION_SECONDS:
			_fog_revealing_room = -1
	if not _reduced_motion:
		_fog_time = fposmod(_fog_time + delta, 1000.0)
		_fog_material.set_shader_parameter("drift_time", _fog_time)


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	if _ambience != null:
		_ambience.set_reduced_motion(enabled)
	for child in get_children():
		if child is LockedGate:
			child.set_reduced_motion(enabled)


## Sets what the camera shows; see view_rect.
func set_view(rect: Rect2i, overview: bool) -> void:
	view_rect = rect
	view_is_overview = overview
	if _ambience != null:
		_ambience.set_view(rect, overview)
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
	var map_size := Vector2(grid.width, grid.height) * TILE
	var map := Rect2(Vector2.ZERO, map_size).grow(maxf(map_size.x, map_size.y))
	_fog.draw_rect(map, Color.WHITE)


## Remember a passage as soon as the player steps into it, even between frames.
func _on_fog_player_cell_changed(cell: Vector2i) -> void:
	for i in rooms.corridors.size():
		var passage: Rect2i = rooms.corridors[i]["rect"].grow(1)
		if passage.has_point(cell) and not _fog_visited_corridors.has(i):
			_fog_visited_corridors[i] = true
			_update_fog_shade()


func _on_fog_room_entered(room_index: int) -> void:
	if not _fog_visited_rooms.has(room_index):
		# The starting room is clear immediately. Subsequent rooms fade in place.
		if not _fog_visited_rooms.is_empty():
			_fog_revealing_room = room_index
			_fog_elapsed = 0.0
			_fog_material.set_shader_parameter("reveal_weight", 0.0)
		_fog_visited_rooms[room_index] = true
		_update_fog_shade()
	if _ambience != null:
		_ambience.refresh()
	_terrain.queue_redraw()
	queue_redraw()


## Red/green store distances to the clear regions before/after the current reveal.
## Blue preserves the original mist density over rooms and empty space.
func _update_fog_shade() -> void:
	var shade := Image.create(grid.width, grid.height, false, Image.FORMAT_RGB8)
	shade.fill(Color(1.0, 1.0, 0.92))
	for i in rooms.rooms.size():
		shade.fill_rect(rooms.get_room_rect(i).grow(1), Color.WHITE)
	for i in _fog_visited_rooms:
		_clear_fog_rect(shade, rooms.get_room_rect(i).grow(1), i == _fog_revealing_room)
	for i in rooms.corridors.size():
		var corridor: Dictionary = rooms.corridors[i]
		var joined: Array = corridor["rooms"]
		if rooms.has_visited_room(joined[0]) and rooms.has_visited_room(joined[1]):
			_fog_visited_corridors[i] = true
		if _fog_visited_corridors.has(i):
			_clear_fog_rect(shade, corridor["rect"].grow(1), false)
	_fog_shade = ImageTexture.create_from_image(shade)
	_fog_material.set_shader_parameter("room_shade", _fog_shade)


## Store the distance to each cleared rectangle, including a four-tile feather.
func _clear_fog_rect(shade: Image, rect: Rect2i, revealing: bool) -> void:
	var bounds := rect.grow(4).intersection(Rect2i(Vector2i.ZERO, shade.get_size()))
	for y in range(bounds.position.y, bounds.end.y):
		for x in range(bounds.position.x, bounds.end.x):
			var center := Vector2(x + 0.5, y + 0.5)
			var outside := (Vector2(rect.position) - center).max(center - Vector2(rect.end)).max(Vector2.ZERO)
			var distance := minf(outside.length() / 4.0, 1.0)
			var color := shade.get_pixel(x, y)
			if not revealing:
				color.r = minf(color.r, distance)
			color.g = minf(color.g, distance)
			shade.set_pixel(x, y, color)


## [param room_obstacles] comes from RoomObstacles.build(): solid pillars/crates.
func setup(new_grid: DungeonGrid, room_controller = null, room_obstacles: Array = []) -> void:
	if rooms != null and rooms.room_entered.is_connected(_on_fog_room_entered):
		rooms.room_entered.disconnect(_on_fog_room_entered)
		rooms.player_cell_changed.disconnect(_on_fog_player_cell_changed)
	if rooms != null and rooms.doors_changed.is_connected(_sync_gates):
		rooms.doors_changed.disconnect(_sync_gates)
	for child in get_children():
		if child is LockedGate:
			remove_child(child)
			child.queue_free()
	_gates.clear()
	grid = new_grid
	rooms = room_controller
	managed_chest_cells.clear()
	obstacles = room_obstacles
	view_rect = Rect2i()
	view_is_overview = false
	_fog_visited_rooms.clear()
	_fog_visited_corridors.clear()
	_fog_revealing_room = -1
	_fog_elapsed = FOG_TRANSITION_SECONDS
	if _fog != null:
		_fog_material.set_shader_parameter("map_size", Vector2(grid.width, grid.height) * TILE)
		_fog_material.set_shader_parameter("reveal_weight", 1.0)
		if rooms != null:
			rooms.room_entered.connect(_on_fog_room_entered)
			rooms.player_cell_changed.connect(_on_fog_player_cell_changed)
			for i in rooms.rooms.size():
				if rooms.has_visited_room(i):
					_fog_visited_rooms[i] = true
			_update_fog_shade()
		_fog.queue_redraw()
	if tileset == null:
		tileset = Atlas.get_texture()
	if _terrain != null:
		_terrain.queue_redraw()
	_sync_ambience()
	_rebuild_obstacle_nodes()
	if rooms != null:
		rooms.doors_changed.connect(_sync_gates)
	_sync_gates()
	update_obstacle_occlusion()
	queue_redraw()


func has_tileset() -> bool:
	return tileset != null


func _draw() -> void:
	if grid == null:
		return
	_draw_room_props()
	if _fog != null:
		_fog.queue_redraw()


## Terrain has its own canvas item so gates and obstacles can redraw independently.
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
	if (view_rect.has_area() or rooms.room_types[room_index] == RoomTypes.Type.SHOP) and not rooms.has_visited_room(room_index):
		return RoomTypes.Type.COMBAT
	return rooms.room_types[room_index]


func _room_type_tint(type: int) -> Color:
	var own: Dictionary = THEMES[theme].get("tints", {})
	return own.get(type, TYPE_TINTS[type])


func _draw_floor(cell: Vector2i, room_index: int) -> void:
	var type := _room_type(room_index)
	if tileset == null:
		_terrain.draw_rect(_cell_rect(cell), FLOOR_COLOR)
		if TYPE_TINTS.has(type) and room_index >= 0:
			_terrain.draw_rect(_cell_rect(cell), _room_type_tint(type))
		return
	# Mostly plain stone floor with subtle weathered tile variants (deterministic hash).
	var h := _cell_hash(cell) % 24
	var tile_index := h if h < Atlas.FLOOR_TILES.size() else 0
	_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), Atlas.FLOOR_TILES[tile_index], THEMES[theme]["floor"])
	if FLOOR_DECALS.has(theme) and room_index >= 0:
		_draw_floor_decal(cell)
	if TYPE_TINTS.has(type) and room_index >= 0:
		_terrain.draw_rect(_cell_rect(cell), _room_type_tint(type))


## Cracks, moss, ash and the like. Placement comes from the cell hash, not an RNG.
func _draw_floor_decal(cell: Vector2i) -> void:
	var decals: Dictionary = FLOOR_DECALS[theme]
	var rarity: int = decals["rarity"]
	var shapes: Array = decals["shapes"]
	var h := _cell_hash(cell * 7 + Vector2i(3, 11))
	if h % rarity != 0:
		return
	var rows: Array = shapes[(h / rarity) % shapes.size()]
	var origin := Vector2(cell * TILE) + Vector2(4 + (h / 64) % 5 * 2, 6 + (h / 512) % 4 * 2)
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				_terrain.draw_rect(Rect2(origin + Vector2(x, y) * 2.0, Vector2(2.0, 2.0)), decals["colors"][row[x]])


func _draw_wall(cell: Vector2i, room_of: Dictionary) -> void:
	if not _touches_floor(cell):
		_terrain.draw_rect(_cell_rect(cell), THEMES[theme]["void"])
		return
	if tileset == null:
		_terrain.draw_rect(_cell_rect(cell), WALL_COLOR)
		return
	var below := cell + Vector2i.DOWN
	if grid.is_floor(below):
		var below_room: int = room_of.get(below, -1)
		var region := _pick_north_wall_region(cell, below_room)
		_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), region, THEMES[theme]["north_wall"])
	else:
		# Side / south / corner walls use darkened stone brick so room bounds stay crisp.
		_terrain.draw_texture_rect_region(tileset, _cell_rect(cell), Atlas.WALL_MID, THEMES[theme]["wall"])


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
					return THEMES[theme].get("boss_banner", Atlas.WALL_BANNER_RED)
				RoomTypes.Type.SHOP:
					return Atlas.WALL_BANNER_GREEN
	var h := _cell_hash(cell) % 17
	if h == 0:
		return Atlas.WALL_HOLE_1
	if h == 1:
		return Atlas.WALL_HOLE_2
	return Atlas.WALL_MID


const OBSTACLE_SHADOW := Color(0.0, 0.0, 0.0, 0.35)
const PILLAR_FALLBACK := Color("#6b7280")
const CRATE_FALLBACK := Color("#a0703c")
const CRATE_DAMAGED := Color(1.0, 0.7, 0.6, 1.0)


## Pillars and crates live as dedicated Y-sorted child nodes under _obstacles_layer,
## ordered by their foot/base Y position and faded when occluding entities behind them.
func _rebuild_obstacle_nodes() -> void:
	_ensure_obstacles_layer()
	for child in _obstacles_layer.get_children():
		_obstacles_layer.remove_child(child)
		child.queue_free()
	_obstacle_nodes_by_cell.clear()
	var ordered := obstacles.duplicate()
	ordered.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return a["cell"].y < b["cell"].y or (a["cell"].y == b["cell"].y and a["cell"].x < b["cell"].x))
	for entry in ordered:
		var cell: Vector2i = entry["cell"]
		var node := ObstacleNode.new()
		node.name = "Obstacle_%d_%d" % [cell.x, cell.y]
		node.configure(entry, tileset)
		_obstacles_layer.add_child(node)
		_obstacle_nodes_by_cell[cell] = node


## Syncs obstacle hit/broken state from [member obstacles] and updates occlusion alpha.
func refresh_obstacles() -> void:
	if _obstacles_layer == null:
		return
	for child in _obstacles_layer.get_children():
		if child is ObstacleNode:
			(child as ObstacleNode).sync_state(tileset)
	update_obstacle_occlusion()


func get_obstacle_nodes() -> Array[Node2D]:
	var result: Array[Node2D] = []
	if _obstacles_layer == null:
		return result
	for child in _obstacles_layer.get_children():
		if child is ObstacleNode and child.visible:
			result.append(child as Node2D)
	result.sort_custom(func(a: Node2D, b: Node2D) -> bool:
		return a.position.y < b.position.y or (is_equal_approx(a.position.y, b.position.y) and a.position.x < b.position.x))
	return result


func get_obstacle_node_at(cell: Vector2i) -> Node2D:
	var node: Variant = _obstacle_nodes_by_cell.get(cell, null)
	if node != null and is_instance_valid(node):
		return node as Node2D
	return null


func is_obstacle_occluded(cell: Vector2i) -> bool:
	var node := get_obstacle_node_at(cell)
	if node == null or not node.visible:
		return false
	return node.modulate.a < 0.99


func update_obstacle_occlusion() -> void:
	if _obstacles_layer == null:
		return
	var occluders := _collect_occludable_entities()
	for child in _obstacles_layer.get_children():
		if not (child is ObstacleNode):
			continue
		var obs := child as ObstacleNode
		if not obs.visible or bool(obs.entry.get("collapsed", false)):
			obs.modulate.a = FULL_ALPHA
			continue
		var occluded := false
		for entity in occluders:
			if float(entity["y"]) < obs.foot_y and obs.visual_rect.intersects(entity["rect"] as Rect2):
				occluded = true
				break
		obs.modulate.a = OCCLUDED_ALPHA if occluded else FULL_ALPHA


func _collect_occludable_entities() -> Array[Dictionary]:
	var occluders: Array[Dictionary] = []
	var tile := float(TILE)
	for child in get_children():
		if child == _terrain or child == _obstacles_layer or child == _fog:
			continue
		if child is Player:
			var p := child as Player
			if not p.visible or (p.has_method("is_alive") and not p.is_alive()):
				continue
			var vpos := _entity_visual_position(p)
			var size := Vector2(16.0, 28.0) * 1.45
			var sprite_var: Variant = p.get("_visual_sprite")
			if sprite_var is Sprite2D:
				var spr := sprite_var as Sprite2D
				if spr.region_rect.size != Vector2.ZERO:
					size = spr.region_rect.size * 1.45
			var bottom_y := vpos.y + tile * 0.45
			occluders.append({
				"y": p.position.y,
				"rect": Rect2(Vector2(vpos.x - size.x * 0.5, bottom_y - size.y), size),
			})
		elif child is Enemy:
			var e := child as Enemy
			if not e.visible or (e.has_method("is_alive") and not e.is_alive()):
				continue
			var vpos := _entity_visual_position(e)
			var size := Vector2(25.6, 25.6)
			var sprite_var: Variant = e.get("_visual_sprite")
			if sprite_var is Sprite2D:
				var spr := sprite_var as Sprite2D
				if spr.region_rect.size != Vector2.ZERO:
					size = spr.region_rect.size * spr.scale
			var bottom_y := vpos.y + tile * 0.45
			occluders.append({
				"y": e.position.y,
				"rect": Rect2(Vector2(vpos.x - size.x * 0.5, bottom_y - size.y), size),
			})
		elif child is TreasureChest:
			var c := child as TreasureChest
			if not c.visible:
				continue
			occluders.append({
				"y": c.position.y,
				"rect": Rect2(c.position - Vector2.ONE * (tile * 0.4), Vector2.ONE * (tile * 0.8)),
			})
		elif child is CombatDummy:
			var d := child as CombatDummy
			if not d.visible or (d.has_method("is_alive") and not d.is_alive()):
				continue
			var side := tile * 0.6
			occluders.append({
				"y": d.position.y,
				"rect": Rect2(d.position - Vector2.ONE * (side * 0.5), Vector2.ONE * side),
			})
		elif child.has_method("get_drops"):
			if not (child is CanvasItem) or not (child as CanvasItem).visible:
				continue
			var drops: Dictionary = child.get_drops()
			for drop_cell_var in drops:
				if not (drop_cell_var is Vector2i):
					continue
				var drop_cell := drop_cell_var as Vector2i
				var drop_data: Dictionary = drops[drop_cell]
				var drop_kind: int = int(drop_data.get("kind", -1))
				if child.has_method("is_drop_visible") and not bool(child.is_drop_visible(drop_cell, drop_kind)):
					continue
				var center := Vector2(drop_cell * TILE) + Vector2.ONE * (tile * 0.5)
				occluders.append({
					"y": center.y - 1.0,
					"rect": Rect2(center - Vector2.ONE * (tile * 0.35), Vector2.ONE * (tile * 0.7)),
				})
	return occluders


func _entity_visual_position(entity: Node2D) -> Vector2:
	if "_visual_move_active" in entity and bool(entity.get("_visual_move_active")):
		var vpos: Variant = entity.get("_visual_world_position")
		if vpos is Vector2:
			return vpos as Vector2
	return entity.position


func _sync_gates() -> void:
	if rooms == null:
		return
	var directions := {}
	for room_index in rooms.room_doors.size():
		var rect: Rect2i = rooms.get_room_rect(room_index)
		var active: bool = rooms.get_state(room_index) == rooms.State.IN_COMBAT
		for cell in rooms.room_doors[room_index]:
			if grid.is_cell_locked(cell) and (active or not directions.has(cell)):
				directions[cell] = Vector2i.RIGHT if cell.y == rect.position.y - 1 or cell.y == rect.end.y else Vector2i.DOWN
	var openings := {}
	for cell: Vector2i in directions:
		var step: Vector2i = directions[cell]
		if directions.get(cell - step) == step:
			continue
		var opening: Array[Vector2i] = [cell]
		var next := cell + step
		while directions.get(next) == step:
			opening.append(next)
			next += step
		openings[cell] = opening
	for start in _gates.keys():
		var gate: LockedGate = _gates[start]
		if openings.get(start) != gate.cells or gate.horizontal != (directions.get(start) == Vector2i.RIGHT):
			gate.set_locked(false)
			_gates.erase(start)
	for start: Vector2i in openings:
		if _gates.has(start):
			continue
		var horizontal: bool = directions[start] == Vector2i.RIGHT
		for child in get_children():
			if child is LockedGate and not child.locked and not child.is_queued_for_deletion() \
					and child.cells == openings[start] and child.horizontal == horizontal:
				child.set_locked(true)
				_gates[start] = child
				break
		if _gates.has(start):
			continue
		var gate := LockedGate.new()
		gate.z_index = -1
		gate.configure(openings[start], horizontal, _reduced_motion)
		add_child(gate)
		_gates[start] = gate


func rattle_gate(cell: Vector2i) -> void:
	for gate: LockedGate in _gates.values():
		if gate.cells.has(cell):
			gate.rattle()
			return


func _draw_room_props() -> void:
	if rooms == null:
		var size := Vector2.ONE * TILE
		draw_rect(Rect2(Vector2(grid.start_cell * TILE) + size * 0.4, size * 0.2), START_COLOR)
		return
	for i in rooms.rooms.size():
		if view_rect.has_area() and not rooms.has_visited_room(i):
			continue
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
