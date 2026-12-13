class_name HitEffects
extends Node2D
## Short-lived world-space effects for combat: floating damage numbers, the
## fading ghost of a defeated enemy and dust puffs.
##
## Visual only: nothing here is read by gameplay. Every random choice (drift,
## dust direction, size) comes from this node's own RandomNumberGenerator
## (seed + EFFECTS_RNG_SALT), never from the global randf(), so effects cannot
## disturb any seeded system or a replay (architecture.md §5.4).
## Add it as a child of the DungeonRenderer so it shares the world space.

const EFFECTS_RNG_SALT := 5_233_000

const NUMBER_DURATION: float = 0.6
const NUMBER_RISE_PX: float = 22.0
const NUMBER_DRIFT_PX: float = 6.0
const NUMBER_FONT_SIZE: int = 12
const NUMBER_COLOR := Color("#ffe27a")
const NUMBER_OUTLINE_COLOR := Color(0.1, 0.07, 0.07, 1.0)

const DEATH_FADE_DURATION: float = 0.45

const DUST_COUNT: int = 6
const EXPLOSION_DUST_COUNT: int = 14
const DUST_LIFETIME: float = 0.45
const DUST_LIFETIME_JITTER: float = 0.15
const DUST_SPEED_PX: float = 26.0
const DUST_SIZE_PX: float = 3.0
const DUST_COLOR := Color("#c9c1b4")

var _rng: RandomNumberGenerator
var _numbers: Array = []
var _dust: Array = []
var _ghosts: Array = []


static func effects_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + EFFECTS_RNG_SALT
	return rng


func _init(rng: RandomNumberGenerator = null) -> void:
	z_index = 5
	_rng = rng if rng != null else effects_rng(0)


## Swaps the random stream (a new run reseeds it) and drops running effects.
func setup(rng: RandomNumberGenerator) -> void:
	_rng = rng if rng != null else effects_rng(0)
	clear()


func clear() -> void:
	_numbers.clear()
	_dust.clear()
	_ghosts.clear()
	queue_redraw()


## A number that floats up from [param world_position] and fades out.
func spawn_damage_number(world_position: Vector2, amount: int, color: Color = NUMBER_COLOR) -> void:
	_numbers.append({
		"position": world_position + Vector2(_rng.randf_range(-NUMBER_DRIFT_PX, NUMBER_DRIFT_PX), 0.0),
		"text": str(amount),
		"color": color,
		"age": 0.0,
	})
	queue_redraw()


## A burst of [param count] dust specks flying out of [param world_position].
func spawn_dust(world_position: Vector2, count: int = DUST_COUNT) -> void:
	for i in count:
		var direction := Vector2.from_angle(_rng.randf_range(0.0, TAU))
		var speed := _rng.randf_range(0.4, 1.0) * DUST_SPEED_PX
		_dust.append({
			"position": world_position + direction * 2.0,
			"velocity": direction * speed,
			"size": _rng.randf_range(0.6, 1.0) * DUST_SIZE_PX,
			"life": DUST_LIFETIME + _rng.randf_range(0.0, DUST_LIFETIME_JITTER),
			"age": 0.0,
		})
	queue_redraw()


## A defeated enemy: its last frame fades out in place with a puff of dust.
## [param visual] comes from Enemy.get_death_visual(); empty means nothing to fade.
func spawn_death(world_position: Vector2, visual: Dictionary) -> void:
	if not visual.is_empty():
		var ghost := visual.duplicate()
		ghost["age"] = 0.0
		_ghosts.append(ghost)
	spawn_dust(world_position)


func get_number_count() -> int:
	return _numbers.size()


func get_dust_count() -> int:
	return _dust.size()


func get_ghost_count() -> int:
	return _ghosts.size()


func is_active() -> bool:
	return not (_numbers.is_empty() and _dust.is_empty() and _ghosts.is_empty())


func _process(delta: float) -> void:
	if is_active():
		advance(delta)


## Ages every effect by [param delta] seconds and drops the finished ones.
func advance(delta: float) -> void:
	delta = maxf(delta, 0.0)
	for number in _numbers:
		number["age"] += delta
	for speck in _dust:
		speck["age"] += delta
		speck["position"] += speck["velocity"] * delta
		# Drag: the puff slows as it spreads.
		speck["velocity"] *= maxf(1.0 - 4.0 * delta, 0.0)
	for ghost in _ghosts:
		ghost["age"] += delta
	_numbers = _numbers.filter(func(n: Dictionary) -> bool: return n["age"] < NUMBER_DURATION)
	_dust = _dust.filter(func(d: Dictionary) -> bool: return d["age"] < d["life"])
	_ghosts = _ghosts.filter(func(g: Dictionary) -> bool: return g["age"] < DEATH_FADE_DURATION)
	queue_redraw()


func _draw() -> void:
	for ghost in _ghosts:
		var texture: Texture2D = ghost["texture"]
		var region: Rect2 = ghost["region"]
		var size: Vector2 = region.size * ghost["scale"]
		var alpha := 1.0 - float(ghost["age"]) / DEATH_FADE_DURATION
		var rect := Rect2(to_local(ghost["position"]) - size * 0.5, size)
		# A negative width mirrors the region (flip_h).
		if ghost["flip_h"]:
			rect = Rect2(rect.position + Vector2(size.x, 0.0), Vector2(-size.x, size.y))
		draw_texture_rect_region(texture, rect, region, Color(1.0, 1.0, 1.0, alpha))
	for speck in _dust:
		var alpha := 1.0 - float(speck["age"]) / float(speck["life"])
		var side: float = speck["size"]
		var color := DUST_COLOR
		color.a = alpha * 0.8
		draw_rect(Rect2(to_local(speck["position"]) - Vector2.ONE * side * 0.5, Vector2.ONE * side), color)
	var font := ThemeDB.fallback_font
	for number in _numbers:
		var progress := float(number["age"]) / NUMBER_DURATION
		var at: Vector2 = to_local(number["position"]) - Vector2(0.0, NUMBER_RISE_PX * progress)
		var color: Color = number["color"]
		color.a = 1.0 - progress * progress
		var outline := NUMBER_OUTLINE_COLOR
		outline.a = color.a
		var text: String = number["text"]
		var text_width := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_FONT_SIZE).x
		at.x -= text_width * 0.5
		font.draw_string_outline(get_canvas_item(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_FONT_SIZE, 3, outline)
		font.draw_string(get_canvas_item(), at, text, HORIZONTAL_ALIGNMENT_LEFT, -1, NUMBER_FONT_SIZE, color)
