class_name HitEffects
extends Node2D
## Fading enemy sprites and dust puffs in world space.
##
## Dust uses a separate RandomNumberGenerator seeded for each floor.

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const HitFlashScript := preload("res://scripts/visuals/hit_flash.gd")

const EFFECTS_RNG_SALT := 5_233_000

const DEATH_FADE_DURATION: float = 0.45
const DEATH_FLASH_DURATION: float = 0.06
const DEATH_DRAG: float = 3.5

const DUST_COUNT: int = 6
const EXPLOSION_DUST_COUNT: int = 14
const DUST_LIFETIME: float = 0.45
const DUST_LIFETIME_JITTER: float = 0.15
const DUST_SPEED_PX: float = 26.0
const DUST_SIZE_PX: float = 3.0
const DUST_COLOR := Color("#c9c1b4")

var _rng: RandomNumberGenerator
var _dust: Array = []
var _ghosts: Array = []


static func effects_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + EFFECTS_RNG_SALT
	return rng


func _init(rng: RandomNumberGenerator = null) -> void:
	z_index = 5
	_rng = rng if rng != null else effects_rng(0)


## Swaps the random stream and drops running effects when a floor loads.
func setup(rng: RandomNumberGenerator) -> void:
	_rng = rng if rng != null else effects_rng(0)
	clear()


func clear() -> void:
	_dust.clear()
	for ghost in _ghosts:
		var sprite: Sprite2D = ghost.get("sprite")
		if is_instance_valid(sprite):
			sprite.queue_free()
	_ghosts.clear()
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
		var sprite := Sprite2D.new()
		sprite.texture = visual["texture"]
		sprite.region_enabled = true
		sprite.region_rect = visual["region"]
		sprite.scale = visual["scale"]
		sprite.flip_h = bool(visual.get("flip_h", false))
		sprite.position = to_local(visual.get("position", world_position))
		sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var flash_material := HitFlashScript.make_material()
		flash_material.set_shader_parameter("flash", 1.0)
		sprite.material = flash_material
		add_child(sprite)
		_ghosts.append({
			"sprite": sprite,
			"age": 0.0,
			"velocity": Vector2(visual.get("velocity", Vector2.ZERO)),
			"angular_velocity": float(visual.get("angular_velocity", 0.0)),
		})
	spawn_dust(world_position)


func get_dust_count() -> int:
	return _dust.size()


func get_ghost_count() -> int:
	return _ghosts.size()


func is_active() -> bool:
	return not (_dust.is_empty() and _ghosts.is_empty())


func _process(delta: float) -> void:
	if is_active():
		advance(HitstopControllerScript.visual_delta(delta))


## Ages every effect by [param delta] seconds and drops the finished ones.
func advance(delta: float) -> void:
	delta = maxf(delta, 0.0)
	for speck in _dust:
		speck["age"] += delta
		speck["position"] += speck["velocity"] * delta
		# Drag: the puff slows as it spreads.
		speck["velocity"] *= maxf(1.0 - 4.0 * delta, 0.0)
	for ghost in _ghosts:
		ghost["age"] += delta
		var sprite: Sprite2D = ghost["sprite"]
		if is_instance_valid(sprite):
			sprite.position += Vector2(ghost["velocity"]) * delta
			ghost["velocity"] = Vector2(ghost["velocity"]) * exp(-DEATH_DRAG * delta)
			sprite.rotation += float(ghost["angular_velocity"]) * delta
			sprite.modulate.a = 1.0 - float(ghost["age"]) / DEATH_FADE_DURATION
			if sprite.material is ShaderMaterial:
				var flash := maxf(1.0 - float(ghost["age"]) / DEATH_FLASH_DURATION, 0.0)
				(sprite.material as ShaderMaterial).set_shader_parameter("flash", flash)
	_dust = _dust.filter(func(d: Dictionary) -> bool: return d["age"] < d["life"])
	var active_ghosts: Array = []
	for ghost in _ghosts:
		if float(ghost["age"]) < DEATH_FADE_DURATION:
			active_ghosts.append(ghost)
		else:
			var sprite: Sprite2D = ghost["sprite"]
			if is_instance_valid(sprite):
				sprite.queue_free()
	_ghosts = active_ghosts
	queue_redraw()


func _draw() -> void:
	for speck in _dust:
		var alpha := 1.0 - float(speck["age"]) / float(speck["life"])
		var side: float = speck["size"]
		var color := DUST_COLOR
		color.a = alpha * 0.8
		draw_rect(Rect2(to_local(speck["position"]) - Vector2.ONE * side * 0.5, Vector2.ONE * side), color)
