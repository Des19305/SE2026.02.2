class_name CombatDummy
extends Node2D
## Lightweight damageable target dummy for manual combat verification in Main.

signal health_changed(current_hp: int, max_hp: int)
signal damaged(amount: int, source: Node)
signal died(source: Node)

const BODY_COLOR := Color("#bf616a")
const TEXT_COLOR := Color("#eceff4")

var cell: Vector2i = Vector2i.ZERO
var _hp: int = 30
var _max_hp: int = 30
var _defeated: bool = false


func setup(target_cell: Vector2i, grid: DungeonGrid, initial_hp: int = 30) -> void:
	cell = target_cell
	_max_hp = maxi(initial_hp, 1)
	_hp = _max_hp
	_defeated = false
	if grid != null:
		position = grid.cell_center(cell)
	queue_redraw()


func get_current_hp() -> int:
	return _hp


func get_max_hp() -> int:
	return _max_hp


func is_alive() -> bool:
	return not _defeated and _hp > 0


func take_damage(amount: int, source: Node = null) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "hp": _hp, "defeated": _defeated, "error": "Damage amount must be positive"}
	if _defeated or _hp <= 0:
		return {"ok": false, "hp": 0, "defeated": true, "error": "Target is already defeated"}

	_hp = maxi(_hp - amount, 0)
	health_changed.emit(_hp, _max_hp)
	damaged.emit(amount, source)
	if _hp == 0:
		_defeated = true
		died.emit(source)
	queue_redraw()
	return {"ok": true, "hp": _hp, "defeated": _defeated}


func _draw() -> void:
	if _defeated:
		return
	var side := DungeonGrid.CELL_SIZE * 0.6
	draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), BODY_COLOR)
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(-side * 0.5, -side * 0.65),
			"%d" % _hp,
			HORIZONTAL_ALIGNMENT_CENTER,
			side,
			12,
			TEXT_COLOR
		)
