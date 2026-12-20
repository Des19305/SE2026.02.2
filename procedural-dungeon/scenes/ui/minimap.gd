class_name Minimap
extends Control

const RoomController := preload("res://scripts/rooms/room_controller.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const PixelUIThemeScript := preload("res://scripts/ui/pixel_ui_theme.gd")

const PANEL_SIZE := Vector2(160.0, 120.0)
## Top/right margin aligns cleanly with the top-left Player HUD margin.
const PANEL_MARGIN := Vector2(16.0, 16.0)
const MAP_PADDING := 8.0
const CORRIDOR_COLOR := Color(0.62, 0.64, 0.70)
const ROOM_COLORS := {
	RoomTypes.Type.START: Color(0.31, 0.66, 0.50),
	RoomTypes.Type.COMBAT: Color(0.36, 0.49, 0.69),
	RoomTypes.Type.TREASURE: Color(0.80, 0.62, 0.26),
	RoomTypes.Type.BOSS: Color(0.75, 0.32, 0.35),
	RoomTypes.Type.SHOP: Color(0.20, 0.65, 0.83),
}

var _room_controller: RoomController
var _grid_size := Vector2i.ZERO
var _background := StyleBoxFlat.new()


func _init() -> void:
	hide()
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_background.bg_color = PixelUIThemeScript.COLOR_PANEL_HUD_BG
	_background.border_width_left = 2
	_background.border_width_top = 2
	_background.border_width_right = 2
	_background.border_width_bottom = 2
	_background.border_color = PixelUIThemeScript.COLOR_BORDER_BRONZE
	_background.set_corner_radius_all(0)
	_background.anti_aliasing = false


func _ready() -> void:
	set_anchors_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -PANEL_MARGIN.x - PANEL_SIZE.x
	offset_top = PANEL_MARGIN.y
	offset_right = -PANEL_MARGIN.x
	offset_bottom = PANEL_MARGIN.y + PANEL_SIZE.y


func setup(room_controller: RoomController, grid_size: Vector2i) -> void:
	_room_controller = room_controller
	_grid_size = grid_size
	visible = _room_controller != null
	refresh()


func refresh() -> void:
	queue_redraw()


## Corridors next to a room the player has entered: [{"rooms", "rect"}].
func get_corridor_display_states() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _room_controller == null:
		return result
	for corridor in _room_controller.corridors:
		for room_index in corridor["rooms"]:
			if _room_controller.has_visited_room(room_index):
				result.append(corridor)
				break
	return result


## Snapshot of rooms the player has entered, in dungeon order.
func get_room_display_states() -> Array[Dictionary]:
	var rooms: Array[Dictionary] = []
	if _room_controller == null:
		return rooms
	var current_room := _room_controller.room_at(_room_controller.get_player_cell())
	for room_index in _room_controller.rooms.size():
		if not _room_controller.has_visited_room(room_index):
			continue
		rooms.append({
			"room_index": room_index,
			"rect": _room_controller.get_room_rect(room_index),
			"type": _room_controller.room_types[room_index],
			"state": _room_controller.get_state(room_index),
			"is_current": room_index == current_room,
		})
	return rooms


func _draw() -> void:
	if _room_controller == null or _grid_size.x <= 0 or _grid_size.y <= 0:
		return
	draw_style_box(_background, Rect2(Vector2.ZERO, size))
	var available_size := size - Vector2.ONE * MAP_PADDING * 2.0
	var cell_scale := minf(available_size.x / _grid_size.x, available_size.y / _grid_size.y)
	var origin := (size - Vector2(_grid_size) * cell_scale) * 0.5
	# Corridors first (grown by one tile into the door walls) so rooms cover the ends.
	for corridor in get_corridor_display_states():
		var lane: Rect2i = corridor["rect"]
		lane = lane.grow_individual(1, 0, 1, 0) if corridor["horizontal"] \
			else lane.grow_individual(0, 1, 0, 1)
		draw_rect(Rect2(origin + Vector2(lane.position) * cell_scale,
			Vector2(lane.size) * cell_scale), CORRIDOR_COLOR)
	for room in get_room_display_states():
		var rect: Rect2i = room["rect"]
		var map_rect := Rect2(
			origin + Vector2(rect.position) * cell_scale,
			Vector2(rect.size) * cell_scale
		)
		var fill: Color = ROOM_COLORS[room["type"]]
		if room["state"] == RoomController.State.CLEARED:
			fill = fill.lightened(0.25)
		if _room_controller.has_variable_shapes:
			for y in range(rect.position.y, rect.end.y):
				for x in range(rect.position.x, rect.end.x):
					var cell := Vector2i(x, y)
					if not _room_controller.grid.is_floor(cell):
						continue
					var tile_rect := Rect2(origin + Vector2(cell) * cell_scale, Vector2.ONE * cell_scale)
					draw_rect(tile_rect, fill)
					if room["is_current"]:
						_draw_cell_outline(cell, rect, tile_rect)
		else:
			draw_rect(map_rect, fill)
			if room["is_current"]:
				draw_rect(map_rect, Color.WHITE, false, 1.0)

	var player_cell := _room_controller.get_player_cell()
	if Rect2i(Vector2i.ZERO, _grid_size).has_point(player_cell):
		var dot_position := origin + (Vector2(player_cell) + Vector2(0.5, 0.5)) * cell_scale
		draw_circle(dot_position, 3.5, _background.bg_color.darkened(0.2))
		draw_circle(dot_position, 2.5, Color.WHITE)


func _draw_cell_outline(cell: Vector2i, room: Rect2i, tile_rect: Rect2) -> void:
	var points := [tile_rect.position, Vector2(tile_rect.end.x, tile_rect.position.y),
		tile_rect.end, Vector2(tile_rect.position.x, tile_rect.end.y)]
	var directions := [Vector2i.UP, Vector2i.RIGHT, Vector2i.DOWN, Vector2i.LEFT]
	for i in directions.size():
		var neighbor: Vector2i = cell + directions[i]
		if not room.has_point(neighbor) or not _room_controller.grid.is_floor(neighbor):
			draw_line(points[i], points[(i + 1) % 4], Color.WHITE, 1.0)
