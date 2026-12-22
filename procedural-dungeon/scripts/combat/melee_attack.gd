class_name MeleeAttack
extends RefCounted
## Rules of the melee swing (Issue #146): which cells it covers and how the
## three-hit combo scales. No state, no randomness, so replay is exact.

const COMBO_LENGTH := 3
## Ticks after a swing in which the next one continues the combo.
const COMBO_WINDOW_TICKS := 60
const FINISHER_DAMAGE_MULTIPLIER := 1.5

## The 8 neighbours in clockwise order.
const RING: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]


## Cells hit by a swing from [param origin] towards the 8-way [param direction]:
## the cell in front, the one on each side of it, and the origin itself (a
## Rusher can stand on the player). [param is_open] (Vector2i -> bool) tells
## whether the blade can pass a cell; [param can_reach] (Vector2i -> bool)
## filters the cells themselves (locked doors, other rooms).
static func arc_cells(
	origin: Vector2i,
	direction: Vector2i,
	is_open: Callable,
	can_reach: Callable,
	wide_level: int = 0
) -> Array[Vector2i]:
	var cells: Array[Vector2i] = [origin]
	var front := RING.find(direction)
	if front < 0:
		return cells
	var turns: Array[int] = [0, -1, 1]
	if wide_level >= 1:
		turns.append_array([-2, 2])
	if wide_level >= 2:
		turns.append_array([-3, 3, 4])
	for turn in turns:
		var step: Vector2i = RING[posmod(front + turn, RING.size())]
		var target := origin + step
		if not can_reach.call(target):
			continue
		# A diagonal needs a gap: two solid cells meeting at a corner stop the blade.
		if step.x != 0 and step.y != 0 \
				and not is_open.call(origin + Vector2i(step.x, 0)) \
				and not is_open.call(origin + Vector2i(0, step.y)):
			continue
		cells.append(target)
	return cells


static func swing_damage(base_damage: int, combo_step: int) -> int:
	if combo_step == COMBO_LENGTH - 1:
		return maxi(int(round(base_damage * FINISHER_DAMAGE_MULTIPLIER)), 1)
	return base_damage
