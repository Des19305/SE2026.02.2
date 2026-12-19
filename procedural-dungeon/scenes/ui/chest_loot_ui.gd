class_name ChestLootUI
extends Control
## Dual-Inventory Chest Loot UI: physically separate Player Inventory (left) and
## Chest Loot (right) panels with hover item stats/effect tooltips.
## A chest with TreasureChoice offers shows them as "Choose 1 of 3": picking one
## gives it to the player and removes the other two.

const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")

signal opened_ui(chest: TreasureChest)
signal closed_ui()
signal items_taken(taken_items: Array)
## A "choose 1 of 3" offer was taken (TreasureChoice offer_id).
signal offer_taken(offer_id: String)
## A successful take, for the run's replay record:
## {"type": "take" | "offer" | "take_all", "chest": room_index, "index": int}.
signal action_done(action: Dictionary)

var inventory_manager: InventoryManager
var item_database: ItemDatabase
## Needed for boon offers (damage, attack speed, heal, coins).
var player: Node = null
var reward_manager: Node = null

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
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/TakeAllButton"
	) as Button
	if take_all_btn != null:
		take_all_btn.pressed.connect(take_all)

	var close_btn := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/CloseButton"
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
	elif key_event.keycode == KEY_E:
		# Mutual exclusion: ignore Inventory toggle while ChestLootUI is open.
		get_viewport().set_input_as_handled()


func is_chest_open() -> bool:
	return visible and is_instance_valid(_current_chest)


func get_current_chest() -> TreasureChest:
	return _current_chest


func open_chest(chest: TreasureChest) -> void:
	if chest == null or not is_instance_valid(chest):
		return
	_current_chest = chest
	_status_message = "Chest is empty." if chest.is_empty() else ""
	if chest.is_choice_chest() and not chest.get_chosen_offer_id().is_empty():
		_status_message = "You already took %s." % _offer_name(chest.get_chosen_offer_id())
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
	if _current_chest.is_choice_chest():
		return choose_offer_at(index)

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
	if added > 0:
		items_taken.emit([{"item_id": item_id, "amount": added}])
		_emit_action("take", index)
	_refresh()
	return res


## Takes "choose 1 of 3" offer [param index] from the open chest.
func choose_offer_at(index: int) -> Dictionary:
	if not is_instance_valid(_current_chest):
		return {"ok": false, "error": "no_chest", "offer_id": ""}
	var res: Dictionary = _current_chest.choose_offer(index, {
		"inventory_manager": inventory_manager,
		"player": player,
		"reward_manager": reward_manager,
	})
	var offer_id: String = str(res.get("offer_id", ""))
	if bool(res.get("ok", false)):
		_status_message = "You took: %s" % _offer_name(offer_id)
		var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
		if str(offer.get("kind", "")) == "item":
			items_taken.emit([{"item_id": str(offer["item_id"]), "amount": int(offer["amount"])}])
		offer_taken.emit(offer_id)
		_emit_action("offer", index)
	else:
		match str(res.get("error", "")):
			"inventory_full":
				_status_message = "Inventory Full!"
			"hp_full":
				_status_message = "HP is already full."
			"already_chosen":
				_status_message = "You already took %s." % _offer_name(offer_id)
			_:
				_status_message = "Cannot take that."
	_refresh()
	return res


func take_all() -> Dictionary:
	if not is_instance_valid(_current_chest) or inventory_manager == null:
		return {"ok": false, "error": "no_chest", "taken": [], "inventory_full": false}
	if _current_chest.is_choice_chest():
		_status_message = "Pick one reward."
		_refresh()
		return {"ok": false, "error": "choose_one", "taken": [], "inventory_full": false}

	var res: Dictionary = _current_chest.take_all(inventory_manager)
	var taken: Array = res.get("taken", [])
	if bool(res.get("inventory_full", false)):
		_status_message = "Inventory Full! Partial loot taken." if not taken.is_empty() else "Inventory Full!"
	elif _current_chest.is_empty():
		_status_message = "Chest is empty."
	else:
		_status_message = ""
	if not taken.is_empty():
		items_taken.emit(taken)
		_emit_action("take_all", -1)
	_refresh()
	return res


func _emit_action(type: String, index: int) -> void:
	if is_instance_valid(_current_chest):
		action_done.emit({"type": type, "chest": _current_chest.room_index, "index": index})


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
		"choice_mode": is_instance_valid(_current_chest) and _current_chest.is_choice_chest(),
		"chosen_offer_id": _current_chest.get_chosen_offer_id() if is_instance_valid(_current_chest) else "",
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
		"CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel/VBoxContainer/BagTitleLabel"
	) as Label
	if bag_title != null:
		bag_title.text = "Your Bag (%d / %d)" % [bag_used, bag_capacity]

	var bag_box := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel/VBoxContainer/BagScroll/BagItemsContainer"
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
				var bag_btn := Button.new()
				bag_btn.theme_type_variation = &"PixelItemSlotButton"
				bag_btn.text = "%s x%d" % [_display_name(item_id), amount]
				bag_btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				bag_btn.tooltip_text = _format_tooltip_text(item_id)
				bag_box.add_child(bag_btn)

	var chest_box := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestScroll/ChestItemsContainer"
	)
	if chest_box != null:
		for child in chest_box.get_children():
			chest_box.remove_child(child)
			child.queue_free()
		var choice_mode: bool = is_instance_valid(_current_chest) and _current_chest.is_choice_chest()
		if choice_mode and not chest_items.is_empty():
			for i in chest_items.size():
				var offer_id: String = str(chest_items[i].get("offer_id", ""))
				var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
				var card := Button.new()
				card.theme_type_variation = &"PixelItemSlotButton"
				card.text = "%s  [Choose]\n%s" % [_offer_name(offer_id), str(offer.get("description", ""))]
				card.alignment = HORIZONTAL_ALIGNMENT_LEFT
				card.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
				card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
				card.custom_minimum_size = Vector2(0, 52)
				card.tooltip_text = _format_offer_tooltip(offer_id)
				var offer_idx := i
				card.pressed.connect(func() -> void: choose_offer_at(offer_idx))
				chest_box.add_child(card)
		elif chest_items.is_empty():
			var empty_lbl := Label.new()
			empty_lbl.text = "Chest is empty."
			chest_box.add_child(empty_lbl)
		else:
			for i in chest_items.size():
				var entry: Dictionary = chest_items[i]
				var item_id: String = str(entry.get("item_id", ""))
				var amount: int = int(entry.get("amount", 0))
				var btn := Button.new()
				btn.theme_type_variation = &"PixelItemSlotButton"
				btn.text = "%s x%d  [Take]" % [_display_name(item_id), amount]
				btn.alignment = HORIZONTAL_ALIGNMENT_LEFT
				btn.tooltip_text = _format_tooltip_text(item_id)
				var idx := i
				btn.pressed.connect(func() -> void: take_item_at(idx))
				chest_box.add_child(btn)

	var take_all_btn := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/TakeAllButton"
	) as Button
	var in_choice: bool = is_instance_valid(_current_chest) and _current_chest.is_choice_chest()
	if take_all_btn != null:
		take_all_btn.disabled = chest_items.is_empty()
		take_all_btn.visible = not in_choice

	var chest_title := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestTitleLabel"
	) as Label
	if chest_title != null:
		chest_title.text = "Choose 1 of 3" if in_choice else "Chest Loot"

	var status_label := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/StatusLabel"
	) as Label
	if status_label != null:
		status_label.visible = not _status_message.is_empty()
		status_label.text = _status_message


func _build_item_tooltip_info(item_id: String) -> Dictionary:
	if not is_instance_valid(item_database):
		return {"title": item_id, "body": "(testing)"}
	var lookup: Dictionary = item_database.get_item_definition(item_id)
	if not bool(lookup.get("ok", false)) or lookup.get("definition") == null:
		return {"title": item_id, "body": "(testing)"}

	var def: ItemData = lookup["definition"]
	var category_line := ""
	if def.item_type == "consumable":
		var max_stack: int = mini(def.max_stack, InventoryManager.MAX_CONSUMABLE_STACK)
		category_line = "Consumable — Max Stack: %d" % max_stack
	elif def.item_type == "equipment":
		var slot_text: String = ", ".join(def.allowed_slot_types) if not def.allowed_slot_types.is_empty() else "any"
		category_line = "Equipment — Non-stackable (Slot: %s)" % slot_text
	else:
		category_line = "%s" % def.category

	var effects_parts: Array[String] = []
	for eff in def.effects:
		if not (eff is Dictionary):
			continue
		var eff_dict: Dictionary = eff
		var eff_type: String = str(eff_dict.get("type", ""))
		if eff_type == "stat" and str(eff_dict.get("stat", "")) == "max_hp":
			effects_parts.append("+%d Max HP (testing)" % int(eff_dict.get("value", 0)))
		elif eff_type == "heal":
			effects_parts.append("+%d HP heal (testing)" % int(eff_dict.get("value", 0)))
		else:
			effects_parts.append("%s (testing)" % str(eff_dict))

	var effect_text := ", ".join(effects_parts) if not effects_parts.is_empty() else "%s (testing)" % def.description
	return {
		"title": "%s — %s" % [def.name, category_line],
		"body": "Effect: %s" % effect_text,
	}


func _format_tooltip_text(item_id: String) -> String:
	var info: Dictionary = _build_item_tooltip_info(item_id)
	return "%s\n%s" % [str(info.get("title", "")), str(info.get("body", ""))]


func _offer_name(offer_id: String) -> String:
	var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
	return str(offer.get("name", offer_id))


func _format_offer_tooltip(offer_id: String) -> String:
	var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
	if str(offer.get("kind", "")) == "item":
		var item_tip := _format_tooltip_text(str(offer["item_id"]))
		return "%s\nAmount: %d" % [item_tip, int(offer["amount"])]
	return "%s — Run boon\nEffect: %s" % [_offer_name(offer_id), str(offer.get("description", ""))]


func _display_name(item_id: String) -> String:
	if is_instance_valid(item_database):
		var lookup: Dictionary = item_database.get_item_definition(item_id)
		if bool(lookup.get("ok", false)) and lookup.get("definition") != null:
			return str(lookup["definition"].name)
	return item_id
