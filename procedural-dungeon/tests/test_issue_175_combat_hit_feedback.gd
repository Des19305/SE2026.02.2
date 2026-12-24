extends "res://tests/test_case.gd"

const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const DamageNumberScript := preload("res://scenes/ui/damage_number.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const CryptWardenScript := preload("res://scenes/enemies/crypt_warden.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")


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
	check(boss.get_boss_hit_shake_offset().length() <= BossScript.BOSS_HIT_SHAKE_MAX_AMPLITUDE_PX + 0.01,
		"Boss hit shake amplitude must be capped")
	var sparks_p1 := boss.get_boss_hit_spark_count()
	check(sparks_p1 >= BossScript.BOSS_SPARK_MIN_COUNT and sparks_p1 <= BossScript.BOSS_SPARK_MAX_COUNT,
		"Boss Phase 1 hit should spawn 3-5 impact sparks")

	# Repeated hits must cap shake amplitude and not stack unlimitedly
	for _i in range(5):
		boss.take_damage(10, attacker)
	check(boss.get_boss_hit_shake_offset().length() <= BossScript.BOSS_HIT_SHAKE_MAX_AMPLITUDE_PX + 0.01,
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
	boss._process(0.25)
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
