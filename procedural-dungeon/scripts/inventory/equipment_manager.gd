class_name EquipmentManager
extends RefCounted

signal equipment_changed
signal equipment_slots_changed
signal action_done(action: Dictionary)

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const _BOW_ITEM_ID := "bow"
const _ARMOR_TIERS := {
	"": 0,
	"leather_cap": 1,
	"leather_vest": 1,
	"iron_helm": 2,
	"chain_mail": 2,
}
const _PLAYER_SKINS_BY_TIER := [Atlas.DEFAULT_PLAYER_SKIN, "dwarf_m", "knight_m"]
const _DEFAULT_SLOT_TYPES := {
	"weapon_1": "weapon",
	"weapon_2": "weapon",
	"helmet": "helmet",
	"armor": "armor",
	"boots": "boots",
	"accessory_1": "accessory",
	"accessory_2": "accessory",
}

var _item_database: ItemDatabase
var _inventory_manager: InventoryManager
var _run_manager: Node
var _player: Player
var _slot_types: Dictionary = {}
var _equipped_item_ids_by_slot: Dictionary = {}
var _equipped_effect_source_ids_by_slot: Dictionary = {}
var _next_effect_source_id := 1


func _init(
	item_database: ItemDatabase,
	inventory_manager: InventoryManager,
	run_manager: Node,
	player: Player
) -> void:
	assert(item_database != null, "EquipmentManager requires an ItemDatabase")
	assert(inventory_manager != null, "EquipmentManager requires an InventoryManager")
	assert(run_manager != null, "EquipmentManager requires a RunManager")
	assert(player != null, "EquipmentManager requires a Player")

	_item_database = item_database
	_inventory_manager = inventory_manager
	_run_manager = run_manager
	_player = player
	_reset_to_default_slots()
	equipment_changed.connect(_sync_player_visual)
	_run_manager.connect(&"run_started", _on_run_started)


func add_slot(slot_id: String, slot_type: String) -> Dictionary:
	if slot_id.is_empty() or slot_type.is_empty() or _slot_types.has(slot_id):
		return _failure("invalid_slot")

	_slot_types[slot_id] = slot_type
	_equipped_item_ids_by_slot[slot_id] = ""
	_equipped_effect_source_ids_by_slot[slot_id] = ""
	equipment_slots_changed.emit()
	return _success()


func has_slot(slot_id: String) -> bool:
	return _slot_types.has(slot_id)


func get_slot_type(slot_id: String) -> String:
	var slot_type: String = _slot_types.get(slot_id, "")
	return slot_type


func equip_item(item_id: String, slot: String) -> Dictionary:
	if not _inventory_manager.can_change_items():
		return _failure("replay_active")
	if _player.is_in_combat():
		return _failure("in_combat")

	var lookup: Dictionary = _item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return _failure("invalid_item")
	if not _slot_types.has(slot):
		return _failure("invalid_slot")

	var definition: ItemData = lookup["definition"]
	if definition.item_type != "equipment":
		return _failure("not_equipment")
	if _inventory_manager.get_item_count(item_id) < 1:
		return _failure("item_not_owned")

	var target_slots: Array[String] = []
	if item_id == _BOW_ITEM_ID:
		if (
			(slot != "weapon_1" and slot != "weapon_2")
			or definition.slots_required != 2
			or not definition.allowed_slot_types.has("weapon")
		):
			return _failure("incompatible_slot")
		target_slots = ["weapon_1", "weapon_2"]
	else:
		if (
			definition.slots_required != 1
			or not definition.allowed_slot_types.has(_slot_types[slot])
		):
			return _failure("incompatible_slot")
		target_slots = [slot]

	var resulting_equipment: Dictionary = _equipped_item_ids_by_slot.duplicate()
	var displaced_counts: Dictionary = {}
	var bow_displaced := false
	for affected_slot in target_slots:
		var displaced_item_id: String = _equipped_item_ids_by_slot[affected_slot]
		if displaced_item_id.is_empty():
			continue

		if displaced_item_id == _BOW_ITEM_ID:
			if not bow_displaced:
				displaced_counts[displaced_item_id] = (
					displaced_counts.get(displaced_item_id, 0) + 1
				)
				bow_displaced = true
			resulting_equipment["weapon_1"] = ""
			resulting_equipment["weapon_2"] = ""
		else:
			displaced_counts[displaced_item_id] = (
				displaced_counts.get(displaced_item_id, 0) + 1
			)
			resulting_equipment[affected_slot] = ""

	for affected_slot in target_slots:
		resulting_equipment[affected_slot] = item_id

	return _commit_equipment_change(
		{item_id: 1},
		displaced_counts,
		resulting_equipment,
		{"type": "equip", "item": item_id, "slot": slot}
	)


func unequip_item(slot: String) -> Dictionary:
	if not _inventory_manager.can_change_items():
		return _failure("replay_active")
	if _player.is_in_combat():
		return _failure("in_combat")

	if not _slot_types.has(slot):
		return _failure("invalid_slot")

	var item_id: String = _equipped_item_ids_by_slot[slot]
	if item_id.is_empty():
		return _failure("slot_empty")

	var resulting_equipment: Dictionary = _equipped_item_ids_by_slot.duplicate()
	if item_id == _BOW_ITEM_ID:
		resulting_equipment["weapon_1"] = ""
		resulting_equipment["weapon_2"] = ""
	else:
		resulting_equipment[slot] = ""

	return _commit_equipment_change(
		{},
		{item_id: 1},
		resulting_equipment,
		{"type": "unequip", "slot": slot}
	)


func get_equipment() -> Dictionary:
	var snapshot: Dictionary = _equipped_item_ids_by_slot.duplicate()
	snapshot.make_read_only()
	return snapshot


static func select_player_skin(armor_id: String, helmet_id: String) -> String:
	var tier := maxi(_ARMOR_TIERS.get(armor_id, 1), _ARMOR_TIERS.get(helmet_id, 1))
	return _PLAYER_SKINS_BY_TIER[tier]


func _sync_player_visual() -> void:
	var skin_id := select_player_skin(
		_equipped_item_ids_by_slot["armor"], _equipped_item_ids_by_slot["helmet"]
	)
	var weapon_id: String = _equipped_item_ids_by_slot["weapon_1"]
	if weapon_id.is_empty():
		weapon_id = _equipped_item_ids_by_slot["weapon_2"]
	_player.set_equipment_visual(skin_id, weapon_id)


## Returns aggregated combat and projectile stats from all currently equipped items.
func get_combat_stat_totals() -> Dictionary:
	var totals: Dictionary = Player._empty_combat_stat_totals()
	var processed_sources: Dictionary = {}
	for slot_id in _equipped_item_ids_by_slot:
		var item_id: String = _equipped_item_ids_by_slot[slot_id]
		var item_source_id: String = _equipped_effect_source_ids_by_slot.get(slot_id, "")
		if item_id.is_empty():
			continue
		if not item_source_id.is_empty():
			if processed_sources.has(item_source_id):
				continue
			processed_sources[item_source_id] = true

		var lookup: Dictionary = _item_database.get_item_definition(item_id)
		if not lookup["ok"] or lookup["definition"] == null:
			continue
		var definition: ItemData = lookup["definition"]
		if definition.stats is Dictionary and not definition.stats.is_empty():
			Player._accumulate_combat_stat_dict(totals, definition.stats)
		for effect in definition.effects:
			if effect is Dictionary and Player.is_combat_stat_effect(effect):
				Player._accumulate_combat_stat_dict(totals, effect)
	return totals


func _commit_equipment_change(
	removals: Dictionary,
	additions: Dictionary,
	resulting_equipment: Dictionary,
	action: Dictionary
) -> Dictionary:
	if _player.is_in_combat():
		return _failure("in_combat")

	var preflight: Dictionary = _inventory_manager.preflight_transfer_batch(
		removals,
		additions
	)
	if not preflight["ok"]:
		var inventory_error: String = preflight["error"]
		if inventory_error.contains("capacity"):
			return _failure("inventory_full")
		if inventory_error.contains("Insufficient"):
			return _failure("item_not_owned")
		return _failure("invalid_item")

	var effect_preflight: Dictionary = _validate_resulting_effects(resulting_equipment)
	if not effect_preflight["ok"]:
		return _failure(effect_preflight["error"])

	var inventory_counts_before: Dictionary = _snapshot_inventory_counts()
	var equipment_before: Dictionary = _equipped_item_ids_by_slot.duplicate()
	var effect_sources_before: Dictionary = _equipped_effect_source_ids_by_slot.duplicate()
	var next_effect_source_id_before: int = _next_effect_source_id
	_inventory_manager._begin_inventory_publication_scope("equipment")

	var inventory_changed: bool = _inventory_manager.commit_transfer_batch(
		removals,
		additions
	)
	var equipment_state_changed := _equipped_item_ids_by_slot != resulting_equipment
	var resulting_effect_sources: Dictionary = {}
	if equipment_state_changed:
		resulting_effect_sources = _build_effect_source_ids(resulting_equipment)
	_equipped_item_ids_by_slot = resulting_equipment
	if equipment_state_changed:
		_equipped_effect_source_ids_by_slot = resulting_effect_sources
		var effect_sync: Dictionary = _sync_player_effects()
		if not effect_sync["ok"]:
			var inventory_counts_after_effect: Dictionary = _snapshot_inventory_counts()
			var inventory_rolled_back := _rollback_inventory(
				inventory_counts_before,
				inventory_counts_after_effect
			)
			_equipped_item_ids_by_slot = equipment_before
			_equipped_effect_source_ids_by_slot = effect_sources_before
			_next_effect_source_id = next_effect_source_id_before
			if not inventory_rolled_back:
				_inventory_manager._end_inventory_publication_scope(
					"rollback_failed",
					false,
					true
				)
				return _failure("rollback_failed")
			_inventory_manager._end_inventory_publication_scope("failure")
			return _failure("effect_sync_failed")

	if equipment_state_changed:
		action_done.emit(action)
		_inventory_manager._queue_inventory_post_callable(
			Callable(self, "_publish_equipment_changed")
		)
	_inventory_manager._end_inventory_publication_scope("success", inventory_changed)
	return _success()


func _snapshot_inventory_counts() -> Dictionary:
	var counts: Dictionary = {}
	for item in _inventory_manager.get_items():
		var item_id: String = item["item_id"]
		counts[item_id] = (
			counts.get(item_id, 0)
			+ int(item["amount"])
		)
	return counts


func _rollback_inventory(
	counts_before: Dictionary,
	counts_after_effect: Dictionary
) -> bool:
	var removals: Dictionary = {}
	var additions: Dictionary = {}
	var item_ids: Dictionary = counts_before.duplicate()
	for item_id in counts_after_effect:
		item_ids[item_id] = true

	for item_id in item_ids:
		var count_before: int = counts_before.get(item_id, 0)
		var count_after_effect: int = counts_after_effect.get(item_id, 0)
		if count_after_effect > count_before:
			removals[item_id] = count_after_effect - count_before
		elif count_after_effect < count_before:
			additions[item_id] = count_before - count_after_effect

	if not removals.is_empty() or not additions.is_empty():
		var rollback_preflight: Dictionary = _inventory_manager.preflight_transfer_batch(
			removals,
			additions
		)
		if not rollback_preflight["ok"]:
			return false

		_inventory_manager.commit_transfer_batch(
			removals,
			additions
		)

	for item_id in item_ids:
		if _inventory_manager.get_item_count(item_id) != counts_before.get(item_id, 0):
			return false
	return true


func _reset_to_default_slots() -> void:
	_slot_types = _DEFAULT_SLOT_TYPES.duplicate()
	_equipped_item_ids_by_slot = {}
	_equipped_effect_source_ids_by_slot = {}
	_next_effect_source_id = 1
	for slot_id in _slot_types:
		_equipped_item_ids_by_slot[slot_id] = ""
		_equipped_effect_source_ids_by_slot[slot_id] = ""


func _build_effect_source_ids(resulting_equipment: Dictionary) -> Dictionary:
	var resulting_sources: Dictionary = {}
	var bow_source_id := _get_existing_bow_source_id(resulting_equipment)
	if resulting_equipment.get("weapon_1", "") == _BOW_ITEM_ID and bow_source_id.is_empty():
		bow_source_id = _new_effect_source_id(_BOW_ITEM_ID)

	for slot_id in resulting_equipment:
		var item_id: String = resulting_equipment[slot_id]
		if item_id.is_empty():
			resulting_sources[slot_id] = ""
		elif item_id == _BOW_ITEM_ID:
			resulting_sources[slot_id] = bow_source_id
		elif (
			_equipped_item_ids_by_slot.get(slot_id, "") == item_id
			and not _equipped_effect_source_ids_by_slot.get(slot_id, "").is_empty()
		):
			resulting_sources[slot_id] = _equipped_effect_source_ids_by_slot[slot_id]
		else:
			resulting_sources[slot_id] = _new_effect_source_id(item_id)
	return resulting_sources


func _get_existing_bow_source_id(resulting_equipment: Dictionary) -> String:
	if resulting_equipment.get("weapon_1", "") != _BOW_ITEM_ID:
		return ""
	for slot_id in ["weapon_1", "weapon_2"]:
		if _equipped_item_ids_by_slot.get(slot_id, "") == _BOW_ITEM_ID:
			return _equipped_effect_source_ids_by_slot.get(slot_id, "")
	return ""


func _new_effect_source_id(item_id: String) -> String:
	var source_id := "%s_instance_%d" % [item_id, _next_effect_source_id]
	_next_effect_source_id += 1
	return source_id


func _sync_player_effects() -> Dictionary:
	var effects_by_source: Dictionary = {}
	var processed_sources: Dictionary = {}
	for slot_id in _equipped_item_ids_by_slot:
		var item_id: String = _equipped_item_ids_by_slot[slot_id]
		var item_source_id: String = _equipped_effect_source_ids_by_slot[slot_id]
		if item_id.is_empty() or processed_sources.has(item_source_id):
			continue
		processed_sources[item_source_id] = true

		var lookup: Dictionary = _item_database.get_item_definition(item_id)
		if not lookup["ok"]:
			return _failure("invalid_item")
		var definition: ItemData = lookup["definition"]
		for effect_index in range(definition.effects.size()):
			var effect: Variant = definition.effects[effect_index]
			if Player.is_combat_stat_effect(effect):
				continue
			effects_by_source["%s_effect_%d" % [item_source_id, effect_index]] = effect

	var result: Dictionary = _player.set_max_hp_effects(effects_by_source)
	if not (result is Dictionary) or not result.get("ok", false):
		return _failure("effect_sync_failed")
	if _player.has_method("set_equipment_combat_stats"):
		_player.set_equipment_combat_stats(get_combat_stat_totals())
	return _success()


func _validate_resulting_effects(resulting_equipment: Dictionary) -> Dictionary:
	var effects_by_source: Dictionary = {}
	var bow_processed := false
	for slot_id in resulting_equipment:
		var item_id: String = resulting_equipment[slot_id]
		if item_id.is_empty() or (item_id == _BOW_ITEM_ID and bow_processed):
			continue
		if item_id == _BOW_ITEM_ID:
			bow_processed = true

		var lookup: Dictionary = _item_database.get_item_definition(item_id)
		assert(lookup["ok"], "Equipped item must have a definition")
		var definition: ItemData = lookup["definition"]
		for effect_index in range(definition.effects.size()):
			var effect: Variant = definition.effects[effect_index]
			if Player.is_combat_stat_effect(effect):
				continue
			effects_by_source["preflight_%s_%d" % [slot_id, effect_index]] = effect
	return _player.validate_max_hp_effects(effects_by_source)


func _on_run_started(_seed: int, _dungeon: Dictionary) -> void:
	var equipment_state_changed := false
	for item_id in _equipped_item_ids_by_slot.values():
		if not item_id.is_empty():
			equipment_state_changed = true
			break
	var slots_changed := _slot_types != _DEFAULT_SLOT_TYPES
	if equipment_state_changed or slots_changed:
		_reset_to_default_slots()
		if is_instance_valid(_player) and _player.has_method("set_equipment_combat_stats"):
			_player.set_equipment_combat_stats({})
		call_deferred(
			"_publish_run_reset_signals",
			equipment_state_changed,
			slots_changed
		)
	# Apply the reset before Main sets up the player on the new floor.
	_sync_player_visual()


func _publish_run_reset_signals(
	equipment_state_changed: bool,
	slots_changed: bool
) -> void:
	if equipment_state_changed:
		equipment_changed.emit()
	if slots_changed:
		equipment_slots_changed.emit()


func _publish_equipment_changed() -> void:
	equipment_changed.emit()


func _success() -> Dictionary:
	return {"ok": true, "error": ""}


func _failure(error: String) -> Dictionary:
	return {"ok": false, "error": error}
