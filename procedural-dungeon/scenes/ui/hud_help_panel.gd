class_name HudHelpPanel
extends Control
## Consolidated in-game Help Panel for skills and items (Issue #129).
##
## Pulls live skill definitions from Player.get_active_skills() and item
## definitions from ItemDatabase / InventoryManager / HotbarUI so no gameplay
## data is duplicated inside the HUD.

const HudIconsScript := preload("res://scripts/ui/hud_icons.gd")
const PlayerCharactersScript := preload("res://scripts/combat/player_characters.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

signal panel_opened

const FALLBACK_ITEM_IDS: Array[String] = [
	"healing_potion",
	"explosive_flask",
	"speed_flask",
]

var _player: Node = null
var _inventory_manager: InventoryManager = null
var _item_database: ItemDatabase = null
var _hotbar_ui: Node = null
var _is_open: bool = false
var _paused_before_open: bool = false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	L10nScript.connect_locale_changed(_on_locale_changed)
	var toggle_btn := get_node_or_null("HelpToggleButton") as Button
	if toggle_btn != null and not toggle_btn.pressed.is_connected(toggle_panel):
		toggle_btn.pressed.connect(toggle_panel)
	var close_btn := get_node_or_null("Overlay/Center/Panel/VBox/HeaderRow/CloseButton") as Button
	if close_btn != null and not close_btn.pressed.is_connected(close_panel):
		close_btn.pressed.connect(close_panel)
	_apply_visibility()
	refresh_content()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func _on_locale_changed(_new_locale: String) -> void:
	refresh_content()


func setup(
	player_node: Node,
	inventory_manager_instance: InventoryManager = null,
	item_database_instance: ItemDatabase = null,
	hotbar_ui_instance: Node = null
) -> void:
	_player = player_node
	_inventory_manager = inventory_manager_instance
	_item_database = item_database_instance
	if _item_database == null and _inventory_manager != null and _inventory_manager.has_method("get_item_database"):
		_item_database = _inventory_manager.get_item_database()
	_hotbar_ui = hotbar_ui_instance
	refresh_content()


func bind_hotbar_ui(hotbar_ui_instance: Node) -> void:
	_hotbar_ui = hotbar_ui_instance
	if _is_open:
		refresh_content()


func is_panel_open() -> bool:
	return _is_open


func open_panel() -> void:
	if _is_open:
		return
	if is_inside_tree():
		_paused_before_open = get_tree().paused
	else:
		_paused_before_open = false
	_is_open = true
	panel_opened.emit()
	refresh_content()
	_apply_visibility()
	if is_inside_tree():
		get_tree().paused = true


func close_panel() -> void:
	if not _is_open:
		return
	_is_open = false
	_apply_visibility()
	if is_inside_tree():
		get_tree().paused = _paused_before_open
	_paused_before_open = false


func is_pointer_over_toggle_button(screen_pos: Vector2) -> bool:
	var toggle_btn := get_node_or_null("HelpToggleButton") as Control
	if toggle_btn == null or not toggle_btn.is_visible_in_tree():
		return false
	return toggle_btn.get_global_rect().has_point(screen_pos)


func toggle_panel() -> void:
	if _is_open:
		close_panel()
	else:
		open_panel()


func _apply_visibility() -> void:
	var overlay := get_node_or_null("Overlay") as Control
	if overlay != null:
		overlay.visible = _is_open


func _unhandled_key_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key_event := event as InputEventKey
	if not key_event.pressed or key_event.echo:
		return
	if key_event.keycode == KEY_H:
		if is_inside_tree() and get_tree().paused and not _is_open:
			return
		toggle_panel()
		get_viewport().set_input_as_handled()
	elif key_event.keycode == KEY_ESCAPE and _is_open:
		close_panel()
		get_viewport().set_input_as_handled()


func refresh_content() -> void:
	var toggle_btn := get_node_or_null("HelpToggleButton") as Button
	if toggle_btn != null:
		toggle_btn.text = L10nScript.t("hud.help_button")
		toggle_btn.tooltip_text = L10nScript.t("hud.help_button_tooltip")

	var title_label := get_node_or_null("Overlay/Center/Panel/VBox/HeaderRow/TitleLabel") as Label
	if title_label != null:
		title_label.text = L10nScript.t("hud.help_title")

	var close_btn := get_node_or_null("Overlay/Center/Panel/VBox/HeaderRow/CloseButton") as Button
	if close_btn != null:
		close_btn.text = L10nScript.t("settings.close")

	var char_label := get_node_or_null("Overlay/Center/Panel/VBox/CharacterLabel") as Label
	if char_label != null:
		var char_id := _get_character_id()
		var char_def := PlayerCharactersScript.find(char_id)
		var char_name := L10nScript.t(str(char_def.get("name_key", "")))
		var char_desc := L10nScript.t(str(char_def.get("description_key", "")))
		char_label.text = "%s — %s" % [char_name, char_desc]

	var skills_header := get_node_or_null("Overlay/Center/Panel/VBox/Scroll/Sections/SkillsHeader") as Label
	if skills_header != null:
		skills_header.text = L10nScript.t("hud.help_skills_section")

	var items_header := get_node_or_null("Overlay/Center/Panel/VBox/Scroll/Sections/ItemsHeader") as Label
	if items_header != null:
		items_header.text = L10nScript.t("hud.help_items_section")

	_populate_skills_list()
	_populate_items_list()


func _get_character_id() -> String:
	if _player != null and is_instance_valid(_player):
		var raw: Variant = _player.get("player_class")
		if raw != null and not str(raw).is_empty():
			return str(raw)
	return PlayerCharactersScript.DEFAULT_ID


func _clear_container(container: Node) -> void:
	if container == null:
		return
	for child in container.get_children():
		container.remove_child(child)
		child.free()


func _populate_skills_list() -> void:
	var list_node := get_node_or_null("Overlay/Center/Panel/VBox/Scroll/Sections/SkillsList") as VBoxContainer
	if list_node == null:
		return
	_clear_container(list_node)

	var entries := get_skill_entries()
	for entry in entries:
		list_node.add_child(_build_entry_row(
			entry.get("icon", null) as Texture2D,
			str(entry.get("name", "")),
			str(entry.get("usage", "")),
			str(entry.get("description", ""))
		))


func _populate_items_list() -> void:
	var list_node := get_node_or_null("Overlay/Center/Panel/VBox/Scroll/Sections/ItemsList") as VBoxContainer
	if list_node == null:
		return
	_clear_container(list_node)

	var entries := get_item_entries()
	for entry in entries:
		list_node.add_child(_build_entry_row(
			entry.get("icon", null) as Texture2D,
			str(entry.get("name", "")),
			str(entry.get("usage", "")),
			str(entry.get("description", ""))
		))


func _build_entry_row(icon: Texture2D, title: String, usage: String, description: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 10)

	var icon_rect := TextureRect.new()
	icon_rect.texture = icon
	icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	icon_rect.custom_minimum_size = Vector2(28, 28)
	icon_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon_rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon_rect.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	icon_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(icon_rect)

	var text_col := VBoxContainer.new()
	text_col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_theme_constant_override("separation", 1)

	var title_label := Label.new()
	title_label.text = "%s  ·  %s" % [title, usage] if not usage.is_empty() else title
	title_label.add_theme_font_size_override("font_size", 18)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56, 1.0))
	title_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(title_label)

	var desc_label := Label.new()
	desc_label.text = description
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 16)
	desc_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	text_col.add_child(desc_label)

	row.add_child(text_col)
	return row


func get_skill_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	if _player == null or not is_instance_valid(_player) or not _player.has_method("get_active_skills"):
		return entries
	var raw_skills: Variant = _player.get_active_skills()
	if not (raw_skills is Array):
		return entries
	for raw in raw_skills:
		if not (raw is Dictionary):
			continue
		var skill_def := raw as Dictionary
		var id_str := str(skill_def.get("id", &""))
		var name_key := "skill.%s.name" % id_str
		var desc_key := "skill.%s.description" % id_str
		var locale_table: Dictionary = L10nScript.TranslationsScript.CATALOG.get(L10nScript.get_locale(), {})
		var default_table: Dictionary = L10nScript.TranslationsScript.CATALOG.get(L10nScript.DEFAULT_LOCALE, {})
		var has_catalog_name := not id_str.is_empty() and (locale_table.has(name_key) or default_table.has(name_key))
		var has_catalog_desc := not id_str.is_empty() and (locale_table.has(desc_key) or default_table.has(desc_key))
		var skill_name: String
		var skill_desc: String
		if has_catalog_name:
			skill_name = L10nScript.t(name_key)
			skill_desc = L10nScript.t(desc_key) if has_catalog_desc else str(skill_def.get("description", ""))
		elif HudIconsScript.ITEMS.has(id_str) or HudIconsScript.ITEMS_EN.has(id_str):
			var localized := HudIconsScript.item_info(id_str)
			skill_name = str(localized[0])
			skill_desc = str(localized[2])
		else:
			skill_name = str(skill_def.get("name", id_str))
			skill_desc = str(skill_def.get("description", ""))
		var key_str := str(skill_def.get("key", ""))
		var cd_sec := float(skill_def.get("cooldown_seconds", 0.0))
		var usage_parts: Array[String] = []
		if not key_str.is_empty():
			usage_parts.append(L10nScript.t("hud.skill_usage", [key_str]))
		if cd_sec > 0.0:
			usage_parts.append(L10nScript.t("hud.skill_cooldown_info", [snappedf(cd_sec, 0.1)]))
		var icon_tex: Texture2D = skill_def.get("icon", null) as Texture2D
		if icon_tex == null and not id_str.is_empty():
			icon_tex = HudIconsScript.get_icon(id_str)
		entries.append({
			"id": id_str,
			"name": skill_name,
			"description": skill_desc,
			"usage": " | ".join(usage_parts),
			"key": key_str,
			"cooldown_seconds": cd_sec,
			"icon": icon_tex,
		})
	return entries


func get_item_entries() -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	var seen_ids: Dictionary = {}
	var hotbar_keys := _build_hotbar_key_map()

	# First include any consumables currently assigned to the hotbar.
	for item_id in hotbar_keys:
		if seen_ids.has(item_id):
			continue
		seen_ids[item_id] = true
		entries.append(_make_item_entry(item_id, hotbar_keys[item_id]))

	# Then include consumables from ItemDatabase (or fallback list if no DB).
	var candidate_ids: Array[String] = []
	if _item_database != null and _item_database.has_method("get_all_item_ids"):
		var raw_ids: Variant = _item_database.get_all_item_ids()
		if raw_ids is Array:
			for raw_id in raw_ids:
				candidate_ids.append(str(raw_id))
	if candidate_ids.is_empty():
		candidate_ids = FALLBACK_ITEM_IDS.duplicate()

	for item_id in candidate_ids:
		if seen_ids.has(item_id):
			continue
		var def: ItemData = null
		if _item_database != null:
			var lookup := _item_database.get_item_definition(item_id)
			if lookup.get("ok", false):
				def = lookup.get("definition") as ItemData
				if def != null and not def.consumable_effect().get("ok", false):
					continue
		seen_ids[item_id] = true
		entries.append(_make_item_entry(item_id, str(hotbar_keys.get(item_id, ""))))

	return entries


func _build_hotbar_key_map() -> Dictionary:
	var result: Dictionary = {}
	if _hotbar_ui == null or not is_instance_valid(_hotbar_ui) or not _hotbar_ui.has_method("get_hotbar_state"):
		return result
	var state: Variant = _hotbar_ui.get_hotbar_state()
	if not (state is Array):
		return result
	for slot in state:
		if slot is Dictionary:
			var item_id := str((slot as Dictionary).get("item_id", ""))
			var slot_idx := int((slot as Dictionary).get("slot_index", -1))
			if not item_id.is_empty() and slot_idx >= 0 and not result.has(item_id):
				result[item_id] = str(slot_idx + 1)
	return result


func _make_item_entry(item_id: String, hotbar_key: String) -> Dictionary:
	var def: ItemData = null
	if _item_database != null:
		var lookup := _item_database.get_item_definition(item_id)
		if lookup.get("ok", false):
			def = lookup.get("definition") as ItemData
	var info := HudIconsScript.item_info(item_id, def)
	var usage_parts: Array[String] = []
	if not hotbar_key.is_empty():
		usage_parts.append(L10nScript.t("hud.item_usage", [hotbar_key]))
	else:
		usage_parts.append(L10nScript.t("hud.item_usage_generic"))
	if _inventory_manager != null:
		var qty := _inventory_manager.get_item_count(item_id)
		usage_parts.append(L10nScript.t("hud.item_quantity", [qty]))
	return {
		"id": item_id,
		"name": str(info[0]),
		"description": str(info[2]),
		"usage": " | ".join(usage_parts),
		"key": hotbar_key,
		"icon": HudIconsScript.item_icon(item_id, def),
	}
