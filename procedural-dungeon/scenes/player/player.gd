class_name Player
extends Node2D
## Grid-based player movement with wall collision.
## Add the player as a child of the DungeonRenderer so both share the same local space.

signal moved(cell: Vector2i)
signal health_changed(current_hp: int, max_hp: int)
signal max_hp_changed(max_hp: int)
signal combat_state_changed(is_in_combat: bool)
signal died(source: Node)
signal attack_triggered(direction: Vector2i)

const MOVE_INTERVAL: float = 0.12  # seconds between steps while a key is held
const ATTACK_INTERVAL: float = 0.35  # seconds between attacks
const ATTACK_FLASH_DURATION: float = 0.15  # seconds to highlight attacked cell
const BASE_ATTACK_DAMAGE: int = 10
const ATTACK_RANGE: int = 1
const BODY_COLOR := Color("#ebcb8b")
const ATTACK_FLASH_COLOR := Color(1.0, 0.35, 0.25, 0.55)
const _INITIAL_MAX_HP := 100

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var facing_direction: Vector2i = Vector2i.DOWN
var _cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_flash_timer: float = 0.0
var _attack_flash_dir: Vector2i = Vector2i.ZERO
var _current_hp: int = _INITIAL_MAX_HP
var _max_hp: int = _INITIAL_MAX_HP
var _max_hp_effects: Dictionary = {}
var _in_combat: bool = false
var _is_dead: bool = false
var _combat_manager: Node = null
var _attack_target_provider: Callable = Callable()
var _movement_slow_sources: Dictionary = {}


func get_current_hp() -> int:
	return _current_hp


func get_max_hp() -> int:
	return _max_hp


func start_combat() -> void:
	if _in_combat:
		return
	_in_combat = true
	combat_state_changed.emit(true)


func end_combat() -> void:
	if not _in_combat:
		return
	_in_combat = false
	combat_state_changed.emit(false)


func is_in_combat() -> bool:
	return _in_combat


func is_alive() -> bool:
	return not _is_dead and _current_hp > 0


func set_movement_speed_multiplier(source_id: String, value: float) -> Dictionary:
	if source_id.is_empty():
		return {"ok": false, "error": "source_id is empty", "speed_multiplier": get_movement_speed_multiplier()}
	if value <= 0.0 or value > 1.0:
		return {"ok": false, "error": "speed multiplier must be greater than 0 and at most 1", "speed_multiplier": get_movement_speed_multiplier()}
	_movement_slow_sources[source_id] = value
	return {"ok": true, "error": "", "speed_multiplier": get_movement_speed_multiplier()}


func clear_movement_slow(source_id: String) -> Dictionary:
	if source_id.is_empty():
		return {"ok": false, "error": "source_id is empty", "speed_multiplier": get_movement_speed_multiplier()}
	_movement_slow_sources.erase(source_id)
	return {"ok": true, "error": "", "speed_multiplier": get_movement_speed_multiplier()}


func get_movement_speed_multiplier() -> float:
	var speed_multiplier: float = 1.0
	for value in _movement_slow_sources.values():
		speed_multiplier = minf(speed_multiplier, float(value))
	return speed_multiplier


func get_attack_damage() -> int:
	return BASE_ATTACK_DAMAGE


func get_attack_range() -> int:
	return ATTACK_RANGE


func get_attack_cooldown() -> float:
	return _attack_cooldown


func can_attack() -> bool:
	return is_alive() and _attack_cooldown <= 0.0


func set_facing_direction(direction: Vector2i) -> bool:
	if absi(direction.x) + absi(direction.y) != 1:
		return false
	facing_direction = direction
	return true


func setup_combat(
	combat_manager: Node,
	target_provider: Callable = Callable()
) -> void:
	_combat_manager = combat_manager
	_attack_target_provider = target_provider


## Applies damage to the player, clamping HP at 0 and emitting died once on defeat.
## Returns {"ok": bool, "hp": int, "defeated": bool, "error": String}.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	if amount <= 0:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Damage amount must be positive",
		}
	if _is_dead or _current_hp <= 0:
		return {
			"ok": false,
			"hp": 0,
			"defeated": true,
			"error": "Player is already defeated",
		}

	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	if _current_hp == 0:
		_is_dead = true
		died.emit(source)

	return {
		"ok": true,
		"hp": _current_hp,
		"defeated": _is_dead,
		"error": "",
	}


func heal(amount: int) -> Dictionary:
	if not is_alive():
		return {"ok": false, "error": "Cannot heal a defeated player"}
	if amount <= 0:
		return {"ok": false, "error": "Healing amount must be positive"}

	var healing_applied: int = min(amount, _max_hp - _current_hp)
	if healing_applied <= 0:
		return {"ok": false, "error": "Healing would not increase Current HP"}

	_current_hp += healing_applied
	health_changed.emit(_current_hp, _max_hp)
	return {"ok": true, "error": ""}


func set_max_hp_effects(effects_by_source: Dictionary) -> Dictionary:
	var validation: Dictionary = validate_max_hp_effects(effects_by_source)
	if not validation["ok"]:
		return validation

	var validated_effects: Dictionary = {}
	for source_id in effects_by_source:
		var effect: Variant = effects_by_source[source_id]
		validated_effects[source_id] = effect.duplicate()

	var previous_effects := _max_hp_effects.duplicate(true)
	var previous_current_hp := _current_hp
	var previous_max_hp := _max_hp
	var newly_added_current_hp := _get_new_current_hp_contribution(
		previous_effects,
		validated_effects
	)

	_max_hp_effects = validated_effects
	_max_hp = _INITIAL_MAX_HP + _get_max_hp_modifier(_max_hp_effects)
	_current_hp = min(_current_hp + newly_added_current_hp, _max_hp)

	if _max_hp != previous_max_hp:
		max_hp_changed.emit(_max_hp)
	if _current_hp != previous_current_hp:
		health_changed.emit(_current_hp, _max_hp)
	return {"ok": true, "error": ""}


func validate_max_hp_effects(effects_by_source: Dictionary) -> Dictionary:
	for source_id in effects_by_source:
		if typeof(source_id) != TYPE_STRING or source_id.is_empty():
			return {"ok": false, "error": "invalid_effect"}
		if not _is_valid_max_hp_effect(effects_by_source[source_id]):
			return {"ok": false, "error": "invalid_effect"}
	return {"ok": true, "error": ""}


func reset_hp(defer_signals: bool = false) -> Dictionary:
	end_combat()
	_movement_slow_sources.clear()
	var previous_current_hp := _current_hp
	var previous_max_hp := _max_hp
	_max_hp_effects.clear()
	_max_hp = _INITIAL_MAX_HP
	_current_hp = _INITIAL_MAX_HP
	_is_dead = false
	_attack_cooldown = 0.0
	_attack_flash_timer = 0.0
	_attack_flash_dir = Vector2i.ZERO
	queue_redraw()

	var current_hp_changed := _current_hp != previous_current_hp
	var max_value_changed := _max_hp != previous_max_hp
	if defer_signals and (current_hp_changed or max_value_changed):
		call_deferred(
			"_publish_reset_hp_signals",
			current_hp_changed,
			max_value_changed
		)
	else:
		_publish_reset_hp_signals(current_hp_changed, max_value_changed)
	return {"ok": true, "error": ""}


func _publish_reset_hp_signals(
	current_hp_changed: bool,
	max_value_changed: bool
) -> void:
	if max_value_changed:
		max_hp_changed.emit(_max_hp)
	if current_hp_changed:
		health_changed.emit(_current_hp, _max_hp)


func _is_valid_max_hp_effect(effect: Variant) -> bool:
	if not (effect is Dictionary):
		return false
	if effect.keys().size() != 5:
		return false
	if (
		effect.get("type") != "stat"
		or effect.get("stat") != "max_hp"
		or effect.get("operation") != "add"
	):
		return false

	var value: Variant = effect.get("value")
	if typeof(value) != TYPE_INT or value <= 0:
		return false

	var hp_behavior: Variant = effect.get("hp_behavior")
	return (
		hp_behavior == "increase_max_only"
		or hp_behavior == "increase_max_and_current"
	)


func _get_max_hp_modifier(effects_by_source: Dictionary) -> int:
	var modifier := 0
	for effect in effects_by_source.values():
		modifier += effect["value"]
	return modifier


func _get_new_current_hp_contribution(
	previous_effects_by_source: Dictionary,
	new_effects_by_source: Dictionary
) -> int:
	var contribution := 0
	for source_id in new_effects_by_source:
		if previous_effects_by_source.has(source_id):
			continue
		var effect: Dictionary = new_effects_by_source[source_id]
		if effect["hp_behavior"] == "increase_max_and_current":
			contribution += effect["value"]
	return contribution


## Places the player on grid.start_cell. Returns {"ok": bool, "error": String}.
func setup(new_grid: DungeonGrid) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.is_walkable(new_grid.start_cell):
		return {"ok": false, "error": "start cell is not walkable"}
	_movement_slow_sources.clear()
	grid = new_grid
	cell = grid.start_cell
	position = grid.cell_center(cell)
	queue_redraw()
	return {"ok": true, "error": ""}


## Tries to move one orthogonal step. The grid decides whether the target is free.
## Returns {"ok": bool, "cell": Vector2i, "error": String}; on failure nothing changes.
func try_move(direction: Vector2i) -> Dictionary:
	if not is_alive():
		return {"ok": false, "cell": cell, "error": "player is defeated"}
	if grid == null:
		return {"ok": false, "cell": cell, "error": "player is not set up"}
	if absi(direction.x) + absi(direction.y) != 1:
		return {"ok": false, "cell": cell, "error": "direction must be one orthogonal step"}
	facing_direction = direction
	var target := cell + direction
	if not grid.is_walkable(target):
		return {"ok": false, "cell": cell, "error": "blocked"}
	cell = target
	position = grid.cell_center(cell)
	moved.emit(cell)
	return {"ok": true, "cell": cell, "error": ""}


## Attempts a basic attack against an explicit target or the target at the faced cell.
## Cooldown is only started when attacking a valid target.
## Returns {"ok": bool, "error": String, "damage": int, "target_hp": int}.
func try_attack(
	target: Node = null,
	combat_manager: Node = null
) -> Dictionary:
	if not is_alive():
		return _attack_failure("player is defeated")
	if _attack_cooldown > 0.0:
		return _attack_failure("attack_on_cooldown")

	var active_combat: Node = (
		combat_manager if combat_manager != null else _combat_manager
	)
	if active_combat == null or not active_combat.has_method("resolve_attack"):
		return _attack_failure("combat_manager_missing")

	var resolved_target: Node = target
	if resolved_target == null and _attack_target_provider.is_valid():
		resolved_target = _attack_target_provider.call(cell + facing_direction)
	if resolved_target == null:
		_trigger_attack_flash(facing_direction)
		attack_triggered.emit(facing_direction)
		return _attack_failure("no_target")

	var result: Dictionary = active_combat.resolve_attack(
		self,
		resolved_target,
		get_attack_damage()
	)
	if result.get("ok", false):
		_attack_cooldown = ATTACK_INTERVAL
		_trigger_attack_flash(facing_direction)
		attack_triggered.emit(facing_direction)
	return result


func _trigger_attack_flash(direction: Vector2i) -> void:
	_attack_flash_dir = direction
	_attack_flash_timer = ATTACK_FLASH_DURATION
	queue_redraw()


func _attack_failure(error: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"damage": 0,
		"target_hp": 0,
	}


func _unhandled_input(event: InputEvent) -> void:
	if not is_alive():
		return
	if event.is_action_pressed("attack") and not event.is_echo():
		var result: Dictionary = try_attack()
		if result.get("ok", false) or result.get("error", "") == "no_target":
			get_viewport().set_input_as_handled()


func _process(delta: float) -> void:
	_cooldown = maxf(_cooldown - delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	if _attack_flash_timer > 0.0:
		_attack_flash_timer = maxf(_attack_flash_timer - delta, 0.0)
		queue_redraw()
	if not is_alive():
		return
	if _cooldown > 0.0:
		return
	var direction := _read_direction()
	if direction != Vector2i.ZERO:
		try_move(direction)
		_cooldown = MOVE_INTERVAL / get_movement_speed_multiplier()


func _read_direction() -> Vector2i:
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		return Vector2i.UP
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		return Vector2i.DOWN
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		return Vector2i.LEFT
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		return Vector2i.RIGHT
	return Vector2i.ZERO


func _draw() -> void:
	var side := DungeonGrid.CELL_SIZE * 0.6
	draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), BODY_COLOR)
	if _attack_flash_timer > 0.0 and _attack_flash_dir != Vector2i.ZERO:
		var offset := Vector2(_attack_flash_dir) * float(DungeonGrid.CELL_SIZE)
		var flash_side := DungeonGrid.CELL_SIZE * 0.8
		draw_rect(
			Rect2(offset - Vector2.ONE * (flash_side * 0.5), Vector2.ONE * flash_side),
			ATTACK_FLASH_COLOR
		)
