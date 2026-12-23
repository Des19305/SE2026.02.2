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
	check_eq(enemy.get_current_hp(), 73, "enemy takes the level-one skill damage")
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
			check_eq(enemy.get_current_hp(), 73, "enemy at %s takes the skill damage" % offset)
		main._combat_targets_by_cell.erase(enemy.get_cell())
		enemy.free()
	check(hit > 4, "cells beyond the four neighbours were covered")
	check(not main.player._resolving_skill_aoe, "area flag is cleared after the skill")
