class_name RangerSkills
extends RefCounted
## Pure deterministic 60 Hz logic for Ranger-only active skills (`arrow_rain`).
##
## All timing runs on fixed 60 Hz ticks and uses zero global RNG so live runs
## and disk replays produce identical targeting, waves, and damage.

const ARROW_RAIN_ID: StringName = &"arrow_rain"
const WAVES_BY_LEVEL: Dictionary = {
	1: 3,
	2: 4,
	3: 5,
}
const WAVE_INTERVAL_TICKS: int = 12
const ZONE_RADIUS_CELLS: float = 2.0
const ZONE_RADIUS: float = ZONE_RADIUS_CELLS * float(DungeonGrid.CELL_SIZE)
const CAST_RANGE_CELLS: float = 6.0
const CAST_RANGE: float = CAST_RANGE_CELLS * float(DungeonGrid.CELL_SIZE)
const FALLBACK_DISTANCE_CELLS: float = 4.0
const FALLBACK_DISTANCE: float = FALLBACK_DISTANCE_CELLS * float(DungeonGrid.CELL_SIZE)
const BASE_DAMAGE: int = 8


static func waves_for_level(level: int) -> int:
	var clamped_level := clampi(level, 1, 3)
	return int(WAVES_BY_LEVEL.get(clamped_level, 3))


static func compute_wave_damage(player_attack_damage: int, base_attack_damage: int = 10) -> int:
	var effective_damage := maxi(player_attack_damage, 1)
	var base := maxi(base_attack_damage, 1)
	return maxi(roundi(float(BASE_DAMAGE) * float(effective_damage) / float(base)), 1)


static func _is_living_candidate(candidate: Variant, exclude_node: Node = null) -> bool:
	if candidate == null or not is_instance_valid(candidate):
		return false
	if not (candidate is Node2D):
		return false
	var node := candidate as Node
	if node == exclude_node or node.is_queued_for_deletion():
		return false
	if node.process_mode == Node.PROCESS_MODE_DISABLED:
		return false
	if node.has_method("is_dead") and bool(node.is_dead()):
		return false
	if node.has_method("is_alive") and not bool(node.is_alive()):
		return false
	return true


## Picks the nearest living enemy within [param cast_range_px]; falls back to
## placing the zone ahead along [param aim_vector] when no enemy is in range.
static func select_target_center(
	origin: Vector2,
	aim_vector: Vector2,
	candidates: Array,
	cast_range_px: float = CAST_RANGE,
	fallback_distance_px: float = FALLBACK_DISTANCE,
	visibility_checker: Callable = Callable(),
	exclude_node: Node = null
) -> Vector2:
	var best_pos := Vector2.ZERO
	var best_dist: float = INF
	var found := false
	for candidate in candidates:
		if not _is_living_candidate(candidate, exclude_node):
			continue
		var target := candidate as Node2D
		if visibility_checker.is_valid() and not bool(visibility_checker.call(target)):
			continue
		var target_pos := target.global_position
		var dist := origin.distance_to(target_pos)
		if dist > cast_range_px:
			continue
		if not found or dist < best_dist - 0.0001 or (
			is_equal_approx(dist, best_dist)
			and (target_pos.y < best_pos.y or (is_equal_approx(target_pos.y, best_pos.y) and target_pos.x < best_pos.x))
		):
			found = true
			best_dist = dist
			best_pos = target_pos
	if found:
		return best_pos
	var dir := aim_vector.normalized() if not aim_vector.is_zero_approx() else Vector2.DOWN
	return origin + dir * fallback_distance_px


static func create_zone(
	center: Vector2,
	level: int,
	wave_damage: int,
	source_actor: Node = null,
	radius_px: float = ZONE_RADIUS,
	interval_ticks: int = WAVE_INTERVAL_TICKS
) -> Dictionary:
	var total_waves := waves_for_level(level)
	return {
		"skill_id": ARROW_RAIN_ID,
		"center": center,
		"radius_px": maxf(radius_px, 1.0),
		"damage": maxi(wave_damage, 1),
		"level": clampi(level, 1, 3),
		"waves_total": total_waves,
		"waves_remaining": total_waves,
		"waves_fired": 0,
		"interval_ticks": maxi(interval_ticks, 1),
		"ticks_until_next_wave": 0,
		"source_actor": source_actor,
	}


## Steps active Arrow Rain zones by one 60 Hz tick, removing finished zones
## in place and returning wave-impact descriptors for Main to apply damage/VFX.
static func step_zones(zones: Array) -> Array[Dictionary]:
	var wave_hits: Array[Dictionary] = []
	var index := 0
	while index < zones.size():
		var zone: Variant = zones[index]
		if not (zone is Dictionary):
			zones.remove_at(index)
			continue
		var z := zone as Dictionary
		var remaining := int(z.get("waves_remaining", 0))
		if remaining <= 0:
			zones.remove_at(index)
			continue
		var wait_ticks := int(z.get("ticks_until_next_wave", 0))
		if wait_ticks > 0:
			wait_ticks -= 1
			z["ticks_until_next_wave"] = wait_ticks
			if wait_ticks > 0:
				index += 1
				continue
		var fired := int(z.get("waves_fired", 0)) + 1
		z["waves_fired"] = fired
		remaining -= 1
		z["waves_remaining"] = remaining
		z["ticks_until_next_wave"] = int(z.get("interval_ticks", WAVE_INTERVAL_TICKS))
		wave_hits.append({
			"skill_id": ARROW_RAIN_ID,
			"center": z.get("center", Vector2.ZERO),
			"radius_px": float(z.get("radius_px", ZONE_RADIUS)),
			"damage": int(z.get("damage", BASE_DAMAGE)),
			"wave_index": fired,
			"waves_total": int(z.get("waves_total", fired)),
			"source_actor": z.get("source_actor", null),
		})
		if remaining <= 0:
			zones.remove_at(index)
		else:
			index += 1
	return wave_hits


static func is_target_in_zone(
	center: Vector2,
	radius_px: float,
	target: Node,
	grid: DungeonGrid = null,
	renderer: Node2D = null
) -> bool:
	if not _is_living_candidate(target):
		return false
	var hurtbox_radius := 0.0
	if target.has_method("get_hurtbox_radius_px"):
		hurtbox_radius = maxf(float(target.call("get_hurtbox_radius_px")), 0.0)
	if center.distance_to((target as Node2D).global_position) <= radius_px + hurtbox_radius:
		return true
	if grid != null:
		for occupied_cell in Projectile.target_cells(target):
			var cell_world := grid.cell_center(occupied_cell)
			if renderer != null:
				cell_world = renderer.to_global(cell_world)
			if center.distance_to(cell_world) <= radius_px:
				return true
	return false


static func collect_targets_in_zone(
	center: Vector2,
	radius_px: float,
	candidates: Array,
	grid: DungeonGrid = null,
	renderer: Node2D = null,
	exclude_node: Node = null
) -> Array[Node]:
	var victims: Array[Node] = []
	for candidate in candidates:
		if not _is_living_candidate(candidate, exclude_node):
			continue
		var target := candidate as Node
		if victims.has(target):
			continue
		if is_target_in_zone(center, radius_px, target, grid, renderer):
			victims.append(target)
	victims.sort_custom(func(a: Node, b: Node) -> bool:
		var ac: Vector2i = a.get_cell() if a.has_method("get_cell") else Vector2i.ZERO
		var bc: Vector2i = b.get_cell() if b.has_method("get_cell") else Vector2i.ZERO
		if ac == bc:
			return candidates.find(a) < candidates.find(b)
		return ac.y < bc.y or (ac.y == bc.y and ac.x < bc.x)
	)
	return victims
