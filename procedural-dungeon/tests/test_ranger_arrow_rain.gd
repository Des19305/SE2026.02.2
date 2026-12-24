extends "res://tests/test_case.gd"
## Regression tests for Ranger-only active skill core `arrow_rain` (C):
## character filtering, deterministic 60 Hz waves, target selection, Focus CDR,
## zone resets, VFX/SFX isolation, and 60 Hz replay parity.

const MainScene := preload("res://main.tscn")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const RangerSkillsScript := preload("res://scripts/combat/ranger_skills.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")
const SfxLibraryScript := preload("res://scripts/audio/sfx_library.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

var main: Main
var records_dir: String = ""


func before_each() -> void:
	records_dir = "user://test_arrow_rain_%d" % Time.get_ticks_usec()


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null
	if not records_dir.is_empty():
		_remove_dir(records_dir)
		records_dir = ""


func _remove_dir(path: String) -> void:
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for sub in dir.get_directories():
		_remove_dir(path.path_join(sub))
	for file_name in dir.get_files():
		dir.remove(file_name)
	DirAccess.remove_absolute(path)


func _spawn_main(run_seed: int = 42, character: String = PlayerCharacters.RANGER, upgrade_cores: bool = true) -> void:
	var tree := Engine.get_main_loop() as SceneTree
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = records_dir
	main.settings_path = ""
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	var base_config := Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true) if upgrade_cores else Main.DEFAULT_RUN_CONFIG
	var config := PlayerCharacters.with_character(base_config, character)
	var started: Dictionary = main.start_run(run_seed, config)
	check(bool(started.get("ok", false)), "test run starts: %s" % str(started.get("error", "")))


func _prepare_boss_arena(character: String = PlayerCharacters.RANGER, upgrade_cores: bool = true) -> Vector2i:
	await _spawn_main(42, character, upgrade_cores)
	return _clear_boss_room_for_arena()


func _clear_boss_room_for_arena() -> Vector2i:
	var room := main.room_types.find(RoomTypes.Type.BOSS)
	var rect: Rect2i = main.room_controller.get_room_rect(room)
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var at := Vector2i(x, y)
			main._obstacle_at.erase(at)
			if main.dungeon_grid.is_cell_solid(at):
				main.dungeon_grid.set_cell_solid(at, false)
	if is_instance_valid(main.boss):
		main.boss.cell = rect.position
		main.boss.position = main.dungeon_grid.cell_center(rect.position)
		main.boss.process_mode = Node.PROCESS_MODE_DISABLED
	var origin := rect.get_center()
	main.player.cell = origin
	main.player.position = main.dungeon_grid.cell_center(origin)
	main.room_controller.on_player_moved(origin)
	main._finish_boss_intro()
	main.camera_director.intro_active = false
	main.player.auto_target_enabled = false
	main.player.set_facing_direction(Vector2i.RIGHT)
	return origin


func _spawn_arena_enemy(at: Vector2i, hp: int = 200) -> Enemy:
	var res: Dictionary = main.spawn_enemy(at, hp)
	check(bool(res.get("ok", false)), "spawn enemy at %s" % [at])
	var enemy: Enemy = res["enemy"]
	enemy.process_mode = Node.PROCESS_MODE_INHERIT
	enemy._move_cooldown = 999.0
	enemy._attack_cooldown = 999.0
	return enemy


func _press_key(keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.physical_keycode = keycode
	ev.pressed = true
	ev.echo = false
	main._unhandled_input(ev)


func _advance_unfrozen_ticks(count: int) -> void:
	var stepped := 0
	var guard := 0
	while stepped < count and guard < count * 10:
		guard += 1
		var was_frozen := main.is_hitstop_active()
		main.advance_fixed_tick()
		if not was_frozen:
			stepped += 1


func test_arrow_rain_is_ranger_only_in_cores_and_active_skills() -> void:
	var ranger_pool := UpgradeCores.available(PlayerCharacters.RANGER, {})
	var warrior_pool := UpgradeCores.available(PlayerCharacters.WARRIOR, {})
	check(ranger_pool.has("arrow_rain"), "arrow_rain appears in Ranger UpgradeCores pool")
	check(not warrior_pool.has("arrow_rain"), "arrow_rain never appears in Warrior UpgradeCores pool")

	var core_def: Dictionary = UpgradeCores.CORES["arrow_rain"]
	check_eq(int(core_def["max_level"]), 3, "arrow_rain max_level is 3")
	check_eq(str(core_def["character"]), "ranger", "arrow_rain character is ranger")
	check_eq(bool(core_def["attack"]), true, "arrow_rain attack flag is true")

	check(ActiveSkillsScript.is_skill_available_for_character(&"arrow_rain", PlayerCharacters.RANGER),
		"ActiveSkills marks arrow_rain available for ranger")
	check(not ActiveSkillsScript.is_skill_available_for_character(&"arrow_rain", PlayerCharacters.WARRIOR),
		"ActiveSkills blocks arrow_rain for warrior")
	check_eq(ActiveSkillsScript.skill_id_for_key(KEY_C, PlayerCharacters.RANGER), ActiveSkillsScript.ARROW_RAIN_ID,
		"KEY_C maps to arrow_rain")

	# Descriptions list 3 / 4 / 5 waves cleanly without unreplaced placeholders.
	var prev_locale := L10nScript.get_locale()
	for loc in [L10nScript.LOCALE_VI, L10nScript.LOCALE_EN]:
		L10nScript.set_locale(loc, false)
		for lvl in [1, 2, 3]:
			var desc := UpgradeCores.describe("arrow_rain", lvl)
			var expected_waves := RangerSkillsScript.waves_for_level(lvl)
			check(not desc.contains("%d"), "describe(%s, %d) has no unreplaced placeholder" % [loc, lvl])
			check(desc.contains(str(expected_waves)), "describe(%s, %d) mentions %d waves" % [loc, lvl, expected_waves])
	L10nScript.set_locale(prev_locale, false)

	# Focus prerequisite recognizes arrow_rain for Ranger, while Warrior cannot gain or cast it.
	await _spawn_main(42, PlayerCharacters.RANGER, true)
	check(not main.player.can_gain_core("focus"), "focus locked before unlocking a skill")
	check(main.player.gain_core("arrow_rain")["ok"], "ranger unlocks arrow_rain core")
	check(main.player.can_gain_core("focus"), "arrow_rain unlocks focus prerequisite")
	check_eq(main.player.get_active_skills().size(), 1, "ranger exposes arrow_rain after gaining its core")

	await _spawn_main(42, PlayerCharacters.WARRIOR, true)
	check(not main.player.can_gain_core("arrow_rain"), "warrior cannot gain arrow_rain core")
	check_eq(main.player.gain_core("arrow_rain")["ok"], false, "gain_core rejects arrow_rain for warrior")
	check_eq(main.player.use_active_skill(&"arrow_rain")["ok"], false, "warrior cannot cast arrow_rain")

	await _spawn_main(42, PlayerCharacters.WARRIOR, false)
	for skill in main.player.get_active_skills():
		check(skill["id"] != ActiveSkillsScript.ARROW_RAIN_ID,
			"legacy warrior active skills never include arrow_rain")


func test_target_selection_nearest_enemy_and_aim_fallback() -> void:
	var origin := Vector2(100.0, 100.0)
	var dead_close := Node2D.new()
	var dead_script := GDScript.new()
	dead_script.source_code = "extends Node2D\nfunc is_alive() -> bool:\n\treturn false\n"
	dead_script.reload()
	dead_close.set_script(dead_script)
	dead_close.position = origin + Vector2(16.0, 0.0)

	var alive_script := GDScript.new()
	alive_script.source_code = "extends Node2D\nfunc is_alive() -> bool:\n\treturn true\n"
	alive_script.reload()

	var far_in_range := Node2D.new()
	far_in_range.set_script(alive_script)
	far_in_range.position = origin + Vector2(150.0, 0.0)

	var nearest_in_range := Node2D.new()
	nearest_in_range.set_script(alive_script)
	nearest_in_range.position = origin + Vector2(64.0, 32.0)

	var out_of_range := Node2D.new()
	out_of_range.set_script(alive_script)
	out_of_range.position = origin + Vector2(RangerSkillsScript.CAST_RANGE + 50.0, 0.0)

	var selected := RangerSkillsScript.select_target_center(
		origin,
		Vector2.LEFT,
		[dead_close, far_in_range, nearest_in_range, out_of_range]
	)
	check(selected.is_equal_approx(nearest_in_range.position),
		"select_target_center picks nearest living enemy within CAST_RANGE")

	var fallback := RangerSkillsScript.select_target_center(
		origin,
		Vector2.UP,
		[dead_close, out_of_range]
	)
	var expected_fallback := origin + Vector2.UP * RangerSkillsScript.FALLBACK_DISTANCE
	check(fallback.is_equal_approx(expected_fallback),
		"select_target_center falls back along aim direction when no enemy is in range")

	dead_close.free()
	far_in_range.free()
	nearest_in_range.free()
	out_of_range.free()


func test_waves_by_level_12_tick_interval_power_scaling_and_offset_renderer() -> void:
	# Pure RangerSkills.step_zones interval check (exact 12-tick cadence for levels 1/2/3).
	for level in [1, 2, 3]:
		var expected_waves := RangerSkillsScript.waves_for_level(level)
		var zones := [RangerSkillsScript.create_zone(Vector2.ZERO, level, 8)]
		var fire_ticks: Array[int] = []
		for t in range(60):
			var hits := RangerSkillsScript.step_zones(zones)
			if not hits.is_empty():
				fire_ticks.append(t)
		check_eq(fire_ticks.size(), expected_waves, "pure step_zones fires %d waves at level %d" % [expected_waves, level])
		for idx in range(fire_ticks.size()):
			check_eq(fire_ticks[idx], idx * RangerSkillsScript.WAVE_INTERVAL_TICKS,
				"pure wave %d fires at tick %d" % [idx + 1, idx * RangerSkillsScript.WAVE_INTERVAL_TICKS])
		check(zones.is_empty(), "pure zones array clears after final wave at level %d" % level)

	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER, true)
	# Offset dungeon_renderer to verify global coordinate handling.
	main.dungeon_renderer.position = Vector2(240.0, 180.0)

	for level in [1, 2, 3]:
		check(main.player.gain_core("arrow_rain")["ok"], "gain arrow_rain level %d" % level)
		main.player.reset_active_skill_cooldowns()
		main._arrow_rain_zones.clear()
		if main.hitstop_controller != null:
			main.hitstop_controller.reset()

		var enemy_in := _spawn_arena_enemy(origin + Vector2i(3, 0), 300)
		var enemy_near := _spawn_arena_enemy(origin + Vector2i(4, 1), 300)
		var enemy_out := _spawn_arena_enemy(origin + Vector2i(6, 0), 300)
		main.player.set_explicit_aim_vector(Vector2.RIGHT)

		var expected_waves := RangerSkillsScript.waves_for_level(level)
		var expected_wave_dmg := RangerSkillsScript.compute_wave_damage(main.player.get_attack_damage(), 10)
		_press_key(KEY_C)

		# Wave 1 hits on cast tick; waves 2..N hit every 12 unfrozen simulation ticks.
		for wave_idx in range(expected_waves):
			_advance_unfrozen_ticks(1)
			var expected_hp := 300 - (wave_idx + 1) * expected_wave_dmg
			check_eq(enemy_in.get_current_hp(), expected_hp,
				"level %d wave %d deals %d damage to primary target" % [level, wave_idx + 1, expected_wave_dmg])
			check_eq(enemy_near.get_current_hp(), expected_hp,
				"level %d wave %d hits AoE bystander within ZONE_RADIUS" % [level, wave_idx + 1])
			check_eq(enemy_out.get_current_hp(), 300,
				"level %d wave %d ignores enemy outside ZONE_RADIUS" % [level, wave_idx + 1])
			if wave_idx < expected_waves - 1:
				_advance_unfrozen_ticks(RangerSkillsScript.WAVE_INTERVAL_TICKS - 1)
				check_eq(enemy_in.get_current_hp(), expected_hp,
					"no premature wave before 12-tick interval (level %d wave %d)" % [level, wave_idx + 1])

		# Extra ticks after final wave deal no further damage.
		_advance_unfrozen_ticks(20)
		check_eq(enemy_in.get_current_hp(), 300 - expected_waves * expected_wave_dmg,
			"level %d stops after exactly %d waves" % [level, expected_waves])
		check(main._arrow_rain_zones.is_empty(), "expired zone cleared after %d waves" % expected_waves)

		enemy_in.queue_free()
		enemy_near.queue_free()
		enemy_out.queue_free()
		main._combat_targets_by_cell.clear()
		main._combat_group.clear()

	# Verify Power core scaling increases per-wave damage.
	var dmg_before := RangerSkillsScript.compute_wave_damage(main.player.get_attack_damage(), 10)
	check(main.player.gain_core("power")["ok"], "gain power level 1")
	check(main.player.gain_core("power")["ok"], "gain power level 2")
	var dmg_after := RangerSkillsScript.compute_wave_damage(main.player.get_attack_damage(), 10)
	check(dmg_after > dmg_before, "power core scales arrow_rain wave damage (%d -> %d)" % [dmg_before, dmg_after])


func test_cooldown_420_ticks_focus_reduction_and_zone_resets() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER, true)
	check(main.player.gain_core("arrow_rain")["ok"], "unlock arrow_rain")
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	_press_key(KEY_C)
	main.advance_fixed_tick()

	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain"),
		ActiveSkillsScript.ARROW_RAIN_COOLDOWN_TICKS, "cooldown starts at 420 ticks")
	check_eq(main._arrow_rain_zones.size(), 1, "active zone registered on cast")

	# _process must NOT alter cooldown or step arrow-rain waves.
	main.player._process(3.0)
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain"),
		ActiveSkillsScript.ARROW_RAIN_COOLDOWN_TICKS, "wall-clock _process does not step arrow_rain cooldown")

	# Floor transition resets active zones and cooldowns cleanly.
	var floor_res: Dictionary = main.run_manager.start_next_floor()
	check(bool(floor_res.get("ok", false)), "advance to floor 2")
	check(main._arrow_rain_zones.is_empty(), "arrow_rain zones cleared on floor transition")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain"), 0,
		"arrow_rain cooldown cleared on floor transition")

	# Focus levels 1 / 2 / 3 scale 420 ticks cleanly.
	for focus_lvl in [1, 2, 3]:
		check(main.player.gain_core("focus")["ok"], "gain focus level %d" % focus_lvl)
		var expected_cd := roundi(420 * (1.0 - 0.1 * focus_lvl))
		check_eq(int(main.player.get_skill_definition(&"arrow_rain")["cooldown_ticks"]), expected_cd,
			"focus level %d scales arrow_rain cooldown to %d ticks" % [focus_lvl, expected_cd])
		main.player.reset_active_skill_cooldowns()
		_press_key(KEY_C)
		main.advance_fixed_tick()
		check_eq(main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain"), expected_cd,
			"cast applies focus-reduced cooldown (%d ticks)" % expected_cd)
		main._arrow_rain_zones.clear()


func test_vfx_sfx_isolation_and_no_global_rng() -> void:
	var global_rng := RegEx.create_from_string("(^|[^.\\w])(randf|randi|randf_range|randi_range|randfn|randomize|seed)\\s*\\(")
	for path in ["res://scripts/combat/ranger_skills.gd", "res://scripts/visuals/combat_vfx.gd"]:
		var file := FileAccess.open(path, FileAccess.READ)
		check(file != null, "%s readable" % path)
		for line in file.get_as_text().split("\n"):
			var code := line.split("#")[0]
			check(global_rng.search(code) == null, "%s must not call global RNG: %s" % [path, line.strip_edges()])

	var stream_a := SfxLibraryScript.synthesize("arrow_rain")
	var stream_b := SfxLibraryScript.synthesize("arrow_rain")
	check(stream_a != null, "arrow_rain SFX synthesized")
	check_eq(stream_a.data, stream_b.data, "arrow_rain SFX synthesis is deterministic")

	var tree := Engine.get_main_loop() as SceneTree
	var vfx_parent := Node2D.new()
	tree.root.add_child(vfx_parent)
	var vfx := CombatVfxScript.spawn(vfx_parent, &"arrow_rain", Vector2(64.0, 64.0), Vector2.DOWN, 2.0)
	check(vfx != null, "arrow_rain CombatVfx spawns")
	vfx._process(CombatVfxScript.ARROW_RAIN_LIFETIME + 0.05)
	check(vfx.is_queued_for_deletion(), "arrow_rain CombatVfx self-frees after lifetime")
	vfx_parent.free()

	await _prepare_boss_arena(PlayerCharacters.RANGER, true)
	check(main.player.gain_core("arrow_rain")["ok"], "unlock arrow_rain for SFX test")
	main.sound_manager.history.clear()
	_press_key(KEY_C)
	main.advance_fixed_tick()
	check(main.sound_manager.history.has("arrow_rain"), "SoundManager plays arrow_rain passively on cast")


func test_deterministic_60hz_replay_parity() -> void:
	var origin := await _prepare_boss_arena(PlayerCharacters.RANGER, true)
	check_eq(RunManagerScript.GAMEPLAY_VERSION, 20, "GAMEPLAY_VERSION bumped to 20")
	check(main.player.gain_core("arrow_rain")["ok"], "unlock arrow_rain level 1")
	check(main.player.gain_core("arrow_rain")["ok"], "upgrade arrow_rain level 2")
	# Record the core gains as actions at tick 0 so replay mirrors the same level 2 core.
	# Wait: test replay parity via legacy mode or recorded core state:
	# Using legacy mode (upgrade_cores = false) keeps replay self-contained from tick 0!
	await _spawn_main(42, PlayerCharacters.RANGER, false)
	origin = _clear_boss_room_for_arena()
	var dummy := _spawn_arena_enemy(origin + Vector2i(3, 0), 200)

	# Tick 0: cast arrow_rain aimed right while stepping right.
	main.set_tick_input(Vector2i.RIGHT, false, false, Vector2i.RIGHT, Vector2.RIGHT, [&"arrow_rain"])
	main.advance_fixed_tick()
	main.clear_tick_input()
	# Step 30 ticks so 3 waves fire (ticks 0, 12, 24).
	main.advance_fixed_ticks(30)

	var live_cell := main.player.cell
	var live_hp := main.player.get_current_hp()
	var live_dummy_hp := dummy.get_current_hp()
	var live_cd := main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain")
	var total_ticks := main.tick_counter
	check_eq(live_dummy_hp, 200 - 3 * RangerSkillsScript.BASE_DAMAGE, "live arrow_rain dealt 3 waves")

	var inputs: Array = main.run_manager.current_run["inputs_by_tick"]
	check_eq(inputs[0].get("skills", []), ["arrow_rain"], "tick 0 recorded arrow_rain")

	check(main.run_manager.end_run(false, "arrow_rain replay test")["ok"], "live run ends")
	var replay_res: Dictionary = main.replay_last_run()
	check(bool(replay_res.get("ok", false)), "replay starts cleanly")
	check(main._arrow_rain_zones.is_empty(), "replay start clears prior arrow_rain zones")

	_clear_boss_room_for_arena()
	var replay_dummy := _spawn_arena_enemy(origin + Vector2i(3, 0), 200)

	main.advance_fixed_ticks(total_ticks)
	check_eq(main.player.cell, live_cell, "replay matches player cell")
	check_eq(main.player.get_current_hp(), live_hp, "replay matches player HP")
	check_eq(replay_dummy.get_current_hp(), live_dummy_hp, "replay matches enemy HP after arrow_rain")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(&"arrow_rain"), live_cd,
		"replay matches arrow_rain cooldown ticks")
