class_name LevelProgress
extends RefCounted

signal changed()

var level := 1
var xp := 0
var pending := 0


static func cost(current_level: int) -> int:
	return 5 + 2 * (current_level - 1)


## Level and XP as they were [param amount] XP ago, for a bar that waits for
## coins still in the air. x is the level, y the XP.
func before(amount: int) -> Vector2i:
	var shown := Vector2i(level, xp - maxi(amount, 0))
	while shown.y < 0 and shown.x > 1:
		shown.x -= 1
		shown.y += cost(shown.x)
	return Vector2i(shown.x, maxi(shown.y, 0))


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

