extends "res://tests/test_case.gd"
## Automated tests for Floor 3 Boss: Infernal Overlord.

const MainScene := preload("res://main.tscn")
const InfernalOverlordScript := preload("res://scenes/enemies/infernal_overlord.gd")
const InfernalSprites := preload("res://scripts/visuals/infernal_overlord_sprites.gd")
const LavaZoneScript := preload("res://scenes/enemies/lava_zone.gd")
const MoltenOrbScript := preload("res://scenes/enemies/molten_pursuit_orb.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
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
	var summons := [0]
	boss.phase_transition_started.connect(func(_d: float): transitions[0] += 1)
	boss.summon_minions_requested.connect(func(_cells: Array[Vector2i], _s: int): summons[0] += 1)
	boss.take_damage(1)
	check_eq(boss.get_current_hp(), 1750, "HP preserved at 1750 without restore")
	check(boss.is_transitioning_phase(), "enters transition at 1750 HP")
	check(boss.is_invulnerable(), "invulnerable during transition")
	check_eq(transitions[0], 1, "transition started once")
	check_eq(summons[0], 0, "InfernalOverlord never summons Floor 1 minions on transition")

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

	# Test Burn does not stack and resets timer (2 damage every 0.25s for 3.0s)
	boss.set_intro_locked(true)
	player.clear_burn()
	var hp_before := player.get_current_hp()
	player.apply_burn(3.0, 2, 0.25, boss)
	check(player.is_burning(), "player is burning")
	_step_arena(arena, 0.5)
	var hp_after_half := player.get_current_hp()
	check_eq(hp_before - hp_after_half, 4, "Burn deals 2 damage every 0.25s (4 in 0.5s)")
	# Re-apply Burn resets timer to 3.0s without stacking
	player.apply_burn(3.0, 2, 0.25, boss)
	check(player.get_burn_remaining() > 2.9, "Burn timer reset to 3.0s")
	_step_arena(arena, 0.25)
	check_eq(hp_after_half - player.get_current_hp(), 2, "Burn damage does not stack")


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


func test_no_old_boss_sprite_rendered_and_phase_textures_distinct() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var sprite: Sprite2D = boss.get_visual_sprite()
	check(sprite != null, "InfernalOverlord has _visual_sprite")
	check(sprite.texture != null, "Phase 1 sprite texture assigned")
	check(sprite.texture != Atlas.get_texture(), "Does NOT render Floor 1 Boss atlas texture")
	check(not sprite.region_enabled, "Uses dedicated sprite frame, not atlas region")
	var p1_tex := sprite.texture

	# Transition to Phase 2
	boss.take_damage(1750)
	_step_arena(arena, 1.6)
	var p2_tex := sprite.texture
	check(p2_tex != null, "Phase 2 sprite texture assigned")
	check(p2_tex != Atlas.get_texture(), "Phase 2 does NOT render Floor 1 Boss atlas texture")
	check(p2_tex != p1_tex, "Phase 2 fortress sprite is distinct from Phase 1 demon sprite")


func test_dash_speeds_3x3_wall_collision_180_arc_and_moved_signal() -> void:
	check(is_equal_approx(InfernalOverlordScript.TRAIL_DASH_SPEED_TILES, 11.0), "Trail Dash speed is 11 tiles/s")
	check(is_equal_approx(InfernalOverlordScript.WALLBREAKER_SPEED_TILES, 13.0), "Wallbreaker speed is 13 tiles/s")

	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var grid: DungeonGrid = arena["grid"]
	var moves: Array = []
	boss.moved.connect(func(old_c: Vector2i, new_c: Vector2i): moves.append([old_c, new_c]))

	var wall_impact_dirs: Array = []
	boss.wallbreaker_impacted.connect(func(impact_cell: Vector2i, projs: Array):
		# Verify full 3x3 footprint is walkable at wall impact (no wall clipping)
		for dy in range(-1, 2):
			for dx in range(-1, 2):
				check(grid.is_walkable(impact_cell + Vector2i(dx, dy)), "3x3 footprint walkable at wall impact")
		var dirs: Array[Vector2] = []
		for p in projs:
			dirs.append((p as Projectile).velocity_dir)
		wall_impact_dirs.append({"dash_dir": boss._dash_dir, "dirs": dirs})
	)

	# Step through Trail Dash + Wallbreaker
	_step_arena(arena, 9.0)
	check(moves.size() > 0, "InfernalOverlord emits moved signal on cell transitions")
	check(wall_impact_dirs.size() >= 3, "Wallbreaker completed 3 wall impacts")
	for entry in wall_impact_dirs:
		var opposite: Vector2 = -(entry["dash_dir"] as Vector2).normalized()
		for d in entry["dirs"]:
			check(opposite.dot((d as Vector2).normalized()) >= -0.01, "Wallbreaker projectile within 180-deg opposite arc")


func test_lava_damage_2_independent_timers_no_overlap_stack_and_no_iframes() -> void:
	var arena := _make_open_arena()
	var grid: DungeonGrid = arena["grid"]
	var player: Player = arena["player"]
	var boss: InfernalOverlord = arena["boss"]
	boss.set_intro_locked(true)
	var root: Node = arena["root"]
	var cell := Vector2i(5, 5)
	player.cell = cell
	player.position = grid.cell_center(cell)

	# Spawn two overlapping LavaZones on the same cell at different times
	var z1: LavaZone = LavaZoneScript.new()
	check(z1.setup(grid, cell, player, boss)["ok"], "z1 setup")
	z1.set_fixed_tick_managed(true)
	root.add_child(z1)

	_step_arena(arena, 1.0)
	var z2: LavaZone = LavaZoneScript.new()
	check(z2.setup(grid, cell, player, boss)["ok"], "z2 setup")
	z2.set_fixed_tick_managed(true)
	root.add_child(z2)

	# Verify overlapping zones do NOT multiply damage (max 2 dmg per 0.5s) and do NOT grant combat i-frames
	var hp_before := player.get_current_hp()
	_step_arena(arena, 0.50)
	check_eq(hp_before - player.get_current_hp(), 2, "Overlapping LavaZones deal 2 dmg per 0.5s (no stacking)")
	check(not player.is_invulnerable(), "Lava damage does NOT grant combat i-frames")

	# Verify independent lifetimes: after 1.6s more (total 3.15s for z1, 2.15s for z2), z1 expired but z2 still active
	_step_arena(arena, 1.6)
	check(not is_instance_valid(z1) or not z1.is_active(), "z1 expired after 3.0s")
	check(is_instance_valid(z2) and z2.is_active(), "z2 still active with independent timer")


func test_phase2_teleport_to_boss_room_center_and_instant_visual_snap() -> void:
	var arena := _make_open_arena(19, 15)
	var boss: InfernalOverlord = arena["boss"]
	var player: Player = arena["player"]
	var grid: DungeonGrid = arena["grid"]
	var room_rect := Rect2i(1, 1, 17, 13)
	boss.set_room_bounds(room_rect)
	var expected_center := room_rect.position + room_rect.size / 2

	# Move boss away from center before triggering Phase 2
	boss.cell = Vector2i(4, 4)
	boss.position = grid.cell_center(boss.cell)
	var hp_before := player.get_current_hp()
	var teleports: Array = []
	boss.teleported_to_center.connect(func(from_c: Vector2i, to_c: Vector2i): teleports.append([from_c, to_c]))

	boss.take_damage(1750)
	_step_arena(arena, 1.6)

	check_eq(teleports.size(), 1, "teleported_to_center emitted once")
	check_eq(boss.cell, expected_center, "Phase 2 boss teleported to actual Boss Room center")
	check(boss._visual_world_position.is_equal_approx(boss.position), "Teleport snaps visual position instantaneously")
	check_eq(player.get_current_hp(), hp_before, "Teleport deals zero damage to player")

	# Verify Phase 2 stays stationary and never enters Phase 1 attacks
	var p2_pos := boss.position
	_step_arena(arena, 4.0)
	check_eq(boss.position, p2_pos, "Phase 2 boss remains stationary at center")
	check(boss.get_current_attack() != InfernalOverlordScript.AttackKind.TRAIL_DASH, "No Trail Dash in Phase 2")
	check(boss.get_current_attack() != InfernalOverlordScript.AttackKind.WALLBREAKER, "No Wallbreaker in Phase 2")


func test_lava_entry_leave_reenter_and_walking_across_tiles() -> void:
	var arena := _make_open_arena()
	var grid: DungeonGrid = arena["grid"]
	var player: Player = arena["player"]
	var boss: InfernalOverlord = arena["boss"]
	boss.set_intro_locked(true)
	var root: Node = arena["root"]

	var lava_cell := Vector2i(6, 6)
	var safe_cell := Vector2i(3, 3)
	player.cell = safe_cell
	player.position = grid.cell_center(safe_cell)

	var z: LavaZone = LavaZoneScript.new()
	check(z.setup(grid, lava_cell, player, boss)["ok"], "lava setup")
	z.set_fixed_tick_managed(true)
	root.add_child(z)

	# Step onto lava -> immediate 2 damage on entry
	var hp0 := player.get_current_hp()
	player.cell = lava_cell
	player.position = grid.cell_center(lava_cell)
	_step_arena(arena, 0.05)
	check_eq(hp0 - player.get_current_hp(), 2, "Stepping onto LavaZone deals 2 damage immediately")
	check(not player.is_invulnerable(), "Lava does not grant combat i-frames")

	# Stand continuously for 0.55s -> second tick (+2, total 4)
	_step_arena(arena, 0.55)
	check_eq(hp0 - player.get_current_hp(), 4, "Standing on LavaZone deals second tick after 0.5s")

	# Leave lava -> no further damage
	var hp_on_leave := player.get_current_hp()
	player.cell = safe_cell
	player.position = grid.cell_center(safe_cell)
	_step_arena(arena, 0.7)
	check_eq(player.get_current_hp(), hp_on_leave, "Leaving LavaZone stops damage")

	# Re-enter lava -> damage resumes
	player.cell = lava_cell
	player.position = grid.cell_center(lava_cell)
	_step_arena(arena, 0.05)
	check_eq(hp_on_leave - player.get_current_hp(), 2, "Re-entering LavaZone resumes damage")


func test_dash_telegraph_trajectory_and_vfx_bursts_zero_damage() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	var grid: DungeonGrid = arena["grid"]

	var dash_vfx := [0]
	var wall_vfx := [0]
	boss.dash_vfx_triggered.connect(func(_p: Vector2, _d: Vector2): dash_vfx[0] += 1)
	boss.wall_impact_vfx_triggered.connect(func(_p: Vector2): wall_vfx[0] += 1)

	# Verify trajectory calculation stops at valid 3x3 wall boundary
	var end_pos := boss.compute_dash_trajectory(boss.position, Vector2.RIGHT)
	var end_cell := Vector2i(int(floor(end_pos.x / float(DungeonGrid.CELL_SIZE))), int(floor(end_pos.y / float(DungeonGrid.CELL_SIZE))))
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			check(grid.is_walkable(end_cell + Vector2i(dx, dy)), "Telegraph trajectory endpoint respects 3x3 wall boundary")

	# Step through Trail Dash + 3-dash Wallbreaker
	_step_arena(arena, 8.5)
	check(dash_vfx[0] >= 4, "Dash VFX triggered for Trail Dash + 3 Wallbreaker dashes (got %d)" % dash_vfx[0])
	check(wall_vfx[0] >= 3, "Wall impact explosion/shockwave VFX triggered for all 3 Wallbreaker impacts (got %d)" % wall_vfx[0])


func test_phase2_blazing_palette_red_orange_pale_yellow() -> void:
	var p2_tex := InfernalSprites.get_phase2_frame(&"idle", 0)
	check(p2_tex != null, "Phase 2 idle texture exists")
	var img := p2_tex.get_image()
	var has_bright_red := false
	var has_bright_orange := false
	var has_pale_yellow := false
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a < 0.5:
				continue
			if c.is_equal_approx(InfernalSprites.P2_RED_BRIGHT):
				has_bright_red = true
			elif c.is_equal_approx(InfernalSprites.P2_ORANGE_BRIGHT):
				has_bright_orange = true
			elif c.is_equal_approx(InfernalSprites.P2_YELLOW_PALE):
				has_pale_yellow = true
	check(has_bright_red, "Phase 2 sprite uses bright red")
	check(has_bright_orange, "Phase 2 sprite uses bright orange")
	check(has_pale_yellow, "Phase 2 sprite uses pale yellow highlights")


func test_ranged_damage_beyond_detection_range_aggros_once_and_reacts() -> void:
	var arena := _make_open_arena(26, 15)
	var grid: DungeonGrid = arena["grid"]
	var player: Player = arena["player"]
	var boss: InfernalOverlord = arena["boss"]

	# Place player 19 tiles away (> BOSS_DETECTION_RANGE = 16)
	player.cell = Vector2i(2, 7)
	player.position = grid.cell_center(player.cell)
	boss.cell = Vector2i(21, 7)
	boss.position = grid.cell_center(boss.cell)
	boss._visual_world_position = boss.position

	var aggro_events: Array = []
	boss.aggro_entered.connect(func(e: Node) -> void: aggro_events.append(e))

	_step_arena(arena, 0.5)
	check(aggro_events.is_empty(), "Boss beyond detection range does not emit aggro_entered before hit")
	check_eq(boss.cell, Vector2i(21, 7), "Boss stays idle before hit")

	var dmg_res := boss.take_damage(10, player)
	check(bool(dmg_res.get("ok", false)), "Ranged hit succeeds")
	check(boss.is_aggro(), "Boss enters State.AGGRO on ranged hit")
	check(aggro_events == [boss], "aggro_entered emitted once on ranged hit")

	# Boss reacts immediately in step_tick without waiting for player to enter 16 tiles
	_step_arena(arena, 1.5)
	check(boss.cell.x < 21, "Aggroed boss immediately pursues/acts toward player")
	check_eq(aggro_events.size(), 1, "aggro_entered not re-emitted during pursuit")

	# Player steps within 16 tiles -> aggro_entered must still only have been emitted once
	player.cell = boss.cell - Vector2i(6, 0)
	player.position = grid.cell_center(player.cell)
	_step_arena(arena, 0.5)
	check_eq(aggro_events.size(), 1, "aggro_entered remains strictly 1 after player enters detection range")

	# Death visual region must match frame size (not 0x0)
	var dv := boss.get_death_visual()
	check(not dv.is_empty(), "Death visual is non-empty")
	check_eq((dv["region"] as Rect2).size, Vector2(InfernalSprites.FRAME_SIZE, InfernalSprites.FRAME_SIZE),
		"Death visual region has full 48x48 frame size")


func test_burn_and_lava_do_not_shake_but_blows_and_a_burning_death_do() -> void:
	var main := MainScene.instantiate() as Main
	main.records_dir = "user://test_infernal_shake/%d" % Time.get_ticks_usec()
	main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	_nodes_to_free.append(main)
	main.set_process(false)
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "run starts")
	var hp := main.player.get_current_hp()
	main.player._apply_burn_tick_damage(2, null)
	check(main.player.apply_lava_damage(2, 0.5, null), "lava burns")
	check_eq(main.player.get_current_hp(), hp - 4, "both still hurt")
	check(not main.screen_shake.is_active(), "a steady drain keeps the picture still")
	main.player.take_damage(2, null)
	check(main.screen_shake.is_active(), "a real blow still shakes")
	main.screen_shake.reset()
	main.player._apply_burn_tick_damage(9999, null)
	check(not main.player.is_alive() and main.screen_shake.is_active(), "burning to death still shakes")


func test_fortress_stays_clear_of_the_health_bar() -> void:
	var director := CameraDirector.new(Camera2D.new(), Engine.get_main_loop().root)
	_nodes_to_free.append(director.camera)
	director.frame_shaped_rooms = true
	director.boss_view = true
	director.room_size = Vector2i(17, 13)
	for viewport in [Vector2(1280, 720), Vector2(960, 540)]:
		var zoom := director.follow_zoom(viewport)
		var middle: float = (viewport.y - CameraDirector.HOTBAR_RESERVED_HEIGHT) * 0.5
		for tiles in range(-5, 7):
			var player := Vector2(0.0, tiles * 32.0)
			var bias := director.clear_boss_banner(Vector2.ZERO, player, -48.0, zoom, viewport)
			var top: float = middle + (-48.0 - player.y - bias.y) * zoom
			var player_y: float = middle - bias.y * zoom
			check(player_y <= middle * 1.6 + 0.01, "player stays in the picture at %d" % tiles)
			if tiles >= 0 and tiles <= 4:
				check(top >= CameraDirector.BOSS_BANNER_HEIGHT - 0.01 or is_equal_approx(player_y, middle * 1.6),
					"boss clears the bar at %d tiles: %.0f" % [tiles, top])
			if tiles < 0:
				check_eq(bias, Vector2.ZERO, "no push when the boss is below")


## Counts how often the boss draws its impact sparks.
class SparkCountingOverlord extends InfernalOverlordScript:
	var spark_draws: int = 0

	func _draw_boss_hit_sparks() -> void:
		spark_draws += 1
		super._draw_boss_hit_sparks()


func test_hit_flash_and_shake_show_on_the_sprite_then_end() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	boss.set_process(false)
	boss._process(DT)
	var sprite := boss.get_visual_sprite()
	var rest := sprite.position
	var world := boss.position

	check(boss.take_damage(20, arena["player"])["ok"], "the hit lands")
	check(sprite.material != null, "a hit flashes the sprite white")
	check(sprite.position != rest, "a hit shakes the sprite")
	check_eq(boss.position, world, "the shake never moves the boss itself")

	for _i in 30:
		boss._process(DT)
	check(sprite.material == null, "the flash ends")
	check_eq(sprite.position, rest, "the sprite comes back to rest")
	check_eq(boss.get_boss_hit_shake_timer(), 0.0, "the shake ends")
	check_eq(boss.get_boss_hit_spark_count(), 0, "the sparks burn out")


func test_hit_sparks_are_drawn() -> void:
	var arena := _make_open_arena()
	var boss := SparkCountingOverlord.new()
	boss.setup(arena["grid"], Vector2i(9, 4), InfernalOverlordScript.OVERLORD_MAX_HP)
	boss.set_fixed_tick_managed(true)
	(arena["root"] as Node).add_child(boss)
	boss.take_damage(20, arena["player"])
	check(boss.get_boss_hit_spark_count() > 0, "a hit throws sparks")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame
	await tree.process_frame
	check(boss.spark_draws > 0, "the sparks reach the screen")


func test_phase_transition_clears_the_hit_shake_and_sparks() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	boss.set_process(false)
	boss.take_damage(InfernalOverlordScript.OVERLORD_MAX_HP / 2, arena["player"])
	check(boss.is_invulnerable(), "half health starts the transition")
	check_eq(boss.get_boss_hit_shake_offset(), Vector2.ZERO, "no shake carries into the transition")
	check_eq(boss.get_boss_hit_spark_count(), 0, "no sparks carry into the transition")


func test_hit_sparks_start_at_the_body_edge() -> void:
	var arena := _make_open_arena()
	var boss: InfernalOverlord = arena["boss"]
	boss.set_process(false)
	boss._process(DT)
	# The player stands straight to the left, so the sparks leave on that side.
	boss.take_damage(20, arena["player"])
	# The frame has a transparent margin: measure the painted body, not the texture.
	var sprite := boss.get_visual_sprite()
	var body := sprite.texture.get_image().get_used_rect()
	var edge: float = (body.position.x - sprite.texture.get_width() * 0.5) * sprite.scale.x
	check(boss.get_boss_hit_spark_count() > 0, "a hit throws sparks")
	for spark in boss.get_boss_hit_sparks():
		var x: float = (spark["pos"] as Vector2).x
		# Sparks are drawn under the sprite and scatter up to 4 px at birth.
		check(absf(x - edge) <= 6.0, "spark starts at x=%.1f, body edge is at %.1f" % [x, edge])
