class_name FloorTutorial
extends Node2D
## Chalk-style control icons drawn on the floor of the first room of floor 1:
## WASD keys, a mouse with the button to press lit up, and the F/E/M/Tab keys.
## Visual only: no collision, no RNG. Each icon goes on a free horizontal run
## of floor cells of the start room, nearest the player first, so it never
## covers walls whatever the room shape.

const CHALK := Color(0.96, 0.93, 0.84, 0.85)
const LIT := Color(1.0, 0.78, 0.30, 0.95)
const SHADOW := Color(0.06, 0.05, 0.04, 0.55)
const SEARCH_RADIUS := 7
const KEY := 9.0
## Icons are drawn at this scale (widths in ICONS are before scaling).
const ICON_SCALE := 1.5

## [id, width in px], in priority order: the first icons get the cells
## closest to the player.
const ICONS := [
	["move", 30.0],
	["shoot", 40.0],
	["dash", 40.0],
	["aim", 26.0],
	["interact", 36.0],
	["inventory", 36.0],
	["map", 36.0],
	["overview", 34.0],
]

## [id, centre in local space] of each icon that found room on the floor.
var placed: Array = []


## grid: DungeonGrid. rooms: RoomController or null (BSP runs).
func setup(grid, rooms, player_cell: Vector2i) -> void:
	var room_index: int = rooms.room_at(player_cell) if rooms != null else -1
	var is_free := func(cell: Vector2i) -> bool:
		if absi(cell.x - player_cell.x) <= 1 and absi(cell.y - player_cell.y) <= 1:
			return false
		if not grid.is_walkable(cell):
			return false
		return room_index < 0 or rooms.room_at(cell) == room_index

	var candidates: Array[Vector2i] = []
	for dy in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
		for dx in range(-SEARCH_RADIUS, SEARCH_RADIUS + 1):
			candidates.append(player_cell + Vector2i(dx, dy))
	candidates.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := (a - player_cell).length_squared()
		var db := (b - player_cell).length_squared()
		if da != db:
			return da < db
		return a.y < b.y if a.y != b.y else a.x < b.x)

	var cell_size := float(DungeonGrid.CELL_SIZE)
	var used := {}
	var found: Array = []
	for icon in ICONS:
		var span := int(ceil((float(icon[1]) * ICON_SCALE + 4.0) / cell_size))
		for centre in candidates:
			var first: Vector2i = centre - Vector2i(span / 2, 0)
			var ok := true
			for i in range(-1, span + 1):
				var cell := first + Vector2i(i, 0)
				var inside := i >= 0 and i < span
				if used.has(cell) or (inside and not is_free.call(cell)):
					ok = false
					break
			if not ok:
				continue
			for i in range(-1, span + 1):
				used[first + Vector2i(i, 0)] = true
			var left := Vector2(first * DungeonGrid.CELL_SIZE)
			found.append([icon[0], left + Vector2(span * cell_size * 0.5, cell_size * 0.5)])
			break

	# The renderer y-sorts its children: anchor above every icon so they are
	# drawn before (under) the player, enemies and props.
	var top := INF
	for entry in found:
		top = minf(top, entry[1].y)
	position = Vector2(grid.cell_center(player_cell).x, (top if found.size() > 0 else 0.0) - cell_size)
	placed = []
	for entry in found:
		placed.append([entry[0], entry[1] - position])
	queue_redraw()


func get_icons() -> PackedStringArray:
	var ids := PackedStringArray()
	for entry in placed:
		ids.append(entry[0])
	return ids


func _draw() -> void:
	for entry in placed:
		draw_set_transform(entry[1], 0.0, Vector2.ONE * ICON_SCALE)
		var c := Vector2.ZERO
		match entry[0]:
			"move":
				_key(c + Vector2(0, -5), "W")
				_key(c + Vector2(-10, 5), "A")
				_key(c + Vector2(0, 5), "S")
				_key(c + Vector2(10, 5), "D")
			"shoot":
				_mouse(c + Vector2(-10, 0), true)
				for i in 3:
					_dot(c + Vector2(4 + i * 6, 0), 1.8 - i * 0.3)
			"dash":
				for i in 3:
					var y := -5.0 + i * 5.0
					_line(c + Vector2(-18, y), c + Vector2(-6 - i * 2, y))
				_mouse(c + Vector2(8, 0), false)
			"aim":
				_mouse(c + Vector2(-6, 0), null)
				_crosshair(c + Vector2(8, 0))
			"interact":
				_key(c + Vector2(-10, 0), "F")
				_chest(c + Vector2(8, 0))
			"inventory":
				_key(c + Vector2(-10, 0), "E")
				_bag(c + Vector2(8, 0))
			"map":
				_key(c + Vector2(-10, 0), "M")
				_map(c + Vector2(8, 0))
			"overview":
				_key(c, "Tab", 20.0)
	draw_set_transform(Vector2.ZERO)


## A keycap with its letter.
func _key(c: Vector2, label: String, width := KEY) -> void:
	var r := Rect2(c - Vector2(width, KEY) * 0.5, Vector2(width, KEY))
	draw_rect(r.grow(1.0), SHADOW)
	draw_rect(r, CHALK, false, 1.0)
	var font := ThemeDB.fallback_font
	var size := 7
	var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_string(font, c + Vector2(-w * 0.5, 2.5), label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, CHALK)


## A mouse seen from above; left = true lights the left button, false the
## right one, null none.
func _mouse(c: Vector2, left: Variant) -> void:
	var body := Rect2(c - Vector2(6, 8), Vector2(12, 16))
	draw_rect(body.grow(1.0), SHADOW)
	if left == true:
		draw_rect(Rect2(body.position, Vector2(6, 6)), LIT)
	elif left == false:
		draw_rect(Rect2(body.position + Vector2(6, 0), Vector2(6, 6)), LIT)
	draw_rect(body, CHALK, false, 1.0)
	_line(c + Vector2(-6, -2), c + Vector2(6, -2))
	_line(c + Vector2(0, -8), c + Vector2(0, -2))


func _crosshair(c: Vector2) -> void:
	draw_arc(c, 5.5, 0.0, TAU, 16, SHADOW, 3.0)
	draw_arc(c, 5.5, 0.0, TAU, 16, CHALK, 1.0)
	_line(c + Vector2(-8, 0), c + Vector2(-3, 0))
	_line(c + Vector2(3, 0), c + Vector2(8, 0))
	_line(c + Vector2(0, -8), c + Vector2(0, -3))
	_line(c + Vector2(0, 3), c + Vector2(0, 8))


func _chest(c: Vector2) -> void:
	var r := Rect2(c - Vector2(7, 5), Vector2(14, 10))
	draw_rect(r.grow(1.0), SHADOW)
	draw_rect(r, CHALK, false, 1.0)
	_line(c + Vector2(-7, -1), c + Vector2(7, -1))
	draw_rect(Rect2(c + Vector2(-1.5, -2.5), Vector2(3, 3)), LIT)


func _bag(c: Vector2) -> void:
	draw_circle(c + Vector2(0, 2), 6.5, SHADOW)
	draw_arc(c + Vector2(0, 2), 5.5, 0.0, TAU, 16, CHALK, 1.0)
	draw_arc(c + Vector2(0, -4), 2.5, PI, TAU, 8, CHALK, 1.0)


func _map(c: Vector2) -> void:
	var r := Rect2(c - Vector2(7, 6), Vector2(14, 12))
	draw_rect(r.grow(1.0), SHADOW)
	draw_rect(r, CHALK, false, 1.0)
	_line(c + Vector2(-2.5, -6), c + Vector2(-2.5, 6))
	_line(c + Vector2(2.5, -6), c + Vector2(2.5, 6))
	_dot(c + Vector2(4.5, -1), 1.5, LIT)


func _line(a: Vector2, b: Vector2) -> void:
	draw_line(a, b, SHADOW, 3.0)
	draw_line(a, b, CHALK, 1.0)


func _dot(c: Vector2, radius: float, color := CHALK) -> void:
	draw_circle(c, radius + 1.0, SHADOW)
	draw_circle(c, radius, color)
