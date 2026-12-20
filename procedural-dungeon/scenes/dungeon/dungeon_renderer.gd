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
const VOID_COLOR := Color("#202831")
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
var _obstacles_layer: Node2D = null
var _obstacle_nodes_by_cell: Dictionary = {}
var _fog: Node2D = null
const FogShader := preload("res://scripts/rendering/dungeon_fog.gdshader")
const FOG_TRANSITION_SECONDS := 0.3
static var _cloud_noise: ImageTexture
var _fog_material: ShaderMaterial
var _fog_shade: ImageTexture
var _fog_cell := Vector2i(-1, -1)
var _fog_from := Rect2()
var _fog_target := Rect2()
var _fog_focus := Rect2()
var _fog_elapsed := FOG_TRANSITION_SECONDS
var _fog_time := 0.0
var _reduced_motion := false
var _fog_shade_dirty := false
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

	func configure(p_entry: Dictionary, p_tileset: Texture2D) -> void:
		entry = p_entry
		cell = p_entry["cell"]
		kind = int(p_entry["kind"])
		tileset = p_tileset
		foot_y = float((cell.y + 1) * DungeonRenderer.TILE)
		position = Vector2((float(cell.x) + 0.5) * float(DungeonRenderer.TILE), foot_y)
		visual_rect = _compute_visual_rect()
		_last_hits = -1
		_last_broken = false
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
		var hits := int(entry.get("hits", 0))
		visible = not broken
		if broken:
			modulate.a = DungeonRenderer.FULL_ALPHA
		if broken != _last_broken or hits != _last_hits:
			_last_broken = broken
			_last_hits = hits
			queue_redraw()

	func _draw() -> void:
		if bool(entry.get("broken", false)):
			return
		var tile := float(DungeonRenderer.TILE)
		draw_rect(
			Rect2(Vector2(-tile * 0.5 + 3.0, -8.0), Vector2(tile - 6.0, 6.0)),
			DungeonRenderer.OBSTACLE_SHADOW
		)
		var is_pillar: bool = kind == RoomObstacles.Kind.PILLAR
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
			draw_texture_rect_region(tileset, Rect2(Vector2(-size.x * 0.5, -size.y), size), region)
		else:
			var crate_size := region.size * (tile / region.size.y)
			draw_texture_rect_region(
				tileset,
				Rect2(Vector2(-crate_size.x * 0.5, -crate_size.y), crate_size),
				region,
				DungeonRenderer.CRATE_DAMAGED if damaged else Color.WHITE
			)


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	y_sort_enabled = true
	_ensure_terrain()
	_ensure_obstacles_layer()
	_ensure_fog()


func _ensure_terrain() -> void:
	if _terrain != null and is_instance_valid(_terrain):
		return
	_terrain = Node2D.new()
	_terrain.name = "Terrain"
	_terrain.show_behind_parent = true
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
	if rooms.get_player_cell() != _fog_cell:
		_update_fog_focus()
	if _fog_elapsed < FOG_TRANSITION_SECONDS:
		_fog_elapsed = minf(_fog_elapsed + delta, FOG_TRANSITION_SECONDS)
		var weight := smoothstep(0.0, FOG_TRANSITION_SECONDS, _fog_elapsed)
		_fog_focus = Rect2(_fog_from.position.lerp(_fog_target.position, weight),
			_fog_from.size.lerp(_fog_target.size, weight))
		_apply_fog_focus()
	if _fog_shade_dirty and _fog_elapsed >= FOG_TRANSITION_SECONDS:
		_update_fog_shade()
	if not _reduced_motion:
		_fog_time = fposmod(_fog_time + delta, 1000.0)
		_fog_material.set_shader_parameter("drift_time", _fog_time)


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled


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
	var map_size := Vector2(grid.width, grid.height) * TILE
	var map := Rect2(Vector2.ZERO, map_size).grow(maxf(map_size.x, map_size.y))
	_fog.draw_rect(map, Color.WHITE)


## The visual clearing follows the player even during passage and floor views.
func _update_fog_focus() -> void:
	_fog_cell = rooms.get_player_cell()
	var room_index: int = rooms.get_current_room()
	if room_index < 0:
		return
	var rect: Rect2i = rooms.get_room_rect(room_index).grow(1)
	if rooms.room_at(_fog_cell) == -1:
		# Keep the corridor and the room we just left clear until the next entry.
		for corridor in rooms.corridors:
			var passage: Rect2i = corridor["rect"].grow(1)
			if passage.has_point(_fog_cell) and room_index in corridor["rooms"]:
				rect = rect.merge(passage)
				break
	var target := _tiles_rect(rect)
	if target == _fog_target:
		return
	_fog_from = _fog_focus
	_fog_target = target
	_fog_elapsed = 0.0
	if not _fog_focus.has_area():
		_fog_focus = target
		_fog_elapsed = FOG_TRANSITION_SECONDS
		_apply_fog_focus()


func _apply_fog_focus() -> void:
	_fog_material.set_shader_parameter("clear_rect",
		Vector4(_fog_focus.position.x, _fog_focus.position.y, _fog_focus.end.x, _fog_focus.end.y))


func _on_fog_room_entered(_room_index: int) -> void:
	# Delay the shade change until the newly visited room is clear.
	_fog_shade_dirty = true
	_terrain.queue_redraw()
	queue_redraw()


## Small, filtered map of visited rooms, refreshed only when a room is entered.
func _update_fog_shade() -> void:
	_fog_shade_dirty = false
	var shade := Image.create(grid.width, grid.height, false, Image.FORMAT_R8)
	shade.fill(Color(0.92, 0.0, 0.0))
	for i in rooms.rooms.size():
		var strength := 0.82 if rooms.has_visited_room(i) else 1.0
		shade.fill_rect(rooms.get_room_rect(i).grow(1), Color(strength, 0.0, 0.0))
	if _fog_shade == null or Vector2i(_fog_shade.get_size()) != shade.get_size():
		_fog_shade = ImageTexture.create_from_image(shade)
		_fog_material.set_shader_parameter("room_shade", _fog_shade)
	else:
		_fog_shade.update(shade)


func _tiles_rect(rect: Rect2i) -> Rect2:
	return Rect2(Vector2(rect.position * TILE), Vector2(rect.size * TILE))


## [param room_decor] comes from RoomDecor.build(): visual-only decorations.
## [param room_obstacles] comes from RoomObstacles.build(): solid pillars/crates.
func setup(new_grid: DungeonGrid, room_controller = null, room_decor: Array = [],
		room_obstacles: Array = []) -> void:
	if rooms != null and rooms.room_entered.is_connected(_on_fog_room_entered):
		rooms.room_entered.disconnect(_on_fog_room_entered)
	grid = new_grid
	rooms = room_controller
	decor = room_decor
	managed_chest_cells.clear()
	obstacles = room_obstacles
	view_rect = Rect2i()
	view_is_overview = false
	_fog_cell = Vector2i(-1, -1)
	_fog_focus = Rect2()
	_fog_target = Rect2()
	_fog_shade_dirty = false
	if _fog != null:
		_fog_material.set_shader_parameter("map_size", Vector2(grid.width, grid.height) * TILE)
		if rooms != null:
			rooms.room_entered.connect(_on_fog_room_entered)
			_update_fog_shade()
		_fog.queue_redraw()
	if tileset == null:
		tileset = Atlas.get_texture()
	if _terrain != null:
		_terrain.queue_redraw()
	_rebuild_obstacle_nodes()
	update_obstacle_occlusion()
	queue_redraw()


func has_tileset() -> bool:
	return tileset != null


func _draw() -> void:
	if grid == null:
		return
	_draw_decor()
	_draw_doors()
	_draw_room_props()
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
	if view_rect.has_area() and not rooms.has_visited_room(room_index):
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
		if view_rect.has_area() and rooms != null:
			var room_index: int = item.get("room", -1)
			if room_index != -1 and not rooms.has_visited_room(room_index):
				continue
		var sprite: Variant = item.get("sprite")
		if sprite is Rect2:
			_draw_fitted_region(item["cell"], sprite as Rect2)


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
		if not obs.visible:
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
