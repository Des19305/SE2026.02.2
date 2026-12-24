class_name LevelUpUI
extends Control

signal choice_selected(index: int)
signal pause_requested
## Presentation cues for sounds: a card settled, a card was picked.
signal card_landed
signal card_picked

const INPUT_GUARD_SECONDS := 0.35
const BACKDROP_DURATION := 0.38
const HEADER_DURATION := 0.30
const CARD_START := 0.10
const CARD_STAGGER_SECONDS := 0.085
const CARD_APPEAR_DURATION := 0.42
const SHINE_DURATION := 0.55
const CONFIRM_DURATION := 0.46
const CARD_RISE_PX := 84.0
const SPARK_COUNT := 26
const RULE_STEPS := 52
const COLOR_RULE := Color("#b88742")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const BackdropShader := preload("res://scripts/ui/shaders/core_backdrop.gdshader")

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
## The next level's cards follow right after this pick, so the backdrop stays.
var _more_coming := false
var _backdrop := 0.0
var _backdrop_from := 0.0
var _landed := 0
var _reduced_motion := false
var _backdrop_material := ShaderMaterial.new()
var _sparks: Control


func _ready() -> void:
	L10nScript.connect_locale_changed(_on_locale_changed)
	CoreCard.prepare_art()
	_backdrop_material.shader = BackdropShader
	%Dimmer.material = _backdrop_material
	%Panel.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
	%Header.offset_transform_enabled = true
	%Rule.draw.connect(_draw_rule)
	_sparks = Control.new()
	_sparks.name = "Sparks"
	_sparks.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_sparks.draw.connect(_draw_sparks)
	add_child(_sparks)
	_sparks.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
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


## Reduced motion keeps the fades and drops every movement, shine and spark.
func set_reduced_motion(enabled: bool) -> void:
	_reduced_motion = enabled


func open_choices(level: int, offers: Array, levels: Dictionary, title_key: String = "",
		more_coming: bool = false) -> void:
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
	_more_coming = more_coming
	_landed = 0
	_backdrop_from = _backdrop if was_open else 0.0
	if not was_open:
		_paused_before_open = get_tree().paused
	_is_open = true
	if not _input_blocked_externally:
		show()
	get_tree().paused = true
	_rebuild()
	_apply_visuals()


func close_choices() -> void:
	if _is_open or visible:
		_is_open = false
		hide()
		_selection_locked = false
		_selected_index = -1
		_confirm_remaining = 0.0
		_hovered_index = -1
		_backdrop = 0.0
		get_tree().paused = _paused_before_open


func _process(delta: float) -> void:
	if not _is_open or not visible or _input_blocked_externally:
		return

	_appear_elapsed = minf(_appear_elapsed + delta, _appear_total())
	while _landed < _offers.size() and _card_progress(_landed) >= 0.7:
		_landed += 1
		card_landed.emit()

	if _guard_remaining > 0.0:
		_guard_remaining = maxf(_guard_remaining - delta, 0.0)
		if _guard_remaining == 0.0 and not _selection_locked:
			for card in %Cards.get_children():
				card.disabled = false

	if _selection_locked and _confirm_remaining > 0.0:
		_confirm_remaining = maxf(_confirm_remaining - delta, 0.0)
	_ease_hover(delta)
	_apply_visuals()
	if _selection_locked and _confirm_remaining == 0.0 and _selected_index >= 0:
		var chosen := _selected_index
		_selected_index = -1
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
	_refresh_card_visuals()
	card_picked.emit()


func _on_locale_changed(_locale: String) -> void:
	if _is_open:
		_rebuild()
		_apply_visuals()
		_refresh_card_visuals()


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

		var card := CoreCard.new()
		card.tier = CoreCard.tier_for(id, old_level + 1)
		card.disabled = _guard_remaining > 0.0 or _selection_locked
		%Cards.add_child(card)
		card.pressed.connect(_select.bind(index))
		card.mouse_entered.connect(_on_card_hovered.bind(index, true))
		card.mouse_exited.connect(_on_card_hovered.bind(index, false))

		var content := VBoxContainer.new()
		content.mouse_filter = Control.MOUSE_FILTER_IGNORE
		content.alignment = BoxContainer.ALIGNMENT_CENTER
		content.add_theme_constant_override("separation", 6)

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

		# Core name
		_add_label(content, UpgradeCores.name_of(id), 26)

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
		_add_label(content, UpgradeCores.describe(id, old_level + 1), 18)
		card.build(content, HudIcons.core_icon(id))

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


func _appear_total() -> float:
	return CARD_START + CARD_STAGGER_SECONDS * float(maxi(_offers.size() - 1, 0)) \
		+ CARD_APPEAR_DURATION + SHINE_DURATION


func _card_progress(index: int) -> float:
	return clampf((_appear_elapsed - CARD_START - CARD_STAGGER_SECONDS * index) / CARD_APPEAR_DURATION, 0.0, 1.0)


static func _ease_out(t: float) -> float:
	return 1.0 - pow(1.0 - t, 3.0)


## Runs a little past 1 and settles back, so a card lands instead of stopping.
static func _ease_out_back(t: float) -> float:
	return 1.0 + 2.2 * pow(t - 1.0, 3.0) + 1.2 * pow(t - 1.0, 2.0)


func _ease_hover(delta: float) -> void:
	var weight := 1.0 - exp(-16.0 * delta)
	for i in %Cards.get_child_count():
		var card := %Cards.get_child(i) as CoreCard
		card.hover = lerpf(card.hover, 1.0 if i == _hovered_index and not _selection_locked else 0.0, weight)


## Sets every animated value from the timers alone, so any frame rate, a pause
## menu in between or a language change always gives the same picture.
func _apply_visuals() -> void:
	var confirm := 0.0
	if _selection_locked:
		confirm = 1.0 - clampf(_confirm_remaining / CONFIRM_DURATION, 0.0, 1.0)
	var leaving := smoothstep(0.5, 1.0, confirm)
	_backdrop = lerpf(_backdrop_from, 1.0, smoothstep(0.0, 1.0, clampf(_appear_elapsed / BACKDROP_DURATION, 0.0, 1.0)))
	if not _more_coming:
		_backdrop *= 1.0 - leaving
	_backdrop_material.set_shader_parameter("amount", _backdrop)

	var header := _ease_out(clampf(_appear_elapsed / HEADER_DURATION, 0.0, 1.0))
	var header_alpha := header * (1.0 - smoothstep(0.0, 0.5, confirm))
	%Header.modulate.a = header_alpha
	%Header.offset_transform_position.y = 0.0 if _reduced_motion else -26.0 * (1.0 - header)
	%Rule.queue_redraw()
	%OwnedBox.modulate.a = header_alpha

	for i in %Cards.get_child_count():
		_pose_card(%Cards.get_child(i) as CoreCard, i, confirm)
	_sparks.queue_redraw()


func _pose_card(card: CoreCard, index: int, confirm: float) -> void:
	var t := _card_progress(index)
	var alpha := clampf(t * 2.6, 0.0, 1.0)
	var offset := Vector2.ZERO
	var card_scale := 1.0
	var flash := 0.0
	var shine := -1.0
	if not _reduced_motion:
		offset.y = CARD_RISE_PX * (1.0 - _ease_out_back(t))
		card_scale = lerpf(0.84, 1.0, _ease_out(t))
		offset.y -= 12.0 * card.hover
		var since_landing := _appear_elapsed - CARD_START - CARD_STAGGER_SECONDS * index - CARD_APPEAR_DURATION * 0.8
		if since_landing > 0.0 and since_landing < SHINE_DURATION:
			shine = lerpf(-0.15, 1.15, since_landing / SHINE_DURATION)
		flash = 0.22 * sin(PI * clampf((t - 0.45) / 0.55, 0.0, 1.0))
	card.glow = sin(PI * clampf((t - 0.4) / 0.6, 0.0, 1.0))
	if _hovered_index >= 0 and _hovered_index != index and not _selection_locked:
		alpha *= 0.82
	if confirm > 0.0:
		if index == _selected_index:
			card.glow = 1.0
			alpha *= 1.0 - smoothstep(0.62, 1.0, confirm)
			if not _reduced_motion:
				flash = 0.75 * pow(1.0 - confirm, 4.0)
				card_scale += 0.09 * _ease_out_back(clampf(confirm * 2.4, 0.0, 1.0)) + 0.16 * smoothstep(0.55, 1.0, confirm)
		else:
			var away := smoothstep(0.0, 0.55, confirm)
			alpha *= 1.0 - away
			if not _reduced_motion:
				offset.y += 54.0 * away * away
				card_scale -= 0.10 * away
	card.pose(offset, card_scale, alpha, shine, flash)


## Bronze line of square pixels that opens from the middle, with a stud at its centre.
func _draw_rule() -> void:
	var middle: Vector2 = (%Rule.size * 0.5).round()
	var opened := _ease_out(clampf(_appear_elapsed / (HEADER_DURATION * 1.6), 0.0, 1.0))
	var steps := int(RULE_STEPS * opened)
	for i in range(4, steps):
		var color := Color(COLOR_RULE, 1.0 - float(i) / RULE_STEPS)
		for side in [-1, 1]:
			%Rule.draw_rect(Rect2(middle + Vector2(side * i * 4 - 2, -2), Vector2(4, 4)), color)
	for row in range(-2, 3):
		var half := 3 - absi(row)
		%Rule.draw_rect(Rect2(middle + Vector2(-half * 4 + 2, row * 4 - 2), Vector2(half * 8 - 4, 4)),
			COLOR_RULE.lightened(0.25) if row < 0 else COLOR_RULE)


## Pixels bursting out of the picked card. Placement comes from the index, not an RNG.
func _draw_sparks() -> void:
	if not _selection_locked or _reduced_motion or _selected_index < 0:
		return
	var card := %Cards.get_child(_selected_index) as CoreCard
	var progress := 1.0 - clampf(_confirm_remaining / CONFIRM_DURATION, 0.0, 1.0)
	var middle := card.get_global_rect().get_center() - _sparks.global_position
	var color: Color = CoreCard.TIER_COLORS[card.tier]
	for i in SPARK_COUNT:
		var spread := fposmod(i * 0.61803, 1.0)
		var heading := Vector2.from_angle(TAU * spread)
		var start := heading * CoreCard.SIZE * 0.42
		var travel := heading * _ease_out(progress) * (70.0 + 130.0 * fposmod(i * 0.75488, 1.0))
		var side := 8.0 if i % 3 == 0 and progress < 0.5 else 4.0
		var at := ((middle + start + travel) / 4.0).round() * 4.0
		_sparks.draw_rect(Rect2(at - Vector2.ONE * side * 0.5, Vector2.ONE * side),
			Color(color.lerp(Color.WHITE, 0.5 * float(i % 2)), 1.0 - progress * progress))


func _add_label(parent: Container, value: String, font_size: int) -> void:
	var label := Label.new()
	label.text = value
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_font_size_override("font_size", font_size)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	parent.add_child(label)
