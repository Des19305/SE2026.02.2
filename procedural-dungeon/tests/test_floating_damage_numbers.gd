extends "res://tests/test_case.gd"

const MainScene := preload("res://main.tscn")
const DamageNumberScript := preload("res://scenes/ui/damage_number.gd")

const TEST_CONFIG := {
	"width": 30,
	"height": 30,
	"min_rooms": 3,
	"max_rooms": 4,
	"min_room_size": 3,
	"max_room_size": 6,
}

var main: Main
var records_dir: String


func after_each() -> void:
	if is_instance_valid(main):
		if main.get_parent() != null:
			main.get_parent().remove_child(main)
		main.queue_free()
	_remove_dir(records_dir)
	main = null


func _start_main(run_seed: int = 42, config: Dictionary = TEST_CONFIG) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	records_dir = "user://test_floating_damage/%d" % Time.get_ticks_usec()
	main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	main.auto_start_run = false
	tree.root.add_child(main)
	await tree.process_frame
	var start_res: Dictionary = main.start_run(run_seed, config)
	check(start_res.get("ok", false), "test run should start cleanly: %s" % str(start_res.get("error", "")))
	await tree.process_frame


func _remove_dir(path: String) -> void:
	if path.is_empty():
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _find_adjacent_walkable(origin: Vector2i) -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = origin + dir
		if main.dungeon_grid.is_walkable(candidate) and main._get_attack_target_at_cell(candidate) == null:
			return candidate
	return Vector2i(-1, -1)


func _find_two_step_line_from_player() -> Dictionary:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var step1: Vector2i = main.player.cell + dir
		var step2: Vector2i = main.player.cell + dir * 2
		if (
			main.dungeon_grid.is_walkable(step1)
			and main.dungeon_grid.is_walkable(step2)
			and main._get_attack_target_at_cell(step1) == null
			and main._get_attack_target_at_cell(step2) == null
		):
			return {"dir": dir, "cell": step2}
	return {}


func test_enemy_hit_spawns_damage_number_at_position_with_enemy_color() -> void:
	await _start_main()
	var target_cell: Vector2i = _find_adjacent_walkable(main.player.cell)
	check(target_cell != Vector2i(-1, -1), "should find an adjacent walkable cell for Enemy")
	if target_cell == Vector2i(-1, -1):
		return

	var spawn_res: Dictionary = main.spawn_enemy(target_cell, 30)
	check(spawn_res.get("ok", false), "Enemy should spawn adjacent to player")
	var enemy: Enemy = spawn_res.get("enemy")
	check(enemy != null, "spawned Enemy should be non-null")
	if enemy == null:
		return

	main.player.set_facing_direction(target_cell - main.player.cell)
	var attack_res: Dictionary = main.player.try_attack(enemy)
	check(attack_res.get("ok", false), "melee attack on Enemy should succeed")

	var numbers: Array = main.get_active_damage_numbers()
	check_eq(numbers.size(), 1, "hitting Enemy should spawn exactly one damage number")
	if numbers.is_empty():
		return

	var dmg: DamageNumber = numbers[0] as DamageNumber
	check(dmg != null, "spawned node should be a DamageNumber")
	check_eq(dmg.text, "-%d" % main.player.get_attack_damage(),
		"damage number should display exact negative damage amount")
	check(dmg.position.y < enemy.position.y,
		"damage number should spawn above Enemy world position")
	check(absf(dmg.position.x - enemy.position.x) <= DamageNumberScript.SPAWN_X_JITTER_MAX + 0.01,
		"damage number horizontal offset should stay close to Enemy")
	check_eq(dmg.get_color(), DamageNumberScript.ENEMY_HIT_COLOR,
		"Enemy damage number should use enemy-hit color")
	check_eq(dmg.mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"damage number should ignore mouse input")
	check_eq(dmg.get_label().mouse_filter, Control.MOUSE_FILTER_IGNORE,
		"damage number inner label should ignore mouse input")


func test_projectile_hit_spawns_damage_number_on_enemy() -> void:
	await _start_main()
	var line: Dictionary = _find_two_step_line_from_player()
	check(not line.is_empty(), "should find a 2-cell walkable line from player")
	if line.is_empty():
		return

	var dir: Vector2i = line["dir"]
	var target_cell: Vector2i = line["cell"]
	var spawn_res: Dictionary = main.spawn_enemy(target_cell, 30)
	check(spawn_res.get("ok", false), "Enemy should spawn at projectile target cell")
	var enemy: Enemy = spawn_res.get("enemy")
	if enemy == null:
		return
	enemy._move_cooldown = 5.0
	enemy._attack_cooldown = 5.0
	main.player._invulnerability_timer = 5.0

	main.player.set_facing_direction(dir)
	main.player.auto_target_enabled = false
	main.player.set_equipment_combat_stats({"attack_damage": 7, "pierce_count": 1})
	var fire_res: Dictionary = main.player.fire_projectile()
	check(fire_res.get("ok", false), "player projectile should fire")

	for _tick in range(30):
		main.advance_fixed_tick()
		if not main.get_active_damage_numbers().is_empty():
			break
	main.advance_fixed_tick()

	var numbers: Array = main.get_active_damage_numbers()
	check_eq(numbers.size(), 1, "projectile hit on Enemy should spawn one damage number")
	if numbers.is_empty():
		return

	var dmg: DamageNumber = numbers[0] as DamageNumber
	check_eq(dmg.text, "-%d" % (Player.BASE_ATTACK_DAMAGE + 7),
		"projectile damage number should include equipment attack damage")
	check(dmg.position.y < enemy.position.y,
		"projectile damage number should spawn above Enemy world position")
	check(absf(dmg.position.x - enemy.position.x) <= DamageNumberScript.SPAWN_X_JITTER_MAX + 0.01,
		"projectile damage number horizontal offset should stay close to Enemy")
	check_eq(dmg.get_color(), DamageNumberScript.ENEMY_HIT_COLOR,
		"projectile Enemy hit should use enemy-hit color")


func test_boss_hit_spawns_damage_number_with_exact_value() -> void:
	await _start_main()
	check(main.boss != null and is_instance_valid(main.boss), "Boss should exist in Main run")
	if main.boss == null or not is_instance_valid(main.boss):
		return

	var boss_cell: Vector2i = main.boss.get_cell()
	var adj: Vector2i = _find_adjacent_walkable(boss_cell)
	check(adj != Vector2i(-1, -1), "should find an adjacent walkable cell next to Boss")
	if adj == Vector2i(-1, -1):
		return

	main.player.cell = adj
	main.player.position = main.dungeon_grid.cell_center(adj)
	main.player.set_facing_direction(boss_cell - adj)
	main.player.add_run_boon("attack_damage", 12)  # 10 + 12 = 22 damage

	var attack_res: Dictionary = main.player.try_attack(main.boss)
	check(attack_res.get("ok", false), "attack on Boss should succeed")

	var numbers: Array = main.get_active_damage_numbers()
	check_eq(numbers.size(), 1, "hitting Boss should spawn one damage number")
	if numbers.is_empty():
		return

	var dmg: DamageNumber = numbers[0] as DamageNumber
	check_eq(dmg.text, "-22", "Boss damage number should display exact 22 damage")
	check(dmg.position.y < main.boss.position.y,
		"Boss damage number should spawn above Boss world position")
	check(absf(dmg.position.x - main.boss.position.x) <= DamageNumberScript.SPAWN_X_JITTER_MAX + 0.01,
		"Boss damage number horizontal offset should stay close to Boss")
	check_eq(dmg.get_color(), DamageNumberScript.ENEMY_HIT_COLOR,
		"Boss hit should use enemy-hit color")


func test_player_damage_spawns_red_number_and_invulnerability_spawns_none() -> void:
	await _start_main()
	var dmg_res: Dictionary = main.player.take_damage(15)
	check(dmg_res.get("ok", false), "initial player damage should succeed")

	var numbers: Array = main.get_active_damage_numbers()
	check_eq(numbers.size(), 1, "damaging Player should spawn one damage number")
	if numbers.is_empty():
		return

	var dmg: DamageNumber = numbers[0] as DamageNumber
	check_eq(dmg.text, "-15", "Player damage number should display -15")
	check(dmg.position.y < main.player.position.y,
		"Player damage number should spawn above Player world position")
	check(absf(dmg.position.x - main.player.position.x) <= DamageNumberScript.SPAWN_X_JITTER_MAX + 0.01,
		"Player damage number horizontal offset should stay close to Player")
	check_eq(dmg.get_color(), DamageNumberScript.PLAYER_HIT_COLOR,
		"Player damage number should use distinct red player-hit color")
	check(DamageNumberScript.PLAYER_HIT_COLOR != DamageNumberScript.ENEMY_HIT_COLOR,
		"Player hit color must be distinct from Enemy hit color")

	var invuln_res: Dictionary = main.player.take_damage(15)
	check(not invuln_res.get("ok", false),
		"damage while Player is invulnerable should be rejected")
	var zero_res: Dictionary = main.player.take_damage(0)
	check(not zero_res.get("ok", false),
		"0 damage should be rejected")

	check_eq(main.get_active_damage_numbers().size(), 1,
		"rejected or 0 damage while invulnerable must not spawn extra damage numbers")


func test_damage_number_drifts_upward_fades_and_frees_after_lifetime() -> void:
	await _start_main()
	var target_cell: Vector2i = _find_adjacent_walkable(main.player.cell)
	check(target_cell != Vector2i(-1, -1), "should find adjacent walkable cell")
	if target_cell == Vector2i(-1, -1):
		return

	var spawn_res: Dictionary = main.spawn_enemy(target_cell, 30)
	var enemy: Enemy = spawn_res.get("enemy")
	if enemy == null:
		return
	enemy._move_cooldown = 5.0
	enemy._attack_cooldown = 5.0
	main.player._invulnerability_timer = 5.0

	main.player.set_facing_direction(target_cell - main.player.cell)
	main.player.try_attack(enemy)

	var numbers: Array = main.get_active_damage_numbers()
	check_eq(numbers.size(), 1, "one damage number should be active")
	if numbers.is_empty():
		return

	var dmg: DamageNumber = numbers[0] as DamageNumber
	var start_pos: Vector2 = dmg.position
	var start_alpha: float = dmg.modulate.a
	check_eq(start_alpha, 1.0, "damage number should start fully opaque")

	# Advance 60 Hz gameplay ticks first: purely visual DamageNumber must not move or age on fixed ticks.
	main.advance_fixed_ticks(6)
	check_eq(dmg.get_elapsed(), 0.0,
		"DamageNumber must not advance during 60 Hz fixed ticks")
	check_eq(dmg.position, start_pos,
		"DamageNumber position must remain unchanged by fixed gameplay ticks")

	# Advance visual time partway through lifetime.
	dmg._process(0.30)
	check(dmg.position.y < start_pos.y,
		"damage number should drift upward over time")
	check_eq(dmg.position.x, start_pos.x,
		"damage number should keep horizontal alignment while drifting upward")
	check(dmg.modulate.a < start_alpha and dmg.modulate.a > 0.0,
		"damage number should fade out smoothly during the second half of its lifetime")
	check(not dmg.is_queued_for_deletion(),
		"damage number should remain alive before lifetime expires")

	# Advance past DEFAULT_LIFETIME (0.55s).
	dmg._process(0.30)
	check(dmg.is_queued_for_deletion(),
		"damage number should call queue_free() once lifetime expires")
	check(main.get_active_damage_numbers().is_empty(),
		"expired damage number should no longer appear in get_active_damage_numbers()")

	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	check(not is_instance_valid(dmg),
		"expired damage number should be freed after frame processing")


func test_damage_numbers_cleared_when_restarting_run() -> void:
	await _start_main()
	main.player.take_damage(10)
	check_eq(main.get_active_damage_numbers().size(), 1,
		"one damage number should exist before run restart")

	main.run_manager.end_run(false, "restart_cleanup_test")
	var restart_res: Dictionary = main.start_run(43, TEST_CONFIG)
	check(restart_res.get("ok", false), "restart run should succeed")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	check(main.get_active_damage_numbers().is_empty(),
		"loading a new floor/run should clear lingering damage numbers")
