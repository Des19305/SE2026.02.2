extends "res://tests/test_case.gd"

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const DamageNumberScript := preload("res://scenes/ui/damage_number.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const CryptWardenScript := preload("res://scenes/enemies/crypt_warden.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")


func _make_open_grid(width: int = 15, height: int = 15) -> DungeonGrid:
	var tiles: Array = []
	for y in range(height):
		var row: Array = []
		for x in range(width):
			var is_border := x == 0 or y == 0 or x == width - 1 or y == height - 1
			row.append(DungeonGrid.WALL if is_border else DungeonGrid.FLOOR)
		tiles.append(row)
	var res := DungeonGrid.from_dungeon({
		"ok": true,
		"width": width,
		"height": height,
		"tiles": tiles,
		"start_cell": Vector2i(5, 5),
	})
	return res.get("grid") as DungeonGrid


func test_damage_number_threshold_19_vs_20_and_pop_bounce() -> void:
	var dmg19 := DamageNumberScript.new()
	dmg19.setup(19, Vector2(100.0, 100.0), DamageNumberScript.ENEMY_HIT_COLOR)
	check(not dmg19.is_heavy_damage(), "damage 19 must use normal size")
	check_eq(dmg19.get_effective_font_size(), DamageNumberScript.FONT_SIZE,
		"damage 19 font size should be normal FONT_SIZE")
	check(dmg19.position.y < 100.0, "damage 19 should spawn above entity")
	check(absf(dmg19.position.x - 100.0) <= DamageNumberScript.SPAWN_X_JITTER_MAX + 0.01,
		"damage 19 horizontal jitter should stay within bounds")
	dmg19._process(0.08)
	check_eq(dmg19.scale, Vector2.ONE, "damage 19 should keep normal scale without pop/bounce")

	var dmg20 := DamageNumberScript.new()
	dmg20.setup(20, Vector2(100.0, 100.0), DamageNumberScript.ENEMY_HIT_COLOR)
	check(dmg20.is_heavy_damage(), "damage 20 must use heavy enlarged size")
	check_eq(dmg20.get_effective_font_size(), DamageNumberScript.HEAVY_FONT_SIZE,
		"damage 20 font size should be 30% larger HEAVY_FONT_SIZE")
	dmg20._process(DamageNumberScript.HEAVY_POP_DURATION * 0.5)
	check(dmg20.scale.x > 1.05 and dmg20.scale.y > 1.05,
		"damage >= 20 should pop/bounce above 1.0 scale during pop window")
	dmg20._process(DamageNumberScript.HEAVY_POP_DURATION)
	check_eq(dmg20.scale, Vector2.ONE,
		"damage >= 20 should settle back to Vector2.ONE after pop/bounce")

	# Color distinction
	check(DamageNumberScript.PLAYER_HIT_COLOR != DamageNumberScript.ENEMY_HIT_COLOR,
		"player and enemy damage numbers must use different colors")

	dmg19.free()
	dmg20.free()


func test_damage_number_freezes_during_hitstop() -> void:
	var dmg := DamageNumberScript.new()
	dmg.setup(25, Vector2(50.0, 50.0), DamageNumberScript.ENEMY_HIT_COLOR)
	var initial_pos := dmg.position
	HitstopControllerScript.visual_scale = 0.0
	dmg._process(0.1)
	check_eq(dmg.get_elapsed(), 0.0, "DamageNumber elapsed must freeze during hitstop")
	check_eq(dmg.position, initial_pos, "DamageNumber position must freeze during hitstop")
	HitstopControllerScript.visual_scale = 1.0
	dmg._process(0.1)
	check(dmg.get_elapsed() > 0.0, "DamageNumber should resume after hitstop ends")
	check(dmg.position.y < initial_pos.y, "DamageNumber should drift upward after hitstop ends")
	dmg.free()


func test_lock_on_reticle_tracks_rendered_sprite_and_boss_bounds() -> void:
	var grid := _make_open_grid()
	var player := PlayerScript.new()
	player.setup(grid)
	player.auto_target_enabled = true

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(7, 5), 50)
	enemy._ensure_visual_sprite()
	enemy._visual_sprite.region_enabled = true
	enemy._visual_sprite.region_rect = Rect2(0, 0, 16, 20)
	enemy._visual_sprite.scale = Vector2(1.5, 1.5)
	# Simulate mid-tile visual interpolation (detached from snapped grid cell center)
	enemy._visual_sprite.position = Vector2(-11.0, -4.0)

	player._target_list_provider = func() -> Array: return [enemy] if enemy.is_alive() else []
	player.update_aim()

	check(player.has_lock_on_reticle(), "player should lock onto nearby enemy")
	var corners: Array[Vector2] = player.get_lock_on_reticle_corners()
	check_eq(corners.size(), 4, "lock-on reticle should consist of 4 corner indicators")

	var reticle_center := (corners[0] + corners[1] + corners[2] + corners[3]) * 0.25
	var expected_enemy_sprite_local := (enemy.position + enemy._visual_sprite.position) - player.position
	var enemy_sprite_h := 20.0 * 1.5
	var enemy_feet_y := expected_enemy_sprite_local.y + enemy_sprite_h * 0.5
	check(absf(reticle_center.x - expected_enemy_sprite_local.x) < 0.1,
		"reticle X should track actual rendered VisualSprite X, not snapped grid cell")
	check(reticle_center.y > expected_enemy_sprite_local.y and absf(reticle_center.y - enemy_feet_y) < 6.0,
		"normal enemy reticle should sit near the enemy's feet/ground contact")

	var reticle_w := absf(corners[1].x - corners[0].x)
	var reticle_h := absf(corners[2].y - corners[0].y)
	check(reticle_h < enemy_sprite_h * 0.5,
		"normal enemy ground reticle height must be substantially shorter than full sprite height")
	check(corners[0].y > expected_enemy_sprite_local.y,
		"normal enemy top brackets must stay below sprite center (near feet, not body/head)")

	# Simulate enemy changing direction / moving further smoothly
	enemy._visual_sprite.flip_h = true
	enemy._visual_sprite.position = Vector2(6.5, -2.0)
	var moved_corners := player.get_lock_on_reticle_corners()
	var moved_center := (moved_corners[0] + moved_corners[1] + moved_corners[2] + moved_corners[3]) * 0.25
	var expected_moved_local := (enemy.position + enemy._visual_sprite.position) - player.position
	check(absf(moved_center.x - expected_moved_local.x) < 0.1,
		"reticle should smoothly follow enemy sprite across movement and direction changes")
	check(moved_center.y > expected_moved_local.y,
		"reticle should stay near feet after movement and direction changes")

	# Trigger visual update to lock in last world pos and alpha
	player.advance_visual_frame(0.016, 0.016)
	check_eq(player.get_lock_on_reticle_alpha(), 1.0, "active reticle alpha should be 1.0")

	# Hitstop freezes reticle tracking & fade
	HitstopControllerScript.visual_scale = 0.0
	var frozen_corners := player.get_lock_on_reticle_corners()
	enemy._visual_sprite.position = Vector2(20.0, 20.0)
	check_eq(player.get_lock_on_reticle_corners(), frozen_corners,
		"reticle must freeze during hitstop")
	HitstopControllerScript.visual_scale = 1.0

	# Lose target -> should fade out briefly instead of disappearing abruptly
	enemy.take_damage(999)
	player.update_aim()
	check(not player.has_lock_on_reticle(), "lock-on target should be lost when enemy dies")
	check(player.is_lock_on_reticle_visible(), "reticle should remain visible while fading out")

	player.advance_visual_frame(PlayerScript.LOCK_RETICLE_FADE_DURATION * 0.5, 0.0)
	var mid_alpha := player.get_lock_on_reticle_alpha()
	check(mid_alpha > 0.0 and mid_alpha < 1.0,
		"reticle alpha should smoothly fade between 0 and 1")

	player.advance_visual_frame(PlayerScript.LOCK_RETICLE_FADE_DURATION, 0.0)
	check_eq(player.get_lock_on_reticle_alpha(), 0.0,
		"reticle alpha should reach 0.0 after fade duration")
	check(not player.is_lock_on_reticle_visible(),
		"reticle should no longer be visible after fade completes")

	# Floor 1 Boss reticle stays near feet and does not surround full sprite
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(8, 5), 1000)
	boss._ensure_visual_sprite()
	boss._visual_sprite.region_enabled = true
	boss._visual_sprite.region_rect = Rect2(0, 0, 32, 36)
	boss._visual_sprite.scale = Vector2(2.0, 2.0)
	boss._visual_sprite.position = Vector2(0.0, -18.0)
	player._target_list_provider = func() -> Array: return [boss]
	player.update_aim()
	var boss_corners := player.get_lock_on_reticle_corners()
	var boss_center := (boss_corners[0] + boss_corners[1] + boss_corners[2] + boss_corners[3]) * 0.25
	var expected_boss_local := (boss.position + boss._visual_sprite.position) - player.position
	var boss_sprite_h := 72.0
	var boss_w := absf(boss_corners[1].x - boss_corners[0].x)
	var boss_h := absf(boss_corners[2].y - boss_corners[0].y)
	check(absf(boss_center.x - expected_boss_local.x) < 0.1,
		"Floor 1 Boss reticle X should align with boss VisualSprite X")
	check(boss_center.y > expected_boss_local.y and boss_corners[0].y > expected_boss_local.y,
		"Floor 1 Boss reticle brackets must stay near feet, not surround upper body")
	check(boss_w > reticle_w and boss_h < boss_sprite_h * 0.4,
		"Floor 1 Boss footprint should be wider than normal enemy and much shorter than full sprite")

	# Crypt Warden reticle stays near feet and scales to warden footprint
	var warden := CryptWardenScript.new()
	warden.setup(grid, Vector2i(8, 5), 1000)
	warden._ensure_visual_sprite()
	warden._visual_sprite.region_enabled = false
	var img := Image.create(64, 64, false, Image.FORMAT_RGBA8)
	warden._visual_sprite.texture = ImageTexture.create_from_image(img)
	var warden_px := float(DungeonGrid.CELL_SIZE) * 2.65
	var warden_scale := warden_px / 64.0
	warden._visual_sprite.scale = Vector2(warden_scale, warden_scale)
	warden._visual_sprite.position = Vector2(0.0, -28.0)
	player._target_list_provider = func() -> Array: return [warden]
	player.update_aim()
	var warden_corners := player.get_lock_on_reticle_corners()
	var warden_center := (warden_corners[0] + warden_corners[1] + warden_corners[2] + warden_corners[3]) * 0.25
	var expected_warden_local := (warden.position + warden._visual_sprite.position) - player.position
	var warden_w := absf(warden_corners[1].x - warden_corners[0].x)
	var warden_h := absf(warden_corners[2].y - warden_corners[0].y)
	check(absf(warden_center.x - expected_warden_local.x) < 0.1,
		"Crypt Warden reticle X should align with warden VisualSprite X")
	check(warden_center.y > expected_warden_local.y and warden_corners[0].y > expected_warden_local.y,
		"Crypt Warden reticle brackets must stay near feet, not surround upper body")
	check(warden_w > boss_w and warden_h < warden_px * 0.4,
		"Crypt Warden footprint should scale to its larger width while staying ground-level")

	warden.free()
	boss.free()
	enemy.free()
	player.free()


func test_boss_hit_reaction_all_phases_capped_and_hitstop() -> void:
	var grid := _make_open_grid()
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(7, 7), 1000)
	var attacker := Node2D.new()
	attacker.position = grid.cell_center(Vector2i(5, 7))

	var initial_pos := boss.position
	var initial_cell := boss.cell

	# Phase 1 hit
	var res1 := boss.take_damage(20, attacker)
	check(res1.get("ok", false), "Boss Phase 1 hit should succeed")
	check_eq(boss.position, initial_pos, "Boss world position must not change on hit")
	check_eq(boss.cell, initial_cell, "Boss cell must not change on hit")
	check_eq(boss.get_hit_knockback_offset(), Vector2.ZERO, "Boss must not receive knockback")
	check(boss.get_boss_hit_shake_timer() > 0.0, "Boss Phase 1 hit should trigger hit shake")
	check(boss.get_boss_hit_shake_offset().length() <= BossScript.BOSS_HIT_SHAKE_AMPLITUDE_PX + 0.01,
		"Boss hit shake amplitude must be capped")
	var sparks_p1 := boss.get_boss_hit_spark_count()
	check(sparks_p1 >= BossScript.BOSS_SPARK_MIN_COUNT and sparks_p1 <= BossScript.BOSS_SPARK_MAX_COUNT,
		"Boss Phase 1 hit should spawn 3-5 impact sparks")

	# Repeated hits must cap shake amplitude and not stack unlimitedly
	for _i in range(5):
		boss.take_damage(10, attacker)
	check(boss.get_boss_hit_shake_offset().length() <= BossScript.BOSS_HIT_SHAKE_AMPLITUDE_PX + 0.01,
		"Repeated Boss hits must cap shake amplitude")
	check_eq(boss.position, initial_pos, "Repeated Boss hits must not move Boss world position")

	# Hitstop freezes shake and sparks
	HitstopControllerScript.visual_scale = 0.0
	var shake_timer_frozen := boss.get_boss_hit_shake_timer()
	var spark_count_frozen := boss.get_boss_hit_spark_count()
	boss._process(0.20)
	check_eq(boss.get_boss_hit_shake_timer(), shake_timer_frozen,
		"Boss hit shake timer must freeze during hitstop")
	check_eq(boss.get_boss_hit_spark_count(), spark_count_frozen,
		"Boss impact sparks must freeze during hitstop")
	HitstopControllerScript.visual_scale = 1.0

	# Unfrozen progression clears shake and sparks cleanly
	boss._process(0.25)
	check_eq(boss.get_boss_hit_shake_offset(), Vector2.ZERO,
		"Boss hit shake offset must reset to ZERO after completion")
	check_eq(boss.get_boss_hit_spark_count(), 0,
		"Boss impact sparks must expire cleanly after lifetime")

	# Phase 2 hit
	boss.take_damage(500, attacker)
	check(boss.is_phase_two(), "Boss should enter Phase 2 below 50% HP")
	check_eq(boss.get_boss_hit_shake_offset(), Vector2.ZERO,
		"Entering Phase 2 should clear the shake of the hit that caused it")
	check_eq(boss.get_boss_hit_spark_count(), 0,
		"Entering Phase 2 should clear stale sparks")
	var res_p2 := boss.take_damage(25, attacker)
	check(res_p2.get("ok", false), "Boss Phase 2 hit should succeed")
	check(boss.get_boss_hit_shake_timer() > 0.0, "Boss Phase 2 hit should trigger hit shake")
	check(boss.get_boss_hit_spark_count() >= BossScript.BOSS_SPARK_MIN_COUNT,
		"Boss Phase 2 hit should spawn impact sparks")

	attacker.free()
	boss.free()


func test_crypt_warden_hit_reaction_phases_and_cold_palette() -> void:
	var grid := _make_open_grid()
	var warden := CryptWardenScript.new()
	warden.setup(grid, Vector2i(7, 7), 1000)
	var attacker := Node2D.new()
	attacker.position = grid.cell_center(Vector2i(5, 7))

	var initial_pos := warden.position

	# Phase 1 hit
	var res1 := warden.take_damage(20, attacker)
	check(res1.get("ok", false), "CryptWarden Phase 1 hit should succeed")
	check_eq(warden.position, initial_pos, "CryptWarden world position must not change on hit")
	check(warden.get_boss_hit_shake_timer() > 0.0, "CryptWarden Phase 1 hit should trigger shake")
	var sparks := warden.get_boss_hit_sparks()
	check(sparks.size() >= BossScript.BOSS_SPARK_MIN_COUNT and sparks.size() <= BossScript.BOSS_SPARK_MAX_COUNT,
		"CryptWarden Phase 1 hit should spawn 3-5 sparks")
	for s in sparks:
		check(CryptWardenScript.WARDEN_HIT_SPARK_COLORS.has(s["color"]),
			"CryptWarden sparks must use cold purple/blue palette")

	# Drop below 50% -> enters invulnerable Phase 2 transition, clears stale shake/sparks
	warden.take_damage(500, attacker)
	check(warden.is_transitioning_phase(), "CryptWarden should enter invulnerable Phase 2 transition")
	check_eq(warden.get_boss_hit_shake_offset(), Vector2.ZERO,
		"Phase 2 transition should clear stale shake offset")
	check_eq(warden.get_boss_hit_spark_count(), 0,
		"Phase 2 transition should clear stale sparks")

	# Invulnerable hit rejected -> no reaction
	var invuln_res := warden.take_damage(20, attacker)
	check(not invuln_res.get("ok", false), "Hit during invulnerable transition should be rejected")
	check_eq(warden.get_boss_hit_spark_count(), 0, "Rejected hit must not spawn sparks")

	# Finish transition -> Phase 2 hit works
	warden._is_transitioning = false
	var res_p2 := warden.take_damage(20, attacker)
	check(res_p2.get("ok", false), "CryptWarden Phase 2 hit should succeed")
	check(warden.get_boss_hit_shake_timer() > 0.0, "CryptWarden Phase 2 hit should trigger shake")
	check(warden.get_boss_hit_spark_count() >= BossScript.BOSS_SPARK_MIN_COUNT,
		"CryptWarden Phase 2 hit should spawn sparks")

	attacker.free()
	warden.free()


func test_player_arrow_spawns_directional_impact_vfx_and_keeps_other_projectiles_clean() -> void:
	var grid := _make_open_grid()
	var parent := Node2D.new()
	var player := PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(3, 5)
	player.position = grid.cell_center(player.cell)
	parent.add_child(player)

	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(5, 5), 60)
	parent.add_child(enemy)

	# 1) Player arrow hitting normal enemy spawns directional &"impact" VFX.
	var arrow := ProjectileScript.new()
	parent.add_child(arrow)
	var setup_res := arrow.setup(
		player,
		Vector2.RIGHT,
		grid,
		null,
		10,
		6.0,
		func(c: Vector2i) -> Node: return enemy if c == enemy.cell else null
	)
	check(bool(setup_res.get("ok", false)), "player arrow setup succeeds")
	for _i in range(20):
		if not arrow.is_active():
			break
		arrow.step_tick(1.0 / 60.0)
	check_eq(enemy.get_current_hp(), 50, "player arrow hits enemy")

	var impacts: Array = []
	for child in parent.get_children():
		if child.get_script() == CombatVfxScript and child.get("effect_kind") == &"impact":
			impacts.append(child)
	check_eq(impacts.size(), 1, "player arrow hit should spawn one directional impact VFX")
	if impacts.size() == 1:
		var vfx = impacts[0]
		check((vfx.direction as Vector2).is_equal_approx(Vector2.RIGHT),
			"impact VFX direction should match arrow flight vector")
		check((vfx.position as Vector2).is_equal_approx(enemy.position),
			"impact VFX should spawn at hit enemy position")
		vfx.queue_free()

	# 2) Player arrow hitting Boss also spawns &"impact" VFX.
	var boss := BossScript.new()
	boss.setup(grid, Vector2i(6, 5), 300)
	parent.add_child(boss)
	var boss_arrow := ProjectileScript.new()
	parent.add_child(boss_arrow)
	boss_arrow.setup(
		player,
		Vector2.RIGHT,
		grid,
		null,
		10,
		6.0,
		func(c: Vector2i) -> Node: return boss if ProjectileScript.target_cells(boss).has(c) else null
	)
	for _i in range(30):
		if not boss_arrow.is_active():
			break
		boss_arrow.step_tick(1.0 / 60.0)
	var boss_impacts := 0
	for child in parent.get_children():
		if child.get_script() == CombatVfxScript and child.get("effect_kind") == &"impact" and not child.is_queued_for_deletion():
			boss_impacts += 1
			child.queue_free()
	check_eq(boss_impacts, 1, "player arrow hitting boss should spawn directional impact VFX")

	# 3) Enemy projectiles keep &"boss_impact" and &"acid_impact".
	var boss_shot := ProjectileScript.new()
	boss_shot.is_enemy_projectile = true
	boss_shot.vfx_style = &"boss"
	parent.add_child(boss_shot)
	boss_shot.setup(enemy, Vector2.LEFT, grid, null, 10, 6.0)
	boss_shot._spawn_impact(player.global_position)
	var acid_shot := ProjectileScript.new()
	acid_shot.is_enemy_projectile = true
	acid_shot.vfx_style = &"acid"
	parent.add_child(acid_shot)
	acid_shot.setup(enemy, Vector2.LEFT, grid, null, 10, 6.0)
	acid_shot._spawn_impact(player.global_position)

	var found_boss := false
	var found_acid := false
	for child in parent.get_children():
		if child.get_script() == CombatVfxScript and not child.is_queued_for_deletion():
			if child.get("effect_kind") == &"boss_impact":
				found_boss = true
			elif child.get("effect_kind") == &"acid_impact":
				found_acid = true
	check(found_boss, "enemy boss projectile still spawns boss_impact")
	check(found_acid, "enemy acid projectile still spawns acid_impact")

	# 4) blade_fan spawns directional impact sparks; explosive_arrow does not.
	var before_count := parent.get_child_count()
	var fan := ProjectileScript.new()
	fan.vfx_style = &"blade_fan"
	parent.add_child(fan)
	fan.setup(player, Vector2.RIGHT, grid, null, 10, 5.0)
	fan.poisonous = true
	fan._spawn_impact(enemy.global_position)
	var fan_impact := parent.get_child(parent.get_child_count() - 1) as CombatVfx
	check(fan_impact != null, "blade_fan spawns a CombatVfx impact node")
	if fan_impact != null:
		check_eq(fan_impact.effect_kind, &"impact", "blade_fan spawns impact kind")

	var exp_arrow := ProjectileScript.new()
	exp_arrow.vfx_style = &"explosive_arrow"
	exp_arrow.explosion_radius_cells = 1.5
	parent.add_child(exp_arrow)
	exp_arrow.setup(player, Vector2.RIGHT, grid, null, 10, 6.0)
	exp_arrow._spawn_impact(enemy.global_position)
	check_eq(parent.get_child_count(), before_count + 3,
		"blade_fan spawns impact VFX while explosive_arrow does not")

	parent.free()


func test_warrior_wide_slash_arc() -> void:
	var holder := Node2D.new()
	var normal_slash := CombatVfxScript.spawn(holder, &"slash", Vector2.ZERO, Vector2.RIGHT, 1.0)
	var wide_lv1 := CombatVfxScript.spawn(holder, &"slash", Vector2.ZERO, Vector2.RIGHT, 1.12, CombatVfxScript.WIDE_SLASH_LV1_HALF_ANGLE)
	var wide_lv2 := CombatVfxScript.spawn(holder, &"slash", Vector2.ZERO, Vector2.RIGHT, 1.22, CombatVfxScript.WIDE_SLASH_LV2_HALF_ANGLE)
	check(is_equal_approx(normal_slash.arc_half_angle, 1.15), "default slash half angle is 1.15 rad")
	check(is_equal_approx(wide_lv1.arc_half_angle, 2.1), "wide_slash lv1 half angle is 2.1 rad")
	check(is_equal_approx(wide_lv2.arc_half_angle, PI), "wide_slash lv2 half angle is PI (360 deg)")
	check(is_equal_approx(CombatVfxScript.slash_tip_angle(Vector2.RIGHT, 1.0, PI), PI), "360-deg slash tip finishes at +PI")
	holder.free()


func test_bow_recoil_snap_muzzle_flash_and_hitstop_freeze() -> void:
	var grid := _make_open_grid()
	var parent := Node2D.new()
	var player := PlayerScript.new()
	player.setup(grid)
	parent.add_child(player)
	player.set_facing_direction(Vector2i.RIGHT)
	player._process(0.0)

	var body := player.get_node("VisualSprite") as Sprite2D
	var weapon := body.get_node("WeaponSprite") as Sprite2D
	var bow_fx := weapon.get_node_or_null("BowFireFx") as Node2D
	check(bow_fx != null, "BowFireFx node should be attached to WeaponSprite")
	check(not player.is_bow_muzzle_flash_active(), "muzzle flash should start inactive")
	check_eq(player.get_bow_recoil_timer(), 0.0, "bow recoil timer should start at 0")
	check_eq(weapon.scale, Vector2.ONE, "bow scale should start at Vector2.ONE")

	var rest_pos := weapon.position
	var shot := player.fire_projectile()
	check(bool(shot.get("ok", false)), "bow shot should fire")
	if shot.get("projectile", null) != null and is_instance_valid(shot["projectile"]):
		shot["projectile"].free()

	check(player.is_bow_muzzle_flash_active(), "firing bow activates brief muzzle flash")
	check_eq(player.get_bow_recoil_timer(), PlayerScript.BOW_RECOIL_DURATION,
		"firing bow starts recoil timer")
	check_eq(player.get_bow_flash_timer(), PlayerScript.BOW_MUZZLE_FLASH_DURATION,
		"firing bow starts muzzle flash timer")

	player._process(0.0)
	var recoil_vec := weapon.position - rest_pos
	check(recoil_vec.dot(Vector2.LEFT) >= 2.0 and recoil_vec.length() <= 3.1,
		"bow recoil should kick back 2-3 px opposite aim_dir")
	check(weapon.scale != Vector2.ONE, "bow snap should briefly deform bow scale on release")

	# Hitstop freezes bow recoil and muzzle flash timers cleanly.
	HitstopControllerScript.visual_scale = 0.0
	var frozen_recoil := player.get_bow_recoil_timer()
	var frozen_flash := player.get_bow_flash_timer()
	player._process(0.05)
	check_eq(player.get_bow_recoil_timer(), frozen_recoil, "bow recoil timer must freeze during hitstop")
	check_eq(player.get_bow_flash_timer(), frozen_flash, "bow muzzle flash timer must freeze during hitstop")
	HitstopControllerScript.visual_scale = 1.0

	# Muzzle flash expires quickly while recoil settles back to rest.
	player._process(PlayerScript.BOW_MUZZLE_FLASH_DURATION + 0.01)
	check(not player.is_bow_muzzle_flash_active(), "muzzle flash should expire briefly after shot")
	player._process(PlayerScript.BOW_RECOIL_DURATION)
	check_eq(player.get_bow_recoil_timer(), 0.0, "bow recoil timer finishes cleanly")
	check(weapon.position.is_equal_approx(rest_pos), "bow returns to rest position")
	check(weapon.scale.is_equal_approx(Vector2.ONE), "bow scale returns to Vector2.ONE")

	# Melee warrior remains unaffected by bow snap/flash.
	player.set_character(PlayerCharacters.WARRIOR)
	player._attack_cooldown = 0.0
	var swing := player.swing_melee()
	check(bool(swing.get("ok", false)), "warrior swing succeeds")
	player._process(0.0)
	check(not player.is_bow_muzzle_flash_active(), "warrior swing must not trigger bow muzzle flash")
	check(weapon.scale.is_equal_approx(Vector2.ONE), "warrior sword scale stays Vector2.ONE")

	parent.free()


func test_player_arrow_trail_only_applies_to_player_arrows() -> void:
	var grid := _make_open_grid()
	var player := PlayerScript.new()
	player.setup(grid)

	var arrow := ProjectileScript.new()
	arrow.setup(player, Vector2.RIGHT, grid, null, 10, 6.0)
	check(arrow.should_draw_arrow_trail(), "player arrow should draw thin trail")
	var seg := arrow.get_arrow_trail_segment()
	check(not seg.is_empty(), "player arrow trail segment should be populated")
	var start_pt: Vector2 = seg.get("start", Vector2.ZERO)
	var end_pt: Vector2 = seg.get("end", Vector2.ZERO)
	check((end_pt - start_pt).normalized().is_equal_approx(Vector2.LEFT),
		"arrow trail must extend along -velocity_dir")
	check(float(seg.get("outer_alpha", 1.0)) <= 0.2 and float(seg.get("inner_alpha", 1.0)) <= 0.35,
		"arrow trail must stay low-alpha to avoid cluttering multishot")

	var exp_arrow := ProjectileScript.new()
	exp_arrow.vfx_style = &"explosive_arrow"
	exp_arrow.explosion_radius_cells = 1.5
	exp_arrow.setup(player, Vector2.UP, grid, null, 10, 6.0)
	check(exp_arrow.should_draw_arrow_trail(), "explosive_arrow should draw thin trail")

	var enemy_proj := ProjectileScript.new()
	enemy_proj.is_enemy_projectile = true
	enemy_proj.vfx_style = &"boss"
	enemy_proj.setup(player, Vector2.RIGHT, grid, null, 10, 6.0)
	check(not enemy_proj.should_draw_arrow_trail(), "enemy projectile must not use player arrow trail")

	var blade := ProjectileScript.new()
	blade.vfx_style = &"blade_fan"
	blade.setup(player, Vector2.RIGHT, grid, null, 10, 4.0)
	check(not blade.should_draw_arrow_trail(), "blade_fan must not use player arrow trail")

	var bomb := ProjectileScript.new()
	bomb.vfx_style = &"bomb"
	bomb.explosion_radius_cells = 1.5
	bomb.setup(player, Vector2.RIGHT, grid, null, 10, 4.0)
	check(not bomb.should_draw_arrow_trail(), "warrior bomb must not use player arrow trail")

	bomb.free()
	blade.free()
	enemy_proj.free()
	exp_arrow.free()
	arrow.free()
	player.free()
