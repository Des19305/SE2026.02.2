class_name ScreenShake
extends RefCounted
## Light camera shake when the Player is hit or something explodes.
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
const PLAYER_HIT_TRAUMA: float = 0.45
const EXPLOSION_TRAUMA: float = 0.8

var _trauma: float = 0.0
var _rng: RandomNumberGenerator


static func shake_rng(run_seed: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + SHAKE_RNG_SALT
	return rng


func _init(rng: RandomNumberGenerator = null) -> void:
	_rng = rng if rng != null else shake_rng(0)


## Adds [param amount] (0..1) of trauma; shakes stack but never exceed 1.0.
func add_trauma(amount: float) -> void:
	_trauma = clampf(_trauma + maxf(amount, 0.0), 0.0, 1.0)


func is_active() -> bool:
	return _trauma > 0.0


func get_trauma() -> float:
	return _trauma


func reset() -> void:
	_trauma = 0.0


## Steps the shake by [param delta] seconds and returns this frame's offset in
## screen pixels (Vector2.ZERO once it has faded out).
func advance(delta: float) -> Vector2:
	if _trauma <= 0.0:
		return Vector2.ZERO
	# Squared so small hits are barely felt and big ones stay punchy.
	var magnitude := MAX_OFFSET_PX * _trauma * _trauma
	var offset := Vector2(_rng.randf_range(-1.0, 1.0), _rng.randf_range(-1.0, 1.0)) * magnitude
	_trauma = maxf(_trauma - DECAY_PER_SEC * maxf(delta, 0.0), 0.0)
	return offset
