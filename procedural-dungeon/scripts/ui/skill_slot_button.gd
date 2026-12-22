class_name SkillSlotButton
extends Button
## Square pixel-art active skill slot displaying icon, keybinding, cooldown
## overlay/countdown, and localized tooltip (Issue #129).
##
## Purely presentational: all skill metadata and cooldown values are supplied
## by the owning skill system (Player / ActiveSkills).

const HudIconsScript := preload("res://scripts/ui/hud_icons.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

const SLOT_SIZE := Vector2(48, 48)
const COOLDOWN_OVERLAY_COLOR := Color(0.05, 0.04, 0.04, 0.68)
const ICON_READY_MODULATE := Color(1.0, 1.0, 1.0, 1.0)
const ICON_COOLDOWN_MODULATE := Color(0.45, 0.45, 0.48, 0.85)

var picture := TextureRect.new()
var key_label := Label.new()
var cooldown_overlay := ColorRect.new()
var cooldown_label := Label.new()

var _skill_id: StringName = &""
var _skill_name: String = ""
var _skill_description: String = ""
var _skill_key: String = ""
var _cooldown_seconds: float = 0.0
var _cooldown_remaining: float = 0.0
var _cooldown_ratio: float = 0.0
var _is_ready: bool = true


func _init() -> void:
	theme_type_variation = &"PixelItemSlotButton"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	custom_minimum_size = SLOT_SIZE
	focus_mode = Control.FOCUS_NONE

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

	cooldown_overlay.name = "CooldownOverlay"
	cooldown_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cooldown_overlay.color = COOLDOWN_OVERLAY_COLOR
	cooldown_overlay.visible = false
	add_child(cooldown_overlay)
	cooldown_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cooldown_overlay.offset_left = 2
	cooldown_overlay.offset_top = 2
	cooldown_overlay.offset_right = -2
	cooldown_overlay.offset_bottom = -2

	cooldown_label.name = "CooldownLabel"
	cooldown_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cooldown_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cooldown_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	cooldown_label.add_theme_font_size_override("font_size", 18)
	cooldown_label.add_theme_color_override("font_color", Color(1.0, 0.94, 0.78, 1.0))
	cooldown_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	cooldown_label.add_theme_constant_override("shadow_offset_x", 1)
	cooldown_label.add_theme_constant_override("shadow_offset_y", 1)
	cooldown_label.visible = false
	add_child(cooldown_label)
	cooldown_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	key_label.name = "KeyLabel"
	key_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_label.add_theme_font_size_override("font_size", 15)
	key_label.add_theme_color_override("font_color", Color(0.98, 0.88, 0.56, 1.0))
	key_label.add_theme_color_override("font_shadow_color", Color.BLACK)
	key_label.add_theme_constant_override("shadow_offset_x", 1)
	key_label.add_theme_constant_override("shadow_offset_y", 1)
	key_label.position = Vector2(4, 1)
	add_child(key_label)


func set_skill_data(skill_def: Dictionary) -> void:
	_skill_id = skill_def.get("id", &"") as StringName
	var id_str := str(_skill_id)
	var name_key := "skill.%s.name" % id_str
	var desc_key := "skill.%s.description" % id_str
	var locale_table: Dictionary = L10nScript.TranslationsScript.CATALOG.get(L10nScript.get_locale(), {})
	var default_table: Dictionary = L10nScript.TranslationsScript.CATALOG.get(L10nScript.DEFAULT_LOCALE, {})
	var has_catalog_name := not id_str.is_empty() and (locale_table.has(name_key) or default_table.has(name_key))
	var has_catalog_desc := not id_str.is_empty() and (locale_table.has(desc_key) or default_table.has(desc_key))
	if has_catalog_name:
		_skill_name = L10nScript.t(name_key)
		_skill_description = L10nScript.t(desc_key) if has_catalog_desc else str(skill_def.get("description", ""))
	elif HudIconsScript.ITEMS.has(id_str) or HudIconsScript.ITEMS_EN.has(id_str):
		var localized := HudIconsScript.item_info(id_str)
		_skill_name = str(localized[0])
		_skill_description = str(localized[2])
	else:
		_skill_name = str(skill_def.get("name", id_str))
		_skill_description = str(skill_def.get("description", ""))
	_skill_key = str(skill_def.get("key", ""))
	_cooldown_seconds = maxf(float(skill_def.get("cooldown_seconds", 0.0)), 0.0)

	var icon_tex: Texture2D = skill_def.get("icon", null) as Texture2D
	if icon_tex == null and not id_str.is_empty():
		icon_tex = HudIconsScript.get_icon(id_str)
	picture.texture = icon_tex
	key_label.text = _skill_key
	_update_tooltip()


func set_cooldown_state(remaining_seconds: float, ratio: float, ready: bool) -> void:
	_cooldown_remaining = maxf(remaining_seconds, 0.0)
	_cooldown_ratio = clampf(ratio, 0.0, 1.0)
	var on_cooldown := _cooldown_remaining > 0.0
	_is_ready = ready and not on_cooldown

	if not on_cooldown:
		picture.modulate = ICON_READY_MODULATE
		cooldown_overlay.visible = false
		cooldown_label.visible = false
		cooldown_label.text = ""
	else:
		picture.modulate = ICON_COOLDOWN_MODULATE
		cooldown_overlay.visible = true
		cooldown_label.visible = true
		cooldown_label.text = "%.1fs" % _cooldown_remaining

	_update_tooltip()


func _update_tooltip() -> void:
	if _skill_name.is_empty():
		tooltip_text = ""
		return
	var lines: Array[String] = [_skill_name]
	if not _skill_description.is_empty():
		lines.append(_skill_description)
	if not _skill_key.is_empty():
		lines.append(L10nScript.t("hud.skill_usage", [_skill_key]))
	if _is_ready:
		if _cooldown_seconds > 0.0:
			lines.append(L10nScript.t("hud.skill_cooldown_info", [snappedf(_cooldown_seconds, 0.1)]))
	else:
		lines.append(L10nScript.t("hud.skill_cooldown_remaining", [_cooldown_remaining]))
	tooltip_text = "\n".join(lines)


func get_skill_id() -> StringName:
	return _skill_id


func get_slot_state() -> Dictionary:
	return {
		"id": _skill_id,
		"name": _skill_name,
		"description": _skill_description,
		"key": _skill_key,
		"cooldown_seconds": _cooldown_seconds,
		"cooldown_remaining": _cooldown_remaining,
		"cooldown_ratio": _cooldown_ratio,
		"is_ready": _is_ready,
		"cooldown_text": cooldown_label.text,
		"overlay_visible": cooldown_overlay.visible,
		"tooltip": tooltip_text,
		"has_icon": picture.texture != null,
	}
