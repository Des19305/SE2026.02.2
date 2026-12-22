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
const DungeonGridScript := preload("res://scenes/dungeon/dungeon_grid.gd")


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
var grid
var player: Player
var inventory_manager
var equipment_manager
var hud
var hotbar


func before_each() -> void:
	item_database = ItemDatabaseScript.new()
	run_manager = RunManagerScript.new()
	grid = DungeonGridScript.new()
	player = PlayerScript.new()
	player.grid = grid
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
	potion.category = "Consumable"
	potion.item_type = "consumable"
	potion.tags = []
	potion.allowed_slot_types = []
	potion.slots_required = 0
	potion.stackable = true
	potion.max_stack = 5
	potion.effects = [{"type": "heal", "value": 35}]
	var reg_result: Dictionary = item_database.register_definition(potion)
	assert(reg_result["ok"], "Test potion registration failed")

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
	grid = null
	if is_instance_valid(run_manager):
		run_manager.free()


func test_skill_bar_renders_active_skills_with_icons_keys_and_tooltips() -> void:
	var skill_bar: Node = hud.get_skill_bar()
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
	var skill_bar: Node = hud.get_skill_bar()
	skill_bar._process(0.016)
	check_eq(skill_bar.get_skill_slot_count(), ActiveSkillsScript.SKILL_ORDER.size(), "warrior skill slots populated")

	var help_panel: Node = hud.get_help_panel()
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


func test_independent_simultaneous_cooldowns_per_slot() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var mock := DynamicMockPlayer.new()
	mock.skills = ActiveSkillsScript.all_definitions()
	mock.cooldowns[ActiveSkillsScript.FAN_SHOT_ID] = 3.5
	mock.cooldowns[ActiveSkillsScript.EXPLOSIVE_ARROW_ID] = 7.0

	var bar := SkillBarUIScene.instantiate()
	tree.root.add_child(bar)
	bar.setup(mock)

	var slot1: Dictionary = bar.get_skill_slot_state(0)
	var slot2: Dictionary = bar.get_skill_slot_state(1)
	check_eq(slot1["cooldown_text"], "3.5s", "slot 1 displays 3.5s independently")
	check_eq(slot2["cooldown_text"], "7.0s", "slot 2 displays 7.0s independently")
	check_eq(slot1["overlay_visible"], true, "slot 1 darkened on cooldown")
	check_eq(slot2["overlay_visible"], true, "slot 2 darkened on cooldown")

	# Slot 1 finishes while Slot 2 is still cooling down.
	mock.cooldowns[ActiveSkillsScript.FAN_SHOT_ID] = 0.0
	mock.cooldowns[ActiveSkillsScript.EXPLOSIVE_ARROW_ID] = 3.5
	bar.update_cooldowns()
	slot1 = bar.get_skill_slot_state(0)
	slot2 = bar.get_skill_slot_state(1)
	check_eq(slot1["overlay_visible"], false, "slot 1 returns to bright state when ready")
	check_eq(slot1["cooldown_text"], "", "slot 1 clears countdown when ready")
	check_eq(slot2["overlay_visible"], true, "slot 2 remains darkened")
	check_eq(slot2["cooldown_text"], "3.5s", "slot 2 continues counting down independently")

	bar.free()
	mock.free()


func test_localization_switches_skill_bar_tooltips_and_help_panel() -> void:
	var L10nScript := preload("res://scripts/localization/l10n.gd")
	var prev_locale := L10nScript.get_locale()
	var skill_bar: Node = hud.get_skill_bar()
	var help_panel: Node = hud.get_help_panel()
	var header_label := skill_bar.get_node("Panel/VBox/HeaderLabel") as Label
	var help_title := help_panel.get_node("Overlay/Center/Panel/VBox/HeaderRow/TitleLabel") as Label

	L10nScript.set_locale(L10nScript.LOCALE_EN, false)
	skill_bar._on_locale_changed(L10nScript.LOCALE_EN)
	help_panel._on_locale_changed(L10nScript.LOCALE_EN)
	check_eq(header_label.text, "Skills", "skill bar header translates to English")
	check_eq(help_title.text, "Skills & Items Guide", "help panel title translates to English")
	var en_slot: Dictionary = skill_bar.get_skill_slot_state(0)
	check(str(en_slot["tooltip"]).contains("Press [Q]"), "skill tooltip translates to English")

	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	skill_bar._on_locale_changed(L10nScript.LOCALE_VI)
	help_panel._on_locale_changed(L10nScript.LOCALE_VI)
	check_eq(header_label.text, "Kỹ năng", "skill bar header translates to Vietnamese")
	check_eq(help_title.text, "Hướng dẫn Kỹ năng & Vật phẩm", "help panel title translates to Vietnamese")

	L10nScript.set_locale(prev_locale, false)
