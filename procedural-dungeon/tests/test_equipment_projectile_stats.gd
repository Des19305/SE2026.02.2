extends "res://tests/test_case.gd"

const PlayerScript := preload("res://scenes/player/player.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")


func _open_grid(w: int = 14, h: int = 9, walls: Array = []) -> DungeonGrid:
	var tiles: Array = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				row.append(0)
			else:
				row.append(1)
		tiles.append(row)
	for wcell in walls:
		tiles[wcell.y][wcell.x] = 0
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": w,
		"height": h,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(w - 2, h - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _make_equipment(
	item_id: String,
	allowed_slots: Array[String],
	slots_required: int = 1,
	stats: Dictionary = {},
	effects: Array = []
) -> ItemData:
	var item := ItemDataScript.new()
	item.id = item_id
	item.name = item_id
	item.description = "Test item"
	item.category = "Equipment"
	item.item_type = "equipment"
	item.allowed_slot_types = allowed_slots
	item.slots_required = slots_required
	item.stats = stats
	item.effects = effects
	item.stackable = false
	item.max_stack = 1
	return item


func _step_projectile_ticks(projectiles: Array, ticks: int, delta: float = 1.0 / 60.0) -> void:
	for _t in range(ticks):
		var any_active := false
		for proj in projectiles:
			if is_instance_valid(proj) and proj.is_active():
				any_active = true
				proj.step_tick(delta)
		if not any_active:
			break


func test_default_player_combat_and_projectile_stats() -> void:
	var player: Player = PlayerScript.new()
	check_eq(player.get_attack_damage(), Player.BASE_ATTACK_DAMAGE, "default attack damage")
	check(is_equal_approx(player.get_attack_interval(), Player.ATTACK_INTERVAL), "default attack interval")
	check_eq(player.get_projectile_count(), 1, "default projectile count")
	check_eq(player.get_projectile_pierce_count(), 0, "default pierce count")
	check_eq(player.get_projectile_bounce_count(), 0, "default bounce count")
	player.free()


func test_equipment_and_boons_update_all_five_stats_and_reset() -> void:
	var grid := _open_grid()
	var item_db := ItemDatabaseScript.new()
	var run_manager := RunManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var inventory := InventoryManagerScript.new(item_db, run_manager)
	var equipment := EquipmentManagerScript.new(item_db, inventory, run_manager, player)

	# 2-slot bow via ItemData.stats (must be counted once despite occupying 2 slots)
	var multi_bow := _make_equipment(
		"bow",
		["weapon"],
		2,
		{
			"damage": 6,
			"attack_speed": 0.25,
			"extra_projectiles": 2,
		}
	)
	# Accessory via ItemData.effects stat entries + max_hp compatibility
	var ricochet_ring := _make_equipment(
		"ricochet_ring",
		["accessory"],
		1,
		{},
		[
			{"type": "stat", "stat": "max_hp", "operation": "add", "value": 15, "hp_behavior": "increase_max_and_current"},
			{"type": "stat", "stat": "pierce_count", "operation": "add", "value": 1},
			{"type": "stat", "stat": "bounces", "operation": "add", "value": 2},
			{"type": "stat", "stat": "cooldown_reduction", "operation": "add", "value": 0.2},
		]
	)
	# Helmet via flat stat dictionary in effects
	var swift_helm := _make_equipment(
		"swift_helm",
		["helmet"],
		1,
		{},
		[{"attack_damage": 4, "fire_rate_multiplier": 1.2}]
	)
	check(item_db.register_definition(multi_bow)["ok"], "register bow")
	check(item_db.register_definition(ricochet_ring)["ok"], "register ring")
	check(item_db.register_definition(swift_helm)["ok"], "register helm")

	check(inventory.add_item("bow"), "add bow")
	check(inventory.add_item("ricochet_ring"), "add ring")
	check(inventory.add_item("swift_helm"), "add helm")

	check(equipment.equip_item("bow", "weapon_1")["ok"], "equip 2-slot bow")
	check(equipment.equip_item("ricochet_ring", "accessory_1")["ok"], "equip ring")
	check(equipment.equip_item("swift_helm", "helmet")["ok"], "equip helm")

	# Check EquipmentManager totals and Player getters
	var totals: Dictionary = equipment.get_combat_stat_totals()
	check_eq(totals["attack_damage"], 10, "bow(+6) + helm(+4) counted once")
	check_eq(totals["projectile_count"], 2, "bow(+2) extra projectiles")
	check_eq(totals["pierce_count"], 1, "ring(+1) pierce")
	check_eq(totals["bounce_count"], 2, "ring(+2) bounces")

	check_eq(player.get_max_hp(), 115, "max_hp effect still works alongside combat stats")
	check_eq(player.get_attack_damage(), 20, "base(10) + bow(6) + helm(4)")
	var expected_equip_interval: float = (Player.ATTACK_INTERVAL * (1.0 - 0.2)) / ((1.0 + 0.25) * 1.2)
	check(is_equal_approx(player.get_attack_interval(), expected_equip_interval), "equipment attack interval scaling")
	check_eq(player.get_projectile_count(), 3, "1 + 2 extra projectiles = 3")
	check_eq(player.get_projectile_pierce_count(), 1, "pierce count = 1")
	check_eq(player.get_projectile_bounce_count(), 2, "bounce count = 2")

	# Add boons for all 5 stats using flexible keys
	check(player.add_run_boon("damage", 5)["ok"], "damage boon")
	check(player.add_run_boon("fire_rate_multiplier", 1.25)["ok"], "fire_rate_multiplier boon")
	check(player.add_run_boon("projectile_count", 1)["ok"], "projectile_count boon")
	check(player.add_run_boon("pierce", 2)["ok"], "pierce boon")
	check(player.add_run_boon("bounce_count", 1)["ok"], "bounce_count boon")

	check_eq(player.get_attack_damage(), 25, "equipment + boon damage")
	check(player.get_attack_interval() < expected_equip_interval, "boon reduces attack interval further")
	check_eq(player.get_projectile_count(), 4, "equipment + boon projectile count")
	check_eq(player.get_projectile_pierce_count(), 3, "equipment + boon pierce count")
	check_eq(player.get_projectile_bounce_count(), 3, "equipment + boon bounce count")

	# Extreme fire rate must safely clamp >= 1 fixed tick (1.0 / 60.0)
	check(player.add_run_boon("fire_rate_multiplier", 1000.0)["ok"], "extreme fire rate boon")
	check(is_equal_approx(player.get_attack_interval(), 1.0 / 60.0), "attack interval clamped to 1/60s")

	# Unequipping removes equipment bonuses while preserving boons
	check(equipment.unequip_item("weapon_1")["ok"], "unequip bow")
	check_eq(player.get_attack_damage(), 19, "damage after unequipping bow")
	check_eq(player.get_projectile_count(), 2, "projectile count after unequipping bow")

	# Resetting run clears boons and equipment stats back to baseline
	player.reset_hp()
	check_eq(player.get_attack_damage(), Player.BASE_ATTACK_DAMAGE, "reset restores base damage")
	check(is_equal_approx(player.get_attack_interval(), Player.ATTACK_INTERVAL), "reset restores base interval")
	check_eq(player.get_projectile_count(), 1, "reset restores projectile count 1")
	check_eq(player.get_projectile_pierce_count(), 0, "reset restores pierce count 0")
	check_eq(player.get_projectile_bounce_count(), 0, "reset restores bounce count 0")

	run_manager.free()
	player.free()


func test_multishot_spreads_around_off_axis_lock_on_with_stats() -> void:
	var grid := _open_grid(14, 9)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_auto_target_enabled(true)
	player.cell = Vector2i(3, 4)
	player.position = grid.cell_center(player.cell)
	player.set_facing_direction(Vector2i.RIGHT)
	var target := CombatDummyScript.new()
	target.setup(Vector2i(8, 5), grid, 30)
	player.set_target_provider(func() -> Array: return [target])

	player.set_equipment_combat_stats({
		"damage": 7,
		"extra_projectiles": 2,
		"pierce": 2,
		"bounces": 3,
	})

	var res: Dictionary = player.fire_projectile()
	check(res.get("ok", false), "multi-shot fire should succeed")
	var projectiles: Array = res.get("projectiles", [])
	check_eq(projectiles.size(), 3, "should spawn 3 projectiles")

	if projectiles.size() == 3:
		var p_top: Projectile = projectiles[0]
		var p_mid: Projectile = projectiles[1]
		var p_bot: Projectile = projectiles[2]
		check_eq(res.get("projectile"), p_mid, "primary projectile should be center shot")

		var base_dir := Vector2(target.cell - player.cell).normalized()
		var expected_top := base_dir.rotated(-Player.MULTISHOT_SPREAD_STEP_RAD)
		var expected_bot := base_dir.rotated(Player.MULTISHOT_SPREAD_STEP_RAD)
		check(p_top.velocity_dir.is_equal_approx(expected_top), "top shot rotated -15 deg")
		check(p_mid.velocity_dir.is_equal_approx(base_dir), "center shot aligned on aim vector")
		check(p_bot.velocity_dir.is_equal_approx(expected_bot), "bottom shot rotated +15 deg")

		for p in projectiles:
			check_eq(p.damage, 17, "damage passed to projectile")
			check_eq(p.pierce_count, 2, "pierce_count passed to projectile")
			check_eq(p.bounce_count, 3, "bounce_count passed to projectile")

		# Compare offsets perpendicular to the center shot after fixed ticks.
		_step_projectile_ticks(projectiles, 10)
		var spread_axis := base_dir.orthogonal()
		var top_offset := (p_top.position - p_mid.position).dot(spread_axis)
		var bottom_offset := (p_bot.position - p_mid.position).dot(spread_axis)
		check(top_offset * bottom_offset < 0.0, "side shots travel on opposite sides of the center")
		check(is_equal_approx(top_offset, -bottom_offset), "spread offsets are symmetric")

	for p in projectiles:
		if is_instance_valid(p):
			p.free()
	target.free()
	player.free()


func test_piercing_projectile_hits_two_enemies_without_double_hit_then_despawns() -> void:
	var grid := _open_grid(14, 7)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(1, 3)
	player.position = grid.cell_center(player.cell)
	player.auto_target_enabled = false
	player.set_facing_direction(Vector2i.RIGHT)

	# Both enemies survive a 10-damage shot (30 HP each), so enemy 1 stays alive in-cell
	# while the projectile passes through all substeps of cell (3, 3).
	var enemy_1 := CombatDummyScript.new()
	enemy_1.setup(Vector2i(3, 3), grid, 30)
	var enemy_2 := CombatDummyScript.new()
	enemy_2.setup(Vector2i(5, 3), grid, 30)
	var enemy_3 := CombatDummyScript.new()
	enemy_3.setup(Vector2i(7, 3), grid, 30)

	var targets_by_cell := {
		Vector2i(3, 3): enemy_1,
		Vector2i(5, 3): enemy_2,
		Vector2i(7, 3): enemy_3,
	}
	# Simulate Main's occupancy blocker on enemy cells to confirm piercing is not blocked by living targets.
	player.set_cell_blocked_checker(func(c: Vector2i) -> bool: return targets_by_cell.has(c))
	player.setup_combat(combat, func(c: Vector2i) -> Node: return targets_by_cell.get(c, null))
	player.add_run_boon("pierce_count", 1)

	var hit_log: Array = []
	combat.attack_resolved.connect(func(_a: Node, target: Node, dmg: int) -> void:
		hit_log.append([target, dmg])
	)

	var res: Dictionary = player.fire_projectile()
	var proj: Projectile = res["projectile"]
	check(res.get("ok", false) and proj != null, "piercing shot fired")
	check_eq(proj.pierce_count, 1, "projectile starts with pierce_count = 1")

	_step_projectile_ticks([proj], 30)

	check(not proj.is_active(), "projectile despawns after hitting 2nd enemy with 1 pierce")
	check_eq(proj.pierce_count, 0, "pierce_count exhausted to 0")
	check_eq(enemy_1.get_current_hp(), 20, "enemy 1 takes 10 damage once (no double hit)")
	check_eq(enemy_2.get_current_hp(), 20, "enemy 2 takes 10 damage once")
	check_eq(enemy_3.get_current_hp(), 30, "enemy 3 untouched after pierces exhausted")
	check_eq(hit_log.size(), 2, "exactly 2 hits resolved")

	# Also verify piercing works against a Boss + second enemy
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(3, 3), 100)
	var boss_targets := {
		Vector2i(3, 3): boss,
		Vector2i(5, 3): enemy_2,
	}
	player._attack_cooldown = 0.0
	player.setup_combat(combat, func(c: Vector2i) -> Node: return boss_targets.get(c, null))
	var proj_boss: Projectile = player.fire_projectile()["projectile"]
	_step_projectile_ticks([proj_boss], 30)
	check(not proj_boss.is_active(), "piercing shot despawns after boss + enemy_2")
	check_eq(boss.get_current_hp(), 90, "boss hit once for 10 damage")
	check_eq(enemy_2.get_current_hp(), 10, "enemy 2 hit after piercing boss")

	if is_instance_valid(proj):
		proj.free()
	if is_instance_valid(proj_boss):
		proj_boss.free()
	boss.free()
	enemy_1.free()
	enemy_2.free()
	enemy_3.free()
	player.free()
	combat.free()


func test_bouncing_projectile_reflects_off_wall_and_hits_enemy_around_corner() -> void:
	# Layout (10x7):
	# Player at (2, 3), enemy at (7, 3).
	# Interior wall at (4, 3) and (5, 3) blocks any direct horizontal shot to (7, 3).
	# Diagonal shot UP-RIGHT (1, -1) travels (2,3)->(3,2)->(4,1), bounces off top wall (y=0),
	# reflects Y to down-right, and flies (5,1)->(6,2)->(7,3) to hit the enemy behind cover.
	var walls: Array = [Vector2i(4, 3), Vector2i(5, 3)]
	var grid := _open_grid(10, 7, walls)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(2, 3)
	player.position = grid.cell_center(player.cell)
	player.auto_target_enabled = false
	player.set_facing_direction(Vector2i(1, -1))

	var corner_enemy := CombatDummyScript.new()
	corner_enemy.setup(Vector2i(7, 3), grid, 25)
	player.setup_combat(combat, func(c: Vector2i) -> Node:
		return corner_enemy if c == corner_enemy.cell else null
	)
	player.add_run_boon("bounces", 1)

	var bounces: Array = []
	var res: Dictionary = player.fire_projectile()
	var proj: Projectile = res["projectile"]
	check(res.get("ok", false) and proj != null, "bouncing shot fired")
	check_eq(proj.bounce_count, 1, "projectile starts with bounce_count = 1")
	proj.bounced.connect(func(wall_cell: Vector2i, new_dir: Vector2) -> void:
		bounces.append([wall_cell, new_dir])
	)

	_step_projectile_ticks([proj], 50)

	check_eq(bounces.size(), 1, "projectile should bounce once off top wall")
	if bounces.size() == 1:
		check(bounces[0][1].x > 0.0 and bounces[0][1].y > 0.0, "reflected velocity goes down-right")
	check_eq(proj.bounce_count, 0, "bounce_count decremented to 0")
	check(not proj.is_active(), "projectile despawns on hitting corner enemy")
	check_eq(corner_enemy.get_current_hp(), 15, "enemy around corner takes 10 damage")

	# Verify locked doors do NOT allow bouncing
	var door_grid := _open_grid(9, 7)
	door_grid.set_cell_locked(Vector2i(4, 1), true)
	player.setup(door_grid)
	player.cell = Vector2i(2, 1)
	player.position = door_grid.cell_center(player.cell)
	player.set_facing_direction(Vector2i.RIGHT)
	player._attack_cooldown = 0.0
	var door_proj: Projectile = player.fire_projectile()["projectile"]
	var door_bounces: Array = []
	var door_obstacles: Array = []
	door_proj.bounced.connect(func(wc: Vector2i, _nd: Vector2) -> void: door_bounces.append(wc))
	door_proj.hit_obstacle.connect(func(oc: Vector2i) -> void: door_obstacles.append(oc))
	_step_projectile_ticks([door_proj], 20)
	check(not door_proj.is_active(), "projectile despawns on locked door")
	check_eq(door_bounces.size(), 0, "locked door must not bounce")
	check_eq(door_obstacles, [Vector2i(4, 1)], "locked door emits hit_obstacle")

	# Verify out-of-bounds void does NOT allow bouncing
	var tiny_grid := _open_grid(5, 5)
	# Carve open border at (4, 2) to expose out-of-bounds void at (5, 2)
	tiny_grid._cells[2 * tiny_grid.width + 4] = GridScript.FLOOR
	var void_proj := ProjectileScript.new()
	void_proj.setup(player, Vector2i.RIGHT, tiny_grid, combat, 10, 8.0, Callable(), Callable(), Callable(), 0, 2)
	void_proj.cell = Vector2i(3, 2)
	void_proj.position = tiny_grid.cell_center(Vector2i(3, 2))
	var void_bounces: Array = []
	void_proj.bounced.connect(func(wc: Vector2i, _nd: Vector2) -> void: void_bounces.append(wc))
	_step_projectile_ticks([void_proj], 20)
	check(not void_proj.is_active(), "projectile despawns on out-of-bounds void")
	check_eq(void_bounces.size(), 0, "out-of-bounds void must not bounce")

	# Verify corner bounce reflects both X and Y axes
	var corner_grid := _open_grid(7, 7, [Vector2i(4, 2), Vector2i(3, 1)])
	var corner_proj := ProjectileScript.new()
	corner_proj.setup(player, Vector2i(1, -1), corner_grid, combat, 10, 8.0, Callable(), Callable(), Callable(), 0, 1)
	corner_proj.cell = Vector2i(2, 3)
	corner_proj.position = corner_grid.cell_center(Vector2i(2, 3))
	var corner_bounces: Array = []
	corner_proj.bounced.connect(func(wc: Vector2i, nd: Vector2) -> void: corner_bounces.append([wc, nd]))
	_step_projectile_ticks([corner_proj], 20)
	check_eq(corner_bounces.size(), 1, "corner should produce 1 bounce")
	if corner_bounces.size() == 1:
		check(corner_bounces[0][1].x < 0.0 and corner_bounces[0][1].y > 0.0, "corner bounce reflects both X and Y back down-left")

	if is_instance_valid(corner_proj):
		corner_proj.free()
	if is_instance_valid(proj):
		proj.free()
	if is_instance_valid(door_proj):
		door_proj.free()
	if is_instance_valid(void_proj):
		void_proj.free()
	corner_enemy.free()
	player.free()
	combat.free()
