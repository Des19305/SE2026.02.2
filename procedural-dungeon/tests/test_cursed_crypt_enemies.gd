extends "res://tests/test_case.gd"
## Focused tests for Floor 2 Cursed Crypt enemies (Crypt Guard, Bone Archer,
## Grave Witch), shared Resurrection mechanic, and 20/20/20/40 spawn distribution.

const DungeonGridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")

var _root: Node2D = null
var _grid: DungeonGrid = null
var _player: Player = null
var _combat: CombatManager = null


func before_each() -> void:
	_root = Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_root)
	var cells: Array = []
	for y in 15:
		var row: Array = []
		for x in 15:
			var is_border: bool = (x == 0 or y == 0 or x == 14 or y == 14)
			row.append(DungeonGrid.WALL if is_border else DungeonGrid.FLOOR)
		cells.append(row)
	var built: Dictionary = DungeonGridScript.from_dungeon({
		"ok": true,
		"width": 15,
		"height": 15,
		"tiles": cells,
		"start_cell": Vector2i(7, 7),
		"boss_cell": Vector2i(13, 13),
	})
	_grid = built["grid"]

	_player = PlayerScript.new()
	_root.add_child(_player)
	_player.set_fixed_tick_managed(true)
	_player.setup(_grid)
	_player.set_process(false)

	_combat = CombatManagerScript.new()
	_root.add_child(_combat)


func after_each() -> void:
	if is_instance_valid(_root):
		_root.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	_root = null
	_grid = null
	_player = null
	_combat = null


func _make_enemy(archetype: int, cell: Vector2i, hp: int = -1) -> Enemy:
	var enemy := EnemyScript.new()
	var init_hp: int = hp if hp > 0 else EnemyScript.get_archetype_base_hp(archetype)
	var res: Dictionary = enemy.setup(_grid, cell, init_hp)
	check(res.get("ok", false), "enemy setup ok")
	enemy._set_archetype(archetype)
	enemy.set_fixed_tick_managed(true)
	enemy.set_process(false)
	enemy.setup_ai(_player, _combat)
	_root.add_child(enemy)
	return enemy


func test_crypt_guard_normal_attack_and_recovery() -> void:
	var guard := _make_enemy(EnemyScript.Archetype.CRYPT_GUARD, Vector2i(6, 7))
	var start_hp: int = _player.get_current_hp()
	# Step 1: enters aggro & starts normal attack wind-up (0.55s)
	guard.step_tick(0.05)
	check_eq(guard.get_state(), EnemyScript.State.TELEGRAPH, "guard enters telegraph for normal attack")
	check_eq(_player.get_current_hp(), start_hp, "no damage during wind-up")
	# Advance past 0.55s wind-up
	for _i in 12:
		guard.step_tick(0.05)
	check_eq(_player.get_current_hp(), start_hp - guard.get_attack_damage(), "normal attack deals expected damage")
	# During recovery (0.65s), guard should not immediately start another telegraph
	guard.step_tick(0.1)
	check_eq(guard.get_state(), EnemyScript.State.AGGRO, "guard is in recovery, not telegraphing")


func test_crypt_guard_ground_slam_hit_and_dodge() -> void:
	# Case 1: Player stays in slam radius (1.5 tiles) and gets hit for 1.6x damage
	var guard := _make_enemy(EnemyScript.Archetype.CRYPT_GUARD, Vector2i(6, 7))
	guard.force_crypt_guard_heavy_next(true)
	var start_hp: int = _player.get_current_hp()
	guard.step_tick(0.05)
	check_eq(guard.get_state(), EnemyScript.State.TELEGRAPH, "guard telegraphs ground slam")
	# Still telegraphing at 0.5s (< 1.1s)
	for _i in 9:
		guard.step_tick(0.05)
	check_eq(_player.get_current_hp(), start_hp, "player not damaged before 1.1s slam wind-up")
	# Finish wind-up
	for _i in 15:
		guard.step_tick(0.05)
	var expected_slam: int = int(round(float(guard.get_attack_damage()) * EnemyScript.CRYPT_GUARD_SLAM_DAMAGE_MULT))
	check_eq(_player.get_current_hp(), start_hp - expected_slam, "ground slam deals 1.6x normal damage")

	# Case 2: Player moves outside 1.5 tile radius during wind-up -> avoids damage
	var guard2 := _make_enemy(EnemyScript.Archetype.CRYPT_GUARD, Vector2i(6, 7))
	guard2.force_crypt_guard_heavy_next(true)
	var hp_before_dodge: int = _player.get_current_hp()
	guard2.step_tick(0.05)
	check_eq(guard2.get_state(), EnemyScript.State.TELEGRAPH, "guard2 telegraphs ground slam")
	# Player steps 2 tiles away (> 1.5 tiles)
	_player.cell = Vector2i(9, 7)
	_player.position = _grid.cell_center(_player.cell)
	for _i in 24:
		guard2.step_tick(0.05)
	check_eq(_player.get_current_hp(), hp_before_dodge, "player dodges ground slam by leaving 1.5 tile radius")


func test_bone_archer_single_shot() -> void:
	var archer := _make_enemy(EnemyScript.Archetype.BONE_ARCHER, Vector2i(2, 7))
	archer.set_archer_attack_override(0) # Force Single Shot
	archer.step_tick(0.05)
	check_eq(archer.get_state(), EnemyScript.State.TELEGRAPH, "archer telegraphs single shot")
	var projectiles_before := _count_enemy_projectiles()
	check_eq(projectiles_before, 0, "no projectile during wind-up")
	for _i in 14:
		archer.step_tick(0.05)
	var projs := _get_enemy_projectiles()
	check_eq(projs.size(), 1, "single shot spawns exactly 1 projectile")
	if projs.size() == 1:
		check_eq(projs[0].damage, archer.get_attack_damage(), "single shot has full arrow damage")
	check(archer.get_attack_cooldown() > 1.5, "single shot sets ~1.8s cooldown")


func test_bone_archer_fan_shot_sequential() -> void:
	var archer := _make_enemy(EnemyScript.Archetype.BONE_ARCHER, Vector2i(2, 7))
	archer.set_archer_attack_override(1) # Force Fan Shot
	archer.step_tick(0.05)
	check_eq(archer.get_state(), EnemyScript.State.TELEGRAPH, "archer telegraphs fan shot")
	# Advance to just after 0.9s wind-up -> only 1st arrow should be fired (not simultaneous!)
	for _i in 18:
		archer.step_tick(0.05)
	check_eq(_count_enemy_projectiles(), 1, "fan shot fires 1st arrow first, not all 3 simultaneously")
	# Advance 0.15s -> 2nd arrow
	for _i in 3:
		archer.step_tick(0.05)
	check_eq(_count_enemy_projectiles(), 2, "fan shot fires 2nd arrow after 0.15s")
	# Advance 0.15s -> 3rd arrow
	for _i in 3:
		archer.step_tick(0.05)
	var projs := _get_enemy_projectiles()
	check_eq(projs.size(), 3, "fan shot fires 3 arrows total")
	if projs.size() == 3:
		var expected_dmg: int = maxi(int(round(float(archer.get_attack_damage()) * EnemyScript.BONE_ARCHER_FAN_DAMAGE_RATIO)), 1)
		check_eq(projs[0].damage, expected_dmg, "fan arrow damage is 0.55x single shot")
		var angle0: float = projs[0].velocity_dir.angle()
		var angle1: float = projs[1].velocity_dir.angle()
		var angle2: float = projs[2].velocity_dir.angle()
		check(absf(rad_to_deg(angle1 - angle0) - 20.0) < 1.0, "fan arrow 0->1 spread is ~20 degrees")
		check(absf(rad_to_deg(angle2 - angle1) - 20.0) < 1.0, "fan arrow 1->2 spread is ~20 degrees")
	check(archer.get_attack_cooldown() > 3.0, "fan shot sets ~3.5s cooldown")


func test_grave_witch_curse_slow_dot_expiry_and_non_stacking() -> void:
	var witch := _make_enemy(EnemyScript.Archetype.GRAVE_WITCH, Vector2i(3, 7))
	var start_hp: int = _player.get_current_hp()
	witch.step_tick(0.05)
	check_eq(witch.get_state(), EnemyScript.State.TELEGRAPH, "grave witch telegraphs curse")
	check(not _player.is_cursed(), "player not cursed during telegraph")
	# Advance past 0.9s telegraph
	for _i in 19:
		witch.step_tick(0.05)
	check(_player.is_cursed(), "player is cursed after telegraph")
	check(absf(_player.get_movement_speed_multiplier() - 0.7) < 0.01, "curse reduces movement speed by 30%")

	# Re-apply curse while active -> should refresh duration without stacking slow
	_player.apply_curse(2.5, 0.7, 2, 0.5, witch)
	check(absf(_player.get_movement_speed_multiplier() - 0.7) < 0.01, "reapplying curse does not stack slow")
	check(absf(_player.get_curse_remaining() - 2.5) < 0.01, "reapplying curse refreshes duration")

	# Step player for 2.5s (50 ticks of 0.05s) -> 5 ticks of 2 damage = 10 total, then expires
	for _i in 50:
		_player.step_tick(0.05)
	check(not _player.is_cursed(), "curse expires after 2.5s")
	check(absf(_player.get_movement_speed_multiplier() - 1.0) < 0.01, "movement speed restored after curse expires")
	check_eq(_player.get_current_hp(), start_hp - 10, "curse deals 5 ticks of 2 damage over 2.5s")


func test_resurrection_success_delay_hp_once_and_no_duplicate_death() -> void:
	var guard := _make_enemy(EnemyScript.Archetype.CRYPT_GUARD, Vector2i(6, 7), 40)
	guard.set_resurrection_override(1) # Force resurrection success
	var died_count := [0]
	var res_started := [0]
	var res_done := [0]
	guard.died.connect(func(_src): died_count[0] += 1)
	guard.resurrection_started.connect(func(_e): res_started[0] += 1)
	guard.resurrected.connect(func(_e): res_done[0] += 1)

	# First lethal hit -> enters RESURRECTING, does NOT emit died
	guard.take_damage(40, _player)
	check_eq(guard.get_state(), EnemyScript.State.RESURRECTING, "enters RESURRECTING state")
	check(guard.is_resurrecting(), "is_resurrecting() is true")
	check(not guard.is_alive(), "is_alive() is false while resurrecting")
	check_eq(died_count[0], 0, "died not emitted on first death when resurrecting")
	check_eq(res_started[0], 1, "resurrection_started emitted")

	# While resurrecting, enemy cannot attack or deal damage
	var player_hp: int = _player.get_current_hp()
	for _i in 20: # 1.0s < 1.5s
		guard.step_tick(0.05)
	check(guard.is_resurrecting(), "still resurrecting at 1.0s")
	check_eq(_player.get_current_hp(), player_hp, "cannot attack or deal damage while resurrecting")

	# Complete 1.5s delay
	for _i in 11: # +0.55s -> 1.55s
		guard.step_tick(0.05)
	check(guard.is_alive(), "alive after 1.5s resurrection")
	check(guard.has_resurrected(), "marked as having resurrected")
	check_eq(guard.get_current_hp(), 20, "restores exactly 50% of max HP (20/40)")
	check_eq(res_done[0], 1, "resurrected signal emitted once")

	# Second lethal hit -> permanent death, emits died ONCE
	guard.take_damage(20, _player)
	check_eq(guard.get_state(), EnemyScript.State.DEAD, "second death is permanent")
	check(not guard.is_resurrecting(), "cannot resurrect a second time")
	check_eq(died_count[0], 1, "died emitted exactly once on final death")


func test_resurrection_failure_and_floor1_ineligible() -> void:
	var witch := _make_enemy(EnemyScript.Archetype.GRAVE_WITCH, Vector2i(5, 7), 24)
	witch.set_resurrection_override(0) # Force fail
	var died_count := [0]
	witch.died.connect(func(_src): died_count[0] += 1)
	witch.take_damage(24, _player)
	check_eq(witch.get_state(), EnemyScript.State.DEAD, "failed resurrection roll dies immediately")
	check_eq(died_count[0], 1, "died emitted once on failed resurrection")

	# Floor 1 enemy (CRAWLER) must NEVER resurrect even if override is set
	var crawler := _make_enemy(EnemyScript.Archetype.CRAWLER, Vector2i(4, 7), 36)
	crawler.set_resurrection_override(1)
	var crawler_died := [0]
	crawler.died.connect(func(_src): crawler_died[0] += 1)
	crawler.take_damage(36, _player)
	check_eq(crawler.get_state(), EnemyScript.State.DEAD, "floor 1 enemy never resurrects")
	check_eq(crawler_died[0], 1, "floor 1 enemy dies permanently")


func test_resurrection_deterministic_replay() -> void:
	var successes := 0
	for i in 200:
		var a: bool = EnemyScript.roll_resurrection_for(4242, i)
		var b: bool = EnemyScript.roll_resurrection_for(4242, i)
		check_eq(a, b, "resurrection roll is deterministic for seed+index %d" % i)
		if a:
			successes += 1
	check(successes > 30 and successes < 90, "resurrection rate is near 30%% over 200 rolls (got %d)" % successes)


func test_floor2_spawn_distribution_and_eligibility() -> void:
	var f1_pool: Array = FloorRoster.value(1, "enemies")
	var f2_pool: Array = FloorRoster.value(2, "enemies")
	var f3_pool: Array = FloorRoster.value(3, "enemies")

	for new_type in [EnemyScript.Archetype.CRYPT_GUARD, EnemyScript.Archetype.BONE_ARCHER, EnemyScript.Archetype.GRAVE_WITCH]:
		check(not f1_pool.has(new_type), "Floor 1 must not contain Floor 2 enemy %d" % new_type)
		check(not f3_pool.has(new_type), "Floor 3 must not contain Floor 2 enemy %d" % new_type)
		check(f2_pool.has(new_type), "Floor 2 must contain enemy %d" % new_type)

	var total := float(f2_pool.size())
	var guard_pct: float = float(f2_pool.count(EnemyScript.Archetype.CRYPT_GUARD)) / total
	var archer_pct: float = float(f2_pool.count(EnemyScript.Archetype.BONE_ARCHER)) / total
	var witch_pct: float = float(f2_pool.count(EnemyScript.Archetype.GRAVE_WITCH)) / total
	var existing_pct: float = 1.0 - guard_pct - archer_pct - witch_pct

	check(absf(guard_pct - 0.20) < 0.001, "Crypt Guard spawn weight is 20%")
	check(absf(archer_pct - 0.20) < 0.001, "Bone Archer spawn weight is 20%")
	check(absf(witch_pct - 0.20) < 0.001, "Grave Witch spawn weight is 20%")
	check(absf(existing_pct - 0.40) < 0.001, "Existing Floor 1 enemies spawn weight is 40%")


func test_dedicated_cursed_crypt_sprites_and_animations() -> void:
	var sprites := preload("res://scripts/visuals/cursed_crypt_enemy_sprites.gd")
	for anim in [
		&"crypt_guard_idle", &"crypt_guard_move", &"crypt_guard_normal_windup", &"crypt_guard_slam_windup", &"crypt_guard_recovery",
		&"bone_archer_idle", &"bone_archer_move", &"bone_archer_single_windup", &"bone_archer_fan_windup", &"bone_archer_shoot",
		&"grave_witch_idle", &"grave_witch_move", &"grave_witch_cast",
	]:
		check(sprites.has_animation(anim), "has dedicated animation %s" % anim)
		var tex: Texture2D = sprites.get_frame(anim, 0)
		check(tex != null and tex.get_width() == 32 and tex.get_height() == 32, "%s frame 0 is 32x32" % anim)

	var guard := _make_enemy(EnemyScript.Archetype.CRYPT_GUARD, Vector2i(5, 7))
	var archer := _make_enemy(EnemyScript.Archetype.BONE_ARCHER, Vector2i(4, 7))
	var witch := _make_enemy(EnemyScript.Archetype.GRAVE_WITCH, Vector2i(3, 7))
	var crawler := _make_enemy(EnemyScript.Archetype.CRAWLER, Vector2i(2, 7))
	guard._update_visual_sprite()
	archer._update_visual_sprite()
	witch._update_visual_sprite()
	crawler._update_visual_sprite()

	check(guard._visual_sprite.texture != crawler._visual_sprite.texture, "Crypt Guard does not reuse Crawler sprite")
	check(archer._visual_sprite.texture != crawler._visual_sprite.texture, "Bone Archer does not reuse Crawler sprite")
	check(witch._visual_sprite.texture != crawler._visual_sprite.texture, "Grave Witch does not reuse Crawler sprite")
	check(guard._visual_sprite.texture != archer._visual_sprite.texture, "Crypt Guard and Bone Archer have distinct textures")
	check(archer._visual_sprite.texture != witch._visual_sprite.texture, "Bone Archer and Grave Witch have distinct textures")


func test_curse_visual_follows_interpolated_player_position() -> void:
	_player.apply_curse(2.5, 0.7, 2, 0.5, null)
	check(_player.is_cursed(), "player is cursed")
	# Simulate mid-step movement interpolation (logical position snapped to (8, 7), visual still halfway from (7, 7))
	var from_world: Vector2 = _grid.cell_center(Vector2i(7, 7))
	var to_world: Vector2 = _grid.cell_center(Vector2i(8, 7))
	_player.cell = Vector2i(8, 7)
	_player.position = to_world
	_player._start_visual_move(from_world, to_world, 0.2)
	_player._update_visual_move(0.1) # 50% interpolated
	var origin: Vector2 = _player.get_status_visual_local_origin()
	var expected_x: float = (_player.get_visual_world_position() - _player.position).x
	check(absf(origin.x - expected_x) < 0.01, "Curse visual X matches interpolated rendered offset")
	check(absf(origin.x) > 5.0, "Curse visual does not snap to logical grid position (0, 0) mid-step")
	# Finish interpolation -> arrives cleanly at (0, 0) local offset
	_player._update_visual_move(0.15)
	var settled: Vector2 = _player.get_status_visual_local_origin()
	check(settled.length() < 0.01, "Curse visual settles at player position when interpolation completes")


func _get_enemy_projectiles() -> Array:
	var result: Array = []
	for child in _root.get_children():
		if child is ProjectileScript and child.is_in_group(EnemyScript.ENEMY_PROJECTILE_GROUP):
			result.append(child)
	return result


func _count_enemy_projectiles() -> int:
	return _get_enemy_projectiles().size()
