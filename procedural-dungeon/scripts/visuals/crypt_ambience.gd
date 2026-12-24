class_name CryptAmbience
extends Node2D
## Ghost torches, low mist and drifting motes of the crypt floor.
## Visual only: reads the grid, never touches gameplay state or its RNG.

const MistShader := preload("res://scripts/rendering/crypt_mist.gdshader")

const TILE := 32
## Screen pixels per art pixel, same as the tileset.
const PIXEL := 2.0
const FRAME_SECONDS := 0.13
const TORCH_MIN_SPACING := 4
const TORCHES_PER_ROOM := 4
const BANNER_OFFSET := 3
const GLOW_SIZE := 192.0
const GLOW_FLICKER: Array[float] = [1.0, 0.90, 1.0, 0.84]
## Above actors, below the fog (z 10). Relative to the terrain at z -2.
const MOTE_Z := 6

const TORCH_PALETTE := {
	"k": Color("#14161f"),
	"i": Color("#3d4458"),
	"l": Color("#6d7890"),
	"w": Color("#4a3a31"),
	"d": Color("#1f5f95"),
	"m": Color("#4fb4e6"),
	"c": Color("#a8ecff"),
	"h": Color("#f2fdff"),
}
const TORCH_HOLDER: Array[String] = [
	"klilillk",
	".kiiiik.",
	"..kwwk..",
	"..kwwk..",
	"..klik..",
	"...kk...",
]
const FLAME_FRAMES := [
	["...d....", "...dd...", "..dmd...", "..dmmd..", ".dmcmd..", ".dmccmd.", ".dchhcd.", "..mhhm.."],
	["....d...", "...dd...", "...dmd..", "..dmmd..", "..dmcmd.", ".dmccmd.", ".dchhcd.", "..mhhm.."],
	["........", "...d....", "...dd...", "..dmmd..", ".dmccd..", ".dmccmd.", ".dchhcd.", "..mhhm.."],
	["........", "....d...", "..ddd...", "..dmmd..", "..dccmd.", ".dmccmd.", ".dchhcd.", "..mhhm.."],
]

static var _glow_texture: ImageTexture

## Look of this floor. InfernalAmbience sets its own values.
var glow_color := Color(0.30, 0.68, 0.92, 0.42)
var torch_palette: Dictionary = TORCH_PALETTE
var mote_color := Color(0.66, 0.92, 1.0, 0.5)
var mote_count := 22
## Slowest and fastest rise, in pixels per second.
var mote_speed := Vector2(5.0, 11.0)

var _grid: DungeonGrid
var _rooms = null
## Wall cell -> room index, in reading order.
var _torches: Dictionary = {}
var _view := Rect2()
var _overview := false
var _reduced_motion := false
var _time := 0.0
var _frame := 0
var _mist: Node2D
var _mist_material: ShaderMaterial
var _glow: Node2D
var _torch_layer: Node2D
var _motes: Node2D


func _init(cloud_noise: Texture2D) -> void:
	name = "CryptAmbience"
	_mist_material = ShaderMaterial.new()
	_mist_material.shader = MistShader
	_mist_material.set_shader_parameter("cloud_noise", cloud_noise)
	_mist = _add_layer("Mist", _draw_mist)
	_mist.material = _mist_material
	_glow = _add_layer("TorchGlow", _draw_glow)
	var additive := CanvasItemMaterial.new()
	additive.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	_glow.material = additive
	_torch_layer = _add_layer("Torches", _draw_torches)
	_motes = _add_layer("Motes", _draw_motes)
	_motes.z_index = MOTE_Z


func _add_layer(layer_name: String, painter: Callable) -> Node2D:
	var layer := Node2D.new()
	layer.name = layer_name
	layer.draw.connect(painter)
	add_child(layer)
	return layer


func build(grid: DungeonGrid, rooms) -> void:
	_grid = grid
	_rooms = rooms
	_view = Rect2()
	_overview = false
	_torches = pick_torch_cells(grid, rooms)
	var mask := Image.create(grid.width, grid.height, false, Image.FORMAT_L8)
	for y in grid.height:
		for x in grid.width:
			if grid.is_floor(Vector2i(x, y)):
				mask.set_pixel(x, y, Color.WHITE)
	_mist_material.set_shader_parameter("floor_mask", ImageTexture.create_from_image(mask))
	_mist_material.set_shader_parameter("map_size", Vector2(grid.width, grid.height) * TILE)
	refresh()


func set_view(cells: Rect2i, overview: bool) -> void:
	_view = Rect2(cells.position * TILE, cells.size * TILE)
	_overview = overview
	refresh()


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	if enabled:
		_frame = 0
	refresh()


## Also called when a room is discovered: its torches light up.
func refresh() -> void:
	for layer: Node2D in [_mist, _glow, _torch_layer, _motes]:
		layer.queue_redraw()


func get_torch_cells() -> Array:
	return _torches.keys()


func _process(delta: float) -> void:
	if _grid == null or _reduced_motion:
		return
	_time = fposmod(_time + delta, 1000.0)
	_mist_material.set_shader_parameter("drift_time", _time)
	_motes.queue_redraw()
	var frame := int(_time / FRAME_SECONDS)
	if frame != _frame:
		_frame = frame
		_glow.queue_redraw()
		_torch_layer.queue_redraw()


## Up to TORCHES_PER_ROOM north walls per room, best spots first: about four
## cells either side of the centre, clear of doors and of the coloured banners.
static func pick_torch_cells(grid: DungeonGrid, rooms) -> Dictionary:
	var picked := {}
	if rooms == null:
		return picked
	for room_index in rooms.rooms.size():
		var rect: Rect2i = rooms.get_room_rect(room_index)
		var center_x := rect.position.x + rect.size.x / 2
		var spots: Array[Vector2i] = []
		for y in range(rect.position.y - 1, rect.end.y - 1):
			for x in range(rect.position.x, rect.end.x):
				# DungeonRenderer hangs its banners three cells from the centre.
				if absi(x - center_x) != BANNER_OFFSET and _is_torch_wall(grid, rect, Vector2i(x, y)):
					spots.append(Vector2i(x, y))
		spots.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
			var off_a := absi(absi(a.x - center_x) - TORCH_MIN_SPACING)
			var off_b := absi(absi(b.x - center_x) - TORCH_MIN_SPACING)
			if off_a != off_b:
				return off_a < off_b
			return a.y < b.y or (a.y == b.y and a.x < b.x))
		var count := 0
		for cell in spots:
			if count < TORCHES_PER_ROOM and not _is_near_torch(picked, cell):
				picked[cell] = room_index
				count += 1
	return picked


static func _is_torch_wall(grid: DungeonGrid, room: Rect2i, cell: Vector2i) -> bool:
	if grid.is_floor(cell) or not grid.is_floor(cell + Vector2i.DOWN):
		return false
	# Open floor beside the wall is fine inside the room, but not at a doorway.
	for side in [cell + Vector2i.LEFT, cell + Vector2i.RIGHT]:
		if grid.is_floor(side) and not room.has_point(side):
			return false
	return true


static func _is_near_torch(picked: Dictionary, cell: Vector2i) -> bool:
	for other: Vector2i in picked:
		var gap := (other - cell).abs()
		if maxi(gap.x, gap.y) < TORCH_MIN_SPACING:
			return true
	return false


## Lit torches near the camera as [wall cell, flicker phase].
func _visible_torches() -> Array:
	var shown := []
	var area := _view.grow(GLOW_SIZE * 0.5)
	for cell: Vector2i in _torches:
		if _rooms != null and not _rooms.has_visited_room(_torches[cell]):
			continue
		if _view.has_area() and not _overview and not area.has_point(Vector2(cell * TILE)):
			continue
		shown.append([cell, (_frame + cell.x * 3 + cell.y) % FLAME_FRAMES.size()])
	return shown


func _draw_mist() -> void:
	if _grid != null:
		_mist.draw_rect(Rect2(Vector2.ZERO, Vector2(_grid.width, _grid.height) * TILE), Color.WHITE)


func _draw_glow() -> void:
	for torch in _visible_torches():
		var center := Vector2(torch[0] * TILE) + Vector2(TILE * 0.5, TILE * 0.5)
		var color := glow_color
		color.a *= GLOW_FLICKER[torch[1]]
		_glow.draw_texture_rect(_get_glow_texture(),
			Rect2(center - Vector2.ONE * GLOW_SIZE * 0.5, Vector2.ONE * GLOW_SIZE), false, color)


func _draw_torches() -> void:
	for torch in _visible_torches():
		var origin := Vector2(torch[0] * TILE) + Vector2(8.0, 2.0)
		var flame: Array = FLAME_FRAMES[torch[1]]
		_draw_pixels(_torch_layer, flame, origin)
		_draw_pixels(_torch_layer, TORCH_HOLDER, origin + Vector2(0.0, flame.size() * PIXEL))


func _draw_pixels(layer: Node2D, rows: Array, origin: Vector2) -> void:
	for y in rows.size():
		var row: String = rows[y]
		for x in row.length():
			if row[x] != ".":
				layer.draw_rect(Rect2(origin + Vector2(x, y) * PIXEL, Vector2.ONE * PIXEL), torch_palette[row[x]])


func _draw_motes() -> void:
	if _grid == null or _reduced_motion or _overview or not _view.has_area():
		return
	for i in mote_count:
		# Fixed per-mote numbers in [0, 1): no RNG needed.
		var a := fposmod(i * 0.61803, 1.0)
		var b := fposmod(i * 0.75488 + 0.13, 1.0)
		var drift := Vector2(sin(_time * 0.4 + i) * 10.0, -_time * lerpf(mote_speed.x, mote_speed.y, b))
		var spot := Vector2(a, b) * _view.size + drift
		var at := _view.position + Vector2(fposmod(spot.x, _view.size.x), fposmod(spot.y, _view.size.y))
		if not _grid.is_floor(Vector2i(at / TILE)):
			continue
		var color := mote_color
		color.a *= 0.5 + 0.5 * sin(_time * lerpf(0.9, 1.7, a) + i * 2.4)
		_motes.draw_rect(Rect2((at / PIXEL).floor() * PIXEL, Vector2.ONE * PIXEL), color)


static func _get_glow_texture() -> ImageTexture:
	if _glow_texture == null:
		var size := int(GLOW_SIZE / PIXEL)
		var image := Image.create(size, size, false, Image.FORMAT_RGBA8)
		for y in size:
			for x in size:
				var distance := (Vector2(x + 0.5, y + 0.5) * 2.0 / size - Vector2.ONE).length()
				image.set_pixel(x, y, Color(1.0, 1.0, 1.0, pow(maxf(1.0 - distance, 0.0), 2.0)))
		_glow_texture = ImageTexture.create_from_image(image)
	return _glow_texture
