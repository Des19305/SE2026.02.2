class_name CombatVfx
extends Node2D

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")

## Effects younger than this ignore hitstop: a slash or impact born on the hit
## tick must burst out while the rest of the picture holds. Covers the longest hold.
const HITSTOP_BURST_TIME: float = 0.05
const IMPACT_LIFETIME: float = 0.34
const BURST_LIFETIME: float = 0.8
const PORTAL_LIFETIME: float = 0.7
const EXPLOSION_LIFETIME: float = 1.8
const VICTORY_LIFETIME: float = 2.4
const SLASH_LIFETIME: float = 0.2
const ARROW_RAIN_LIFETIME: float = 0.36
const STEEL_COLOR := Color("#e8f4ff")

const ACID_COLOR := Color("#a5e65a")
const ENERGY_COLOR := Color("#f0c674")
const FIRE_COLOR := Color("#ff704d")
const DUST_COLOR := Color("#b8aa91")
const DARK_SCORCH_COLOR := Color(0.12, 0.08, 0.07, 0.42)

const SLASH_DEFAULT_HALF_ANGLE: float = 1.15
const WIDE_SLASH_LV1_HALF_ANGLE: float = 2.1
const WIDE_SLASH_LV2_HALF_ANGLE: float = PI

var effect_kind: StringName = &"impact"
var direction: Vector2 = Vector2.RIGHT
var effect_scale: float = 1.0
var arc_half_angle: float = SLASH_DEFAULT_HALF_ANGLE
var age: float = 0.0
var lifetime: float = IMPACT_LIFETIME


func _init() -> void:
	z_index = 5


func _ready() -> void:
	add_to_group(&"combat_vfx")


static func spawn(
	parent: Node,
	kind: StringName,
	world_position: Vector2,
	flight_direction: Vector2 = Vector2.RIGHT,
	new_scale: float = 1.0,
	new_arc_half_angle: float = SLASH_DEFAULT_HALF_ANGLE
) -> CombatVfx:
	if parent == null or not is_instance_valid(parent):
		return null
	var effect := CombatVfx.new()
	effect.effect_kind = kind
	effect.direction = flight_direction.normalized() if not flight_direction.is_zero_approx() else Vector2.RIGHT
	effect.effect_scale = maxf(new_scale, 0.1)
	effect.arc_half_angle = clampf(new_arc_half_angle, 0.1, PI)
	effect.lifetime = _lifetime_for(kind)
	if parent is Node2D:
		effect.position = (parent as Node2D).to_local(world_position)
	else:
		effect.position = world_position
	parent.add_child(effect)
	return effect


static func draw_shadow(canvas: CanvasItem, center: Vector2, width: float, height: float) -> void:
	var points := PackedVector2Array()
	for i in 16:
		var angle := TAU * float(i) / 16.0
		points.append(center + Vector2(cos(angle) * width * 0.5, sin(angle) * height * 0.5))
	canvas.draw_colored_polygon(points, Color(0.015, 0.02, 0.025, 0.48))


static func _lifetime_for(kind: StringName) -> float:
	match kind:
		&"phase_portal", &"enemy_spawn", &"phase_burst":
			return PORTAL_LIFETIME
		&"boss_victory":
			return VICTORY_LIFETIME
		&"slash", &"slash_finisher":
			return SLASH_LIFETIME
		&"arrow_rain":
			return ARROW_RAIN_LIFETIME
		&"explosion":
			return EXPLOSION_LIFETIME
		&"slam":
			return BURST_LIFETIME
		&"enemy_death":
			return BURST_LIFETIME
		&"earthshatter":
			return BURST_LIFETIME
		&"acid_impact", &"boss_impact":
			return IMPACT_LIFETIME
		_:
			return IMPACT_LIFETIME


func _process(delta: float) -> void:
	age += delta if age < HITSTOP_BURST_TIME else HitstopControllerScript.visual_delta(delta)
	if age >= lifetime:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var progress := clampf(age / lifetime, 0.0, 1.0)
	match effect_kind:
		&"explosion":
			_draw_explosion(progress)
		&"slam":
			_draw_slam(progress)
		&"phase_portal":
			_draw_portal(progress, ENERGY_COLOR)
		&"enemy_spawn":
			_draw_enemy_spawn(progress)
		&"phase_burst":
			_draw_phase_burst(progress)
		&"boss_victory":
			_draw_boss_victory(progress)
		&"enemy_death":
			_draw_enemy_death(progress)
		&"earthshatter":
			_draw_earthshatter(progress)
		&"crypt_guard_swing":
			_draw_crypt_guard_swing(progress)
		&"lava_orc_swing":
			_draw_lava_orc_swing(progress)
		&"bone_arrow":
			_draw_bone_arrow(progress)
		&"acid_impact":
			_draw_acid_impact(progress)
		&"boss_impact":
			_draw_impact(progress, ENERGY_COLOR)
		&"charge_impact":
			_draw_impact(progress, FIRE_COLOR)
		&"charge_trail":
			_draw_charge_trail(progress)
		&"slash":
			_draw_slash(progress, STEEL_COLOR)
		&"slash_finisher":
			_draw_slash(progress, ENERGY_COLOR)
		&"dash_trail":
			_draw_dash_trail(progress)
		&"arrow_rain":
			_draw_arrow_rain(progress)
		_:
			_draw_impact(progress, DUST_COLOR)


func _draw_explosion(progress: float) -> void:
	var fade := 1.0 - progress
	if progress > 0.72:
		var scorch_alpha := fade * 0.75
		draw_circle(Vector2.ZERO, 17.0 * effect_scale, Color(DARK_SCORCH_COLOR, scorch_alpha))
		_draw_cracks(progress, Color(FIRE_COLOR, fade * 0.65))
	if progress < 0.16:
		draw_circle(Vector2.ZERO, (34.0 * progress + 2.0) * effect_scale, Color(1.0, 0.92, 0.72, 0.8 * (1.0 - progress / 0.16)))
	_draw_ring(progress, 48.0 * effect_scale, Color(FIRE_COLOR, fade * 0.9), 4.0)
	_draw_particles(progress, FIRE_COLOR, 18, 30.0)
	for i in 7:
		var angle := TAU * float(i) / 7.0 + 0.3
		var radius := (9.0 + progress * 24.0) * effect_scale
		var smoke_pos := Vector2.from_angle(angle) * radius
		draw_circle(smoke_pos, (3.0 + progress * 4.0) * effect_scale, Color(DUST_COLOR, fade * 0.45))


func _draw_slam(progress: float) -> void:
	var fade := 1.0 - progress
	_draw_cracks(progress, Color(DUST_COLOR, fade * 0.95))
	_draw_ring(progress, 44.0 * effect_scale, Color(ENERGY_COLOR, fade * 0.8), 3.0)
	_draw_particles(progress, DUST_COLOR, 14, 25.0)


func _draw_earthshatter(progress: float) -> void:
	var fade := 1.0 - progress
	var color := Color("#f0c674")
	_draw_ring(progress, 70.0 * effect_scale, Color(color, fade * 0.9), 3.0)
	_draw_ring(progress, 43.0 * effect_scale, Color("#b87555", fade * 0.75), 2.0)
	_draw_cracks(progress, Color(color, fade))
	_draw_particles(progress, color, 16, 30.0)


func _draw_crypt_guard_swing(progress: float) -> void:
	_draw_slash(progress, Color("#d9d7ee"))
	_draw_ring(progress, 22.0 * effect_scale, Color("#b9b8d5", 1.0 - progress), 2.0)


func _draw_lava_orc_swing(progress: float) -> void:
	_draw_slash(progress, Color("#ff6a28"))
	_draw_ring(progress, 24.0 * effect_scale, Color("#ffaa44", 1.0 - progress), 2.2)


func _draw_bone_arrow(progress: float) -> void:
	var fade := 1.0 - progress
	var shaft := direction * (18.0 + progress * 10.0) * effect_scale
	var side := Vector2(-direction.y, direction.x)
	draw_line(-direction * 10.0 * effect_scale, shaft, Color("#d9f3e8", fade), 2.2)
	draw_line(shaft, shaft - direction * 6.0 * effect_scale + side * 3.0, Color("#d9f3e8", fade), 1.6)
	draw_line(shaft, shaft - direction * 6.0 * effect_scale - side * 3.0, Color("#d9f3e8", fade), 1.6)
	_draw_particles(progress, Color("#85d7d1"), 6, 15.0)


func _draw_portal(progress: float, color: Color) -> void:
	var fade := 1.0 - progress
	var radius := (10.0 + sin(progress * PI) * 13.0) * effect_scale
	draw_arc(Vector2.ZERO, radius, 0.0, TAU, 28, Color(color, fade * 0.95), 2.5)
	draw_arc(Vector2.ZERO, radius * 0.62, progress * TAU, progress * TAU + TAU, 24, Color(1.0, 0.9, 0.6, fade * 0.75), 1.5)
	for i in 8:
		var angle := TAU * float(i) / 8.0 + progress * 1.2
		var point := Vector2.from_angle(angle) * radius
		draw_line(point * 0.72, point, Color(color, fade * 0.9), 1.8)
	_draw_particles(progress, color, 8, 17.0)


func _draw_enemy_spawn(progress: float) -> void:
	var kind_index := clampi(roundi(effect_scale) - 1, 0, 8)
	match kind_index:
		1:
			_draw_portal(progress, Color("#d8a6ff"))
		2:
			var fade := 1.0 - progress
			for i in 6:
				var angle := TAU * float(i) / 6.0
				var slash_dir := Vector2.from_angle(angle)
				draw_line(
					slash_dir * (4.0 + progress * 5.0),
					slash_dir * (13.0 + progress * 10.0),
					Color(ENERGY_COLOR, fade),
					2.0
				)
			_draw_particles(progress, ENERGY_COLOR, 8, 18.0)
		3:
			_draw_acid_impact(progress)
			for i in 4:
				var angle := TAU * float(i) / 4.0 + progress
				var bubble := Vector2.from_angle(angle) * (4.0 + progress * 10.0)
				draw_circle(bubble, 2.0 * (1.0 - progress * 0.4), Color(0.82, 1.0, 0.5, 1.0 - progress))
		4:
			_draw_ring(progress, 29.0, Color(FIRE_COLOR, 1.0 - progress), 3.0)
			_draw_particles(progress, FIRE_COLOR, 10, 19.0)
		5:
			_draw_ring(progress, 28.0, Color("#b9b8d5", 1.0 - progress), 3.0)
			_draw_particles(progress, Color("#d9d7ee"), 10, 18.0)
		6:
			_draw_ring(progress, 25.0, Color("#85d7d1", 1.0 - progress), 2.5)
			_draw_bone_arrow(progress)
		7:
			_draw_portal(progress, Color("#ff7a28"))
		8:
			_draw_ring(progress, 30.0, Color("#ff5b36", 1.0 - progress), 3.0)
			_draw_particles(progress, Color("#ffaa44"), 10, 19.0)
		_:
			_draw_portal(progress, DUST_COLOR)


func _draw_phase_burst(progress: float) -> void:
	var fade := 1.0 - progress
	_draw_ring(progress, 58.0 * effect_scale, Color(ENERGY_COLOR, fade), 4.0)
	_draw_ring(progress, 35.0 * effect_scale, Color(FIRE_COLOR, fade * 0.8), 2.0)
	_draw_particles(progress, ENERGY_COLOR, 20, 33.0)


func _draw_boss_victory(progress: float) -> void:
	var fade := 1.0 - progress
	for ring in 3:
		var stagger := fposmod(progress - float(ring) * 0.12, 1.0)
		_draw_ring(stagger, (52.0 + float(ring) * 13.0) * effect_scale,
			Color(ENERGY_COLOR if ring == 0 else FIRE_COLOR, fade * (1.0 - float(ring) * 0.16)), 3.2)
	_draw_cracks(minf(progress * 1.8, 1.0), Color(ENERGY_COLOR, fade * 0.65))
	_draw_particles(progress, ENERGY_COLOR, 24, 46.0)
	for i in 10:
		var angle := TAU * float(i) / 10.0 - progress * 0.35
		var direction := Vector2.from_angle(angle)
		var start := direction * (8.0 + progress * 16.0)
		var end := direction * (22.0 + progress * 36.0)
		draw_line(start, end, Color(1.0, 0.92, 0.58, fade * 0.8), 2.2 * effect_scale)
	if progress < 0.12:
		draw_circle(Vector2.ZERO, 42.0 * progress * effect_scale, Color(1.0, 0.96, 0.78, (1.0 - progress / 0.12) * 0.8))


func _draw_enemy_death(progress: float) -> void:
	var kind_index := clampi(roundi(effect_scale) - 1, 0, 8)
	var fade := 1.0 - progress
	match kind_index:
		1:
			_draw_particles(progress, Color("#d8a6ff"), 12, 21.0)
			for i in 4:
				var angle := TAU * float(i) / 4.0 + progress
				var start := Vector2.from_angle(angle) * 4.0
				draw_line(start, start + Vector2.from_angle(angle + 0.7) * (9.0 + progress * 12.0),
					Color("#e9b9ff", fade), 2.0)
		2:
			for i in 5:
				var direction := Vector2.from_angle(TAU * float(i) / 5.0)
				draw_line(direction * 2.0, direction * (8.0 + progress * 16.0),
					Color(ENERGY_COLOR, fade), 2.0)
			_draw_particles(progress, ENERGY_COLOR, 8, 24.0)
		3:
			_draw_acid_impact(progress)
		4:
			_draw_explosion(progress)
		5:
			_draw_cracks(progress, Color("#c8c7d9", fade))
			_draw_particles(progress, Color("#b9b8d5"), 12, 22.0)
		6:
			_draw_particles(progress, Color("#9dd8d2"), 12, 22.0)
			_draw_bone_arrow(progress)
		7:
			_draw_ring(progress, 24.0, Color("#ff7a28", fade), 2.5)
			_draw_particles(progress, Color("#ffaa44"), 12, 22.0)
		8:
			_draw_cracks(progress, Color("#ff6a28", fade))
			_draw_particles(progress, Color("#ff5b36"), 14, 24.0)
		_:
			_draw_particles(progress, DUST_COLOR, 9, 18.0)


func _draw_acid_impact(progress: float) -> void:
	var fade := 1.0 - progress
	var radius := (3.0 + progress * 14.0) * effect_scale
	var perpendicular := Vector2(-direction.y, direction.x)
	var points := PackedVector2Array()
	for i in 12:
		var angle := TAU * float(i) / 12.0
		var wobble := 0.72 + 0.28 * sin(float(i) * 2.7 + 0.8)
		points.append(Vector2.from_angle(angle) * radius * wobble)
	draw_colored_polygon(points, Color(ACID_COLOR, fade * 0.8))
	draw_line(-direction * radius * 0.45, direction * radius * 0.9,
		Color(0.9, 1.0, 0.58, fade), 2.0 * effect_scale)
	draw_line(direction * radius * 0.35 - perpendicular * 4.0,
		direction * radius * 0.65 + perpendicular * 4.0,
		Color(ACID_COLOR, fade * 0.9), 1.3 * effect_scale)
	_draw_particles(progress, ACID_COLOR, 9, 20.0)


func _draw_impact(progress: float, color: Color) -> void:
	var fade := 1.0 - progress
	var perpendicular := Vector2(-direction.y, direction.x)
	_draw_ring(progress, 24.0 * effect_scale, Color(color, fade * 0.9), 2.5)
	_draw_particles(progress, color, 8, 19.0)
	draw_line(-direction * 4.0, direction * (13.0 + progress * 5.0) * effect_scale,
		Color(1.0, 0.98, 0.78, fade), 2.8 * effect_scale)
	for side in [-1.0, 1.0]:
		draw_line(direction * 3.0, direction * 7.0 + perpendicular * side * 6.0,
			Color(color, fade), 1.6 * effect_scale)
	for i in 4:
		var angle := TAU * float(i) / 4.0 + 0.4
		var ray_dir := Vector2.from_angle(angle)
		draw_line(ray_dir * (3.0 + progress * 5.0), ray_dir * (9.0 + progress * 10.0) * effect_scale, Color(1.0, 0.95, 0.76, fade), 2.0)


func _draw_charge_trail(progress: float) -> void:
	var fade := 1.0 - progress
	var perpendicular := Vector2(-direction.y, direction.x)
	for i in 4:
		var offset := -direction * (float(i) * 5.0 + progress * 10.0) * effect_scale
		var spread := perpendicular * (float(i) - 1.5) * 3.0 * effect_scale
		draw_line(offset + spread, offset + spread - direction * 11.0 * effect_scale, Color(ENERGY_COLOR, fade * 0.62), 2.0)


## Crescent (or full 360° ring at PI) that sweeps across the cells of a melee swing.
func _draw_slash(progress: float, color: Color) -> void:
	var fade := 1.0 - progress * progress
	var middle := direction.angle()
	var is_full_ring := arc_half_angle >= PI - 0.001
	var start := middle - arc_half_angle
	var tip := slash_tip_angle(direction, progress, arc_half_angle)
	var outer := PackedVector2Array()
	var inner := PackedVector2Array()
	var steps := 24 if is_full_ring else 14
	var radius := 40.0 * effect_scale
	for i in steps + 1:
		var ratio := float(i) / float(steps)
		var angle := lerpf(start, tip, ratio)
		var ray := Vector2.from_angle(angle)
		var width_mod := 10.0 + 3.0 * sin(ratio * PI) if is_full_ring else 13.0 * sin(ratio * PI) + 0.5
		outer.append(ray * radius)
		inner.append(ray * (radius - width_mod * effect_scale))
	inner.reverse()
	draw_colored_polygon(outer + inner, Color(color, fade * 0.75))
	inner.reverse()
	draw_polyline(outer, Color(1.0, 1.0, 1.0, fade), 2.0, true)


static func slash_tip_angle(slash_direction: Vector2, progress: float, half_angle: float = SLASH_DEFAULT_HALF_ANGLE) -> float:
	var middle := slash_direction.angle()
	var clamped_half := clampf(half_angle, 0.1, PI)
	if clamped_half >= PI - 0.001:
		return lerpf(middle - clamped_half, middle + clamped_half, minf(progress * 2.2, 1.0))
	return lerpf(middle, middle + clamped_half, minf(progress * 2.2, 1.0))


## Directional motion streak left behind along a dash path.
func _draw_dash_trail(progress: float) -> void:
	var fade := 1.0 - progress * progress
	var side := Vector2(-direction.y, direction.x)
	# Outer crisp wind streaks aligned to the dash direction.
	for i in 5:
		var lane := side * (float(i) - 2.0) * 5.5
		var tail := (30.0 + float(i % 2) * 16.0) * (1.0 - progress * 0.65) * effect_scale
		var head := direction * (6.0 * (1.0 - progress)) * effect_scale
		var alpha := (0.72 if i == 2 else 0.48) * fade
		draw_line(lane + head, lane - direction * tail, Color(0.62, 0.9, 1.0, alpha), 2.4 if i == 2 else 1.6)
	# Subtle center streak and tapered chevrons for speed readability.
	var core_len := 26.0 * (1.0 - progress * 0.45) * effect_scale
	draw_line(direction * 4.0 * effect_scale, -direction * core_len, Color(0.92, 0.98, 1.0, fade * 0.8), 1.8)
	for j in 2:
		var tip := direction * (2.0 - float(j) * 12.0 - progress * 6.0) * effect_scale
		var wing := 8.5 * (1.0 - float(j) * 0.2) * effect_scale
		draw_line(tip - direction * 6.0 * effect_scale + side * wing, tip, Color(0.76, 0.94, 1.0, fade * (0.65 - float(j) * 0.2)), 1.6)
		draw_line(tip - direction * 6.0 * effect_scale - side * wing, tip, Color(0.76, 0.94, 1.0, fade * (0.65 - float(j) * 0.2)), 1.6)


func _draw_arrow_rain(progress: float) -> void:
	var fade := 1.0 - progress
	var radius_px := float(DungeonGrid.CELL_SIZE) * effect_scale
	# Phase 1: ground telegraph ring + soft sky-tint fill.
	var ring_radius := radius_px * (0.85 + 0.15 * minf(progress * 2.5, 1.0))
	draw_circle(Vector2.ZERO, radius_px * 0.92, Color(0.45, 0.82, 1.0, fade * 0.12))
	draw_arc(Vector2.ZERO, ring_radius, 0.0, TAU, 36, Color(0.55, 0.88, 1.0, fade * 0.75), 2.0, true)
	draw_arc(Vector2.ZERO, radius_px * 0.52 * progress, 0.0, TAU, 28, Color(ENERGY_COLOR, fade * 0.45), 1.4, true)
	# Phase 2 & 3: diagonal falling arrows -> subtle impact dust.
	var fall_offset := Vector2(18.0, -54.0)
	var arrow_dir := (-fall_offset).normalized()
	for i in 7:
		var angle := TAU * float(i) / 7.0 + 0.35
		var dist_ratio := 0.20 + 0.56 * (float((i * 3) % 5) / 4.0)
		var landing := Vector2.from_angle(angle) * (radius_px * dist_ratio)
		var local_t := clampf((progress - float(i % 3) * 0.08) / 0.62, 0.0, 1.0)
		if local_t > 0.0 and local_t < 0.85:
			var tip := landing + fall_offset * (1.0 - local_t)
			var tail := tip - arrow_dir * 13.0
			var arrow_alpha := clampf((1.0 - local_t * 0.6) * fade * 1.4, 0.0, 0.95)
			draw_line(tail, tip, Color(0.76, 0.93, 1.0, arrow_alpha), 2.0, true)
			draw_circle(tip, 1.6, Color(1.0, 0.96, 0.82, arrow_alpha))
		if local_t >= 0.62:
			var impact_t := clampf((local_t - 0.62) / 0.38, 0.0, 1.0)
			var dust_alpha := (1.0 - impact_t) * fade * 0.85
			draw_circle(landing, 2.2 + impact_t * 4.5, Color(DUST_COLOR, dust_alpha * 0.65))
			draw_arc(landing, 2.5 + impact_t * 7.5, 0.0, TAU, 14, Color(STEEL_COLOR, dust_alpha * 0.85), 1.2, true)


func _draw_cracks(progress: float, color: Color) -> void:
	var max_length := 31.0 * progress * effect_scale
	for i in 8:
		var angle := TAU * float(i) / 8.0 + 0.17
		var ray := Vector2.from_angle(angle)
		var bend := Vector2(-ray.y, ray.x) * (4.0 if i % 2 == 0 else -4.0) * effect_scale
		var start := ray * 3.0 * effect_scale
		var joint := ray * max_length * 0.55 + bend
		var end := ray * max_length
		draw_line(start, joint, color, 2.0)
		draw_line(joint, end, color, 1.5)
		if i % 2 == 0:
			draw_line(joint, joint + bend * 0.8 + ray * 4.0 * effect_scale, color, 1.0)


func _draw_ring(progress: float, max_radius: float, color: Color, width: float) -> void:
	draw_arc(Vector2.ZERO, max_radius * progress, 0.0, TAU, 36, color, width * effect_scale, true)


func _draw_particles(progress: float, color: Color, count: int, speed: float) -> void:
	var fade := 1.0 - progress
	for i in count:
		var angle := TAU * float(i) / float(count) + float(i % 3) * 0.19
		var distance := (4.0 + speed * progress * (0.65 + float(i % 4) * 0.12)) * effect_scale
		var point := Vector2.from_angle(angle) * distance
		var size := (1.4 + float(i % 3) * 0.7) * effect_scale
		draw_circle(point, size, Color(color, fade * 0.9))
