class_name Enemy
extends Node2D
## Reusable grid-based enemy actor (docs/architecture.md, section 7.4).

signal health_changed(current_hp: int, max_hp: int)
signal died(source: Node)

const BODY_COLOR := Color("#bf616a")
const TEXT_COLOR := Color("#eceff4")

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var _current_hp: int = 0
var _max_hp: int = 0
var _is_dead: bool = false
var _initialized: bool = false


## Initializes the enemy on a valid walkable grid cell with positive initial HP.
## Returns {"ok": bool, "error": String}; on failure, existing state is unchanged.
func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int
) -> Dictionary:
	if _initialized:
		return {"ok": false, "error": "already_initialized"}
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if initial_hp <= 0:
		return {"ok": false, "error": "initial_hp must be positive"}
	if not new_grid.in_bounds(target_cell):
		return {"ok": false, "error": "target cell is out of bounds"}
	if not new_grid.is_walkable(target_cell):
		return {"ok": false, "error": "target cell is not walkable"}

	grid = new_grid
	cell = target_cell
	_max_hp = initial_hp
	_current_hp = initial_hp
	_is_dead = false
	_initialized = true
	position = grid.cell_center(cell)
	queue_redraw()
	return {"ok": true, "error": ""}


func get_current_hp() -> int:
	return _current_hp


func get_max_hp() -> int:
	return _max_hp


func get_cell() -> Vector2i:
	return cell


func is_initialized() -> bool:
	return _initialized


func is_alive() -> bool:
	return _initialized and not _is_dead and _current_hp > 0


## Applies damage to the enemy, clamping HP at 0 and emitting died once on defeat.
## Returns {"ok": bool, "hp": int, "defeated": bool, "error": String}.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Enemy is not initialized",
		}
	if amount <= 0:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Damage amount must be positive",
		}
	if _is_dead or _current_hp <= 0:
		return {
			"ok": false,
			"hp": 0,
			"defeated": true,
			"error": "Enemy is already defeated",
		}

	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	if _current_hp == 0:
		_is_dead = true
		died.emit(source)
	queue_redraw()

	return {
		"ok": true,
		"hp": _current_hp,
		"defeated": _is_dead,
		"error": "",
	}


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var side := DungeonGrid.CELL_SIZE * 0.6
	draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), BODY_COLOR)
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(-side * 0.5, -side * 0.65),
			"%d" % _current_hp,
			HORIZONTAL_ALIGNMENT_CENTER,
			side,
			12,
			TEXT_COLOR
		)
