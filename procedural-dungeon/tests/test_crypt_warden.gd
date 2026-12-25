extends "res://tests/test_case.gd"
## Comprehensive tests for Floor 2 Boss — The Crypt Warden (Tasks 1-10).

const CryptWardenScript := preload("res://scenes/enemies/crypt_warden.gd")
const InfernalOverlordScript := preload("res://scenes/enemies/infernal_overlord.gd")
const CryptSpikesScript := preload("res://scenes/enemies/crypt_spikes.gd")
const CryptSpiritScript := preload("res://scenes/enemies/crypt_spirit.gd")
const CryptWardenSpritesScript := preload("res://scripts/visuals/crypt_warden_sprites.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const BroodMotherScript := preload("res://scenes/enemies/brood_mother.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const MainScene := preload("res://main.tscn")


class DummyPlayer extends Node2D:
	var cell: Vector2i = Vector2i.ZERO
	var hp: int = 200
	var max_hp: int = 200
	var damage_events: Array[int] = []

	func get_cell() -> Vector2i:
		return cell

	func is_alive() -> bool:
		return hp > 0

	func take_damage(amount: int, _source: Node = null) -> Dictionary:
		if amount <= 0 or hp <= 0:
			return {"ok": false, "damage": 0}
		hp = maxi(hp - amount, 0)
		damage_events.append(amount)
		return {"ok": true, "damage": amount, "hp": hp}


var _arena: Node2D = null
var _main: Main = null


func after_each() -> void:
	FloorRoster.floors = FloorRoster.FLOORS
	if is_instance_valid(_arena):
		_arena.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	_arena = null
	if is_instance_valid(_main):
		_main.get_tree().paused = false
		_main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	_main = null


func _make_open_grid(width: int = 15, height: int = 15) -> DungeonGrid:
	var tiles: Array = []
	for y in height:
		var row: Array = []
		for x in width:
			var is_border := x == 0 or y == 0 or x == width - 1 or y == height - 1
			row.append(DungeonGrid.WALL if is_border else DungeonGrid.FLOOR)
		tiles.append(row)
	return DungeonGrid.from_dungeon({
		"ok": true,
		"width": width,
		"height": height,
		"tiles": tiles,
		"start_cell": Vector2i(2, 2),
	})["grid"]


func _make_arena() -> Node2D:
	_arena = Node2D.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(_arena)
	return _arena


func test_floor_roster_and_spawn_identity() -> void:
	check_eq(FloorRoster.value(2, "boss"), CryptWardenScript, "Floor 2 boss is CryptWarden")
	check_eq(FloorRoster.boss_max_hp(2), 1250, "Floor 2 base boss HP is 1250 (1250 * 1.3 = 1625)")
	check_eq(FloorRoster.value(2, "boss_name"), "boss.crypt_warden", "Floor 2 boss name key")
	check_eq(FloorRoster.value(1, "boss"), BroodMotherScript, "Floor 1 boss is BroodMother")
	check_eq(FloorRoster.value(1, "boss_name"), "boss.brood_mother", "Floor 1 boss name key")
	check_eq(FloorRoster.value(3, "boss"), InfernalOverlordScript, "Floor 3 uses InfernalOverlord")
	var f2_enemies: Array = FloorRoster.value(2, "enemies")
	check_eq(f2_enemies.size(), 25, "Floor 2 uses the 25-slot 20/20/20/40 seeded crypt enemy roster")
	check_eq(f2_enemies.count(EnemyScript.Archetype.CRYPT_GUARD), 5, "Floor 2 has 20% Crypt Guard")
	check_eq(f2_enemies.count(EnemyScript.Archetype.BONE_ARCHER), 5, "Floor 2 has 20% Bone Archer")
	check_eq(f2_enemies.count(EnemyScript.Archetype.GRAVE_WITCH), 5, "Floor 2 has 20% Grave Witch")
	check_eq(FloorRoster.value(2, "minions"), FloorRoster.DEFAULT["minions"], "Floor 2 minions unchanged")

	var tr_check := Translations.validate_catalog()
	check(tr_check["ok"], "Translations catalog valid for vi and en")
	check_eq(Translations.CATALOG["vi"]["boss.crypt_warden"], "The Crypt Warden", "vi boss name")
	check_eq(Translations.CATALOG["en"]["boss.crypt_warden"], "The Crypt Warden", "en boss name")

	_main = MainScene.instantiate() as Main
	_main.records_dir = "user://test_crypt_warden/%d" % Time.get_ticks_usec()
	_main.auto_start_run = false
	(Engine.get_main_loop() as SceneTree).root.add_child(_main)
	_main.set_process(false)
	var config: Dictionary = Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)
	check(_main.start_run(42, config)["ok"], "run starts on floor 1")
	check(not (_main.boss is CryptWarden), "floor 1 is not CryptWarden")
	check(_main.run_manager.start_next_floor()["ok"], "advance to floor 2")
	check(_main.boss is CryptWarden, "floor 2 spawns CryptWarden")
	check_eq(_main.boss.get_max_hp(), 1625, "floor 2 effective HP is exact 1625")
	check_eq(_main.boss.get_hurtbox_cells().size(), 9, "3x3 hurtbox has 9 cells")
	check_eq(_main.boss.get_phase_label(), "Phase 1", "Phase 1 label")
	for anim in [&"p1_idle", &"p1_move", &"p1_slash", &"p1_slam", &"p2_idle", &"p2_move", &"p2_slash", &"p2_slam", &"transition"]:
		check(CryptWardenSpritesScript.has_animation(anim), "dedicated animation exists: %s" % String(anim))
	check(_main.boss._visual_sprite.texture != _main.boss._sprite_sheet, "CryptWarden does not use Floor 1 boss spritesheet")


func test_movement_spacing_and_zero_contact_damage() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(7, 2)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)
	warden.setup_ai(player, null)

	# Put attacks on cooldown to test pure movement and spacing.
	warden._slash_cooldown = 99.0
	warden._warden_slam_cooldown = 99.0

	for _i in 120:
		warden.step_ai(1.0 / 60.0)

	var dist := maxi(absi(warden.cell.x - player.cell.x), absi(warden.cell.y - player.cell.y))
	check_eq(dist, 2, "warden approaches and maintains preferred distance of 2 tiles")
	check(warden.cell != player.cell, "warden does not overlap player")
	check_eq(player.damage_events.size(), 0, "no body-contact damage during approach")

	# Place player directly adjacent (1 tile) and step repeatedly: still zero contact damage.
	player.cell = warden.cell + Vector2i.DOWN
	player.position = grid.cell_center(player.cell)
	for _i in 60:
		warden.step_ai(1.0 / 60.0)
	check_eq(player.damage_events.size(), 0, "body contact/adjacency causes zero damage")
	check(warden.covers_target_cell(player.cell), "adjacent player can hit 3x3 hurtbox")


func test_phase1_slash_geometry_and_timings() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	# Fan geometry checks (facing RIGHT): 180-deg arc, exact 3.5-tile radius
	var right := Vector2.RIGHT
	check_eq(CryptWardenScript.SLASH_FAN_ANGLE_DEG, 180.0, "Slash angle is 180 degrees")
	check_eq(CryptWardenScript.SLASH_RANGE_TILES, 3.5, "Slash range is exact 3.5 tiles")
	check(warden.is_cell_in_slash_fan(Vector2i(8, 7), right), "1 tile in front is in arc")
	check(warden.is_cell_in_slash_fan(Vector2i(10, 7), right), "3 tiles in front is inside 3.5-tile radius")
	check(warden.is_cell_in_slash_fan(Vector2i(7, 4), right), "90 deg side at 3 tiles is inside 180-deg arc")
	check(not warden.is_cell_in_slash_fan(Vector2i(11, 7), right), "4 tiles in front is outside 3.5-tile radius")
	check(not warden.is_cell_in_slash_fan(Vector2i(6, 7), right), "behind boss is outside 180-deg arc")

	var player := DummyPlayer.new()
	player.cell = Vector2i(10, 7)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)
	warden.setup_ai(player, null)

	var start_cell := warden.cell
	check(warden.start_slash(player.cell), "start_slash succeeds")
	check_eq(warden.get_active_animation_name(), &"p1_slash", "Phase 1 uses p1_slash animation")
	# Windup is 0.55s (33 ticks): telegraph active, frames 0..1, zero damage.
	for _i in 30:
		warden.step_ai(1.0 / 60.0)
	check_eq(player.damage_events.size(), 0, "no damage during slash windup/telegraph")
	check_eq(warden.cell, start_cell, "boss remains stationary during slash")
	check_eq(warden._get_current_animation_state()["frame"], 1, "windup progresses to coiled frame 1")

	# Enter Active window (0.15s = 9 ticks): frames 2..4 sweep, deals 12 damage once.
	for _i in 6:
		warden.step_ai(1.0 / 60.0)
	check(int(warden._get_current_animation_state()["frame"]) >= 2, "active sweep uses sweep frames 2..4")
	check_eq(player.damage_events.size(), 1, "slash hits player once during active window")
	check_eq(player.damage_events[0], 12, "Phase 1 slash deals 12 damage")

	# Advance into Recovery (0.40s): frame 5, hitbox off (0 additional damage), still stationary.
	for _i in 10:
		warden.step_ai(1.0 / 60.0)
	check_eq(warden._get_current_animation_state()["frame"], 5, "recovery uses follow-through frame 5")
	check_eq(warden.cell, start_cell, "boss remained stationary through slash windup, active and recovery")
	for _i in 18:
		warden.step_ai(1.0 / 60.0)
	check_eq(player.damage_events.size(), 1, "no damage after active window ends")


func test_phase1_slam_and_one_bounce_projectiles() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid(15, 15)
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(7, 5)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)
	warden.setup_ai(player, null)

	var spawned_projs: Array = []
	warden.slam_projectiles_spawned.connect(func(projs: Array) -> void:
		spawned_projs.append_array(projs)
	)

	check(warden.start_warden_slam(player.cell), "start_warden_slam succeeds")
	# Windup is 0.90s (54 ticks).
	for _i in 50:
		warden.step_ai(1.0 / 60.0)
	check_eq(spawned_projs.size(), 0, "no projectiles before slam impact")

	for _i in 10:
		warden.step_ai(1.0 / 60.0)
	check_eq(spawned_projs.size(), 8, "slam spawns exactly 8 radial projectiles")
	check_eq(player.damage_events.size(), 1, "direct slam impact hits player")
	check_eq(player.damage_events[0], 15, "Phase 1 slam direct impact deals 15 damage")

	# Verify projectile properties and 1-bounce + post-bounce range extension behavior.
	var p0: Projectile = spawned_projs[0]
	check_eq(p0.damage, 10, "Phase 1 slam projectile deals 10 damage")
	check_eq(p0.bounce_count, 1, "slam projectile starts with bounce_count = 1")
	check_eq(p0.max_range_cells, 8.0, "slam projectile base max range is 8 tiles")
	check_eq(p0.post_bounce_bonus_range_cells, 6.0, "slam projectile has 6-tile post-bounce bonus range")
	check(absf(p0.speed - 6.0 * float(DungeonGrid.CELL_SIZE)) < 0.01, "slam projectile speed is 6 tiles/s")

	# Test bounce on a narrow 5x5 corridor: bounces once, gets extended max_range_px, terminates on 2nd wall.
	var corridor := _make_open_grid(5, 5)
	var bounce_proj := Projectile.new()
	arena.add_child(bounce_proj)
	var bounce_state := {"bounces": 0}
	bounce_proj.bounced.connect(func(_c: Vector2i, _d: Vector2) -> void: bounce_state["bounces"] += 1)
	var dummy_owner := Node2D.new()
	dummy_owner.set_meta("cell", Vector2i(2, 2))
	check(bounce_proj.setup(null, Vector2.RIGHT, corridor, null, 12, 8.0, Callable(), Callable(), Callable(), 0, 1)["ok"], "bounce proj setup")
	bounce_proj.post_bounce_bonus_range_cells = 6.0
	var initial_max_px := bounce_proj.max_range_px
	bounce_proj.cell = Vector2i(2, 2)
	bounce_proj.position = corridor.cell_center(Vector2i(2, 2))
	bounce_proj.speed = 6.0 * float(DungeonGrid.CELL_SIZE)
	for _i in 120:
		if not bounce_proj.is_active():
			break
		bounce_proj.step_tick(1.0 / 60.0)
	check_eq(bounce_state["bounces"], 1, "projectile bounces off wall exactly once")
	check(bounce_proj.max_range_px > initial_max_px, "post-bounce max_range_px extended after first wall bounce")
	check(not bounce_proj.is_active(), "projectile terminates on second wall collision")
	dummy_owner.free()


func test_phase2_transition_invulnerability_and_modifiers() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	# Exactly 50% HP (750/1500) must NOT trigger Phase 2.
	check(warden.take_damage(750)["ok"], "take 750 dmg to reach 50%")
	check(not warden.is_phase_two(), "no transition at exactly 50% HP")
	check_eq(warden.get_phase_label(), "Phase 1", "still Phase 1 at 50% HP")

	# 1 more damage drops strictly below 50% -> triggers 1.5s invulnerable transition.
	var transition_state := {"count": 0}
	warden.phase_transition_started.connect(func(_d: float) -> void: transition_state["count"] += 1)
	check(warden.take_damage(1)["ok"], "take 1 dmg to go below 50%")
	check(warden.is_phase_two(), "Phase 2 triggered below 50% HP")
	check(warden.is_transitioning_phase(), "transition active")
	check(warden.is_invulnerable(), "invulnerable during transition")
	check(warden.is_armor_broken(), "armor broken in Phase 2")
	check_eq(warden.get_phase_label(), "Phase 2", "Phase 2 label")
	check_eq(transition_state["count"], 1, "transition triggered once")

	# Damage during transition is rejected.
	var hp_during := warden.get_current_hp()
	var blocked := warden.take_damage(100)
	check(not blocked["ok"], "damage rejected during transition")
	check_eq(warden.get_current_hp(), hp_during, "HP unchanged during transition")

	# Advance 1.5s (90 ticks) -> transition ends, damage intake restored.
	for _i in 95:
		warden.step_ai(1.0 / 60.0)
	check(not warden.is_transitioning_phase(), "transition finished after 1.5s")
	check(not warden.is_invulnerable(), "no longer invulnerable after transition")
	check(warden.take_damage(10)["ok"], "damage accepted after transition")
	check_eq(transition_state["count"], 1, "transition never re-triggers")

	# Verify Phase 2 multipliers (x1.25 damage, x0.75 cooldown) applied once.
	check_eq(warden.get_slash_damage(), int(round(12.0 * 1.25)), "Phase 2 slash damage x1.25")
	check_eq(warden.get_slam_impact_damage(), int(round(15.0 * 1.25)), "Phase 2 slam impact x1.25")
	check_eq(warden.get_slam_projectile_damage(), int(round(10.0 * 1.25)), "Phase 2 slam proj x1.25")
	check(absf(warden.get_slash_cooldown() - 1.8 * 0.75) < 0.001, "Phase 2 slash cooldown x0.75")
	check(absf(warden.get_effective_slam_cooldown() - 4.0 * 0.75) < 0.001, "Phase 2 slam cooldown x0.75")


func test_phase2_spikes_fixed_snapshot_and_timings() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(4, 4)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)

	# Phase 1 cannot cast Spikes.
	check(not warden.start_spikes(player, player.cell), "Phase 1 never uses Spikes")

	# Enter Phase 2 and finish transition.
	warden.take_damage(800)
	for _i in 95:
		warden.step_ai(1.0 / 60.0)

	var spike_holder := {"node": null, "wave": [], "cells": []}
	warden.spikes_cast.connect(func(sn: Node, _c: Vector2i) -> void: spike_holder["node"] = sn)
	warden.spikes_wave_cast.connect(func(sp_arr: Array, c_arr: Array[Vector2i]) -> void:
		spike_holder["wave"].append_array(sp_arr)
		spike_holder["cells"].append_array(c_arr)
	)
	warden.set_encounter_seed(777)
	check(warden.start_spikes(player, player.cell), "Phase 2 casts Spikes")
	var spike_node: Node = spike_holder["node"]
	check(spike_node != null, "primary spike node created")
	check_eq(spike_holder["wave"].size(), 4, "each Spikes cast spawns exact 4 spikes (1 primary + 3 secondary)")
	check_eq(spike_node.get_target_cell(), Vector2i(4, 4), "primary target tile snapshotted")

	# Verify determinism and new spacing (>= 3 Chebyshev, radius <= 5) of 4-spike selection.
	var det_a := warden.select_spike_cells(Vector2i(7, 7), 0)
	var det_b := warden.select_spike_cells(Vector2i(7, 7), 0)
	check_eq(det_a.size(), 4, "select_spike_cells returns 4 cells")
	check_eq(det_a, det_b, "4-spike positions are deterministic for same seed and cast index")
	for i in range(1, det_a.size()):
		var dist_from_primary := maxi(absi(det_a[i].x - det_a[0].x), absi(det_a[i].y - det_a[0].y))
		check(dist_from_primary >= 3 and dist_from_primary <= 5, "secondary spike %d in 3..5 tile ring" % i)
		for j in range(i):
			var sp_dist := maxi(absi(det_a[i].x - det_a[j].x), absi(det_a[i].y - det_a[j].y))
			check(sp_dist >= 3, "spikes respect minimum spacing >= 3")

	# Move player away during telegraph -> spike stays at (4, 4) and deals 0 damage.
	player.cell = Vector2i(13, 13)
	player.position = grid.cell_center(player.cell)
	# Total lifecycle: 1.2s telegraph + 1.5s active + 0.35s dissolve = 3.05s (183 ticks).
	for _i in 190:
		for sp in spike_holder["wave"]:
			if is_instance_valid(sp):
				sp.step_tick(1.0 / 60.0)
	check_eq(player.damage_events.size(), 0, "moving off snapshotted tiles avoids spike damage")
	check(spike_node.is_finished(), "spike expires after 1.2s telegraph + 1.5s active + 0.35s dissolve")

	# Test BOTH primary and every secondary spike deal 15 damage via real CombatManager when boss is far away!
	check_eq(CryptSpikesScript.ACTIVE_DURATION, 1.5, "spike active duration constant is 1.5s")
	var combat_mgr := CombatManager.new()
	arena.add_child(combat_mgr)
	var far_cells: Array[Vector2i] = warden.select_spike_cells(Vector2i(7, 7), 1)
	for idx in far_cells.size():
		var test_player := DummyPlayer.new()
		test_player.cell = far_cells[idx]
		test_player.position = grid.cell_center(test_player.cell)
		arena.add_child(test_player)
		var sp := CryptSpikesScript.new()
		arena.add_child(sp)
		check(sp.setup(grid, far_cells[idx], warden, test_player, combat_mgr, 15, idx == 0)["ok"], "spike %d setup" % idx)
		sp.set_fixed_tick_managed(true)
		for _i in 65:
			sp.step_tick(1.0 / 60.0)
		check_eq(test_player.damage_events.size(), 0, "spike %d deals 0 damage during 1.2s telegraph" % idx)
		for _i in 100:
			sp.step_tick(1.0 / 60.0)
		check_eq(test_player.damage_events.size(), 1, "spike %d hits player once via CombatManager" % idx)
		check_eq(test_player.damage_events[0], 15, "spike %d deals exact 15 damage" % idx)
		check(sp.is_dissolving() or sp.is_finished(), "spike %d transitions to dissolve after 1.5s active" % idx)


func test_phase2_spirit_summon_lifecycle_and_gate() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 1500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(2, 2)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)

	# Enter Phase 2 and finish transition.
	warden.take_damage(800)
	for _i in 95:
		warden.step_ai(1.0 / 60.0)

	var summoned: Array = []
	warden.spirits_summoned.connect(func(sp: Array) -> void: summoned.append_array(sp))
	check(warden.start_spirit_summon(player), "spirit summon succeeds in Phase 2")
	check_eq(summoned.size(), 4, "spawns exactly 4 Spirits")
	check(not (summoned[0] is Enemy), "Spirit is not an Enemy")
	check(not summoned[0].has_method("take_damage"), "Spirit has no HP / killable interface")

	# Wave gate: cannot summon another wave while any Spirit remains active.
	warden._spirit_cooldown = 0.0
	check(not warden.start_spirit_summon(player), "cannot summon new wave while previous Spirits active")

	# Contact test via real CombatManager with boss far away: must deal exact 12 damage and despawn.
	var combat_mgr := CombatManager.new()
	arena.add_child(combat_mgr)
	var s_cm := CryptSpiritScript.new()
	arena.add_child(s_cm)
	check(s_cm.setup(grid, Vector2i(2, 2), warden, player, combat_mgr, 12)["ok"], "spirit with CombatManager setup")
	s_cm.set_fixed_tick_managed(true)
	player.position = s_cm.position
	player.cell = s_cm.get_cell()
	s_cm.step_tick(1.0 / 60.0)
	check_eq(player.damage_events.size(), 1, "spirit contact via CombatManager deals damage once")
	check_eq(player.damage_events[0], 12, "spirit deals exact 12 damage")
	check(not s_cm.is_active(), "contacting spirit despawns immediately after damage")
	# Second tick on despawned spirit must not deal damage again.
	s_cm.step_tick(1.0 / 60.0)
	check_eq(player.damage_events.size(), 1, "despawned spirit never deals damage again")

	# Uncontacted spirits expire at 5.0s.
	var s1: Node = summoned[1]
	player.position = Vector2(9999, 9999)
	for _i in 305:
		if not s1.is_active():
			break
		s1.step_tick(1.0 / 60.0)
	check(not s1.is_active(), "uncontacted spirit expires at 5 seconds")

	# Cleanup on boss death.
	warden.cleanup_hazards()
	check(not warden.has_active_spirits(), "cleanup_hazards removes remaining spirits")


func test_rewards_determinism_and_dedicated_sfx() -> void:
	var r1 := CryptWardenScript.roll_boss_rewards(12345)
	var r2 := CryptWardenScript.roll_boss_rewards(12345)
	check_eq(r1["potions"], r2["potions"], "same seed produces identical potion rolls")
	check_eq(r1["potions"].size(), 2, "exactly 2 potions rolled")
	check_eq(r1["coins"], 10, "exactly 10 coins granted")

	var valid_pool := CryptWardenScript.get_valid_potion_ids()
	var saw_duplicate := false
	for s in 100:
		var r := CryptWardenScript.roll_boss_rewards(s)
		check_eq(r["potions"].size(), 2, "always 2 potions")
		for p in r["potions"]:
			check(valid_pool.has(p), "rolled potion is valid")
		if r["potions"][0] == r["potions"][1]:
			saw_duplicate = true
	check(saw_duplicate, "independent rolls allow duplicate potions")

	# Verify all 12 dedicated Crypt Warden SFX synthesize cleanly.
	var required_sfx := [
		"warden_spawn",
		"warden_step",
		"warden_slash",
		"warden_slam",
		"warden_projectile",
		"warden_projectile_bounce",
		"warden_spikes",
		"warden_spirit_summon",
		"warden_spirit_chase",
		"warden_phase2",
		"warden_death",
		"warden_ambience",
	]
	for sfx_name in required_sfx:
		check(SfxLibrary.NAMES.has(sfx_name), "SfxLibrary has %s" % sfx_name)
		check(SfxLibrary.synthesize(sfx_name) != null, "SfxLibrary synthesizes %s" % sfx_name)


func test_intro_lock_and_phase2_8dir_movement() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 2500)["ok"], "warden setup")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(3, 3)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)
	warden.setup_ai(player, null)

	# Task 3: Boss must stand completely still and not attack during camera reveal intro.
	warden.set_intro_locked(true)
	check(warden.is_intro_locked(), "intro lock active")
	for _i in 60:
		warden.step_ai(1.0 / 60.0)
	check_eq(warden.cell, Vector2i(7, 7), "boss does not move during camera reveal")
	check_eq(warden.get_current_attack(), CryptWardenScript.AttackKind.NONE, "boss does not attack during camera reveal")

	# Unlock after reveal -> boss resumes normal behavior.
	warden.set_intro_locked(false)
	check(not warden.is_intro_locked(), "intro lock released")

	# Task 5: Phase 1 speed unchanged (0.30s/tile), Phase 2 is +20% (0.25s/tile) with normalized 8-dir diagonal.
	check(absf(warden.get_effective_move_interval() - 0.30) < 0.0001, "Phase 1 move interval is 0.30s")
	warden.take_damage(1300)
	for _i in 95:
		warden.step_ai(1.0 / 60.0)
	check(warden.is_phase_two(), "entered Phase 2")
	check(absf(warden.get_effective_move_interval() - 0.25) < 0.0001, "Phase 2 cardinal move interval is 0.25s (+20% speed)")
	check(absf(warden.get_phase2_diagonal_move_interval() - 0.25 * sqrt(2.0)) < 0.0001, "Phase 2 diagonal interval normalized by sqrt(2)")

	# Put attacks on cooldown before finishing transition so we test pure Phase 2 8-dir movement.
	warden._slash_cooldown = 99.0
	warden._warden_slam_cooldown = 99.0
	warden._spikes_cooldown = 99.0
	warden._spirit_cooldown = 99.0
	warden._current_attack = CryptWardenScript.AttackKind.NONE
	warden._attack_stage = CryptWardenScript.AttackStage.IDLE
	warden._move_cooldown = 0.0
	var before_cell := warden.cell
	warden.step_ai(1.0 / 60.0)
	var delta_step := warden.cell - before_cell
	check_eq(delta_step, Vector2i(-1, -1), "Phase 2 takes diagonal NW step toward player")
	check(absf(warden.get_move_cooldown() - 0.25 * sqrt(2.0)) < 0.001, "diagonal step sets normalized cooldown")


func test_phase2_pathfinding_around_pillars() -> void:
	# Case 1: dx == 0 (vertical alignment with a solid pillar directly between boss and player).
	var arena := _make_arena()
	var grid := _make_open_grid(15, 15)
	var pillar_v := Vector2i(7, 6)
	grid.set_cell_solid(pillar_v, true)

	var warden := CryptWardenScript.new()
	arena.add_child(warden)
	check(warden.setup(grid, Vector2i(7, 7), 2500)["ok"], "warden setup vertical pillar")
	warden.set_fixed_tick_managed(true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(7, 2)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)
	warden.setup_ai(player, null)

	# Enter Phase 2 and finish transition, keeping attacks on cooldown to test pure pathfinding.
	warden.take_damage(1300)
	for _i in 95:
		warden.step_ai(1.0 / 60.0)
	warden._slash_cooldown = 99.0
	warden._warden_slam_cooldown = 99.0
	warden._spikes_cooldown = 99.0
	warden._spirit_cooldown = 99.0
	warden._current_attack = CryptWardenScript.AttackKind.NONE
	warden._attack_stage = CryptWardenScript.AttackStage.IDLE

	var entered_pillar := false
	for _i in 180:
		warden.step_ai(1.0 / 60.0)
		if warden.cell == pillar_v:
			entered_pillar = true
	check(not entered_pillar, "Phase 2 boss never moves through vertical pillar")
	var dist_v := maxi(absi(warden.cell.x - player.cell.x), absi(warden.cell.y - player.cell.y))
	check_eq(dist_v, 2, "Phase 2 boss routes around vertical pillar (dx==0) and reaches player")

	# Case 2: dy == 0 (horizontal alignment with a solid pillar directly between boss and player).
	var grid_h := _make_open_grid(15, 15)
	var pillar_h := Vector2i(8, 7)
	grid_h.set_cell_solid(pillar_h, true)
	var warden_h := CryptWardenScript.new()
	arena.add_child(warden_h)
	check(warden_h.setup(grid_h, Vector2i(7, 7), 2500)["ok"], "warden setup horizontal pillar")
	warden_h.set_fixed_tick_managed(true)
	var player_h := DummyPlayer.new()
	player_h.cell = Vector2i(12, 7)
	player_h.position = grid_h.cell_center(player_h.cell)
	arena.add_child(player_h)
	warden_h.setup_ai(player_h, null)
	warden_h.take_damage(1300)
	for _i in 95:
		warden_h.step_ai(1.0 / 60.0)
	warden_h._slash_cooldown = 99.0
	warden_h._warden_slam_cooldown = 99.0
	warden_h._spikes_cooldown = 99.0
	warden_h._spirit_cooldown = 99.0
	warden_h._current_attack = CryptWardenScript.AttackKind.NONE
	warden_h._attack_stage = CryptWardenScript.AttackStage.IDLE

	var entered_pillar_h := false
	for _i in 180:
		warden_h.step_ai(1.0 / 60.0)
		if warden_h.cell == pillar_h:
			entered_pillar_h = true
	check(not entered_pillar_h, "Phase 2 boss never moves through horizontal pillar")
	var dist_h := maxi(absi(warden_h.cell.x - player_h.cell.x), absi(warden_h.cell.y - player_h.cell.y))
	check_eq(dist_h, 2, "Phase 2 boss routes around horizontal pillar (dy==0) and reaches player")


func test_spirit_corner_collision_does_not_clip_through_walls() -> void:
	var arena := _make_arena()
	var grid := _make_open_grid(11, 11)
	# Box in cell (3, 3) on the SE corner: (4, 3), (3, 4), and (4, 4) are all solid pillars.
	grid.set_cell_solid(Vector2i(4, 3), true)
	grid.set_cell_solid(Vector2i(3, 4), true)
	grid.set_cell_solid(Vector2i(4, 4), true)

	var player := DummyPlayer.new()
	player.cell = Vector2i(6, 6)
	player.position = grid.cell_center(player.cell)
	arena.add_child(player)

	var spirit := CryptSpiritScript.new()
	arena.add_child(spirit)
	check(spirit.setup(grid, Vector2i(3, 3), null, player, null, 12)["ok"], "spirit setup")
	spirit.set_fixed_tick_managed(true)

	# Step repeatedly toward (6, 6): all 3 candidates (SE, E, S) hit solid pillars.
	for _i in 20:
		spirit.step_tick(1.0 / 60.0)
		check(grid.is_walkable(spirit.get_cell()), "trapped spirit stays on walkable cell")
	check_eq(spirit.get_cell(), Vector2i(3, 3), "spirit stays safely in (3, 3) instead of clipping through corner")

	# Move player to open direction (1, 3): spirit resumes pursuit cleanly.
	player.cell = Vector2i(1, 3)
	player.position = grid.cell_center(player.cell)
	for _i in 15:
		spirit.step_tick(1.0 / 60.0)
	check(spirit.position.x < grid.cell_center(Vector2i(3, 3)).x, "spirit resumes movement when valid direction opens")
