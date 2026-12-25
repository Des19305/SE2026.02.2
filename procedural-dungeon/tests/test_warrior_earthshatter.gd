extends "res://tests/test_case.gd"
## Warrior's Earthshatter core, active skill, and replay-safe damage.

const MainScene := preload("res://main.tscn")
const WarriorSkillsScript := preload("res://scripts/combat/warrior_skills.gd")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const CombatVfxScript := preload("res://scripts/visuals/combat_vfx.gd")

var main: Main


func after_each() -> void:
	if is_instance_valid(main):
		main.get_tree().paused = false
		main.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	main = null


func _start_warrior() -> void:
	main = MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = "user://test_warrior_earthshatter/%d" % Time.get_ticks_usec()
	main.settings_path = ""
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(main)
	main.set_process(false)
	await tree.process_frame
	var config := Main.DEFAULT_RUN_CONFIG.merged(Main.NEW_RUN_OPTIONS, true)
	config["character"] = PlayerCharacters.WARRIOR
	check(main.start_run(42, config)["ok"], "warrior run starts")
	check_eq(main.player.get_active_skills().size(), 0, "all core skills start locked")
	check_eq(main.player.use_active_skill(ActiveSkillsScript.EARTHSHATTER_ID)["error"], "skill_locked",
		"unlocked only by its core")


func test_core_is_warrior_only_and_damage_scales_by_level() -> void:
	check(UpgradeCores.available(PlayerCharacters.WARRIOR, {}).has("earthshatter"), "Warrior can roll Earthshatter")
	check(not UpgradeCores.available(PlayerCharacters.RANGER, {}).has("earthshatter"), "Ranger cannot roll Earthshatter")
	check(UpgradeCores.available(PlayerCharacters.WARRIOR, {"earthshatter": 1}).has("focus"),
		"Focus is available after learning Earthshatter")
	check_eq(WarriorSkillsScript.earthshatter_cells(Vector2i(3, 4)).size(), 13, "two-cell diamond has 13 tiles")
	check(WarriorSkillsScript.earthshatter_cells(Vector2i.ZERO).has(Vector2i(2, 0)), "edge of area is included")
	check(not WarriorSkillsScript.earthshatter_cells(Vector2i.ZERO).has(Vector2i(2, 1)), "outside area is excluded")
	check_eq(WarriorSkillsScript.earthshatter_damage(18, 1), 27, "level one deals 150% damage")
	check_eq(WarriorSkillsScript.earthshatter_damage(18, 2), 34, "each later level adds 25% damage")
	check_eq(ActiveSkillsScript.skill_id_for_key(KEY_C, PlayerCharacters.WARRIOR), ActiveSkillsScript.EARTHSHATTER_ID, "C selects Earthshatter")
	check(not ActiveSkillsScript.is_skill_available_for_character(ActiveSkillsScript.EARTHSHATTER_ID,
		PlayerCharacters.RANGER), "skill schema rejects the Ranger")
	check(SfxLibrary.NAMES.has("earthshatter") and SfxLibrary.synthesize("earthshatter") != null,
		"Earthshatter has synthesized audio")


func test_skill_unlocked_by_core_hits_area_and_plays_feedback() -> void:
	await _start_warrior()
	var enemy_cell := Vector2i.ZERO
	var offsets: Array[Vector2i] = [
		Vector2i.RIGHT, Vector2i.LEFT, Vector2i.UP, Vector2i.DOWN,
		Vector2i(1, 1), Vector2i(-1, 1), Vector2i(1, -1), Vector2i(-1, -1),
	]
	for offset in offsets:
		var candidate := main.player.cell + offset
		if main.dungeon_grid.is_walkable(candidate):
			enemy_cell = candidate
			break
	check(enemy_cell != Vector2i.ZERO, "found a walkable cell near Warrior")
	var spawned := main.spawn_enemy(enemy_cell, 100)
	check(spawned["ok"], "enemy spawns inside the shockwave")
	var enemy: Enemy = spawned["enemy"]
	main.player._core_levels = {"earthshatter": 1}
	var skill := main.player.get_skill_definition(ActiveSkillsScript.EARTHSHATTER_ID)
	check_eq(skill["key"], "C", "HUD shows the skill key")
	check_eq(skill["cooldown_ticks"], 360, "base cooldown is measured in 60 Hz ticks")
	check_eq(main.player.get_active_skills().size(), 1, "Warrior sees the unlocked Earthshatter skill")
	var key_event := InputEventKey.new()
	key_event.keycode = KEY_C
	key_event.physical_keycode = KEY_C
	key_event.pressed = true
	main._unhandled_input(key_event)
	check_eq(main._skills_pressed_pending, [ActiveSkillsScript.EARTHSHATTER_ID], "C queues Earthshatter")
	main._skills_pressed_pending.clear()
	var result := main.player.use_active_skill(ActiveSkillsScript.EARTHSHATTER_ID)
	check(result["ok"], "Earthshatter activates")
	check_eq(enemy.get_current_hp(), 70, "enemy takes the level-one skill damage")
	check_eq(main.player.get_skill_cooldown_ticks_remaining(ActiveSkillsScript.EARTHSHATTER_ID), 360,
		"skill cooldown starts after activation")
	check(main.sound_manager.history.has("earthshatter"), "Earthshatter has a distinct SFX")
	var has_vfx := false
	for effect in main.get_tree().get_nodes_in_group("combat_vfx"):
		if effect.get_script() == CombatVfxScript and effect.get("effect_kind") == &"earthshatter":
			has_vfx = true
	check(has_vfx, "Earthshatter plays its shockwave VFX")


func test_every_enemy_inside_the_shockwave_takes_damage() -> void:
	await _start_warrior()
	main.player._core_levels = {"earthshatter": 1}
	var hit := 0
	for offset in WarriorSkillsScript.earthshatter_cells(Vector2i.ZERO):
		if offset == Vector2i.ZERO:
			continue
		var spawned := main.spawn_enemy(main.player.cell + offset, 100)
		if not spawned["ok"]:
			continue
		var enemy: Enemy = spawned["enemy"]
		main.player._skill_cooldown_ticks[ActiveSkillsScript.EARTHSHATTER_ID] = 0
		main.player._skill_charges[ActiveSkillsScript.EARTHSHATTER_ID] = 1
		var result := main.player.use_active_skill(ActiveSkillsScript.EARTHSHATTER_ID)
		if result["cells"].has(enemy.get_cell()):
			hit += 1
			check_eq(enemy.get_current_hp(), 70, "enemy at %s takes the skill damage" % offset)
		main._combat_targets_by_cell.erase(enemy.get_cell())
		enemy.free()
	check(hit > 4, "cells beyond the four neighbours were covered")
	check(not main.player._resolving_skill_aoe, "area flag is cleared after the skill")


func test_earthshatter_buff_reach_lifesteal_expiry_and_reset() -> void:
	await _start_warrior()
	main.player.set_fixed_tick_managed(true)
	main.player._core_levels = {"earthshatter": 1}
	main.player._current_hp = 100
	main.player.health_changed.emit(main.player._current_hp, main.player._max_hp)

	# Clear a corridor to the right so +1 reach and dash_slash are unambiguous.
	var origin := main.player.cell
	for dx in range(1, 5):
		main.dungeon_grid.set_cell_solid(origin + Vector2i(dx, 0), false)
	var far_enemy: Enemy = main.spawn_enemy(origin + Vector2i(2, 0), 200)["enemy"]
	far_enemy.process_mode = Node.PROCESS_MODE_INHERIT

	# Activate Earthshatter -> starts 3.0s buff.
	var cast_res := main.player.use_active_skill(ActiveSkillsScript.EARTHSHATTER_ID)
	check(cast_res["ok"], "Earthshatter casts cleanly")
	check(main.player.is_earthshatter_buff_active(), "buff is active right after casting Earthshatter")
	check(is_equal_approx(main.player.get_earthshatter_buff_remaining(), 3.0), "buff duration starts at 3.0s")

	# Lifesteal formula: 5% at lv1, +10% per level (15% lv2, 25% lv3).
	check(is_equal_approx(WarriorSkillsScript.earthshatter_lifesteal_ratio(1), 0.05), "lv1 lifesteal ratio is 5%")
	check(is_equal_approx(WarriorSkillsScript.earthshatter_lifesteal_ratio(2), 0.15), "lv2 lifesteal ratio is 15%")
	check(is_equal_approx(WarriorSkillsScript.earthshatter_lifesteal_ratio(3), 0.25), "lv3 lifesteal ratio is 25%")
	check_eq(WarriorSkillsScript.earthshatter_lifesteal_amount(20, 1), 1, "lv1 heals 1 HP on 20 dmg")
	check_eq(WarriorSkillsScript.earthshatter_lifesteal_amount(20, 2), 3, "lv2 heals 3 HP on 20 dmg")
	check_eq(WarriorSkillsScript.earthshatter_lifesteal_amount(20, 3), 5, "lv3 heals 5 HP on 20 dmg")

	# Normal swing (step 0) now reaches 2 tiles forward and heals 5% of 20 = 1 HP at lv1.
	var hp_before_swing := main.player.get_current_hp()
	main.player._attack_cooldown = 0.0
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	var swing_res := main.player.swing_melee()
	check(swing_res["ok"], "buffed melee swing succeeds")
	check(swing_res["cells"].has(origin + Vector2i(2, 0)), "buffed melee swing reaches +1 tile forward")
	check_eq(far_enemy.get_current_hp(), 150, "enemy takes Earthshatter (30) + buffed swing (20)")
	check_eq(main.player.get_current_hp(), hp_before_swing + 1, "melee hit heals 5% (1 HP) at lv1 while buff is active")
	var heal_nums := main.get_active_damage_numbers().filter(
		func(n: Node) -> bool: return n.get("text") == "+1" and n.get("color") == DamageNumber.HEAL_COLOR
	)
	check(not heal_nums.is_empty(), "healing spawns green +1 floating number with DamageNumber animation")

	# Buffed slash VFX is scaled slightly (~1.18x) while keeping steel/white look.
	var slash_scales: Array[float] = []
	for effect in main.get_tree().get_nodes_in_group("combat_vfx"):
		if effect.get_script() == CombatVfxScript and effect.get("effect_kind") == &"slash":
			slash_scales.append(float(effect.get("effect_scale")))
	check(slash_scales.any(func(s: float) -> bool: return s >= 1.15), "buffed slash VFX scales up for +1 reach")

	# Wall at distance 1 blocks +1 buffed reach.
	main.dungeon_grid.set_cell_solid(origin + Vector2i(1, 0), true)
	main.player._attack_cooldown = 0.0
	var blocked_swing := main.player.swing_melee()
	check(not blocked_swing["cells"].has(origin + Vector2i(2, 0)), "wall blocks buffed +1 reach")
	main.dungeon_grid.set_cell_solid(origin + Vector2i(1, 0), false)

	# dash_slash halves dash CD (24 ticks instead of 48), keeps invulnerability/damage, and heals (clamped to max_hp).
	main.player._current_hp = 159
	main.player._dash_cooldown_ticks_remaining = 0
	main.player._dash_active_ticks_remaining = 0
	check(main.player.step_tick(Main.FIXED_TICK_SECONDS, Vector2i.RIGHT, false, true)["dashed"], "buffed dash_slash succeeds")
	check_eq(main.player.get_dash_cooldown_ticks(), roundi(float(Player.DASH_COOLDOWN_TICKS) * 0.5), "buffed dash cooldown is halved")
	check(main.player.is_invulnerable(), "buffed dash keeps invulnerability effect")
	check_eq(main.player.get_current_hp(), main.player.get_max_hp(), "dash_slash lifesteal clamps to max_hp")

	# Level 2 lifesteal (15% of 20 = 3 HP).
	main.player._core_levels = {"earthshatter": 2}
	main.player._current_hp = 100
	main.player._attack_cooldown = 0.0
	main.player._combo_ticks_remaining = 0
	main.player.set_explicit_aim_vector(Vector2.LEFT)
	main.player.swing_melee()
	check_eq(main.player.get_current_hp(), 103, "lv2 melee hit heals 15% (3 HP)")

	# Core & skill descriptions mention buff effects.
	check(UpgradeCores.describe("earthshatter", 1).contains("5%"), "lv1 core unlock mentions 5% lifesteal")
	check(UpgradeCores.describe("earthshatter", 2).contains("15%"), "lv2 core description mentions 15% lifesteal")
	check(UpgradeCores.describe("earthshatter", 3).contains("25%"), "lv3 core description mentions 25% lifesteal")
	check(String(ActiveSkillsScript.get_definition(ActiveSkillsScript.EARTHSHATTER_ID)["description"]).contains("50%"),
		"skill description mentions 50% dash cooldown reduction")

	# Advance past 3.0s (180 ticks) -> buff expires cleanly.
	for _tick in 180:
		main.player.step_tick(Main.FIXED_TICK_SECONDS)
	check(not main.player.is_earthshatter_buff_active(), "buff expires after 3.0s of fixed ticks")
	check_eq(main.player.get_earthshatter_buff_remaining(), 0.0, "buff timer reaches 0.0")

	# After expiry: reach returns to normal, melee hit heals 0, dash CD returns to full 48 ticks.
	main.player._current_hp = 100
	var post_origin := main.player.cell
	var adj_enemy: Enemy = main.spawn_enemy(post_origin + Vector2i(1, 0), 200)["enemy"]
	adj_enemy.process_mode = Node.PROCESS_MODE_INHERIT
	main.player._attack_cooldown = 0.0
	main.player._combo_ticks_remaining = 0
	main.player.set_explicit_aim_vector(Vector2.RIGHT)
	var expired_swing := main.player.swing_melee()
	check(not expired_swing["cells"].has(post_origin + Vector2i(2, 0)), "normal reach restored after buff expiry")
	check_eq(main.player.get_current_hp(), 100, "no lifesteal after buff expiry")
	main.player._dash_cooldown_ticks_remaining = 0
	main.player._dash_active_ticks_remaining = 0
	check(main.player.step_tick(Main.FIXED_TICK_SECONDS, Vector2i.LEFT, false, true)["dashed"], "normal dash succeeds after expiry")
	check_eq(main.player.get_dash_cooldown_ticks(), Player.DASH_COOLDOWN_TICKS, "dash cooldown returns to full 48 ticks after expiry")

	# Buff resets on run reset and on death.
	main.player._earthshatter_buff_remaining = 2.5
	main.player.reset_hp()
	check(not main.player.is_earthshatter_buff_active(), "buff clears on reset_hp()")
	main.player._earthshatter_buff_remaining = 2.5
	main.player.take_damage(main.player.get_max_hp())
	check(not main.player.is_earthshatter_buff_active(), "buff clears on death")
	check_eq(main.player.get_earthshatter_buff_remaining(), 0.0, "buff timer resets to 0.0 on death")
