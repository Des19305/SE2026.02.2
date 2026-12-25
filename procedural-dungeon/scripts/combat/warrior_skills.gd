class_name WarriorSkills
extends RefCounted
## Deterministic rules for Warrior-only active skills.

const EARTHSHATTER_RADIUS_CELLS := 2
const EARTHSHATTER_BASE_DAMAGE_MULTIPLIER := 1.5
const EARTHSHATTER_LEVEL_DAMAGE_STEP := 0.25
const EARTHSHATTER_BUFF_DURATION := 3.0
const EARTHSHATTER_BUFF_BONUS_REACH := 1
const EARTHSHATTER_BUFF_BASE_LIFESTEAL_RATIO := 0.05
const EARTHSHATTER_BUFF_LIFESTEAL_LEVEL_STEP := 0.10
const EARTHSHATTER_BUFF_DASH_COOLDOWN_MULT := 0.5


static func earthshatter_lifesteal_ratio(core_level: int = 1) -> float:
	return EARTHSHATTER_BUFF_BASE_LIFESTEAL_RATIO + EARTHSHATTER_BUFF_LIFESTEAL_LEVEL_STEP * float(maxi(core_level - 1, 0))


static func earthshatter_lifesteal_amount(damage: int, core_level: int = 1) -> int:
	if damage <= 0:
		return 0
	return maxi(int(float(damage) * earthshatter_lifesteal_ratio(core_level)), 1)


static func earthshatter_cells(origin: Vector2i, can_reach: Callable = Callable()) -> Array[Vector2i]:
	var cells: Array[Vector2i] = []
	for y in range(-EARTHSHATTER_RADIUS_CELLS, EARTHSHATTER_RADIUS_CELLS + 1):
		for x in range(-EARTHSHATTER_RADIUS_CELLS, EARTHSHATTER_RADIUS_CELLS + 1):
			if absi(x) + absi(y) > EARTHSHATTER_RADIUS_CELLS:
				continue
			var target := origin + Vector2i(x, y)
			if can_reach.is_valid() and not bool(can_reach.call(target)):
				continue
			cells.append(target)
	return cells


static func earthshatter_damage(base_damage: int, core_level: int) -> int:
	var level_bonus := 1.0 + EARTHSHATTER_LEVEL_DAMAGE_STEP * float(maxi(core_level - 1, 0))
	return maxi(roundi(float(maxi(base_damage, 1)) * EARTHSHATTER_BASE_DAMAGE_MULTIPLIER * level_bonus), 1)
