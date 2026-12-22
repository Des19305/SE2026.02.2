extends Node2D

const DROP_SECONDS := 0.2
const RISE_SECONDS := 0.3
const RATTLE_SECONDS := 0.24
# Colours of the tileset's own wooden door and wall bricks, on its 2 px grid.
const INK := Color("#222222")
const WOOD := Color("#8f4029")
const WOOD_DARK := Color("#62232f")
const STONE_DARK := Color("#483b3a")
const STONE := Color("#775c55")
const STONE_LIGHT := Color("#aa8d7a")
const STEEL := Color("#72d6ce")
const BRASS := Color("#e8a03c")
const FRAME := 8.0

var cells: Array[Vector2i] = []
var horizontal := true
var locked := true
var reduced_motion := false
var _closed_amount := 0.0
var _dust := 0.0
var _rattle := 0.0


func configure(opening: Array[Vector2i], along_x: bool, motion_reduced: bool) -> void:
	cells = opening
	horizontal = along_x
	position = (Vector2(cells.front() + cells.back()) * 0.5 + Vector2(0.5, 0.5)) * DungeonGrid.CELL_SIZE
	reduced_motion = motion_reduced
	_closed_amount = 1.0 if reduced_motion else 0.0
	queue_redraw()


func set_locked(value: bool) -> void:
	locked = value
	if reduced_motion and not locked:
		hide()
		queue_free()


func set_reduced_motion(value: bool) -> void:
	reduced_motion = value
	if value:
		_closed_amount = 1.0 if locked else 0.0
		_dust = 0.0
		if not locked:
			hide()
			queue_free()
	queue_redraw()


func rattle() -> void:
	_rattle = RATTLE_SECONDS
	queue_redraw()


func _process(delta: float) -> void:
	var before := _closed_amount
	_closed_amount = move_toward(_closed_amount, 1.0 if locked else 0.0,
		delta / (DROP_SECONDS if locked else RISE_SECONDS))
	if locked and before < 1.0 and _closed_amount == 1.0 and not reduced_motion:
		_dust = 0.24
	if not locked and _closed_amount == 0.0:
		queue_free()
		return
	if before != _closed_amount or _dust > 0.0 or _rattle > 0.0:
		_dust = maxf(0.0, _dust - delta)
		_rattle = maxf(0.0, _rattle - delta)
		queue_redraw()


func _box(rect: Rect2, fill: Color) -> void:
	draw_rect(rect, INK)
	draw_rect(rect.grow(-2.0), fill)


func _draw() -> void:
	if cells.is_empty():
		return
	var length := float(cells.size() * DungeonGrid.CELL_SIZE)
	var shake := 0.0 if reduced_motion else roundf(sin(_rattle * 95.0) * 2.0 * _rattle / RATTLE_SECONDS) * 2.0
	if horizontal:
		_draw_front(length, shake)
	else:
		_draw_side(length, shake)
	if _dust > 0.0:
		var axis := Vector2.RIGHT if horizontal else Vector2.DOWN
		var foot := Vector2(0, 14) if horizontal else Vector2.ZERO
		var age := 1.0 - _dust / 0.24
		for i in range(cells.size() * 3):
			var point := foot + axis * ((float(i) + 0.5) / float(cells.size() * 3) - 0.5) * length
			point += Vector2(float(i % 3 - 1) * age * 12.0, -age * 10.0)
			draw_rect(Rect2(point.snappedf(2.0), Vector2(4, 4)), Color(STONE_LIGHT, _dust * 2.0))


## A door in a wall that runs left-right, seen from the front. It drops from the lintel.
func _draw_front(length: float, shake: float) -> void:
	var left := -length * 0.5
	var top := -20.0
	var bottom := 16.0
	var drop := snappedf((bottom - top - FRAME) * _closed_amount, 2.0)
	var leaf := Rect2(left + FRAME + shake, top + FRAME, length - FRAME * 2.0, drop)
	if drop > 0.0:
		draw_rect(leaf, INK)
		var plank := 0
		var x := leaf.position.x
		while x < leaf.end.x:
			var width := minf(6.0, leaf.end.x - x)
			draw_rect(Rect2(x, leaf.position.y, width, maxf(drop - 2.0, 0.0)), WOOD if plank % 3 != 1 else WOOD_DARK)
			draw_rect(Rect2(x, leaf.position.y, 2.0, maxf(drop - 2.0, 0.0)), WOOD_DARK)
			x += 8.0
			plank += 1
		for y in [leaf.end.y - 24.0, leaf.end.y - 8.0]:
			if y >= leaf.position.y:
				draw_rect(Rect2(leaf.position.x, y, leaf.size.x, 4.0), INK)
				x = leaf.position.x + 4.0
				while x < leaf.end.x:
					draw_rect(Rect2(x, y, 2.0, 2.0), STEEL)
					x += 16.0
	for post in [left, -left - FRAME]:
		_box(Rect2(post, top, FRAME, bottom - top), STONE)
		draw_rect(Rect2(post + 2.0, 0.0, FRAME - 4.0, 2.0), INK)
	_box(Rect2(left, top, length, FRAME), STONE)
	draw_rect(Rect2(left + 2.0, top + 2.0, length - 4.0, 2.0), STONE_LIGHT)
	var joint := left + 16.0
	while joint < -left:
		draw_rect(Rect2(joint, top + 2.0, 2.0, FRAME - 4.0), STONE_DARK)
		joint += 16.0
	if _closed_amount == 1.0:
		_draw_lock(Vector2(shake, 2.0))


## A door in a wall that runs up-down, seen from above: two leaves meet in the middle.
func _draw_side(length: float, shake: float) -> void:
	var top := -length * 0.5
	var reach := snappedf((length * 0.5 - FRAME) * _closed_amount, 2.0)
	if reach > 2.0:
		for leaf in [Rect2(-8.0 + shake, top + FRAME, 16.0, reach), Rect2(-8.0 + shake, -top - FRAME - reach, 16.0, reach)]:
			_box(leaf, WOOD)
			draw_rect(Rect2(leaf.position + Vector2(10, 2), Vector2(4, leaf.size.y - 4.0)), WOOD_DARK)
			var y: float = leaf.position.y + 10.0
			while y < leaf.end.y - 4.0:
				draw_rect(Rect2(leaf.position.x, y, 16.0, 4.0), INK)
				draw_rect(Rect2(leaf.position.x + 4.0, y, 2.0, 2.0), STEEL)
				y += 14.0
	for post in [top, -top - FRAME]:
		_box(Rect2(-12.0, post, 24.0, FRAME), STONE)
		draw_rect(Rect2(-10.0, post + 2.0, 20.0, 2.0), STONE_LIGHT)
	if _closed_amount == 1.0:
		_draw_lock(Vector2(shake, 0.0))


func _draw_lock(center: Vector2) -> void:
	_box(Rect2(center + Vector2(-6, -10), Vector2(12, 12)), STEEL)
	draw_rect(Rect2(center + Vector2(-2, -6), Vector2(4, 6)), INK)
	_box(Rect2(center + Vector2(-8, -4), Vector2(16, 14)), Color.WHITE if _rattle > 0.0 else BRASS)
	draw_rect(Rect2(center + Vector2(-2, 0), Vector2(4, 4)), INK)
