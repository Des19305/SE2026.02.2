class_name MeleeAttack
extends RefCounted
## Rules of the melee swing (Issue #146): which cells it covers and how the
## three-hit combo scales. No state, no randomness, so replay is exact.

const COMBO_LENGTH := 3
## Ticks after a swing in which the next one continues the combo.
const COMBO_WINDOW_TICKS := 90
const FINISHER_DAMAGE_MULTIPLIER := 1.5

## The 8 neighbours in clockwise order.
const RING: Array[Vector2i] = [
	Vector2i(0, -1), Vector2i(1, -1), Vector2i(1, 0), Vector2i(1, 1),
	Vector2i(0, 1), Vector2i(-1, 1), Vector2i(-1, 0), Vector2i(-1, -1),
]


## Cells hit by a swing from [param origin] towards the 8-way [param direction]:
## the cell in front, the one on each side of it, and the origin itself (a
## Rusher can stand on the player). On the 3rd-hit finisher ([param combo_step]
## == COMBO_LENGTH - 1), the thrust extends 1 extra tile straight forward when
## unobstructed. [param wide_level] is the level of the Wide Slash core: 1 adds
## the two cells beside the origin, 2 covers all eight neighbours.
## [param is_open] (Vector2i -> bool) tells whether the blade can
## pass a cell; [param can_reach] (Vector2i -> bool) filters the cells
## themselves (locked doors, other rooms).
static func arc_cells(
	origin: Vector2i,
	direction: Vector2i,
	is_open: Callable,
	can_reach: Callable,
	combo_step: int = 0,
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
	if combo_step == COMBO_LENGTH - 1:
		var step1 := origin + direction
		var step2 := origin + direction * 2
		var can_extend := (
			bool(can_reach.call(step1))
			and bool(is_open.call(step1))
			and bool(can_reach.call(step2))
			and bool(is_open.call(step2))
		)
		if can_extend and direction.x != 0 and direction.y != 0:
			can_extend = (
				bool(is_open.call(origin + Vector2i(direction.x, 0)))
				or bool(is_open.call(origin + Vector2i(0, direction.y)))
			) and (
				bool(is_open.call(step1 + Vector2i(direction.x, 0)))
				or bool(is_open.call(step1 + Vector2i(0, direction.y)))
			)
		if can_extend:
			cells.append(step2)
	return cells


static func swing_damage(base_damage: int, combo_step: int) -> int:
	if combo_step == COMBO_LENGTH - 1:
		return maxi(int(round(base_damage * FINISHER_DAMAGE_MULTIPLIER)), 1)
	return base_damage
