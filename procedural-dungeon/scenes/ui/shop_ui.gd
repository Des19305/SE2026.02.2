class_name ShopUI
extends Control
## Paused shop modal, with a shared purchase callback for live play and replay.

signal closed_ui()
signal action_done(action: Dictionary)

var merchant: ShopMerchant
var reward_manager: Node
var purchase: Callable
var _paused_before_open := false
var _rows: Array[Dictionary] = []


func _ready() -> void:
	%CoinIcon.texture = HudIcons.get_icon("coin")
	%CoinIcon.tooltip_text = "Xu\nSố xu đang có."
	%Close.pressed.connect(close_shop)
	hide()


func is_shop_open() -> bool:
	return visible and is_instance_valid(merchant)


func open_shop(shop: ShopMerchant) -> void:
	merchant = shop
	if not visible:
		_paused_before_open = get_tree().paused
		get_tree().paused = true
	%Status.text = ""
	%Status.modulate = Color.WHITE
	_build_rows()
	_refresh()
	show()


func close_shop() -> void:
	if not visible:
		return
	hide()
	merchant = null
	get_tree().paused = _paused_before_open
	closed_ui.emit()


func _input(event: InputEvent) -> void:
	if not is_shop_open() or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	var key: int = event.keycode if event.keycode != 0 else event.physical_keycode
	if key in [KEY_ESCAPE, KEY_F]:
		get_viewport().set_input_as_handled()
		close_shop()
	elif key >= KEY_1 and key <= KEY_4:
		get_viewport().set_input_as_handled()
		buy_at(key - KEY_1)
	elif key == KEY_E:
		get_viewport().set_input_as_handled()


func buy_at(index: int) -> Dictionary:
	if not is_shop_open() or not purchase.is_valid():
		return {"ok": false, "error": "no_shop"}
	var action := {"type": "buy", "shop": merchant.room_index, "index": index}
	var result: Dictionary = purchase.call(action)
	if result.get("ok", false):
		%Status.text = "Đã mua %s." % HudIcons.item_info(merchant.goods[index]["id"])[0]
		%Status.modulate = Color("#a9e4ad")
		action_done.emit(action)
	else:
		var messages := {
			"inventory_full": "Túi đồ đã đầy.",
			"hp_full": "HP của bạn đã đầy.",
			"sold_out": "Món này đã bán hết.",
			"not_enough_coins": "Bạn không đủ xu.",
			"out_of_range": "Bạn ở quá xa người bán.",
			"boon_full": "Hiệu ứng này đã đạt tối đa.",
		}
		%Status.text = messages.get(result.get("error", ""), "Không thể mua món này.")
		%Status.modulate = Color("#ff8b80")
	_refresh()
	return result


func _build_rows() -> void:
	for child in %Goods.get_children():
		%Goods.remove_child(child)
		child.queue_free()
	_rows.clear()
	for i in merchant.goods.size():
		var entry := merchant.goods[i]
		var panel := PanelContainer.new()
		panel.custom_minimum_size.y = 74
		%Goods.add_child(panel)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		panel.add_child(row)
		var icon := TextureRect.new()
		icon.custom_minimum_size = Vector2(56, 56)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		icon.texture = ShopCatalog.icon_for(entry)
		icon.tooltip_text = HudIcons.tooltip(entry["id"])
		row.add_child(icon)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(info)
		var title := Label.new()
		title.text = HudIcons.item_info(entry["id"])[0]
		title.add_theme_font_size_override("font_size", 26)
		info.add_child(title)
		var description := Label.new()
		description.text = HudIcons.item_info(entry["id"])[1]
		description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		description.theme_type_variation = &"PixelSubtleLabel"
		description.add_theme_font_size_override("font_size", 20)
		info.add_child(description)
		var cost := VBoxContainer.new()
		cost.custom_minimum_size.x = 92
		cost.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		row.add_child(cost)
		var price_row := HBoxContainer.new()
		cost.add_child(price_row)
		var coin := TextureRect.new()
		coin.texture = HudIcons.get_icon("coin")
		coin.tooltip_text = "Xu\nGiá của món đồ."
		coin.custom_minimum_size = Vector2(24, 24)
		coin.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		coin.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		price_row.add_child(coin)
		var price := Label.new()
		price.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		price.add_theme_font_size_override("font_size", 26)
		price_row.add_child(price)
		var stock := Label.new()
		stock.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		stock.theme_type_variation = &"PixelSubtleLabel"
		cost.add_child(stock)
		var button := Button.new()
		button.custom_minimum_size = Vector2(90, 42)
		button.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		button.text = "Mua [%d]" % (i + 1)
		button.tooltip_text = HudIcons.tooltip(entry["id"])
		button.add_theme_font_size_override("font_size", 24)
		button.pressed.connect(buy_at.bind(i))
		row.add_child(button)
		_rows.append({"price": price, "stock": stock, "button": button})


func _refresh() -> void:
	%Balance.text = "%d" % reward_manager.coins
	for i in _rows.size():
		var entry := merchant.goods[i]
		var row := _rows[i]
		var affordable: bool = reward_manager.coins >= entry["price"]
		var sold: bool = entry["stock"] <= 0
		row["price"].text = "%d" % entry["price"]
		row["price"].add_theme_color_override("font_color", Color("#f7d565") if affordable else Color("#ef7774"))
		row["stock"].text = "Đã bán" if sold else "×%d" % entry["stock"]
		row["button"].disabled = sold or not affordable
