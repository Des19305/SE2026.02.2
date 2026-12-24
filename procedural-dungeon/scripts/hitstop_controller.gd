class_name HitstopController
extends RefCounted
## Deterministic fixed-tick hitstop controller and input buffer (Issue #130).
##
## Freezes gameplay simulation for a short number of 60 Hz fixed ticks on
## combat impacts without stacking additively on rapid multi-hits, while
## buffering player inputs pressed during frozen ticks so they execute on the
## first unfrozen tick.

const FIXED_TICK_HZ: int = 60
const NORMAL_HIT_DURATION_SECONDS: float = 2.0 / float(FIXED_TICK_HZ)
const HEAVY_HIT_DURATION_SECONDS: float = 3.0 / float(FIXED_TICK_HZ)
const NORMAL_HIT_TICKS: int = 2
const HEAVY_HIT_TICKS: int = 3
const MAX_HITSTOP_TICKS: int = HEAVY_HIT_TICKS
const HEAVY_HIT_DAMAGE_THRESHOLD: int = 20

## Share of the current rendered frame that lies outside the hitstop (0..1).
## Main sets it once per frame; combat visuals multiply their delta by it so the
## whole picture holds still together. Visual only, never read by gameplay.
static var visual_scale: float = 1.0

var _remaining_ticks: int = 0
var _buffered_movement: Vector2i = Vector2i.ZERO
var _buffered_attack: bool = false
var _buffered_dash: bool = false
var _buffered_aim_dir: Vector2i = Vector2i.ZERO
var _has_buffered_aim_input: bool = false
var _buffered_aim_input: Variant = null
var _buffered_skills: Array[StringName] = []


## Converts a wall-clock hitstop duration in seconds to deterministic fixed ticks.
static func duration_to_ticks(duration_seconds: float, tick_hz: int = FIXED_TICK_HZ) -> int:
	if duration_seconds <= 0.0 or tick_hz <= 0:
		return 0
	return clampi(int(round(duration_seconds * float(tick_hz))), 1, MAX_HITSTOP_TICKS)


## Render time a combat visual may advance this frame: [code]delta[/code] outside a
## hitstop, 0 while the picture is held.
static func visual_delta(delta: float) -> float:
	return delta * visual_scale


## True when the whole rendered frame lies inside a hitstop.
static func is_picture_held() -> bool:
	return visual_scale <= 0.0


## Triggers hitstop for [param ticks] fixed ticks without additive stacking.
func trigger_ticks(ticks: int) -> int:
	if ticks <= 0:
		return _remaining_ticks
	var clamped_ticks: int = mini(ticks, MAX_HITSTOP_TICKS)
	_remaining_ticks = maxi(_remaining_ticks, clamped_ticks)
	return _remaining_ticks


## Triggers hitstop from a duration in seconds, quantized to fixed ticks.
func trigger_duration(duration_seconds: float) -> int:
	return trigger_ticks(duration_to_ticks(duration_seconds))


## Triggers a normal (2 ticks) or heavy/kill (3 ticks) hitstop.
func trigger_hit(heavy: bool = false) -> int:
	return trigger_ticks(HEAVY_HIT_TICKS if heavy else NORMAL_HIT_TICKS)


## Triggers hitstop from damage amount and whether the hit killed the target.
func trigger_hit_from_damage(amount: int, is_kill: bool = false) -> int:
	if amount <= 0 and not is_kill:
		return _remaining_ticks
	var is_heavy: bool = is_kill or amount >= HEAVY_HIT_DAMAGE_THRESHOLD
	return trigger_hit(is_heavy)


func is_active() -> bool:
	return _remaining_ticks > 0


func get_remaining_ticks() -> int:
	return _remaining_ticks


## Advances hitstop by one fixed tick. Returns true if a freeze tick was consumed.
func step_tick() -> bool:
	if _remaining_ticks <= 0:
		return false
	_remaining_ticks -= 1
	return true


## Captures inputs pressed during a frozen tick so they are not lost.
func buffer_input(
	movement: Vector2i,
	attack_pressed: bool,
	dash_pressed: bool,
	aim_dir: Vector2i = Vector2i.ZERO,
	aim_input: Variant = null,
	skills_pressed: Array = []
) -> void:
	if movement != Vector2i.ZERO:
		_buffered_movement = movement
	if attack_pressed:
		_buffered_attack = true
	if dash_pressed:
		_buffered_dash = true
	if aim_dir != Vector2i.ZERO:
		_buffered_aim_dir = aim_dir
	if aim_input != null:
		_has_buffered_aim_input = true
		_buffered_aim_input = aim_input
	for skill_id in skills_pressed:
		var sn := StringName(skill_id)
		if sn != &"" and not _buffered_skills.has(sn):
			_buffered_skills.append(sn)


func has_buffered_input() -> bool:
	return (
		_buffered_movement != Vector2i.ZERO
		or _buffered_attack
		or _buffered_dash
		or _buffered_aim_dir != Vector2i.ZERO
		or _has_buffered_aim_input
		or not _buffered_skills.is_empty()
	)


## Returns and clears any inputs buffered during hitstop.
func consume_buffered_input() -> Dictionary:
	var result := {
		"movement": _buffered_movement,
		"attack": _buffered_attack,
		"dash": _buffered_dash,
		"aim_dir": _buffered_aim_dir,
		"has_aim_input": _has_buffered_aim_input,
		"aim_input": _buffered_aim_input,
		"skills": _buffered_skills.duplicate(),
	}
	clear_buffer()
	return result


func clear_buffer() -> void:
	_buffered_movement = Vector2i.ZERO
	_buffered_attack = false
	_buffered_dash = false
	_buffered_aim_dir = Vector2i.ZERO
	_has_buffered_aim_input = false
	_buffered_aim_input = null
	_buffered_skills.clear()


func reset() -> void:
	_remaining_ticks = 0
	clear_buffer()
