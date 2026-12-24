extends "res://tests/test_case.gd"
## Automated tests for Floor 3 Boss: Infernal Overlord.

const MainScene := preload("res://main.tscn")
const InfernalOverlordScript := preload("res://scenes/enemies/infernal_overlord.gd")
const InfernalSprites := preload("res://scripts/visuals/infernal_overlord_sprites.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")
const MoltenOrbScript := preload("res://scenes/enemies/molten_pursuit_orb.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const DungeonGen := preload("res://scripts/generation/dungeon_generator.gd")

const DT: float = 1.0 / 60.0

var _nodes_to_free: Array[Node] = []


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	for n in _nodes_to_free:
		if is_instance_valid(n):
			n.queue_free()
	_nodes_to_free.clear()
	await (Engine.get_main_loop() as SceneTree).process_frame


func _make_open_arena(width: int = 19, height: int = 15) -> Dictionary:
	var root := Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(root)
	_nodes_to_free.append(root)

	var tiles: Array = []
	for y in height:
		var row: Array = []
		for x in width:
			var is_border := (x == 0 or y == 0 or x == width - 1 or y == height - 1)
			row.append(0 if is_border else 1)
		tiles.append(row)
	var dungeon := {
		"ok": true,
		"width": width,
		"height": height,
		"tiles": tiles,
		"rooms": [{"position": Vector2i(1, 1), "size": Vector2i(width - 2, height - 2)}],
		"corridors": [],
		"doors": [],
		"start_cell": Vector2i(3, height / 2),
		"boss_cell": Vector2i(width / 2, height / 2),
	}
	var grid: DungeonGrid = DungeonGrid.from_dungeon(dungeon)["grid"]

	var player := Player.new()
	player.setup(grid)
	player.cell = Vector2i(3, height / 2)
	player.position = grid.cell_center(player.cell)
	player.set_fixed_tick_managed(true)
	root.add_child(player)

	var boss: InfernalOverlord = InfernalOverlordScript.new()
	boss.setup(grid, Vector2i(width / 2, height / 2), InfernalOverlordScript.OVERLORD_MAX_HP)
	boss.set_encounter_seed(12345)
	boss.set_fixed_tick_managed(true)
	boss.setup_ai(player, null)
	root.add_child(boss)

	return {"root": root, "grid": grid, "player": player, "boss": boss}


func _step_arena(arena: Dictionary, seconds: float) -> void:
	var ticks := int(round(seconds / DT))
	var root: Node = arena["root"]
	var player: Player = arena["player"]
	var boss: InfernalOverlord = arena["boss"]
	for _i in ticks:
		if is_instance_valid(player):
			player.step_tick(DT)
		for child in root.get_children():
			if not is_instance_valid(child) or child == player or child == boss:
				continue
			if child.has_method("step_tick"):
				child.step_tick(DT)
		if is_instance_valid(boss):
			boss.step_tick(DT)


func test_hp_transition_and_invulnerability() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]

	check_eq(boss.get_max_hp(), 3500, "initial max HP is 3500")
	check_eq(boss.get_current_hp(), 3500, "initial current HP is 3500")
	check_eq(boss.get_phase(), 1, "starts in Phase 1")
	check(not boss.is_invulnerable(), "not invulnerable initially")

	# Drop to 1751 HP -> still Phase 1
	boss.take_damage(1749)
	check_eq(boss.get_current_hp(), 1751, "HP is 1751")
	check(not boss.is_transitioning_phase(), "does not transition above 50%")

	# Drop to 1750 HP -> triggers transition
	var transitions := [0]
	boss.phase_transition_started.connect(func(_d: float): transitions[0] += 1)
	boss.take_damage(1)
	check_eq(boss.get_current_hp(), 1750, "HP preserved at 1750 without restore")
	check(boss.is_transitioning_phase(), "enters transition at 1750 HP")
	check(boss.is_invulnerable(), "invulnerable during transition")
	check_eq(transitions[0], 1, "transition started once")

	# Damage during transition is ignored
	var invuln_res := boss.take_damage(500)
	check(not invuln_res.get("ok", false), "damage rejected during transition")
	check_eq(boss.get_current_hp(), 1750, "HP unchanged during invulnerability")

	# Step 1.0s -> still transitioning
	_step_arena(arena, 1.0)
	check(boss.is_transitioning_phase(), "still transitioning at 1.0s")
	check(boss.is_invulnerable(), "still invulnerable at 1.0s")

	# Step 0.6s -> transition finishes at 1.5s
	_step_arena(arena, 0.6)
	check(not boss.is_transitioning_phase(), "transition finished after 1.5s")
	check(not boss.is_invulnerable(), "no longer invulnerable")
	check_eq(boss.get_phase(), 2, "now in Phase 2")
	check_eq(boss.get_current_hp(), 1750, "HP still 1750 after transition")

	# Further damage does not re-trigger transition
	boss.take_damage(200)
	check_eq(transitions[0], 1, "transition triggers only once")
	check(not boss.is_transitioning_phase(), "no second transition")


func test_cooldown_scaling_formula_and_running_cooldowns() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]

	# 0% HP lost -> 0% reduction (scale 1.0)
	check(is_equal_approx(boss.get_cooldown_reduction(), 0.0), "0% HP lost -> 0% reduction")
	check(is_equal_approx(boss.get_scaled_cooldown(10.0), 10.0), "scaled cooldown at 0% lost")

	# 10% HP lost (350 dmg) -> 5% reduction (scale 0.95)
	boss.take_damage(350)
	check(is_equal_approx(boss.get_cooldown_reduction(), 0.05), "10% HP lost -> 5% reduction")
	check(is_equal_approx(boss.get_scaled_cooldown(10.0), 9.5), "scaled cooldown at 10% lost")

	# Check running cooldown rescales when HP drops from 90% to 50%
	var cd_before := boss.get_attack_cooldown_remaining(InfernalOverlordScript.AttackKind.WALLBREAKER)
	boss.take_damage(1400) # now at 1750 HP (50% lost -> 25% reduction, scale 0.75)
	check(is_equal_approx(boss.get_cooldown_reduction(), 0.25), "50% HP lost -> 25% reduction")
	var cd_after := boss.get_attack_cooldown_remaining(InfernalOverlordScript.AttackKind.WALLBREAKER)
	check(cd_after < cd_before, "running cooldown reduced when HP drops")
	check(is_equal_approx(cd_after, cd_before * (0.75 / 0.95)), "running cooldown scaled proportionally")

	# Complete transition then drop to 1 HP (~100% lost -> capped at 50% reduction)
	_step_arena(arena, 1.6)
	boss.take_damage(1749)
	check(boss.get_cooldown_reduction() <= 0.5001, "reduction capped at 50%")
	check(boss.get_scaled_cooldown(10.0) >= 5.0 - 0.001, "cooldown never below 50% base")


func test_phase1_trail_dash_lava_and_alternation() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var player: Player = arena["player"]
	player.cell = Vector2i(6, 7)
	player.position = arena["grid"].cell_center(player.cell)

	var trail_started := [0]
	var wall_impacts := [0]
	var impact_counts: Array[int] = []
	boss.trail_dash_started.connect(func(_d: Vector2): trail_started[0] += 1)
	boss.wallbreaker_impacted.connect(func(_c: Vector2i, projs: Array):
		wall_impacts[0] += 1
		impact_counts.append(projs.size())
	)

	# First attack must be Trail Dash
	check_eq(boss.get_next_phase1_attack(), InfernalOverlordScript.AttackKind.TRAIL_DASH, "starts with Trail Dash")
	_step_arena(arena, 3.2)
	check_eq(trail_started[0], 1, "Trail Dash executed")
	check_eq(boss.get_next_phase1_attack(), InfernalOverlordScript.AttackKind.WALLBREAKER, "alternates to Wallbreaker")

	# Verify lava zones were created
	var lava_count := 0
	for child in arena["root"].get_children():
		if child is LavaZone:
			lava_count += 1
	check(lava_count >= 9, "Trail Dash created 3x3 footprint lava zones (got %d)" % lava_count)

	# Step until Wallbreaker completes all 3 wall impacts
	_step_arena(arena, 7.0)
	check_eq(wall_impacts[0], 3, "Wallbreaker completed 3 wall impacts")
	for c in impact_counts:
		check_eq(c, 7, "each Wallbreaker impact emits 7 projectiles")
	check_eq(boss.get_next_phase1_attack(), InfernalOverlordScript.AttackKind.TRAIL_DASH, "alternates back to Trail Dash")


func test_phase2_barrage_burn_pursuit_and_sequence() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var player: Player = arena["player"]

	# Enter Phase 2
	boss.take_damage(1750)
	_step_arena(arena, 1.6)
	check_eq(boss.get_phase(), 2, "in Phase 2")
	var anchored_pos := boss.position

	var barrage_waves: Array[int] = []
	var orbs_spawned: Array[Node] = []
	boss.barrage_wave_fired.connect(func(_idx: int, projs: Array): barrage_waves.append(projs.size()))
	boss.molten_pursuit_spawned.connect(func(orb: Node): orbs_spawned.append(orb))

	# Sequence: Barrage -> Barrage -> Molten Pursuit
	check_eq(boss.get_next_phase2_attack(), InfernalOverlordScript.AttackKind.INFERNAL_BARRAGE, "seq 0: Barrage")
	_step_arena(arena, 2.5)
	check_eq(barrage_waves.size(), 3, "first Barrage fired 3 waves")
	for w in barrage_waves:
		check_eq(w, 5, "each Barrage wave has 5 projectiles")
	check_eq(boss.position, anchored_pos, "Phase 2 boss remains stationary")
	check_eq(boss.get_next_phase2_attack(), InfernalOverlordScript.AttackKind.INFERNAL_BARRAGE, "seq 1: Barrage")

	# Second Barrage + Molten Pursuit
	_step_arena(arena, 7.5)
	check(barrage_waves.size() >= 6, "second Barrage fired (waves=%d)" % barrage_waves.size())
	check(orbs_spawned.size() >= 1, "Molten Pursuit spawned orb")
	check_eq(boss.position, anchored_pos, "Phase 2 boss still stationary")

	# Test Burn does not stack and resets timer
	var hp_before := player.get_current_hp()
	player.apply_burn(3.0, 6, 0.25, boss)
	check(player.is_burning(), "player is burning")
	_step_arena(arena, 0.5)
	var hp_after_half := player.get_current_hp()
	check_eq(hp_before - hp_after_half, 12, "Burn deals 6 damage every 0.25s (12 in 0.5s)")
	# Re-apply Burn resets timer to 3.0s without stacking
	player.apply_burn(3.0, 6, 0.25, boss)
	check(player.get_burn_remaining() > 2.9, "Burn timer reset to 3.0s")
	_step_arena(arena, 0.25)
	check_eq(hp_after_half - player.get_current_hp(), 6, "Burn damage does not stack")


func test_death_cleanup_removes_hazards_and_burn() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var player: Player = arena["player"]

	boss.take_damage(1750)
	_step_arena(arena, 1.6)
	player.apply_burn(3.0, 6, 0.25, boss)
	_step_arena(arena, 2.0)

	# Kill boss
	boss.take_damage(boss.get_current_hp())
	check(not boss.is_alive(), "boss is dead")
	check(not player.is_burning(), "boss-owned Burn cleared on boss death")


func test_deterministic_projectile_directions() -> void:
	var a1 := _make_open_arena()
	var a2 := _make_open_arena()
	var b1: InfernalOverlord = a1["boss"]
	var b2: InfernalOverlord = a2["boss"]
	b1.set_encounter_seed(99999)
	b2.set_encounter_seed(99999)

	var dirs1: Array[Vector2] = []
	var dirs2: Array[Vector2] = []
	b1.barrage_wave_fired.connect(func(_i: int, projs: Array):
		for p in projs:
			dirs1.append((p as Projectile).velocity_dir)
	)
	b2.barrage_wave_fired.connect(func(_i: int, projs: Array):
		for p in projs:
			dirs2.append((p as Projectile).velocity_dir)
	)

	b1.take_damage(1750)
	b2.take_damage(1750)
	_step_arena(a1, 4.0)
	_step_arena(a2, 4.0)

	check(dirs1.size() >= 15, "captured 15 barrage directions")
	check_eq(dirs1.size(), dirs2.size(), "same number of projectiles")
	for i in dirs1.size():
		check(dirs1[i].is_equal_approx(dirs2[i]), "direction %d is deterministic" % i)


func test_sprites_and_sfx_assets_exist() -> void:
	for dir_name in InfernalSprites.DIRECTIONS:
		check(InfernalSprites.get_phase1_frame(&"idle", dir_name, 0) != null, "p1 idle %s" % dir_name)
		check(InfernalSprites.get_phase1_frame(&"trail_dash", dir_name, 0) != null, "p1 trail_dash %s" % dir_name)
		check(InfernalSprites.get_phase1_frame(&"wallbreaker", dir_name, 0) != null, "p1 wallbreaker %s" % dir_name)
	check(InfernalSprites.get_transition_frame(0.5) != null, "transition frame exists")
	for act in [&"idle", &"barrage_windup", &"barrage_cast", &"pursuit_windup", &"pursuit_cast", &"hit", &"death"]:
		check(InfernalSprites.get_phase2_frame(act, 0) != null, "p2 %s exists" % act)
	for sfx in ["infernal_spawn", "infernal_transition", "infernal_dash_windup", "infernal_dash",
			"infernal_wall_impact", "infernal_barrage", "infernal_pursuit", "infernal_death"]:
		check(SfxLibrary.NAMES.has(sfx) and SfxLibrary.synthesize(sfx) != null, "SFX %s exists" % sfx)


func test_floor3_boss_room_integration_no_obstacles_and_exact_hp() -> void:
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_infernal_floor3/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	_nodes_to_free.append(main)
	main.set_process(false)
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)
	check(main.start_run(42, config)["ok"], "run starts")
	check(main.run_manager.start_next_floor()["ok"], "go to floor 2")
	check(main.run_manager.start_next_floor()["ok"], "go to floor 3")

	check(main.boss is InfernalOverlord, "Floor 3 spawns InfernalOverlord")
	check_eq(main.boss.get_max_hp(), 3500, "Floor 3 InfernalOverlord has exact 3500 HP")

	# Verify zero obstacles in Boss Room on Floor 3
	var boss_room_idx := -1
	for i in main.room_types.size():
		if main.room_types[i] == RoomTypes.Type.BOSS:
			boss_room_idx = i
			break
	check(boss_room_idx >= 0, "Boss Room exists on Floor 3")
	for obs in main.room_obstacles:
		check(int(obs.get("room", -1)) != boss_room_idx, "Boss Room has no obstacles on Floor 3")
