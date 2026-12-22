class_name LevelUpUI
extends Control

signal choice_selected(index: int)

const INPUT_GUARD_SECONDS := 0.35
const L10nScript := preload("res://scripts/localization/l10n.gd")

var _level := 1
## L10n key of a title without a level (treasure chest), "" for a level up.
var _title_key := ""
var _offers: Array[String] = []
var _levels: Dictionary = {}
var _guard_remaining := 0.0
var _paused_before_open := false


func _ready() -> void:
	L10nScript.connect_locale_changed(_on_locale_changed)
	hide()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)


func open_choices(level: int, offers: Array, levels: Dictionary, title_key: String = "") -> void:
	_level = level
	_title_key = title_key
	_offers.assign(offers)
	_levels = levels.duplicate()
	_guard_remaining = INPUT_GUARD_SECONDS
	if not visible:
		_paused_before_open = get_tree().paused
	show()
	get_tree().paused = true
	_rebuild()


func close_choices() -> void:
	if visible:
		hide()
		get_tree().paused = _paused_before_open


func _process(delta: float) -> void:
	if not visible or _guard_remaining <= 0.0:
		return
	_guard_remaining = maxf(_guard_remaining - delta, 0.0)
	if _guard_remaining == 0.0:
		for card in %Cards.get_children():
			card.disabled = false


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventKey:
		get_viewport().set_input_as_handled()
		if event.pressed and not event.echo and event.keycode in [KEY_1, KEY_2, KEY_3]:
			_select(event.keycode - KEY_1)
	elif event is InputEventMouseButton and _guard_remaining > 0.0:
		get_viewport().set_input_as_handled()


func _select(index: int) -> void:
	if visible and _guard_remaining <= 0.0 and index >= 0 and index < _offers.size():
		choice_selected.emit(index)


func _on_locale_changed(_locale: String) -> void:
	if visible:
		_rebuild()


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
		var card := Button.new()
		card.custom_minimum_size = Vector2(190, 205)
		card.theme_type_variation = &"PixelItemSlotButton"
		card.focus_mode = Control.FOCUS_NONE
		card.disabled = _guard_remaining > 0.0
		%Cards.add_child(card)
		card.pressed.connect(_select.bind(index))
		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		card.add_child(content)
		content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		content.offset_left = 8
		content.offset_right = -8
		content.offset_top = 8
		content.offset_bottom = -8
		_add_label(content, str(index + 1), 20)
		var icon := TextureRect.new()
		icon.texture = HudIcons.core_icon(id)
		icon.custom_minimum_size = Vector2(48, 48)
		icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.add_child(icon)
		_add_label(content, UpgradeCores.name_of(id), 20)
		if UpgradeCores.has(id):
			_add_label(content, L10nScript.t("core.new") if old_level == 0 else L10nScript.t("core.next", [old_level, old_level + 1]), 16)
		_add_label(content, UpgradeCores.describe(id, old_level + 1), 16)
	%OwnedTitle.visible = not _levels.is_empty()
	for id in UpgradeCores.CORE_IDS:
		var level := int(_levels.get(id, 0))
		if level > 0:
			%Owned.add_child(HudIcons.core_badge(id, level))


func _add_label(parent: Container, value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)

