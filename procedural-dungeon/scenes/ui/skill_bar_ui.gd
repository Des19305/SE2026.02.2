class_name SkillBarUI
extends Control
## Dynamic in-game active skill bar (Issue #129).
##
## Displays one SkillSlotButton per active skill reported by Player.get_active_skills().
## Dynamically creates or removes slots when the skill list or active character changes.
## Never computes cooldowns independently — reads remaining time and readiness from Player.

const SkillSlotButtonScript := preload("res://scripts/ui/skill_slot_button.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

var _player: Node = null
var _wired := false
var _last_character_id: String = ""
var _last_skill_ids: Array[StringName] = []
var _slots: Array[SkillSlotButton] = []


func _ready() -> void:
	L10nScript.connect_locale_changed(_on_locale_changed)
	_refresh_header()
	if _player != null and is_instance_valid(_player):
		refresh_skills()


func _exit_tree() -> void:
	L10nScript.disconnect_locale_changed(_on_locale_changed)
	_disconnect_player_signals()


func _on_locale_changed(_new_locale: String) -> void:
	_refresh_header()
	refresh_skills()


func setup(player_node: Node) -> void:
	_disconnect_player_signals()
	_player = player_node
	_wired = false
	_last_character_id = ""
	_last_skill_ids.clear()

	if _player != null and is_instance_valid(_player):
		if _player.has_signal("active_skills_changed") and not _player.active_skills_changed.is_connected(_on_active_skills_changed):
			_player.active_skills_changed.connect(_on_active_skills_changed)
		if _player.has_signal("active_skill_triggered") and not _player.active_skill_triggered.is_connected(_on_active_skill_triggered):
			_player.active_skill_triggered.connect(_on_active_skill_triggered)
		_wired = true

	refresh_skills()


func _disconnect_player_signals() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	if _player.has_signal("active_skills_changed") and _player.active_skills_changed.is_connected(_on_active_skills_changed):
		_player.active_skills_changed.disconnect(_on_active_skills_changed)
	if _player.has_signal("active_skill_triggered") and _player.active_skill_triggered.is_connected(_on_active_skill_triggered):
		_player.active_skill_triggered.disconnect(_on_active_skill_triggered)
	_wired = false


func _on_active_skills_changed() -> void:
	refresh_skills()


func _on_active_skill_triggered(_skill_id: StringName, _aim_vector: Vector2) -> void:
	update_cooldowns()


func _process(_delta: float) -> void:
	if _player == null or not is_instance_valid(_player):
		return
	var current_char := _get_player_character_id()
	if current_char != _last_character_id:
		refresh_skills()
		return
	var current_skills := _fetch_skills()
	if _skill_ids_changed(current_skills):
		refresh_skills()
		return
	update_cooldowns()


func _get_player_character_id() -> String:
	if _player == null or not is_instance_valid(_player):
		return ""
	var raw: Variant = _player.get("player_class")
	return str(raw) if raw != null else ""


func _fetch_skills() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if _player == null or not is_instance_valid(_player):
		return result
	if not _player.has_method("get_active_skills"):
		return result
	var raw_skills: Variant = _player.get_active_skills()
	if raw_skills is Array:
		for entry in raw_skills:
			if entry is Dictionary:
				result.append(entry as Dictionary)
	return result


func _skill_ids_changed(skills: Array[Dictionary]) -> bool:
	if skills.size() != _last_skill_ids.size():
		return true
	for i in range(skills.size()):
		var id: StringName = skills[i].get("id", &"") as StringName
		if id != _last_skill_ids[i]:
			return true
	return false


func refresh_skills() -> void:
	var slots_container := get_node_or_null("Panel/VBox/Slots") as HBoxContainer
	if slots_container == null:
		return

	_last_character_id = _get_player_character_id()
	var skills := _fetch_skills()
	_last_skill_ids.clear()
	for skill_def in skills:
		_last_skill_ids.append(skill_def.get("id", &"") as StringName)

	# Dynamically grow or shrink slots to match the exact skill count.
	while _slots.size() < skills.size():
		var slot: SkillSlotButton = SkillSlotButtonScript.new()
		slot.name = "SkillSlot%d" % (_slots.size() + 1)
		slots_container.add_child(slot)
		_slots.append(slot)

	while _slots.size() > skills.size():
		var removed: SkillSlotButton = _slots.pop_back()
		if is_instance_valid(removed):
			slots_container.remove_child(removed)
			removed.free()

	for i in range(skills.size()):
		_slots[i].set_skill_data(skills[i])

	visible = not skills.is_empty()
	_refresh_header()
	update_cooldowns()


func update_cooldowns() -> void:
	if _player == null or not is_instance_valid(_player):
		return
	for slot in _slots:
		var skill_id := slot.get_skill_id()
		var remaining := 0.0
		if _player.has_method("get_skill_cooldown_remaining"):
			remaining = float(_player.get_skill_cooldown_remaining(skill_id))
		var ratio := 0.0
		if _player.has_method("get_skill_cooldown_ratio"):
			ratio = float(_player.get_skill_cooldown_ratio(skill_id))
		var ready := remaining <= 0.0
		if _player.has_method("is_skill_ready"):
			ready = bool(_player.is_skill_ready(skill_id))
		slot.set_cooldown_state(remaining, ratio, ready)


func _refresh_header() -> void:
	var title_label := get_node_or_null("Panel/VBox/HeaderLabel") as Label
	if title_label != null:
		title_label.text = L10nScript.t("hud.skills_label")


func get_skill_slot_count() -> int:
	return _slots.size()


func get_skill_slot_state(index: int) -> Dictionary:
	if index < 0 or index >= _slots.size():
		return {}
	return _slots[index].get_slot_state()


func get_skill_bar_state() -> Array[Dictionary]:
	var state: Array[Dictionary] = []
	for slot in _slots:
		state.append(slot.get_slot_state())
	return state


func is_pointer_over_slot(mouse_position: Vector2) -> bool:
	if not is_visible_in_tree():
		return false
	for slot in _slots:
		if is_instance_valid(slot) and slot.get_global_rect().has_point(mouse_position):
			return true
	return false
