class_name Enemy
extends Node2D
## Reusable grid-based enemy actor (docs/architecture.md, section 7.4).

const PoisonPoolScript := preload("res://scenes/enemies/poison_pool.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const HitFlashScript := preload("res://scripts/visuals/hit_flash.gd")
const HealthBarScript := preload("res://scripts/visuals/enemy_health_bar.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")
const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const CursedCryptEnemySpritesScript := preload("res://scripts/visuals/cursed_crypt_enemy_sprites.gd")
const ANIM_FPS := 6.0

signal health_changed(current_hp: int, max_hp: int)
signal damaged(amount: int, source: Node)
signal died(source: Node)
## Emitted just before an Exploder detonates, with its world position.
signal exploded(world_position: Vector2)
signal aggro_entered(enemy: Node)
signal moved(old_cell: Vector2i, new_cell: Vector2i)
signal attacked(target: Node, damage: int)
signal sound_requested(sound_name: StringName)
signal resurrection_started(enemy: Node)
signal resurrected(enemy: Node)

enum State { IDLE, AGGRO, TELEGRAPH, CHARGING, STUNNED, SHOOTING, WARNING, DEAD, RESURRECTING }
enum Archetype { CRAWLER, SPITTER, RUSHER, POISON_SLIME, EXPLODER, CRYPT_GUARD, BONE_ARCHER, FIRE_IMP, LAVA_ORC, GRAVE_WITCH }

const DEFAULT_MAX_HP: int = 30
const DETECTION_RANGE: int = 5
const ATTACK_RANGE: int = 1
const BASE_ATTACK_DAMAGE: int = 10
const MOVE_INTERVAL: float = 0.5
const ATTACK_INTERVAL: float = 1.0
const RUSHER_TELEGRAPH_DURATION: float = 0.5
const RUSHER_STUN_DURATION: float = 0.8
const EXPLODER_WARNING_DURATION: float = 1.1
const EXPLODER_BASE_DAMAGE: float = 14.0
const POISON_POOL_DURATION: float = 5.0
const SPITTER_ATTACK_RANGE: int = 4
## Per-archetype balance. Player reference: 100 HP, 10 damage per hit, 0.35 s attack
## interval, 0.12 s move interval. "attack_speed" is attacks per second.
const ARCHETYPE_STATS: Dictionary = {
	Archetype.CRAWLER: {"hp": 36, "damage": 10, "attack_speed": 1.18, "move_interval": 0.42},
	Archetype.SPITTER: {"hp": 24, "damage": 9, "attack_speed": 0.72, "move_interval": 0.55},
	Archetype.RUSHER: {"hp": 28, "damage": 15, "attack_speed": 1.0, "move_interval": 0.35},
	Archetype.POISON_SLIME: {"hp": 30, "damage": 0, "attack_speed": 1.0, "move_interval": 0.65},
	Archetype.EXPLODER: {"hp": 26, "damage": 0, "attack_speed": 1.0, "move_interval": 0.35},
	Archetype.CRYPT_GUARD: {"hp": 34, "damage": 12, "attack_speed": 0.75, "move_interval": 0.7},
	Archetype.BONE_ARCHER: {"hp": 20, "damage": 8, "attack_speed": 0.55, "move_interval": 0.65},
	Archetype.FIRE_IMP: {"hp": 22, "damage": 8, "attack_speed": 0.55, "move_interval": 0.55},
	Archetype.LAVA_ORC: {"hp": 38, "damage": 13, "attack_speed": 0.65, "move_interval": 0.65},
	Archetype.GRAVE_WITCH: {"hp": 24, "damage": 2, "attack_speed": 0.167, "move_interval": 0.58},
}
## Slow enough to sidestep (Player moves ~8 cells/s), unlike the Player's 15.
const SPITTER_PROJECTILE_SPEED_CELLS_PER_SEC: float = 6.5
const SPITTER_PROJECTILE_RANGE_CELLS: float = 6.0
const FIRE_IMP_ATTACK_RANGE: int = 4
const FIRE_IMP_PROJECTILE_SPEED_CELLS_PER_SEC: float = 5.5
const FIRE_IMP_PROJECTILE_RANGE_CELLS: float = 6.0
const FIRE_IMP_WINDUP_DURATION: float = 0.35
const FIRE_IMP_BURN_DURATION: float = 2.0
const FIRE_IMP_BURN_DAMAGE: int = 2
const FIRE_IMP_BURN_TICK_INTERVAL: float = 0.5
const LAVA_ORC_WINDUP_DURATION: float = 0.45
const LAVA_ORC_BURN_DURATION: float = 2.0
const LAVA_ORC_BURN_DAMAGE: int = 2
const LAVA_ORC_BURN_TICK_INTERVAL: float = 0.5
const LAVA_ORC_PUDDLE_CONTACT_DAMAGE: int = 4
const BONE_ARCHER_ATTACK_RANGE: int = 7
const BONE_ARCHER_PROJECTILE_SPEED_CELLS_PER_SEC: float = 6.0
const BONE_ARCHER_PROJECTILE_RANGE_CELLS: float = 7.0
const BONE_ARCHER_SINGLE_WINDUP: float = 0.65
const BONE_ARCHER_SINGLE_COOLDOWN: float = 1.8
const BONE_ARCHER_FAN_WINDUP: float = 0.9
const BONE_ARCHER_FAN_INTERVAL: float = 0.15
const BONE_ARCHER_FAN_COOLDOWN: float = 3.5
const BONE_ARCHER_FAN_ANGLE_DEG: float = 20.0
const BONE_ARCHER_FAN_DAMAGE_RATIO: float = 0.55
const BONE_ARCHER_FAN_CHANCE: int = 30
const CRYPT_GUARD_NORMAL_WINDUP: float = 0.55
const CRYPT_GUARD_NORMAL_RECOVERY: float = 0.65
const CRYPT_GUARD_SLAM_WINDUP: float = 1.1
const CRYPT_GUARD_SLAM_RECOVERY: float = 1.0
const CRYPT_GUARD_SLAM_DAMAGE_MULT: float = 1.6
const CRYPT_GUARD_SLAM_RADIUS_TILES: float = 1.5
const GRAVE_WITCH_CAST_RANGE: int = 6
const GRAVE_WITCH_CURSE_RADIUS_TILES: float = 1.5
const GRAVE_WITCH_CURSE_TELEGRAPH: float = 0.9
const GRAVE_WITCH_CURSE_DURATION: float = 2.5
const GRAVE_WITCH_CURSE_SLOW_MULTIPLIER: float = 0.7
const GRAVE_WITCH_CURSE_TICK_INTERVAL: float = 0.5
const GRAVE_WITCH_CURSE_COOLDOWN: float = 6.0
const RESURRECTION_CHANCE: int = 30
const RESURRECTION_DELAY: float = 1.5
const RESURRECTION_HP_RATIO: float = 0.5
const RESURRECTION_RISE_GRACE: float = 0.35
const RESURRECTION_RNG_SALT: int = 5_412_887
const RESURRECTION_EVENT_STRIDE: int = 1_000_039
const ARCHER_ATTACK_RNG_SALT: int = 6_192_341
const ENEMY_PROJECTILE_GROUP := &"enemy_projectiles"
const ENEMY_PROJECTILE_COLOR := Color("#ff8a70")
const VISUAL_BOB_AMPLITUDE: float = 1.5
const VISUAL_BOB_FREQUENCY: float = 10.0
## Hit feedback is visual only: the knockback moves the sprite, never the cell.
const HIT_KNOCKBACK_PX: float = 9.0
const HIT_KNOCKBACK_DURATION: float = 0.15
const HIT_SQUASH_STRETCH: Vector2 = Vector2(1.14, 0.78)
const HIT_REACTION_RAMP: float = 0.24
const DEATH_KNOCKBACK_SPEED: float = 100.0
const DEATH_ROTATION_SPEED: float = 4.0
const HIT_STUN_DURATION: float = 0.1
const HIT_STUN_IMMUNITY_DURATION: float = 0.25
const LOW_HEALTH_TINT_THRESHOLD: float = 0.25
const HEALTH_BAR_WIDTH_PX: float = 22.0
const BODY_COLOR := Color("#bf616a")
const AGGRO_COLOR := Color("#d08770")
const WARNING_COLOR := Color("#d8a6ff")
const TEXT_COLOR := Color("#eceff4")
const TELEGRAPH_COLOR := Color("#bf616a")
const STUN_COLOR := Color("#ebcb8b")
const STUNNED_BODY_COLOR := Color("#7b6a6d")
const EXPLOSION_AREA_COLOR := Color("#d8a6ff")
const DUST_COLOR := Color("#b8aa91")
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
## Which loot roll of the floor belongs to this enemy, whenever it dies.
## Main sets it from the room, wave and place in the wave.
var loot_index := 0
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
var _rusher_charge_blocked: bool = false
var _exploder_warning_timer: float = 0.0
var _exploder_warning_flash_timer: float = 0.0
var _exploder_warning_flash_visible: bool = false
var _damage_multiplier: float = 1.0
var _pool_damage_multiplier: float = 1.0
var _anim_time: float = 0.0
var _anim_frame: int = 0
var _facing_left: bool = false
var _sprite_sheet: Texture2D = null
var _fixed_tick_managed: bool = false
var _room_locked: bool = false
## The room that counts this enemy as alive also bounds its movement.
var room_bounds := Rect2i()
var _room_player_present: bool = false
var _visual_sprite: Sprite2D = null
var _visual_world_position: Vector2 = Vector2.ZERO
var _visual_move_from: Vector2 = Vector2.ZERO
var _visual_move_to: Vector2 = Vector2.ZERO
var _visual_move_elapsed: float = 0.0
var _visual_move_duration: float = 0.0
var _visual_move_active: bool = false
var _visual_bob_time: float = 0.0
var _hit_flash_timer: float = 0.0
var _hit_flash_material: ShaderMaterial = null
var _hit_knockback_timer: float = 0.0
var _hit_knockback_dir: Vector2 = Vector2.ZERO
var _hit_stun_timer: float = 0.0
var _hit_stun_immunity_timer: float = 0.0
var _exploded: bool = false
var _attack_windup_timer: float = 0.0
var _fire_imp_aim_offset: Vector2i = Vector2i.ZERO
# --- Floor 2 Cursed Crypt enemy state ---
var resurrection_seed: int = 0
var _has_resurrected: bool = false
var _resurrection_timer: float = 0.0
var _resurrection_rise_timer: float = 0.0
var _resurrection_override: int = -1 # -1 = deterministic roll, 0 = force fail, 1 = force succeed
# Crypt Guard
var _guard_attack_phase: int = 0 # 0 = idle/chase, 1 = normal windup, 2 = slam windup, 3 = recovery
var _guard_timer: float = 0.0
var _guard_slam_cell: Vector2i = Vector2i.ZERO
var _guard_attack_count: int = 0
var _guard_force_heavy_next: bool = false
# Bone Archer
var _archer_phase: int = 0 # 0 = ready/move, 1 = single windup, 2 = fan windup, 3 = fan firing
var _archer_timer: float = 0.0
var _archer_aim_dir: Vector2 = Vector2.DOWN
var _archer_fan_shots_fired: int = 0
var _archer_attack_count: int = 0
var _archer_attack_override: int = -1 # -1 = deterministic 70/30, 0 = force single, 1 = force fan
# Grave Witch
var _witch_casting: bool = false
var _witch_telegraph_timer: float = 0.0
var _witch_curse_cell: Vector2i = Vector2i.ZERO
var _witch_active_visual_timer: float = 0.0
var _witch_active_visual_cell: Vector2i = Vector2i.ZERO


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite_sheet = Atlas.get_texture()
	_ensure_visual_sprite()


func _ensure_visual_sprite() -> void:
	if _visual_sprite != null and is_instance_valid(_visual_sprite):
		return
	_visual_sprite = Sprite2D.new()
	_visual_sprite.name = "VisualSprite"
	_visual_sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_visual_sprite.centered = true
	add_child(_visual_sprite)


func _get_cursed_crypt_anim_name() -> StringName:
	var moving := _visual_move_active or _state == State.AGGRO
	match _archetype:
		Archetype.CRYPT_GUARD:
			if _guard_attack_phase == 2:
				return &"crypt_guard_slam_windup"
			if _guard_attack_phase == 1:
				return &"crypt_guard_normal_windup"
			if _guard_attack_phase == 3:
				return &"crypt_guard_recovery"
			return &"crypt_guard_move" if moving else &"crypt_guard_idle"
		Archetype.BONE_ARCHER:
			if _archer_phase == 2:
				return &"bone_archer_fan_windup"
			if _archer_phase == 1:
				return &"bone_archer_single_windup"
			if _archer_phase == 3 or _state == State.SHOOTING:
				return &"bone_archer_shoot"
			return &"bone_archer_move" if moving else &"bone_archer_idle"
		Archetype.GRAVE_WITCH:
			if _witch_casting:
				return &"grave_witch_cast"
			return &"grave_witch_move" if moving else &"grave_witch_idle"
	return &""


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	var mod := Color.WHITE
	if _state == State.RESURRECTING:
		var pulse := 0.55 + 0.45 * sin(_anim_time * 12.0)
		mod = Color(0.55 + 0.3 * pulse, 0.35 + 0.5 * pulse, 0.85, 0.65 + 0.25 * pulse)
	elif _state == State.WARNING and _exploder_warning_flash_visible:
		mod = Color(2.0, 1.0, 0.55, 1.0)
	elif _state == State.TELEGRAPH:
		mod = Color(1.45, 0.95, 0.8, 1.0)
	elif _max_hp > 0 and float(_current_hp) / float(_max_hp) <= LOW_HEALTH_TINT_THRESHOLD:
		var pulse := 0.78 + 0.22 * sin(_anim_time * 7.0)
		mod = Color(1.0, 1.0 - 0.52 * pulse, 1.0 - 0.62 * pulse, 1.0)

	var custom_anim := _get_cursed_crypt_anim_name()
	if custom_anim != &"":
		var tex: Texture2D = CursedCryptEnemySpritesScript.get_frame(custom_anim, _anim_frame)
		if tex != null:
			var custom_scale := 1.45 if _archetype == Archetype.CRYPT_GUARD else (1.25 if _archetype == Archetype.BONE_ARCHER else 1.35)
			_visual_sprite.texture = tex
			_visual_sprite.region_enabled = false
			_visual_sprite.flip_h = _facing_left
			_visual_sprite.scale = Vector2(custom_scale, custom_scale)
			_visual_sprite.modulate = mod
			var draw_size := Vector2(CursedCryptEnemySpritesScript.FRAME_SIZE, CursedCryptEnemySpritesScript.FRAME_SIZE) * custom_scale
			var base_position := Vector2(
				0.0,
				float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5
			)
			var bob_offset := _get_visual_bob_offset()
			_visual_sprite.position = base_position \
				+ (_visual_world_position - position) \
				+ Vector2(0.0, bob_offset)
			_apply_hit_feedback_to_sprite()
			return

	_visual_sprite.texture = _sprite_sheet
	if _sprite_sheet == null:
		return
	var frames := _get_archetype_frames()
	var region: Rect2 = frames[_anim_frame % frames.size()]
	var scale_factor := 1.6 if region.size.y <= 16.0 else 1.45
	mod *= _get_archetype_tint()
	if _archetype == Archetype.EXPLODER and _state == State.WARNING:
		var swelling := 1.0 + 0.16 * (1.0 - _exploder_warning_timer / EXPLODER_WARNING_DURATION)
		scale_factor *= swelling
	_visual_sprite.region_enabled = true
	_visual_sprite.region_rect = region
	_visual_sprite.flip_h = _facing_left
	_visual_sprite.scale = Vector2(scale_factor, scale_factor)
	_visual_sprite.modulate = mod
	var draw_size := region.size * scale_factor
	var base_position := Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5
	)
	var bob_offset := _get_visual_bob_offset()
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, bob_offset)
	_apply_hit_feedback_to_sprite()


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
	_rusher_overlapping = false
	_exploder_warning_timer = 0.0
	_exploder_warning_flash_timer = 0.0
	_exploder_warning_flash_visible = false
	_damage_multiplier = 1.0
	_pool_damage_multiplier = 1.0
	_room_locked = false
	_rusher_charge_blocked = false
	_hit_stun_timer = 0.0
	_hit_stun_immunity_timer = 0.0
	_attack_windup_timer = 0.0
	_fire_imp_aim_offset = Vector2i.ZERO
	_room_player_present = false
	_has_resurrected = false
	_resurrection_timer = 0.0
	_resurrection_rise_timer = 0.0
	_guard_attack_phase = 0
	_guard_timer = 0.0
	_guard_slam_cell = Vector2i.ZERO
	_guard_attack_count = 0
	_guard_force_heavy_next = false
	_archer_phase = 0
	_archer_timer = 0.0
	_archer_aim_dir = Vector2.DOWN
	_archer_fan_shots_fired = 0
	_archer_attack_count = 0
	_witch_casting = false
	_witch_telegraph_timer = 0.0
	_witch_curse_cell = Vector2i.ZERO
	_witch_active_visual_timer = 0.0
	_witch_active_visual_cell = Vector2i.ZERO
	_set_facing(Vector2i.DOWN)
	_move_cooldown = 0.0
	_attack_cooldown = 0.0
	_attack_damage = BASE_ATTACK_DAMAGE
	_attack_speed = 1.0
	_move_interval = MOVE_INTERVAL
	_attack_interval = ATTACK_INTERVAL
	position = grid.cell_center(cell)
	if _sprite_sheet == null:
		_sprite_sheet = Atlas.get_texture()
	_ensure_visual_sprite()
	_visual_world_position = position
	_visual_move_active = false
	_visual_move_elapsed = 0.0
	_visual_move_duration = 0.0
	_visual_bob_time = 0.0
	_update_visual_sprite()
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
	var stats: Dictionary = ARCHETYPE_STATS[_archetype]
	_attack_damage = int(stats["damage"])
	_set_attack_speed(float(stats["attack_speed"]))
	_move_interval = float(stats["move_interval"])


## Spawn HP for an archetype before any room-based scaling.
static func get_archetype_base_hp(archetype: Archetype) -> int:
	return int(ARCHETYPE_STATS[archetype]["hp"])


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


func get_archetype() -> Archetype:
	return _archetype


func is_aggro() -> bool:
	return _state == State.AGGRO


func get_attack_damage() -> int:
	return int(floor(float(_attack_damage) * _damage_multiplier))


func get_attack_range() -> int:
	if _archetype == Archetype.SPITTER:
		return SPITTER_ATTACK_RANGE
	if _archetype == Archetype.BONE_ARCHER:
		return BONE_ARCHER_ATTACK_RANGE
	if _archetype == Archetype.FIRE_IMP:
		return FIRE_IMP_ATTACK_RANGE
	if _archetype == Archetype.GRAVE_WITCH:
		return GRAVE_WITCH_CAST_RANGE
	return ATTACK_RANGE


func _get_archetype_tint() -> Color:
	return get_archetype_tint(_archetype)


static func get_archetype_tint(archetype: Archetype) -> Color:
	match archetype:
		Archetype.CRYPT_GUARD:
			return Color("#c8c7d9")
		Archetype.BONE_ARCHER:
			return Color("#9dd8d2")
		Archetype.FIRE_IMP:
			return Color("#ff9a52")
		Archetype.LAVA_ORC:
			return Color("#ff5b36")
		_:
			return Color.WHITE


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
	if _archetype in [Archetype.SPITTER, Archetype.BONE_ARCHER, Archetype.FIRE_IMP, Archetype.GRAVE_WITCH]:
		return (
			maxi(absi(target_cell.x - cell.x), absi(target_cell.y - cell.y)) <= get_attack_range()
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
	var ray := target_cell - cell
	var previous := cell
	while previous != target_cell:
		var next := ProjectileScript.next_ray_cell(cell, previous, Vector2(ray))
		if next.x != previous.x and next.y != previous.y:
			if not grid.is_walkable(Vector2i(next.x, previous.y)) or not grid.is_walkable(Vector2i(previous.x, next.y)):
				return false
		if not grid.is_walkable(next):
			return false
		previous = next
	return true


func get_attack_cooldown() -> float:
	return _attack_cooldown


func get_attack_speed() -> float:
	return _attack_speed


func get_attack_interval() -> float:
	return _attack_interval


func get_move_cooldown() -> float:
	return _move_cooldown


## Applies room-lock aggression state without changing CHARGING or STUNNED behavior.
func set_room_lock_aggro(room_locked: bool, player_present: bool) -> void:
	_room_locked = room_locked
	_room_player_present = player_present
	if _room_locked and _room_player_present and _state == State.IDLE:
		_enter_aggro()


func _should_force_room_aggro() -> bool:
	return _room_locked and _room_player_present


func is_initialized() -> bool:
	return _initialized


func is_alive() -> bool:
	return _initialized and not _is_dead and _state != State.DEAD and _state != State.RESURRECTING and _current_hp > 0


func is_resurrecting() -> bool:
	return _initialized and _state == State.RESURRECTING


func has_resurrected() -> bool:
	return _has_resurrected


func get_resurrection_timer() -> float:
	return _resurrection_timer


func is_resurrection_eligible() -> bool:
	return _archetype in [Archetype.CRYPT_GUARD, Archetype.BONE_ARCHER, Archetype.GRAVE_WITCH]


func set_resurrection_override(force_value: int) -> void:
	_resurrection_override = force_value


func force_crypt_guard_heavy_next(enabled: bool = true) -> void:
	_guard_force_heavy_next = enabled


func set_archer_attack_override(force_value: int) -> void:
	_archer_attack_override = force_value


static func roll_resurrection_for(seed_value: int, event_index: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value + RESURRECTION_RNG_SALT + event_index * RESURRECTION_EVENT_STRIDE
	return rng.randi_range(0, 99) < RESURRECTION_CHANCE


func _roll_resurrection() -> bool:
	if _resurrection_override == 1:
		return true
	if _resurrection_override == 0:
		return false
	return roll_resurrection_for(resurrection_seed, loot_index)


func _cancel_active_attacks() -> void:
	_guard_attack_phase = 0
	_guard_timer = 0.0
	_archer_phase = 0
	_archer_timer = 0.0
	_archer_fan_shots_fired = 0
	_witch_casting = false
	_witch_telegraph_timer = 0.0


func _complete_resurrection() -> void:
	_has_resurrected = true
	_is_dead = false
	_resurrection_timer = 0.0
	_current_hp = maxi(int(ceil(float(_max_hp) * RESURRECTION_HP_RATIO)), 1)
	_state = State.AGGRO
	_resurrection_rise_timer = RESURRECTION_RISE_GRACE
	_attack_cooldown = maxf(_attack_cooldown, RESURRECTION_RISE_GRACE)
	health_changed.emit(_current_hp, _max_hp)
	resurrected.emit(self)
	sound_requested.emit(&"crypt_resurrect")
	_update_visual_sprite()
	queue_redraw()


## The health bar only appears once the enemy has lost HP.
func is_health_bar_visible() -> bool:
	return is_alive() and _max_hp > 0 and _current_hp < _max_hp


## Applies damage to the enemy, clamping HP at 0 and emitting died once on defeat.
## Returns {"ok": bool, "hp": int, "defeated": bool, "error": String}.
func take_damage(amount: int, source: Node = null) -> Dictionary:
	return _apply_damage(amount, source, true)


func take_damage_over_time(amount: int, source: Node = null) -> Dictionary:
	return _apply_damage(amount, source, false)


func _apply_damage(amount: int, source: Node, can_stun: bool) -> Dictionary:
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
	damaged.emit(amount, source)
	if _current_hp == 0:
		_cancel_active_attacks()
		if is_resurrection_eligible() and not _has_resurrected and _roll_resurrection():
			_is_dead = true
			_state = State.RESURRECTING
			_resurrection_timer = RESURRECTION_DELAY
			resurrection_started.emit(self)
			_update_visual_sprite()
		else:
			_die(source)
	elif _state == State.IDLE:
		_enter_aggro()
	if _current_hp > 0:
		_start_hit_feedback(source)
		if can_stun:
			_start_hit_stun(source)
	queue_redraw()

	return {
		"ok": true,
		"hp": _current_hp,
		"defeated": _is_dead,
		"error": "",
	}


func _die(source: Node) -> void:
	_is_dead = true
	_state = State.DEAD
	if _archetype == Archetype.POISON_SLIME:
		_spawn_poison_pool()
	elif _archetype == Archetype.LAVA_ORC:
		_spawn_lava_zone()
	died.emit(source)


func _process(delta: float) -> void:
	_sync_visual_position_after_external_reset()
	var visual_delta := HitstopControllerScript.visual_delta(delta)
	_update_visual_move(visual_delta)
	advance_hit_feedback(visual_delta)
	_update_visual_sprite()
	# Preserve direct step behavior outside Main fixed-tick mode.
	if not _fixed_tick_managed:
		step_ai(delta)


## Starts the white flash and the small knockback of a hit that did not kill.
## [param source] is whatever dealt the damage; the sprite is pushed away from it.
func _start_hit_feedback(source: Node) -> void:
	_hit_flash_timer = HitFlashScript.DURATION
	_hit_knockback_timer = HIT_KNOCKBACK_DURATION
	var away := Vector2.ZERO
	if source is Node2D and is_instance_valid(source):
		var source_2d := source as Node2D
		if is_inside_tree() and source_2d.is_inside_tree():
			away = global_position - source_2d.global_position
		else:
			away = position - source_2d.position
	if away.length() < 0.5:
		if source != null and is_instance_valid(source) and source.has_method("get_flight_direction"):
			away = Vector2(source.get_flight_direction())
		else:
			away = -Vector2(facing_direction)
	_hit_knockback_dir = away.normalized()


## Ages the hit flash and knockback by [param delta] seconds (render time, not
## fixed ticks: both are purely visual).
func advance_hit_feedback(delta: float) -> void:
	if _hit_flash_timer <= 0.0 and _hit_knockback_timer <= 0.0:
		return
	_hit_flash_timer = maxf(_hit_flash_timer - delta, 0.0)
	_hit_knockback_timer = maxf(_hit_knockback_timer - delta, 0.0)
	# The health label follows the knockback, so it needs a redraw too.
	queue_redraw()


func is_hit_flashing() -> bool:
	return _hit_flash_timer > 0.0


func is_hit_stunned() -> bool:
	return _hit_stun_timer > 0.0


func _can_be_hit_stunned() -> bool:
	return true


func _start_hit_stun(source: Node) -> void:
	if not _can_be_hit_stunned() or _hit_stun_immunity_timer > 0.0:
		return
	if source != null and is_instance_valid(source) and source.is_in_group(PoisonPoolScript.GROUP_NAME):
		return
	if _state == State.WARNING or _state == State.TELEGRAPH:
		return
	_hit_stun_timer = HIT_STUN_DURATION
	_hit_stun_immunity_timer = HIT_STUN_IMMUNITY_DURATION
	if _state == State.CHARGING:
		_state = State.AGGRO
		_rusher_charge_direction = Vector2i.ZERO
		_rusher_overlapping = false
	queue_redraw()


## Current knockback of the sprite in pixels (zero when not recently hit).
func get_hit_knockback_offset() -> Vector2:
	return _hit_knockback_dir * HIT_KNOCKBACK_PX * _get_hit_reaction_envelope()


func _get_hit_reaction_envelope() -> float:
	if _hit_knockback_timer <= 0.0 or HIT_KNOCKBACK_DURATION <= 0.0:
		return 0.0
	var progress := 1.0 - clampf(_hit_knockback_timer / HIT_KNOCKBACK_DURATION, 0.0, 1.0)
	if progress < HIT_REACTION_RAMP:
		return progress / HIT_REACTION_RAMP
	return 1.0 - smoothstep(HIT_REACTION_RAMP, 1.0, progress)


func get_hit_squash_scale() -> Vector2:
	var envelope := _get_hit_reaction_envelope()
	return Vector2.ONE.lerp(HIT_SQUASH_STRETCH, envelope)


## Applies the flash material and knockback to the sprite; called last by every
## _update_visual_sprite() so subclasses get the feedback too.
func _apply_hit_feedback_to_sprite() -> void:
	_visual_sprite.position += get_hit_knockback_offset()
	_visual_sprite.scale *= get_hit_squash_scale()
	if _hit_flash_timer > 0.0:
		if _hit_flash_material == null:
			_hit_flash_material = HitFlashScript.make_material()
		_visual_sprite.material = _hit_flash_material
	elif _visual_sprite.material != null:
		_visual_sprite.material = null


## The last frame for HitEffects: texture, region, scale, position and the
## deterministic impulse away from the source. Empty if nothing should fade.
func get_death_visual(source: Node = null) -> Dictionary:
	if _exploded or _visual_sprite == null or not is_instance_valid(_visual_sprite) \
			or _visual_sprite.texture == null:
		return {}
	var world_position: Vector2 = _visual_sprite.global_position \
		if _visual_sprite.is_inside_tree() else position + _visual_sprite.position
	var away := Vector2.ZERO
	if source is Node2D and is_instance_valid(source):
		var source_2d := source as Node2D
		if is_inside_tree() and source_2d.is_inside_tree():
			away = world_position - source_2d.global_position
		else:
			away = world_position - source_2d.position
	if away.length() < 0.5:
		if source != null and is_instance_valid(source) and source.has_method("get_flight_direction"):
			away = Vector2(source.get_flight_direction())
		else:
			away = -Vector2(facing_direction)
	if away.is_zero_approx():
		away = Vector2.RIGHT
	away = away.normalized()
	return {
		"texture": _visual_sprite.texture,
		"region": _visual_sprite.region_rect,
		"scale": _visual_sprite.scale,
		"flip_h": _visual_sprite.flip_h,
		"position": world_position,
		"velocity": away * DEATH_KNOCKBACK_SPEED,
		"angular_velocity": DEATH_ROTATION_SPEED if away.x >= 0.0 else -DEATH_ROTATION_SPEED,
	}


func step_tick(delta: float) -> void:
	_fixed_tick_managed = true
	if not _initialized:
		return
	if _state == State.RESURRECTING:
		_anim_time += delta
		_resurrection_timer = maxf(_resurrection_timer - delta, 0.0)
		_update_visual_sprite()
		queue_redraw()
		if _resurrection_timer <= 0.0:
			_complete_resurrection()
		return
	if _is_dead or _player == null:
		return
	_anim_time += delta
	var next_frame := int(floor(_anim_time * ANIM_FPS)) % 4
	if next_frame != _anim_frame:
		_anim_frame = next_frame
		queue_redraw()
	_update_visual_sprite()
	step_ai(delta)


func set_fixed_tick_managed(enabled: bool) -> void:
	_fixed_tick_managed = enabled


func _start_visual_move(from_world: Vector2, target_world: Vector2, duration: float) -> void:
	_visual_move_from = from_world - Vector2(0.0, _get_visual_bob_offset())
	_visual_move_to = target_world
	_visual_move_elapsed = 0.0
	_visual_move_duration = maxf(duration, 0.001)
	_visual_move_active = true
	_visual_world_position = _visual_move_from
	_update_visual_sprite()


func _update_visual_move(delta: float) -> void:
	if _visual_move_active:
		_visual_move_elapsed = minf(_visual_move_elapsed + delta, _visual_move_duration)
		var ratio := _visual_move_elapsed / _visual_move_duration
		_visual_world_position = _visual_move_from.lerp(_visual_move_to, ratio)
		if ratio >= 1.0:
			_visual_world_position = _visual_move_to
			_visual_move_active = false
			_visual_bob_time = 0.0
	if _visual_move_active:
		_visual_bob_time += delta
	elif _visual_bob_time != 0.0:
		_visual_bob_time = 0.0
	if _visual_move_active:
		queue_redraw()


func _get_visual_bob_offset() -> float:
	if _visual_move_active:
		return sin(_visual_bob_time * TAU * VISUAL_BOB_FREQUENCY) * VISUAL_BOB_AMPLITUDE
	return 0.0


func _get_rendered_movement_world_position() -> Vector2:
	return _visual_world_position + Vector2(0.0, _get_visual_bob_offset())


func _get_visual_health_bar_offset() -> Vector2:
	return (
		_visual_world_position - position
		+ Vector2(0.0, _get_visual_bob_offset())
		+ get_hit_knockback_offset()
	)


func _sync_visual_position_after_external_reset() -> void:
	if _visual_move_active:
		if position != _visual_move_to:
			_visual_world_position = position
			_visual_move_active = false
			_visual_move_elapsed = 0.0
			_visual_move_duration = 0.0
			_visual_bob_time = 0.0
	elif _visual_world_position != position:
		_visual_world_position = position
		_visual_bob_time = 0.0


## Advances enemy AI by delta seconds: detection, sticky aggro, grid pursuit, and melee attack.
func step_ai(
	delta: float,
	player_override: Node = null,
	combat_manager_override: Node = null,
	occupancy_override: Callable = Callable()
) -> void:
	if _state == State.RESURRECTING:
		_resurrection_timer = maxf(_resurrection_timer - delta, 0.0)
		queue_redraw()
		if _resurrection_timer <= 0.0:
			_complete_resurrection()
		return
	if not is_alive():
		return
	if _witch_active_visual_timer > 0.0:
		_witch_active_visual_timer = maxf(_witch_active_visual_timer - delta, 0.0)
		queue_redraw()
	if _resurrection_rise_timer > 0.0:
		_resurrection_rise_timer = maxf(_resurrection_rise_timer - delta, 0.0)
		queue_redraw()
		if _resurrection_rise_timer > 0.0:
			return

	_hit_stun_immunity_timer = maxf(_hit_stun_immunity_timer - delta, 0.0)
	if _hit_stun_timer > 0.0:
		_hit_stun_timer = maxf(_hit_stun_timer - delta, 0.0)
		queue_redraw()
		if _hit_stun_timer > 0.0:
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
		Archetype.FIRE_IMP:
			_step_fire_imp(
				delta,
				target_player,
				player_cell,
				combat_manager_override,
				occupancy_override
			)
			return
		Archetype.BONE_ARCHER:
			_step_bone_archer(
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
		Archetype.CRYPT_GUARD:
			_step_crypt_guard(
				delta,
				target_player,
				player_cell,
				combat_manager_override,
				occupancy_override
			)
			return
		Archetype.GRAVE_WITCH:
			_step_grave_witch(
				delta,
				target_player,
				player_cell,
				occupancy_override
			)
			return
		Archetype.LAVA_ORC:
			_step_lava_orc(delta, target_player, player_cell, combat_manager_override, occupancy_override)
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
					if _archetype == Archetype.CRYPT_GUARD:
						CombatVfxScript.spawn(get_parent(), &"crypt_guard_swing", global_position, Vector2(facing_direction))
						sound_requested.emit(&"crypt_guard_swing")
					else:
						sound_requested.emit(&"crawler_bite")
		return

	if distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _step_lava_orc(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	var distance: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)
	if _state == State.TELEGRAPH:
		_attack_windup_timer = maxf(_attack_windup_timer - delta, 0.0)
		queue_redraw()
		if _attack_windup_timer <= 0.0:
			_state = State.AGGRO
			_attack_cooldown = _attack_interval
			CombatVfxScript.spawn(get_parent(), &"lava_orc_swing", global_position, Vector2(facing_direction))
			sound_requested.emit(&"lava_orc_swing")
			var attack_damage: int = get_attack_damage()
			var active_combat: Node = (
				combat_manager_override if combat_manager_override != null else _combat_manager
			)
			if (
				attack_damage > 0
				and distance == ATTACK_RANGE
				and player_cell == cell + facing_direction
				and active_combat != null
				and active_combat.has_method("resolve_attack")
			):
				var res: Dictionary = active_combat.resolve_attack(
					self,
					target_player,
					attack_damage
				)
				if res.get("ok", false):
					attacked.emit(target_player, int(res.get("damage", attack_damage)))
		return

	if _state == State.IDLE:
		if distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	if distance == ATTACK_RANGE:
		_update_facing(player_cell)
		if get_attack_damage() > 0 and player_cell == cell + facing_direction and _attack_cooldown <= 0.0:
			_attack_windup_timer = LAVA_ORC_WINDUP_DURATION
			_state = State.TELEGRAPH
			queue_redraw()
		return

	if distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _step_crypt_guard(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	var distance: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)
	if _state == State.IDLE:
		if distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	# Active wind-up or recovery phases
	if _guard_attack_phase == 3: # Recovery
		_guard_timer = maxf(_guard_timer - delta, 0.0)
		queue_redraw()
		if _guard_timer <= 0.0:
			_guard_attack_phase = 0
			_state = State.AGGRO
			queue_redraw()
		return

	if _guard_attack_phase == 1: # Normal Attack wind-up
		_guard_timer = maxf(_guard_timer - delta, 0.0)
		queue_redraw()
		if _guard_timer <= 0.0:
			var attack_damage: int = get_attack_damage()
			var active_combat: Node = (
				combat_manager_override if combat_manager_override != null else _combat_manager
			)
			if player_cell == cell + facing_direction and active_combat != null and active_combat.has_method("resolve_attack"):
				var res: Dictionary = active_combat.resolve_attack(self, target_player, attack_damage)
				if res.get("ok", false):
					attacked.emit(target_player, int(res.get("damage", attack_damage)))
			CombatVfxScript.spawn(get_parent(), &"crypt_guard_swing", global_position, Vector2(facing_direction))
			sound_requested.emit(&"crypt_guard_swing")
			_guard_attack_phase = 3
			_guard_timer = CRYPT_GUARD_NORMAL_RECOVERY
			_state = State.AGGRO
			queue_redraw()
		return

	if _guard_attack_phase == 2: # Heavy Attack (Ground Slam) wind-up
		_guard_timer = maxf(_guard_timer - delta, 0.0)
		queue_redraw()
		if _guard_timer <= 0.0:
			var slam_damage: int = maxi(int(round(float(get_attack_damage()) * CRYPT_GUARD_SLAM_DAMAGE_MULT)), 1)
			var dist_tiles: float = Vector2(player_cell - _guard_slam_cell).length()
			if dist_tiles <= CRYPT_GUARD_SLAM_RADIUS_TILES:
				var active_combat: Node = (
					combat_manager_override if combat_manager_override != null else _combat_manager
				)
				if active_combat != null and active_combat.has_method("resolve_attack"):
					var res: Dictionary = active_combat.resolve_attack(self, target_player, slam_damage)
					if res.get("ok", false):
						attacked.emit(target_player, int(res.get("damage", slam_damage)))
				elif target_player.has_method("take_damage"):
					var res: Dictionary = target_player.take_damage(slam_damage, self)
					if res.get("ok", false):
						attacked.emit(target_player, slam_damage)
			var slam_world: Vector2 = grid.cell_center(_guard_slam_cell) if grid != null else global_position
			CombatVfxScript.spawn(get_parent(), &"charge_impact", slam_world, Vector2(facing_direction), 1.2)
			sound_requested.emit(&"crypt_guard_slam")
			_guard_attack_phase = 3
			_guard_timer = CRYPT_GUARD_SLAM_RECOVERY
			_state = State.AGGRO
			queue_redraw()
		return

	# Ready to start an attack if adjacent
	if distance <= ATTACK_RANGE and _attack_cooldown <= 0.0:
		_update_facing(player_cell)
		var use_heavy: bool = _guard_force_heavy_next or (_guard_attack_count % 3 == 2)
		_guard_force_heavy_next = false
		_guard_attack_count += 1
		if use_heavy:
			_guard_attack_phase = 2
			_guard_timer = CRYPT_GUARD_SLAM_WINDUP
			_guard_slam_cell = player_cell
			_state = State.TELEGRAPH
		else:
			_guard_attack_phase = 1
			_guard_timer = CRYPT_GUARD_NORMAL_WINDUP
			_state = State.TELEGRAPH
		queue_redraw()
		return

	if distance > ATTACK_RANGE and _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		_try_step_toward(player_cell, occ_checker)


func _step_fire_imp(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
	combat_manager_override: Node,
	occupancy_override: Callable
) -> void:
	var dx: int = player_cell.x - cell.x
	var dy: int = player_cell.y - cell.y
	var chebyshev_distance: int = maxi(absi(dx), absi(dy))
	var occ_checker: Callable = (
		occupancy_override if occupancy_override.is_valid() else _occupancy_checker
	)

	if _state == State.TELEGRAPH:
		_attack_windup_timer = maxf(_attack_windup_timer - delta, 0.0)
		queue_redraw()
		if _attack_windup_timer <= 0.0:
			_state = State.SHOOTING
			if _fire_spitter_projectile(target_player, combat_manager_override):
				_attack_cooldown = _attack_interval
			_fire_imp_aim_offset = Vector2i.ZERO
		return

	if _state == State.IDLE:
		var manhattan_distance: int = absi(dx) + absi(dy)
		if manhattan_distance <= get_detection_range():
			_enter_aggro()
		else:
			return

	if chebyshev_distance <= 1 and _move_cooldown <= 0.0:
		if _try_step_away(player_cell, occ_checker):
			_state = State.AGGRO
			return

	if chebyshev_distance <= get_attack_range() and _has_line_of_sight(player_cell):
		_set_facing(_closest_eight_direction(player_cell))
		queue_redraw()
		if _attack_cooldown <= 0.0:
			_fire_imp_aim_offset = player_cell - cell
			_attack_windup_timer = FIRE_IMP_WINDUP_DURATION
			_state = State.TELEGRAPH
		else:
			_state = State.SHOOTING
		return

	if _move_cooldown <= 0.0:
		_state = State.AGGRO
		_try_step_toward(player_cell, occ_checker)


func _roll_archer_fan_shot() -> bool:
	if _archer_attack_override == 1:
		return true
	if _archer_attack_override == 0:
		return false
	var rng := RandomNumberGenerator.new()
	rng.seed = resurrection_seed + ARCHER_ATTACK_RNG_SALT + loot_index * 997 + _archer_attack_count * 31
	return rng.randi_range(0, 99) < BONE_ARCHER_FAN_CHANCE


func _step_bone_archer(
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

	# Single shot wind-up
	if _archer_phase == 1:
		_archer_timer = maxf(_archer_timer - delta, 0.0)
		queue_redraw()
		if _archer_timer <= 0.0:
			_fire_bone_archer_arrow(_archer_aim_dir, get_attack_damage(), target_player, combat_manager_override)
			_archer_phase = 0
			_attack_cooldown = BONE_ARCHER_SINGLE_COOLDOWN
			_state = State.SHOOTING
			queue_redraw()
		return

	# Fan shot wind-up
	if _archer_phase == 2:
		_archer_timer = maxf(_archer_timer - delta, 0.0)
		queue_redraw()
		if _archer_timer <= 0.0:
			_archer_phase = 3
			_archer_fan_shots_fired = 0
			_archer_timer = 0.0
			_state = State.SHOOTING
			_fire_next_fan_arrow(target_player, combat_manager_override)
		return

	# Fan shot sequential firing (3 arrows, 0.15s apart)
	if _archer_phase == 3:
		_archer_timer = maxf(_archer_timer - delta, 0.0)
		if _archer_timer <= 0.0:
			_fire_next_fan_arrow(target_player, combat_manager_override)
		return

	var in_range_and_los: bool = chebyshev_distance <= get_attack_range() and _has_line_of_sight(player_cell)
	if in_range_and_los and _attack_cooldown <= 0.0:
		var raw_aim := Vector2(player_cell - cell)
		_archer_aim_dir = raw_aim.normalized() if not raw_aim.is_zero_approx() else Vector2(facing_direction)
		_set_facing(_closest_eight_direction(player_cell))
		var use_fan: bool = _roll_archer_fan_shot()
		_archer_attack_count += 1
		if use_fan:
			_archer_phase = 2
			_archer_timer = BONE_ARCHER_FAN_WINDUP
		else:
			_archer_phase = 1
			_archer_timer = BONE_ARCHER_SINGLE_WINDUP
		_state = State.TELEGRAPH
		queue_redraw()
		return

	if _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		if chebyshev_distance <= 2:
			_state = State.AGGRO
			_try_step_away_from(player_cell, occ_checker)
		elif not in_range_and_los:
			_state = State.AGGRO
			_try_step_toward(player_cell, occ_checker)


func _fire_next_fan_arrow(target_player: Node, combat_manager_override: Node) -> void:
	var angles_deg: Array[float] = [-BONE_ARCHER_FAN_ANGLE_DEG, 0.0, BONE_ARCHER_FAN_ANGLE_DEG]
	var fan_damage: int = maxi(int(round(float(get_attack_damage()) * BONE_ARCHER_FAN_DAMAGE_RATIO)), 1)
	var shot_dir: Vector2 = _archer_aim_dir.rotated(deg_to_rad(angles_deg[_archer_fan_shots_fired]))
	_fire_bone_archer_arrow(shot_dir, fan_damage, target_player, combat_manager_override)
	_archer_fan_shots_fired += 1
	if _archer_fan_shots_fired >= 3:
		_archer_phase = 0
		_archer_fan_shots_fired = 0
		_attack_cooldown = BONE_ARCHER_FAN_COOLDOWN
		queue_redraw()
	else:
		_archer_timer = BONE_ARCHER_FAN_INTERVAL


func _fire_bone_archer_arrow(
	flight_dir: Vector2,
	dmg: int,
	target_player: Node,
	combat_manager_override: Node
) -> bool:
	var parent_node: Node = get_parent()
	if parent_node == null:
		return false
	var active_combat: Node = (
		combat_manager_override if combat_manager_override != null else _combat_manager
	)
	var projectile: Projectile = ProjectileScript.new()
	var setup_result: Dictionary = projectile.setup(
		self,
		flight_dir,
		grid,
		active_combat,
		dmg,
		BONE_ARCHER_PROJECTILE_RANGE_CELLS,
		Enemy._projectile_target_at.bind(weakref(target_player)),
		Callable(),
		Callable(),
		0,
		0,
		Vector2i.ZERO
	)
	if not setup_result.get("ok", false):
		projectile.free()
		return false
	projectile.speed = BONE_ARCHER_PROJECTILE_SPEED_CELLS_PER_SEC * DungeonGrid.CELL_SIZE
	projectile.set_fixed_tick_managed(_fixed_tick_managed)
	projectile.modulate = Color("#9dd8d2")
	projectile.hit_target.connect(_on_projectile_hit_target.bind(true))
	projectile.hit_obstacle.connect(_on_spitter_projectile_hit_obstacle.bind(true))
	projectile.add_to_group(ENEMY_PROJECTILE_GROUP)
	parent_node.add_child(projectile)
	CombatVfxScript.spawn(parent_node, &"bone_arrow", global_position, flight_dir)
	sound_requested.emit(&"bone_archer_shot")
	return true


func _step_grave_witch(
	delta: float,
	target_player: Node,
	player_cell: Vector2i,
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

	if _witch_casting:
		_witch_telegraph_timer = maxf(_witch_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _witch_telegraph_timer <= 0.0:
			_witch_casting = false
			_witch_active_visual_cell = _witch_curse_cell
			_witch_active_visual_timer = 0.6
			_attack_cooldown = GRAVE_WITCH_CURSE_COOLDOWN
			_state = State.AGGRO
			var dist_tiles: float = Vector2(player_cell - _witch_curse_cell).length()
			if dist_tiles <= GRAVE_WITCH_CURSE_RADIUS_TILES and target_player.has_method("apply_curse"):
				var tick_dmg: int = maxi(int(round(float(_attack_damage) * _damage_multiplier)), 1)
				target_player.apply_curse(
					GRAVE_WITCH_CURSE_DURATION,
					GRAVE_WITCH_CURSE_SLOW_MULTIPLIER,
					tick_dmg,
					GRAVE_WITCH_CURSE_TICK_INTERVAL,
					self
				)
			sound_requested.emit(&"grave_witch_cast")
			queue_redraw()
		return

	var in_range_and_los: bool = chebyshev_distance <= get_attack_range() and _has_line_of_sight(player_cell)
	if in_range_and_los and _attack_cooldown <= 0.0:
		_set_facing(_closest_eight_direction(player_cell))
		_witch_casting = true
		_witch_telegraph_timer = GRAVE_WITCH_CURSE_TELEGRAPH
		_witch_curse_cell = player_cell
		_state = State.TELEGRAPH
		queue_redraw()
		return

	if _move_cooldown <= 0.0:
		var occ_checker: Callable = (
			occupancy_override if occupancy_override.is_valid() else _occupancy_checker
		)
		if chebyshev_distance <= 2:
			_try_step_away_from(player_cell, occ_checker)
		elif not in_range_and_los:
			_try_step_toward(player_cell, occ_checker)


func _try_step_away_from(player_cell: Vector2i, occ_checker: Callable) -> bool:
	var best_dir := Vector2i.ZERO
	var best_dist: int = absi(cell.x - player_cell.x) + absi(cell.y - player_cell.y)
	for dir in CARDINAL_DIRS:
		var next_cell: Vector2i = cell + dir
		if not _can_enter_cell(next_cell):
			continue
		if next_cell == player_cell:
			continue
		if occ_checker.is_valid() and bool(occ_checker.call(next_cell)):
			continue
		var d: int = absi(next_cell.x - player_cell.x) + absi(next_cell.y - player_cell.y)
		if d > best_dist:
			best_dist = d
			best_dir = dir
	if best_dir == Vector2i.ZERO:
		return false
	var old_cell := cell
	cell = cell + best_dir
	_set_facing(best_dir)
	var from_visual_world := _get_rendered_movement_world_position()
	position = grid.cell_center(cell)
	_start_visual_move(from_visual_world, position, _move_interval)
	_move_cooldown = _move_interval
	queue_redraw()
	moved.emit(old_cell, cell)
	return true


func _step_spitter(
	_delta: float,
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

	if chebyshev_distance <= get_attack_range() and _has_line_of_sight(player_cell):
		_state = State.SHOOTING
		_set_facing(_closest_eight_direction(player_cell))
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
	var bone_arrow := _archetype == Archetype.BONE_ARCHER
	var fire_imp := _archetype == Archetype.FIRE_IMP
	var aim_offset: Vector2i = _read_entity_cell(target_player) - cell
	if fire_imp and _fire_imp_aim_offset != Vector2i.ZERO:
		aim_offset = _fire_imp_aim_offset
	var range_cells := FIRE_IMP_PROJECTILE_RANGE_CELLS if fire_imp else (BONE_ARCHER_PROJECTILE_RANGE_CELLS if bone_arrow else SPITTER_PROJECTILE_RANGE_CELLS)
	var speed_cells := FIRE_IMP_PROJECTILE_SPEED_CELLS_PER_SEC if fire_imp else (BONE_ARCHER_PROJECTILE_SPEED_CELLS_PER_SEC if bone_arrow else SPITTER_PROJECTILE_SPEED_CELLS_PER_SEC)
	var impact_sound: StringName = &"fire_imp_impact" if fire_imp else (&"bone_archer_impact" if bone_arrow else &"spitter_impact")
	var projectile: Projectile = ProjectileScript.new()
	var setup_result: Dictionary = projectile.setup(
		self,
		facing_direction,
		grid,
		active_combat,
		get_attack_damage(),
		range_cells,
		Enemy._projectile_target_at.bind(weakref(target_player)),
		Callable(),
		Callable(),
		0,
		0,
		aim_offset
	)
	if not setup_result.get("ok", false):
		projectile.free()
		return false
	projectile.speed = speed_cells * DungeonGrid.CELL_SIZE
	if fire_imp:
		projectile.is_enemy_projectile = true
		projectile.vfx_style = &"infernal_fire"
		projectile.burn_duration = FIRE_IMP_BURN_DURATION
		projectile.burn_damage = FIRE_IMP_BURN_DAMAGE
		projectile.burn_tick_interval = FIRE_IMP_BURN_TICK_INTERVAL
		projectile.modulate = Color.WHITE
	else:
		projectile.modulate = Color("#9dd8d2") if bone_arrow else ENEMY_PROJECTILE_COLOR
	projectile.set_fixed_tick_managed(_fixed_tick_managed)
	projectile.hit_target.connect(_on_projectile_hit_target.bind(impact_sound))
	projectile.hit_obstacle.connect(_on_spitter_projectile_hit_obstacle.bind(impact_sound))
	projectile.add_to_group(ENEMY_PROJECTILE_GROUP)
	parent_node.add_child(projectile)
	if fire_imp:
		sound_requested.emit(&"fire_imp_shot")
	elif bone_arrow:
		CombatVfxScript.spawn(parent_node, &"bone_arrow", global_position, Vector2(facing_direction))
		sound_requested.emit(&"bone_archer_shot")
	else:
		sound_requested.emit(&"spitter_spit")
	return true


static func _projectile_target_at(target_cell: Vector2i, target_ref: WeakRef) -> Node:
	var target_player := target_ref.get_ref() as Node
	if target_player == null:
		return null
	if _read_entity_cell(target_player) != target_cell:
		return null
	return target_player


func _on_projectile_hit_target(target: Node, result: Dictionary, impact_sound: Variant = &"spitter_impact") -> void:
	if result.get("ok", false):
		attacked.emit(target, int(result.get("damage", 0)))
		var sound_name: StringName = impact_sound if impact_sound is StringName else (&"bone_archer_impact" if bool(impact_sound) else &"spitter_impact")
		sound_requested.emit(sound_name)


func _on_spitter_projectile_hit_obstacle(_obstacle_cell: Vector2i, impact_sound: Variant = &"spitter_impact") -> void:
	var sound_name: StringName = impact_sound if impact_sound is StringName else (&"bone_archer_impact" if bool(impact_sound) else &"spitter_impact")
	sound_requested.emit(sound_name)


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
			# It was already hunting the Player; dropping to IDLE would leave it
			# stuck whenever the Player is outside the detection range.
			_state = State.AGGRO
			queue_redraw()
		return

	if _state == State.TELEGRAPH:
		_rusher_telegraph_timer = maxf(_rusher_telegraph_timer - delta, 0.0)
		queue_redraw()
		if _rusher_telegraph_timer <= 0.0:
			_state = State.CHARGING
			queue_redraw()
			sound_requested.emit(&"rusher_charge")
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

			if not _can_enter_cell(next_cell):
				_rusher_charge_blocked = true
				_end_rusher_charge(occ_checker)
				return

			# Other entities do not block a charge; the rusher passes through them.
			_rusher_overlapping = _is_cell_occupied(next_cell, occ_checker)
			var old_cell := cell
			cell = next_cell
			_set_facing(_rusher_charge_direction)
			var from_visual_world := _get_rendered_movement_world_position()
			position = grid.cell_center(cell)
			_start_visual_move(from_visual_world, position, 0.05)
			CombatVfxScript.spawn(get_parent(), &"charge_trail", position, Vector2(_rusher_charge_direction), 0.8)
			_move_cooldown = 0.05
			queue_redraw()
			moved.emit(old_cell, cell)
		return

	var aligned: bool = player_cell.x == cell.x or player_cell.y == cell.y
	if not aligned or (_rusher_charge_blocked and not _has_line_of_sight(player_cell)):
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
		_rusher_charge_blocked = false
		_set_facing(_rusher_charge_direction)
		_rusher_telegraph_timer = RUSHER_TELEGRAPH_DURATION
		_state = State.TELEGRAPH
		queue_redraw()
		sound_requested.emit(&"rusher_warning")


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
		sound_requested.emit(&"exploder_warning")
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
			var damage: int = int(floor((EXPLODER_BASE_DAMAGE + 0.25 * hp_lost) * _damage_multiplier))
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
	_exploded = true
	_state = State.DEAD
	exploded.emit(global_position if is_inside_tree() else position)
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
	pool.set_fixed_tick_managed(true)
	get_parent().add_child(pool)
	sound_requested.emit(&"poison_pool")


func _spawn_lava_zone() -> void:
	var parent_node: Node = get_parent()
	if parent_node == null or grid == null or _player == null or not is_instance_valid(_player):
		return
	var target_cells: Array[Vector2i] = [cell]
	for dir in CARDINAL_DIRS:
		target_cells.append(cell + dir)
	for target_cell in target_cells:
		if not grid.in_bounds(target_cell) or not grid.is_walkable(target_cell):
			continue
		var lava := LavaZone.new()
		var res: Dictionary = lava.setup(grid, target_cell, _player, null)
		if not res.get("ok", false):
			lava.free()
			continue
		lava.configure_burn(
			true,
			LAVA_ORC_BURN_DURATION,
			LAVA_ORC_BURN_DAMAGE,
			LAVA_ORC_BURN_TICK_INTERVAL,
			true,
			LAVA_ORC_PUDDLE_CONTACT_DAMAGE
		)
		lava.set_fixed_tick_managed(_fixed_tick_managed)
		parent_node.add_child(lava)


func _try_step_away(player_cell: Vector2i, occ_checker: Callable) -> bool:
	var current_dist: int = absi(player_cell.x - cell.x) + absi(player_cell.y - cell.y)
	var best_dir := Vector2i.ZERO
	var best_dist := current_dist
	for dir in CARDINAL_DIRS:
		var next_cell: Vector2i = cell + dir
		if not _can_enter_cell(next_cell) or next_cell == player_cell:
			continue
		if occ_checker.is_valid() and bool(occ_checker.call(next_cell)):
			continue
		var next_dist: int = absi(player_cell.x - next_cell.x) + absi(player_cell.y - next_cell.y)
		if next_dist > best_dist:
			best_dist = next_dist
			best_dir = dir
	if best_dir == Vector2i.ZERO:
		return false
	var old_cell := cell
	cell = cell + best_dir
	_set_facing(best_dir)
	var from_visual_world := _get_rendered_movement_world_position()
	position = grid.cell_center(cell)
	_start_visual_move(from_visual_world, position, _move_interval)
	_move_cooldown = _move_interval
	queue_redraw()
	moved.emit(old_cell, cell)
	return true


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
	preferred = _order_by_path(preferred, player_cell)

	for dir in preferred:
		var next_cell: Vector2i = cell + dir
		if not _can_enter_cell(next_cell):
			continue
		if next_cell == player_cell:
			continue
		if occ_checker.is_valid() and bool(occ_checker.call(next_cell)):
			continue

		var old_cell := cell
		cell = next_cell
		_set_facing(dir)
		var from_visual_world := _get_rendered_movement_world_position()
		position = grid.cell_center(cell)
		_start_visual_move(from_visual_world, position, _move_interval)
		_rusher_overlapping = false
		_move_cooldown = _move_interval
		queue_redraw()
		moved.emit(old_cell, cell)
		return true

	return false


## Max BFS cells explored per step; a 13x9 room plus its doorways is ~130.
const PATH_SEARCH_LIMIT := 400


## Moves the directions that lie on a shortest walkable path to the player to
## the front, keeping their greedy order otherwise. In an open room this keeps
## the old greedy step; behind a pillar or crate it walks around instead of
## pushing into it. Pure function of the grid (no RNG), so replays match.
func _order_by_path(dirs: Array[Vector2i], player_cell: Vector2i) -> Array[Vector2i]:
	var dist := {player_cell: 0}
	var queue: Array[Vector2i] = [player_cell]
	var head := 0
	while head < queue.size() and queue.size() < PATH_SEARCH_LIMIT and not dist.has(cell):
		var current: Vector2i = queue[head]
		head += 1
		for dir in CARDINAL_DIRS:
			var next: Vector2i = current + dir
			if dist.has(next) or (next != cell and not _can_enter_cell(next)):
				continue
			dist[next] = dist[current] + 1
			queue.append(next)
	if not dist.has(cell):
		return dirs
	var on_path: Array[Vector2i] = []
	var others: Array[Vector2i] = []
	for dir in dirs:
		if int(dist.get(cell + dir, 1 << 30)) < int(dist[cell]):
			on_path.append(dir)
		else:
			others.append(dir)
	return on_path + others


func _set_facing(dir: Vector2i) -> void:
	facing_direction = dir
	if dir.x != 0:
		_facing_left = dir.x < 0


func _update_facing(target_cell: Vector2i) -> void:
	var dx: int = target_cell.x - cell.x
	var dy: int = target_cell.y - cell.y
	if absi(dx) >= absi(dy) and dx != 0:
		_set_facing(Vector2i(signi(dx), 0))
	elif dy != 0:
		_set_facing(Vector2i(0, signi(dy)))


static func _read_entity_cell(entity: Node) -> Vector2i:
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
		if not _can_enter_cell(next_cell):
			break
		path.append(next_cell)
		next_cell += _rusher_charge_direction
	return path


## Ends a charge. If the rusher stopped on a cell shared with another entity, it
## settles back along its charge line onto the nearest free cell so that no two
## entities stay stacked.
func _end_rusher_charge(occ_checker: Callable) -> void:
	if _rusher_charge_blocked:
		CombatVfxScript.spawn(get_parent(), &"charge_impact", global_position, Vector2(_rusher_charge_direction), 0.8)
		sound_requested.emit(&"rusher_wall")
	if _rusher_overlapping:
		var back: Vector2i = -_rusher_charge_direction
		var candidate: Vector2i = cell + back
		for _step in TELEGRAPH_MAX_CELLS:
			if not _can_enter_cell(candidate):
				break
			if not _is_cell_occupied(candidate, occ_checker):
				_settle_charge_at(candidate)
				break
			candidate += back
		if _rusher_overlapping:
			_settle_charge_off_line(occ_checker)
	_begin_rusher_stun()


func _settle_charge_off_line(occ_checker: Callable) -> void:
	var seen := {cell: true}
	var queue: Array[Vector2i] = [cell]
	var head := 0
	while head < queue.size() and head < PATH_SEARCH_LIMIT:
		var current := queue[head]
		head += 1
		for direction in CARDINAL_DIRS:
			var next := current + direction
			if seen.has(next) or not _can_enter_cell(next):
				continue
			var offset := (next - cell).abs()
			if offset.x + offset.y > TELEGRAPH_MAX_CELLS:
				continue
			if not _is_cell_occupied(next, occ_checker):
				_settle_charge_at(next)
				return
			seen[next] = true
			queue.append(next)


func _settle_charge_at(next_cell: Vector2i) -> void:
	var old_cell := cell
	cell = next_cell
	position = grid.cell_center(cell)
	_rusher_overlapping = false
	moved.emit(old_cell, cell)


func _can_enter_cell(target_cell: Vector2i) -> bool:
	return grid.is_walkable(target_cell) and (not room_bounds.has_area() or room_bounds.has_point(target_cell))


func _is_cell_occupied(target_cell: Vector2i, occ_checker: Callable) -> bool:
	return occ_checker.is_valid() and bool(occ_checker.call(target_cell))


func _draw_rusher_telegraph() -> void:
	var path: Array[Vector2i] = get_rusher_charge_path()
	if path.is_empty():
		return
	var progress: float = 1.0 - _rusher_telegraph_timer / RUSHER_TELEGRAPH_DURATION
	var alpha: float = lerpf(0.35, 0.9, progress)
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var direction := Vector2(_rusher_charge_direction)
	var perpendicular := Vector2(-direction.y, direction.x)
	var line_color := Color(1.0, 0.82, 0.56, alpha)
	var wind_phase := fposmod(_rusher_telegraph_timer * 22.0, cell_size)
	for path_cell in path:
		var center := Vector2(path_cell - cell) * cell_size
		draw_arc(center, cell_size * 0.34, 0.0, TAU, 16, Color(line_color, alpha * 0.7), 1.5)
		for streak in 2:
			var start := center + direction * (wind_phase - cell_size * 0.5 + float(streak) * cell_size * 0.5)
			draw_line(start - perpendicular * 4.0, start + perpendicular * 4.0, Color(line_color, alpha * 0.75), 1.2)
	draw_arc(Vector2.ZERO, cell_size * 0.48, PI, TAU, 18, Color(line_color, alpha), 2.0)
	draw_line(-direction * 4.0 - perpendicular * 4.0, -direction * 15.0 - perpendicular * 8.0, Color(DUST_COLOR, alpha * 0.8), 2.0)
	draw_line(-direction * 3.0 + perpendicular * 4.0, -direction * 13.0 + perpendicular * 8.0, Color(DUST_COLOR, alpha * 0.65), 1.5)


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
	var progress: float = 1.0 - _exploder_warning_timer / EXPLODER_WARNING_DURATION
	var color := Color(1.0, 0.35, 0.18, 0.9 if _exploder_warning_flash_visible else 0.55)
	if _exploder_warning_flash_visible:
		color = Color(1.0, 0.8, 0.35, 1.0)
	draw_arc(Vector2.ZERO, cell_size * 1.5 * progress, 0.0, TAU, 32, Color(color, 0.75), 2.5)
	draw_arc(Vector2.ZERO, cell_size * 0.5 + cell_size * progress, 0.0, TAU, 28,
		Color(1.0, 0.42, 0.2, 0.8), 1.5)
	for i in 8:
		var angle := TAU * float(i) / 8.0 + progress * 0.35
		var direction := Vector2.from_angle(angle)
		var start := direction * cell_size * 0.65
		var end := direction * cell_size * (0.82 + 0.12 * sin(progress * PI))
		draw_line(start, end, Color(1.0, 0.55, 0.2, 0.7), 1.5)
func _get_archetype_frames() -> Array[Rect2]:
	var moving := _state == State.AGGRO or _state == State.CHARGING
	return get_archetype_frames(_archetype, moving)


static func get_archetype_frames(archetype: Archetype, moving: bool = false) -> Array[Rect2]:
	match archetype:
		Archetype.SPITTER:
			return Atlas.NECROMANCER_FRAMES
		Archetype.BONE_ARCHER:
			return Atlas.NECROMANCER_FRAMES
		Archetype.RUSHER:
			return Atlas.WOGOL_RUN_FRAMES if moving else Atlas.WOGOL_IDLE_FRAMES
		Archetype.CRYPT_GUARD:
			return Atlas.SKELET_RUN_FRAMES if moving else Atlas.SKELET_IDLE_FRAMES
		Archetype.GRAVE_WITCH:
			return Atlas.NECROMANCER_FRAMES
		Archetype.POISON_SLIME:
			return Atlas.SWAMPY_FRAMES
		Archetype.EXPLODER:
			return Atlas.CHORT_RUN_FRAMES if moving else Atlas.CHORT_IDLE_FRAMES
		Archetype.FIRE_IMP:
			return Atlas.IMP_RUN_FRAMES if moving else Atlas.IMP_IDLE_FRAMES
		Archetype.LAVA_ORC:
			return Atlas.ORC_WARRIOR_RUN_FRAMES if moving else Atlas.ORC_WARRIOR_IDLE_FRAMES
		_:
			return Atlas.SKELET_RUN_FRAMES if moving else Atlas.SKELET_IDLE_FRAMES


func _draw_atlas_sprite(region: Rect2, draw_size: Vector2, tint: Color = Color.WHITE) -> float:
	var draw_position := Vector2(
		-draw_size.x * 0.5,
		float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y
	)
	if _facing_left:
		draw_set_transform(Vector2.ZERO, 0.0, Vector2(-1.0, 1.0))
	draw_texture_rect_region(_sprite_sheet, Rect2(draw_position, draw_size), region, tint)
	if _facing_left:
		draw_set_transform(Vector2.ZERO)
	return draw_position.y


func _draw_health_bar(bottom_center: Vector2, bar_width: float) -> void:
	if is_health_bar_visible():
		HealthBarScript.draw(self, bottom_center, float(_current_hp) / float(_max_hp), bar_width)


func _draw_attack_windup_telegraph() -> void:
	var duration := FIRE_IMP_WINDUP_DURATION if _archetype == Archetype.FIRE_IMP else LAVA_ORC_WINDUP_DURATION
	var progress := clampf(1.0 - _attack_windup_timer / maxf(duration, 0.01), 0.0, 1.0)
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var dir := Vector2(facing_direction).normalized() if facing_direction != Vector2i.ZERO else Vector2.DOWN
	var color := Color(1.0, 0.56, 0.16, 0.4 + 0.5 * progress)
	draw_arc(Vector2.ZERO, cell_size * (0.45 - 0.12 * progress), 0.0, TAU, 20, color, 2.0)
	draw_line(dir * 6.0, dir * (12.0 + 8.0 * progress), Color(1.0, 0.85, 0.35, 0.85), 2.0)


func _draw_crypt_guard_telegraph() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	if _guard_attack_phase == 1:
		var progress: float = 1.0 - _guard_timer / CRYPT_GUARD_NORMAL_WINDUP
		var dir := Vector2(facing_direction)
		var center := dir * cell_size * 0.65
		var angle := dir.angle()
		draw_arc(center, cell_size * 0.45, angle - 0.9, angle + 0.9, 14, Color(1.0, 0.72, 0.35, lerpf(0.35, 0.9, progress)), 2.0)
	elif _guard_attack_phase == 2:
		var progress: float = 1.0 - _guard_timer / CRYPT_GUARD_SLAM_WINDUP
		var offset := Vector2(_guard_slam_cell - cell) * cell_size
		var radius := CRYPT_GUARD_SLAM_RADIUS_TILES * cell_size
		var alpha := lerpf(0.3, 0.85, progress)
		draw_circle(offset, radius * progress, Color(0.85, 0.28, 0.22, alpha * 0.22))
		draw_arc(offset, radius, 0.0, TAU, 28, Color(1.0, 0.42, 0.28, alpha), 2.5)


func _draw_bone_archer_telegraph() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	if _archer_phase == 1:
		var progress: float = 1.0 - _archer_timer / BONE_ARCHER_SINGLE_WINDUP
		var end_pos := _archer_aim_dir * cell_size * 2.5
		draw_line(Vector2.ZERO, end_pos, Color(0.62, 0.85, 0.83, lerpf(0.3, 0.85, progress)), 1.5)
	elif _archer_phase == 2:
		var progress: float = 1.0 - _archer_timer / BONE_ARCHER_FAN_WINDUP
		var alpha := lerpf(0.3, 0.85, progress)
		for deg in [-BONE_ARCHER_FAN_ANGLE_DEG, 0.0, BONE_ARCHER_FAN_ANGLE_DEG]:
			var ray_dir := _archer_aim_dir.rotated(deg_to_rad(deg))
			draw_line(Vector2.ZERO, ray_dir * cell_size * 2.8, Color(0.62, 0.92, 0.88, alpha), 1.8)


func _draw_grave_witch_curse() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var radius := GRAVE_WITCH_CURSE_RADIUS_TILES * cell_size
	if _witch_casting:
		var progress: float = 1.0 - _witch_telegraph_timer / GRAVE_WITCH_CURSE_TELEGRAPH
		var offset := Vector2(_witch_curse_cell - cell) * cell_size
		var alpha := lerpf(0.3, 0.9, progress)
		draw_circle(offset, radius * progress, Color(0.58, 0.22, 0.82, alpha * 0.22))
		draw_arc(offset, radius, 0.0, TAU, 28, Color(0.72, 0.35, 0.95, alpha), 2.2)
		draw_arc(offset, radius * 0.55, 0.0, TAU, 20, Color(0.32, 0.88, 0.52, alpha * 0.8), 1.5)
	if _witch_active_visual_timer > 0.0:
		var offset := Vector2(_witch_active_visual_cell - cell) * cell_size
		var alpha := clampf(_witch_active_visual_timer / 0.6, 0.0, 1.0)
		draw_circle(offset, radius, Color(0.45, 0.18, 0.72, alpha * 0.28))
		draw_arc(offset, radius, 0.0, TAU, 28, Color(0.35, 0.95, 0.55, alpha * 0.85), 2.0)


func _draw_resurrection_effect() -> void:
	var cell_size := float(DungeonGrid.CELL_SIZE)
	var progress: float = 1.0 - clampf(_resurrection_timer / RESURRECTION_DELAY, 0.0, 1.0)
	var pulse := 0.65 + 0.35 * sin(_anim_time * 14.0)
	var outer_r := cell_size * lerpf(0.85, 0.38, progress)
	draw_circle(Vector2.ZERO, cell_size * 0.42, Color(0.52, 0.2, 0.78, 0.22 * pulse))
	draw_arc(Vector2.ZERO, outer_r, 0.0, TAU, 24, Color(0.72, 0.32, 0.98, 0.85), 2.0)
	draw_arc(Vector2.ZERO, outer_r * 0.65, 0.0, TAU, 20, Color(0.3, 0.92, 0.55, 0.8 * pulse), 1.6)
	for i in 6:
		var angle := TAU * float(i) / 6.0 + progress * 3.0
		var p := Vector2.from_angle(angle) * outer_r
		draw_circle(p, 2.2, Color(0.35, 0.95, 0.6, 0.9))


func _draw() -> void:
	if not _initialized:
		return
	if _state == State.RESURRECTING:
		_draw_resurrection_effect()
		return
	if _is_dead:
		return
	var shadow_center := _visual_world_position - position + Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.34 + _get_visual_bob_offset()
	)
	CombatVfxScript.draw_shadow(self, shadow_center, DungeonGrid.CELL_SIZE * 0.46, 7.0)
	if _sprite_sheet == null:
		_sprite_sheet = Atlas.get_texture()
	if _state == State.TELEGRAPH:
		if _archetype == Archetype.RUSHER:
			_draw_rusher_telegraph()
		elif _archetype == Archetype.CRYPT_GUARD:
			_draw_crypt_guard_telegraph()
		elif _archetype == Archetype.BONE_ARCHER:
			_draw_bone_archer_telegraph()
		elif _archetype == Archetype.GRAVE_WITCH:
			_draw_grave_witch_curse()
		else:
			_draw_attack_windup_telegraph()
	elif _state == State.WARNING:
		_draw_explosion_warning()
	if _archetype == Archetype.GRAVE_WITCH and _witch_active_visual_timer > 0.0 and _state != State.TELEGRAPH:
		_draw_grave_witch_curse()
	var hp_y: float
	var visual_offset := Vector2.ZERO
	if _visual_sprite != null:
		visual_offset = _get_visual_health_bar_offset()
	if _sprite_sheet != null:
		var frames := _get_archetype_frames()
		var region: Rect2 = frames[_anim_frame % frames.size()]
		var scale_factor := 1.6 if region.size.y <= 16.0 else 1.45
		if _visual_sprite == null:
			var mod := Color.WHITE
			if _state == State.WARNING and _exploder_warning_flash_visible:
				mod = Color(1.6, 0.7, 1.6, 1.0)
			elif _state == State.TELEGRAPH:
				mod = Color(1.4, 0.75, 0.55, 1.0)
			elif _state == State.STUNNED:
				mod = Color(0.6, 0.6, 0.75, 1.0)
			hp_y = _draw_atlas_sprite(region, region.size * scale_factor, mod) - 3.0
		else:
			var draw_size := region.size * scale_factor
			hp_y = float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y - 3.0
	else:
		var side := DungeonGrid.CELL_SIZE * 0.6
		var fill_color: Color = BODY_COLOR
		if _state == State.AGGRO or _state == State.SHOOTING or _state == State.CHARGING:
			fill_color = AGGRO_COLOR
		elif _state == State.WARNING:
			fill_color = WARNING_COLOR if _exploder_warning_flash_visible else AGGRO_COLOR
		elif _state == State.STUNNED:
			fill_color = STUNNED_BODY_COLOR
		draw_rect(
			Rect2(
				visual_offset + Vector2.ONE * (-side * 0.5),
				Vector2.ONE * side
			),
			fill_color
		)
		hp_y = -side * 0.65
	if _state == State.STUNNED:
		_draw_stun_effect(DungeonGrid.CELL_SIZE * 0.6)
	_draw_health_bar(Vector2(visual_offset.x, hp_y + visual_offset.y), HEALTH_BAR_WIDTH_PX)
