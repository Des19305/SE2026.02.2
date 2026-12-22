extends "res://tests/test_case.gd"

const HUDScene := preload("res://scenes/hud/hud.tscn")
const HotbarUIScene := preload("res://scenes/ui/hotbar_ui.tscn")
const SkillBarUIScene := preload("res://scenes/ui/skill_bar_ui.tscn")
const HudHelpPanelScene := preload("res://scenes/ui/hud_help_panel.tscn")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const ActiveSkillsScript := preload("res://scripts/combat/active_skills.gd")
const PlayerCharactersScript := preload("res://scripts/combat/player_characters.gd")


class DynamicMockPlayer extends Node:
	signal active_skills_changed()
	signal active_skill_triggered(skill_id: StringName, aim_vector: Vector2)

	var player_class: String = PlayerCharactersScript.RANGER
	var skills: Array[Dictionary] = []
	var cooldowns: Dictionary = {}

	func get_active_skills() -> Array[Dictionary]:
		var copy: Array[Dictionary] = []
		for s in skills:
			copy.append(s.duplicate())
		return copy

	func get_skill_cooldown_remaining(skill_id: Variant) -> float:
		return maxf(float(cooldowns.get(skill_id, 0.0)), 0.0)

	func get_skill_cooldown_ratio(skill_id: Variant) -> float:
		var rem := get_skill_cooldown_remaining(skill_id)
		return clampf(rem / 3.0, 0.0, 1.0)

	func is_skill_ready(skill_id: Variant) -> bool:
		return get_skill_cooldown_remaining(skill_id) <= 0.0


var item_database
var run_manager: Node
var player: Player
var inventory_manager
var equipment_manager
var hud
var hotbar


func before_each() -> void:
	item_database = ItemDatabaseScript.new()
	run_manager = RunManagerScript.new()
	player = PlayerScript.new()
	inventory_manager = InventoryManagerScript.new(item_database, run_manager)
	equipment_manager = EquipmentManagerScript.new(
		item_database,
		inventory_manager,
		run_manager,
		player
	)
	var potion := ItemDataScript.new()
	potion.id = "healing_potion"
	potion.name = "Healing Potion"
	potion.description = "Restores 35 HP"
	potion.item_type = "consumable"
	potion.stackable = true
	potion.max_stack = 5
	potion.effects = [{"type": "heal", "value": 35}]
	item_database.register_item(potion)

	var tree := Engine.get_main_loop() as SceneTree
	hud = HUDScene.instantiate()
	tree.root.add_child(hud)
	hud.setup(player, equipment_manager, inventory_manager, run_manager)

	hotbar = HotbarUIScene.instantiate()
	tree.root.add_child(hotbar)
	hotbar.setup(inventory_manager, item_database, player)
	hud.bind_hotbar_ui(hotbar)


func after_each() -> void:
	if is_instance_valid(hotbar):
		hotbar.free()
	if is_instance_valid(hud):
		hud.free()
	equipment_manager = null
	inventory_manager = null
	if is_instance_valid(player):
		player.free()
	if is_instance_valid(run_manager):
		run_manager.free()


func test_skill_bar_renders_active_skills_with_icons_keys_and_tooltips() -> void:
	var skill_bar := hud.get_skill_bar()
	check(skill_bar != null, "HUD contains SkillBarUI")
	check_eq(skill_bar.get_skill_slot_count(), ActiveSkillsScript.SKILL_ORDER.size(), "slot count matches active skills")

	var first: Dictionary = skill_bar.get_skill_slot_state(0)
	check_eq(first["id"], ActiveSkillsScript.FAN_SHOT_ID, "first slot is fan_shot")
	check_eq(first["key"], "Q", "first slot keybinding is Q")
	check(first["has_icon"], "first slot has icon texture")
	check(first["is_ready"], "first slot starts ready")
	check_eq(first["overlay_visible"], false, "ready slot has no cooldown overlay")
	check(not str(first["tooltip"]).is_empty(), "first slot has hover tooltip")

	var second: Dictionary = skill_bar.get_skill_slot_state(1)
	check_eq(second["id"], ActiveSkillsScript.EXPLOSIVE_ARROW_ID, "second slot is explosive_arrow")
	check_eq(second["key"], "E", "second slot keybinding is E")
	check(second["has_icon"], "second slot has icon texture")


func test_skill_bar_dynamically_grows_and_shrinks_slots() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mock := DynamicMockPlayer.new()
	var bar := SkillBarUIScene.instantiate()
	tree.root.add_child(bar)

	mock.skills = [ActiveSkillsScript.get_definition(ActiveSkillsScript.FAN_SHOT_ID)]
	bar.setup(mock)
	check_eq(bar.get_skill_slot_count(), 1, "1 skill creates 1 slot")

	mock.skills = ActiveSkillsScript.all_definitions()
	mock.active_skills_changed.emit()
	check_eq(bar.get_skill_slot_count(), 2, "2 skills expands to 2 slots")

	mock.skills = []
	mock.active_skills_changed.emit()
	check_eq(bar.get_skill_slot_count(), 0, "0 skills leaves no empty slots")
	check_eq(bar.visible, false, "empty skill bar hides cleanly")

	bar.free()
	mock.free()


func test_skill_bar_cooldown_visuals_reflect_owner_state() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mock := DynamicMockPlayer.new()
	mock.skills = [ActiveSkillsScript.get_definition(ActiveSkillsScript.FAN_SHOT_ID)]
	mock.cooldowns[ActiveSkillsScript.FAN_SHOT_ID] = 2.4

	var bar := SkillBarUIScene.instantiate()
	tree.root.add_child(bar)
	bar.setup(mock)

	var on_cd: Dictionary = bar.get_skill_slot_state(0)
	check_eq(on_cd["is_ready"], false, "slot reports not ready while on cooldown")
	check_eq(on_cd["overlay_visible"], true, "cooldown overlay visible while recharging")
	check_eq(on_cd["cooldown_text"], "2.4s", "cooldown text shows 1 decimal place")

	mock.cooldowns[ActiveSkillsScript.FAN_SHOT_ID] = 0.0
	bar.update_cooldowns()
	var ready_state: Dictionary = bar.get_skill_slot_state(0)
	check_eq(ready_state["is_ready"], true, "slot returns to ready when cooldown ends")
	check_eq(ready_state["overlay_visible"], false, "cooldown overlay hides when ready")
	check_eq(ready_state["cooldown_text"], "", "cooldown countdown clears when ready")

	bar.free()
	mock.free()


func test_character_switch_refreshes_skill_bar_and_help_panel() -> void:
	player.set_character(PlayerCharactersScript.WARRIOR)
	var skill_bar := hud.get_skill_bar()
	skill_bar._process(0.016)
	check_eq(skill_bar.get_skill_slot_count(), ActiveSkillsScript.SKILL_ORDER.size(), "warrior skill slots populated")

	var help_panel := hud.get_help_panel()
	help_panel.open_panel()
	check(help_panel.is_panel_open(), "help panel opens")
	check(help_panel.get_skill_entries().size() >= 2, "help panel lists active skills")
	check(help_panel.get_item_entries().size() >= 1, "help panel lists consumable items")
	help_panel.close_panel()
	check_eq(help_panel.is_panel_open(), false, "help panel closes")


func test_hotbar_item_tooltip_includes_usage_and_quantity() -> void:
	check(inventory_manager.add_item("healing_potion", 3), "add healing potions")
	check(hotbar.assign_item(0, "healing_potion")["ok"], "assign potion to slot 1")
	var btn := hotbar.get_node("Slots/Slot1Button") as Button
	check(btn.tooltip_text.contains("1"), "tooltip includes keybinding 1")
	check(btn.tooltip_text.contains("3"), "tooltip includes remaining quantity 3")
