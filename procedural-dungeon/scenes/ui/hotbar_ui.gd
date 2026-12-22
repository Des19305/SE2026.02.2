class_name HotbarUI
extends Control

signal slot_selected(slot_index: int)
signal action_done(action: Dictionary)
signal use_failed(error: String)

const L10nScript := preload("res://scripts/localization/l10n.gd")

const SLOT_COUNT := 4
const SlotButton := preload("res://scripts/ui/item_slot_button.gd")

var inventory_manager: InventoryManager
var item_database: ItemDatabase
var player: Player
var can_use_checker: Callable

var _slot_item_ids: Array[String] = ["", "", "", ""]
var _selected_slot_index := 0
var _wired := false
var _inventory_pause_active := false


func setup(
	inventory_manager_instance: InventoryManager,
	item_database_instance: ItemDatabase,
	player_instance: Player = null
) -> void:
	if inventory_manager_instance == null or item_database_instance == null:
		push_error("HotbarUI requires InventoryManager and ItemDatabase")
		return

	inventory_manager = inventory_manager_instance
	item_database = item_database_instance
	player = player_instance

	if not _wired:
		inventory_manager.inventory_changed.connect(_on_inventory_changed)
		_wired = true

	_refresh_slots()


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS

	for slot_index in SLOT_COUNT:
		var button := SlotButton.new()
		button.name = "Slot%dButton" % (slot_index + 1)
		button.custom_minimum_size = Vector2(48, 48)
		button.focus_mode = Control.FOCUS_NONE
		button.key_label.text = str(slot_index + 1)
		$Slots.add_child(button)
		button.pressed.connect(func() -> void:
			if _inventory_pause_active:
				select_slot(slot_index)
			elif not get_tree().paused:
				use_slot(slot_index)
		)

	L10nScript.connect_locale_changed(_on_locale_changed)
	_inventory_pause_active = false
	_refresh_slots()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)
	if not _wired:
		return

	if is_instance_valid(inventory_manager):
		if inventory_manager.inventory_changed.is_connected(_on_inventory_changed):
			inventory_manager.inventory_changed.disconnect(_on_inventory_changed)

	_wired = false


func select_slot(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return false

	_selected_slot_index = slot_index
	_refresh_slots()
	slot_selected.emit(slot_index)
	return true


func get_selected_slot_index() -> int:
	return _selected_slot_index


func assign_item(slot_index: int, item_id: String) -> Dictionary:
	if inventory_manager != null and not inventory_manager.can_change_items():
		return {"ok": false, "error": "replay_active", "item_id": item_id,
			"slot_index": slot_index, "assigned": false}
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return {
			"ok": false,
			"error": "invalid_slot",
			"item_id": item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	if item_id == "" or inventory_manager == null or item_database == null:
		return {
			"ok": false,
			"error": "invalid_item",
			"item_id": item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	var lookup: Dictionary = item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return {
			"ok": false,
			"error": "invalid_item",
			"item_id": item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	if inventory_manager.get_item_count(item_id) <= 0:
		return {
			"ok": false,
			"error": "item_unavailable",
			"item_id": item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	if not _is_eligible_definition(lookup["definition"]):
		return {
			"ok": false,
			"error": "item_not_usable",
			"item_id": item_id,
			"slot_index": slot_index,
			"assigned": false,
		}

	if _slot_item_ids[slot_index] != item_id:
		_slot_item_ids[slot_index] = item_id
		action_done.emit({"type": "hotbar_assign", "slot": slot_index, "item": item_id})
	_selected_slot_index = slot_index
	_refresh_slots()
	return {
		"ok": true,
		"error": "",
		"item_id": item_id,
		"slot_index": slot_index,
		"assigned": true,
	}


func assign_selected_item(item_id: String) -> Dictionary:
	return assign_item(_selected_slot_index, item_id)


func use_slot(slot_index: int, deferred_override: Variant = null) -> Dictionary:
	var result := _use_slot(slot_index, deferred_override)
	if not result["ok"]:
		use_failed.emit(result["error"])
	return result


func _use_slot(slot_index: int, deferred_override: Variant) -> Dictionary:
	if can_use_checker.is_valid() and not can_use_checker.call():
		return {"ok": false, "error": "hotbar_blocked", "item_id": "", "consumed": false}
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return {
			"ok": false,
			"error": "invalid_slot",
			"item_id": "",
			"consumed": false,
		}

	var item_id: String = _slot_item_ids[slot_index]
	if item_id == "":
		return {
			"ok": false,
			"error": "slot_empty",
			"item_id": "",
			"consumed": false,
		}

	if not is_item_available(slot_index):
		return {
			"ok": false,
			"error": "item_unavailable",
			"item_id": item_id,
			"consumed": false,
		}

	if inventory_manager == null:
		return {
			"ok": false,
			"error": "inventory_unavailable",
			"item_id": item_id,
			"consumed": false,
		}

	var deferred: bool = _inventory_pause_active if deferred_override == null else deferred_override
	var result: Dictionary
	if deferred:
		result = inventory_manager.queue_consumable_use(item_id, player, slot_index)
	else:
		result = inventory_manager.use_item(item_id, player, slot_index)
	_refresh_slots()
	return result


func use_selected_slot() -> Dictionary:
	return use_slot(_selected_slot_index)


func set_inventory_pause_active(active: bool) -> void:
	_inventory_pause_active = active
	_refresh_slots()


func reset_slots() -> void:
	_slot_item_ids.fill("")
	_selected_slot_index = 0
	_refresh_slots()


func handle_shortcut(slot_index: int) -> Dictionary:
	return use_slot(slot_index)


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return

	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if get_tree().paused and not _inventory_pause_active:
		return

	var slot_index := -1
	match key_event.keycode:
		KEY_1:
			slot_index = 0
		KEY_2:
			slot_index = 1
		KEY_3:
			slot_index = 2
		KEY_4:
			slot_index = 3
		_:
			return

	get_viewport().set_input_as_handled()
	handle_shortcut(slot_index)


func get_slot_item_id(slot_index: int) -> String:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return ""
	return _slot_item_ids[slot_index]


func is_item_available(slot_index: int) -> bool:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return false

	var item_id: String = _slot_item_ids[slot_index]
	if item_id == "" or inventory_manager == null or item_database == null:
		return false
	if inventory_manager.get_item_count(item_id) <= 0:
		return false

	var lookup: Dictionary = item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return false

	return _is_eligible_definition(lookup["definition"])


func get_slot_state(slot_index: int) -> Dictionary:
	if slot_index < 0 or slot_index >= SLOT_COUNT:
		return {"ok": false, "error": "invalid_slot"}

	var item_id: String = _slot_item_ids[slot_index]
	if item_id == "":
		return {
			"slot_index": slot_index,
			"item_id": "",
			"name": "",
			"status": "empty",
			"available": false,
		}

	var display_name := item_id
	var lookup: Dictionary = {}
	if is_instance_valid(item_database):
		lookup = item_database.get_item_definition(item_id)
		if lookup["ok"]:
			var definition: ItemData = lookup["definition"]
			if definition.name != "":
				display_name = definition.name

	return {
		"slot_index": slot_index,
		"item_id": item_id,
		"name": display_name,
		"status": "available" if is_item_available(slot_index) else "unavailable",
		"available": is_item_available(slot_index),
	}


func get_hotbar_state() -> Array:
	var state: Array = []
	for slot_index in range(SLOT_COUNT):
		state.append(get_slot_state(slot_index))
	return state


func get_slot_count() -> int:
	return SLOT_COUNT


func _on_inventory_changed(_items: Array) -> void:
	_refresh_slots()


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_slots()


func _is_eligible_definition(definition: ItemData) -> bool:
	return definition != null and definition.consumable_effect()["ok"]


## Automatic assignments are reconstructed from acquisition, without an action.
func auto_assign(item_id: String) -> void:
	if _slot_item_ids.has(item_id) or inventory_manager == null or inventory_manager.get_item_count(item_id) <= 0:
		return
	var lookup := item_database.get_item_definition(item_id)
	if not lookup["ok"] or not _is_eligible_definition(lookup["definition"]):
		return
	var slot := _slot_item_ids.find("")
	if slot >= 0:
		_slot_item_ids[slot] = item_id
		_refresh_slots()


func is_pointer_over_slot(mouse_position: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	for slot_index in SLOT_COUNT:
		var button: Button = get_node_or_null("Slots/Slot%dButton" % [slot_index + 1])
		if button != null and button.get_global_rect().has_point(mouse_position):
			return true
	return false


func _refresh_slots() -> void:
	for slot_index in SLOT_COUNT:
		var button := get_node_or_null("Slots/Slot%dButton" % (slot_index + 1))
		if button == null:
			continue
		var id := _slot_item_ids[slot_index]
		var definition: ItemData = null
		var count := -1
		if not id.is_empty() and item_database != null:
			definition = item_database.get_item_definition(id).get("definition")
			count = inventory_manager.get_item_count(id)
		button.display(id, definition, count, count == 0)
		button.set_selected(_inventory_pause_active and slot_index == _selected_slot_index)
		if id.is_empty():
			button.tooltip_text = L10nScript.t("hud.hotbar_empty_tooltip", [slot_index + 1])
		else:
			var base_tooltip: String = button.tooltip_text
			var usage_line := L10nScript.t("hud.item_usage", [str(slot_index + 1)])
			var qty_line := L10nScript.t("hud.item_quantity", [maxi(count, 0)])
			button.tooltip_text = "%s\n%s · %s" % [base_tooltip, usage_line, qty_line]
	_process(0.0)


func _process(_delta: float) -> void:
	for slot_index in SLOT_COUNT:
		var button := get_node_or_null("Slots/Slot%dButton" % (slot_index + 1))
		if button == null:
			continue
		var fraction := 0.0
		if is_instance_valid(player) and _slot_item_ids[slot_index] == TreasureLoot.SPEED_FLASK_ID:
			fraction = player.speed_boost_ticks_remaining / 480.0
		button.set_timer(fraction)
