class_name LevelProgress
extends RefCounted

signal changed()

var level := 1
var xp := 0
var pending := 0


static func cost(current_level: int) -> int:
	return 5 + 2 * (current_level - 1)


func reset() -> void:
	level = 1
	xp = 0
	pending = 0
	changed.emit()


func add(amount: int) -> void:
	if amount <= 0:
		return
	xp += amount
	while xp >= cost(level):
		xp -= cost(level)
		level += 1
		pending += 1
	changed.emit()


func consume_pending() -> bool:
	if pending <= 0:
		return false
	pending -= 1
	changed.emit()
	return true

