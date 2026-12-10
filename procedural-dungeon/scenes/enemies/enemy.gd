class_name Enemy
extends Node2D
## Reusable grid-based enemy actor (docs/architecture.md, section 7.4).

const PoisonPoolScript := preload("res://scenes/enemies/poison_pool.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")

signal health_changed(current_hp: int, max_hp: int)
signal died(source: Node)
signal aggro_entered(enemy: Node)
signal moved(old_cell: Vector2i, new_cell: Vector2i)
signal attacked(target: Node, damage: int)

enum State { IDLE, AGGRO, TELEGRAPH, CHARGING, STUNNED, SHOOTING, WARNING, DEAD }
enum Archetype { CRAWLER, SPITTER, RUSHER, POISON_SLIME, EXPLODER }

const DEFAULT_MAX_HP: int = 30
const DETECTION_RANGE: int = 5
const ATTACK_RANGE: int = 1
const BASE_ATTACK_DAMAGE: int = 10
const MOVE_INTERVAL: float = 0.5
const ATTACK_INTERVAL: float = 1.0
const RUSHER_TELEGRAPH_DURATION: float = 0.6
const RUSHER_STUN_DURATION: float = 1.0
const EXPLODER_WARNING_DURATION: float = 1.5
const POISON_POOL_DURATION: float = 5.0
## Slow enough to sidestep (Player moves ~8 cells/s), unlike the Player's 15.
const SPITTER_PROJECTILE_SPEED_CELLS_PER_SEC: float = 5.0
const SPITTER_PROJECTILE_RANGE_CELLS: float = 4.0
const ENEMY_PROJECTILE_GROUP := &"enemy_projectiles"
const ENEMY_PROJECTILE_COLOR := Color("#ff8a70")
const BODY_COLOR := Color("#bf616a")
const AGGRO_COLOR := Color("#d08770")
const WARNING_COLOR := Color("#d8a6ff")
const TEXT_COLOR := Color("#eceff4")
const TELEGRAPH_COLOR := Color("#bf616a")
const STUN_COLOR := Color("#ebcb8b")
const STUNNED_BODY_COLOR := Color("#7b6a6d")
const EXPLOSION_AREA_COLOR := Color("#d8a6ff")
const TELEGRAPH_MAX_CELLS: int = 12
const STUN_STAR_COUNT: int = 3
const STUN_STAR_SPIN_SPEED: float = 6.0
const EIGHT_DIRECTIONS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.UP + Vector2i.RIGHT,
	Vector2i.RIGHT,
	Vector2i.DOWN + Vector2i.RIGHT,
	Vector2i.DOWN,
	Vector2i.DOWN + Vector2i.LEFT,
	Vector2i.LEFT,
	Vector2i.UP + Vector2i.LEFT,
]
const CARDINAL_DIRS: Array[Vector2i] = [
	Vector2i.UP,
	Vector2i.DOWN,
	Vector2i.LEFT,
	Vector2i.RIGHT,
]

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var facing_direction: Vector2i = Vector2i.DOWN
var _current_hp: int = 0
var _max_hp: int = 0
var _is_dead: bool = false
var _initialized: bool = false
var _state: State = State.IDLE
var _archetype: Archetype = Archetype.CRAWLER
var _move_cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_damage: int = BASE_ATTACK_DAMAGE
var _attack_speed: float = 1.0
var _move_interval: float = MOVE_INTERVAL
var _attack_interval: float = ATTACK_INTERVAL
var _player: Node = null
var _combat_manager: Node = null
var _occupancy_checker: Callable = Callable()
var _rusher_telegraph_timer: float = 0.0
var _rusher_stun_timer: float = 0.0
var _rusher_charge_direction: Vector2i = Vector2i.ZERO
var _rusher_overlapping: bool = false
var _exploder_warning_timer: float = 0.0
var _exploder_warning_flash_timer: float = 0.0
var _exploder_warning_flash_visible: bool = false
var _damage_multiplier: float = 1.0
var _pool_damage_multiplier: float = 1.0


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
	_rusher_telegraph_timer = 0.0
	_rusher_stun_timer = 0.0
	_rusher_charge_direction = Vector2i.ZERO
	_exploder_warning_timer = 0.0
	_exploder_warning_flash_timer = 0.0
	_exploder_warning_flash_visible = false
	_damage_multiplier = 1.0
	_pool_damage_multiplier = 1.0
	facing_direction = Vector2i.DOWN
	_move_cooldown = 0.0
	_attack_cooldown = 0.0
	_attack_damage = BASE_ATTACK_DAMAGE
	_attack_speed = 1.0
	_move_interval = MOVE_INTERVAL
	_attack_interval = ATTACK_INTERVAL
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


func _set_archetype(archetype: Archetype) -> void:
	_archetype = archetype
	match _archetype:
		Archetype.CRAWLER:
			_attack_damage = BASE_ATTACK_DAMAGE
			_set_attack_speed(1.0)
			_move_interval = MOVE_INTERVAL
		Archetype.SPITTER:
			_attack_damage = 1
			_set_attack_speed(0.5)
			_move_interval = MOVE_INTERVAL
		Archetype.RUSHER:
			_attack_damage = 2
			_set_attack_speed(1.0)
			_move_interval = MOVE_INTERVAL
		Archetype.POISON_SLIME:
			_attack_damage = 0
			_set_attack_speed(1.0)
			_move_interval = MOVE_INTERVAL
		Archetype.EXPLODER:
			_attack_damage = 0
			_set_attack_speed(1.0)
			_move_interval = MOVE_INTERVAL


func _set_attack_speed(new_attack_speed: float) -> void:
	_attack_speed = new_attack_speed
	if _attack_speed > 0.0:
		_attack_interval = 1.0 / _attack_speed
	else:
		_attack_interval = ATTACK_INTERVAL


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
	return int(floor(float(_attack_damage) * _damage_multiplier))


func get_attack_range() -> int:
	if _archetype == Archetype.SPITTER:
		return 2
	return ATTACK_RANGE


func get_detection_range() -> int:
	return DETECTION_RANGE


func _enter_aggro() -> void:
	if _state != State.IDLE:
		return
	_state = State.AGGRO
	queue_redraw()
	aggro_entered.emit(self)


func is_attack_target_in_range(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	var target_cell: Vector2i = _read_entity_cell(target)
	if _archetype == Archetype.SPITTER:
		return (
			maxi(absi(target_cell.x - cell.x), absi(target_cell.y - cell.y)) <= 2
			and _has_line_of_sight(target_cell)
		)
	if _archetype == Archetype.EXPLODER:
		return (
			maxi(absi(target_cell.x - cell.x), absi(target_cell.y - cell.y)) <= 1
		)
	var distance: int = absi(target_cell.x - cell.x) + absi(target_cell.y - cell.y)
	return distance <= get_attack_range()


func _has_line_of_sight(target_cell: Vector2i) -> bool:
	if grid == null:
		return false

	var dx: int = target_cell.x - cell.x
	var dy: int = target_cell.y - cell.y
	var abs_dx: int = absi(dx)
	var abs_dy: int = absi(dy)
	var sx: int = signi(dx)
	var sy: int = signi(dy)
	var x: int = cell.x
	var y: int = cell.y
	var error: int = abs_dx - abs_dy

	while x != target_cell.x or y != target_cell.y:
		var doubled_error: int = 2 * error
		if doubled_error > -abs_dy:
			error -= abs_dy
			x += sx
		if doubled_error < abs_dx:
			error += abs_dx
			y += sy

		var step: Vector2i = Vector2i(x, y)
		if step == target_cell:
			return true
		if not grid.is_walkable(step):
			return false
	return true


func get_attack_cooldown() -> float:
	return _attack_cooldown


func get_attack_speed() -> float:
	return _attack_speed


func get_attack_interval() -> float:
	return _attack_interval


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
		if _archetype == Archetype.POISON_SLIME:
			_spawn_poison_pool()
		died.emit(source)
	elif _state == State.IDLE:
		_enter_aggro()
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

	match _archetype:
		Archetype.SPITTER:
			_step_spitter(
				delta,
				target_player,
				player_cell,
				combat_manager_override,
				occupancy_override
			)
			return
		Archetype.RUSHER:
			_step_rusher(delta, target_player, player_cell, combat_manager_override, occupancy_override)
			return
		Archetype.POISON_SLIME:
			_step_crawler(target_player, player_cell, occupancy_override)
			return
		Archetype.EXPLODER:
			_step_exploder(
				delta,
				target_player,
				player_cell,
				combat_manager_override,
				occupancy_override
			)
			return

	if _state == State.IDLE:
		if distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	# _state is AGGRO (sticky until DEAD).
	if distance == ATTACK_RANGE:
		_update_facing(player_cell)
		if player_cell == cell + facing_direction and _attack_cooldown <= 0.0:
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


func _step_crawler(
	_target_player: Node,
	player_cell: Vector2i,
	occupancy_override: Callable
) -> void:
	var distance: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)
	if _state == State.IDLE:
		if distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	if distance == ATTACK_RANGE:
		_update_facing(player_cell)
		var attack_damage: int = get_attack_damage()
		if (
			attack_damage > 0
			and player_cell == cell + facing_direction
			and _attack_cooldown <= 0.0
		):
			if _combat_manager != null and _combat_manager.has_method("resolve_attack"):
				var res: Dictionary = _combat_manager.resolve_attack(
					self,
					_target_player,
					attack_damage
				)
				if res.get("ok", false):
					_attack_cooldown = _attack_interval
					attacked.emit(_target_player, int(res.get("damage", attack_damage)))
		return

	if distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _step_spitter(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	var chebyshev_distance: int = maxi(absi(dx), absi(dy))

	if _state == State.IDLE:
		var manhattan_distance: int = absi(dx) + absi(dy)
		if manhattan_distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	if chebyshev_distance <= 2 and _has_line_of_sight(player_cell):
		_state = State.SHOOTING
		facing_direction = _closest_eight_direction(player_cell)
		queue_redraw()
		if _attack_cooldown <= 0.0 and _fire_spitter_projectile(target_player, combat_manager_override):
			_attack_cooldown = _attack_interval
		return

	if _move_cooldown <= 0.0:
		_state = State.AGGRO
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


## Launches a visible, dodgeable projectile along facing_direction. The shot
## only damages the Player; it flies on if the Player has stepped aside.
## Returns false when nothing was fired (no parent node to hold the projectile).
func _fire_spitter_projectile(target_player: Node, combat_manager_override: Node) -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	var active_combat: Node = (
		combat_manager_override if combat_manager_override != null else _combat_manager
	)
	var projectile: Projectile = ProjectileScript.new()
	var setup_result: Dictionary = projectile.setup(
		self,
		facing_direction,
		grid,
		active_combat,
		get_attack_damage(),
		SPITTER_PROJECTILE_RANGE_CELLS,
		Callable(self, "_projectile_target_at").bind(target_player)
	)
	if not setup_result.get("ok", false):
		projectile.free()
		return false
	projectile.speed = SPITTER_PROJECTILE_SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
	projectile.modulate = ENEMY_PROJECTILE_COLOR
	projectile.hit_target.connect(_on_projectile_hit_target)
	projectile.add_to_group(ENEMY_PROJECTILE_GROUP)
	parent_node.add_child(projectile)
	return true


func _projectile_target_at(target_cell: Vector2i, target_player: Node) -> Node:
	if target_player == null or not is_instance_valid(target_player):
		return null
	if _read_entity_cell(target_player) != target_cell:
		return null
	return target_player


func _on_projectile_hit_target(target: Node, result: Dictionary) -> void:
	if result.get("ok", false):
		attacked.emit(target, int(result.get("damage", 0)))


func _step_rusher(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	if _state == State.STUNNED:
		_rusher_stun_timer = maxf(_rusher_stun_timer - delta, 0.0)
		queue_redraw()
		if _rusher_stun_timer <= 0.0:
			_state = State.IDLE
		return

	if _state == State.TELEGRAPH:
		_rusher_telegraph_timer = maxf(_rusher_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _rusher_telegraph_timer <= 0.0:
			_state = State.CHARGING
			queue_redraw()
		return

	if _state == State.CHARGING:
		if _move_cooldown <= 0.0:
			var occ_checker: Callable = (
				occupancy_override if occupancy_override.is_valid() else _occupancy_checker
			)
			var next_cell: Vector2i = cell + _rusher_charge_direction
			if target_player != null and is_instance_valid(target_player):
				var target_cell: Vector2i = _read_entity_cell(target_player)
				if next_cell == target_cell:
					var active_combat: Node = (
						combat_manager_override if combat_manager_override != null else _combat_manager
					)
					if active_combat != null and active_combat.has_method("resolve_attack"):
						active_combat.resolve_attack(
							self,
							target_player,
							get_attack_damage()
						)
					_end_rusher_charge(occ_checker)
					return

			if not grid.is_walkable(next_cell):
				_end_rusher_charge(occ_checker)
				return

			# Other entities do not block a charge; the rusher passes through them.
			_rusher_overlapping = _is_cell_occupied(next_cell, occ_checker)
			var old_cell := cell
			cell = next_cell
			facing_direction = _rusher_charge_direction
			position = grid.cell_center(cell)
			_move_cooldown = 0.05
			queue_redraw()
			moved.emit(old_cell, cell)
		return

	var aligned: bool = player_cell.x == cell.x or player_cell.y == cell.y
	if not aligned:
		if _state == State.IDLE:
			var distance: int = absi(player_cell.x - cell.x) + absi(player_cell.y - cell.y)
			if distance <= get_detection_range():
				_enter_aggro()
			else:
				return

		if _state == State.AGGRO:
			if _move_cooldown <= 0.0:
				var occ_checker: Callable = (
					occupancy_override if occupancy_override.is_valid() else _occupancy_checker
				)
				_try_step_toward(player_cell, occ_checker)
		return

	if _state == State.IDLE or _state == State.AGGRO:
		var entering_aggro: bool = _state == State.IDLE
		if entering_aggro:
			_enter_aggro()
		_rusher_charge_direction = _direction_toward(player_cell)
		_rusher_overlapping = false
		_rusher_telegraph_timer = RUSHER_TELEGRAPH_DURATION
		_state = State.TELEGRAPH
		queue_redraw()


func _begin_rusher_stun() -> void:
	_rusher_stun_timer = RUSHER_STUN_DURATION
	_rusher_charge_direction = Vector2i.ZERO
	_state = State.STUNNED
	queue_redraw()


func _closest_eight_direction(target_cell: Vector2i) -> Vector2i:
	var vector := Vector2(target_cell - cell)
	if vector == Vector2.ZERO:
		return Vector2i.DOWN
	var best_direction: Vector2i = EIGHT_DIRECTIONS[0]
	var best_dot: float = -2.0
	for direction in EIGHT_DIRECTIONS:
		var direction_vector := Vector2(direction)
		var dot := vector.normalized().dot(direction_vector.normalized())
		if dot > best_dot:
			best_dot = dot
			best_direction = direction
	return best_direction


func _direction_toward(target_cell: Vector2i) -> Vector2i:
	var dx: int = target_cell.x - cell.x
	var dy: int = target_cell.y - cell.y
	if dx == 0:
		return Vector2i(0, signi(dy))
	if dy == 0:
		return Vector2i(signi(dx), 0)
	if absi(dx) >= absi(dy):
		return Vector2i(signi(dx), 0)
	return Vector2i(0, signi(dy))


func _step_exploder(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	if _state == State.WARNING:
		_exploder_warning_flash_timer = maxf(
			_exploder_warning_flash_timer - delta,
			0.0
		)
		if _exploder_warning_flash_timer <= 0.0:
			_exploder_warning_flash_visible = not _exploder_warning_flash_visible
			_exploder_warning_flash_timer = 0.15
		queue_redraw()

		_exploder_warning_timer = maxf(_exploder_warning_timer - delta, 0.0)
		if _exploder_warning_timer <= 0.0:
			_explode(target_player, combat_manager_override)
		return

	var chebyshev_distance: int = maxi(
		absi(cell.x - player_cell.x),
		absi(cell.y - player_cell.y)
	)
	var distance: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)
	if _state == State.IDLE:
		if distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	if chebyshev_distance <= 1:
		_exploder_warning_timer = EXPLODER_WARNING_DURATION
		_exploder_warning_flash_timer = 0.15
		_exploder_warning_flash_visible = true
		_state = State.WARNING
		queue_redraw()
		return

	if _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _explode(target_player: Node, combat_manager_override: Node = null) -> void:
	if not is_alive():
		return

	if target_player != null and is_instance_valid(target_player):
		var player_cell: Vector2i = _read_entity_cell(target_player)
		var chebyshev_distance: int = maxi(
			absi(player_cell.x - cell.x),
			absi(player_cell.y - cell.y)
		)
		if chebyshev_distance <= 1 and target_player.has_method("get_current_hp") \
				and target_player.has_method("get_max_hp"):
			var hp_lost: int = int(target_player.get_max_hp()) - int(target_player.get_current_hp())
			var damage: int = int(floor((5.0 + 0.25 * hp_lost) * _damage_multiplier))
			var active_combat: Node = (
				combat_manager_override if combat_manager_override != null else _combat_manager
			)
			if active_combat != null and active_combat.has_method("resolve_attack"):
				active_combat.resolve_attack(
					self,
					target_player,
					damage
				)

	_is_dead = true
	_state = State.DEAD
	died.emit(self)
	queue_free()


func _spawn_poison_pool() -> void:
	if get_parent() == null or _player == null or not is_instance_valid(_player):
		return
	var pool: Node = PoisonPoolScript.new()
	pool.setup(
		grid,
		cell,
		_player,
		"poison_pool_%d" % get_instance_id(),
		_pool_damage_multiplier
	)
	get_parent().add_child(pool)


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
		facing_direction = dir
		position = grid.cell_center(cell)
		_move_cooldown = _move_interval
		queue_redraw()
		moved.emit(old_cell, cell)
		return true

	return false


func _update_facing(target_cell: Vector2i) -> void:
	var dx: int = target_cell.x - cell.x
	var dy: int = target_cell.y - cell.y
	if absi(dx) >= absi(dy) and dx != 0:
		facing_direction = Vector2i(signi(dx), 0)
	elif dy != 0:
		facing_direction = Vector2i(0, signi(dy))


func _read_entity_cell(entity: Node) -> Vector2i:
	if entity.has_method("get_cell"):
		var val: Variant = entity.get_cell()
		if val is Vector2i:
			return val
	var prop: Variant = entity.get("cell")
	if prop is Vector2i:
		return prop
	return Vector2i.ZERO


## Cells a rusher's charge will cross, starting next to it. Only the Player and
## non-walkable cells (walls, locked doors) stop a charge; other entities are
## passed through. Capped at TELEGRAPH_MAX_CELLS.
func get_rusher_charge_path(player_override: Node = null) -> Array[Vector2i]:
	var path: Array[Vector2i] = []
	if grid == null or _rusher_charge_direction == Vector2i.ZERO:
		return path
	var target_player: Node = player_override if player_override != null else _player
	var has_target: bool = target_player != null and is_instance_valid(target_player)
	var target_cell: Vector2i = _read_entity_cell(target_player) if has_target else Vector2i.ZERO
	var next_cell: Vector2i = cell + _rusher_charge_direction
	while path.size() < TELEGRAPH_MAX_CELLS:
		if has_target and next_cell == target_cell:
			break
		if not grid.is_walkable(next_cell):
			break
		path.append(next_cell)
		next_cell += _rusher_charge_direction
	return path


## Ends a charge. If the rusher stopped on a cell shared with another entity, it
## settles back along its charge line onto the nearest free cell so that no two
## entities stay stacked.
func _end_rusher_charge(occ_checker: Callable) -> void:
	if _rusher_overlapping:
		var back: Vector2i = -_rusher_charge_direction
		var candidate: Vector2i = cell + back
		for _step in TELEGRAPH_MAX_CELLS:
			if not grid.is_walkable(candidate):
				break
			if not _is_cell_occupied(candidate, occ_checker):
				var old_cell := cell
				cell = candidate
				position = grid.cell_center(cell)
				moved.emit(old_cell, cell)
				break
			candidate += back
	_rusher_overlapping = false
	_begin_rusher_stun()


func _is_cell_occupied(target_cell: Vector2i, occ_checker: Callable) -> bool:
	return occ_checker.is_valid() and bool(occ_checker.call(target_cell))


func _draw_rusher_telegraph() -> void:
	var path: Array[Vector2i] = get_rusher_charge_path()
	if path.is_empty():
		return
	var progress: float = 1.0 - _rusher_telegraph_timer / RUSHER_TELEGRAPH_DURATION
	var alpha: float = lerpf(0.25, 0.7, progress)
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var direction := Vector2(_rusher_charge_direction)
	var perpendicular := Vector2(-direction.y, direction.x)
	var lane_color := Color(TELEGRAPH_COLOR, alpha * 0.4)
	for path_cell in path:
		var center: Vector2 = Vector2(path_cell - cell) * cell_size
		draw_rect(
			Rect2(center - Vector2.ONE * (cell_size * 0.5), Vector2.ONE * cell_size),
			lane_color
		)
	var line_color := Color(TELEGRAPH_COLOR, alpha)
	var tip: Vector2 = Vector2(path[path.size() - 1] - cell) * cell_size
	draw_line(direction * (cell_size * 0.5), tip, line_color, 3.0)
	var head_size: float = cell_size * 0.35
	draw_colored_polygon(
		PackedVector2Array([
			tip + direction * (head_size * 0.5),
			tip - direction * head_size + perpendicular * head_size * 0.7,
			tip - direction * head_size - perpendicular * head_size * 0.7,
		]),
		line_color
	)


func _draw_stun_effect(side: float) -> void:
	var radius: float = side * 0.45
	var base_angle: float = (RUSHER_STUN_DURATION - _rusher_stun_timer) * STUN_STAR_SPIN_SPEED
	var orbit_center := Vector2(0.0, -side * 0.65 - 14.0)
	for i in STUN_STAR_COUNT:
		var angle: float = base_angle + TAU * float(i) / float(STUN_STAR_COUNT)
		var star_pos: Vector2 = orbit_center + Vector2(cos(angle) * radius, sin(angle) * radius * 0.35)
		draw_circle(star_pos, 3.0, STUN_COLOR)


func _draw_explosion_warning() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var area := Rect2(Vector2.ONE * (-cell_size * 1.5), Vector2.ONE * (cell_size * 3.0))
	var progress: float = 1.0 - _exploder_warning_timer / EXPLODER_WARNING_DURATION
	var fill_alpha: float = lerpf(0.12, 0.35, progress)
	if _exploder_warning_flash_visible:
		fill_alpha += 0.15
	draw_rect(area, Color(EXPLOSION_AREA_COLOR, fill_alpha))
	draw_rect(area, Color(EXPLOSION_AREA_COLOR, 0.9), false, 2.0)
	draw_arc(Vector2.ZERO, cell_size * 1.5 * progress, 0.0, TAU, 32, Color(EXPLOSION_AREA_COLOR, 0.8), 2.0)


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var side := DungeonGrid.CELL_SIZE * 0.6
	var fill_color: Color = BODY_COLOR
	if _state == State.AGGRO or _state == State.SHOOTING or _state == State.CHARGING:
		fill_color = AGGRO_COLOR
	elif _state == State.WARNING:
		fill_color = WARNING_COLOR if _exploder_warning_flash_visible else AGGRO_COLOR
	elif _state == State.STUNNED:
		fill_color = STUNNED_BODY_COLOR
	if _state == State.TELEGRAPH:
		_draw_rusher_telegraph()
	elif _state == State.WARNING:
		_draw_explosion_warning()
	draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), fill_color)
	if _state == State.STUNNED:
		_draw_stun_effect(side)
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
