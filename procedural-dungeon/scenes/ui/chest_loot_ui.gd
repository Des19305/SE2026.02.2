class_name ChestLootUI
extends Control
## Dual-Inventory Chest Loot UI: displays Chest Loot alongside Your Bag,
## allowing atomic item/stack transfers without losing uncollected items.

signal opened_ui(chest: TreasureChest)
signal closed_ui()

var inventory_manager: InventoryManager
var item_database: ItemDatabase

var _current_chest: TreasureChest = null
var _status_message: String = ""
var _paused_before_open := false
var _wired := false


func setup(
	inventory_manager_instance: InventoryManager,
	item_database_instance: ItemDatabase
) -> void:
	inventory_manager = inventory_manager_instance
	item_database = item_database_instance
	if not _wired and is_instance_valid(inventory_manager):
		inventory_manager.inventory_changed.connect(_on_inventory_changed)
		_wired = true


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_WHEN_PAUSED
	visible = false

	var take_all_btn := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/Actions/TakeAllButton"
	) as Button
	if take_all_btn != null:
		take_all_btn.pressed.connect(take_all)

	var close_btn := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/Actions/CloseButton"
	) as Button
	if close_btn != null:
		close_btn.pressed.connect(close_chest)


func _exit_tree() -> void:
	if _wired and is_instance_valid(inventory_manager):
		if inventory_manager.inventory_changed.is_connected(_on_inventory_changed):
			inventory_manager.inventory_changed.disconnect(_on_inventory_changed)
	_wired = false


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if (
		key_event.keycode == KEY_ESCAPE
		or key_event.keycode == KEY_F
		or event.is_action_pressed("interact")
	):
		get_viewport().set_input_as_handled()
		close_chest()


func is_chest_open() -> bool:
	return visible and is_instance_valid(_current_chest)


func get_current_chest() -> TreasureChest:
	return _current_chest


func open_chest(chest: TreasureChest) -> void:
	if chest == null or not is_instance_valid(chest):
		return
	_current_chest = chest
	_status_message = "Chest is empty." if chest.is_empty() else ""
	if not visible and is_inside_tree():
		_paused_before_open = get_tree().paused
		get_tree().paused = true
	visible = true
	_refresh()
	opened_ui.emit(chest)


func close_chest() -> void:
	var was_open := visible
	visible = false
	_current_chest = null
	_status_message = ""
	if was_open and is_inside_tree():
		get_tree().paused = _paused_before_open
		_paused_before_open = false
	if was_open:
		closed_ui.emit()


func take_item_at(index: int) -> Dictionary:
	if not is_instance_valid(_current_chest) or inventory_manager == null:
		return {"ok": false, "error": "no_chest", "added": 0, "remainder": 0}

	var res: Dictionary = _current_chest.take_item(index, inventory_manager)
	var added: int = int(res.get("added", 0))
	var remainder: int = int(res.get("remainder", 0))
	var item_id: String = str(res.get("item_id", ""))
	if added <= 0 or remainder > 0:
		_status_message = "Inventory Full!"
	elif _current_chest.is_empty():
		_status_message = "Chest is empty."
	else:
		_status_message = "Looted: +%d %s" % [added, _display_name(item_id)]
	_refresh()
	return res


func take_all() -> Dictionary:
	if not is_instance_valid(_current_chest) or inventory_manager == null:
		return {"ok": false, "error": "no_chest", "taken": [], "inventory_full": false}

	var res: Dictionary = _current_chest.take_all(inventory_manager)
	if bool(res.get("inventory_full", false)):
		_status_message = "Inventory Full!"
	elif _current_chest.is_empty():
		_status_message = "Chest is empty."
	else:
		_status_message = ""
	_refresh()
	return res


func get_ui_state() -> Dictionary:
	var chest_items: Array = _current_chest.get_loot_items() if is_instance_valid(_current_chest) else []
	var bag_items: Array = inventory_manager.get_items() if is_instance_valid(inventory_manager) else []
	var bag_used := inventory_manager.get_used_slots() if is_instance_valid(inventory_manager) else 0
	var bag_capacity := inventory_manager.get_max_slots() if is_instance_valid(inventory_manager) else 0
	return {
		"open": visible,
		"chest_items": chest_items,
		"bag_items": bag_items,
		"bag_used": bag_used,
		"bag_capacity": bag_capacity,
		"status": _status_message,
		"take_all_disabled": chest_items.is_empty(),
	}


func _on_inventory_changed(_items: Array) -> void:
	if visible:
		_refresh()


func _refresh() -> void:
	var chest_items: Array = _current_chest.get_loot_items() if is_instance_valid(_current_chest) else []
	var bag_items: Array = inventory_manager.get_items() if is_instance_valid(inventory_manager) else []
	var bag_used := inventory_manager.get_used_slots() if is_instance_valid(inventory_manager) else 0
	var bag_capacity := inventory_manager.get_max_slots() if is_instance_valid(inventory_manager) else 0

	var bag_title := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/DualPanels/BagPanel/BagTitleLabel"
	) as Label
	if bag_title != null:
		bag_title.text = "Your Bag (%d / %d)" % [bag_used, bag_capacity]

	var chest_box := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/DualPanels/ChestPanel/ChestScroll/ChestItemsContainer"
	)
	if chest_box != null:
		for child in chest_box.get_children():
			chest_box.remove_child(child)
			child.queue_free()
		if chest_items.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "Chest is empty."
			chest_box.add_child(empty_lbl)
		else:
			for i in chest_items.size():
				var entry: Dictionary = chest_items[i]
				var item_id: String = str(entry.get("item_id", ""))
				var amount: int = int(entry.get("amount", 0))
				var btn := Button.new()
				btn.text = "%s x%d  [Take]" % [_display_name(item_id), amount]
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				var idx := i
				btn.pressed.connect(func() -> void: take_item_at(idx))
				chest_box.add_child(btn)

	var bag_box := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/DualPanels/BagPanel/BagScroll/BagItemsContainer"
	)
	if bag_box != null:
		for child in bag_box.get_children():
			bag_box.remove_child(child)
			child.queue_free()
		if bag_items.is_empty():
			var empty_bag := Label.new()
			empty_bag.text = "Bag is empty."
			bag_box.add_child(empty_bag)
		else:
			for entry in bag_items:
				var item_id: String = str(entry.get("item_id", ""))
				var amount: int = int(entry.get("amount", 0))
				var lbl := Label.new()
				lbl.text = "%s x%d" % [_display_name(item_id), amount]
				bag_box.add_child(lbl)

	var take_all_btn := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/Actions/TakeAllButton"
	) as Button
	if take_all_btn != null:
		take_all_btn.disabled = chest_items.is_empty()

	var status_label := get_node_or_null(
		"CenterContainer/PanelContainer/VBoxContainer/StatusLabel"
	) as Label
	if status_label != null:
		status_label.visible = not _status_message.is_empty()
		status_label.text = _status_message


func _display_name(item_id: String) -> String:
	if is_instance_valid(item_database):
		var lookup: Dictionary = item_database.get_item_definition(item_id)
		if bool(lookup.get("ok", false)) and lookup.get("definition") != null:
			return str(lookup["definition"].name)
	return item_id
