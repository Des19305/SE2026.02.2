class_name Player
extends Node2D
## Grid-based player movement with wall collision.
## Add the player as a child of the DungeonRenderer so both share the same local space.

signal moved(cell: Vector2i)
signal locked_door_bumped(cell: Vector2i)
signal cell_changed(old_cell: Vector2i, new_cell: Vector2i)
signal health_changed(current_hp: int, max_hp: int)
## Emitted when the Player loses HP.
signal damaged(amount: int, source: Node)
signal healed(amount: int)
signal max_hp_changed(max_hp: int)
signal combat_state_changed(is_in_combat: bool)
signal died(source: Node)
signal attack_triggered(direction: Vector2i)
## combo_step = -1 khi bắn, từ 0 đến 2 khi chém.
signal attack_succeeded(combo_step: int)
signal projectile_fired(projectile: Node, direction: Vector2i)
signal dash_started(direction: Vector2i)
## A melee character swung at [param cells]. Main resolves the hits.
signal melee_swung(direction: Vector2i, cells: Array[Vector2i], damage: int, combo_step: int)
## A melee character dashed from [param from_cell] through the enemies in [param cells].
signal melee_dashed(from_cell: Vector2i, cells: Array[Vector2i], damage: int)
signal run_boons_changed()
signal cores_changed()
signal movement_speed_changed(speed_multiplier: float)
signal active_skill_triggered(skill_id: StringName, aim_vector: Vector2)
signal active_skill_attack_requested(skill_id: StringName, cells: Array[Vector2i], damage: int)
signal active_skills_changed()
signal arrow_rain_cast(zone: Dictionary)

const MOVE_INTERVAL: float = 0.12  # seconds between steps while a key is held
const ATTACK_INTERVAL: float = 0.35  # seconds between attacks
const MIN_ATTACK_INTERVAL: float = 1.0 / 60.0  # minimum 1 fixed tick at 60 Hz
const ATTACK_FLASH_DURATION: float = 0.15  # seconds to highlight attacked cell
const BASE_ATTACK_DAMAGE: int = 10
const ATTACK_RANGE: int = 1
const PROJECTILE_RANGE: float = 8.0
const MULTISHOT_SPREAD_STEP_RAD: float = deg_to_rad(15.0)
const DASH_DISTANCE_CELLS: int = 2
const DASH_ACTIVE_TICKS: int = 9
const DASH_COOLDOWN_TICKS: int = 48
const BODY_COLOR := Color("#ebcb8b")
const ATTACK_FLASH_COLOR := Color(1.0, 0.35, 0.25, 0.55)
const FACING_INDICATOR_DISTANCE: float = 18.0
const FACING_INDICATOR_LENGTH: float = 6.0
const FACING_INDICATOR_HALF_WIDTH: float = 4.5
const FACING_INDICATOR_COLOR := Color(1.0, 1.0, 1.0, 0.92)
const FACING_INDICATOR_LOCKED_COLOR := Color(1.0, 0.85, 0.35, 0.96)
const FACING_INDICATOR_OUTLINE_COLOR := Color(0.08, 0.09, 0.12, 0.95)
const LOCK_RETICLE_COLOR := Color(1.0, 0.85, 0.25, 0.95)
const LOCK_RETICLE_LINE_WIDTH: float = 1.5
const LOCK_RETICLE_CORNER_LENGTH: float = 3.5
const LOCK_RETICLE_CORNER_MAX_LENGTH: float = 7.5
const LOCK_RETICLE_ENEMY_FOOTPRINT_WIDTH_RATIO: float = 0.85
const LOCK_RETICLE_BOSS_FOOTPRINT_WIDTH_RATIO: float = 0.70
const LOCK_RETICLE_GROUND_ASPECT: float = 0.36
const LOCK_RETICLE_GROUND_MIN_HALF_HEIGHT: float = 4.5
const LOCK_RETICLE_GROUND_MAX_HALF_HEIGHT: float = 11.0
const LOCK_RETICLE_FADE_DURATION: float = 0.14
const LOCK_RETICLE_PULSE_SPEED: float = 5.0
const LOCK_RETICLE_PULSE_AMPLITUDE: float = 0.04
const AIM_VECTOR_QUANTIZE_SCALE: float = 1000000.0
const AIM_ASSIST_OFF := "off"
const AIM_ASSIST_LIGHT := "light"
const AIM_ASSIST_STRONG := "strong"
const DEFAULT_AIM_ASSIST_MODE := AIM_ASSIST_LIGHT
const AIM_ASSIST_LIGHT_CONE_RAD: float = deg_to_rad(10.0)
const AIM_ASSIST_STRONG_CONE_RAD: float = deg_to_rad(15.0)
const AIM_ASSIST_LIGHT_PULL: float = 0.65
const AIM_ASSIST_STRONG_PULL: float = 0.90
const INVULNERABILITY_BLINK_ALPHA: float = 0.25
const DEFAULT_INVULNERABILITY_DURATION: float = 0.5
const _INITIAL_MAX_HP := 100
const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")
const DashVisualsScript := preload("res://scripts/visuals/dash_visuals.gd")
const IDLE_ANIM_FPS: float = 6.0
const RUN_ANIM_FPS: float = 10.0
const VISUAL_BOB_AMPLITUDE: float = 1.5
const VISUAL_BOB_FREQUENCY: float = 10.0
const WEAPON_HAND_OFFSET := Vector2(11.0, 4.0)
const WEAPON_PIVOT_CENTER := Vector2(0.0, WEAPON_HAND_OFFSET.y)
const WEAPON_HOLD_DISTANCE: float = WEAPON_HAND_OFFSET.x
const BOW_RECOIL_DURATION: float = 0.12
const BOW_RECOIL_DISTANCE: float = 3.0
const BOW_MUZZLE_FLASH_DURATION: float = 0.06
const BOW_TIP_LOCAL_OFFSET := Vector2(8.0, 0.0)
const BOW_STRING_ANCHOR_X: float = -3.0
const BOW_STRING_HALF_HEIGHT: float = 9.0
const Characters := preload("res://scripts/combat/player_characters.gd")
const MeleeAttackScript := preload("res://scripts/combat/melee_attack.gd")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const RangerSkillsScript := preload("res://scripts/combat/ranger_skills.gd")
const WarriorSkillsScript := preload("res://scripts/combat/warrior_skills.gd")
const SWING_VISUAL_DURATION: float = 0.16
const SLASH_SWEEP_ANGLE_START: float = -1.15
const SLASH_SWEEP_ANGLE_END: float = 1.15
const SLASH_LUNGE_DISTANCE: float = 4.0
const SLASH_VFX_SWEEP_FRACTION: float = 0.45
const MELEE_SWING_SWEEP_FRACTION: float = SLASH_VFX_SWEEP_FRACTION * CombatVfxScript.SLASH_LIFETIME / SWING_VISUAL_DURATION
const DASH_SLASH_SWEEP_FRACTION: float = SLASH_VFX_SWEEP_FRACTION * CombatVfxScript.SLASH_LIFETIME / DashVisualsScript.DASH_DURATION
const DASH_BAR_COLOR := Color(0.55, 0.85, 1.0, 0.9)
const DEFAULT_FACING_DIRECTION := Vector2i.DOWN

var grid: DungeonGrid = null
var cell: Vector2i = Vector2i.ZERO
var facing_direction: Vector2i = DEFAULT_FACING_DIRECTION
var player_class: String = Characters.DEFAULT_ID
var _character: Dictionary = Characters.find(Characters.DEFAULT_ID)
var _combo_step: int = -1
var _combo_ticks_remaining: int = 0
var _resolving_melee: bool = false
var _resolving_skill_aoe: bool = false
var _swing_visual_timer: float = 0.0
var _swing_visual_direction: Vector2 = Vector2.RIGHT
var _bow_recoil_timer: float = 0.0
var _bow_flash_timer: float = 0.0
var _equipment_skin_id: String = Atlas.DEFAULT_PLAYER_SKIN
var _equipment_weapon_id: String = ""
var auto_target_enabled: bool = false
var aim_assist_mode: String = DEFAULT_AIM_ASSIST_MODE
var invulnerability_duration: float = DEFAULT_INVULNERABILITY_DURATION
var _sprite_sheet: Texture2D = null
var _sprite_region: Rect2 = Rect2()
var _skin_id: String = Atlas.DEFAULT_PLAYER_SKIN
var _weapon_id: String = ""
var _weapon_region: Rect2 = Rect2()
var _anim_state: String = "idle"
var _anim_time: float = 0.0
var _anim_frame_index: int = 0
var _move_anim_timer: float = 0.0
var _sprite_flip_h: bool = false
var _cooldown: float = 0.0
var _attack_cooldown: float = 0.0
var _attack_flash_timer: float = 0.0
var _attack_flash_dir: Vector2i = Vector2i.ZERO
var _invulnerability_timer: float = 0.0
var _current_hp: int = _INITIAL_MAX_HP
var _max_hp: int = _INITIAL_MAX_HP
var _max_hp_effects: Dictionary = {}
var cores_enabled := false
var _core_levels: Dictionary = {}
var _move_tick_fraction := 0.0
## Run-long boons picked in Treasure Rooms. Cleared by reset_hp() on a new run.
var _attack_damage_bonus: int = 0
var _attack_interval_multiplier: float = 1.0
var _boon_attack_speed_bonus: float = 0.0
var _boon_fire_rate_multiplier: float = 1.0
var _boon_cooldown_reduction: float = 0.0
var _boon_projectile_count_bonus: int = 0
var _boon_pierce_count_bonus: int = 0
var _boon_bounce_count_bonus: int = 0
var _boon_poison_arrows: bool = false
var _boon_room_clear_heal: int = 0
## Equipment-driven combat stat totals synced from EquipmentManager.
var _equipment_combat_stats: Dictionary = {}
var _in_combat: bool = false
var _is_dead: bool = false
var _combat_manager: Node = null
var _attack_target_provider: Callable = Callable()
var _target_list_provider: Callable = Callable()
var _target_visibility_checker: Callable = Callable()
var _reticle_visibility_checker: Callable = Callable()
var _locked_target: Node = null
var _last_locked_target_cell: Vector2i = Vector2i(-1, -1)
var _reticle_fade_alpha: float = 0.0
var _reticle_last_world_pos: Vector2 = Vector2.ZERO
var _reticle_last_half_extents: Vector2 = Vector2(14.0, 14.0)
var _reticle_has_last_pos: bool = false
var _reticle_anim_time: float = 0.0
var _aim_direction: Vector2i = DEFAULT_FACING_DIRECTION
var _manual_aim_direction: Vector2i = Vector2i.ZERO
var _dash_active_ticks_remaining: int = 0
var _dash_cooldown_ticks_remaining: int = 0
var _dash_bar_visible: bool = false
var _skill_cooldown_ticks: Dictionary = _build_initial_skill_dict(0)
var _skill_charges: Dictionary = _build_initial_skill_dict(1)
var _skill_max_charges: Dictionary = _build_initial_skill_dict(1)
var _aim_vector: Vector2 = Vector2.DOWN
var _last_tick_aim_vector: Vector2 = Vector2.DOWN
var _live_mouse_aim_enabled: bool = false
var _mouse_aim_override_active: bool = false
var _mouse_aim_world_pos: Vector2 = Vector2.ZERO
var _explicit_aim_vector_active: bool = false
var _explicit_aim_vector: Vector2 = Vector2.ZERO
var _replay_aim_locked: bool = false
var _movement_slow_sources: Dictionary = {}
var _burn_remaining: float = 0.0
var _burn_tick_elapsed: float = 0.0
var _burn_damage: int = 2
var _burn_tick_interval: float = 0.25
var _burn_source_ref: WeakRef = null
const CURSE_SLOW_SOURCE_ID: String = "grave_witch_curse"
var _curse_remaining: float = 0.0
var _curse_tick_elapsed: float = 0.0
var _curse_damage: int = 2
var _curse_tick_interval: float = 0.5
var _curse_source: Node = null
var _lava_damage_cooldown: float = 0.0
var _earthshatter_buff_remaining: float = 0.0
## True while [signal damaged] reports burn or lava: a steady drain, not a blow.
var is_damage_over_time: bool = false
var _speed_boost_multiplier := 1.0
var speed_boost_ticks_remaining := 0
var _pending_flasks: Array[Dictionary] = []
var _locked_doors: Dictionary = {}
var _is_cell_blocked: Callable = Callable()
var _projectile_boundary_checker: Callable = Callable()
var _fixed_tick_managed: bool = false
var _stepping_tick: bool = false
var _visual_sprite: Sprite2D = null
var _weapon_sprite: Sprite2D = null
var _bow_fx_node: Node2D = null
var _burn_fx_node: Node2D = null
var _visual_world_position: Vector2 = Vector2.ZERO
var _visual_move_from: Vector2 = Vector2.ZERO
var _visual_move_to: Vector2 = Vector2.ZERO
var _visual_move_elapsed: float = 0.0
var _visual_move_duration: float = 0.0
var _visual_move_active: bool = false
var _visual_fixed_walk: bool = false
var _visual_move_ease_out: bool = false
var _visual_bob_time: float = 0.0
var _redraw_request_count: int = 0
var _dash_visuals: DashVisuals = null
var _damage_invulnerability_timer: float = 0.0
var _suppress_dash_hit_visuals: bool = false
var _reduced_motion: bool = false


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
	var speed_multiplier: float = get_movement_speed_multiplier()
	movement_speed_changed.emit(speed_multiplier)
	return {"ok": true, "error": "", "speed_multiplier": speed_multiplier}


func clear_movement_slow(source_id: String) -> Dictionary:
	if source_id.is_empty():
		return {"ok": false, "error": "source_id is empty", "speed_multiplier": get_movement_speed_multiplier()}
	_movement_slow_sources.erase(source_id)
	var speed_multiplier: float = get_movement_speed_multiplier()
	movement_speed_changed.emit(speed_multiplier)
	return {"ok": true, "error": "", "speed_multiplier": speed_multiplier}


func clear_all_movement_slows() -> void:
	_movement_slow_sources.clear()
	movement_speed_changed.emit(get_movement_speed_multiplier())


func apply_burn(duration: float = 3.0, tick_damage: int = 2, tick_interval: float = 0.25, source: Node = null) -> void:
	if not is_alive() or duration <= 0.0 or tick_damage <= 0:
		return
	var was_burning := _burn_remaining > 0.0
	_burn_remaining = duration
	_burn_damage = tick_damage
	_burn_tick_interval = maxf(tick_interval, 0.05)
	_burn_source_ref = weakref(source) if is_instance_valid(source) else null
	if not was_burning:
		_burn_tick_elapsed = 0.0
	_queue_burn_fx_redraw()
	queue_redraw()


func clear_burn(only_source: Node = null) -> void:
	if only_source != null:
		var current_source: Variant = _burn_source_ref.get_ref() if _burn_source_ref != null else null
		if current_source != only_source:
			return
	_burn_remaining = 0.0
	_burn_tick_elapsed = 0.0
	_burn_source_ref = null
	_queue_burn_fx_redraw()
	queue_redraw()


func is_burning() -> bool:
	return _burn_remaining > 0.0


func get_burn_remaining() -> float:
	return _burn_remaining


func apply_curse(
	duration: float = 2.5,
	slow_multiplier: float = 0.7,
	tick_damage: int = 2,
	tick_interval: float = 0.5,
	source: Node = null
) -> void:
	if not is_alive() or duration <= 0.0:
		return
	var was_cursed := _curse_remaining > 0.0
	_curse_remaining = duration
	_curse_damage = maxi(tick_damage, 0)
	_curse_tick_interval = maxf(tick_interval, 0.05)
	_curse_source = source
	if not was_cursed:
		_curse_tick_elapsed = 0.0
	set_movement_speed_multiplier(CURSE_SLOW_SOURCE_ID, clampf(slow_multiplier, 0.05, 1.0))
	queue_redraw()


func clear_curse() -> void:
	var was_cursed := _curse_remaining > 0.0 or _movement_slow_sources.has(CURSE_SLOW_SOURCE_ID)
	_curse_remaining = 0.0
	_curse_tick_elapsed = 0.0
	_curse_source = null
	if _movement_slow_sources.has(CURSE_SLOW_SOURCE_ID):
		clear_movement_slow(CURSE_SLOW_SOURCE_ID)
	if was_cursed:
		queue_redraw()


func is_cursed() -> bool:
	return _curse_remaining > 0.0


func get_curse_remaining() -> float:
	return _curse_remaining


func _step_curse(delta: float) -> void:
	if _curse_remaining <= 0.0:
		return
	if not is_alive():
		clear_curse()
		return
	_curse_remaining = maxf(_curse_remaining - delta, 0.0)
	if _curse_damage > 0:
		_curse_tick_elapsed += delta
		while _curse_tick_elapsed + 0.0001 >= _curse_tick_interval and is_alive():
			_curse_tick_elapsed = maxf(_curse_tick_elapsed - _curse_tick_interval, 0.0)
			var active_source: Node = _curse_source if is_instance_valid(_curse_source) else null
			_apply_burn_tick_damage(_curse_damage, active_source)
	if _curse_remaining <= 0.0001:
		clear_curse()
	else:
		queue_redraw()


func _step_burn(delta: float) -> void:
	if _burn_remaining <= 0.0:
		return
	if not is_alive():
		clear_burn()
		return
	if _burn_source_ref != null:
		var src: Variant = _burn_source_ref.get_ref()
		if src == null or not is_instance_valid(src) or (src.has_method("is_alive") and not src.is_alive()):
			clear_burn()
			return
	_burn_remaining = maxf(_burn_remaining - delta, 0.0)
	_burn_tick_elapsed += delta
	while _burn_tick_elapsed >= _burn_tick_interval and is_alive():
		_burn_tick_elapsed -= _burn_tick_interval
		var tick_source: Node = null
		if _burn_source_ref != null:
			var ref_val: Variant = _burn_source_ref.get_ref()
			if ref_val is Node and is_instance_valid(ref_val):
				tick_source = ref_val as Node
		_apply_burn_tick_damage(_burn_damage, tick_source)
	if _burn_remaining <= 0.0:
		clear_burn()
	else:
		_queue_burn_fx_redraw()
		queue_redraw()


func _apply_burn_tick_damage(amount: int, source: Node) -> void:
	if not is_alive() or amount <= 0:
		return
	var safe_source: Node = source if is_instance_valid(source) else null
	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	is_damage_over_time = true
	damaged.emit(amount, safe_source)
	is_damage_over_time = false
	if _current_hp == 0:
		_is_dead = true
		_earthshatter_buff_remaining = 0.0
		_invulnerability_timer = 0.0
		_damage_invulnerability_timer = 0.0
		_suppress_dash_hit_visuals = false
		modulate.a = 1.0
		clear_burn()
		clear_curse()
		died.emit(safe_source)


## Applies environmental lava damage without triggering or consuming combat i-frames.
## Deduplicates overlapping LavaZones via a per-player 0.5s cooldown so multiple
## zones on the same tile never multiply damage.
func apply_lava_damage(amount: int, interval: float = 0.5, source: Node = null) -> bool:
	if not is_alive() or amount <= 0:
		return false
	if _lava_damage_cooldown > 0.0:
		return false
	_lava_damage_cooldown = maxf(interval - 0.001, 0.05)
	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	is_damage_over_time = true
	damaged.emit(amount, source)
	is_damage_over_time = false
	if _current_hp == 0:
		_is_dead = true
		_earthshatter_buff_remaining = 0.0
		_invulnerability_timer = 0.0
		_damage_invulnerability_timer = 0.0
		_suppress_dash_hit_visuals = false
		modulate.a = 1.0
		clear_burn()
		clear_curse()
		died.emit(source)
	return true


func get_movement_speed_multiplier() -> float:
	return _get_slow_multiplier() * _speed_boost_multiplier


func _get_slow_multiplier() -> float:
	var speed_multiplier: float = 1.0
	for value in _movement_slow_sources.values():
		speed_multiplier = minf(speed_multiplier, float(value))
	return speed_multiplier


func apply_speed_boost(multiplier: float, duration_ticks: int) -> Dictionary:
	if not is_alive():
		return {"ok": false, "error": "effect_failed"}
	_speed_boost_multiplier = multiplier
	speed_boost_ticks_remaining = duration_ticks
	movement_speed_changed.emit(get_movement_speed_multiplier())
	_request_redraw()
	return {"ok": true, "error": ""}


func step_speed_boost_tick() -> void:
	if speed_boost_ticks_remaining <= 0:
		return
	speed_boost_ticks_remaining -= 1
	if speed_boost_ticks_remaining == 0:
		_speed_boost_multiplier = 1.0
		movement_speed_changed.emit(get_movement_speed_multiplier())
		_request_redraw()


func _clear_flask_effects() -> void:
	_speed_boost_multiplier = 1.0
	speed_boost_ticks_remaining = 0
	_pending_flasks.clear()


func queue_explosive_flask(effect: Dictionary) -> Dictionary:
	if not is_alive() or grid == null or get_parent() == null:
		return {"ok": false, "error": "effect_failed"}
	_pending_flasks.append(effect.duplicate(true))
	return {"ok": true, "error": ""}


func _throw_pending_flasks(aim: Vector2) -> void:
	for effect in _pending_flasks:
		var shot := ProjectileScript.new()
		var result := shot.setup(self, aim, grid, _combat_manager, effect["damage"],
			effect["range_cells"], _attack_target_provider, is_cell_passable, _projectile_boundary_checker)
		if not result["ok"]:
			shot.free()
			continue
		shot.explosion_radius_cells = effect["radius_cells"]
		shot.set_fixed_tick_managed(true)
		get_parent().add_child(shot)
		projectile_fired.emit(shot, snap_vector_to_8dir(aim))
		attack_succeeded.emit(-1)
	_pending_flasks.clear()


func get_attack_damage(include_cores: bool = true) -> int:
	var equip_damage: int = int(_equipment_combat_stats.get("attack_damage", 0))
	var equip_mult: float = maxf(float(_equipment_combat_stats.get("damage_multiplier", 1.0)), 0.0)
	var total: float = float(int(_character["attack_damage"]) + _attack_damage_bonus + equip_damage) * equip_mult
	var damage := maxi(roundi(total), 1)
	return roundi(damage * (1.0 + 0.15 * get_core_level("power"))) if include_cores else damage


## Seconds between attacks, after equipment and Treasure Room boons, clamped to >= 1 fixed tick.
func get_attack_interval(include_cores: bool = true) -> float:
	var equip_interval_mult: float = float(_equipment_combat_stats.get("attack_interval_multiplier", 1.0))
	if equip_interval_mult <= 0.0:
		equip_interval_mult = 1.0
	var equip_interval_add: float = float(_equipment_combat_stats.get("attack_interval_add", 0.0))
	var equip_attack_speed: float = float(_equipment_combat_stats.get("attack_speed", 0.0))
	var equip_fire_rate_mult: float = float(_equipment_combat_stats.get("fire_rate_multiplier", 1.0))
	if equip_fire_rate_mult <= 0.0:
		equip_fire_rate_mult = 1.0
	var equip_cdr: float = float(_equipment_combat_stats.get("cooldown_reduction", 0.0))

	var total_attack_speed_bonus: float = maxf(_boon_attack_speed_bonus + equip_attack_speed, -0.9)
	var total_fire_rate_mult: float = maxf(
		(1.0 + total_attack_speed_bonus) * _boon_fire_rate_multiplier * equip_fire_rate_mult,
		0.1
	)
	var total_cdr: float = clampf(_boon_cooldown_reduction + equip_cdr, 0.0, 0.99)
	var interval: float = (
		(float(_character["attack_interval"]) + equip_interval_add)
		* _attack_interval_multiplier
		* equip_interval_mult
		* (1.0 - total_cdr)
	) / total_fire_rate_mult
	if include_cores:
		interval /= 1.0 + 0.1 * get_core_level("haste")
	return maxf(interval, MIN_ATTACK_INTERVAL)


## Number of projectiles spawned per shot (default 1, clamped >= 1).
func get_projectile_count() -> int:
	var equip_bonus: int = int(_equipment_combat_stats.get("projectile_count", 0))
	return maxi(1 + _boon_projectile_count_bonus + equip_bonus + 2 * get_core_level("multishot"), 1)


## Number of additional enemies a player projectile can pierce through (default 0, clamped >= 0).
func get_projectile_pierce_count() -> int:
	var equip_bonus: int = int(_equipment_combat_stats.get("pierce_count", 0))
	return maxi(_boon_pierce_count_bonus + equip_bonus + get_core_level("pierce"), 0)


## Number of static wall bounces a player projectile can perform (default 0, clamped >= 0).
func get_projectile_bounce_count() -> int:
	var equip_bonus: int = int(_equipment_combat_stats.get("bounce_count", 0))
	return maxi(_boon_bounce_count_bonus + equip_bonus + get_core_level("ricochet"), 0)


## Syncs aggregated combat stats from equipped items onto the player.
func set_equipment_combat_stats(stats: Dictionary) -> Dictionary:
	var totals := _empty_combat_stat_totals()
	_accumulate_combat_stat_dict(totals, stats)
	_equipment_combat_stats = totals
	return {"ok": true, "error": ""}


static func _empty_combat_stat_totals() -> Dictionary:
	return {
		"attack_damage": 0,
		"damage_multiplier": 1.0,
		"attack_speed": 0.0,
		"fire_rate_multiplier": 1.0,
		"attack_interval_multiplier": 1.0,
		"attack_interval_add": 0.0,
		"cooldown_reduction": 0.0,
		"projectile_count": 0,
		"pierce_count": 0,
		"bounce_count": 0,
	}


static func is_combat_stat_effect(effect: Variant) -> bool:
	if not (effect is Dictionary):
		return false
	var dict := effect as Dictionary
	var eff_type := str(dict.get("type", ""))
	if eff_type == "stat":
		var stat_name := str(dict.get("stat", ""))
		return _is_supported_combat_stat_key(stat_name)
	if eff_type == "combat_stats":
		return true
	if eff_type.is_empty():
		for key in dict.keys():
			if _is_supported_combat_stat_key(str(key)):
				return true
	return false


static func _is_supported_combat_stat_key(key: String) -> bool:
	return key in [
		"damage",
		"attack_damage",
		"damage_multiplier",
		"attack_speed",
		"fire_rate_multiplier",
		"attack_interval",
		"attack_interval_multiplier",
		"attack_interval_add",
		"cooldown_reduction",
		"projectile_count",
		"extra_projectiles",
		"pierce_count",
		"pierce",
		"bounce_count",
		"bounces",
	]


static func _accumulate_combat_stat_dict(totals: Dictionary, source: Dictionary) -> void:
	if source.is_empty():
		return
	var eff_type := str(source.get("type", ""))
	if eff_type == "stat":
		var stat_name := str(source.get("stat", ""))
		var op := str(source.get("operation", ""))
		_apply_combat_stat_entry(totals, stat_name, source.get("value", 0), op)
		return
	for raw_key in source.keys():
		var key := str(raw_key)
		if key == "type":
			continue
		if _is_supported_combat_stat_key(key):
			_apply_combat_stat_entry(totals, key, source[raw_key], "")


static func _apply_combat_stat_entry(totals: Dictionary, key: String, raw_value: Variant, operation: String) -> void:
	if typeof(raw_value) != TYPE_INT and typeof(raw_value) != TYPE_FLOAT:
		return
	var val: float = float(raw_value)
	match key:
		"damage", "attack_damage":
			if operation == "multiply":
				if val > 0.0:
					totals["damage_multiplier"] = float(totals["damage_multiplier"]) * val
			else:
				totals["attack_damage"] = int(totals["attack_damage"]) + int(round(val))
		"damage_multiplier":
			if val > 0.0:
				totals["damage_multiplier"] = float(totals["damage_multiplier"]) * val
		"attack_speed":
			if operation == "multiply":
				if val > 0.0:
					totals["fire_rate_multiplier"] = float(totals["fire_rate_multiplier"]) * val
			else:
				totals["attack_speed"] = float(totals["attack_speed"]) + val
		"fire_rate_multiplier":
			if operation == "add":
				totals["attack_speed"] = float(totals["attack_speed"]) + val
			elif val > 0.0:
				totals["fire_rate_multiplier"] = float(totals["fire_rate_multiplier"]) * val
		"attack_interval":
			if operation == "add":
				totals["attack_interval_add"] = float(totals["attack_interval_add"]) + val
			elif val > 0.0:
				totals["attack_interval_multiplier"] = float(totals["attack_interval_multiplier"]) * val
		"attack_interval_multiplier":
			if val > 0.0:
				totals["attack_interval_multiplier"] = float(totals["attack_interval_multiplier"]) * val
		"attack_interval_add":
			totals["attack_interval_add"] = float(totals["attack_interval_add"]) + val
		"cooldown_reduction":
			totals["cooldown_reduction"] = float(totals["cooldown_reduction"]) + val
		"projectile_count", "extra_projectiles":
			totals["projectile_count"] = int(totals["projectile_count"]) + int(round(val))
		"pierce_count", "pierce":
			totals["pierce_count"] = int(totals["pierce_count"]) + int(round(val))
		"bounce_count", "bounces":
			totals["bounce_count"] = int(totals["bounce_count"]) + int(round(val))


func get_attack_damage_bonus() -> int:
	return _attack_damage_bonus


func get_attack_interval_multiplier() -> float:
	return _attack_interval_multiplier


func get_run_boons() -> Dictionary:
	return {
		"attack_damage": _attack_damage_bonus,
		"attack_interval": _attack_interval_multiplier,
	}


## Shop purchases refuse effects that would leave their run-long stat unchanged.
func can_gain_run_boon(stat: String, value: float) -> bool:
	match stat:
		"attack_interval":
			return _attack_interval_multiplier > 0.4
		"poison":
			return not _boon_poison_arrows
		"room_clear_heal":
			return _boon_room_clear_heal < int(value)
	return true


## Adds a run-long boon: supports attack damage, attack speed/interval/CDR,
## projectile bonuses, poison, and room-clear healing.
func add_run_boon(stat: String, value: float) -> Dictionary:
	match stat:
		"attack_damage", "damage":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_attack_damage_bonus += int(value)
		"attack_interval":
			if value <= 0.0 or value >= 1.0:
				return {"ok": false, "error": "invalid_value"}
			_attack_interval_multiplier = maxf(_attack_interval_multiplier * value, 0.4)
		"attack_speed":
			if value <= 0.0:
				return {"ok": false, "error": "invalid_value"}
			_boon_attack_speed_bonus += value
		"fire_rate_multiplier":
			if value <= 0.0:
				return {"ok": false, "error": "invalid_value"}
			_boon_fire_rate_multiplier *= value
		"cooldown_reduction":
			if value <= 0.0 or value >= 1.0:
				return {"ok": false, "error": "invalid_value"}
			_boon_cooldown_reduction = clampf(_boon_cooldown_reduction + value, 0.0, 0.99)
		"projectile_count", "extra_projectiles":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_boon_projectile_count_bonus += int(value)
		"pierce_count", "pierce":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_boon_pierce_count_bonus += int(value)
		"bounce_count", "bounces":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_boon_bounce_count_bonus += int(value)
		"poison":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_boon_poison_arrows = true
		"room_clear_heal":
			if int(value) <= 0:
				return {"ok": false, "error": "invalid_value"}
			_boon_room_clear_heal = int(value)
		_:
			return {"ok": false, "error": "unknown_stat"}
	run_boons_changed.emit()
	return {"ok": true, "error": ""}


func get_core_level(id: String) -> int:
	return int(_core_levels.get(id, 0)) if cores_enabled else 0


func get_core_levels() -> Dictionary:
	return _core_levels.duplicate() if cores_enabled else {}


func can_gain_core(id: String) -> bool:
	return cores_enabled and UpgradeCores.available(player_class, _core_levels).has(id)


func gain_core(id: String) -> Dictionary:
	if not cores_enabled:
		return {"ok": false, "error": "cores_disabled"}
	if not UpgradeCores.has(id):
		return {"ok": false, "error": "unknown_core"}
	if not can_gain_core(id):
		return {"ok": false, "error": "core_maxed"}
	var old_level := get_core_level(id)
	_core_levels[id] = old_level + 1
	if id == "vitality":
		_max_hp += 20
		_current_hp = mini(_current_hp + 20, _max_hp)
		max_hp_changed.emit(_max_hp)
		health_changed.emit(_current_hp, _max_hp)
	if id == "focus":
		for skill_id in ActiveSkillsScript.SKILL_ORDER:
			_skill_cooldown_ticks[skill_id] = roundi(
				get_skill_cooldown_ticks_remaining(skill_id) * (1.0 - 0.1 * (old_level + 1)) / (1.0 - 0.1 * old_level)
			)
	if id == "focus" or ActiveSkillsScript.has_skill(id):
		active_skills_changed.emit()
	cores_changed.emit()
	run_boons_changed.emit()
	return {"ok": true, "error": ""}


func heal_after_room_clear() -> void:
	var core_level := get_core_level("respite")
	var amount := maxi(_boon_room_clear_heal, 5 + 5 * core_level if core_level > 0 else 0)
	if amount > 0:
		heal(amount)


func get_attack_range() -> int:
	return ATTACK_RANGE


func set_resolving_skill_aoe(enabled: bool) -> void:
	_resolving_skill_aoe = enabled


## Swings and dashes already picked the cells they hit; anything else keeps the
## one-cell range.
func is_attack_target_in_range(target: Node) -> bool:
	if _resolving_melee or _resolving_skill_aoe:
		return true
	for target_cell in ProjectileScript.target_cells(target):
		var offset := (target_cell - cell).abs()
		if offset.x + offset.y <= ATTACK_RANGE:
			return true
	return false


## Applies the stats and look of [param id]. Called when a run starts, before
## reset_hp(); unknown IDs become the default character.
func is_earthshatter_buff_active() -> bool:
	return _earthshatter_buff_remaining > 0.0 and is_alive()


func get_earthshatter_buff_remaining() -> float:
	return _earthshatter_buff_remaining


func set_character(id: String) -> void:
	var next_class := id if Characters.has(id) else Characters.DEFAULT_ID
	var changed := next_class != player_class
	player_class = next_class
	_character = Characters.find(player_class)
	set_equipment_visual(_equipment_skin_id, _equipment_weapon_id)
	if changed:
		_earthshatter_buff_remaining = 0.0
		active_skills_changed.emit()


func is_melee() -> bool:
	return bool(_character["melee"])


func get_base_max_hp() -> int:
	return int(_character["max_hp"])


func has_poison_boon() -> bool:
	return get_poison_damage() > 0


func get_poison_damage() -> int:
	var core_level := get_core_level("poison")
	return 1 + 2 * core_level if core_level > 0 else (3 if _boon_poison_arrows else 0)


func get_attack_cooldown() -> float:
	return _attack_cooldown


func can_attack() -> bool:
	return is_alive() and _attack_cooldown <= 0.0


func can_attack_next_tick(delta: float) -> bool:
	return is_alive() and grid != null and _attack_cooldown <= delta


func can_dash_next_tick() -> bool:
	return is_alive() and grid != null and _dash_active_ticks_remaining == 0 and _dash_cooldown_ticks_remaining <= 1


func set_facing_direction(direction: Vector2i) -> bool:
	if direction == Vector2i.ZERO or absi(direction.x) > 1 or absi(direction.y) > 1:
		return false
	facing_direction = direction
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	_request_redraw()
	return true


func has_sprite_texture() -> bool:
	return _sprite_sheet != null


## Shared Sprite2D center offset relative to the cell center for a 16x28 region.
static func compute_sprite_base_offset(region: Rect2) -> Vector2:
	var draw_size := region.size * 1.45
	return Vector2(0.0, float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5)


func get_sprite_base_offset(region: Rect2 = _sprite_region) -> Vector2:
	return compute_sprite_base_offset(region)


func get_sprite_sheet() -> Texture2D:
	return _sprite_sheet


func get_sprite_region() -> Rect2:
	return _sprite_region


func get_visual_world_position() -> Vector2:
	return _visual_world_position


func is_move_anim_active() -> bool:
	return _move_anim_timer > 0.0


## World-space centre of the drawn player, including visual movement and bob.
## During dash and landing recovery, uses the smooth trajectory without pose jitter.
func get_visual_center() -> Vector2:
	var dash_controlled := _is_dash_visual_active() or (
		_dash_visuals != null and is_instance_valid(_dash_visuals) and _dash_visuals.is_recovering()
	)
	if dash_controlled and is_instance_valid(_visual_sprite) and _visual_sprite.texture != null:
		return global_position + (_visual_world_position - position) + get_sprite_base_offset()
	if is_instance_valid(_visual_sprite) and _visual_sprite.texture != null:
		return _visual_sprite.global_position
	return global_position


func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled
	if _dash_visuals != null and is_instance_valid(_dash_visuals):
		_dash_visuals.set_reduced_motion(enabled)


func is_reduced_motion() -> bool:
	return _reduced_motion


func get_dash_visuals() -> DashVisuals:
	_ensure_dash_visuals()
	return _dash_visuals


func _is_dash_visual_active() -> bool:
	return _dash_visuals != null and is_instance_valid(_dash_visuals) and _dash_visuals.is_dash_active()


func _ensure_dash_visuals() -> void:
	if _dash_visuals != null and is_instance_valid(_dash_visuals):
		_dash_visuals.attach(self)
		_dash_visuals.set_reduced_motion(_reduced_motion)
		return
	_dash_visuals = DashVisualsScript.new()
	_dash_visuals.name = "DashVisuals"
	_dash_visuals.set_reduced_motion(_reduced_motion)
	add_child(_dash_visuals)
	_dash_visuals.attach(self)


## Called by DashVisuals on dash_started to switch visual interpolation to ease-out
## over the full 9-tick dash duration without altering gameplay movement.
func begin_dash_visual_move(duration: float) -> void:
	_visual_move_from = _visual_world_position
	_visual_move_to = position
	_visual_move_elapsed = 0.0
	_visual_move_duration = maxf(duration, 0.001)
	_visual_move_active = not _visual_move_from.is_equal_approx(_visual_move_to)
	_visual_fixed_walk = false
	_visual_move_ease_out = _visual_move_active
	_visual_bob_time = 0.0
	_move_anim_timer = 0.0
	_suppress_dash_hit_visuals = true
	_update_invulnerability_blink()
	_update_active_sprite_frame()
	_update_visual_sprite()
	_request_redraw()


func is_sprite_flipped_h() -> bool:
	return _sprite_flip_h


func _request_redraw() -> void:
	_redraw_request_count += 1
	queue_redraw()


func get_redraw_request_count() -> int:
	return _redraw_request_count


func get_animation_state() -> String:
	return _anim_state


func get_animation_frame_index() -> int:
	return _anim_frame_index


func set_equipment_visual(skin_id: String, weapon_id: String) -> void:
	if not Atlas.PLAYER_SKIN_FRAMES.has(skin_id):
		skin_id = Atlas.DEFAULT_PLAYER_SKIN
	_equipment_skin_id = skin_id
	_equipment_weapon_id = weapon_id
	if not str(_character["skin"]).is_empty():
		skin_id = _character["skin"]
	if not str(_character["weapon"]).is_empty():
		weapon_id = _character["weapon"]
	if _skin_id == skin_id and _weapon_id == weapon_id:
		return
	_skin_id = skin_id
	_weapon_id = weapon_id
	match _weapon_id:
		"":
			_weapon_region = Rect2()
		"bow":
			_weapon_region = Atlas.WEAPON_BOW
		_:
			_weapon_region = Atlas.WEAPON_REGULAR_SWORD
	_update_active_sprite_frame()
	_update_visual_sprite()
	_request_redraw()


func get_equipment_visual() -> Dictionary:
	return {"skin_id": _skin_id, "weapon_id": _weapon_id}


func _refresh_sprite_texture() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_sheet = Atlas.get_texture()
	_ensure_visual_sprite()
	set_equipment_visual(_equipment_skin_id, _equipment_weapon_id)
	_update_active_sprite_frame()
	_update_visual_sprite()


func _ensure_visual_sprite() -> void:
	if _visual_sprite != null and is_instance_valid(_visual_sprite):
		return
	_visual_sprite = Sprite2D.new()
	_visual_sprite.name = "VisualSprite"
	_visual_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual_sprite.centered = true
	add_child(_visual_sprite)
	_weapon_sprite = Sprite2D.new()
	_weapon_sprite.name = "WeaponSprite"
	_weapon_sprite.region_enabled = true
	_visual_sprite.add_child(_weapon_sprite)
	_bow_fx_node = Node2D.new()
	_bow_fx_node.name = "BowFireFx"
	_bow_fx_node.draw.connect(_draw_bow_fire_fx)
	_weapon_sprite.add_child(_bow_fx_node)
	_burn_fx_node = Node2D.new()
	_burn_fx_node.name = "BurnFx"
	_burn_fx_node.draw.connect(_draw_burn_fx)
	_visual_sprite.add_child(_burn_fx_node)


## Returns the continuous normalized aim vector used for weapon rotation and
## facing visuals across free mouse aim, aim assist, auto-aim, and replays.
func _get_weapon_aim_vector() -> Vector2:
	if _replay_aim_locked:
		var replay_vec := _explicit_aim_vector if (_explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx()) else _last_tick_aim_vector
		if not replay_vec.is_zero_approx():
			return replay_vec.normalized()
	if _fixed_tick_managed and _manual_aim_direction != Vector2i.ZERO \
			and not (_explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx()):
		return Vector2(_manual_aim_direction).normalized()
	if _explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx():
		return _explicit_aim_vector.normalized()
	if auto_target_enabled:
		if is_instance_valid(_locked_target) and grid != null:
			var target_cell := _aim_target_cell(_locked_target)
			if target_cell != Vector2i(-1, -1) and target_cell != cell:
				var delta := grid.cell_center(target_cell) - grid.cell_center(cell)
				if not delta.is_zero_approx():
					return delta.normalized()
		if not _aim_vector.is_zero_approx():
			return _aim_vector.normalized()
	elif not _replay_aim_locked and _has_active_mouse_aim():
		var delta := get_mouse_aim_world_position() - position
		if not delta.is_zero_approx():
			return resolve_aim_assist_vector(delta.normalized())
	var fallback := Vector2(facing_direction)
	return fallback.normalized() if not fallback.is_zero_approx() else Vector2.RIGHT


func get_weapon_aim_angle() -> float:
	return _get_weapon_aim_vector().angle()


func _get_bow_recoil_offset(aim_dir: Vector2) -> Vector2:
	if _bow_recoil_timer <= 0.0 or BOW_RECOIL_DURATION <= 0.0:
		return Vector2.ZERO
	var t := clampf(_bow_recoil_timer / BOW_RECOIL_DURATION, 0.0, 1.0)
	return -aim_dir * (BOW_RECOIL_DISTANCE * t * t)


func _get_bow_snap_scale() -> Vector2:
	if _bow_recoil_timer <= 0.0 or BOW_RECOIL_DURATION <= 0.0:
		return Vector2.ONE
	var t := clampf(_bow_recoil_timer / BOW_RECOIL_DURATION, 0.0, 1.0)
	var snap := t * t
	return Vector2(1.0 + 0.12 * snap, 1.0 - 0.10 * snap)


func _trigger_bow_fire_feedback() -> void:
	_bow_recoil_timer = BOW_RECOIL_DURATION
	_bow_flash_timer = BOW_MUZZLE_FLASH_DURATION
	_queue_bow_fx_redraw()


func _reset_bow_fire_feedback() -> void:
	_bow_recoil_timer = 0.0
	_bow_flash_timer = 0.0
	_queue_bow_fx_redraw()


func _queue_bow_fx_redraw() -> void:
	if _bow_fx_node != null and is_instance_valid(_bow_fx_node):
		_bow_fx_node.queue_redraw()


func _queue_burn_fx_redraw() -> void:
	if _burn_fx_node != null and is_instance_valid(_burn_fx_node):
		_burn_fx_node.queue_redraw()


func _draw_burn_fx() -> void:
	if _burn_fx_node == null or not is_instance_valid(_burn_fx_node):
		return
	if not is_burning():
		return
	var burn_phase := _anim_time * 7.5
	_burn_fx_node.draw_arc(Vector2(0.0, -4.0), 11.5 + sin(burn_phase) * 1.4, 0.0, TAU, 20, Color(1.0, 0.42, 0.08, 0.85), 1.8, true)
	for i in 3:
		var a := burn_phase + TAU * float(i) / 3.0
		_burn_fx_node.draw_circle(Vector2(cos(a) * 9.0, -6.0 + sin(a) * 5.0), 2.0, Color(1.0, 0.82, 0.25, 0.9))


func _draw_bow_fire_fx() -> void:
	if _bow_fx_node == null or not is_instance_valid(_bow_fx_node):
		return
	if _weapon_id != "bow":
		return
	if _bow_recoil_timer > 0.0 and BOW_RECOIL_DURATION > 0.0:
		var t := clampf(_bow_recoil_timer / BOW_RECOIL_DURATION, 0.0, 1.0)
		var phase := (1.0 - t) * PI * 4.5
		var nock_x := BOW_STRING_ANCHOR_X + sin(phase) * 3.0 * t
		var string_color := Color(0.94, 0.97, 1.0, 0.85 * t)
		var top_anchor := Vector2(BOW_STRING_ANCHOR_X, -BOW_STRING_HALF_HEIGHT)
		var bottom_anchor := Vector2(BOW_STRING_ANCHOR_X, BOW_STRING_HALF_HEIGHT)
		var nock := Vector2(nock_x, 0.0)
		_bow_fx_node.draw_line(top_anchor, nock, string_color, 1.2)
		_bow_fx_node.draw_line(nock, bottom_anchor, string_color, 1.2)
	if _bow_flash_timer > 0.0 and BOW_MUZZLE_FLASH_DURATION > 0.0:
		var ft := clampf(_bow_flash_timer / BOW_MUZZLE_FLASH_DURATION, 0.0, 1.0)
		var tip := BOW_TIP_LOCAL_OFFSET
		_bow_fx_node.draw_circle(tip, 3.0 * ft + 0.8, Color(1.0, 0.90, 0.58, 0.65 * ft))
		_bow_fx_node.draw_circle(tip, 1.6 * ft + 0.4, Color(1.0, 0.99, 0.92, 0.95 * ft))
		_bow_fx_node.draw_line(tip, tip + Vector2(5.5 * ft + 1.5, 0.0), Color(1.0, 0.96, 0.80, 0.88 * ft), 1.5)
		for side in [-1.0, 1.0]:
			_bow_fx_node.draw_line(
				tip,
				tip + Vector2(2.6, side * 3.0) * ft,
				Color(1.0, 0.88, 0.55, 0.78 * ft),
				1.1
			)


func is_bow_muzzle_flash_active() -> bool:
	return _bow_flash_timer > 0.0


func get_bow_recoil_timer() -> float:
	return _bow_recoil_timer


func get_bow_flash_timer() -> float:
	return _bow_flash_timer


func get_bow_muzzle_tip_world_position() -> Vector2:
	if _weapon_sprite != null and is_instance_valid(_weapon_sprite):
		return _weapon_sprite.to_global(BOW_TIP_LOCAL_OFFSET)
	return global_position + _get_weapon_aim_vector() * (WEAPON_HOLD_DISTANCE + BOW_TIP_LOCAL_OFFSET.x)


## Shared visual weapon pivot around the player's hand/torso center.
## Computes continuous 360-degree aim-following position, rotation, and
## anti-upside-down flip so bow recoil and melee swings share one pivot contract.
func _compute_weapon_pivot_transform(aim_vec: Vector2, pose: Dictionary, body_rotation: float) -> Dictionary:
	var aim_dir := aim_vec.normalized() if not aim_vec.is_zero_approx() else Vector2.RIGHT
	var aim_angle := aim_dir.angle()
	var weapon_pose_rot: float = float(pose.get("weapon_rotation", 0.0))
	var weapon_pose_off: Vector2 = pose.get("weapon_offset", Vector2.ZERO)

	if _weapon_id == "bow":
		var pivot_pos := WEAPON_PIVOT_CENTER + aim_dir * WEAPON_HOLD_DISTANCE
		var world_rot := aim_angle + weapon_pose_rot
		var aiming_left := cos(world_rot) < -0.0001
		return {
			"position": pivot_pos + _get_bow_recoil_offset(aim_dir) + weapon_pose_off,
			"rotation": world_rot - body_rotation,
			"scale": _get_bow_snap_scale(),
			"flip_h": false,
			"flip_v": aiming_left,
		}

	var weapon_aim_angle := aim_angle
	var dash_is_active := (
		is_melee()
		and _dash_visuals != null
		and is_instance_valid(_dash_visuals)
		and _dash_visuals.is_dash_active()
	)
	if dash_is_active:
		var dash_direction := Vector2(_dash_visuals.get_dash_direction())
		if not dash_direction.is_zero_approx():
			weapon_aim_angle = _get_slash_weapon_angle(
				dash_direction.angle(),
				aim_angle,
				_dash_visuals.get_progress(),
				DASH_SLASH_SWEEP_FRACTION
			)
	elif is_melee() and _swing_visual_timer > 0.0:
		var swing_progress := 1.0 - clampf(_swing_visual_timer / SWING_VISUAL_DURATION, 0.0, 1.0)
		weapon_aim_angle = _get_slash_weapon_angle(
			_swing_visual_direction.angle(),
			aim_angle,
			swing_progress,
			MELEE_SWING_SWEEP_FRACTION
		)

	var weapon_aim_dir := Vector2.from_angle(weapon_aim_angle)
	var pivot_pos := WEAPON_PIVOT_CENTER + weapon_aim_dir * WEAPON_HOLD_DISTANCE
	var aiming_left := cos(weapon_aim_angle) < -0.0001
	var world_rot := weapon_aim_angle + PI * 0.5 + (0.0 if dash_is_active else weapon_pose_rot)
	return {
		"position": pivot_pos + weapon_pose_off,
		"rotation": world_rot - body_rotation,
		"flip_h": aiming_left,
		"flip_v": false,
	}


func _get_slash_weapon_angle(
	slash_angle: float,
	aim_angle: float,
	progress: float,
	sweep_fraction: float
) -> float:
	var sweep_progress := clampf(progress / sweep_fraction, 0.0, 1.0)
	var sweep_end_angle := slash_angle + SLASH_SWEEP_ANGLE_END
	if progress <= sweep_fraction:
		return slash_angle + lerpf(SLASH_SWEEP_ANGLE_START, SLASH_SWEEP_ANGLE_END, sweep_progress)
	return lerp_angle(
		sweep_end_angle,
		aim_angle,
		smoothstep(sweep_fraction, 1.0, progress)
	)


func _update_weapon_sprite(pose: Dictionary, body_rotation: float) -> void:
	if _weapon_sprite == null or not is_instance_valid(_weapon_sprite):
		return
	_weapon_sprite.visible = _sprite_sheet != null and not _weapon_id.is_empty()
	_weapon_sprite.texture = _sprite_sheet
	_weapon_sprite.region_rect = _weapon_region
	if not _weapon_sprite.visible:
		return
	var xform := _compute_weapon_pivot_transform(_get_weapon_aim_vector(), pose, body_rotation)
	_weapon_sprite.position = xform["position"]
	_weapon_sprite.rotation = float(xform["rotation"])
	_weapon_sprite.scale = xform.get("scale", Vector2.ONE)
	_weapon_sprite.flip_h = bool(xform["flip_h"])
	_weapon_sprite.flip_v = bool(xform["flip_v"])


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	_visual_sprite.texture = _sprite_sheet
	_visual_sprite.region_enabled = _sprite_region != Rect2()
	_visual_sprite.region_rect = _sprite_region
	_visual_sprite.flip_h = _sprite_flip_h
	var base_position := get_sprite_base_offset()
	var bob_offset := _get_visual_bob_offset()
	var pose := _dash_visuals.get_pose_transform() if (_dash_visuals != null and is_instance_valid(_dash_visuals)) else {}
	var pose_scale: Vector2 = pose.get("scale", Vector2.ONE)
	var pose_rot: float = float(pose.get("rotation", 0.0))
	var pose_offset: Vector2 = pose.get("offset", Vector2.ZERO)
	var pose_tint: Color = pose.get("tint", Color.WHITE)
	var foot_anchor_y := (1.0 - pose_scale.y) * _sprite_region.size.y * 0.5
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, bob_offset + foot_anchor_y) \
		+ _get_swing_lunge_offset() \
		+ pose_offset
	_visual_sprite.scale = pose_scale
	_visual_sprite.rotation = pose_rot
	_visual_sprite.self_modulate = pose_tint
	if _burn_fx_node != null and is_instance_valid(_burn_fx_node):
		_burn_fx_node.position = -base_position
	_update_weapon_sprite(pose, pose_rot)


func _get_swing_lunge_offset() -> Vector2:
	if not is_melee() or _swing_visual_timer <= 0.0:
		return Vector2.ZERO
	var progress := 1.0 - clampf(_swing_visual_timer / SWING_VISUAL_DURATION, 0.0, 1.0)
	return _swing_visual_direction * (SLASH_LUNGE_DISTANCE * sin(progress * PI))


func _update_active_sprite_frame() -> void:
	if _is_dash_visual_active():
		_anim_state = "dash"
		_anim_frame_index = _dash_visuals.get_pose_index()
		_sprite_region = _dash_visuals.get_sprite_region(Atlas.PLAYER_SKIN_FRAMES[_skin_id])
		return

	var next_state := "idle"
	if _damage_invulnerability_timer > 0.0 or (_invulnerability_timer > 0.0 and not _suppress_dash_hit_visuals):
		next_state = "hit"
	elif _move_anim_timer > 0.0:
		next_state = "run"

	if next_state != _anim_state:
		_anim_state = next_state
		_anim_time = 0.0

	var frames: Array[Rect2] = Atlas.PLAYER_SKIN_FRAMES[_skin_id][_anim_state]
	var fps: float = RUN_ANIM_FPS if _anim_state == "run" else IDLE_ANIM_FPS
	_anim_frame_index = int(floor(_anim_time * fps)) % frames.size()
	_sprite_region = frames[_anim_frame_index]


func set_cell_blocked_checker(checker: Callable) -> void:
	_is_cell_blocked = checker


func set_locked_doors(cells: Array) -> void:
	_locked_doors.clear()
	for door_cell in cells:
		if door_cell is Vector2i:
			_locked_doors[door_cell] = true


func is_cell_passable(target_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(target_cell):
		return false
	if _locked_doors.has(target_cell):
		return false
	if _is_cell_blocked.is_valid() and bool(_is_cell_blocked.call(target_cell)):
		return false
	return true


## Line-of-sight passability only blocks on static terrain (walls and locked doors),
## not living entity occupancy, so adjacent enemies do not block diagonal auto-target LOS.
func _is_cell_los_passable(target_cell: Vector2i) -> bool:
	if grid == null or not grid.is_walkable(target_cell):
		return false
	if _locked_doors.has(target_cell):
		return false
	return true


func setup_combat(
	combat_manager: Node,
	target_provider: Callable = Callable()
) -> void:
	_combat_manager = combat_manager
	_attack_target_provider = target_provider


func set_target_provider(provider: Callable) -> void:
	_target_list_provider = provider
	update_aim()
	_request_redraw()


## Gameplay eligibility, independent of the camera.
func set_target_visibility_checker(checker: Callable) -> void:
	_target_visibility_checker = checker
	update_aim()
	_request_redraw()


## Visual filter for the reticle at the locked target's cell.
func set_reticle_visibility_checker(checker: Callable) -> void:
	_reticle_visibility_checker = checker
	_request_redraw()


func _is_target_visible_in_fog(target: Node) -> bool:
	if target == null or not is_instance_valid(target):
		return false
	return _is_target_eligible(target)


func _is_target_eligible(target: Node) -> bool:
	return not _target_visibility_checker.is_valid() or bool(_target_visibility_checker.call(target))


func set_projectile_boundary_checker(checker: Callable) -> void:
	_projectile_boundary_checker = checker


func set_invulnerability_duration(duration: float) -> void:
	invulnerability_duration = maxf(duration, 0.0)
	if invulnerability_duration == 0.0:
		_invulnerability_timer = 0.0
		_damage_invulnerability_timer = 0.0
		_suppress_dash_hit_visuals = false
		modulate.a = 1.0


func is_invulnerable() -> bool:
	return _invulnerability_timer > 0.0 or _dash_active_ticks_remaining > 0


func is_damage_invulnerable() -> bool:
	return _damage_invulnerability_timer > 0.0


func _update_invulnerability_blink() -> void:
	if _damage_invulnerability_timer > 0.0 and not _is_dash_visual_active():
		modulate.a = INVULNERABILITY_BLINK_ALPHA if int(floor(_damage_invulnerability_timer * 16.0)) % 2 == 0 else 1.0
	elif _invulnerability_timer > 0.0 and not _is_dash_visual_active() and not _suppress_dash_hit_visuals:
		modulate.a = INVULNERABILITY_BLINK_ALPHA if int(floor(_invulnerability_timer * 16.0)) % 2 == 0 else 1.0
	else:
		modulate.a = 1.0


func get_invulnerability_timer() -> float:
	return _invulnerability_timer


func set_auto_target_enabled(enabled: bool) -> void:
	if auto_target_enabled == enabled:
		return
	auto_target_enabled = enabled
	if not auto_target_enabled:
		_locked_target = null
		_last_locked_target_cell = Vector2i(-1, -1)
	update_aim()
	_update_visual_sprite()
	_request_redraw()


func is_auto_target_enabled() -> bool:
	return auto_target_enabled


static func normalize_aim_assist_mode(mode: String) -> String:
	match mode.strip_edges().to_lower():
		AIM_ASSIST_OFF:
			return AIM_ASSIST_OFF
		AIM_ASSIST_LIGHT:
			return AIM_ASSIST_LIGHT
		AIM_ASSIST_STRONG:
			return AIM_ASSIST_STRONG
		_:
			return DEFAULT_AIM_ASSIST_MODE


func set_aim_assist_mode(mode: String) -> void:
	var normalized := normalize_aim_assist_mode(mode)
	if aim_assist_mode == normalized:
		return
	aim_assist_mode = normalized
	update_aim()
	_update_visual_sprite()
	_request_redraw()


func get_aim_assist_mode() -> String:
	return aim_assist_mode


func get_aim_assist_cone_radians() -> float:
	match aim_assist_mode:
		AIM_ASSIST_LIGHT:
			return AIM_ASSIST_LIGHT_CONE_RAD
		AIM_ASSIST_STRONG:
			return AIM_ASSIST_STRONG_CONE_RAD
		_:
			return 0.0


func get_aim_assist_pull_strength() -> float:
	match aim_assist_mode:
		AIM_ASSIST_LIGHT:
			return AIM_ASSIST_LIGHT_PULL
		AIM_ASSIST_STRONG:
			return AIM_ASSIST_STRONG_PULL
		_:
			return 0.0


func set_live_mouse_aim_enabled(enabled: bool) -> void:
	_live_mouse_aim_enabled = enabled
	update_aim()
	_update_visual_sprite()
	_request_redraw()


func is_live_mouse_aim_enabled() -> bool:
	return _live_mouse_aim_enabled


func set_mouse_aim_world_position(world_pos: Vector2) -> void:
	_mouse_aim_override_active = true
	_mouse_aim_world_pos = world_pos
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	update_aim()
	_update_visual_sprite()
	_request_redraw()


func clear_mouse_aim_override() -> void:
	_mouse_aim_override_active = false
	_mouse_aim_world_pos = Vector2.ZERO
	update_aim()
	_update_visual_sprite()
	_request_redraw()


func get_mouse_aim_world_position() -> Vector2:
	if _mouse_aim_override_active:
		return _mouse_aim_world_pos
	if _explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx():
		return position + _explicit_aim_vector.normalized() * (float(DungeonGrid.CELL_SIZE) * 2.5)
	if _live_mouse_aim_enabled and is_inside_tree() and get_viewport() != null:
		return get_global_mouse_position()
	return position + Vector2(facing_direction).normalized() * (float(DungeonGrid.CELL_SIZE) * 2.0)


func set_explicit_aim_vector(aim_input: Variant) -> bool:
	if aim_input is Vector2:
		var vec := aim_input as Vector2
		if vec.is_zero_approx():
			return false
		_explicit_aim_vector_active = true
		_explicit_aim_vector = vec.normalized()
		update_aim()
		_update_visual_sprite()
		return true
	if aim_input is Vector2i:
		var dir := aim_input as Vector2i
		if dir == Vector2i.ZERO:
			return false
		_explicit_aim_vector_active = true
		_explicit_aim_vector = Vector2(dir).normalized()
		update_aim()
		_update_visual_sprite()
		return true
	return false


func clear_explicit_aim_vector() -> void:
	if not _explicit_aim_vector_active:
		return
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	update_aim()
	_update_visual_sprite()


func get_last_tick_aim_vector() -> Vector2:
	return _last_tick_aim_vector


func set_replay_aim_locked(locked: bool) -> void:
	_replay_aim_locked = locked
	if not locked:
		clear_explicit_aim_vector()


static func quantize_aim_vector(vec: Vector2) -> Vector2:
	if vec.is_zero_approx():
		return Vector2.ZERO
	var norm := vec.normalized()
	var qx := roundf(norm.x * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE
	var qy := roundf(norm.y * AIM_VECTOR_QUANTIZE_SCALE) / AIM_VECTOR_QUANTIZE_SCALE
	var q := Vector2(qx, qy)
	if q.is_zero_approx():
		return norm
	return q.normalized()


## Free mouse aim for this tick (quantized, with subtle aim assist when enabled),
## or null when Auto-Aim is on, aim is locked for replay, or no mouse aim is active.
func sample_live_mouse_aim() -> Variant:
	if auto_target_enabled or _replay_aim_locked or not _has_active_mouse_aim():
		return null
	var delta := get_mouse_aim_world_position() - position
	if delta.is_zero_approx():
		return null
	var assisted := resolve_aim_assist_vector(delta.normalized())
	var quantized := quantize_aim_vector(assisted)
	return null if quantized.is_zero_approx() else quantized


func _has_active_mouse_aim() -> bool:
	if _mouse_aim_override_active:
		return true
	return _live_mouse_aim_enabled and is_inside_tree() and get_viewport() != null


func get_locked_target() -> Node:
	return _locked_target


func has_lock_on_reticle() -> bool:
	if not auto_target_enabled or not is_alive() or grid == null or _locked_target == null:
		return false
	if not is_instance_valid(_locked_target):
		return false
	if _locked_target.has_method("is_alive") and not bool(_locked_target.is_alive()):
		return false
	if not _is_target_eligible(_locked_target):
		return false
	var target_cell := _aim_target_cell(_locked_target)
	return target_cell != Vector2i(-1, -1) and (
		not _reticle_visibility_checker.is_valid() or bool(_reticle_visibility_checker.call(target_cell))
	)


func get_lock_on_reticle_cell() -> Vector2i:
	if not has_lock_on_reticle():
		return Vector2i(-1, -1)
	return _aim_target_cell(_locked_target)


static func ensure_attack_input_action() -> void:
	if not InputMap.has_action("attack"):
		InputMap.add_action("attack", 0.2)
	var events: Array[InputEvent] = InputMap.action_get_events("attack")
	var has_left_click := false
	var has_space_key := false
	for event in events:
		if event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT:
			has_left_click = true
		elif event is InputEventKey:
			var key_event := event as InputEventKey
			if key_event.physical_keycode == KEY_J or key_event.keycode == KEY_J:
				InputMap.action_erase_event("attack", event)
			elif key_event.physical_keycode == KEY_SPACE or key_event.keycode == KEY_SPACE:
				has_space_key = true
	if not has_left_click:
		var mouse_ev := InputEventMouseButton.new()
		mouse_ev.button_index = MOUSE_BUTTON_LEFT
		InputMap.action_add_event("attack", mouse_ev)
	if not has_space_key:
		var space_ev := InputEventKey.new()
		space_ev.physical_keycode = KEY_SPACE
		space_ev.keycode = KEY_SPACE
		InputMap.action_add_event("attack", space_ev)


static func ensure_dash_input_action() -> void:
	if not InputMap.has_action("dash"):
		InputMap.add_action("dash", 0.2)
	for event in InputMap.action_get_events("dash"):
		if event is InputEventMouseButton:
			if (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
				return
	var right_mouse := InputEventMouseButton.new()
	right_mouse.button_index = MOUSE_BUTTON_RIGHT
	InputMap.action_add_event("dash", right_mouse)


static func _build_initial_skill_dict(default_value: int) -> Dictionary:
	var result := {}
	for skill_id in ActiveSkillsScript.SKILL_ORDER:
		result[skill_id] = default_value
	return result


static func ensure_skill_input_actions() -> void:
	var bindings := {
		"skill_1": KEY_Q,
		"skill_2": KEY_E,
		"skill_3": KEY_C,
	}
	for action_name in bindings:
		if not InputMap.has_action(action_name):
			InputMap.add_action(action_name, 0.2)
		var target_key: Key = bindings[action_name]
		var already_bound := false
		for event in InputMap.action_get_events(action_name):
			if event is InputEventKey:
				var key_ev := event as InputEventKey
				if key_ev.physical_keycode == target_key or key_ev.keycode == target_key:
					already_bound = true
					break
		if not already_bound:
			var key_event := InputEventKey.new()
			key_event.keycode = target_key
			key_event.physical_keycode = target_key
			InputMap.action_add_event(action_name, key_event)


func get_aim_direction() -> Vector2i:
	return update_aim()


func is_dashing() -> bool:
	return _dash_active_ticks_remaining > 0


func get_dash_cooldown_remaining() -> float:
	return float(_dash_cooldown_ticks_remaining) / 60.0


func get_dash_cooldown_ticks() -> int:
	return _dash_cooldown_ticks_remaining


## Returns read-only copies of all active skill schema dictionaries for HUD (#129) and Shop (#132).
func get_active_skills() -> Array[Dictionary]:
	var skills: Array[Dictionary] = []
	for skill_id in ActiveSkillsScript.SKILL_ORDER:
		if not ActiveSkillsScript.is_skill_available_for_character(skill_id, player_class):
			continue
		var core_required := cores_enabled or skill_id == ActiveSkillsScript.EARTHSHATTER_ID
		if not core_required or get_core_level(String(skill_id)) > 0:
			skills.append(get_skill_definition(skill_id))
	return skills


## Returns a read-only schema dictionary for [param skill_id], or {} if unknown.
func get_skill_definition(skill_id: Variant) -> Dictionary:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return {}
	var def := ActiveSkillsScript.get_definition(id)
	def["charges"] = get_skill_charges(id)
	def["cooldown_ticks"] = roundi(int(def["cooldown_ticks"]) * (1.0 - 0.1 * get_core_level("focus")))
	def["cooldown_seconds"] = float(def["cooldown_ticks"]) / ActiveSkillsScript.TICK_HZ
	def.make_read_only()
	return def


func get_skill_cooldown_ticks_remaining(skill_id: Variant) -> int:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return 0
	return maxi(int(_skill_cooldown_ticks.get(id, 0)), 0)


func get_skill_cooldown_remaining(skill_id: Variant) -> float:
	return float(get_skill_cooldown_ticks_remaining(skill_id)) / float(ActiveSkillsScript.TICK_HZ)


func get_skill_cooldown_ratio(skill_id: Variant) -> float:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return 0.0
	var def := get_skill_definition(id)
	var total_ticks := int(def.get("cooldown_ticks", 0))
	if total_ticks <= 0:
		return 0.0
	var remaining := get_skill_cooldown_ticks_remaining(id)
	return clampf(float(remaining) / float(total_ticks), 0.0, 1.0)


func get_skill_charges(skill_id: Variant) -> int:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return 0
	return maxi(int(_skill_charges.get(id, 0)), 0)


func get_skill_max_charges(skill_id: Variant) -> int:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return 0
	return maxi(int(_skill_max_charges.get(id, 1)), 1)


func is_skill_ready(skill_id: Variant) -> bool:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"" or not is_alive() or grid == null:
		return false
	if not ActiveSkillsScript.is_skill_available_for_character(id, player_class):
		return false
	if (cores_enabled or id == ActiveSkillsScript.EARTHSHATTER_ID) and get_core_level(String(id)) == 0:
		return false
	return get_skill_charges(id) > 0 and get_skill_cooldown_ticks_remaining(id) <= 0


func reset_active_skill_cooldowns() -> void:
	var changed := false
	for skill_id in ActiveSkillsScript.SKILL_ORDER:
		var max_c := get_skill_max_charges(skill_id)
		if int(_skill_cooldown_ticks.get(skill_id, 0)) != 0 or int(_skill_charges.get(skill_id, max_c)) != max_c:
			changed = true
		_skill_cooldown_ticks[skill_id] = 0
		_skill_charges[skill_id] = max_c
	if changed:
		active_skills_changed.emit()


func _step_skill_cooldowns_tick() -> void:
	var changed := false
	for skill_id in ActiveSkillsScript.SKILL_ORDER:
		var remaining := int(_skill_cooldown_ticks.get(skill_id, 0))
		if remaining > 0:
			remaining -= 1
			_skill_cooldown_ticks[skill_id] = remaining
			if remaining == 0:
				_skill_charges[skill_id] = get_skill_max_charges(skill_id)
			changed = true
	if changed:
		active_skills_changed.emit()


static func snap_vector_to_8dir(delta: Vector2) -> Vector2i:
	if delta == Vector2.ZERO:
		return Vector2i.ZERO
	var norm := delta.normalized()
	var best_dir := Vector2i.ZERO
	var best_dot: float = -2.0
	for dy in [-1, 0, 1]:
		for dx in [-1, 0, 1]:
			if dx == 0 and dy == 0:
				continue
			var candidate := Vector2i(dx, dy)
			var dot := norm.dot(Vector2(candidate).normalized())
			if dot > best_dot:
				best_dot = dot
				best_dir = candidate
	return best_dir


func _read_node_cell(node: Node) -> Vector2i:
	if node.has_method("get_cell"):
		var val: Variant = node.get_cell()
		if val is Vector2i:
			return val
	if "cell" in node:
		var prop: Variant = node.get("cell")
		if prop is Vector2i:
			return prop
	return Vector2i(-1, -1)


func _has_line_of_sight(from_cell: Vector2i, to_cell: Vector2i, check_boundary: bool = false) -> bool:
	if grid == null:
		return false
	var ray := to_cell - from_cell
	var prev_cell := from_cell
	while prev_cell != to_cell:
		var next_cell := ProjectileScript.next_ray_cell(from_cell, prev_cell, Vector2(ray))
		if next_cell.x != prev_cell.x and next_cell.y != prev_cell.y:
			if not _is_shot_path_passable(from_cell, Vector2i(next_cell.x, prev_cell.y), check_boundary):
				return false
			if not _is_shot_path_passable(from_cell, Vector2i(prev_cell.x, next_cell.y), check_boundary):
				return false
		if not _is_shot_path_passable(from_cell, next_cell, check_boundary):
			return false
		prev_cell = next_cell
	return true


func _is_shot_path_passable(from_cell: Vector2i, target_cell: Vector2i, check_boundary: bool) -> bool:
	return _is_cell_los_passable(target_cell) and (
		not check_boundary or not _projectile_boundary_checker.is_valid()
		or bool(_projectile_boundary_checker.call(from_cell, target_cell))
	)


func _is_candidate_aim_target_valid(
	target: Node,
	raw_dir: Vector2 = Vector2.ZERO,
	cone_rad: float = PI
) -> Dictionary:
	if target == null or not is_instance_valid(target) or target == self:
		return {"ok": false}
	if target.has_method("is_alive") and not bool(target.is_alive()):
		return {"ok": false}
	if not _is_target_eligible(target):
		return {"ok": false}
	var best := {"ok": false, "cell": Vector2i(-1, -1), "dist_sq": INF, "angle": INF}
	for target_cell in ProjectileScript.target_cells(target):
		if target_cell == cell or not grid.is_walkable(target_cell):
			continue
		var dist_sq := Vector2(target_cell - cell).length_squared()
		if dist_sq > PROJECTILE_RANGE * PROJECTILE_RANGE or not _has_line_of_sight(cell, target_cell, true):
			continue
		var angle := 0.0
		if not raw_dir.is_zero_approx():
			var target_delta := grid.cell_center(target_cell) - position
			if target_delta.is_zero_approx():
				continue
			angle = absf(raw_dir.angle_to(target_delta.normalized()))
			if angle > cone_rad + 0.0001:
				continue
		if dist_sq < best["dist_sq"] or (is_equal_approx(dist_sq, best["dist_sq"]) and angle < best["angle"]):
			best = {"ok": true, "cell": target_cell, "dist_sq": dist_sq, "angle": angle}
	return best


func _aim_target_cell(target: Node) -> Vector2i:
	return _is_candidate_aim_target_valid(target).get("cell", Vector2i(-1, -1))


func find_nearest_valid_target() -> Node:
	if not auto_target_enabled or grid == null or not _target_list_provider.is_valid():
		return null
	var raw_targets: Variant = _target_list_provider.call()
	if not (raw_targets is Array):
		return null
	var best_target: Node = null
	var best_dist_sq: float = INF
	for candidate in raw_targets:
		if not (candidate is Node):
			continue
		var target := candidate as Node
		var check_res := _is_candidate_aim_target_valid(target)
		if not bool(check_res.get("ok", false)):
			continue
		var dist_sq := float(check_res["dist_sq"])
		if dist_sq >= best_dist_sq:
			continue
		best_dist_sq = dist_sq
		best_target = target
	return best_target


## Returns the nearest visible enemy inside the current Aim Assist cone when
## Auto-Aim is OFF and Aim Assist is Light/Strong; null otherwise.
func find_aim_assist_target(raw_aim_vector: Vector2) -> Node:
	if auto_target_enabled or aim_assist_mode == AIM_ASSIST_OFF:
		return null
	if grid == null or not _target_list_provider.is_valid() or raw_aim_vector.is_zero_approx():
		return null
	var cone_rad := get_aim_assist_cone_radians()
	if cone_rad <= 0.0:
		return null
	var raw_dir := raw_aim_vector.normalized()
	var raw_targets: Variant = _target_list_provider.call()
	if not (raw_targets is Array):
		return null
	var best_target: Node = null
	var best_dist_sq: float = INF
	var best_angle: float = INF
	for candidate in raw_targets:
		if not (candidate is Node):
			continue
		var target := candidate as Node
		var check_res := _is_candidate_aim_target_valid(target, raw_dir, cone_rad)
		if not bool(check_res.get("ok", false)):
			continue
		var angle := float(check_res["angle"])
		var dist_sq := float(check_res["dist_sq"])
		if dist_sq < best_dist_sq or (is_equal_approx(dist_sq, best_dist_sq) and angle < best_angle):
			best_dist_sq = dist_sq
			best_angle = angle
			best_target = target
	return best_target


## Subtly bends the normalized mouse aim vector toward the nearest visible
## enemy inside the Aim Assist cone; returns raw_aim_vector.normalized() when Off
## or no eligible target lies inside the cone.
func resolve_aim_assist_vector(raw_aim_vector: Vector2) -> Vector2:
	if raw_aim_vector.is_zero_approx():
		return Vector2.ZERO
	var raw_dir := raw_aim_vector.normalized()
	var target := find_aim_assist_target(raw_dir)
	if target == null:
		return raw_dir
	var target_cell: Vector2i = _is_candidate_aim_target_valid(target, raw_dir, get_aim_assist_cone_radians())["cell"]
	var target_delta := grid.cell_center(target_cell) - position
	if target_delta.is_zero_approx():
		return raw_dir
	var strength := get_aim_assist_pull_strength()
	if strength <= 0.0:
		return raw_dir
	var angle_delta := raw_dir.angle_to(target_delta.normalized())
	return raw_dir.rotated(angle_delta * strength).normalized()


func update_aim() -> Vector2i:
	if _fixed_tick_managed and _manual_aim_direction != Vector2i.ZERO \
			and not (_explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx()):
		# A recorded 8-way aim (dash/aim key) overrides auto-aim and the mouse.
		_aim_direction = _manual_aim_direction
		_aim_vector = Vector2(_manual_aim_direction).normalized()
		_locked_target = null
		return _aim_direction
	if _explicit_aim_vector_active and not _explicit_aim_vector.is_zero_approx():
		if auto_target_enabled:
			_locked_target = find_nearest_valid_target()
			if _locked_target != null and not _is_target_visible_in_fog(_locked_target):
				_locked_target = null
		else:
			_locked_target = null
		_aim_vector = _explicit_aim_vector.normalized()
		var snapped_explicit := snap_vector_to_8dir(_aim_vector)
		_aim_direction = snapped_explicit if snapped_explicit != Vector2i.ZERO else facing_direction
		return _aim_direction

	if auto_target_enabled:
		_locked_target = find_nearest_valid_target()
		if _locked_target != null and not _is_target_visible_in_fog(_locked_target):
			_locked_target = null
		if _locked_target != null:
			var target_cell := _aim_target_cell(_locked_target)
			if target_cell != Vector2i(-1, -1) and target_cell != cell and grid != null:
				var delta := grid.cell_center(target_cell) - grid.cell_center(cell)
				if not delta.is_zero_approx():
					_aim_vector = delta.normalized()
					var snapped := snap_vector_to_8dir(_aim_vector)
					if snapped != Vector2i.ZERO:
						_aim_direction = snapped
						return _aim_direction
			var snapped_cell := snap_vector_to_8dir(Vector2(target_cell - cell))
			if snapped_cell != Vector2i.ZERO:
				_aim_direction = snapped_cell
				_aim_vector = Vector2(snapped_cell).normalized()
				return _aim_direction
	else:
		_locked_target = null
		if not _stepping_tick and not _replay_aim_locked and _has_active_mouse_aim():
			var delta := get_mouse_aim_world_position() - position
			if not delta.is_zero_approx():
				_aim_vector = resolve_aim_assist_vector(delta.normalized())
				var snapped_mouse := snap_vector_to_8dir(_aim_vector)
				_aim_direction = snapped_mouse if snapped_mouse != Vector2i.ZERO else facing_direction
				return _aim_direction

	_aim_direction = facing_direction
	_aim_vector = Vector2(facing_direction).normalized()
	return _aim_direction


## Returns the normalized aim vector toward the mouse cursor (free aim),
## the locked target's cell center (auto-aim), or the 8-directional fallback.
func get_aim_vector() -> Vector2:
	update_aim()
	if not _aim_vector.is_zero_approx():
		return _aim_vector
	return Vector2(facing_direction).normalized()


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
	if is_invulnerable():
		return {
			"ok": false,
			"hp": _current_hp,
			"defeated": _is_dead,
			"error": "Player is invulnerable",
		}

	_current_hp = maxi(_current_hp - amount, 0)
	health_changed.emit(_current_hp, _max_hp)
	damaged.emit(amount, source)
	if _current_hp == 0:
		_is_dead = true
		_earthshatter_buff_remaining = 0.0
		_invulnerability_timer = 0.0
		_damage_invulnerability_timer = 0.0
		_suppress_dash_hit_visuals = false
		modulate.a = 1.0
		died.emit(source)
	elif invulnerability_duration > 0.0:
		_invulnerability_timer = invulnerability_duration
		_damage_invulnerability_timer = invulnerability_duration
		_suppress_dash_hit_visuals = false
		_update_invulnerability_blink()
		_request_redraw()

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
	healed.emit(healing_applied)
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
	_max_hp = get_base_max_hp() + _get_max_hp_modifier(_max_hp_effects) + 20 * get_core_level("vitality")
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
	_clear_flask_effects()
	end_combat()
	_movement_slow_sources.clear()
	clear_burn()
	clear_curse()
	_lava_damage_cooldown = 0.0
	_earthshatter_buff_remaining = 0.0
	var previous_current_hp := _current_hp
	var previous_max_hp := _max_hp
	var boons_changed := (
		_attack_damage_bonus != 0
		or not is_equal_approx(_attack_interval_multiplier, 1.0)
		or _boon_attack_speed_bonus != 0.0
		or not is_equal_approx(_boon_fire_rate_multiplier, 1.0)
		or _boon_cooldown_reduction != 0.0
		or _boon_projectile_count_bonus != 0
		or _boon_pierce_count_bonus != 0
		or _boon_bounce_count_bonus != 0
	)
	boons_changed = boons_changed or not _core_levels.is_empty()
	_core_levels.clear()
	_move_tick_fraction = 0.0
	_max_hp_effects.clear()
	_attack_damage_bonus = 0
	_attack_interval_multiplier = 1.0
	_boon_attack_speed_bonus = 0.0
	_boon_fire_rate_multiplier = 1.0
	_boon_cooldown_reduction = 0.0
	_boon_projectile_count_bonus = 0
	_boon_pierce_count_bonus = 0
	_boon_bounce_count_bonus = 0
	_boon_poison_arrows = false
	_boon_room_clear_heal = 0
	_equipment_combat_stats.clear()
	_max_hp = get_base_max_hp()
	_current_hp = _max_hp
	_reset_combo()
	_is_dead = false
	_attack_cooldown = 0.0
	_attack_flash_timer = 0.0
	_attack_flash_dir = Vector2i.ZERO
	_invulnerability_timer = 0.0
	_damage_invulnerability_timer = 0.0
	_suppress_dash_hit_visuals = false
	_manual_aim_direction = Vector2i.ZERO
	_dash_active_ticks_remaining = 0
	_dash_cooldown_ticks_remaining = 0
	if _dash_visuals != null and is_instance_valid(_dash_visuals):
		_dash_visuals.reset()
	reset_active_skill_cooldowns()
	cores_changed.emit()
	active_skills_changed.emit()
	modulate.a = 1.0
	_request_redraw()

	var current_hp_changed := _current_hp != previous_current_hp
	var max_value_changed := _max_hp != previous_max_hp
	if defer_signals and (current_hp_changed or max_value_changed or boons_changed):
		call_deferred(
			"_publish_reset_hp_signals",
			current_hp_changed,
			max_value_changed,
			boons_changed
		)
	else:
		_publish_reset_hp_signals(current_hp_changed, max_value_changed, boons_changed)
	return {"ok": true, "error": ""}


func _publish_reset_hp_signals(
	current_hp_changed: bool,
	max_value_changed: bool,
	boons_changed: bool = false
) -> void:
	if max_value_changed:
		max_hp_changed.emit(_max_hp)
	if current_hp_changed:
		health_changed.emit(_current_hp, _max_hp)
	if boons_changed:
		run_boons_changed.emit()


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
	_clear_flask_effects()
	_reset_combo()
	if new_grid == null:
		return {"ok": false, "error": "grid is null"}
	if not new_grid.is_walkable(new_grid.start_cell):
		return {"ok": false, "error": "start cell is not walkable"}
	_movement_slow_sources.clear()
	clear_burn()
	clear_curse()
	_lava_damage_cooldown = 0.0
	_earthshatter_buff_remaining = 0.0
	_cooldown = 0.0
	_attack_cooldown = 0.0
	_attack_flash_timer = 0.0
	_attack_flash_dir = Vector2i.ZERO
	_invulnerability_timer = 0.0
	_damage_invulnerability_timer = 0.0
	_suppress_dash_hit_visuals = false
	_move_anim_timer = 0.0
	_anim_time = 0.0
	_anim_frame_index = 0
	grid = new_grid
	cell = grid.start_cell
	_sprite_flip_h = facing_direction.x < 0
	_invulnerability_timer = 0.0
	modulate.a = 1.0
	_locked_target = null
	_last_locked_target_cell = Vector2i(-1, -1)
	_aim_direction = facing_direction
	_manual_aim_direction = Vector2i.ZERO
	_dash_active_ticks_remaining = 0
	_dash_cooldown_ticks_remaining = 0
	reset_active_skill_cooldowns()
	_aim_vector = Vector2(facing_direction).normalized()
	_last_tick_aim_vector = _aim_vector
	_explicit_aim_vector_active = false
	_explicit_aim_vector = Vector2.ZERO
	_ensure_dash_visuals()
	_dash_visuals.reset()
	_reset_bow_fire_feedback()
	_refresh_sprite_texture()
	position = grid.cell_center(cell)
	_visual_world_position = position
	_visual_move_active = false
	_visual_fixed_walk = false
	_visual_move_ease_out = false
	_visual_move_elapsed = 0.0
	_visual_move_duration = 0.0
	_visual_bob_time = 0.0
	_update_visual_sprite()
	_request_redraw()
	return {"ok": true, "error": ""}


## Tries to move one grid step. By default only orthogonal steps are accepted
## for backward compatibility; pass allow_diagonal = true (or call try_move_8dir)
## to allow 8-directional steps with diagonal corner-cutting prevention.
## Returns {"ok": bool, "cell": Vector2i, "error": String}; on failure nothing changes.
func try_move(direction: Vector2i, allow_diagonal: bool = false) -> Dictionary:
	if not is_alive():
		return {"ok": false, "cell": cell, "error": "player is defeated"}
	if grid == null:
		return {"ok": false, "cell": cell, "error": "player is not set up"}
	if allow_diagonal:
		if direction == Vector2i.ZERO or absi(direction.x) > 1 or absi(direction.y) > 1:
			return {"ok": false, "cell": cell, "error": "direction must be one 8-directional step"}
	else:
		if absi(direction.x) + absi(direction.y) != 1:
			return {"ok": false, "cell": cell, "error": "direction must be one orthogonal step"}
	facing_direction = direction
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	_request_redraw()
	var target := cell + direction
	if not is_cell_passable(target):
		_notify_locked_door_bump(direction)
		return {"ok": false, "cell": cell, "error": "blocked"}
	if direction.x != 0 and direction.y != 0:
		var side_x := cell + Vector2i(direction.x, 0)
		var side_y := cell + Vector2i(0, direction.y)
		if not is_cell_passable(side_x) or not is_cell_passable(side_y):
			_notify_locked_door_bump(direction)
			return {"ok": false, "cell": cell, "error": "blocked"}
	_enter_cell(target)
	return {"ok": true, "cell": cell, "error": ""}


func _notify_locked_door_bump(direction: Vector2i) -> void:
	var candidates: Array[Vector2i] = [cell + direction]
	if direction.x != 0 and direction.y != 0:
		candidates.append(cell + Vector2i(direction.x, 0))
		candidates.append(cell + Vector2i(0, direction.y))
	for candidate in candidates:
		if grid.is_cell_locked(candidate) or _locked_doors.has(candidate):
			locked_door_bumped.emit(candidate)
			return


## Puts the player on [param target], which the caller already checked.
func _enter_cell(target: Vector2i) -> void:
	var old_cell := cell
	cell = target
	_move_anim_timer = MOVE_INTERVAL * 1.1
	if not is_dashing() and _is_dash_visual_active():
		_dash_visuals.transition_to_run()
	_update_active_sprite_frame()
	var from_visual_world := _get_rendered_movement_world_position()
	position = grid.cell_center(cell)
	_start_visual_move(from_visual_world, position, MOVE_INTERVAL / get_movement_speed_multiplier())
	moved.emit(cell)
	cell_changed.emit(old_cell, cell)
	update_aim()


## Convenience wrapper for 8-directional movement with corner-cutting prevention.
func try_move_8dir(direction: Vector2i) -> Dictionary:
	return try_move(direction, true)


## Resolves 8-directional player movement with wall sliding.
## When a diagonal step is blocked along one axis, slides along the unobstructed
## orthogonal axis at normal movement speed without cutting corners or passing
## through walls.
func _try_move_with_slide(direction: Vector2i) -> Dictionary:
	if not is_alive() or grid == null:
		return try_move(direction, true)
	if direction.x != 0 and direction.y != 0:
		var side_x := cell + Vector2i(direction.x, 0)
		var side_y := cell + Vector2i(0, direction.y)
		var diag_target := cell + direction
		var x_passable := is_cell_passable(side_x)
		var y_passable := is_cell_passable(side_y)
		if x_passable and y_passable and is_cell_passable(diag_target):
			return try_move(direction, true)
		if x_passable:
			return try_move(Vector2i(direction.x, 0), false)
		if y_passable:
			return try_move(Vector2i(0, direction.y), false)
	return try_move(direction, true)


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
		_attack_cooldown = get_attack_interval()
		_trigger_attack_flash(facing_direction)
		attack_triggered.emit(facing_direction)
		attack_succeeded.emit(0 if is_melee() else -1)
	return result


func _reset_combo() -> void:
	_combo_step = -1
	_combo_ticks_remaining = 0
	_swing_visual_timer = 0.0
	_reset_bow_fire_feedback()


## Swings the melee weapon along the aim direction. Main hits everything in the
## cells of melee_swung. The third swing in a row is a stronger finisher.
func swing_melee() -> Dictionary:
	if not is_alive():
		return _attack_failure("player is defeated")
	if _attack_cooldown > 0.0:
		return _attack_failure("attack_on_cooldown")
	if grid == null:
		return _attack_failure("player is not set up")
	var direction := update_aim()
	if direction == Vector2i.ZERO:
		return _attack_failure("invalid_direction")
	_combo_step = (_combo_step + 1) % MeleeAttackScript.COMBO_LENGTH if _combo_ticks_remaining > 0 else 0
	_combo_ticks_remaining = MeleeAttackScript.COMBO_WINDOW_TICKS
	_attack_cooldown = get_attack_interval()
	_swing_visual_timer = SWING_VISUAL_DURATION
	_swing_visual_direction = Vector2(direction).normalized()
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	var damage := MeleeAttackScript.swing_damage(get_attack_damage(), _combo_step)
	var extra_reach := WarriorSkillsScript.EARTHSHATTER_BUFF_BONUS_REACH if is_earthshatter_buff_active() else 0
	var cells := MeleeAttackScript.arc_cells(
		cell, direction, _is_cell_los_passable, _can_blade_reach, _combo_step, get_core_level("wide_slash"), extra_reach
	)
	attack_triggered.emit(direction)
	_resolving_melee = true
	melee_swung.emit(direction, cells, damage, _combo_step)
	_resolving_melee = false
	attack_succeeded.emit(_combo_step)
	return {"ok": true, "error": "", "damage": damage, "cells": cells, "combo_step": _combo_step}


## Solid cells are allowed here: a crate is solid and can be broken.
func _can_blade_reach(target_cell: Vector2i) -> bool:
	return not _locked_doors.has(target_cell) and (
		not _projectile_boundary_checker.is_valid()
		or bool(_projectile_boundary_checker.call(cell, target_cell))
	)


func _can_earthshatter_reach(target_cell: Vector2i) -> bool:
	if not _can_blade_reach(target_cell):
		return false
	var ray := target_cell - cell
	var previous := cell
	while previous != target_cell:
		var next := ProjectileScript.next_ray_cell(cell, previous, Vector2(ray))
		if not _is_cell_los_passable(next):
			return false
		previous = next
	return true


func _trigger_attack_flash(direction: Vector2i) -> void:
	_attack_flash_dir = direction
	_attack_flash_timer = ATTACK_FLASH_DURATION
	_request_redraw()


func _attack_failure(error: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"damage": 0,
		"target_hp": 0,
	}


## Fires one or more projectiles along aim direction (symmetric spread for multi-shot),
## respecting attack cooldown and passing equipment/boon damage, pierce, and bounce stats.
## Returns {"ok": bool, "error": String, "projectile": Projectile or null, "projectiles": Array}.
func fire_projectile(
	combat_manager: Node = null,
	target_provider: Callable = Callable(),
	projectile_parent: Node = null
) -> Dictionary:
	if not is_alive():
		return {"ok": false, "error": "player is defeated", "projectile": null, "projectiles": []}
	if _attack_cooldown > 0.0:
		return {"ok": false, "error": "attack_on_cooldown", "projectile": null, "projectiles": []}
	if grid == null:
		return {"ok": false, "error": "player is not set up", "projectile": null, "projectiles": []}
	var fire_dir: Vector2i = update_aim()
	if fire_dir == Vector2i.ZERO or absi(fire_dir.x) > 1 or absi(fire_dir.y) > 1:
		return {"ok": false, "error": "invalid_direction", "projectile": null, "projectiles": []}
	var fire_vector := get_aim_vector()

	var active_combat: Node = (
		combat_manager if combat_manager != null else _combat_manager
	)
	var active_provider: Callable = (
		target_provider if target_provider.is_valid() else _attack_target_provider
	)
	# Aim at the locked target's cell centre so off-axis shots do not graze past it.
	if is_instance_valid(_locked_target):
		var aim_offset: Vector2i = _aim_target_cell(_locked_target) - cell
		if aim_offset != Vector2i.ZERO:
			fire_vector = Vector2(aim_offset).normalized()
	var count: int = get_projectile_count()
	var dmg: int = get_attack_damage()
	var pierce: int = get_projectile_pierce_count()
	var bounce: int = get_projectile_bounce_count()
	var parent_node: Node = projectile_parent if projectile_parent != null else get_parent()
	var spawned_res := _spawn_projectile_spread(
		fire_vector,
		_spread_angles_for_count(count),
		dmg,
		PROJECTILE_RANGE,
		pierce,
		bounce,
		active_combat,
		active_provider,
		parent_node
	)
	if not bool(spawned_res.get("ok", false)):
		return {
			"ok": false,
			"error": str(spawned_res.get("error", "projectile_setup_failed")),
			"projectile": null,
			"projectiles": [],
		}
	var spawned: Array = spawned_res["projectiles"]
	var primary_projectile: Node = spawned[spawned.size() / 2]
	_attack_cooldown = get_attack_interval()
	if not is_melee():
		_trigger_bow_fire_feedback()
	attack_triggered.emit(fire_dir)
	for proj in spawned:
		projectile_fired.emit(proj, fire_dir)
	attack_succeeded.emit(-1)
	return {"ok": true, "error": "", "projectile": primary_projectile, "projectiles": spawned}


func _spread_angles_for_count(count: int) -> Array[float]:
	var angles: Array[float] = []
	for i in range(count):
		var offset_index: float = float(i) - float(count - 1) * 0.5
		angles.append(offset_index * MULTISHOT_SPREAD_STEP_RAD)
	return angles


func _spawn_projectile_spread(
	base_vector: Vector2,
	angles: Array[float],
	dmg: int,
	range_cells: float,
	pierce: int,
	bounce: int,
	active_combat: Node,
	active_provider: Callable,
	parent_node: Node,
	explosion_radius: float = 0.0,
	vfx_style: StringName = &"arrow"
) -> Dictionary:
	var spawned: Array = []
	for angle_offset in angles:
		var shot_velocity_dir := base_vector.rotated(angle_offset)
		var projectile := ProjectileScript.new()
		var setup_res: Dictionary = projectile.setup(
			self,
			shot_velocity_dir,
			grid,
			active_combat,
			dmg,
			range_cells,
			active_provider,
			Callable(self, "is_cell_passable"),
			_projectile_boundary_checker,
			pierce,
			bounce
		)
		if not setup_res.get("ok", false):
			projectile.free()
			for p in spawned:
				if is_instance_valid(p):
					p.free()
			return {
				"ok": false,
				"error": str(setup_res.get("error", "projectile_setup_failed")),
				"projectiles": [],
			}
		projectile.explosion_radius_cells = explosion_radius
		projectile.vfx_style = vfx_style
		projectile.poisonous = has_poison_boon()
		projectile.set_fixed_tick_managed(true)
		if parent_node != null:
			parent_node.add_child(projectile)
		spawned.append(projectile)
	return {"ok": true, "error": "", "projectiles": spawned}


func _resolve_skill_aim() -> Dictionary:
	var fire_dir: Vector2i = update_aim()
	if fire_dir == Vector2i.ZERO or absi(fire_dir.x) > 1 or absi(fire_dir.y) > 1:
		return {"ok": false, "dir": Vector2i.ZERO, "vec": Vector2.ZERO}
	var fire_vector := get_aim_vector()
	if is_instance_valid(_locked_target):
		var aim_offset: Vector2i = _aim_target_cell(_locked_target) - cell
		if aim_offset != Vector2i.ZERO:
			fire_vector = Vector2(aim_offset).normalized()
	if fire_vector.is_zero_approx():
		fire_vector = Vector2(fire_dir).normalized()
	var snapped := snap_vector_to_8dir(fire_vector)
	if snapped != Vector2i.ZERO:
		fire_dir = snapped
	return {"ok": true, "dir": fire_dir, "vec": fire_vector.normalized()}


## Triggers an active skill by ID (e.g., &"fan_shot" or &"explosive_arrow").
## Enforces cooldowns strictly on 60 Hz fixed ticks and supports both Ranger and Warrior.
func use_active_skill(
	skill_id: Variant,
	combat_manager: Node = null,
	target_provider: Callable = Callable(),
	projectile_parent: Node = null
) -> Dictionary:
	var id := ActiveSkillsScript.normalize_skill_id(skill_id)
	if id == &"":
		return {"ok": false, "error": "unknown_skill", "skill_id": id, "projectiles": []}
	if not ActiveSkillsScript.is_skill_available_for_character(id, player_class):
		return {"ok": false, "error": "skill_unavailable_for_character", "skill_id": id, "projectiles": []}
	if (cores_enabled or id == ActiveSkillsScript.EARTHSHATTER_ID) and get_core_level(String(id)) == 0:
		return {"ok": false, "error": "skill_locked", "skill_id": id, "projectiles": []}
	if not is_alive():
		return {"ok": false, "error": "player is defeated", "skill_id": id, "projectiles": []}
	if grid == null:
		return {"ok": false, "error": "player is not set up", "skill_id": id, "projectiles": []}
	if get_skill_cooldown_ticks_remaining(id) > 0 or get_skill_charges(id) <= 0:
		return {"ok": false, "error": "skill_on_cooldown", "skill_id": id, "projectiles": []}

	var aim_res := _resolve_skill_aim()
	if not bool(aim_res["ok"]):
		return {"ok": false, "error": "invalid_direction", "skill_id": id, "projectiles": []}
	var fire_dir: Vector2i = aim_res["dir"]
	var fire_vector: Vector2 = aim_res["vec"]
	if fire_dir.x != 0:
		_sprite_flip_h = fire_dir.x < 0

	if id == ActiveSkillsScript.ARROW_RAIN_ID:
		return _cast_arrow_rain(id, fire_vector)

	var active_combat: Node = combat_manager if combat_manager != null else _combat_manager
	var active_provider: Callable = target_provider if target_provider.is_valid() else _attack_target_provider
	var parent_node: Node = projectile_parent if projectile_parent != null else get_parent()

	var melee_class := is_melee()
	var dmg: int = get_attack_damage()
	var angles: Array[float] = []
	var range_cells: float = PROJECTILE_RANGE
	var pierce: int = 0
	var bounce: int = 0
	var explosion_radius: float = 0.0
	var vfx_style: StringName = &"arrow"

	if id == ActiveSkillsScript.FAN_SHOT_ID:
		var extra_projectiles := maxi(get_projectile_count() - 1, 0)
		angles = ActiveSkillsScript.fan_shot_angles(ActiveSkillsScript.FAN_SHOT_BASE_COUNT, extra_projectiles)
		if melee_class:
			range_cells = ActiveSkillsScript.FAN_SHOT_WARRIOR_RANGE_CELLS
			pierce = 1
			vfx_style = &"blade_fan"
			_swing_visual_timer = SWING_VISUAL_DURATION
			_swing_visual_direction = fire_vector
			CombatVfxScript.spawn(self, &"slash", get_visual_center(), fire_vector, 1.1)
		else:
			range_cells = PROJECTILE_RANGE
			pierce = get_projectile_pierce_count()
			bounce = get_projectile_bounce_count()
			vfx_style = &"arrow"
			_trigger_bow_fire_feedback()
	elif id == ActiveSkillsScript.EXPLOSIVE_ARROW_ID:
		angles = [0.0]
		dmg = ActiveSkillsScript.explosive_arrow_damage(dmg, melee_class)
		explosion_radius = ActiveSkillsScript.EXPLOSIVE_ARROW_RADIUS_CELLS
		if melee_class:
			range_cells = ActiveSkillsScript.EXPLOSIVE_ARROW_WARRIOR_RANGE_CELLS
			vfx_style = &"bomb"
			_swing_visual_timer = SWING_VISUAL_DURATION
			_swing_visual_direction = fire_vector
		else:
			range_cells = PROJECTILE_RANGE
			vfx_style = &"explosive_arrow"
			_trigger_bow_fire_feedback()

	if id != ActiveSkillsScript.EARTHSHATTER_ID:
		dmg = roundi(dmg * (1.0 + 0.25 * maxi(get_core_level(String(id)) - 1, 0)))
	var spawned: Array = []
	var skill_cells: Array[Vector2i] = []
	if id == ActiveSkillsScript.EARTHSHATTER_ID:
		dmg = WarriorSkillsScript.earthshatter_damage(dmg, get_core_level(String(id)))
		skill_cells = WarriorSkillsScript.earthshatter_cells(cell, Callable(self, "_can_earthshatter_reach"))
		# The skill already picked its cells; without this only adjacent enemies are hit.
		_resolving_skill_aoe = true
		active_skill_attack_requested.emit(id, skill_cells, dmg)
		_resolving_skill_aoe = false
		_earthshatter_buff_remaining = WarriorSkillsScript.EARTHSHATTER_BUFF_DURATION
	else:
		var spawn_res := _spawn_projectile_spread(
			fire_vector,
			angles,
			dmg,
			range_cells,
			pierce,
			bounce,
			active_combat,
			active_provider,
			parent_node,
			explosion_radius,
			vfx_style
		)
		if not bool(spawn_res.get("ok", false)):
			return {
				"ok": false,
				"error": str(spawn_res.get("error", "projectile_setup_failed")),
				"skill_id": id,
				"projectiles": [],
			}
		spawned = spawn_res["projectiles"]
	var def := get_skill_definition(id)
	var remaining_charges := maxi(get_skill_charges(id) - 1, 0)
	_skill_charges[id] = remaining_charges
	if remaining_charges == 0:
		_skill_cooldown_ticks[id] = int(def["cooldown_ticks"])
	active_skill_triggered.emit(id, fire_vector)
	active_skills_changed.emit()
	for proj in spawned:
		projectile_fired.emit(proj, fire_dir)
	attack_succeeded.emit(-1)
	return {
		"ok": true,
		"error": "",
		"skill_id": id,
		"projectile": spawned[spawned.size() / 2] if not spawned.is_empty() else null,
		"projectiles": spawned,
		"cells": skill_cells,
	}


func _cast_arrow_rain(id: StringName, fire_vector: Vector2) -> Dictionary:
	var raw_targets: Variant = _target_list_provider.call() if _target_list_provider.is_valid() else []
	var candidates: Array = raw_targets if raw_targets is Array else []
	var target_center := RangerSkillsScript.select_target_center(
		global_position,
		fire_vector,
		candidates,
		RangerSkillsScript.CAST_RANGE,
		RangerSkillsScript.FALLBACK_DISTANCE,
		Callable(self, "_is_target_eligible"),
		self
	)
	var skill_level := maxi(get_core_level(String(id)), 1)
	var base_char_dmg := maxi(int(_character.get("attack_damage", BASE_ATTACK_DAMAGE)), 1)
	var wave_damage := RangerSkillsScript.compute_wave_damage(get_attack_damage(), base_char_dmg)
	var zone := RangerSkillsScript.create_zone(target_center, skill_level, wave_damage, self)

	var def := get_skill_definition(id)
	var remaining_charges := maxi(get_skill_charges(id) - 1, 0)
	_skill_charges[id] = remaining_charges
	if remaining_charges == 0:
		_skill_cooldown_ticks[id] = int(def["cooldown_ticks"])
	active_skill_triggered.emit(id, fire_vector)
	arrow_rain_cast.emit(zone)
	active_skills_changed.emit()
	return {
		"ok": true,
		"error": "",
		"skill_id": id,
		"projectile": null,
		"projectiles": [],
		"zone": zone,
	}


func _input(event: InputEvent) -> void:
	if _replay_aim_locked or auto_target_enabled:
		return
	if event is InputEventMouseMotion or event is InputEventMouseButton:
		if not _live_mouse_aim_enabled:
			_live_mouse_aim_enabled = true
		update_aim()
		_update_visual_sprite()


func _process(delta: float) -> void:
	var visual_delta := HitstopControllerScript.visual_delta(delta)
	if not _fixed_tick_managed:
		_cooldown = maxf(_cooldown - delta, 0.0)
		if get_core_level("swiftness") > 0 and _cooldown < 0.000001:
			_cooldown = 0.0
		_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
		if _attack_flash_timer > 0.0:
			_attack_flash_timer = maxf(_attack_flash_timer - visual_delta, 0.0)
		if _damage_invulnerability_timer > 0.0:
			_damage_invulnerability_timer = maxf(_damage_invulnerability_timer - delta, 0.0)
		if _lava_damage_cooldown > 0.0:
			_lava_damage_cooldown = maxf(_lava_damage_cooldown - delta, 0.0)
		_step_burn(delta)
		_step_curse(delta)
		if _invulnerability_timer > 0.0:
			_invulnerability_timer = maxf(_invulnerability_timer - delta, 0.0)
			if _invulnerability_timer <= 0.0 and not is_dashing():
				_suppress_dash_hit_visuals = false
			_update_invulnerability_blink()
			queue_redraw()
		else:
			if not is_dashing():
				_suppress_dash_hit_visuals = false
			_update_invulnerability_blink()
		if _move_anim_timer > 0.0:
			_move_anim_timer = maxf(_move_anim_timer - visual_delta, 0.0)

	advance_visual_frame(visual_delta, visual_delta)
	if _fixed_tick_managed:
		return
	var prev_target := _locked_target
	var prev_aim := _aim_direction
	var prev_aim_vec := _aim_vector
	update_aim()
	if _locked_target != prev_target or _aim_direction != prev_aim or not _aim_vector.is_equal_approx(prev_aim_vec):
		_update_visual_sprite()
		_request_redraw()
	if _cooldown <= 0.0 and is_alive():
		var direction := _read_direction()
		if direction != Vector2i.ZERO:
			var move_result := _try_move_with_slide(direction)
			if move_result.get("ok", false):
				_cooldown = _next_move_interval()
				if get_core_level("swiftness") > 0:
					_visual_move_duration = _cooldown


func _next_move_interval() -> float:
	var interval := MOVE_INTERVAL / get_movement_speed_multiplier()
	var core_level := get_core_level("swiftness")
	if core_level == 0:
		return interval
	var exact_ticks := ceilf(interval * 60.0) / (1.0 + 0.08 * core_level) + _move_tick_fraction
	var ticks := floori(exact_ticks + 0.000001)
	_move_tick_fraction = exact_ticks - ticks
	return float(ticks) / 60.0


func refresh_aim_visual() -> void:
	if _stepping_tick:
		return
	_update_visual_sprite()


## [param delta] stops during hitstop; [param swing_delta] is real time, because the
## blade still has to reach the target while the picture holds (Issue #175).
func advance_visual_frame(delta: float, movement_delta: float, swing_delta: float = -1.0) -> void:
	advance_visual_movement(movement_delta)
	_update_invulnerability_blink()
	var previous_region := _sprite_region
	_anim_time += delta
	_update_active_sprite_frame()
	if _sprite_sheet != null and _sprite_region != previous_region:
		_request_redraw()
	var had_bow_fx := _bow_recoil_timer > 0.0 or _bow_flash_timer > 0.0
	_swing_visual_timer = maxf(_swing_visual_timer - (delta if swing_delta < 0.0 else swing_delta), 0.0)
	_bow_recoil_timer = maxf(_bow_recoil_timer - delta, 0.0)
	_bow_flash_timer = maxf(_bow_flash_timer - delta, 0.0)
	if had_bow_fx or _bow_recoil_timer > 0.0 or _bow_flash_timer > 0.0:
		_queue_bow_fx_redraw()
	if not is_dashing() and (_has_active_mouse_aim() or auto_target_enabled or _explicit_aim_vector_active or _replay_aim_locked):
		var aim_vec := _get_weapon_aim_vector()
		if absf(aim_vec.x) > 0.05:
			var next_flip := aim_vec.x < 0.0
			if next_flip != _sprite_flip_h:
				_sprite_flip_h = next_flip
				_request_redraw()
	_update_visual_sprite()
	if _dash_cooldown_ticks_remaining > 0 or _dash_bar_visible:
		_dash_bar_visible = _dash_cooldown_ticks_remaining > 0
		queue_redraw()
	if _get_slow_multiplier() < 1.0 or speed_boost_ticks_remaining > 0:
		queue_redraw()
	if is_burning():
		_queue_burn_fx_redraw()
	_update_lock_on_reticle_visual(delta)


func get_lock_on_reticle_alpha() -> float:
	if has_lock_on_reticle():
		return 1.0
	return _reticle_fade_alpha


func is_lock_on_reticle_visible() -> bool:
	return has_lock_on_reticle() or (_reticle_fade_alpha > 0.0 and _reticle_has_last_pos)


func _compute_ground_footprint(world_center: Vector2, rendered_size: Vector2, is_boss: bool) -> Dictionary:
	var width_ratio := (
		LOCK_RETICLE_BOSS_FOOTPRINT_WIDTH_RATIO if is_boss else LOCK_RETICLE_ENEMY_FOOTPRINT_WIDTH_RATIO
	)
	var half_w := maxf(rendered_size.x * width_ratio * 0.5, 8.0)
	var half_h := clampf(
		half_w * LOCK_RETICLE_GROUND_ASPECT,
		LOCK_RETICLE_GROUND_MIN_HALF_HEIGHT,
		LOCK_RETICLE_GROUND_MAX_HALF_HEIGHT
	)
	var feet_y := world_center.y + rendered_size.y * 0.5
	var ground_center := Vector2(world_center.x, feet_y - half_h * 0.35)
	return {"center": ground_center, "half_extents": Vector2(half_w, half_h)}


func _compute_target_reticle_bounds(target: Node) -> Dictionary:
	var cell_px := float(DungeonGrid.CELL_SIZE)
	var world_center := Vector2.ZERO
	var is_boss := target != null and is_instance_valid(target) and target.has_method("is_phase_two")
	if target == null or not is_instance_valid(target):
		return {"center": world_center, "half_extents": Vector2(10.0, LOCK_RETICLE_GROUND_MIN_HALF_HEIGHT)}

	var sprite: Sprite2D = target.get_node_or_null("VisualSprite") as Sprite2D
	if sprite == null:
		var raw_sprite: Variant = target.get("_visual_sprite")
		if raw_sprite is Sprite2D and is_instance_valid(raw_sprite):
			sprite = raw_sprite as Sprite2D

	if sprite != null and is_instance_valid(sprite):
		var sprite_scale := Vector2(absf(sprite.scale.x), absf(sprite.scale.y))
		var tex_size := Vector2.ZERO
		if sprite.region_enabled and sprite.region_rect.size.x > 0.0 and sprite.region_rect.size.y > 0.0:
			tex_size = sprite.region_rect.size
		elif sprite.texture != null:
			tex_size = sprite.texture.get_size()

		if sprite.is_inside_tree():
			world_center = sprite.global_position
		elif target is Node2D:
			world_center = (target as Node2D).position + sprite.position

		if sprite.offset != Vector2.ZERO:
			var offset_scaled := Vector2(
				sprite.offset.x * (-sprite_scale.x if sprite.flip_h else sprite_scale.x),
				sprite.offset.y * (-sprite_scale.y if sprite.flip_v else sprite_scale.y)
			)
			world_center += offset_scaled

		if not sprite.centered and tex_size != Vector2.ZERO:
			world_center += Vector2(tex_size.x * sprite_scale.x * 0.5, tex_size.y * sprite_scale.y * 0.5)

		if tex_size.x > 0.0 and tex_size.y > 0.0:
			var rendered_size := Vector2(tex_size.x * sprite_scale.x, tex_size.y * sprite_scale.y)
			return _compute_ground_footprint(world_center, rendered_size, is_boss)

	# Fallback when no VisualSprite texture is loaded (e.g. headless unit tests before _ready).
	var visual_world: Variant = target.get("_visual_world_position")
	if visual_world is Vector2 and (visual_world as Vector2) != Vector2.ZERO:
		world_center = visual_world as Vector2
	elif target is Node2D:
		var t2d := target as Node2D
		world_center = t2d.global_position if t2d.is_inside_tree() else t2d.position
	elif grid != null:
		world_center = grid.cell_center(get_lock_on_reticle_cell())

	var fallback_size := (
		Vector2.ONE * (cell_px * (2.65 if target.has_method("get_phase_label") else 2.25))
		if is_boss
		else Vector2.ONE * (cell_px * 0.8)
	)
	return _compute_ground_footprint(world_center, fallback_size, is_boss)


func _update_lock_on_reticle_visual(delta: float) -> void:
	if delta <= 0.0:
		return
	if has_lock_on_reticle():
		var bounds := _compute_target_reticle_bounds(_locked_target)
		_reticle_fade_alpha = 1.0
		_reticle_last_world_pos = bounds["center"]
		_reticle_last_half_extents = bounds["half_extents"]
		_reticle_has_last_pos = true
		_reticle_anim_time += delta
		queue_redraw()
	elif _reticle_fade_alpha > 0.0:
		_reticle_fade_alpha = maxf(_reticle_fade_alpha - delta / LOCK_RETICLE_FADE_DURATION, 0.0)
		if _reticle_fade_alpha <= 0.0:
			_reticle_has_last_pos = false
		queue_redraw()


func advance_visual_movement(delta: float) -> void:
	_sync_visual_position_after_external_reset()
	_update_visual_move(delta)
	# Dash poses and effects follow the same frame slices as dash movement.
	if _dash_visuals != null and is_instance_valid(_dash_visuals):
		_dash_visuals.advance(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func _start_visual_move(from_world: Vector2, target_world: Vector2, duration: float) -> void:
	_visual_move_from = from_world - Vector2(0.0, _get_visual_bob_offset())
	_visual_move_to = target_world
	_visual_move_elapsed = 0.0
	_visual_move_duration = maxf(duration, 0.001)
	_visual_move_active = true
	_visual_fixed_walk = false
	_visual_move_ease_out = false
	_visual_world_position = _visual_move_from
	_update_visual_sprite()


func _update_visual_move(delta: float) -> void:
	if _visual_move_active:
		_visual_move_elapsed = minf(_visual_move_elapsed + delta, _visual_move_duration)
		var ratio := _visual_move_elapsed / _visual_move_duration
		var factor := DashVisualsScript.ease_out_cubic(ratio) if _visual_move_ease_out else ratio
		_visual_world_position = _visual_move_from.lerp(_visual_move_to, factor)
		if ratio >= 1.0:
			_visual_world_position = _visual_move_to
			_visual_move_active = false
			_visual_move_ease_out = false
			if not _visual_fixed_walk:
				_visual_bob_time = 0.0
	if _is_dash_visual_active():
		if _visual_bob_time != 0.0:
			_visual_bob_time = 0.0
	elif _visual_move_active or _move_anim_timer > 0.0:
		_visual_bob_time += delta
	elif _visual_bob_time != 0.0:
		_visual_bob_time = 0.0


func _get_visual_bob_offset() -> float:
	if _is_dash_visual_active():
		return 0.0
	if _visual_move_active or _move_anim_timer > 0.0:
		return sin(_visual_bob_time * TAU * VISUAL_BOB_FREQUENCY) * VISUAL_BOB_AMPLITUDE
	return 0.0


func _get_rendered_movement_world_position() -> Vector2:
	return _visual_world_position + Vector2(0.0, _get_visual_bob_offset())


func _sync_visual_position_after_external_reset() -> void:
	if _visual_move_active:
		if position != _visual_move_to:
			_visual_world_position = position
			_visual_move_active = false
			_visual_fixed_walk = false
			_visual_move_ease_out = false
			_visual_move_elapsed = 0.0
			_visual_move_duration = 0.0
			_visual_bob_time = 0.0
	elif _visual_world_position != position:
		_visual_world_position = position
		_visual_bob_time = 0.0


func _try_dash(direction: Vector2i, delta: float) -> bool:
	if grid == null or not is_alive():
		return false
	if direction == Vector2i.ZERO:
		return false
	direction = Vector2i(clampi(direction.x, -1, 1), clampi(direction.y, -1, 1))
	if absi(direction.x) > 1 or absi(direction.y) > 1:
		return false

	_dash_active_ticks_remaining = DASH_ACTIVE_TICKS
	var from_cell := cell
	var slashed_cells: Array[Vector2i] = []
	var moved_any := false
	if is_melee():
		slashed_cells = _dash_through_enemies(direction)
		moved_any = cell != from_cell or not slashed_cells.is_empty()
	else:
		for step_index in range(int(_character["dash_cells"])):
			var move_result: Dictionary = try_move(direction, true)
			if not bool(move_result.get("ok", false)):
				break
			moved_any = true
	if not moved_any:
		_dash_active_ticks_remaining = 0
		return false

	var dash_cd := DASH_COOLDOWN_TICKS
	if is_earthshatter_buff_active():
		dash_cd = maxi(roundi(float(DASH_COOLDOWN_TICKS) * WarriorSkillsScript.EARTHSHATTER_BUFF_DASH_COOLDOWN_MULT), 1)
	_dash_cooldown_ticks_remaining = dash_cd
	_invulnerability_timer = maxf(_invulnerability_timer, delta * float(DASH_ACTIVE_TICKS))
	modulate.a = INVULNERABILITY_BLINK_ALPHA
	_request_redraw()
	dash_started.emit(direction)
	if is_melee():
		# A Rusher can stand on the starting cell.
		slashed_cells.append(from_cell)
		_resolving_melee = true
		melee_dashed.emit(from_cell, slashed_cells, roundi(get_attack_damage() * (1.0 + 0.4 * get_core_level("dash_slash"))))
		_resolving_melee = false
	return true


## Melee dash: jumps over living enemies and lands on the farthest free cell.
## Walls, crates and locked doors still stop it. Returns the enemy cells crossed;
## with no free cell behind them the player strikes and stays in place.
func _dash_through_enemies(direction: Vector2i) -> Array[Vector2i]:
	facing_direction = direction
	if direction.x != 0:
		_sprite_flip_h = direction.x < 0
	var crossed: Array[Vector2i] = []
	var at := cell
	var is_diagonal := direction.x != 0 and direction.y != 0
	var perp := Vector2i(-direction.y, direction.x)
	for step_index in range(int(_character["dash_cells"])):
		var next := at + direction
		if not is_alive() or not _is_shot_path_passable(cell, next, true):
			break
		if is_diagonal and (
			not _is_cell_los_passable(at + Vector2i(direction.x, 0))
			or not _is_cell_los_passable(at + Vector2i(0, direction.y))
		):
			break
		var target: Node = _attack_target_provider.call(next) if _attack_target_provider.is_valid() else null
		if target != null:
			_append_unique_dash_cell(crossed, next)
			if is_diagonal:
				_append_dash_side_cell(crossed, at + Vector2i(direction.x, 0))
				_append_dash_side_cell(crossed, at + Vector2i(0, direction.y))
			else:
				_append_dash_side_cell(crossed, next + perp)
				_append_dash_side_cell(crossed, next - perp)
			if not target.has_method("get_hurtbox_cells") or _read_node_cell(target) == next:
				at = next
				continue
		if is_cell_passable(next):
			_enter_cell(next)
			if is_diagonal:
				_append_dash_side_cell(crossed, at + Vector2i(direction.x, 0))
				_append_dash_side_cell(crossed, at + Vector2i(0, direction.y))
			else:
				_append_dash_side_cell(crossed, next + perp)
				_append_dash_side_cell(crossed, next - perp)
		elif target == null:
			break
		at = next
	return crossed


func _append_unique_dash_cell(cells: Array[Vector2i], target_cell: Vector2i) -> void:
	if not cells.has(target_cell):
		cells.append(target_cell)


func _append_dash_side_cell(cells: Array[Vector2i], target_cell: Vector2i) -> void:
	if _can_blade_reach(target_cell) and _is_cell_los_passable(target_cell):
		_append_unique_dash_cell(cells, target_cell)


## Advances gameplay state once for a fixed tick.
func step_tick(
	delta: float,
	direction: Vector2i = Vector2i.ZERO,
	attack_pressed: bool = false,
	dash_pressed: bool = false,
	aim_dir: Vector2i = Vector2i.ZERO,
	aim_input: Variant = null,
	skills_input: Array = []
) -> Dictionary:
	if delta <= 0.0:
		_stepping_tick = false
		return {"ok": false, "error": "invalid_tick_delta"}

	_fixed_tick_managed = true
	_stepping_tick = true
	if aim_input != null:
		set_explicit_aim_vector(aim_input)
	_cooldown = maxf(_cooldown - delta, 0.0)
	if get_core_level("swiftness") > 0 and _cooldown < 0.000001:
		_cooldown = 0.0
	_attack_cooldown = maxf(_attack_cooldown - delta, 0.0)
	var was_dashing := _dash_active_ticks_remaining > 0
	if _dash_cooldown_ticks_remaining > 0:
		_dash_cooldown_ticks_remaining -= 1
	_step_skill_cooldowns_tick()
	if _attack_flash_timer > 0.0:
		_attack_flash_timer = maxf(_attack_flash_timer - delta, 0.0)
		_request_redraw()
	if _damage_invulnerability_timer > 0.0:
		_damage_invulnerability_timer = maxf(_damage_invulnerability_timer - delta, 0.0)
	if _lava_damage_cooldown > 0.0:
		_lava_damage_cooldown = maxf(_lava_damage_cooldown - delta, 0.0)
	if _earthshatter_buff_remaining > 0.0:
		_earthshatter_buff_remaining = maxf(_earthshatter_buff_remaining - delta, 0.0)
	_step_burn(delta)
	_step_curse(delta)
	if _invulnerability_timer > 0.0:
		_invulnerability_timer = maxf(_invulnerability_timer - delta, 0.0)
		if _invulnerability_timer <= 0.0 and not was_dashing:
			_suppress_dash_hit_visuals = false
		_update_invulnerability_blink()
		_request_redraw()
	elif not was_dashing:
		_suppress_dash_hit_visuals = false
		_update_invulnerability_blink()
	if _move_anim_timer > 0.0:
		_move_anim_timer = maxf(_move_anim_timer - delta, 0.0)
	if _combo_ticks_remaining > 0:
		_combo_ticks_remaining -= 1
	if not is_alive():
		_stepping_tick = false
		return {"ok": false, "error": "player is defeated"}

	var normalized_aim := Vector2i(
		clampi(aim_dir.x, -1, 1),
		clampi(aim_dir.y, -1, 1)
	)
	if absi(normalized_aim.x) > 1 or absi(normalized_aim.y) > 1:
		normalized_aim = Vector2i.ZERO
	_manual_aim_direction = normalized_aim

	var prev_target := _locked_target
	var prev_target_cell := _last_locked_target_cell
	var prev_aim := _aim_direction
	var prev_aim_vec := _aim_vector
	update_aim()

	var did_move := false
	var dash_result := false
	if (
		dash_pressed
		and not was_dashing
		and _dash_active_ticks_remaining == 0
		and _dash_cooldown_ticks_remaining == 0
	):
		var dash_direction := direction
		if dash_direction == Vector2i.ZERO:
			dash_direction = normalized_aim
		if dash_direction == Vector2i.ZERO:
			dash_direction = facing_direction
		dash_direction = Vector2i(
			clampi(dash_direction.x, -1, 1),
			clampi(dash_direction.y, -1, 1)
		)
		dash_result = _try_dash(dash_direction, delta)

	if not dash_result and not was_dashing and _cooldown <= 0.0 and direction != Vector2i.ZERO:
		var move_result: Dictionary = _try_move_with_slide(direction)
		did_move = bool(move_result.get("ok", false))
		if did_move:
			_cooldown = _next_move_interval()
			# Khớp phép trừ hồi bước của tick, kể cả sai số ở bội số của delta.
			var remaining := _cooldown
			var duration := 0.0
			# Có lõi Nhanh nhẹn, step_tick bỏ phần dư quá nhỏ của hồi bước.
			var rest := 0.000001 if get_core_level("swiftness") > 0 else 0.0
			while remaining > rest:
				remaining -= delta
				duration += delta
			_visual_move_duration = duration
			_visual_fixed_walk = true
			_move_anim_timer = duration + delta

	var resolved_vec := get_aim_vector()
	if not _explicit_aim_vector_active:
		var quantized := quantize_aim_vector(resolved_vec)
		if not quantized.is_zero_approx():
			_aim_vector = quantized
			resolved_vec = quantized
	_last_tick_aim_vector = resolved_vec
	if not _pending_flasks.is_empty():
		# Mouse aim must come from the sampled tick input, including after movement.
		var flask_aim := resolved_vec
		if aim_input == null and normalized_aim == Vector2i.ZERO and not auto_target_enabled:
			flask_aim = Vector2(facing_direction)
		_throw_pending_flasks(quantize_aim_vector(flask_aim))

	var current_target_cell := get_lock_on_reticle_cell()
	_last_locked_target_cell = current_target_cell
	if (
		_locked_target != prev_target
		or _aim_direction != prev_aim
		or not _aim_vector.is_equal_approx(prev_aim_vec)
		or current_target_cell != prev_target_cell
	):
		_request_redraw()

	var attack_result: Dictionary = {}
	if attack_pressed and _attack_cooldown <= 0.0:
		var was_explicit := _explicit_aim_vector_active
		var prev_explicit := _explicit_aim_vector
		if not was_explicit and not resolved_vec.is_zero_approx():
			_explicit_aim_vector_active = true
			_explicit_aim_vector = resolved_vec
		attack_result = swing_melee() if is_melee() else fire_projectile()
		if not was_explicit:
			_explicit_aim_vector_active = false
			_explicit_aim_vector = prev_explicit

	var skill_results: Array = []
	if not skills_input.is_empty():
		var was_explicit_skill := _explicit_aim_vector_active
		var prev_explicit_skill := _explicit_aim_vector
		if not was_explicit_skill and not resolved_vec.is_zero_approx():
			_explicit_aim_vector_active = true
			_explicit_aim_vector = resolved_vec
		for raw_skill in skills_input:
			skill_results.append(use_active_skill(raw_skill))
		if not was_explicit_skill:
			_explicit_aim_vector_active = false
			_explicit_aim_vector = prev_explicit_skill

	if dash_result or was_dashing:
		if _dash_active_ticks_remaining > 0:
			_dash_active_ticks_remaining -= 1
	elif not is_dashing() and _is_dash_visual_active():
		_dash_visuals.finish()
		_update_active_sprite_frame()
		_update_visual_sprite()

	step_speed_boost_tick()
	_stepping_tick = false
	return {
		"ok": true,
		"error": "",
		"moved": did_move,
		"dashed": dash_result,
		"dashing": is_dashing(),
		"dash_cooldown_ticks": get_dash_cooldown_ticks(),
		"attack": attack_result,
		"skills": skill_results,
	}


func _read_direction() -> Vector2i:
	var up := Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP)
	var down := Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN)
	var left := Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT)
	var right := Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT)
	return combine_direction_inputs(up, down, left, right)


## Combines directional input flags into an 8-directional Vector2i step.
static func combine_direction_inputs(
	up: bool,
	down: bool,
	left: bool,
	right: bool
) -> Vector2i:
	var dx := 0
	if left:
		dx -= 1
	if right:
		dx += 1
	var dy := 0
	if up:
		dy -= 1
	if down:
		dy += 1
	return Vector2i(dx, dy)


func _ready() -> void:
	ensure_attack_input_action()
	ensure_dash_input_action()
	ensure_skill_input_actions()
	_ensure_dash_visuals()
	_refresh_sprite_texture()


func get_facing_indicator_points(dir: Vector2i = facing_direction) -> PackedVector2Array:
	if dir == Vector2i.ZERO:
		return PackedVector2Array()
	return get_facing_indicator_points_vec(Vector2(dir))


func get_facing_indicator_points_vec(forward_vec: Vector2) -> PackedVector2Array:
	if forward_vec.is_zero_approx():
		return PackedVector2Array()
	var forward := forward_vec.normalized()
	var right := Vector2(-forward.y, forward.x)
	var tip := forward * (FACING_INDICATOR_DISTANCE + FACING_INDICATOR_LENGTH * 0.5)
	var base_center := forward * (FACING_INDICATOR_DISTANCE - FACING_INDICATOR_LENGTH * 0.5)
	var left_pt := base_center - right * FACING_INDICATOR_HALF_WIDTH
	var right_pt := base_center + right * FACING_INDICATOR_HALF_WIDTH
	return PackedVector2Array([tip, right_pt, left_pt])


func _draw_facing_indicator() -> void:
	var has_target := is_instance_valid(_locked_target)
	var aim_vec := get_aim_vector()
	var points := (
		get_facing_indicator_points_vec(aim_vec)
		if (not auto_target_enabled or _explicit_aim_vector_active)
		else get_facing_indicator_points(_aim_direction)
	)
	if points.size() != 3:
		return
	var fill_color := (
		FACING_INDICATOR_LOCKED_COLOR if has_target else FACING_INDICATOR_COLOR
	)
	draw_colored_polygon(points, fill_color)
	var outline := PackedVector2Array([points[0], points[1], points[2], points[0]])
	draw_polyline(outline, FACING_INDICATOR_OUTLINE_COLOR, 1.5, true)


func get_lock_on_reticle_corners() -> Array[Vector2]:
	var target_world := Vector2.ZERO
	var half_extents := _reticle_last_half_extents
	if has_lock_on_reticle():
		if HitstopControllerScript.is_picture_held() and _reticle_has_last_pos:
			target_world = _reticle_last_world_pos
		else:
			var bounds := _compute_target_reticle_bounds(_locked_target)
			target_world = bounds["center"]
			half_extents = bounds["half_extents"]
	elif _reticle_fade_alpha > 0.0 and _reticle_has_last_pos:
		target_world = _reticle_last_world_pos
	else:
		return []
	var local_center := to_local(target_world) if is_inside_tree() else (target_world - position)
	var pulse := 1.0 + LOCK_RETICLE_PULSE_AMPLITUDE * sin(_reticle_anim_time * LOCK_RETICLE_PULSE_SPEED)
	var half_w := half_extents.x * pulse
	var half_h := half_extents.y * pulse
	return [
		local_center + Vector2(-half_w, -half_h),
		local_center + Vector2(half_w, -half_h),
		local_center + Vector2(-half_w, half_h),
		local_center + Vector2(half_w, half_h),
	]


func _draw_lock_on_reticle() -> void:
	var alpha: float = 0.0
	if has_lock_on_reticle():
		if not HitstopControllerScript.is_picture_held() or not _reticle_has_last_pos:
			var bounds := _compute_target_reticle_bounds(_locked_target)
			_reticle_last_world_pos = bounds["center"]
			_reticle_last_half_extents = bounds["half_extents"]
			_reticle_has_last_pos = true
		_reticle_fade_alpha = 1.0
		alpha = 1.0
	elif _reticle_fade_alpha > 0.0 and _reticle_has_last_pos:
		alpha = _reticle_fade_alpha
	else:
		return
	var corners := get_lock_on_reticle_corners()
	if corners.size() != 4:
		return
	var reticle_color := Color(
		LOCK_RETICLE_COLOR.r,
		LOCK_RETICLE_COLOR.g,
		LOCK_RETICLE_COLOR.b,
		LOCK_RETICLE_COLOR.a * alpha
	)
	var span_x := absf(corners[1].x - corners[0].x) * 0.5
	var span_y := absf(corners[2].y - corners[0].y) * 0.5
	var arm := clampf(minf(span_x, span_y) * 0.55, LOCK_RETICLE_CORNER_LENGTH, LOCK_RETICLE_CORNER_MAX_LENGTH)
	var signs: Array[Vector2] = [
		Vector2(1.0, 1.0),
		Vector2(-1.0, 1.0),
		Vector2(1.0, -1.0),
		Vector2(-1.0, -1.0),
	]
	for i in 4:
		var corner: Vector2 = corners[i]
		var s: Vector2 = signs[i]
		draw_line(corner, corner + Vector2(s.x * arm, 0.0), reticle_color, LOCK_RETICLE_LINE_WIDTH, true)
		draw_line(corner, corner + Vector2(0.0, s.y * arm), reticle_color, LOCK_RETICLE_LINE_WIDTH, true)


func get_status_visual_local_origin() -> Vector2:
	return (_visual_world_position - position) + Vector2(0.0, _get_visual_bob_offset())


func _draw() -> void:
	CombatVfxScript.draw_shadow(
		self,
		_visual_world_position - position + Vector2(
			0.0,
			float(DungeonGrid.CELL_SIZE) * 0.34 + _get_visual_bob_offset()
		),
		DungeonGrid.CELL_SIZE * 0.5,
		8.0
	)
	if _visual_sprite == null:
		if _sprite_sheet != null:
			var draw_size := _sprite_region.size * 1.45
			var draw_position := Vector2(
				-draw_size.x * 0.5,
				float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y
			)
			var rect := Rect2(draw_position, draw_size)
			if _sprite_flip_h:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
			draw_texture_rect_region(_sprite_sheet, rect, _sprite_region)
			if _sprite_flip_h:
				draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
		else:
			var side := DungeonGrid.CELL_SIZE * 0.6
			draw_rect(Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side), BODY_COLOR)
	if speed_boost_ticks_remaining > 0:
		var trail_origin := _visual_world_position - position
		var trail_dir := Vector2(facing_direction).normalized()
		for i in 3:
			var offset := trail_origin - trail_dir * (8.0 + i * 5.0)
			draw_line(offset, offset - trail_dir * 7.0, Color(0.35, 0.85, 1.0, 0.8 - i * 0.2), 2.0)
		draw_arc(trail_origin + Vector2(0, 5), 12.0, 0.0, TAU, 24, Color(0.35, 0.85, 1.0, 0.7), 1.5, true)
	var status_origin := get_status_visual_local_origin()
	if is_cursed():
		var phase := _anim_time * 3.2
		var curse_purple := Color(0.72, 0.36, 0.96, 0.88)
		var curse_green := Color(0.32, 0.92, 0.52, 0.86)
		draw_arc(status_origin + Vector2(0.0, -5.0), 13.0 + sin(phase) * 1.4, 0.0, TAU, 24, curse_purple, 1.8, true)
		draw_arc(status_origin + Vector2(0.0, -5.0), 9.5 + cos(phase) * 1.0, 0.0, TAU, 20, Color(curse_green, 0.72), 1.3, true)
		for i in 4:
			var angle := phase + TAU * float(i) / 4.0
			var wisp := status_origin + Vector2(cos(angle) * 12.0, -9.0 + sin(angle * 1.3) * 7.0)
			var wisp_col := curse_green if i % 2 == 0 else curse_purple
			draw_circle(wisp, 1.8 + 0.4 * sin(phase + float(i)), Color(wisp_col, 0.85))
	elif _get_slow_multiplier() < 1.0:
		var phase := _anim_time * 2.8
		var toxin_color := Color(0.68, 0.95, 0.28, 0.88)
		draw_arc(status_origin + Vector2(0.0, -5.0), 13.0 + sin(phase) * 1.5, 0.0, TAU, 24, toxin_color, 1.8, true)
		for i in 4:
			var angle := phase + TAU * float(i) / 4.0
			var wisp := status_origin + Vector2(cos(angle) * 12.0, -10.0 + sin(angle * 1.3) * 8.0)
			draw_circle(wisp, 1.8 + 0.5 * sin(phase + float(i)), Color(toxin_color, 0.8))
	if is_burning() and (_burn_fx_node == null or not is_instance_valid(_burn_fx_node)):
		var burn_phase := _anim_time * 7.5
		draw_arc(status_origin + Vector2(0.0, -4.0), 11.5 + sin(burn_phase) * 1.4, 0.0, TAU, 20, Color(1.0, 0.42, 0.08, 0.85), 1.8, true)
		for i in 3:
			var a := burn_phase + TAU * float(i) / 3.0
			draw_circle(status_origin + Vector2(cos(a) * 9.0, -6.0 + sin(a) * 5.0), 2.0, Color(1.0, 0.82, 0.25, 0.9))
	if _dash_cooldown_ticks_remaining > 0:
		# Fills up while the dash recharges and disappears once it is ready.
		var bar := Rect2(_visual_world_position - position + Vector2(-10.0, DungeonGrid.CELL_SIZE * 0.5), Vector2(20.0, 3.0))
		draw_rect(bar, Color(0.0, 0.0, 0.0, 0.6))
		bar.size.x *= 1.0 - float(_dash_cooldown_ticks_remaining) / float(DASH_COOLDOWN_TICKS)
		draw_rect(bar, DASH_BAR_COLOR)
	_draw_facing_indicator()
	_draw_lock_on_reticle()
	if _attack_flash_timer > 0.0 and _attack_flash_dir != Vector2i.ZERO:
		var offset := Vector2(_attack_flash_dir) * float(DungeonGrid.CELL_SIZE)
		var flash_side := DungeonGrid.CELL_SIZE * 0.8
		draw_rect(
			Rect2(offset - Vector2.ONE * (flash_side * 0.5), Vector2.ONE * flash_side),
			ATTACK_FLASH_COLOR
		)
