class_name InventoryUI
extends Control

signal selection_changed(item_id: String)
signal slot_selection_changed(slot_id: String)

const DEFAULT_SLOT_ORDER: Array[String] = [
	"weapon_1",
	"weapon_2",
	"helmet",
	"armor",
	"boots",
	"accessory_1",
	"accessory_2",
]
const SLOT_DISPLAY_NAMES := {
	"weapon_1": "Weapon 1",
	"weapon_2": "Weapon 2",
	"helmet": "Helmet",
	"armor": "Armor",
	"boots": "Boots",
	"accessory_1": "Accessory 1",
	"accessory_2": "Accessory 2",
}
const _EQUIPMENT_ERROR_MESSAGES := {
	"in_combat": "Cannot change equipment while in combat.",
	"incompatible_slot": "Item cannot be equipped in that slot.",
	"not_equipment": "Selected item is not equipment.",
	"inventory_full": "Inventory is full; cannot swap or unequip.",
	"item_not_owned": "Item is not in inventory.",
	"invalid_slot": "Invalid equipment slot.",
	"invalid_item": "Invalid item.",
	"slot_empty": "Selected equipment slot is already empty.",
}

var inventory_manager: InventoryManager
var equipment_manager: EquipmentManager
var item_database: ItemDatabase
var player: Player
var _selected_item_id: String = ""
var _selected_slot_id: String = ""
var _feedback_message: String = ""
var _wired := false
var _wired_equipment: EquipmentManager = null
var _wired_player: Player = null
var _inventory_open := false
var _paused_before_open := false
var _hotbar_ui
var _can_open_checker: Callable = Callable()


func set_can_open_checker(checker: Callable) -> void:
	_can_open_checker = checker


func setup(
	inventory_manager_instance: InventoryManager,
	item_database_instance: ItemDatabase,
	player_instance: Player = null,
	equipment_manager_instance: EquipmentManager = null
) -> void:
	if (
		inventory_manager_instance == null
		or item_database_instance == null
	):
		push_error("InventoryUI requires InventoryManager and ItemDatabase")
		return

	inventory_manager = inventory_manager_instance
	item_database = item_database_instance
	player = player_instance

	if not _wired:
		inventory_manager.inventory_changed.connect(_refresh_inventory)
		inventory_manager.item_used.connect(_refresh_after_item_use)
		_wired = true

	_connect_player_signals(player_instance)
	if equipment_manager_instance != null:
		set_equipment_manager(equipment_manager_instance)

	_refresh_inventory(inventory_manager.get_items())
	_refresh_equipment()
	_refresh_combat_state()


func set_equipment_manager(equipment_manager_instance: EquipmentManager) -> void:
	if is_instance_valid(_wired_equipment) and _wired_equipment != equipment_manager_instance:
		if _wired_equipment.equipment_changed.is_connected(_refresh_equipment):
			_wired_equipment.equipment_changed.disconnect(_refresh_equipment)
		if _wired_equipment.equipment_slots_changed.is_connected(_refresh_equipment):
			_wired_equipment.equipment_slots_changed.disconnect(_refresh_equipment)
		_wired_equipment = null

	equipment_manager = equipment_manager_instance
	if is_instance_valid(equipment_manager) and _wired_equipment != equipment_manager:
		equipment_manager.equipment_changed.connect(_refresh_equipment)
		equipment_manager.equipment_slots_changed.connect(_refresh_equipment)
		_wired_equipment = equipment_manager

	_refresh_equipment()
	_refresh_combat_state()


func _connect_player_signals(player_instance: Player) -> void:
	if is_instance_valid(_wired_player) and _wired_player != player_instance:
		if _wired_player.combat_state_changed.is_connected(_refresh_combat_state):
			_wired_player.combat_state_changed.disconnect(_refresh_combat_state)
		_wired_player = null

	if is_instance_valid(player_instance) and _wired_player != player_instance:
		player_instance.combat_state_changed.connect(_refresh_combat_state)
		_wired_player = player_instance


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED

	if is_instance_valid(inventory_manager) and is_instance_valid(item_database):
		_refresh_inventory(inventory_manager.get_items())

	var use_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/UseButton"
	)
	if use_button != null:
		use_button.pressed.connect(_on_use_pressed)

	var remove_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/RemoveButton"
	)
	if remove_button != null:
		remove_button.pressed.connect(_on_remove_pressed)

	var assign_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/AssignHotbarButton"
	)
	if assign_button != null:
		assign_button.pressed.connect(_on_assign_hotbar_pressed)

	var equip_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/EquipButton"
	)
	if equip_button != null:
		equip_button.pressed.connect(_on_equip_pressed)

	var unequip_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/UnequipButton"
	)
	if unequip_button != null:
		unequip_button.pressed.connect(_on_unequip_pressed)

	_refresh_equipment()
	_refresh_combat_state()
	_refresh_feedback()

	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(_inventory_open)

	if not _inventory_open:
		visible = false


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode != KEY_E:
		return

	if not _inventory_open and _can_open_checker.is_valid() and not bool(_can_open_checker.call()):
		get_viewport().set_input_as_handled()
		return

	get_viewport().set_input_as_handled()
	toggle_inventory()


func is_inventory_open() -> bool:
	return _inventory_open


func open_inventory() -> bool:
	if _inventory_open:
		return false
	if _can_open_checker.is_valid() and not bool(_can_open_checker.call()):
		return false

	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	_paused_before_open = get_tree().paused
	_inventory_open = true
	visible = true
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(true)
	get_tree().paused = true
	return true


func close_inventory() -> bool:
	if not _inventory_open:
		return false

	var should_flush := not _paused_before_open
	_inventory_open = false
	visible = false
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(false)
	get_tree().paused = _paused_before_open
	if should_flush and is_instance_valid(inventory_manager):
		inventory_manager.flush_deferred_effects(player)
	return true


func toggle_inventory() -> bool:
	if _inventory_open:
		close_inventory()
		return false

	open_inventory()
	return true


func _exit_tree() -> void:
	if _inventory_open:
		_inventory_open = false
		if is_instance_valid(_hotbar_ui):
			_hotbar_ui.set_inventory_pause_active(false)
		if is_instance_valid(get_tree()):
			get_tree().paused = _paused_before_open

	if not _wired:
		return

	if is_instance_valid(inventory_manager):
		if inventory_manager.inventory_changed.is_connected(_refresh_inventory):
			inventory_manager.inventory_changed.disconnect(_refresh_inventory)
		if inventory_manager.item_used.is_connected(_refresh_after_item_use):
			inventory_manager.item_used.disconnect(_refresh_after_item_use)

	if is_instance_valid(_wired_equipment):
		if _wired_equipment.equipment_changed.is_connected(_refresh_equipment):
			_wired_equipment.equipment_changed.disconnect(_refresh_equipment)
		if _wired_equipment.equipment_slots_changed.is_connected(_refresh_equipment):
			_wired_equipment.equipment_slots_changed.disconnect(_refresh_equipment)
		_wired_equipment = null

	if is_instance_valid(_wired_player):
		if _wired_player.combat_state_changed.is_connected(_refresh_combat_state):
			_wired_player.combat_state_changed.disconnect(_refresh_combat_state)
		_wired_player = null

	_wired = false


func select_item(item_id: String) -> bool:
	if inventory_manager == null:
		return false

	if inventory_manager.get_item_count(item_id) <= 0:
		return false

	_selected_item_id = item_id
	_set_feedback("")
	_refresh_details()
	selection_changed.emit(item_id)
	return true


func get_selected_item_id() -> String:
	return _selected_item_id


func select_slot(slot_id: String) -> bool:
	if not is_instance_valid(equipment_manager) or not equipment_manager.has_slot(slot_id):
		return false

	_selected_slot_id = slot_id
	_set_feedback("")
	_refresh_equipment_selection()
	slot_selection_changed.emit(slot_id)
	return true


func get_selected_slot_id() -> String:
	return _selected_slot_id


func use_selected_item(target_player: Node) -> Dictionary:
	if inventory_manager == null:
		return {
			"ok": false,
			"error": "inventory_unavailable",
			"item_id": _selected_item_id,
			"consumed": false,
		}

	if _selected_item_id == "":
		return {
			"ok": false,
			"error": "no_item_selected",
			"item_id": "",
			"consumed": false,
		}

	if _inventory_open:
		return inventory_manager.queue_consumable_use(_selected_item_id, target_player)

	return inventory_manager.use_item(_selected_item_id, target_player)


func remove_selected_item(amount: int = 1) -> Dictionary:
	if inventory_manager == null:
		return {
			"ok": false,
			"error": "inventory_unavailable",
			"item_id": _selected_item_id,
			"removed": false,
		}

	if _selected_item_id == "":
		return {
			"ok": false,
			"error": "no_item_selected",
			"item_id": "",
			"removed": false,
		}

	var success := inventory_manager.remove_item(_selected_item_id, amount)
	return {
		"ok": success,
		"error": "" if success else "remove_failed",
		"item_id": _selected_item_id,
		"removed": success,
	}


func assign_selected_item_to_hotbar(slot_index: int) -> Dictionary:
	if not is_instance_valid(_hotbar_ui):
		return {
			"ok": false,
			"error": "hotbar_unavailable",
			"item_id": _selected_item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	if _selected_item_id == "":
		return {
			"ok": false,
			"error": "no_item_selected",
			"item_id": "",
			"slot_index": slot_index,
			"assigned": false,
		}

	return _hotbar_ui.assign_item(slot_index, _selected_item_id)


func equip_selected_item(slot_id: String = "") -> Dictionary:
	var target_slot: String = slot_id if slot_id != "" else _selected_slot_id
	if not is_instance_valid(equipment_manager):
		_set_feedback("Equipment system unavailable.")
		return {
			"ok": false,
			"error": "equipment_unavailable",
		}
	if _selected_item_id == "":
		_set_feedback("Select an item to equip.")
		return {
			"ok": false,
			"error": "no_item_selected",
		}
	if target_slot == "":
		_set_feedback("Select an equipment slot first.")
		return {
			"ok": false,
			"error": "no_slot_selected",
		}

	var result: Dictionary = equipment_manager.equip_item(_selected_item_id, target_slot)
	if result.get("ok", false):
		_set_feedback("")
	else:
		_set_feedback(_format_equipment_error(str(result.get("error", ""))))
	return result


func unequip_selected_slot(slot_id: String = "") -> Dictionary:
	var target_slot: String = slot_id if slot_id != "" else _selected_slot_id
	if not is_instance_valid(equipment_manager):
		_set_feedback("Equipment system unavailable.")
		return {
			"ok": false,
			"error": "equipment_unavailable",
		}
	if target_slot == "":
		_set_feedback("Select an equipment slot first.")
		return {
			"ok": false,
			"error": "no_slot_selected",
		}

	var result: Dictionary = equipment_manager.unequip_item(target_slot)
	if result.get("ok", false):
		_set_feedback("")
	else:
		_set_feedback(_format_equipment_error(str(result.get("error", ""))))
	return result


func _on_use_pressed() -> void:
	if is_instance_valid(player):
		use_selected_item(player)


func _on_remove_pressed() -> void:
	remove_selected_item(1)


func _on_assign_hotbar_pressed() -> void:
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.assign_selected_item(_selected_item_id)


func _on_equip_pressed() -> void:
	equip_selected_item()


func _on_unequip_pressed() -> void:
	unequip_selected_slot()


func set_hotbar_ui(hotbar_ui) -> void:
	_hotbar_ui = hotbar_ui
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(_inventory_open)


func get_display_state() -> Dictionary:
	var items: Array = []
	if is_instance_valid(inventory_manager):
		items = inventory_manager.get_items()

	var used_slots := 0
	var max_slots := 0
	var selected_name := ""
	var selected_description := ""
	var selected_quantity := 0

	if is_instance_valid(inventory_manager):
		used_slots = inventory_manager.get_used_slots()
		max_slots = inventory_manager.get_max_slots()

	if is_instance_valid(item_database) and _selected_item_id != "":
		var lookup: Dictionary = item_database.get_item_definition(_selected_item_id)
		if lookup["ok"]:
			var definition: ItemData = lookup["definition"]
			selected_name = definition.name if definition.name != "" else _selected_item_id
			selected_description = definition.description
			selected_quantity = inventory_manager.get_item_count(_selected_item_id)

	var equipment_snapshot: Dictionary = {}
	if is_instance_valid(equipment_manager):
		equipment_snapshot = equipment_manager.get_equipment().duplicate()

	return {
		"items": items,
		"used_slots": used_slots,
		"max_slots": max_slots,
		"selected_item_id": _selected_item_id,
		"selected_name": selected_name,
		"selected_description": selected_description,
		"selected_quantity": selected_quantity,
		"empty": items.is_empty(),
		"equipment": equipment_snapshot,
		"selected_slot_id": _selected_slot_id,
		"in_combat": is_instance_valid(player) and player.is_in_combat(),
		"feedback_message": _feedback_message,
	}


func _refresh_after_item_use(_item_id: String, _result: Dictionary) -> void:
	_refresh_details()


func _refresh_inventory(items: Array) -> void:
	if not is_instance_valid(inventory_manager):
		return

	var capacity_label := get_node_or_null("MarginContainer/VBoxContainer/CapacityLabel")
	if capacity_label != null:
		capacity_label.text = "Capacity: %d / %d" % [
			inventory_manager.get_used_slots(),
			inventory_manager.get_max_slots(),
		]

	var empty_label := get_node_or_null(
		"MarginContainer/VBoxContainer/EmptyLabel"
	)
	if empty_label != null:
		empty_label.visible = items.is_empty()

	var item_grid := get_node_or_null(
		"MarginContainer/VBoxContainer/ScrollContainer/ItemGrid"
	)
	if item_grid != null:
		for child in item_grid.get_children():
			child.free()

		for entry in items:
			var item_id: String = entry["item_id"]
			var amount: int = entry["amount"]
			var display_name := _resolve_item_name(item_id)

			var button := Button.new()
			button.theme_type_variation = &"PixelItemSlotButton"
			button.text = "%s x%d" % [display_name, amount]
			button.custom_minimum_size = Vector2(120, 48)
			button.pressed.connect(func() -> void: select_item(item_id))
			item_grid.add_child(button)

	if _selected_item_id != "" and inventory_manager.get_item_count(_selected_item_id) <= 0:
		_selected_item_id = ""

	_refresh_details()


func _refresh_details() -> void:
	var name_label := get_node_or_null(
		"MarginContainer/VBoxContainer/DetailsNameLabel"
	)
	var description_label := get_node_or_null(
		"MarginContainer/VBoxContainer/DetailsDescriptionLabel"
	)
	var quantity_label := get_node_or_null(
		"MarginContainer/VBoxContainer/DetailsQuantityLabel"
	)

	if _selected_item_id == "":
		if name_label != null:
			name_label.text = "No item selected"
		if description_label != null:
			description_label.text = ""
		if quantity_label != null:
			quantity_label.text = ""
		return

	if not is_instance_valid(item_database):
		return

	var lookup: Dictionary = item_database.get_item_definition(_selected_item_id)
	if not lookup["ok"]:
		if name_label != null:
			name_label.text = _selected_item_id
		if description_label != null:
			description_label.text = ""
		if quantity_label != null:
			quantity_label.text = ""
		return

	var definition: ItemData = lookup["definition"]
	if name_label != null:
		name_label.text = definition.name if definition.name != "" else _selected_item_id
	if description_label != null:
		description_label.text = definition.description
	if quantity_label != null:
		quantity_label.text = "Quantity: %d" % inventory_manager.get_item_count(
			_selected_item_id
		)


func _refresh_equipment() -> void:
	var equipment_section := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection"
	)
	var slots_grid := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer/EquipmentSlotsGrid"
	)
	if not is_instance_valid(equipment_manager):
		if equipment_section != null:
			equipment_section.visible = false
		if slots_grid != null:
			for child in slots_grid.get_children():
				child.free()
		return

	if equipment_section != null:
		equipment_section.visible = true

	var equipment: Dictionary = equipment_manager.get_equipment()
	if _selected_slot_id != "" and not equipment.has(_selected_slot_id):
		_selected_slot_id = ""

	if slots_grid == null:
		return

	for child in slots_grid.get_children():
		child.free()

	for slot_id in _get_ordered_slot_ids(equipment):
		var item_id: String = equipment[slot_id]
		var item_label := "Empty" if item_id == "" else _resolve_item_name(item_id)
		var slot_label := format_slot_display_name(slot_id)
		var button := Button.new()
		button.name = "Slot_%s" % slot_id
		button.theme_type_variation = &"PixelItemSlotButton"
		button.text = "%s: %s" % [slot_label, item_label]
		button.custom_minimum_size = Vector2(220, 36)
		button.toggle_mode = true
		button.button_pressed = (slot_id == _selected_slot_id)
		button.set_meta("slot_id", slot_id)
		button.pressed.connect(_on_equipment_slot_pressed.bind(slot_id))
		slots_grid.add_child(button)


func _on_equipment_slot_pressed(slot_id: String) -> void:
	select_slot(slot_id)


func _refresh_equipment_selection() -> void:
	var slots_grid := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer/EquipmentSlotsGrid"
	)
	if slots_grid == null:
		return

	for child in slots_grid.get_children():
		if child is Button:
			var button := child as Button
			button.button_pressed = (
				button.get_meta("slot_id", "") == _selected_slot_id
			)


func _refresh_combat_state(_is_in_combat: bool = false) -> void:
	var in_combat := is_instance_valid(player) and player.is_in_combat()
	var combat_label := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection/CombatLockLabel"
	)
	if combat_label != null:
		combat_label.visible = in_combat
		combat_label.text = "In Combat — Equipment Locked"

	var equip_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/EquipButton"
	) as Button
	if equip_button != null:
		equip_button.disabled = in_combat

	var unequip_button := get_node_or_null(
		"MarginContainer/VBoxContainer/Actions/UnequipButton"
	) as Button
	if unequip_button != null:
		unequip_button.disabled = in_combat


func _set_feedback(message: String) -> void:
	_feedback_message = message
	_refresh_feedback()


func _refresh_feedback() -> void:
	var feedback_label := get_node_or_null(
		"MarginContainer/VBoxContainer/FeedbackLabel"
	)
	if feedback_label != null:
		feedback_label.text = _feedback_message
		feedback_label.visible = not _feedback_message.is_empty()


func _format_equipment_error(error_code: String) -> String:
	if _EQUIPMENT_ERROR_MESSAGES.has(error_code):
		return _EQUIPMENT_ERROR_MESSAGES[error_code]
	if error_code.is_empty():
		return "Equipment action failed."
	return "Equipment action failed: %s" % error_code


func _get_ordered_slot_ids(equipment_snapshot: Dictionary) -> Array[String]:
	var ordered: Array[String] = []
	for slot_id in DEFAULT_SLOT_ORDER:
		if equipment_snapshot.has(slot_id):
			ordered.append(slot_id)

	var dynamic_slots: Array[String] = []
	for slot_id in equipment_snapshot.keys():
		if not DEFAULT_SLOT_ORDER.has(slot_id):
			dynamic_slots.append(str(slot_id))
	dynamic_slots.sort()
	ordered.append_array(dynamic_slots)
	return ordered


static func format_slot_display_name(slot_id: String) -> String:
	if SLOT_DISPLAY_NAMES.has(slot_id):
		return SLOT_DISPLAY_NAMES[slot_id]
	return slot_id.capitalize()


func _resolve_item_name(item_id: String) -> String:
	if is_instance_valid(item_database):
		var lookup: Dictionary = item_database.get_item_definition(item_id)
		if lookup["ok"]:
			var definition: ItemData = lookup["definition"]
			if definition.name != "":
				return definition.name
	return item_id
