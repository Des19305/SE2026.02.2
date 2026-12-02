class_name Enemy
extends Node2D
## Reusable grid-based enemy actor (docs/architecture.md, section 7.4).

signal health_changed(current_hp: int, max_hp: int)
signal died(source: Node)
signal aggro_entered(enemy: Node)
signal moved(old_cell: Vector2i, new_cell: Vector2i)
signal attacked(target: Node, damage: int)

enum State { IDLE, AGGRO, DEAD }

const DEFAULT_MAX_HP: int = 30
const DETECTION_RANGE: int = 5
const ATTACK_RANGE: int = 1
const BASE_ATTACK_DAMAGE: int = 10
const MOVE_INTERVAL: float = 0.5
const ATTACK_INTERVAL: float = 1.0
const BODY_COLOR := Color("#bf616a")
const AGGRO_COLOR := Color("#d08770")
const TEXT_COLOR := Color("#eceff4")
const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var _current_hp: int = 0
var _max_hp: int = 0
var _is_dead: bool = false
var _initialized: bool = false
var _state: State = State.IDLE
var _move_cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_damage: int = BASE_ATTACK_DAMAGE
var _move_interval: float = MOVE_INTERVAL
var _attack_interval: float = ATTACK_INTERVAL
var _player: Node = null
var _combat_manager: Node = null
var _occupancy_checker: Callable = Callable()


## Initializes the enemy on a valid walkable grid cell with positive initial HP.
## Returns {"ok": bool, "error": String}; on failure, existing state is unchanged.
func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int
) -> Dictionary:
	if _initialized:
		return {"ok": false, "error": "already_initialized"}
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if initial_hp <= 0:
		return {"ok": false, "error": "initial_hp must be positive"}
	if not new_grid.in_bounds(target_cell):
		return {"ok": false, "error": "target cell is out of bounds"}
	if not new_grid.is_walkable(target_cell):
		return {"ok": false, "error": "target cell is not walkable"}

	grid = new_grid
	cell = target_cell
	_max_hp = initial_hp
	_current_hp = initial_hp
	_is_dead = false
	_initialized = true
	_state = State.IDLE
	_move_cooldown = 0.0
	_attack_cooldown = 0.0
	position = grid.cell_center(cell)
	queue_redraw()
	return {"ok": true, "error": ""}


## Binds runtime AI dependencies so _process drives detection, pursuit, and melee attacks.
func setup_ai(
	player: Node,
	combat_manager: Node,
	occupancy_checker: Callable = Callable()
) -> void:
	_player = player
	_combat_manager = combat_manager
	_occupancy_checker = occupancy_checker


func get_current_hp() -> int:
	return _current_hp


func get_max_hp() -> int:
	return _max_hp


func get_cell() -> Vector2i:
	return cell


func get_state() -> State:
	return _state


func is_aggro() -> bool:
	return _state == State.AGGRO


func get_attack_damage() -> int:
	return _attack_damage


func get_attack_range() -> int:
	return ATTACK_RANGE


func get_attack_cooldown() -> float:
	return _attack_cooldown


func get_move_cooldown() -> float:
	return _move_cooldown


func is_initialized() -> bool:
	return _initialized


func is_alive() -> bool:
	return _initialized and not _is_dead and _state != State.DEAD and _current_hp > 0


## Applies damage to the enemy, clamping HP at 0 and emitting died once on defeat.
## Returns {"ok": bool, "hp": int, "defeated": bool, "error": String}.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	if not _initialized:
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Enemy is not initialized",
		}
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
			"error": "Enemy is already defeated",
		}

	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	if _current_hp == 0:
		_is_dead = true
		_state = State.DEAD
		died.emit(source)
	queue_redraw()

	return {
		"ok": true,
		"hp": _current_hp,
		"defeated": _is_dead,
		"error": "",
	}


func _process(delta: float) -> void:
	if not _initialized or _is_dead or _player == null:
		return
	step_ai(delta)


## Advances enemy AI by delta seconds: detection, sticky aggro, grid pursuit, and melee attack.
func step_ai(
	delta: float,
	player_override: Node = null,
	combat_manager_override: Node = null,
	occupancy_override: Callable = Callable()
) -> void:
	if not is_alive():
		return

	_move_cooldown = maxf(_move_cooldown - delta, 0.0)
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)

	var target_player: Node = player_override if player_override != null else _player
	if target_player == null or not is_instance_valid(target_player):
		return
	if target_player.has_method("is_alive") and not bool(target_player.is_alive()):
		return

	var player_cell: Vector2i = _read_entity_cell(target_player)
	var distance: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)

	if _state == State.IDLE:
		if distance <= DETECTION_RANGE:
			_state = State.AGGRO
			queue_redraw()
			aggro_entered.emit(self)
		else:
			return

	# _state is AGGRO (sticky until DEAD).
	if distance == ATTACK_RANGE:
		if _attack_cooldown <= 0.0:
			var active_combat: Node = (
				combat_manager_override if combat_manager_override != null else _combat_manager
			)
			if active_combat != null and active_combat.has_method("resolve_attack"):
				var res: Dictionary = active_combat.resolve_attack(
					self,
					target_player,
					get_attack_damage()
				)
				if res.get("ok", false):
					_attack_cooldown = _attack_interval
					attacked.emit(target_player, int(res.get("damage", get_attack_damage())))
		return

	if distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _try_step_toward(player_cell: Vector2i, occ_checker: Callable) -> bool:
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	var preferred: Array[Vector2i] = []

	if absi(dx) >= absi(dy):
		if dx != 0:
			preferred.append(Vector2i(signi(dx), 0))
		if dy != 0:
			preferred.append(Vector2i(0, signi(dy)))
	else:
		if dy != 0:
			preferred.append(Vector2i(0, signi(dy)))
		if dx != 0:
			preferred.append(Vector2i(signi(dx), 0))

	for dir in CARDINAL_DIRS:
		if not preferred.has(dir):
			preferred.append(dir)

	for dir in preferred:
		var next_cell: Vector2i = cell + dir
		if not grid.is_walkable(next_cell):
			continue
		if next_cell == player_cell:
			continue
		if occ_checker.is_valid() and bool(occ_checker.call(next_cell)):
			continue

		var old_cell := cell
		cell = next_cell
		position = grid.cell_center(cell)
		_move_cooldown = _move_interval
		queue_redraw()
		moved.emit(old_cell, cell)
		return true

	return false


func _read_entity_cell(entity: Node) -> Vector2i:
	if entity.has_method("get_cell"):
		var val: Variant = entity.get_cell()
		if val is Vector2i:
			return val
	var prop: Variant = entity.get("cell")
	if prop is Vector2i:
		return prop
	return Vector2i.ZERO


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var side := DungeonGrid.CELL_SIZE * 0.6
	var fill_color := AGGRO_COLOR if _state == State.AGGRO else BODY_COLOR
	draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), fill_color)
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(-side * 0.5, -side * 0.65),
			"%d" % _current_hp,
			HORIZONTAL_ALIGNMENT_CENTER,
			side,
			12,
			TEXT_COLOR
		)
