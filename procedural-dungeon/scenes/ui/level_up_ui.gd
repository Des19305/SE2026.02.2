class_name LevelUpUI
extends Control

signal choice_selected(index: int)
signal pause_requested

const INPUT_GUARD_SECONDS := 0.35
const APPEAR_DURATION := 0.22
const CARD_STAGGER_SECONDS := 0.055
const CARD_APPEAR_DURATION := 0.18
const CONFIRM_DURATION := 0.22
const DIMMER_TARGET_ALPHA := 0.78
const L10nScript := preload("res://scripts/localization/l10n.gd")

const COLOR_KEYCAP_BG := Color(0.11, 0.085, 0.07, 0.95)
const COLOR_KEYCAP_BORDER := Color(0.95, 0.78, 0.34, 1.0)
const COLOR_KEYCAP_HOVER_BG := Color(0.95, 0.78, 0.34, 1.0)
const COLOR_KEYCAP_HOVER_TEXT := Color(0.12, 0.08, 0.05, 1.0)

const COLOR_BADGE_NEW_BG := Color(0.45, 0.31, 0.1, 0.9)
const COLOR_BADGE_NEW_BORDER := Color(0.96, 0.8, 0.36, 1.0)
const COLOR_BADGE_UPGRADE_BG := Color(0.11, 0.3, 0.36, 0.9)
const COLOR_BADGE_UPGRADE_BORDER := Color(0.45, 0.88, 0.95, 1.0)
const COLOR_BADGE_RANGER_BG := Color(0.12, 0.28, 0.16, 0.92)
const COLOR_BADGE_RANGER_BORDER := Color(0.46, 0.86, 0.52, 1.0)
const COLOR_BADGE_WARRIOR_BG := Color(0.36, 0.13, 0.12, 0.92)
const COLOR_BADGE_WARRIOR_BORDER := Color(0.95, 0.48, 0.38, 1.0)
const COLOR_BADGE_HEAL_BG := Color(0.13, 0.31, 0.18, 0.9)
const COLOR_BADGE_HEAL_BORDER := Color(0.48, 0.88, 0.56, 1.0)

const COLOR_CARD_NEW_BORDER := Color(0.76, 0.58, 0.28, 1.0)
const COLOR_CARD_UPGRADE_BORDER := Color(0.38, 0.76, 0.84, 1.0)
const COLOR_CARD_RANGER_BORDER := Color(0.42, 0.78, 0.48, 1.0)
const COLOR_CARD_WARRIOR_BORDER := Color(0.88, 0.44, 0.34, 1.0)
const COLOR_CARD_HOVER_BORDER := Color(0.98, 0.86, 0.42, 1.0)
const COLOR_CARD_SELECTED_BG := Color(0.38, 0.29, 0.16, 0.96)
const COLOR_CARD_SELECTED_BORDER := Color(1.0, 0.92, 0.52, 1.0)

var _level := 1
## L10n key of a title without a level (treasure chest), "" for a level up.
var _title_key := ""
var _offers: Array[String] = []
var _levels: Dictionary = {}
var _guard_remaining := 0.0
var _paused_before_open := false
var _appear_elapsed := 0.0
var _selection_locked := false
var _selected_index := -1
var _confirm_remaining := 0.0
var _hovered_index := -1
var _input_blocked_externally := false
var _is_open := false


func _ready() -> void:
	L10nScript.connect_locale_changed(_on_locale_changed)
	hide()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func is_open() -> bool:
	return _is_open


func set_external_overlay_active(active: bool) -> void:
	_input_blocked_externally = active
	if active:
		_hovered_index = -1
		if _is_open:
			hide()
		_refresh_card_visuals()
	elif _is_open:
		show()
		_refresh_card_visuals()


func is_selection_locked() -> bool:
	return _selection_locked


func open_choices(level: int, offers: Array, levels: Dictionary, title_key: String = "") -> void:
	var was_open := _is_open
	_level = level
	_title_key = title_key
	_offers.assign(offers)
	_levels = levels.duplicate()
	_guard_remaining = INPUT_GUARD_SECONDS
	_appear_elapsed = 0.0
	_selection_locked = false
	_selected_index = -1
	_confirm_remaining = 0.0
	_hovered_index = -1
	if not was_open:
		_paused_before_open = get_tree().paused
	_is_open = true
	if not _input_blocked_externally:
		show()
	get_tree().paused = true
	_rebuild()
	_apply_appear_visuals(0.0)


func close_choices() -> void:
	if _is_open or visible:
		_is_open = false
		hide()
		_selection_locked = false
		_selected_index = -1
		_confirm_remaining = 0.0
		_hovered_index = -1
		get_tree().paused = _paused_before_open


func _process(delta: float) -> void:
	if not _is_open or not visible or _input_blocked_externally:
		return

	if _appear_elapsed < APPEAR_DURATION + CARD_STAGGER_SECONDS * float(maxi(_offers.size(), 1)) + CARD_APPEAR_DURATION:
		_appear_elapsed += delta
		_apply_appear_visuals(_appear_elapsed)

	if _guard_remaining > 0.0:
		_guard_remaining = maxf(_guard_remaining - delta, 0.0)
		if _guard_remaining == 0.0 and not _selection_locked:
			for card in %Cards.get_children():
				card.disabled = false

	if _selection_locked and _confirm_remaining > 0.0:
		_confirm_remaining = maxf(_confirm_remaining - delta, 0.0)
		_apply_confirm_visuals()
		if _confirm_remaining == 0.0:
			var chosen := _selected_index
			choice_selected.emit(chosen)


func _input(event: InputEvent) -> void:
	if not _is_open or not visible or _input_blocked_externally:
		return
	if event is InputEventKey:
		var key_event := event as InputEventKey
		if key_event.pressed and not key_event.echo and key_event.keycode == KEY_ESCAPE:
			if not _selection_locked:
				get_viewport().set_input_as_handled()
				pause_requested.emit()
			else:
				get_viewport().set_input_as_handled()
			return
		get_viewport().set_input_as_handled()
		if key_event.pressed and not key_event.echo and key_event.keycode in [KEY_1, KEY_2, KEY_3]:
			_select(key_event.keycode - KEY_1)
	elif event is InputEventMouseButton and (_guard_remaining > 0.0 or _selection_locked):
		get_viewport().set_input_as_handled()


func _select(index: int) -> void:
	if not _is_open or not visible or _input_blocked_externally or _selection_locked:
		return
	if _guard_remaining > 0.0 or index < 0 or index >= _offers.size():
		return
	_selection_locked = true
	_selected_index = index
	_confirm_remaining = CONFIRM_DURATION
	for i in %Cards.get_child_count():
		var card := %Cards.get_child(i) as Button
		if card != null:
			card.disabled = true
	_apply_confirm_visuals()


func _on_locale_changed(_locale: String) -> void:
	if _is_open:
		_rebuild()
		_apply_appear_visuals(_appear_elapsed)
		if _selection_locked:
			_apply_confirm_visuals()


func _on_card_hovered(index: int, hovered: bool) -> void:
	if _selection_locked or _input_blocked_externally:
		return
	if hovered:
		_hovered_index = index
	elif _hovered_index == index:
		_hovered_index = -1
	_refresh_card_visuals()


func _rebuild() -> void:
	%Title.text = L10nScript.t(_title_key) if not _title_key.is_empty() else L10nScript.t("core.level_up", [_level])
	%Subtitle.text = L10nScript.t("core.choose")
	%OwnedTitle.text = L10nScript.t("core.owned")
	for container in [%Cards, %Owned]:
		for child in container.get_children():
			container.remove_child(child)
			child.queue_free()

	for index in _offers.size():
		var id := _offers[index]
		var old_level := int(_levels.get(id, 0))
		var core_info: Dictionary = UpgradeCores.CORES.get(id, {})
		var character_tag: String = str(core_info.get("character", ""))
		var is_upgrade := UpgradeCores.has(id) and old_level > 0

		var card := Button.new()
		card.custom_minimum_size = Vector2(204, 232)
		card.theme_type_variation = &"PixelItemSlotButton"
		card.focus_mode = Control.FOCUS_NONE
		card.disabled = _guard_remaining > 0.0 or _selection_locked
		card.set_meta(&"core_id", id)
		card.set_meta(&"is_upgrade", is_upgrade)
		card.set_meta(&"character_tag", character_tag)
		_apply_card_styles(card, id, is_upgrade, character_tag, false)
		%Cards.add_child(card)
		card.pressed.connect(_select.bind(index))
		card.mouse_entered.connect(_on_card_hovered.bind(index, true))
		card.mouse_exited.connect(_on_card_hovered.bind(index, false))

		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation", 4)
		card.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 8
		content.offset_right = -8
		content.offset_top = 8
		content.offset_bottom = -8

		# Top row: clear shortcut keycap [1]/[2]/[3] + optional character-exclusive badge
		var top_row := HBoxContainer.new()
		top_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		top_row.alignment = BoxContainer.ALIGNMENT_CENTER
		top_row.add_theme_constant_override("separation", 6)
		content.add_child(top_row)

		var keycap := _make_keycap(index + 1)
		top_row.add_child(keycap)
		card.set_meta(&"keycap_panel", keycap)

		if not character_tag.is_empty():
			var char_name := L10nScript.t("character." + character_tag + ".name")
			var bg := COLOR_BADGE_RANGER_BG if character_tag == "ranger" else COLOR_BADGE_WARRIOR_BG
			var border := COLOR_BADGE_RANGER_BORDER if character_tag == "ranger" else COLOR_BADGE_WARRIOR_BORDER
			top_row.add_child(_make_pill(char_name, bg, border, 14))

		# Core icon
		var icon := TextureRect.new()
		icon.texture = HudIcons.core_icon(id)
		icon.custom_minimum_size = Vector2(44, 44)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)

		# Core name
		_add_label(content, UpgradeCores.name_of(id), 20)

		# Status badge (New vs Upgrade Lv X > Y)
		if UpgradeCores.has(id):
			var status_text := L10nScript.t("core.new") if old_level == 0 else L10nScript.t("core.next", [old_level, old_level + 1])
			var badge_bg := COLOR_BADGE_UPGRADE_BG if is_upgrade else COLOR_BADGE_NEW_BG
			var badge_border := COLOR_BADGE_UPGRADE_BORDER if is_upgrade else COLOR_BADGE_NEW_BORDER
			var status_row := CenterContainer.new()
			status_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			status_row.add_child(_make_pill(status_text, badge_bg, badge_border, 15))
			content.add_child(status_row)
		elif id == UpgradeCores.HEAL_CARD:
			var heal_row := CenterContainer.new()
			heal_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			heal_row.add_child(_make_pill(UpgradeCores.name_of(id), COLOR_BADGE_HEAL_BG, COLOR_BADGE_HEAL_BORDER, 15))
			content.add_child(heal_row)

		# Description
		_add_label(content, UpgradeCores.describe(id, old_level + 1), 16)

	%OwnedTitle.visible = not _levels.is_empty()
	for id in UpgradeCores.CORE_IDS:
		var level := int(_levels.get(id, 0))
		if level > 0:
			%Owned.add_child(HudIcons.core_badge(id, level))


func _make_keycap(number: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = COLOR_KEYCAP_BG
	style.border_color = COLOR_KEYCAP_BORDER
	style.set_border_width_all(2)
	style.border_width_bottom = 3
	style.content_margin_left = 7.0
	style.content_margin_right = 7.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = str(number)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 18)
	label.add_theme_color_override("font_color", COLOR_KEYCAP_BORDER)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return panel


func _make_pill(text: String, bg: Color, border: Color, font_size: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.content_margin_left = 6.0
	style.content_margin_right = 6.0
	style.content_margin_top = 1.0
	style.content_margin_bottom = 1.0
	style.anti_aliasing = false
	panel.add_theme_stylebox_override("panel", style)
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(label)
	return panel


func _apply_card_styles(card: Button, id: String, is_upgrade: bool, character_tag: String, selected: bool) -> void:
	var border_color := COLOR_CARD_NEW_BORDER
	if selected:
		border_color = COLOR_CARD_SELECTED_BORDER
	elif character_tag == "ranger":
		border_color = COLOR_CARD_RANGER_BORDER
	elif character_tag == "warrior":
		border_color = COLOR_CARD_WARRIOR_BORDER
	elif is_upgrade:
		border_color = COLOR_CARD_UPGRADE_BORDER
	elif id == UpgradeCores.HEAL_CARD:
		border_color = COLOR_BADGE_HEAL_BORDER

	var normal := StyleBoxFlat.new()
	normal.bg_color = COLOR_CARD_SELECTED_BG if selected else Color(0.19, 0.14, 0.11, 0.84)
	normal.border_color = border_color
	normal.set_border_width_all(3 if selected else 2)
	normal.border_width_bottom = 4 if selected else 3
	normal.anti_aliasing = false

	var hover := normal.duplicate() as StyleBoxFlat
	hover.bg_color = Color(0.31, 0.23, 0.16, 0.94)
	hover.border_color = COLOR_CARD_HOVER_BORDER
	hover.set_border_width_all(3)
	hover.border_width_bottom = 4

	var disabled := normal.duplicate() as StyleBoxFlat
	if not selected:
		disabled.bg_color = Color(0.17, 0.13, 0.105, 0.78)

	card.add_theme_stylebox_override("normal", normal)
	card.add_theme_stylebox_override("hover", hover)
	card.add_theme_stylebox_override("pressed", hover)
	card.add_theme_stylebox_override("disabled", disabled)


func _refresh_card_visuals() -> void:
	for i in %Cards.get_child_count():
		var card := %Cards.get_child(i) as Button
		if card == null:
			continue
		var is_hovered := (i == _hovered_index) and not _selection_locked
		var keycap := card.get_meta(&"keycap_panel", null) as PanelContainer
		if keycap != null:
			var style := keycap.get_theme_stylebox("panel") as StyleBoxFlat
			var lbl := keycap.get_child(0) as Label
			if style != null and lbl != null:
				if is_hovered or (_selection_locked and i == _selected_index):
					style.bg_color = COLOR_KEYCAP_HOVER_BG
					lbl.add_theme_color_override("font_color", COLOR_KEYCAP_HOVER_TEXT)
				else:
					style.bg_color = COLOR_KEYCAP_BG
					lbl.add_theme_color_override("font_color", COLOR_KEYCAP_BORDER)


func _apply_appear_visuals(elapsed: float) -> void:
	var panel_t := clampf(elapsed / APPEAR_DURATION, 0.0, 1.0)
	var ease_t := 1.0 - pow(1.0 - panel_t, 3.0)
	var dimmer := get_node_or_null("%Dimmer") as ColorRect
	if dimmer != null:
		dimmer.color.a = DIMMER_TARGET_ALPHA * ease_t
	%Panel.modulate.a = ease_t
	for i in %Cards.get_child_count():
		var card := %Cards.get_child(i) as Control
		if card == null:
			continue
		var card_start := 0.04 + float(i) * CARD_STAGGER_SECONDS
		var card_t := clampf((elapsed - card_start) / CARD_APPEAR_DURATION, 0.0, 1.0)
		var card_ease := 1.0 - pow(1.0 - card_t, 2.0)
		if not _selection_locked:
			card.modulate = Color(1.0, 1.0, 1.0, card_ease)


func _apply_confirm_visuals() -> void:
	var progress := 1.0 - clampf(_confirm_remaining / CONFIRM_DURATION, 0.0, 1.0)
	var pulse := 1.0 + 0.18 * sin(progress * PI)
	for i in %Cards.get_child_count():
		var card := %Cards.get_child(i) as Button
		if card == null:
			continue
		var id := str(card.get_meta(&"core_id", ""))
		var is_upgrade := bool(card.get_meta(&"is_upgrade", false))
		var char_tag := str(card.get_meta(&"character_tag", ""))
		if i == _selected_index:
			_apply_card_styles(card, id, is_upgrade, char_tag, true)
			card.modulate = Color(pulse, pulse, 1.0, 1.0)
		else:
			card.modulate = Color(0.65, 0.65, 0.65, lerpf(1.0, 0.32, progress))
	_refresh_card_visuals()


func _add_label(parent: Container, value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
