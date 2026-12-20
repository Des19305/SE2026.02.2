extends "res://tests/test_case.gd"

const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const InventoryUIScene := preload("res://scenes/ui/inventory_ui.tscn")
const HUDScene := preload("res://scenes/hud/hud.tscn")

var item_database: ItemDatabase
var run_manager: Node
var inventory_manager: InventoryManager
var equipment_manager: EquipmentManager
var player: Player
var inventory_ui
var hud: HUD
var root_container: Node


func before_each() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	root_container = Node.new()
	tree.root.add_child(root_container)

	item_database = ItemDatabaseScript.new()
	run_manager = RunManagerScript.new()
	root_container.add_child(run_manager)

	player = PlayerScript.new()
	root_container.add_child(player)

	inventory_manager = InventoryManagerScript.new(item_database, run_manager)
	equipment_manager = EquipmentManagerScript.new(
		item_database,
		inventory_manager,
		run_manager,
		player
	)

	_register_items()

	inventory_ui = InventoryUIScene.instantiate()
	root_container.add_child(inventory_ui)
	inventory_ui.setup(inventory_manager, item_database, player, equipment_manager)

	hud = HUDScene.instantiate()
	root_container.add_child(hud)
	hud.setup(player, equipment_manager, inventory_manager, run_manager)

	await tree.process_frame
	await tree.process_frame


func after_each() -> void:
	if is_instance_valid(root_container):
		var tree := Engine.get_main_loop() as SceneTree
		root_container.queue_free()
		await tree.process_frame
	root_container = null
	inventory_ui = null
	hud = null
	equipment_manager = null
	inventory_manager = null
	player = null
	run_manager = null
	item_database = null


func _register_items() -> void:
	_register_item(
		"potion",
		"Healing Potion",
		"Restores health.",
		"Consumable",
		"consumable",
		[],
		0,
		[{"type": "heal", "value": 25}],
		true,
		3
	)
	_register_item(
		"sword",
		"Iron Sword",
		"A basic sword.",
		"Equipment",
		"equipment",
		["weapon"],
		1,
		[],
		false,
		1
	)
	_register_item(
		"dagger",
		"Steel Dagger",
		"A light sidearm.",
		"Equipment",
		"equipment",
		["weapon"],
		1,
		[],
		false,
		1
	)
	_register_item(
		"bow",
		"Hunter Bow",
		"A two-handed bow.",
		"Equipment",
		"equipment",
		["weapon"],
		2,
		[],
		false,
		1
	)
	_register_item(
		"vitality_helm",
		"Vitality Helm",
		"Increases Max HP.",
		"Equipment",
		"equipment",
		["helmet"],
		1,
		[{
			"type": "stat",
			"stat": "max_hp",
			"operation": "add",
			"value": 20,
			"hp_behavior": "increase_max_and_current",
		}],
		false,
		1
	)
	_register_item(
		"ring",
		"Silver Ring",
		"A simple accessory.",
		"Equipment",
		"equipment",
		["accessory"],
		1,
		[],
		false,
		1
	)


func _register_item(
	item_id: String,
	item_name: String,
	description: String,
	category: String,
	item_type: String,
	allowed_slot_types: Array[String],
	slots_required: int,
	effects: Array,
	is_stackable: bool,
	max_stack: int
) -> void:
	var definition: ItemData = ItemDataScript.new()
	definition.id = item_id
	definition.name = item_name
	definition.description = description
	definition.category = category
	definition.item_type = item_type
	definition.tags = []
	definition.allowed_slot_types = allowed_slot_types
	definition.slots_required = slots_required
	definition.effects = effects
	definition.stackable = is_stackable
	definition.max_stack = max_stack
	var result: Dictionary = item_database.register_definition(definition)
	assert(result["ok"], "test item registration failed: %s" % item_id)


func _get_slot_buttons() -> Array[Button]:
	var grid := inventory_ui.get_node(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer/EquipmentSlotsGrid"
	) as GridContainer
	var buttons: Array[Button] = []
	for child in grid.get_children():
		if child is Button:
			buttons.append(child)
	return buttons


func test_default_and_dynamic_slots_render_in_logical_order() -> void:
	var buttons := _get_slot_buttons()
	check_eq(buttons.size(), 7, "all 7 default equipment slots are rendered")
	var expected_order := [
		"weapon_1",
		"weapon_2",
		"helmet",
		"armor",
		"boots",
		"accessory_1",
		"accessory_2",
	]
	for i in range(expected_order.size()):
		check_eq(buttons[i].get_meta("slot_id"), expected_order[i], "slot %d renders in logical order" % i)

	var add_result: Dictionary = equipment_manager.add_slot("charm_1", "accessory")
	check_eq(add_result["ok"], true, "adding dynamic slot succeeds")

	buttons = _get_slot_buttons()
	check_eq(buttons.size(), 8, "equipment_slots_changed refreshes dynamic slot in UI")
	check_eq(
		buttons[7].get_meta("slot_id"),
		"charm_1",
		"dynamic slot appears after default slots"
	)


func test_inventory_layout_displays_default_equipment_without_overlap() -> void:
	var hotbar_scene := preload("res://scenes/ui/hotbar_ui.tscn")
	var hotbar = hotbar_scene.instantiate()
	root_container.add_child(hotbar)
	hotbar.setup(inventory_manager, item_database, player)

	check(inventory_ui.open_inventory(), "Inventory opens for layout verification")
	var tree := Engine.get_main_loop() as SceneTree
	await tree.process_frame

	var viewport_size: Vector2 = inventory_ui.get_viewport().get_visible_rect().size
	var margin: MarginContainer = inventory_ui.get_node("MarginContainer") as MarginContainer
	var item_scroll: ScrollContainer = inventory_ui.get_node(
		"MarginContainer/VBoxContainer/ScrollContainer"
	) as ScrollContainer
	var equipment_section: VBoxContainer = inventory_ui.get_node(
		"MarginContainer/VBoxContainer/EquipmentSection"
	) as VBoxContainer
	var equipment_scroll: ScrollContainer = inventory_ui.get_node(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer"
	) as ScrollContainer
	var grid: GridContainer = inventory_ui.get_node(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer/EquipmentSlotsGrid"
	) as GridContainer

	check_eq(grid.columns, 7, "Equipment fits in one square-slot row")
	check_eq(grid.get_child_count(), 7, "layout test starts with seven default equipment slots")
	check(margin.get_global_rect().get_center().distance_to(viewport_size * 0.5) < 50.0, "Inventory panel remains centered")
	check(margin.get_global_rect().size.y > 0.0, "Inventory has a usable panel height")
	check(item_scroll.get_global_rect().size.y >= 120.0, "Inventory item list has sufficient height")
	check(equipment_section.get_global_rect().size.y >= 56.0, "Equipment section reserves the square slot height")

	var equipment_scroll_rect := equipment_scroll.get_global_rect()
	var grid_rect := grid.get_global_rect()
	check(grid_rect.size.y <= equipment_scroll_rect.size.y, "four equipment rows fit within the equipment viewport")
	check(grid_rect.position.y >= equipment_scroll_rect.position.y - 0.5, "Equipment grid starts inside the equipment viewport")
	check(grid_rect.end.y <= equipment_scroll_rect.end.y + 0.5, "all Equipment rows end inside the equipment viewport")

	for child in grid.get_children():
		if child is Button:
			var slot_button: Button = child
			var slot_rect := slot_button.get_global_rect()
			check(slot_rect.position.y >= equipment_scroll_rect.position.y - 0.5, "Equipment slot stays inside viewport")
			check(slot_rect.end.y <= equipment_scroll_rect.end.y + 0.5, "Equipment slot is not clipped at the bottom")

	var hotbar_margin: HBoxContainer = hotbar.get_node("Slots") as HBoxContainer
	check(hotbar_margin.get_global_rect().end.y <= viewport_size.y, "Hotbar remains inside the viewport")
	var slots: HBoxContainer = hotbar.get_node("Slots") as HBoxContainer
	check_eq(slots.get_child_count(), 4, "layout test retains all four Hotbar slots")
	for child in slots.get_children():
		if child is Button:
			check(child.get_global_rect().end.y <= viewport_size.y, "Hotbar slot is fully visible")

	check(
		margin.get_global_rect().end.y <= hotbar_margin.get_global_rect().position.y,
		"Inventory panel does not overlap the Hotbar"
	)

	inventory_ui.close_inventory()


func test_equipment_slot_pressed_signals_select_without_recreating_buttons() -> void:
	var initial_buttons := _get_slot_buttons()
	check_eq(initial_buttons.size(), 7, "test starts with all 7 default slot buttons")

	var expected_slot_ids := [
		"weapon_1",
		"weapon_2",
		"helmet",
		"armor",
		"boots",
		"accessory_1",
		"accessory_2",
	]
	var initial_instance_ids: Array[int] = []
	for button in initial_buttons:
		initial_instance_ids.append(button.get_instance_id())

	for i in range(expected_slot_ids.size()):
		initial_buttons[i].emit_signal("pressed")
		check_eq(
			inventory_ui.get_selected_slot_id(),
			expected_slot_ids[i],
			"Button.pressed selects %s" % expected_slot_ids[i]
		)

		var current_buttons := _get_slot_buttons()
		check_eq(
			current_buttons.size(),
			7,
			"selection keeps all 7 slot buttons"
		)
		for j in range(current_buttons.size()):
			check_eq(
				current_buttons[j].get_instance_id(),
				initial_instance_ids[j],
				"selection does not recreate slot button %d" % j
			)
			check_eq(
				current_buttons[j].has_theme_stylebox_override("normal"),
				j == i,
				"only %s is pressed in toggle state" % expected_slot_ids[i]
			)


func test_equip_replace_unequip_updates_inventory_player_ui_and_hud() -> void:
	check(inventory_manager.add_item("vitality_helm", 1), "add vitality_helm")
	check(inventory_manager.add_item("sword", 1), "add sword")
	check(inventory_manager.add_item("dagger", 1), "add dagger")

	check(inventory_ui.select_item("vitality_helm"), "select vitality_helm")
	check(inventory_ui.select_slot("helmet"), "select helmet slot")
	var equip_helm: Dictionary = inventory_ui.equip_selected_item()
	check_eq(equip_helm["ok"], true, "equipping vitality_helm succeeds")
	check_eq(player.get_max_hp(), 120, "equipping updates Player Max HP")
	check_eq(player.get_current_hp(), 120, "equipping updates Player Current HP")
	check_eq(inventory_manager.get_item_count("vitality_helm"), 0, "equipped item removed from inventory")

	var hud_state: Dictionary = hud.get_display_state()
	check_eq(hud_state["max_hp"], 120, "HUD refreshes Max HP on equip")
	check_eq(hud_state["equipment"]["helmet"], "vitality_helm", "HUD refreshes equipment snapshot")

	check(inventory_ui.select_item("sword"), "select sword")
	check(inventory_ui.select_slot("weapon_1"), "select weapon_1")
	check_eq(inventory_ui.equip_selected_item()["ok"], true, "equip sword in weapon_1")

	check(inventory_ui.select_item("dagger"), "select dagger")
	check_eq(inventory_ui.equip_selected_item()["ok"], true, "replace sword with dagger in weapon_1")
	check_eq(inventory_manager.get_item_count("sword"), 1, "replaced sword returns to inventory")
	check_eq(inventory_manager.get_item_count("dagger"), 0, "dagger removed from inventory")

	var unequip_res: Dictionary = inventory_ui.unequip_selected_slot()
	check_eq(unequip_res["ok"], true, "unequip weapon_1 succeeds")
	check_eq(inventory_manager.get_item_count("dagger"), 1, "unequipped dagger returns to inventory")

	var ui_state: Dictionary = inventory_ui.get_display_state()
	check_eq(ui_state["equipment"]["helmet"], "vitality_helm", "helmet remains equipped")
	check_eq(ui_state["equipment"]["weapon_1"], "", "weapon_1 is empty after unequip")
	check_eq(ui_state["feedback_message"], "", "successful operations clear feedback")


func test_two_handed_bow_occupies_both_weapon_slots_and_unequips() -> void:
	check(inventory_manager.add_item("bow", 1), "add bow")
	check(inventory_ui.select_item("bow"), "select bow")
	check(inventory_ui.select_slot("weapon_1"), "select weapon_1")

	var res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(res["ok"], true, "equipping two-handed bow succeeds")

	var buttons := _get_slot_buttons()
	check_eq(buttons[0].get_meta("item_id"), "bow", "weapon_1 shows Hunter Bow")
	check_eq(buttons[1].get_meta("item_id"), "bow", "weapon_2 shows Hunter Bow")

	check(inventory_ui.select_slot("weapon_2"), "select weapon_2 to unequip bow")
	var unequip_res: Dictionary = inventory_ui.unequip_selected_slot()
	check_eq(unequip_res["ok"], true, "unequipping bow from weapon_2 succeeds")
	check_eq(inventory_manager.get_item_count("bow"), 1, "bow returns to inventory")
	buttons = _get_slot_buttons()
	check_eq(buttons[0].get_meta("item_id"), "", "weapon_1 cleared")
	check_eq(buttons[1].get_meta("item_id"), "", "weapon_2 cleared")


func test_failure_feedback_for_missing_selection_incompatible_slot_and_full_inventory() -> void:
	check(inventory_manager.add_item("sword", 1), "add sword")
	check(inventory_manager.add_item("potion", 1), "add potion")

	var no_item_res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(no_item_res["ok"], false, "equip without item fails")
	check_eq(no_item_res["error"], "no_item_selected", "reports no_item_selected")

	check(inventory_ui.select_item("sword"), "select sword")
	var no_slot_res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(no_slot_res["ok"], false, "equip without slot fails")
	check_eq(no_slot_res["error"], "no_slot_selected", "reports no_slot_selected")
	check_eq(
		inventory_ui.get_display_state()["feedback_message"],
		"Chọn ô trang bị trước.",
		"prompts user to select a slot"
	)

	check(inventory_ui.select_slot("helmet"), "select incompatible helmet slot")
	var incompat_res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(incompat_res["ok"], false, "incompatible slot rejected by EquipmentManager")
	check_eq(incompat_res["error"], "incompatible_slot", "reports incompatible_slot")
	check_eq(
		inventory_ui.get_display_state()["feedback_message"],
		"Trang bị không phù hợp với ô.",
		"shows incompatible slot feedback"
	)

	check(inventory_ui.select_item("potion"), "select consumable potion")
	check(inventory_ui.select_slot("weapon_1"), "select weapon_1")
	var not_equip_res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(not_equip_res["ok"], false, "non-equipment rejected")
	check_eq(not_equip_res["error"], "not_equipment", "reports not_equipment")

	# Equip ring, then fill all 12 inventory slots so unequip fails with inventory_full.
	check(inventory_manager.add_item("ring", 1), "add ring")
	check(inventory_ui.select_item("ring"), "select ring")
	check(inventory_ui.select_slot("accessory_1"), "select accessory_1")
	check_eq(inventory_ui.equip_selected_item()["ok"], true, "equip ring")

	# Currently 2 slots used (sword x1, potion x1). Add 10 more swords to reach 12/12.
	check(inventory_manager.add_item("sword", 10), "fill remaining 10 inventory slots")
	check_eq(inventory_manager.get_used_slots(), 12, "inventory is full at 12/12")

	var full_res: Dictionary = inventory_ui.unequip_selected_slot("accessory_1")
	check_eq(full_res["ok"], false, "unequip when inventory is full fails")
	check_eq(full_res["error"], "inventory_full", "reports inventory_full")
	check_eq(
		inventory_ui.get_display_state()["feedback_message"],
		"Túi đầy, không thể đổi hoặc tháo.",
		"shows inventory_full feedback"
	)
	check_eq(equipment_manager.get_equipment()["accessory_1"], "ring", "ring stays equipped")


func test_combat_lock_disables_buttons_and_enforces_equipment_manager_rejection() -> void:
	check(inventory_manager.add_item("sword", 1), "add sword")
	check(inventory_ui.select_item("sword"), "select sword")
	check(inventory_ui.select_slot("weapon_1"), "select weapon_1")

	var equip_button := inventory_ui.get_node(
		"MarginContainer/VBoxContainer/Actions/EquipButton"
	) as Button
	var unequip_button := inventory_ui.get_node(
		"MarginContainer/VBoxContainer/Actions/UnequipButton"
	) as Button
	var combat_label := inventory_ui.get_node(
		"MarginContainer/VBoxContainer/EquipmentSection/CombatLockLabel"
	) as Label

	check_eq(equip_button.disabled, false, "EquipButton enabled out of combat")
	check(not unequip_button.visible, "Empty slot cannot be unequipped")
	check_eq(combat_label.visible, false, "CombatLockLabel hidden out of combat")

	player.start_combat()
	check(not equip_button.visible and equip_button.disabled, "EquipButton locked in combat")
	check(not unequip_button.visible and unequip_button.disabled, "UnequipButton locked in combat")
	check_eq(combat_label.visible, true, "CombatLockLabel visible in combat")
	check_eq(combat_label.text, "Đang đánh · Khóa trang bị", "CombatLockLabel text")
	check_eq(inventory_ui.get_display_state()["in_combat"], true, "display state reports in_combat")

	var combat_res: Dictionary = inventory_ui.equip_selected_item()
	check_eq(combat_res["ok"], false, "programmatic equip during combat rejected by EquipmentManager")
	check_eq(combat_res["error"], "in_combat", "reports in_combat")
	check_eq(
		inventory_ui.get_display_state()["feedback_message"],
		"Đang đánh, không thể đổi trang bị.",
		"shows combat lock feedback"
	)

	player.end_combat()
	check_eq(equip_button.disabled, false, "EquipButton re-enabled after combat")
	check(not unequip_button.visible, "Empty slot still cannot be unequipped")
	check_eq(combat_label.visible, false, "CombatLockLabel hidden after combat")
	check_eq(inventory_ui.equip_selected_item()["ok"], true, "equip succeeds after combat ends")


func test_all_seven_equipment_slots_display_clean_labels_empty_and_occupied() -> void:
	_register_item(
		"iron_armor",
		"Iron Armor",
		"Sturdy chestplate.",
		"Equipment",
		"equipment",
		["armor"],
		1,
		[],
		false,
		1
	)
	_register_item(
		"leather_boots",
		"Leather Boots",
		"Light boots.",
		"Equipment",
		"equipment",
		["boots"],
		1,
		[],
		false,
		1
	)
	_register_item(
		"gold_ring",
		"Gold Ring",
		"A shiny accessory.",
		"Equipment",
		"equipment",
		["accessory"],
		1,
		[],
		false,
		1
	)

	var empty_buttons := _get_slot_buttons()
	var expected_empty := [
		"weapon_1",
		"weapon_2",
		"helmet",
		"armor",
		"boots",
		"accessory_1",
		"accessory_2",
	]
	check_eq(empty_buttons.size(), 7, "seven default slots rendered")
	for i in range(expected_empty.size()):
		check_eq(empty_buttons[i].get_meta("slot_id"), expected_empty[i], "empty slot %d shows clean label" % i)
		check(empty_buttons[i].text.is_empty() and empty_buttons[i].get_node("Picture").texture != null and empty_buttons[i].get_node("Picture").modulate.a < 1.0, "empty slot %d shows dim placeholder" % i)

	var equips := [
		["sword", "weapon_1"],
		["dagger", "weapon_2"],
		["vitality_helm", "helmet"],
		["iron_armor", "armor"],
		["leather_boots", "boots"],
		["ring", "accessory_1"],
		["gold_ring", "accessory_2"],
	]
	for pair in equips:
		var item_id: String = pair[0]
		var slot_id: String = pair[1]
		check(inventory_manager.add_item(item_id, 1), "add %s" % item_id)
		check(inventory_ui.select_item(item_id), "select %s" % item_id)
		check(inventory_ui.select_slot(slot_id), "select %s" % slot_id)
		check_eq(inventory_ui.equip_selected_item()["ok"], true, "equip %s into %s" % [item_id, slot_id])

	var occupied_buttons := _get_slot_buttons()
	var expected_occupied := [
		"sword",
		"dagger",
		"vitality_helm",
		"iron_armor",
		"leather_boots",
		"ring",
		"gold_ring",
	]
	for i in range(expected_occupied.size()):
		check_eq(occupied_buttons[i].get_meta("item_id"), expected_occupied[i], "occupied slot %d shows clean label" % i)
		check(occupied_buttons[i].text.is_empty() and occupied_buttons[i].get_node("Picture").texture != null and occupied_buttons[i].get_node("Picture").modulate.a == 1.0, "occupied slot %d shows full item image" % i)
		check_eq(
			occupied_buttons[i].name,
			"Slot_%s" % InventoryUI.DEFAULT_SLOT_ORDER[i],
			"slot %d preserves internal node name" % i
		)

