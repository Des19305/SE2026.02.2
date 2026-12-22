class_name InventoryUI
extends Control

signal selection_changed(item_id: String)
signal slot_selection_changed(slot_id: String)

const SlotButton := preload("res://scripts/ui/item_slot_button.gd")
const Icons := preload("res://scripts/ui/hud_icons.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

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
	"weapon_1": "Vũ khí 1",
	"weapon_2": "Vũ khí 2",
	"helmet": "Mũ",
	"armor": "Giáp",
	"boots": "Giày",
	"accessory_1": "Trang sức 1",
	"accessory_2": "Trang sức 2",
}
const _EQUIPMENT_ERROR_MESSAGES := {
	"in_combat": "Đang đánh, không thể đổi trang bị.",
	"incompatible_slot": "Trang bị không phù hợp với ô.",
	"not_equipment": "Món đã chọn không phải trang bị.",
	"inventory_full": "Túi đầy, không thể đổi hoặc tháo.",
	"item_not_owned": "Món này không có trong túi.",
	"invalid_slot": "Ô trang bị không hợp lệ.",
	"invalid_item": "Vật phẩm không hợp lệ.",
	"slot_empty": "Ô trang bị đang trống.",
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
var _equipment_focused := false
var _equipment_shown := true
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

	L10nScript.connect_locale_changed(_on_locale_changed)
	_refresh_localized_buttons()
	_refresh_equipment()
	_refresh_combat_state()
	_refresh_feedback()

	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(_inventory_open)

	if not _inventory_open:
		visible = false


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_localized_buttons()
	if is_instance_valid(inventory_manager):
		_refresh_inventory(inventory_manager.get_items())
	_refresh_equipment()


func _refresh_localized_buttons() -> void:
	var button_keys := {
		"MarginContainer/VBoxContainer/Actions/UseButton": "inventory.use",
		"MarginContainer/VBoxContainer/Actions/RemoveButton": "inventory.remove",
		"MarginContainer/VBoxContainer/Actions/AssignHotbarButton": "inventory.assign_hotbar",
		"MarginContainer/VBoxContainer/Actions/EquipButton": "inventory.equip",
		"MarginContainer/VBoxContainer/Actions/UnequipButton": "inventory.unequip",
	}
	for path in button_keys:
		var btn := get_node_or_null(path) as Button
		if btn != null:
			btn.text = L10nScript.t(button_keys[path])
	var title_label := get_node_or_null("MarginContainer/VBoxContainer/TitleLabel") as Label
	if title_label != null:
		title_label.text = L10nScript.t("inventory.title")
	var eq_label := get_node_or_null("MarginContainer/VBoxContainer/EquipmentHeaderLabel") as Label
	if eq_label != null:
		eq_label.text = L10nScript.t("inventory.equipment_header")


func _input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if _inventory_open and key_event.keycode in [KEY_ENTER, KEY_KP_ENTER] and not (get_viewport().gui_get_focus_owner() in $MarginContainer/VBoxContainer/Actions.get_children()):
		get_viewport().set_input_as_handled()
		_activate_selection()
		return
	if _inventory_open and key_event.keycode == KEY_ESCAPE:
		get_viewport().set_input_as_handled()
		close_inventory()
		return
	if key_event.keycode != KEY_R:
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
	_refresh_details()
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
	_equipment_focused = false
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
	_equipment_focused = true
	_set_feedback("")
	_refresh_equipment_selection()
	_refresh_details()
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
		_set_feedback("Không có hệ thống trang bị.")
		return {
			"ok": false,
			"error": "equipment_unavailable",
		}
	if _selected_item_id == "":
		_set_feedback("Chọn món để mặc.")
		return {
			"ok": false,
			"error": "no_item_selected",
		}
	if target_slot == "":
		_set_feedback("Chọn ô trang bị trước.")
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
		_set_feedback("Không có hệ thống trang bị.")
		return {
			"ok": false,
			"error": "equipment_unavailable",
		}
	if target_slot == "":
		_set_feedback("Chọn ô trang bị trước.")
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
		var result := use_selected_item(player)
		if not result["ok"]:
			_set_feedback("Máu đang đầy." if result["error"] == "hp_full" else "Không thể dùng.")


func _on_remove_pressed() -> void:
	remove_selected_item(1)


func _on_assign_hotbar_pressed() -> void:
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.assign_selected_item(_selected_item_id)


func _on_equip_pressed() -> void:
	var target := _equipment_target()
	if not target.is_empty():
		equip_selected_item(target)


func _on_unequip_pressed() -> void:
	unequip_selected_slot()


func set_hotbar_ui(hotbar_ui) -> void:
	_hotbar_ui = hotbar_ui
	if is_instance_valid(_hotbar_ui):
		_hotbar_ui.set_inventory_pause_active(_inventory_open)
		_hotbar_ui.slot_selected.connect(func(_index: int): _refresh_details())
		_refresh_details()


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


func _refresh_after_item_use(_item_id: String, result: Dictionary) -> void:
	_refresh_details()
	if _inventory_open and result["error"] == "close_inventory":
		_set_feedback("Đóng túi để ném bình nổ.")


func _refresh_inventory(items: Array) -> void:
	if not is_instance_valid(inventory_manager):
		return
	$MarginContainer/VBoxContainer/CapacityLabel.text = "%d / %d" % [
		inventory_manager.get_used_slots(), inventory_manager.get_max_slots()]
	var grid := $MarginContainer/VBoxContainer/ScrollContainer/ItemGrid
	for child in grid.get_children():
		grid.remove_child(child)
		child.queue_free()
	for index in inventory_manager.get_max_slots():
		var button := SlotButton.new()
		button.custom_minimum_size = Vector2(64, 64)
		grid.add_child(button)
		if index >= items.size():
			button.disabled = true
			button.tooltip_text = L10nScript.t("inventory.empty_slot_tooltip")
			continue
		var entry: Dictionary = items[index]
		var id: String = entry["item_id"]
		var definition: ItemData = item_database.get_item_definition(id)["definition"]
		button.set_meta("item_id", id)
		button.display(id, definition, entry["amount"])
		button.pressed.connect(func(): select_item(id))
		button.focus_entered.connect(func(): select_item(id))
		button.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed and event.double_click:
				button.accept_event()
				select_item(id)
				_activate_selection()
		)
	if _selected_item_id != "" and inventory_manager.get_item_count(_selected_item_id) <= 0:
		_selected_item_id = ""
	_refresh_details()


func _selected_definition() -> ItemData:
	if item_database == null or _selected_item_id.is_empty():
		return null
	return item_database.get_item_definition(_selected_item_id).get("definition")


func _equipment_target() -> String:
	var definition := _selected_definition()
	if definition == null or definition.item_type != "equipment" or not is_instance_valid(equipment_manager):
		return ""
	var equipment := equipment_manager.get_equipment()
	if equipment_manager.has_slot(_selected_slot_id) and definition.allowed_slot_types.has(equipment_manager.get_slot_type(_selected_slot_id)):
		return _selected_slot_id
	var fallback := ""
	for slot in _get_ordered_slot_ids(equipment):
		if definition.allowed_slot_types.has(equipment_manager.get_slot_type(slot)):
			if equipment[slot].is_empty():
				return slot
			if fallback.is_empty():
				fallback = slot
	return fallback


func _activate_selection() -> void:
	var actions := $MarginContainer/VBoxContainer/Actions
	if actions.get_node("UseButton").visible:
		_on_use_pressed()
	elif actions.get_node("UnequipButton").visible:
		_on_unequip_pressed()
	elif actions.get_node("EquipButton").visible:
		_on_equip_pressed()


func _refresh_details() -> void:
	if not is_node_ready():
		return
	var box := $MarginContainer/VBoxContainer
	var definition := _selected_definition()
	var equipment := equipment_manager.get_equipment() if is_instance_valid(equipment_manager) else {}
	var equipped_id: String = equipment.get(_selected_slot_id, "")
	var id := _selected_item_id
	var shown_definition := definition
	if _equipment_focused and is_instance_valid(equipment_manager):
		id = equipped_id if not equipped_id.is_empty() else equipment_manager.get_slot_type(_selected_slot_id)
		shown_definition = item_database.get_item_definition(equipped_id).get("definition")
	var info := Icons.item_info(id, shown_definition) if not id.is_empty() else ["", "", ""]
	box.get_node("DetailsNameLabel").text = info[0]
	box.get_node("DetailsDescriptionLabel").text = info[1]
	box.get_node("DetailsQuantityLabel").text = str(inventory_manager.get_item_count(_selected_item_id)) if definition != null else ""
	for button in box.get_node("ScrollContainer/ItemGrid").get_children():
		button.set_selected(not _equipment_focused and button.get_meta("item_id", "") == _selected_item_id and definition != null)
	var actions := box.get_node("Actions")
	var in_combat := is_instance_valid(player) and player.is_in_combat()
	var effect := definition.consumable_effect() if definition != null else {"ok": false}
	var consumable: bool = effect["ok"]
	var usable := consumable and is_instance_valid(player)
	if usable:
		var kind: String = effect["effect"]["type"]
		usable = not (_inventory_open and kind == "explosion") and not (kind == "heal" and player.get_current_hp() >= player.get_max_hp())
	actions.get_node("UseButton").visible = usable and not _equipment_focused
	actions.get_node("RemoveButton").visible = definition != null and not _equipment_focused
	actions.get_node("AssignHotbarButton").visible = consumable and is_instance_valid(_hotbar_ui) and not _equipment_focused
	if is_instance_valid(_hotbar_ui):
		actions.get_node("AssignHotbarButton").text = L10nScript.t("inventory.assign_slot", [_hotbar_ui.get_selected_slot_index() + 1])
		actions.get_node("AssignHotbarButton").tooltip_text = L10nScript.t("inventory.assign_tooltip")
	actions.get_node("EquipButton").visible = not in_combat and not _equipment_target().is_empty()
	actions.get_node("UnequipButton").visible = not in_combat and _equipment_focused and not equipped_id.is_empty() and inventory_manager.preflight_transfer_batch({}, {equipped_id: 1})["ok"]


## Runs without gear hide the slots, the bag then only holds flasks.
func set_equipment_shown(shown: bool) -> void:
	_equipment_shown = shown
	if not shown:
		_selected_slot_id = ""
		_equipment_focused = false
	_refresh_equipment()


func _refresh_equipment() -> void:
	var equipment_section := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection"
	)
	var slots_grid := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection/EquipmentScrollContainer/EquipmentSlotsGrid"
	)
	if not is_instance_valid(equipment_manager) or not _equipment_shown:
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
		slots_grid.remove_child(child)
		child.queue_free()

	for slot_id in _get_ordered_slot_ids(equipment):
		var id: String = equipment[slot_id]
		var slot_type := equipment_manager.get_slot_type(slot_id)
		var button := SlotButton.new()
		button.name = "Slot_%s" % slot_id
		button.set_meta("slot_id", slot_id)
		button.set_meta("item_id", id)
		slots_grid.add_child(button)
		button.display(slot_type if id.is_empty() else id, item_database.get_item_definition(id).get("definition"), -1, id.is_empty())
		button.tooltip_text = "%s\n%s" % [format_slot_display_name(slot_id), button.tooltip_text]
		button.pressed.connect(_on_equipment_slot_pressed.bind(slot_id))
		button.focus_entered.connect(_on_equipment_slot_pressed.bind(slot_id))
	_refresh_equipment_selection()
	_refresh_details()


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
			var button := child
			button.set_selected(button.get_meta("slot_id", "") == _selected_slot_id)


func _refresh_combat_state(_is_in_combat: bool = false) -> void:
	var in_combat := is_instance_valid(player) and player.is_in_combat()
	var combat_label := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentSection/CombatLockLabel"
	)
	if combat_label != null:
		combat_label.visible = in_combat
		combat_label.text = L10nScript.t("inventory.combat_locked")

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
	_refresh_details()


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
		return "Không thể đổi trang bị."
	return "Không thể đổi trang bị (%s)." % error_code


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
