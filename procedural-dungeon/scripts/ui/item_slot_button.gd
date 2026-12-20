extends Button
## Square item control with mouse-transparent image and corner counters.

const Icons := preload("res://scripts/ui/hud_icons.gd")

var picture := TextureRect.new()
var quantity := Label.new()
var key_label := Label.new()
var timer_bar := ColorRect.new()


func _init() -> void:
	theme_type_variation = &"PixelItemSlotButton"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = Vector2(56, 56)
	picture.name = "Picture"
	picture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	add_child(picture)
	picture.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	picture.offset_left = 4
	picture.offset_top = 4
	picture.offset_right = -4
	picture.offset_bottom = -4
	for label in [quantity, key_label]:
		label.mouse_filter = Control.MOUSE_FILTER_IGNORE
		label.add_theme_font_size_override("font_size", 16)
		label.add_theme_color_override("font_shadow_color", Color.BLACK)
		label.add_theme_constant_override("shadow_offset_x", 1)
		label.add_theme_constant_override("shadow_offset_y", 1)
		add_child(label)
	quantity.name = "Quantity"
	quantity.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	quantity.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	quantity.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	quantity.offset_right = -4
	quantity.offset_bottom = -3
	key_label.name = "Shortcut"
	key_label.position = Vector2(4, 1)
	timer_bar.name = "TimeRemaining"
	timer_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_bar.color = Color("#75dfd4")
	add_child(timer_bar)
	timer_bar.hide()


func display(id: String, definition: ItemData, amount: int = -1, dimmed: bool = false) -> void:
	picture.texture = Icons.item_icon(id, definition) if not id.is_empty() else null
	picture.modulate.a = 0.32 if dimmed else 1.0
	quantity.text = str(amount) if amount >= 0 else ""
	tooltip_text = Icons.tooltip(id, definition) if not id.is_empty() else ""


func set_selected(selected: bool) -> void:
	if selected:
		var style := get_theme_stylebox("hover").duplicate() as StyleBoxFlat
		style.border_color = Color("#ffe29b")
		add_theme_stylebox_override("normal", style)
	else:
		remove_theme_stylebox_override("normal")


func set_timer(ratio: float) -> void:
	timer_bar.visible = ratio > 0.0
	timer_bar.position = Vector2(3, size.y - 6)
	timer_bar.size = Vector2((size.x - 6) * clampf(ratio, 0, 1), 3)
