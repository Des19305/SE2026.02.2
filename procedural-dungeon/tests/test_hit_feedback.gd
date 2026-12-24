extends "res://tests/test_case.gd"
## Hit feedback: white flash, visual knockback, death fade, dust and screen shake.

const MainScene := preload("res://main.tscn")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const HitFlashScript := preload("res://scripts/visuals/hit_flash.gd")
const HitEffectsScript := preload("res://scripts/visuals/hit_effects.gd")
const ScreenShakeScript := preload("res://scripts/visuals/screen_shake.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")

const TEST_CONFIG_30X30 := {
	"width": 30,
	"height": 30,
	"min_rooms": 3,
	"max_rooms": 4,
	"min_room_size": 3,
	"max_room_size": 6,
}
const VISUAL_SCRIPTS: Array[String] = [
	"res://scripts/visuals/hit_effects.gd",
	"res://scripts/visuals/hit_flash.gd",
	"res://scripts/visuals/screen_shake.gd",
	"res://scripts/visuals/combat_vfx.gd",
]


func _create_grid() -> DungeonGrid:
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": 5,
		"height": 5,
		"tiles": [
			[0, 0, 0, 0, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 1, 1, 1, 0],
			[0, 0, 0, 0, 0],
		],
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(3, 3),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _spawn_main(run_seed: int, records_dir: String) -> Main:
	var main: Main = MainScene.instantiate() as Main
	main.records_dir = records_dir
	main.auto_start_run = false
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	await tree.process_frame
	var result := main.start_run(run_seed, TEST_CONFIG_30X30)
	check(result.get("ok", false), "test run should start: %s" % result.get("error", ""))
	await tree.process_frame
	return main


func _free_cell_next_to_player(main: Main) -> Vector2i:
	for dir in [Vector2i.RIGHT, Vector2i.LEFT, Vector2i.DOWN, Vector2i.UP]:
		var candidate: Vector2i = main.player.cell + dir
		if main.dungeon_grid.is_walkable(candidate) \
				and main._get_attack_target_at_cell(candidate) == null:
			return candidate
	return Vector2i(-1, -1)


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _death_visual() -> Dictionary:
	return {
		"texture": PlaceholderTexture2D.new(),
		"region": Rect2(0, 0, 16, 16),
		"scale": Vector2.ONE,
		"flip_h": false,
		"position": Vector2(10, 10),
	}


# --- RNG isolation -----------------------------------------------------------

func test_visual_scripts_never_call_the_global_random_functions() -> void:
	var global_call := RegEx.create_from_string(
		"(^|[^.\\w])(randf|randi|randf_range|randi_range|randfn|randomize|seed)\\s*\\("
	)
	for path in VISUAL_SCRIPTS:
		var file := FileAccess.open(path, FileAccess.READ)
		check(file != null, "%s should be readable" % path)
		if file == null:
			continue
		for line in file.get_as_text().split("\n"):
			var code: String = line.split("#")[0]
			check(global_call.search(code) == null,
				"%s must use its own RandomNumberGenerator, found: %s" % [path, line.strip_edges()])


func test_effects_and_shake_leave_the_global_random_stream_untouched() -> void:
	seed(1234)
	var expected := randf()

	seed(1234)
	var effects: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(7))
	effects.spawn_dust(Vector2.ZERO)
	effects.advance(0.1)
	var shake: ScreenShake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(7))
	shake.add_trauma(1.0)
	shake.advance(0.016)
	check_eq(randf(), expected, "effects and shake must not consume the global random stream")
	effects.free()


func test_effect_streams_are_reproducible_per_seed_and_differ_from_each_other() -> void:
	var a := HitEffectsScript.effects_rng(42)
	var b := HitEffectsScript.effects_rng(42)
	check_eq(a.randf(), b.randf(), "same seed must give the same effects stream")
	check(HitEffectsScript.effects_rng(42).randf() != ScreenShakeScript.shake_rng(42).randf(),
		"effects and shake should use different streams")


# --- ScreenShake -------------------------------------------------------------

func test_shake_starts_idle_and_fades_out() -> void:
	var shake: ScreenShake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(1))
	check(not shake.is_active(), "shake should start idle")
	check_eq(shake.advance(0.016), Vector2.ZERO, "idle shake should not move the camera")

	shake.add_trauma(ScreenShakeScript.PLAYER_HIT_TRAUMA)
	check(shake.is_active(), "trauma should start the shake")
	var offset := shake.advance(0.016)
	check(offset.length() <= ScreenShakeScript.MAX_OFFSET_PX * 1.5,
		"offset should stay within a few pixels")

	shake.advance(1.0)
	check(not shake.is_active(), "shake should fade out within a second")
	check_eq(shake.advance(0.016), Vector2.ZERO, "faded shake should not move the camera")


func test_shake_trauma_stacks_but_is_capped() -> void:
	var shake: ScreenShake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(1))
	shake.add_trauma(0.7)
	shake.add_trauma(0.7)
	check_eq(shake.get_trauma(), 1.0, "trauma should be capped at 1.0")
	shake.add_trauma(-5.0)
	check_eq(shake.get_trauma(), 1.0, "negative trauma must be ignored")
	shake.reset()
	check(not shake.is_active(), "reset should stop the shake")


func test_shake_is_reproducible_for_the_same_seed() -> void:
	var first: ScreenShake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(9))
	var second: ScreenShake = ScreenShakeScript.new(ScreenShakeScript.shake_rng(9))
	first.add_trauma(0.8)
	second.add_trauma(0.8)
	for i in 5:
		check_eq(first.advance(0.016), second.advance(0.016), "same seed should shake identically")


# --- HitEffects --------------------------------------------------------------

func test_death_fades_the_ghost_and_spawns_dust() -> void:
	var effects: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(1))
	var visual := _death_visual()
	visual["velocity"] = Vector2(100.0, 0.0)
	effects.spawn_death(Vector2(10, 10), visual)
	check_eq(effects.get_ghost_count(), 1, "death should leave a fading ghost")
	check_eq(effects.get_dust_count(), HitEffectsScript.DUST_COUNT, "death should spawn dust")
	var ghost_sprite: Sprite2D = effects._ghosts[0]["sprite"]
	check(ghost_sprite.material is ShaderMaterial, "death ghost should use the white flash shader")
	check_eq((ghost_sprite.material as ShaderMaterial).get_shader_parameter("flash"), 1.0,
		"death should start with a white flash")
	var start_position := ghost_sprite.position
	effects.advance(HitEffectsScript.DEATH_FADE_DURATION * 0.5)
	check_eq(effects.get_ghost_count(), 1, "ghost should still be fading halfway")
	check(ghost_sprite.position.x > start_position.x, "death ghost should fly in the attack direction")
	check(ghost_sprite.modulate.a < 1.0, "death ghost should fade while flying")
	effects.advance(1.0)
	check(not effects.is_active(), "all death effects should end")
	effects.free()


func test_death_without_visual_only_spawns_dust() -> void:
	var effects: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(1))
	effects.spawn_death(Vector2.ZERO, {})
	check_eq(effects.get_ghost_count(), 0, "empty visual should leave no ghost")
	check(effects.get_dust_count() > 0, "dust should still appear")
	effects.free()


func test_effects_setup_drops_running_effects() -> void:
	var effects: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(1))
	effects.spawn_dust(Vector2.ZERO)
	effects.setup(HitEffectsScript.effects_rng(2))
	check(not effects.is_active(), "a new floor should start without leftover effects")
	effects.free()


func test_dust_repeats_for_the_same_seed() -> void:
	var first: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(5))
	var second: HitEffects = HitEffectsScript.new(HitEffectsScript.effects_rng(5))
	first.spawn_dust(Vector2.ZERO)
	second.spawn_dust(Vector2.ZERO)
	first.advance(0.1)
	second.advance(0.1)
	check_eq(first._dust[0]["position"], second._dust[0]["position"],
		"dust should repeat for the same seed")
	first.free()
	second.free()


# --- Enemy flash and knockback -----------------------------------------------

func test_hit_flashes_and_knocks_back_away_from_the_source() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	var source := Node2D.new()
	source.position = enemy.position + Vector2(-20.0, 0.0)

	check(not enemy.is_hit_flashing(), "a fresh enemy should not flash")
	enemy.take_damage(5, source)
	check(enemy.is_hit_flashing(), "a hit should make the enemy flash")
	check_eq(enemy.get_hit_knockback_offset(), Vector2.ZERO,
		"the hit reaction should begin before the squash-and-rebound")
	enemy.advance_hit_feedback(EnemyScript.HIT_KNOCKBACK_DURATION * EnemyScript.HIT_REACTION_RAMP)
	var knockback: Vector2 = enemy.get_hit_knockback_offset()
	check(knockback.x > 0.0 and is_zero_approx(knockback.y),
		"knockback should push away from a source on the left")
	check(absf(knockback.length() - 9.0) < 0.001,
		"ordinary enemy should snap back by about nine pixels")
	check(enemy.get_hit_squash_scale().y < 0.8 and enemy.get_hit_squash_scale().x > 1.1,
		"ordinary enemy should squash and stretch on impact")

	enemy.advance_hit_feedback(HitFlashScript.DURATION * 0.5)
	check(enemy.is_hit_flashing(), "flash should last its full duration")
	enemy.advance_hit_feedback(HitFlashScript.DURATION)
	check(not enemy.is_hit_flashing(), "flash should end after about 0.08 s")
	enemy.advance_hit_feedback(EnemyScript.HIT_KNOCKBACK_DURATION)
	check_eq(enemy.get_hit_knockback_offset(), Vector2.ZERO, "knockback should settle back")

	source.free()
	enemy.free()


func test_hit_feedback_never_moves_the_enemy_on_the_grid() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	var cell_before: Vector2i = enemy.get_cell()
	var position_before: Vector2 = enemy.position
	enemy.take_damage(5, null)
	check_eq(enemy.get_cell(), cell_before, "knockback must not change the cell")
	check_eq(enemy.position, position_before, "knockback must not change the logical position")
	enemy.free()


func test_lethal_hit_does_not_flash() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 5)
	enemy.take_damage(5, null)
	check(not enemy.is_hit_flashing(), "a defeated enemy fades out instead of flashing")
	enemy.free()


func test_direct_hit_stuns_enemy_once_with_a_short_immunity_window() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)

	enemy.take_damage(1)
	check(enemy.is_hit_stunned(), "a direct hit should briefly stun a regular enemy")
	enemy.step_ai(EnemyScript.HIT_STUN_DURATION * 0.5, null)
	check(enemy.is_hit_stunned(), "hit stun should persist through the first half")
	enemy.take_damage(1)
	check(enemy.is_hit_stunned(), "rapid hits should not extend the stun")
	enemy.step_ai(EnemyScript.HIT_STUN_DURATION, null)
	check(not enemy.is_hit_stunned(), "hit stun should end after about 0.1 seconds")

	enemy.free()


func test_poison_damage_does_not_stun_and_boss_is_never_stunned() -> void:
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	enemy.take_damage_over_time(1, null)
	check(not enemy.is_hit_stunned(), "poison damage over time must not stun")

	var boss := BossScript.new()
	boss.setup(grid, Vector2i(3, 3), 100)
	boss.take_damage(1)
	check(not boss.is_hit_stunned(), "Boss should flash but never be stunned")

	boss.free()
	enemy.free()


func test_hit_stun_does_not_interrupt_rusher_and_exploder_windups() -> void:
	var grid := _create_grid()
	var rusher := EnemyScript.new()
	rusher.setup(grid, Vector2i(2, 2), 30)
	rusher._set_archetype(EnemyScript.Archetype.RUSHER)
	rusher._state = EnemyScript.State.TELEGRAPH
	rusher._rusher_charge_direction = Vector2i.RIGHT
	rusher._rusher_telegraph_timer = 0.4
	rusher.take_damage(1)
	check_eq(rusher.get_state(), EnemyScript.State.TELEGRAPH, "normal hit must not interrupt Rusher windup")
	check_eq(rusher._rusher_charge_direction, Vector2i.RIGHT, "Rusher keeps charge direction when hit during telegraph")
	check(not rusher.is_hit_stunned(), "Rusher telegraph is not paused by normal hit-stun")

	var exploder := EnemyScript.new()
	exploder.setup(grid, Vector2i(3, 2), 30)
	exploder._set_archetype(EnemyScript.Archetype.EXPLODER)
	exploder._state = EnemyScript.State.WARNING
	exploder._exploder_warning_timer = 1.0
	exploder.take_damage(1)
	check_eq(exploder.get_state(), EnemyScript.State.WARNING, "normal hit must not interrupt Exploder windup")
	check_eq(exploder._exploder_warning_timer, 1.0, "Exploder keeps its fuse when hit during warning")
	check(not exploder.is_hit_stunned(), "Exploder warning is not paused by normal hit-stun")

	rusher.free()
	exploder.free()


func test_low_health_enemy_gets_a_visual_enrage_tint() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	tree.root.add_child(enemy)
	await tree.process_frame
	enemy._update_visual_sprite()
	var healthy_tint: Color = enemy._visual_sprite.modulate

	enemy.take_damage(23)
	enemy.advance_hit_feedback(1.0)
	enemy._update_visual_sprite()

	check(enemy._visual_sprite.modulate != healthy_tint,
		"an enemy below a quarter health should shift to a pulsing danger tint")
	check_eq(enemy.get_cell(), Vector2i(2, 2),
		"the visual enrage state must not change its gameplay cell")

	enemy.queue_free()
	await tree.process_frame


func test_flash_shader_is_applied_to_the_sprite_only_while_flashing() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	tree.root.add_child(enemy)
	await tree.process_frame

	enemy._update_visual_sprite()
	check(enemy._visual_sprite.material == null, "no flash material before a hit")
	var rest_position: Vector2 = enemy._visual_sprite.position
	var rest_scale: Vector2 = enemy._visual_sprite.scale

	enemy.take_damage(5, null)
	enemy._update_visual_sprite()
	check(enemy._visual_sprite.material is ShaderMaterial, "hit sprite should use the flash shader")
	enemy.advance_hit_feedback(
		EnemyScript.HIT_KNOCKBACK_DURATION * EnemyScript.HIT_REACTION_RAMP
	)
	enemy._update_visual_sprite()
	check(enemy._visual_sprite.position != rest_position, "hit sprite should be knocked back")
	check(enemy._visual_sprite.scale.y < rest_scale.y, "hit sprite should visibly squash")

	enemy.advance_hit_feedback(1.0)
	enemy._update_visual_sprite()
	check(enemy._visual_sprite.material == null, "flash material should be removed after the flash")
	check_eq(enemy._visual_sprite.position, rest_position, "sprite should return to its place")

	enemy.queue_free()
	await tree.process_frame


func test_death_visual_describes_the_last_frame() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var grid := _create_grid()
	var enemy := EnemyScript.new()
	enemy.setup(grid, Vector2i(2, 2), 30)
	tree.root.add_child(enemy)
	await tree.process_frame
	enemy._update_visual_sprite()

	var visual: Dictionary = enemy.get_death_visual()
	check(not visual.is_empty(), "an enemy with a sprite should have a death visual")
	check(visual.get("texture") != null, "death visual should carry the sprite sheet")
	check_eq(visual.get("region"), enemy._visual_sprite.region_rect, "death visual should keep the frame")
	var source := Node2D.new()
	source.position = enemy.position + Vector2(-20.0, 0.0)
	var hit_visual: Dictionary = enemy.get_death_visual(source)
	check(Vector2(hit_visual.get("velocity", Vector2.ZERO)).x > 0.0,
		"death visual should be launched away from its attacker")
	source.free()

	enemy.queue_free()
	await tree.process_frame


# --- Main wiring -------------------------------------------------------------

func test_main_shows_flash_and_death_effects_for_player_hits() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_hit_feedback_death/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(42, records_dir)
	var spawn_cell := _free_cell_next_to_player(main)
	check(spawn_cell != Vector2i(-1, -1), "should find a free cell next to the Player")

	var enemy: Enemy = main.spawn_enemy(spawn_cell, 30)["enemy"]
	main.hit_effects.clear()
	var result: Dictionary = main.combat_manager.resolve_attack(main.player, enemy, 5)
	check(result.get("ok", false), "Player attack should hit the adjacent enemy")
	check(enemy.is_hit_flashing(), "a hit enemy should flash")
	check(main.screen_shake.is_active(), "hitting an enemy should produce a light camera impact")
	check_eq(main.screen_shake.get_trauma(), ScreenShakeScript.ENEMY_HIT_TRAUMA,
		"enemy hits use the lighter impact level")

	main.combat_manager.resolve_attack(main.player, enemy, 999)
	check_eq(main.hit_effects.get_ghost_count(), 1, "a defeated enemy should fade out")
	check(main.hit_effects.get_dust_count() > 0, "a defeated enemy should leave dust")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_main_shakes_the_camera_when_the_player_is_hit_then_settles() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_hit_feedback_shake/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(42, records_dir)

	check(not main.screen_shake.is_active(), "no shake at run start")
	main.player.take_damage(1, null)
	check(main.screen_shake.is_active(), "a Player hit should shake the screen")
	main._update_screen_shake(0.016)
	check(main.dungeon_camera.offset != Vector2.ZERO, "the shake should move the camera")

	main._update_screen_shake(1.0)
	main._update_screen_shake(0.016)
	check_eq(main.dungeon_camera.offset, Vector2.ZERO, "the camera should settle back")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_main_exploder_blast_shakes_the_screen_and_throws_dust() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_hit_feedback_explosion/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(42, records_dir)
	var spawn_cell := _free_cell_next_to_player(main)
	check(spawn_cell != Vector2i(-1, -1), "should find a free cell next to the Player")

	var enemy: Enemy = main._spawn_enemy_for_archetype(
		spawn_cell, 20, EnemyScript.Archetype.EXPLODER
	)["enemy"]
	main.hit_effects.clear()
	enemy._explode(null)
	check(main.screen_shake.is_active(), "an explosion should shake the screen")
	check_eq(main.hit_effects.get_dust_count(), HitEffectsScript.EXPLOSION_DUST_COUNT,
		"an explosion should throw a dust burst")
	check_eq(main.hit_effects.get_ghost_count(), 0, "an exploded enemy leaves no ghost")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


func test_main_reseeds_effect_streams_per_floor() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_hit_feedback_reseed/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(42, records_dir)
	main.hit_effects.spawn_dust(Vector2.ZERO)
	main.screen_shake.add_trauma(1.0)

	main.run_manager.end_run(true, "restart")
	main.start_run(42, TEST_CONFIG_30X30)
	await tree.process_frame
	check(not main.hit_effects.is_active(), "a new run should clear leftover effects")
	check(not main.screen_shake.is_active(), "a new run should clear leftover shake")
	check_eq(main.dungeon_camera.offset, Vector2.ZERO, "a new run should reset the camera offset")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)


## Issue #175: heavy blows kick harder and poison ticks do not kick at all.
func test_camera_kick_scales_with_the_blow() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var records_dir := "user://test_hit_feedback_kick/%d" % Time.get_ticks_usec()
	var main: Main = await _spawn_main(42, records_dir)
	var enemy: Enemy = main.spawn_enemy(_free_cell_next_to_player(main), 200)["enemy"]

	main.screen_shake.reset()
	main.combat_manager.resolve_attack(main.player, enemy, 20)
	check_eq(main.screen_shake.get_trauma(), ScreenShakeScript.ENEMY_HEAVY_HIT_TRAUMA, "20 damage is heavy")

	main.screen_shake.reset()
	main._applying_poison_damage = true
	enemy.take_damage(5, main.player)
	main._applying_poison_damage = false
	check(not main.screen_shake.is_active(), "poison ticks leave the camera alone")

	main.queue_free()
	await tree.process_frame
	_remove_dir(records_dir)
