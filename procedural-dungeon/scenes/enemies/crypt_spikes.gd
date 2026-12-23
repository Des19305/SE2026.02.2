class_name CryptSpikes
extends Node2D
## Dedicated Phase 2 ground-targeted spike hazard for The Crypt Warden.
## Lifecycle: TELEGRAPH (1.2s, zero damage) -> ACTIVE (1.5s, deals 15 damage once)
## -> DISSOLVE (0.35s, visual-only, zero damage) -> FINISHED (despawn).

signal telegraph_finished(target_cell: Vector2i)
signal activated(target_cell: Vector2i)
signal active_finished(target_cell: Vector2i)
signal hit_player(target: Node, damage: int)
signal expired(target_cell: Vector2i)

const GROUP_NAME: StringName = &"crypt_spikes"
const TELEGRAPH_DURATION: float = 1.2
const ACTIVE_DURATION: float = 1.5
const DISSOLVE_DURATION: float = 0.35
const BASE_DAMAGE: int = 15

const RUNE_FILL_COLOR := Color(0.24, 0.52, 0.90, 0.22)
const RUNE_BORDER_COLOR := Color(0.58, 0.88, 1.0, 0.85)
const CRACK_COLOR := Color(0.14, 0.10, 0.28, 0.88)
const SPIKE_DARK_COLOR := Color(0.20, 0.24, 0.44, 0.96)
const SPIKE_MID_COLOR := Color(0.36, 0.72, 0.96, 0.96)
const SPIKE_HIGHLIGHT_COLOR := Color(0.76, 0.95, 1.0, 0.98)
const SPIKE_GLOW_COLOR := Color(0.42, 0.80, 1.0, 0.32)

enum Stage { TELEGRAPH, ACTIVE, DISSOLVE, FINISHED }

var grid: DungeonGrid = null
var target_cell: Vector2i = Vector2i.ZERO
var owner_boss: Node = null
var damage: int = BASE_DAMAGE
var is_primary: bool = true

var _player: Node = null
var _combat_manager: Node = null
var _stage: Stage = Stage.TELEGRAPH
var _telegraph_remaining: float = TELEGRAPH_DURATION
var _active_remaining: float = ACTIVE_DURATION
var _dissolve_remaining: float = DISSOLVE_DURATION
var _has_hit_player: bool = false
var _fixed_tick_managed: bool = false
var _visual_time: float = 0.0


func setup(
	new_grid: DungeonGrid,
	new_target_cell: Vector2i,
	new_owner: Node,
	new_player: Node,
	new_combat_manager: Node = null,
	new_damage: int = BASE_DAMAGE,
	primary: bool = true
) -> Dictionary:
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.in_bounds(new_target_cell):
		return {"ok": false, "error": "target_cell out of bounds"}
	if new_damage <= 0:
		return {"ok": false, "error": "damage must be positive"}

	grid = new_grid
	target_cell = new_target_cell
	owner_boss = new_owner
	_player = new_player
	_combat_manager = new_combat_manager
	damage = new_damage
	is_primary = primary
	_stage = Stage.TELEGRAPH
	_telegraph_remaining = TELEGRAPH_DURATION
	_active_remaining = ACTIVE_DURATION
	_dissolve_remaining = DISSOLVE_DURATION
	_has_hit_player = false
	_visual_time = 0.0
	position = grid.cell_center(target_cell)
	queue_redraw()
	return {"ok": true, "error": ""}


func _enter_tree() -> void:
	add_to_group(GROUP_NAME)


func _exit_tree() -> void:
	remove_from_group(GROUP_NAME)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func get_stage() -> Stage:
	return _stage


func is_telegraphing() -> bool:
	return _stage == Stage.TELEGRAPH


func is_hazard_active() -> bool:
	return _stage == Stage.ACTIVE


func is_dissolving() -> bool:
	return _stage == Stage.DISSOLVE


func is_finished() -> bool:
	return _stage == Stage.FINISHED


## Required by CombatManager.resolve_attack() so spikes at any distance from boss deal damage.
func is_alive() -> bool:
	return _stage == Stage.ACTIVE


func is_attack_target_in_range(target: Node) -> bool:
	return _stage == Stage.ACTIVE and target != null and is_instance_valid(target)


func get_target_cell() -> Vector2i:
	return target_cell


func get_cell() -> Vector2i:
	return target_cell


func get_telegraph_remaining() -> float:
	return _telegraph_remaining


func get_active_remaining() -> float:
	return _active_remaining


func get_dissolve_remaining() -> float:
	return _dissolve_remaining


func _process(delta: float) -> void:
	if not _fixed_tick_managed:
		step_tick(delta)


func step_tick(delta: float) -> void:
	if _stage == Stage.FINISHED or delta <= 0.0:
		return

	_visual_time += delta

	match _stage:
		Stage.TELEGRAPH:
			_telegraph_remaining = maxf(_telegraph_remaining - delta, 0.0)
			queue_redraw()
			if _telegraph_remaining <= 0.0001:
				_stage = Stage.ACTIVE
				telegraph_finished.emit(target_cell)
				activated.emit(target_cell)
				_check_player_hit()
				queue_redraw()

		Stage.ACTIVE:
			_check_player_hit()
			_active_remaining = maxf(_active_remaining - delta, 0.0)
			queue_redraw()
			if _active_remaining <= 0.0001:
				_stage = Stage.DISSOLVE
				active_finished.emit(target_cell)
				queue_redraw()

		Stage.DISSOLVE:
			# Visual-only dissolve: never deals damage.
			_dissolve_remaining = maxf(_dissolve_remaining - delta, 0.0)
			queue_redraw()
			if _dissolve_remaining <= 0.0001:
				_finish()


func _check_player_hit() -> void:
	if _has_hit_player or _stage != Stage.ACTIVE:
		return
	if _player == null or not is_instance_valid(_player):
		return
	if _player.has_method("is_alive") and not bool(_player.is_alive()):
		return

	var player_cell := Vector2i(-999, -999)
	if _player.has_method("get_cell"):
		player_cell = _player.get_cell()
	elif "cell" in _player:
		player_cell = _player.get("cell")

	if player_cell != target_cell:
		return

	var res: Dictionary = {}
	if _combat_manager != null and is_instance_valid(_combat_manager) and _combat_manager.has_method("resolve_attack"):
		res = _combat_manager.resolve_attack(self, _player, damage)
	elif _player.has_method("take_damage"):
		res = _player.take_damage(damage, self)
	if res.get("ok", false):
		_has_hit_player = true
		hit_player.emit(_player, int(res.get("damage", damage)))


func _finish() -> void:
	if _stage == Stage.FINISHED:
		return
	_stage = Stage.FINISHED
	expired.emit(target_cell)
	if is_inside_tree():
		queue_free()


func _draw() -> void:
	if _stage == Stage.FINISHED:
		return
	var half := float(DungeonGrid.CELL_SIZE) * 0.48
	if _stage == Stage.TELEGRAPH:
		var progress := 1.0 - clampf(_telegraph_remaining / TELEGRAPH_DURATION, 0.0, 1.0)
		var pulse := 0.85 + 0.15 * sin(_visual_time * 12.0)
		var r := half * (0.78 + 0.20 * progress)
		# Translucent ground rune marker with animated ripple and rotating sigil
		draw_circle(Vector2.ZERO, r, Color(RUNE_FILL_COLOR.r, RUNE_FILL_COLOR.g, RUNE_FILL_COLOR.b, (0.14 + 0.18 * progress) * pulse))
		draw_arc(Vector2.ZERO, r, 0.0, TAU, 20, Color(RUNE_BORDER_COLOR, 0.65 + 0.30 * progress), 1.5)
		draw_arc(Vector2.ZERO, half * progress, 0.0, TAU, 16, Color(SPIKE_HIGHLIGHT_COLOR, 0.55 * (1.0 - progress * 0.4)), 1.2)
		var rot := _visual_time * 2.4
		for k in 4:
			var a := rot + float(k) * (PI * 0.5)
			var p1 := Vector2(cos(a), sin(a)) * (r * 0.35)
			var p2 := Vector2(cos(a), sin(a)) * (r * 0.92)
			draw_line(p1, p2, Color(RUNE_BORDER_COLOR, 0.72), 1.2)
	else:
		var alpha := 1.0 if _stage == Stage.ACTIVE else clampf(_dissolve_remaining / DISSOLVE_DURATION, 0.0, 1.0)
		var emerge := clampf((ACTIVE_DURATION - _active_remaining) / 0.14, 0.25, 1.0) if _stage == Stage.ACTIVE else alpha
		# Ground crack + aura
		draw_circle(Vector2.ZERO, half * 0.88, Color(SPIKE_GLOW_COLOR.r, SPIKE_GLOW_COLOR.g, SPIKE_GLOW_COLOR.b, 0.32 * alpha))
		draw_line(Vector2(-half * 0.7, half * 0.25), Vector2(half * 0.7, half * 0.30), Color(CRACK_COLOR, 0.85 * alpha), 2.0)
		# Multi-faceted obsidian + soul-crystal spike cluster (distinct silhouette)
		_draw_crystal_spike(Vector2(-half * 0.38, half * 0.32), half * 0.78 * emerge, half * 0.22, -0.18, alpha)
		_draw_crystal_spike(Vector2(half * 0.36, half * 0.30), half * 0.82 * emerge, half * 0.22, 0.18, alpha)
		_draw_crystal_spike(Vector2(0.0, half * 0.40), half * 1.28 * emerge, half * 0.30, 0.0, alpha)


func _draw_crystal_spike(base: Vector2, height: float, half_w: float, tilt: float, alpha: float) -> void:
	var tip := base + Vector2(height * tilt, -height)
	var mid_l := base + Vector2(-half_w * 0.85 + height * tilt * 0.45, -height * 0.52)
	var mid_r := base + Vector2(half_w * 0.85 + height * tilt * 0.45, -height * 0.52)
	var base_l := base + Vector2(-half_w, 0.0)
	var base_r := base + Vector2(half_w, 0.0)
	var left_facet := PackedVector2Array([tip, mid_l, base_l, base])
	var right_facet := PackedVector2Array([tip, base, base_r, mid_r])
	draw_colored_polygon(left_facet, Color(SPIKE_DARK_COLOR, alpha))
	draw_colored_polygon(right_facet, Color(SPIKE_MID_COLOR, alpha))
	draw_line(tip, base, Color(SPIKE_HIGHLIGHT_COLOR, alpha), 1.4)
