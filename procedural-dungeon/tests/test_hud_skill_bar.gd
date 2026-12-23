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
	check_eq(skill_bar.get_skill_slot_count(), player.get_active_skills().size(), "slot count matches active skills")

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
	check_eq(bar.get_skill_slot_count(), ActiveSkillsScript.all_definitions().size(), "all skills expand to their own slots")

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
	var skill_bar: Node = hud.get_skill_bar()
	check_eq(skill_bar.get_skill_slot_count(), ActiveSkillsScript.definitions_for_character(PlayerCharactersScript.RANGER).size(),
		"ranger skill slots include arrow_rain")

	player.set_character(PlayerCharactersScript.WARRIOR)
	skill_bar._process(0.016)
	check_eq(skill_bar.get_skill_slot_count(), 2, "warrior skill slots exclude arrow_rain and locked earthshatter")
	check_eq(skill_bar.get_skill_slot_count(), player.get_active_skills().size(), "warrior skill slots populated")
	player.cores_enabled = true
	check(player.gain_core("fan_shot")["ok"], "Warrior unlocks Q")
	check(player.gain_core("explosive_arrow")["ok"], "Warrior unlocks E")
	check(player.gain_core("earthshatter")["ok"], "Warrior unlocks C")
	check_eq(skill_bar.get_skill_slot_count(), ActiveSkillsScript.definitions_for_character(PlayerCharactersScript.WARRIOR).size(),
		"warrior skill slots include unlocked earthshatter")
	check_eq(skill_bar.get_skill_slot_state(2)["id"], ActiveSkillsScript.EARTHSHATTER_ID, "third warrior slot is earthshatter")
	check_eq(skill_bar.get_skill_slot_state(2)["key"], "C", "third warrior slot uses C")

	var help_panel: Node = hud.get_help_panel()
	help_panel.open_panel()
	check(help_panel.is_panel_open(), "help panel opens")
	check_eq(help_panel.get_skill_entries().size(), 3, "help panel lists all unlocked Warrior skills")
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


func test_skill_localization_uses_translations_catalog_and_safe_fallback() -> void:
	var L10nScript := preload("res://scripts/localization/l10n.gd")
	var prev_locale := L10nScript.get_locale()
	var tree := Engine.get_main_loop() as SceneTree
	var mock := DynamicMockPlayer.new()
	mock.skills = [
		ActiveSkillsScript.get_definition(ActiveSkillsScript.FAN_SHOT_ID),
		ActiveSkillsScript.get_definition(ActiveSkillsScript.EXPLOSIVE_ARROW_ID),
		{
			"id": &"unknown_custom_skill",
			"name": "Custom Fallback Name",
			"description": "Custom fallback description.",
			"key": "F",
			"cooldown_seconds": 4.0,
		},
	]
	var bar := SkillBarUIScene.instantiate()
	var panel := HudHelpPanelScene.instantiate()
	tree.root.add_child(bar)
	tree.root.add_child(panel)

	L10nScript.set_locale(L10nScript.LOCALE_VI, false)
	bar.setup(mock)
	panel.setup(mock, inventory_manager, item_database)

	var fan_vi: Dictionary = bar.get_skill_slot_state(0)
	var exp_vi: Dictionary = bar.get_skill_slot_state(1)
	var unk_vi: Dictionary = bar.get_skill_slot_state(2)
	check_eq(fan_vi["name"], L10nScript.t("skill.fan_shot.name"), "fan_shot slot uses Vietnamese catalog name")
	check_eq(fan_vi["description"], L10nScript.t("skill.fan_shot.description"), "fan_shot slot uses Vietnamese catalog description")
	check_eq(exp_vi["name"], L10nScript.t("skill.explosive_arrow.name"), "explosive_arrow slot uses Vietnamese catalog name")
	check_eq(exp_vi["description"], L10nScript.t("skill.explosive_arrow.description"), "explosive_arrow slot uses Vietnamese catalog description")
	check_eq(unk_vi["name"], "Custom Fallback Name", "unknown skill falls back safely to def name")
	check_eq(unk_vi["description"], "Custom fallback description.", "unknown skill falls back safely to def description")

	var panel_vi: Array = panel.get_skill_entries()
	check_eq(panel_vi[0]["name"], L10nScript.t("skill.fan_shot.name"), "help panel fan_shot uses Vietnamese catalog name")
	check_eq(panel_vi[1]["name"], L10nScript.t("skill.explosive_arrow.name"), "help panel explosive_arrow uses Vietnamese catalog name")
	check_eq(panel_vi[2]["name"], "Custom Fallback Name", "help panel unknown skill falls back safely")

	L10nScript.set_locale(L10nScript.LOCALE_EN, false)
	bar._on_locale_changed(L10nScript.LOCALE_EN)
	panel._on_locale_changed(L10nScript.LOCALE_EN)

	var fan_en: Dictionary = bar.get_skill_slot_state(0)
	var exp_en: Dictionary = bar.get_skill_slot_state(1)
	check_eq(fan_en["name"], L10nScript.t("skill.fan_shot.name"), "fan_shot slot switches to English catalog name")
	check_eq(exp_en["name"], L10nScript.t("skill.explosive_arrow.name"), "explosive_arrow slot switches to English catalog name")
	var panel_en: Array = panel.get_skill_entries()
	check_eq(panel_en[0]["name"], L10nScript.t("skill.fan_shot.name"), "help panel fan_shot switches to English")
	check_eq(panel_en[1]["name"], L10nScript.t("skill.explosive_arrow.name"), "help panel explosive_arrow switches to English")

	L10nScript.set_locale(prev_locale, false)
	panel.free()
	bar.free()
	mock.free()


func test_help_panel_pauses_tree_and_preserves_existing_modal_pause() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var help_panel: Node = hud.get_help_panel()
	tree.paused = false

	help_panel.open_panel()
	check(help_panel.is_panel_open(), "help panel opens")
	check_eq(tree.paused, true, "opening help panel pauses SceneTree")
	check_eq(help_panel.process_mode, Node.PROCESS_MODE_ALWAYS, "help panel remains interactive while paused")

	help_panel.close_panel()
	check_eq(help_panel.is_panel_open(), false, "help panel closes")
	check_eq(tree.paused, false, "closing help panel unpauses SceneTree when previously unpaused")

	# If another modal already paused the tree, closing help panel must keep it paused.
	tree.paused = true
	help_panel.open_panel()
	check_eq(tree.paused, true, "tree stays paused while help panel opens on top of another modal")
	help_panel.close_panel()
	check_eq(tree.paused, true, "closing help panel preserves previous modal pause state")
	tree.paused = false


func test_help_panel_item_database_injection_and_fallback() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var custom_db = ItemDatabaseScript.new()
	var custom_potion := ItemDataScript.new()
	custom_potion.id = "custom_elixir"
	custom_potion.name = "Custom Elixir"
	custom_potion.description = "Restores 50 HP"
	custom_potion.category = "Consumable"
	custom_potion.item_type = "consumable"
	custom_potion.tags = []
	custom_potion.allowed_slot_types = []
	custom_potion.slots_required = 0
	custom_potion.stackable = true
	custom_potion.max_stack = 3
	custom_potion.effects = [{"type": "heal", "value": 50}]
	check(custom_db.register_definition(custom_potion)["ok"], "register custom consumable")

	var custom_inv = InventoryManagerScript.new(custom_db, run_manager)
	check_eq(custom_inv.get_item_database(), custom_db, "InventoryManager exposes read-only item database getter")

	# Setup via InventoryManager without explicit item_database parameter resolves real DB.
	var panel_from_inv := HudHelpPanelScene.instantiate()
	tree.root.add_child(panel_from_inv)
	panel_from_inv.setup(player, custom_inv)
	var entries_from_inv: Array = panel_from_inv.get_item_entries()
	var found_custom := false
	for e in entries_from_inv:
		if str(e.get("id", "")) == "custom_elixir":
			found_custom = true
	check(found_custom, "panel uses real database item instead of fallback list")
	panel_from_inv.free()

	# Setup with null/empty database falls back safely to FALLBACK_ITEM_IDS.
	var panel_fallback := HudHelpPanelScene.instantiate()
	tree.root.add_child(panel_fallback)
	panel_fallback.setup(player, null, null)
	var fallback_entries: Array = panel_fallback.get_item_entries()
	check_eq(fallback_entries.size(), panel_fallback.FALLBACK_ITEM_IDS.size(), "unavailable database falls back to FALLBACK_ITEM_IDS")
	panel_fallback.free()


func test_main_help_panel_esc_priority_input_blocking_and_toggle_click() -> void:
	var MainScene := preload("res://main.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate()
	tree.root.add_child(main)
	var start_res: Dictionary = main.start_run_with_seed(12901)
	check(bool(start_res.get("ok", false)), "main run starts cleanly")

	var help_panel: Node = main.hud.get_help_panel()
	check(help_panel != null, "main HUD exposes help panel")

	# 1. Opening Help Panel pauses gameplay and blocks skills, inventory, and pause menu.
	main._movement_pressed_pending = Vector2i.RIGHT
	main._attack_pressed_pending = true
	main._dash_pressed_pending = true
	main._melee_buffer_ticks = 3
	main._dash_buffer_ticks = 3
	main._queue_pending_skill(&"fan_shot")
	help_panel.open_panel()
	check_eq(main._movement_pressed_pending, Vector2i.ZERO, "opening Help clears pending movement")
	check(not main._attack_pressed_pending and not main._dash_pressed_pending, "opening Help clears attack and dash")
	check_eq(main._melee_buffer_ticks + main._dash_buffer_ticks, 0, "opening Help clears buffered actions")
	check(main._skills_pressed_pending.is_empty(), "opening Help clears pending skills")
	check(help_panel.is_panel_open(), "help panel opens in main")
	check_eq(tree.paused, true, "main SceneTree paused while help panel is open")
	check_eq(main.open_pause_menu(), false, "pause menu cannot open while help panel is open")
	check_eq(main.inventory_ui.open_inventory(), false, "inventory cannot open while help panel is open")
	check_eq(bool(main.hotbar_ui.can_use_checker.call()), false, "hotbar items blocked while help panel is open")

	# Skill hotkeys and F interact do not trigger while help panel is open.
	var q_event := InputEventKey.new()
	q_event.keycode = KEY_Q
	q_event.pressed = true
	main._unhandled_input(q_event)
	check(main._skills_pressed_pending.is_empty(), "skill hotkey Q does not queue skill while help panel is open")
	var movement_event := InputEventKey.new()
	movement_event.keycode = KEY_W
	movement_event.pressed = true
	main._unhandled_input(movement_event)
	var dash_event := InputEventMouseButton.new()
	dash_event.button_index = MOUSE_BUTTON_RIGHT
	dash_event.pressed = true
	main._unhandled_input(dash_event)
	check_eq(main._movement_pressed_pending, Vector2i.ZERO, "Help blocks movement input")
	check(not main._dash_pressed_pending, "Help blocks dash input")

	# 2. ESC closes Help Panel first without opening PauseMenu.
	main.handle_escape()
	check_eq(help_panel.is_panel_open(), false, "ESC closes help panel first")
	check_eq(main.pause_menu.is_pause_open(), false, "ESC does not simultaneously open pause menu")
	check_eq(tree.paused, false, "closing help panel resumes SceneTree")

	# 3. ESC still opens PauseMenu when Help Panel is closed.
	main.handle_escape()
	check_eq(main.pause_menu.is_pause_open(), true, "ESC opens pause menu when help panel is closed")
	main.close_pause_menu()
	check_eq(main.pause_menu.is_pause_open(), false, "pause menu closes cleanly")

	# 4. Left-clicking HelpToggleButton blocks gameplay attack.
	var toggle_btn := help_panel.get_node("HelpToggleButton") as Control
	var btn_center := toggle_btn.get_global_rect().get_center()
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = btn_center
	main._attack_blocked_until_release = false
	main._attack_pressed_pending = true
	main._input(click)
	check_eq(main._attack_blocked_until_release, true, "clicking HelpToggleButton blocks attack until release")
	check_eq(main._attack_pressed_pending, false, "clicking HelpToggleButton clears pending attack")

	tree.paused = false
	main.free()
