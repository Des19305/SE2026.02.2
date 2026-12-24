class_name ScreenShake
extends RefCounted
## Camera jitter and directional impulses in screen pixels.
##
## Visual only: it moves the camera offset and never touches gameplay state.
## The jitter comes from its own RandomNumberGenerator (seed + SHAKE_RNG_SALT),
## never from the global randf(), so it cannot disturb any seeded system
## (architecture.md §5.4).

const SHAKE_RNG_SALT := 7_919_000
## Offset in screen pixels at full trauma.
const MAX_OFFSET_PX: float = 5.0
## Trauma lost per second: full trauma fades out in 0.25 s.
const DECAY_PER_SEC: float = 4.0
const PLAYER_HIT_TRAUMA: float = 0.55
const EXPLOSION_TRAUMA: float = 0.8
const SHOT_TRAUMA: float = 0.14
const ENEMY_HIT_TRAUMA: float = 0.32
## Finishers, other heavy blows and kills.
const ENEMY_HEAVY_HIT_TRAUMA: float = 0.48
const SLAM_TRAUMA: float = 0.9
const MAX_KICK_PX: float = 12.0
const REDUCED_MOTION_SCALE: float = 0.15

var _trauma: float = 0.0
var _kick := Vector2.ZERO
var _rng: RandomNumberGenerator
var reduced_motion := false


static func shake_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + SHAKE_RNG_SALT
	return rng


func _init(rng: RandomNumberGenerator = null) -> void:
	_rng = rng if rng != null else shake_rng(0)


## Adds [param amount] (0..1) of trauma; shakes stack but never exceed 1.0.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + maxf(amount, 0.0), 0.0, 1.0)


## Adds a directional impact (0..1). Repeated impacts refresh the strongest
## impulse, so rapid fire and simultaneous projectiles cannot pile up recoil.
func add_impact(direction: Vector2, intensity: float) -> void:
	var strength := clampf(intensity, 0.0, 1.0)
	_trauma = maxf(_trauma, strength)
	var kick := direction.normalized() * MAX_KICK_PX * strength
	if kick.length_squared() >= _kick.length_squared():
		_kick = kick


func is_active() -> bool:
	return _trauma > 0.0 or not _kick.is_zero_approx()


func get_trauma() -> float:
	return _trauma


func reset() -> void:
	_trauma = 0.0
	_kick = Vector2.ZERO


## Steps the shake by [param delta] seconds and returns this frame's offset in
## screen pixels (Vector2.ZERO once it has faded out).
func advance(delta: float) -> Vector2:
	if not is_active():
		return Vector2.ZERO
	# Squared so small hits are barely felt and big ones stay punchy.
	var magnitude := MAX_OFFSET_PX * _trauma * _trauma
	var offset := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * magnitude
	offset += _kick
	_kick = _kick.move_toward(Vector2.ZERO, MAX_KICK_PX * DECAY_PER_SEC * maxf(delta, 0.0))
	_trauma = maxf(_trauma - DECAY_PER_SEC * maxf(delta, 0.0), 0.0)
	return offset * (REDUCED_MOTION_SCALE if reduced_motion else 1.0)
