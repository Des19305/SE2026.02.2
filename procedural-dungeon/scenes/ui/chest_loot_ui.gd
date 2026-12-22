class_name ChestLootUI
extends Control
## Dual-Inventory Chest Loot UI: physically separate Player Inventory (left) and
## Chest Loot (right) panels with hover item stats/effect tooltips.
## A chest with TreasureChoice offers shows them as "Chọn 1 trong 3": picking one
## gives it to the player and removes the other two.

const SlotButton := preload("res://scripts/ui/item_slot_button.gd")
const Icons := preload("res://scripts/ui/hud_icons.gd")
const TreasureChoiceScript := preload("res://scripts/loot/treasure_choice.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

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

	L10nScript.connect_locale_changed(_on_locale_changed)


func _on_locale_changed(_new_locale: String) -> void:
	if visible:
		_refresh()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)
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
	elif key_event.keycode == KEY_R:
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
	_status_message = L10nScript.t("chest.empty") if chest.is_empty() else ""
	if chest.is_choice_chest() and not chest.get_chosen_offer_id().is_empty():
		_status_message = L10nScript.t("chest.already_chosen", [_offer_name(chest.get_chosen_offer_id())])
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
		_status_message = L10nScript.t("chest.bag_full")
	elif _current_chest.is_empty():
		_status_message = L10nScript.t("chest.empty")
	else:
		_status_message = L10nScript.t("chest.received_item", [added, _display_name(item_id)])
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
		_status_message = L10nScript.t("chest.received_offer", [_offer_name(offer_id)])
		var offer: Dictionary = TreasureChoiceScript.get_offer(offer_id)
		if str(offer.get("kind", "")) == "item":
			items_taken.emit([{"item_id": str(offer["item_id"]), "amount": int(offer["amount"])}])
		offer_taken.emit(offer_id)
		_emit_action("offer", index)
	else:
		match str(res.get("error", "")):
			"inventory_full":
				_status_message = L10nScript.t("chest.bag_full")
			"core_maxed":
				_status_message = L10nScript.t("shop.err_boon_full")
			"hp_full":
				_status_message = L10nScript.t("chest.hp_full")
			"already_chosen":
				_status_message = L10nScript.t("chest.already_chosen", [_offer_name(offer_id)])
			_:
				_status_message = L10nScript.t("chest.cannot_take")
	_refresh()
	return res


func take_all() -> Dictionary:
	if not is_instance_valid(_current_chest) or inventory_manager == null:
		return {"ok": false, "error": "no_chest", "taken": [], "inventory_full": false}
	if _current_chest.is_choice_chest():
		_status_message = L10nScript.t("chest.choose_one")
		_refresh()
		return {"ok": false, "error": "choose_one", "taken": [], "inventory_full": false}

	var res: Dictionary = _current_chest.take_all(inventory_manager)
	var taken: Array = res.get("taken", [])
	if bool(res.get("inventory_full", false)):
		_status_message = L10nScript.t("chest.bag_full_partial") if not taken.is_empty() else L10nScript.t("chest.bag_full")
	elif _current_chest.is_empty():
		_status_message = L10nScript.t("chest.empty")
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
		bag_title.text = L10nScript.t("chest.bag_title", [bag_used, bag_capacity])

	var bag_box := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/PlayerInventoryPanel/VBoxContainer/BagScroll/BagItemsContainer"
	)
	if bag_box != null:
		for child in bag_box.get_children():
			bag_box.remove_child(child)
			child.queue_free()
		for entry in bag_items:
			var id: String = entry["item_id"]
			var button := SlotButton.new()
			bag_box.add_child(button)
			button.display(id, _definition(id), entry["amount"])
			button.focus_mode = Control.FOCUS_NONE

	var chest_box := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestScroll/ChestItemsContainer"
	)
	if chest_box != null:
		for child in chest_box.get_children():
			chest_box.remove_child(child)
			child.queue_free()
		var choice_mode: bool = is_instance_valid(_current_chest) and _current_chest.is_choice_chest()
		for i in chest_items.size():
			var entry: Dictionary = chest_items[i]
			var id: String = entry["offer_id"] if choice_mode else entry["item_id"]
			var card := _make_card(id, null if choice_mode else _definition(id), -1 if choice_mode else int(entry["amount"]))
			chest_box.add_child(card)
			card.pressed.connect(choose_offer_at.bind(i) if choice_mode else take_item_at.bind(i))

	var take_all_btn := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/TakeAllButton"
	) as Button
	var in_choice: bool = is_instance_valid(_current_chest) and _current_chest.is_choice_chest()
	if take_all_btn != null:
		take_all_btn.text = L10nScript.t("chest.take_all")
		take_all_btn.disabled = chest_items.is_empty()
		take_all_btn.visible = not in_choice

	var close_btn := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/Actions/CloseButton"
	) as Button
	if close_btn != null:
		close_btn.text = L10nScript.t("chest.close")

	var chest_title := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/ChestTitleLabel"
	) as Label
	if chest_title != null:
		chest_title.text = L10nScript.t("chest.choice_title" if in_choice else "chest.title")

	var status_label := get_node_or_null(
		"CenterContainer/MainLayout/DualPanels/ChestLootPanel/VBoxContainer/StatusLabel"
	) as Label
	if status_label != null:
		status_label.visible = not _status_message.is_empty()
		status_label.text = _status_message


func _definition(id: String) -> ItemData:
	return item_database.get_item_definition(id).get("definition") if is_instance_valid(item_database) else null


func _make_card(id: String, definition: ItemData, amount: int) -> Button:
	var info: Array = TreasureChoiceScript.display_info(id, player) if amount < 0 else Icons.item_info(id, definition)
	var card := Button.new()
	card.theme_type_variation = &"PixelItemSlotButton"
	card.custom_minimum_size = Vector2(146, 150)
	card.tooltip_text = "%s\n%s" % info if info.size() == 2 else Icons.tooltip(id, definition)
	var content := VBoxContainer.new()
	content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.alignment = BoxContainer.ALIGNMENT_CENTER
	card.add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	content.offset_left = 6
	content.offset_right = -6
	content.offset_top = 6
	content.offset_bottom = -6
	var sprite := TextureRect.new()
	sprite.texture = Icons.item_icon(id, definition)
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.custom_minimum_size = Vector2(64, 64)
	sprite.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	sprite.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	sprite.mouse_filter = Control.MOUSE_FILTER_IGNORE
	content.add_child(sprite)
	for value in [info[0], info[1] if amount < 0 else "×%d" % amount]:
		var label := Label.new()
		label.text = value
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(label)
	return card


func _offer_name(offer_id: String) -> String:
	return TreasureChoiceScript.display_info(offer_id, player)[0]


func _display_name(item_id: String) -> String:
	return Icons.item_info(item_id, _definition(item_id))[0]
