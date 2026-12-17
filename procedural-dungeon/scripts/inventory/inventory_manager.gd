class_name InventoryManager
extends RefCounted

signal inventory_changed(items: Array)
signal item_used(item_id: String, result: Dictionary)
signal deferred_effect_applied(request_id: int, item_id: String, result: Dictionary)
signal deferred_effect_failed(request_id: int, item_id: String, result: Dictionary)
signal action_done(action: Dictionary)

const _INITIAL_CAPACITY := 12
const MAX_CONSUMABLE_STACK := 3
const _UPGRADE_AMOUNT := 2
const _MAX_CAPACITY_UPGRADES := 2

var can_change_items_checker: Callable

var _item_database: ItemDatabase
var _run_manager: Node
var _item_counts: Dictionary = {}
var _max_slots: int = _INITIAL_CAPACITY
var _capacity_upgrade_count: int = 0
var _deferred_effect_queue: Array[Dictionary] = []
var _deferred_request_sequence: int = 0
var _deferred_generation: int = 0
var _deferred_flush_active: bool = false
var _inventory_mutation_version: int = 0
var _inventory_publication_frames: Array[Dictionary] = []
var _inventory_dispatch_queue: Array[Dictionary] = []
var _inventory_dispatch_active: bool = false


func _init(item_database: ItemDatabase, run_manager: Node) -> void:
	assert(item_database != null, "InventoryManager requires an ItemDatabase")
	assert(run_manager != null, "InventoryManager requires a RunManager")

	_item_database = item_database
	_run_manager = run_manager
	_run_manager.connect(&"run_started", _on_run_started)


func add_item(item_id: String, amount: int = 1) -> bool:
	if amount <= 0:
		return false

	var lookup: Dictionary = _item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return false

	var definition: ItemData = lookup["definition"]
	var current_amount: int = get_item_count(item_id)
	var current_slots := _slots_for_amount(current_amount, definition)
	var updated_slots := _slots_for_amount(current_amount + amount, definition)
	var resulting_used_slots := get_used_slots() - current_slots + updated_slots
	if resulting_used_slots > _max_slots:
		return false

	_item_counts[item_id] = current_amount + amount
	_inventory_mutation_version += 1
	_emit_inventory_changed()
	return true


## Adds up to [param amount] of [param item_id], filling existing stacks up to
## max_stack before using empty slots. Returns {"ok": bool, "error": String,
## "added": int, "remainder": int}.
func add_item_with_remainder(item_id: String, amount: int = 1) -> Dictionary:
	if amount <= 0:
		return {"ok": false, "error": "invalid_amount", "added": 0, "remainder": maxi(amount, 0)}

	var lookup: Dictionary = _item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return {"ok": false, "error": "invalid_item", "added": 0, "remainder": amount}

	var definition: ItemData = lookup["definition"]
	var effective_max_stack: int = _effective_max_stack(definition)
	var current_amount: int = get_item_count(item_id)
	var remainder_in_current_stack: int = 0
	if current_amount > 0 and (current_amount % effective_max_stack) != 0:
		remainder_in_current_stack = effective_max_stack - (current_amount % effective_max_stack)

	var free_slots: int = maxi(_max_slots - get_used_slots(), 0)
	var max_addable: int = remainder_in_current_stack + free_slots * effective_max_stack
	var added: int = mini(amount, max_addable)
	var remainder: int = amount - added
	if added <= 0:
		return {"ok": false, "error": "inventory_full", "added": 0, "remainder": amount}

	_item_counts[item_id] = current_amount + added
	_inventory_mutation_version += 1
	_emit_inventory_changed()
	return {"ok": true, "error": "", "added": added, "remainder": remainder}


func _effective_max_stack(definition: ItemData) -> int:
	if not definition.stackable:
		return 1
	if definition.item_type == "consumable":
		return mini(definition.max_stack, MAX_CONSUMABLE_STACK)
	return maxi(definition.max_stack, 1)


func remove_item(item_id: String, amount: int = 1) -> bool:
	if not can_change_items():
		return false
	var lookup: Dictionary = _item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return false

	if amount <= 0:
		return false

	var current_amount: int = get_item_count(item_id)
	if current_amount < amount:
		return false

	var updated_amount := current_amount - amount
	if updated_amount == 0:
		_item_counts.erase(item_id)
	else:
		_item_counts[item_id] = updated_amount

	_inventory_mutation_version += 1
	action_done.emit({"type": "drop", "item": item_id, "amount": amount})
	_emit_inventory_changed()
	return true


func preflight_transfer_batch(removals: Dictionary, additions: Dictionary) -> Dictionary:
	var batch: Dictionary = _build_transfer_batch(removals, additions)
	return {"ok": batch["ok"], "error": batch["error"]}


func commit_transfer_batch(removals: Dictionary, additions: Dictionary) -> bool:
	var batch: Dictionary = _build_transfer_batch(removals, additions)
	assert(batch["ok"], "Batch transfer commit requires a successful, unchanged preflight")

	var final_counts: Dictionary = batch["item_counts"]
	var changed := _item_counts != final_counts
	if changed:
		_item_counts = final_counts
		_inventory_mutation_version += 1
	return changed


func publish_transfer_batch(changed: bool) -> void:
	if changed:
		_emit_inventory_changed()


func can_change_items() -> bool:
	return not can_change_items_checker.is_valid() or can_change_items_checker.call()


func use_item(item_id: String, user: Node, hotbar_slot: int = -1) -> Dictionary:
	var result := {
		"ok": false,
		"error": "",
		"item_id": item_id,
		"consumed": false,
	}
	if not can_change_items():
		result["error"] = "replay_active"
		return result
	var validation: Dictionary = _validate_consumable_request(item_id, user)
	if not validation["ok"]:
		result["error"] = validation["error"]
		return _finish_item_use(item_id, result)

	var player: Player = user
	if player.get_current_hp() >= player.get_max_hp():
		result["error"] = "hp_full"
		return _finish_item_use(item_id, result)

	var preflight: Dictionary = preflight_transfer_batch(
		{item_id: 1},
		{}
	)
	if not preflight["ok"]:
		result["error"] = "item_not_owned"
		return _finish_item_use(item_id, result)

	var use_generation := _deferred_generation
	var count_before_use: int = get_item_count(item_id)
	_begin_inventory_publication_scope("use")
	commit_transfer_batch({item_id: 1}, {})
	var count_after_consumption: int = get_item_count(item_id)

	var healing_effect: Dictionary = validation["effect"]
	var heal_result: Dictionary = player.heal(healing_effect["value"])

	if _deferred_generation != use_generation:
		_end_inventory_publication_scope("failure")
		result["ok"] = false
		result["error"] = "run_reset"
		result["consumed"] = true
		return result.duplicate(true)

	if heal_result.get("ok", false):
		result["ok"] = true
		result["consumed"] = true
		_record_consumable_action(item_id, hotbar_slot, false)
		_finish_item_use(item_id, result, use_generation)
		_end_inventory_publication_scope("success", true)

		if _deferred_generation != use_generation:
			result["ok"] = false
			result["error"] = "run_reset"
			result["consumed"] = true
			return result.duplicate(true)

		return result

	if _deferred_generation != use_generation:
		_end_inventory_publication_scope("failure")
		result["error"] = "run_reset"
		result["consumed"] = true
		return result.duplicate(true)

	var healing_error := str(heal_result.get("error", "effect_failed"))
	result["error"] = "hp_full" if healing_error == "hp_full" or player.get_current_hp() >= player.get_max_hp() else "effect_failed"

	var current_count: int = get_item_count(item_id)
	var nested_delta: int = current_count - count_after_consumption
	var target_count: int = count_before_use + nested_delta
	var compensation_applied := false

	if target_count != current_count:
		var compensating_removals: Dictionary = {}
		var compensating_additions: Dictionary = {}
		if current_count > target_count:
			compensating_removals[item_id] = current_count - target_count
		elif target_count > current_count:
			compensating_additions[item_id] = target_count - current_count

		var restore_preflight: Dictionary = preflight_transfer_batch(
			compensating_removals,
			compensating_additions
		)
		if restore_preflight["ok"]:
			commit_transfer_batch(compensating_removals, compensating_additions)
			compensation_applied = get_item_count(item_id) == target_count
		result["consumed"] = not (compensation_applied and target_count == count_before_use)
	else:
		result["consumed"] = current_count != count_before_use

	if not compensation_applied and target_count != current_count:
		result["consumed"] = true

	if _deferred_generation != use_generation:
		_end_inventory_publication_scope("failure")
		result["error"] = "run_reset"
		result["consumed"] = true
		return result.duplicate(true)

	_finish_item_use(item_id, result, use_generation)
	_end_inventory_publication_scope("failure")
	return result


func queue_consumable_use(item_id: String, user: Node, hotbar_slot: int = -1) -> Dictionary:
	if not can_change_items():
		return _deferred_rejected_result(item_id, "replay_active")
	var validation: Dictionary = _validate_consumable_request(item_id, user)
	if not validation["ok"]:
		return _deferred_rejected_result(
			item_id,
			validation["error"]
		)

	var player: Player = user
	if player.get_current_hp() >= player.get_max_hp():
		return _deferred_rejected_result(item_id, "hp_full")

	var preflight: Dictionary = preflight_transfer_batch(
		{item_id: 1},
		{}
	)
	if not preflight["ok"]:
		return _deferred_rejected_result(item_id, "item_not_owned")

	var request_generation := _deferred_generation
	commit_transfer_batch({item_id: 1}, {})

	_deferred_request_sequence += 1
	var effect: Dictionary = validation["effect"].duplicate(true)
	var entry: Dictionary = {
		"run_generation": request_generation,
		"request_id": _deferred_request_sequence,
		"item_id": item_id,
		"effect": effect,
	}
	_deferred_effect_queue.append(entry)

	_record_consumable_action(item_id, hotbar_slot, true)
	publish_transfer_batch(true)

	if _deferred_generation != request_generation:
		return _run_reset_deferred_result(item_id)

	var accepted: Dictionary = {
		"ok": true,
		"error": "",
		"item_id": item_id,
		"consumed": true,
		"queued": true,
		"applied": false,
		"request_id": _deferred_request_sequence,
	}
	var accepted_snapshot: Dictionary = accepted.duplicate(true)
	_finish_item_use(item_id, accepted_snapshot)

	if _deferred_generation != request_generation:
		return _run_reset_deferred_result(item_id)

	return accepted.duplicate(true)


func _record_consumable_action(item_id: String, hotbar_slot: int, deferred: bool) -> void:
	if hotbar_slot >= 0:
		action_done.emit({"type": "hotbar_use", "slot": hotbar_slot, "deferred": deferred})
	else:
		action_done.emit({"type": "queue_use" if deferred else "use", "item": item_id})


func flush_deferred_effects(user: Node) -> Dictionary:
	var can_flush := can_change_items()
	if _deferred_flush_active or not can_flush:
		return {
			"ok": false,
			"error": "flush_already_in_progress" if can_flush else "replay_active",
			"applied": [],
			"failed": [],
			"remaining": _deferred_effect_queue.size(),
		}

	_deferred_flush_active = true
	var flush_generation := _deferred_generation
	var applied: Array = []
	var failed: Array = []
	if not _deferred_effect_queue.is_empty():
		action_done.emit({"type": "flush_uses"})

	while not _deferred_effect_queue.is_empty():
		if _deferred_generation != flush_generation:
			break

		var entry: Dictionary = _deferred_effect_queue.front()
		if entry["run_generation"] != flush_generation:
			break

		var result: Dictionary
		if not is_instance_valid(user) or not (user is Player):
			result = _failed_deferred_result(entry, "invalid_user")
		else:
			var player: Player = user
			if player.get_current_hp() >= player.get_max_hp():
				result = _failed_deferred_result(entry, "hp_full")
			else:
				var effect: Dictionary = entry["effect"]
				var heal_result: Dictionary = player.heal(effect["value"])

				if _deferred_generation != flush_generation:
					break

				if heal_result.get("ok", false):
					result = _applied_deferred_result(entry)
				else:
					var heal_error := str(heal_result.get("error", "effect_failed"))
					result = _failed_deferred_result(
						entry,
						"effect_failed" if heal_error != "hp_full" else "hp_full"
					)

		if not _remove_deferred_head(
			flush_generation,
			entry["request_id"]
		):
			break

		var independent_result: Dictionary = result.duplicate(true)
		if independent_result["ok"]:
			applied.append(independent_result.duplicate(true))
			var applied_payload: Dictionary = independent_result.duplicate(true)
			applied_payload.make_read_only()
			deferred_effect_applied.emit(
				entry["request_id"],
				entry["item_id"],
				applied_payload
			)
		else:
			failed.append(independent_result.duplicate(true))
			var failed_payload: Dictionary = independent_result.duplicate(true)
			failed_payload.make_read_only()
			deferred_effect_failed.emit(
				entry["request_id"],
				entry["item_id"],
				failed_payload
			)

		if _deferred_generation != flush_generation:
			break

	_deferred_flush_active = false

	var run_reset_during_flush := _deferred_generation != flush_generation
	return {
		"ok": false if run_reset_during_flush or not failed.is_empty() else true,
		"error": (
			"run_reset"
			if run_reset_during_flush
			else "deferred_effect_failures" if not failed.is_empty()
			else ""
		),
		"applied": applied,
		"failed": failed,
		"remaining": _deferred_effect_queue.size(),
	}


func get_deferred_effect_count() -> int:
	return _deferred_effect_queue.size()


func get_items() -> Array:
	var snapshot: Array = []
	var item_ids: Array = _item_counts.keys()
	item_ids.sort()

	for item_id in item_ids:
		var lookup: Dictionary = _item_database.get_item_definition(item_id)
		assert(lookup["ok"], "Registered Inventory item must have a definition")
		var definition: ItemData = lookup["definition"]
		var remaining_amount: int = _item_counts[item_id]

		var effective_max_stack: int = _effective_max_stack(definition)
		while remaining_amount > 0:
			var stack_amount: int = min(remaining_amount, effective_max_stack)
			snapshot.append({
				"item_id": item_id,
				"amount": stack_amount,
			})
			remaining_amount -= stack_amount

	return snapshot


func get_item_count(item_id: String) -> int:
	return _item_counts.get(item_id, 0)


func get_max_slots() -> int:
	return _max_slots


func get_used_slots() -> int:
	var used_slots := 0
	for item_id in _item_counts:
		var lookup: Dictionary = _item_database.get_item_definition(item_id)
		assert(lookup["ok"], "Registered Inventory item must have a definition")
		var definition: ItemData = lookup["definition"]
		used_slots += _slots_for_amount(_item_counts[item_id], definition)
	return used_slots


func upgrade_capacity() -> Dictionary:
	if _capacity_upgrade_count >= _MAX_CAPACITY_UPGRADES:
		return {
			"ok": false,
			"error": "Inventory capacity upgrade limit reached",
		}

	_max_slots += _UPGRADE_AMOUNT
	_capacity_upgrade_count += 1
	_inventory_mutation_version += 1
	_emit_inventory_changed()
	return {"ok": true, "error": ""}


func _validate_consumable_request(item_id: String, user: Node) -> Dictionary:
	var lookup: Dictionary = _item_database.get_item_definition(item_id)
	if not lookup["ok"]:
		return {"ok": false, "error": "invalid_item", "effect": {}}

	if not is_instance_valid(user) or not (user is Player):
		return {"ok": false, "error": "invalid_user", "effect": {}}

	if get_item_count(item_id) <= 0:
		return {"ok": false, "error": "item_not_owned", "effect": {}}

	var definition: ItemData = lookup["definition"]
	if definition.item_type != "consumable" or definition.effects.size() != 1:
		return {"ok": false, "error": "item_not_usable", "effect": {}}

	var effect: Variant = definition.effects[0]
	if not (effect is Dictionary):
		return {"ok": false, "error": "item_not_usable", "effect": {}}

	var healing_effect: Dictionary = effect
	if not healing_effect.has("type") or healing_effect["type"] != "heal":
		return {"ok": false, "error": "item_not_usable", "effect": {}}

	for key in healing_effect:
		if key != "type" and key != "value":
			return {"ok": false, "error": "item_not_usable", "effect": {}}

	if not healing_effect.has("value"):
		return {"ok": false, "error": "effect_failed", "effect": {}}

	var healing_value: Variant = healing_effect["value"]
	if typeof(healing_value) != TYPE_INT or healing_value <= 0:
		return {"ok": false, "error": "effect_failed", "effect": {}}

	return {
		"ok": true,
		"error": "",
		"effect": {
			"type": "heal",
			"value": healing_value,
		},
	}


func _deferred_rejected_result(item_id: String, error: String) -> Dictionary:
	var result := {
		"ok": false,
		"error": error,
		"item_id": item_id,
		"consumed": false,
		"queued": false,
		"applied": false,
		"request_id": 0,
	}
	_finish_item_use(item_id, result)
	return result.duplicate(true)


func _run_reset_deferred_result(item_id: String) -> Dictionary:
	return {
		"ok": false,
		"error": "run_reset",
		"item_id": item_id,
		"consumed": false,
		"queued": false,
		"applied": false,
		"request_id": 0,
	}


func _remove_deferred_head(generation: int, request_id: int) -> bool:
	if _deferred_effect_queue.is_empty():
		return false

	var entry: Dictionary = _deferred_effect_queue.front()
	if entry["run_generation"] != generation:
		return false
	if entry["request_id"] != request_id:
		return false

	_deferred_effect_queue.remove_at(0)
	return true


func _applied_deferred_result(entry: Dictionary) -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"request_id": entry["request_id"],
		"item_id": entry["item_id"],
		"consumed": true,
		"applied": true,
	}


func _failed_deferred_result(entry: Dictionary, error: String) -> Dictionary:
	return {
		"ok": false,
		"error": error,
		"request_id": entry["request_id"],
		"item_id": entry["item_id"],
		"consumed": true,
		"applied": false,
	}


func _slots_for_amount(amount: int, definition: ItemData) -> int:
	if amount <= 0:
		return 0

	var slots := ceili(float(amount) / float(_effective_max_stack(definition)))
	return slots


func _build_transfer_batch(removals: Dictionary, additions: Dictionary) -> Dictionary:
	var definitions: Dictionary = {}
	for changes in [removals, additions]:
		for item_key in changes:
			if typeof(item_key) != TYPE_STRING or item_key.is_empty():
				return _transfer_batch_failure("Item IDs must be non-empty strings")

			var amount: Variant = changes[item_key]
			if typeof(amount) != TYPE_INT or amount <= 0:
				return _transfer_batch_failure("Transfer amounts must be positive integers")

			var item_id: String = item_key
			if definitions.has(item_id):
				continue

			var lookup: Dictionary = _item_database.get_item_definition(item_id)
			if not lookup["ok"]:
				return _transfer_batch_failure(lookup["error"])
			definitions[item_id] = lookup["definition"]

	var final_counts: Dictionary = _item_counts.duplicate()
	for item_key in removals:
		var item_id: String = item_key
		var current_amount: int = final_counts.get(item_id, 0)
		var removal_amount: int = removals[item_key]
		if current_amount < removal_amount:
			return _transfer_batch_failure("Insufficient inventory quantity for %s" % item_id)

		var remaining_amount := current_amount - removal_amount
		if remaining_amount == 0:
			final_counts.erase(item_id)
		else:
			final_counts[item_id] = remaining_amount

	for item_key in additions:
		var item_id: String = item_key
		final_counts[item_id] = final_counts.get(item_id, 0) + additions[item_key]

	var used_slots := 0
	for item_key in final_counts:
		var item_id: String = item_key
		var definition: ItemData
		if definitions.has(item_id):
			definition = definitions[item_id]
		else:
			var lookup: Dictionary = _item_database.get_item_definition(item_id)
			if not lookup["ok"]:
				return _transfer_batch_failure(lookup["error"])
			definition = lookup["definition"]
		used_slots += _slots_for_amount(final_counts[item_id], definition)

	if used_slots > _max_slots:
		return _transfer_batch_failure("Inventory capacity exceeded")

	return {
		"ok": true,
		"error": "",
		"item_counts": final_counts,
	}


func _transfer_batch_failure(error: String) -> Dictionary:
	return {"ok": false, "error": error, "item_counts": {}}


func _snapshot_inventory_state() -> Dictionary:
	return {
		"item_counts": _item_counts.duplicate(true),
		"max_slots": _max_slots,
		"capacity_upgrade_count": _capacity_upgrade_count,
	}


func _begin_inventory_publication_scope(kind: String) -> void:
	_inventory_publication_frames.append({
		"kind": kind,
		"baseline": _snapshot_inventory_state(),
		"nested_pending": false,
		"pending_inventory": false,
		"correction": false,
		"post_signals": [],
	})


func _end_inventory_publication_scope(
	status: String,
	inventory_was_changed: bool = false,
	correction: bool = false
) -> void:
	if _inventory_publication_frames.is_empty():
		return

	var frame_index: int = _inventory_publication_frames.size() - 1
	var frame: Dictionary = _inventory_publication_frames[frame_index]
	_inventory_publication_frames.resize(frame_index)
	var actual_state: Dictionary = _snapshot_inventory_state()
	var state_changed: bool = actual_state != frame["baseline"]

	if status == "success":
		frame["pending_inventory"] = (
			(inventory_was_changed or frame["nested_pending"])
			and state_changed
		)
	elif status == "failure":
		frame["pending_inventory"] = (
			frame["nested_pending"]
			and state_changed
		)
	elif status == "rollback_failed":
		frame["pending_inventory"] = correction and state_changed
		frame["correction"] = correction

	if not _inventory_publication_frames.is_empty():
		var parent: Dictionary = _inventory_publication_frames[
			_inventory_publication_frames.size() - 1
		]
		if frame["pending_inventory"]:
			parent["nested_pending"] = true
		if frame["correction"]:
			parent["correction"] = true
		for post_signal in frame["post_signals"]:
			parent["post_signals"].append(post_signal)
		return

	_flush_inventory_publication_frame(frame)


func _queue_inventory_post_callable(callable: Callable) -> void:
	if not _inventory_publication_frames.is_empty():
		var frame_index: int = _inventory_publication_frames.size() - 1
		_inventory_publication_frames[frame_index]["post_signals"].append({
			"kind": "callable",
			"callable": callable,
		})
	elif _inventory_dispatch_active:
		_inventory_dispatch_queue.append({
			"kind": "callable",
			"callable": callable,
		})
	else:
		callable.call()


func _flush_inventory_publication_frame(frame: Dictionary) -> void:
	var entries: Array[Dictionary] = []
	if frame["pending_inventory"]:
		var dispatched_items: Array = get_items()
		for item in dispatched_items:
			item.make_read_only()
		dispatched_items.make_read_only()
		entries.append({
			"kind": "inventory",
			"items": dispatched_items,
		})
	for post_signal in frame["post_signals"]:
		entries.append(post_signal)

	if entries.is_empty():
		return

	if _inventory_dispatch_active:
		_inventory_dispatch_queue.append_array(entries)
		return

	_inventory_dispatch_queue.append_array(entries)
	_drain_inventory_dispatch_queue()


func _drain_inventory_dispatch_queue() -> void:
	if _inventory_dispatch_active:
		return

	_inventory_dispatch_active = true
	while not _inventory_dispatch_queue.is_empty():
		var entry: Dictionary = _inventory_dispatch_queue.pop_front()
		if entry["kind"] == "inventory":
			var items: Array = entry["items"]
			inventory_changed.emit(items)
		elif entry["kind"] == "callable":
			var callable: Callable = entry["callable"]
			callable.call()
	_inventory_dispatch_active = false


func _emit_inventory_changed() -> void:
	if not _inventory_publication_frames.is_empty():
		var frame_index: int = _inventory_publication_frames.size() - 1
		_inventory_publication_frames[frame_index]["nested_pending"] = true
		return
	if _inventory_dispatch_active:
		var dispatched_items: Array = get_items()
		for item in dispatched_items:
			item.make_read_only()
		dispatched_items.make_read_only()
		_inventory_dispatch_queue.append({
			"kind": "inventory",
			"items": dispatched_items,
		})
		return

	var items := get_items()
	for item in items:
		item.make_read_only()
	items.make_read_only()
	inventory_changed.emit(items)


func _finish_item_use(
	item_id: String,
	result: Dictionary,
	use_generation: int = -1
) -> Dictionary:
	var signal_result := result.duplicate(true)
	signal_result.make_read_only()
	_queue_inventory_post_callable(
		Callable(self, "_emit_item_used").bind(
			item_id,
			signal_result,
			use_generation
		)
	)
	return result


func _emit_item_used(
	item_id: String,
	result: Dictionary,
	use_generation: int = -1
) -> void:
	if use_generation >= 0 and _deferred_generation != use_generation:
		return
	item_used.emit(item_id, result)


func _on_run_started(_seed: int, _dungeon: Dictionary) -> void:
	_deferred_effect_queue.clear()
	_deferred_generation += 1
	_inventory_mutation_version += 1

	var state_changed := (
		not _item_counts.is_empty()
		or _max_slots != _INITIAL_CAPACITY
		or _capacity_upgrade_count != 0
	)
	if not state_changed:
		return

	_item_counts.clear()
	_max_slots = _INITIAL_CAPACITY
	_capacity_upgrade_count = 0
	call_deferred("_emit_inventory_changed")
