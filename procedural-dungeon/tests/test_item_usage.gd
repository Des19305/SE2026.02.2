extends "res://tests/test_case.gd"

const InventoryManagerScript := preload("res://scripts/inventory/inventory_manager.gd")
const ItemDataScript := preload("res://scripts/inventory/item_data.gd")
const ItemDatabaseScript := preload("res://scripts/inventory/item_database.gd")
const EquipmentManagerScript := preload("res://scripts/inventory/equipment_manager.gd")
const PlayerScript := preload("res://scenes/player/player.gd")
const RunManagerScript := preload("res://scripts/run_management/run_manager.gd")

class FailingPlayer extends Player:
	func heal(_amount: int) -> Dictionary:
		return {"ok": false, "error": "Test healing failure"}


class CallbackAddingFailingPlayer extends Player:
	var inventory_manager

	func heal(_amount: int) -> Dictionary:
		inventory_manager.add_item("potion", 1)
		return {"ok": false, "error": "Test healing failure"}


class NestedRejectedEquipmentPlayer extends Player:
	var equipment_manager
	var triggered: bool = false

	func heal(amount: int) -> Dictionary:
		if not triggered:
			triggered = true
			equipment_manager.equip_item("vital_armor", "armor")
		return super.heal(amount)

	func validate_max_hp_effects(_effects_by_source: Dictionary) -> Dictionary:
		return {"ok": true, "error": ""}

	func set_max_hp_effects(_effects_by_source: Dictionary) -> Dictionary:
		return {"ok": false, "error": "effect_sync_rejected"}


var item_database
var run_manager: Node
var inventory_manager
var player: Player
var inventory_events: Array = []
var item_use_events: Array = []


func before_each() -> void:
	item_database = ItemDatabaseScript.new()
	run_manager = RunManagerScript.new()
	inventory_manager = InventoryManagerScript.new(item_database, run_manager)
	inventory_manager.inventory_changed.connect(
		func(items: Array) -> void: inventory_events.append(items)
	)
	inventory_manager.item_used.connect(
		func(item_id: String, result: Dictionary) -> void:
			item_use_events.append({"item_id": item_id, "result": result})
	)

	_register_definition("potion", "consumable", [{"type": "heal", "value": 25}])
	_register_definition("material", "material", [{"type": "heal", "value": 25}])
	_register_definition("unsupported", "consumable", [{"type": "damage", "value": 25}])
	_register_definition(
		"multiple_effects",
		"consumable",
		[{"type": "heal", "value": 25}, {"type": "heal", "value": 5}]
	)
	_register_definition("malformed_effect", "consumable", ["heal"])
	_register_definition("missing_value", "consumable", [{"type": "heal"}])
	_register_definition("unexpected_key", "consumable", [{"type": "heal", "bonus": 25}])


func after_each() -> void:
	if is_instance_valid(player):
		player.free()
	run_manager.free()


func test_successful_healing_consumes_exactly_one_item_and_emits_signals() -> void:
	player = _player_at(70)
	check(inventory_manager.add_item("potion", 2), "initial potion add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", player)

	check_eq(result, {
		"ok": true,
		"error": "",
		"item_id": "potion",
		"consumed": true,
	}, "successful use result")
	check_eq(player.get_current_hp(), 95, "healed HP")
	check_eq(inventory_manager.get_item_count("potion"), 1, "exactly one potion consumed")
	check_eq(inventory_events.size(), 1, "successful removal signal count")
	check_eq(inventory_events[0], [{"item_id": "potion", "amount": 1}], "updated inventory payload")
	_assert_item_used("potion", result)


func test_healing_clamps_at_max_hp_and_consumes_one_item() -> void:
	player = _player_at(90)
	check(inventory_manager.add_item("potion", 2), "initial potion add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", player)

	check(result["ok"], "clamped healing should succeed")
	check_eq(player.get_current_hp(), 100, "healing must clamp to Max HP")
	check_eq(inventory_manager.get_item_count("potion"), 1, "one potion consumed")
	check_eq(inventory_events.size(), 1, "successful removal emits once")
	_assert_item_used("potion", result)


func test_unknown_item_fails_without_state_changes() -> void:
	player = _player_at(70)
	var health_events: Array = []
	player.health_changed.connect(
		func(current_hp: int, max_hp: int) -> void: health_events.append([current_hp, max_hp])
	)

	var result: Dictionary = inventory_manager.use_item("missing", player)

	_assert_failure(result, "invalid_item", "missing")
	check_eq(player.get_current_hp(), 70, "unknown item must not heal")
	check_eq(health_events, [], "unknown item must not emit health_changed")
	check_eq(inventory_manager.get_item_count("missing"), 0, "unknown item count")
	check_eq(inventory_events.size(), 0, "unknown item must not emit inventory_changed")
	_assert_item_used("missing", result)


func test_invalid_user_fails_without_state_changes() -> void:
	player = _player_at(70)
	check(inventory_manager.add_item("potion", 1), "initial potion add")
	inventory_events.clear()
	var invalid_user := Node.new()

	var result: Dictionary = inventory_manager.use_item("potion", invalid_user)

	invalid_user.free()
	_assert_failure(result, "invalid_user", "potion")
	check_eq(player.get_current_hp(), 70, "invalid user must not heal")
	check_eq(inventory_manager.get_item_count("potion"), 1, "invalid user must not consume")
	check_eq(inventory_events.size(), 0, "invalid user must not emit inventory_changed")
	_assert_item_used("potion", result)


func test_item_not_owned_fails_without_state_changes() -> void:
	player = _player_at(70)

	var result: Dictionary = inventory_manager.use_item("potion", player)

	_assert_failure(result, "item_not_owned", "potion")
	check_eq(player.get_current_hp(), 70, "unowned item must not heal")
	check_eq(inventory_events.size(), 0, "unowned item must not emit inventory_changed")
	_assert_item_used("potion", result)


func test_wrong_item_type_fails_without_state_changes() -> void:
	player = _player_at(70)
	check(inventory_manager.add_item("material", 1), "initial material add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("material", player)

	_assert_failure(result, "item_not_usable", "material")
	check_eq(player.get_current_hp(), 70, "wrong item type must not heal")
	check_eq(inventory_manager.get_item_count("material"), 1, "wrong item type must not consume")
	check_eq(inventory_events.size(), 0, "wrong item type must not emit inventory_changed")
	_assert_item_used("material", result)


func test_unsupported_effect_shapes_fail_without_state_changes() -> void:
	player = _player_at(70)
	for item_id in ["unsupported", "multiple_effects", "malformed_effect"]:
		check(inventory_manager.add_item(item_id, 1), "initial %s add" % item_id)
	inventory_events.clear()

	for item_id in ["unsupported", "multiple_effects", "malformed_effect"]:
		var result: Dictionary = inventory_manager.use_item(item_id, player)
		_assert_failure(result, "item_not_usable", item_id)
		check_eq(inventory_manager.get_item_count(item_id), 1, "%s must remain owned" % item_id)

	check_eq(player.get_current_hp(), 70, "unsupported effects must not heal")
	check_eq(inventory_events.size(), 0, "unsupported effects must not emit inventory_changed")
	check_eq(item_use_events.size(), 3, "each unsupported attempt emits item_used")


func test_unexpected_healing_effect_key_is_not_usable() -> void:
	player = _player_at(70)
	check(inventory_manager.add_item("unexpected_key", 1), "initial item add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("unexpected_key", player)

	_assert_failure(result, "item_not_usable", "unexpected_key")
	check_eq(player.get_current_hp(), 70, "unsupported key must not heal")
	check_eq(inventory_manager.get_item_count("unexpected_key"), 1, "unsupported key must not consume")
	check_eq(inventory_events.size(), 0, "unsupported key must not emit inventory_changed")
	_assert_item_used("unexpected_key", result)


func test_malformed_and_nonpositive_healing_values_fail() -> void:
	player = _player_at(70)
	var invalid_values: Array = [0, -1, 25.0, "25", true]
	var item_ids: Array[String] = []
	for index in range(invalid_values.size()):
		var item_id := "invalid_value_%d" % index
		item_ids.append(item_id)
		_register_definition(
			item_id,
			"consumable",
			[{"type": "heal", "value": invalid_values[index]}]
		)
		check(inventory_manager.add_item(item_id, 1), "initial %s add" % item_id)
	check(inventory_manager.add_item("missing_value", 1), "initial missing value add")
	inventory_events.clear()

	for item_id in item_ids + ["missing_value"]:
		var result: Dictionary = inventory_manager.use_item(item_id, player)
		_assert_failure(result, "effect_failed", item_id)
		check_eq(inventory_manager.get_item_count(item_id), 1, "%s must remain owned" % item_id)

	check_eq(player.get_current_hp(), 70, "invalid effects must not heal")
	check_eq(inventory_events.size(), 0, "invalid effects must not emit inventory_changed")
	check_eq(item_use_events.size(), item_ids.size() + 1, "each invalid attempt emits item_used")


func test_full_hp_failure_maps_to_hp_full_without_consumption() -> void:
	player = _player_at(100)
	var health_events: Array = []
	player.health_changed.connect(
		func(current_hp: int, max_hp: int) -> void: health_events.append([current_hp, max_hp])
	)
	check(inventory_manager.add_item("potion", 1), "initial potion add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", player)

	_assert_failure(result, "hp_full", "potion")
	check_eq(player.get_current_hp(), 100, "full HP must remain unchanged")
	check_eq(health_events, [], "full HP failure must not emit health_changed")
	check_eq(inventory_manager.get_item_count("potion"), 1, "full HP failure must preserve item")
	check_eq(inventory_events.size(), 0, "full HP failure must not emit inventory_changed")
	_assert_item_used("potion", result)


func test_other_player_heal_failure_maps_to_effect_failed() -> void:
	player = FailingPlayer.new()
	player._current_hp = 70
	check(inventory_manager.add_item("potion", 1), "initial potion add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", player)

	_assert_failure(result, "effect_failed", "potion")
	check_eq(player.get_current_hp(), 70, "failed healing must not change HP")
	check_eq(inventory_manager.get_item_count("potion"), 1, "failed healing must preserve item")
	check_eq(inventory_events.size(), 0, "failed healing must not emit inventory_changed")
	_assert_item_used("potion", result)


func test_failed_use_preserves_nested_same_item_addition() -> void:
	player = CallbackAddingFailingPlayer.new()
	player.inventory_manager = inventory_manager
	player._current_hp = 70
	check(inventory_manager.add_item("potion", 1), "initial potion add")
	inventory_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", player)

	check_eq(result["ok"], false, "nested potion addition does not make healing succeed")
	check_eq(result["error"], "effect_failed", "healing failure remains effect_failed")
	check_eq(result["consumed"], true, "outer use reports the nested final state")
	check_eq(inventory_manager.get_item_count("potion"), 2, "compensation preserves nested potion addition")
	check_eq(inventory_events.size(), 1, "nested final potion state publishes once")
	check_eq(inventory_events[0], [{"item_id": "potion", "amount": 2}], "final potion snapshot")
	_assert_item_used("potion", result)


func test_successful_use_with_nested_rejected_equipment() -> void:
	var nested_player := NestedRejectedEquipmentPlayer.new()
	nested_player._current_hp = 70
	var old_player := player
	if is_instance_valid(old_player):
		old_player.free()
	player = nested_player

	var definition: ItemData = ItemDataScript.new()
	definition.id = "vital_armor"
	definition.name = "Vital Armor"
	definition.description = "Test equipment"
	definition.icon = null
	definition.category = "Equipment"
	definition.item_type = "equipment"
	definition.tags = []
	definition.allowed_slot_types = ["armor"]
	definition.slots_required = 1
	definition.effects = [{
		"type": "stat",
		"stat": "max_hp",
		"operation": "add",
		"value": 20,
		"hp_behavior": "increase_max_and_current",
	}]
	definition.stackable = false
	definition.max_stack = 1
	check(item_database.register_definition(definition)["ok"], "register nested equipment")

	check(inventory_manager.add_item("potion", 1), "add potion")
	check(inventory_manager.add_item("vital_armor", 1), "add armor")
	var equipment_manager := EquipmentManagerScript.new(
		item_database,
		inventory_manager,
		run_manager,
		nested_player
	)
	nested_player.equipment_manager = equipment_manager
	var equipment_events: Array = []
	equipment_manager.equipment_changed.connect(
		func() -> void:
			equipment_events.append(true)
	)
	inventory_events.clear()
	item_use_events.clear()

	var result: Dictionary = inventory_manager.use_item("potion", nested_player)

	check_eq(result["ok"], true, "nested rejected equip does not reject successful use")
	check_eq(result["consumed"], true, "successful use consumes potion")
	check_eq(inventory_manager.get_item_count("potion"), 0, "potion consumed despite nested rejection")
	check_eq(inventory_manager.get_item_count("vital_armor"), 1, "rejected equip restores armor")
	check_eq(inventory_events.size(), 1, "successful use publishes one final Inventory snapshot")
	check_eq(inventory_events[0], [{"item_id": "vital_armor", "amount": 1}], "final Inventory snapshot")
	check_eq(equipment_events, [], "nested rejected equip emits no Equipment success")
	_assert_item_used("potion", result)


func test_reentrant_inventory_removal_no_longer_reports_item_not_owned() -> void:
	player = _player_at(70)
	check(inventory_manager.add_item("potion", 1), "initial potion add")
	inventory_events.clear()
	player.health_changed.connect(
		func(_current_hp: int, _max_hp: int) -> void:
			check(not inventory_manager.remove_item("potion", 1), "item is already consumed")
	)

	var result: Dictionary = inventory_manager.use_item("potion", player)

	check_eq(result, {
		"ok": true,
		"error": "",
		"item_id": "potion",
		"consumed": true,
	}, "healing and consumption are now consistent")
	check_eq(player.get_current_hp(), 95, "healing succeeds once")
	check_eq(inventory_manager.get_item_count("potion"), 0, "item is consumed before healing")
	check_eq(inventory_events.size(), 1, "only the successful reentrant removal emits")
	check_eq(inventory_events[0], [], "reentrant removal snapshot")
	_assert_item_used("potion", result)


func _player_at(current_hp: int) -> Player:
	var new_player: Player = PlayerScript.new()
	new_player._current_hp = current_hp
	return new_player


func _register_definition(item_id: String, item_type_value: String, effects: Array) -> void:
	var definition: ItemData = ItemDataScript.new()
	definition.id = item_id
	definition.name = "Test %s" % item_id
	definition.description = "Test definition"
	definition.icon = null
	definition.category = "Consumable"
	definition.item_type = item_type_value
	definition.tags = []
	definition.allowed_slot_types = []
	definition.slots_required = 0
	definition.effects = effects
	definition.stackable = true
	definition.max_stack = 10

	var result: Dictionary = item_database.register_definition(definition)
	check(result["ok"], "definition registration failed: %s" % result["error"])


func _assert_failure(result: Dictionary, error: String, item_id: String) -> void:
	check_eq(result, {
		"ok": false,
		"error": error,
		"item_id": item_id,
		"consumed": false,
	}, "failed use result")


func _assert_item_used(item_id: String, result: Dictionary) -> void:
	check_eq(item_use_events.size(), 1, "item_used signal count")
	if item_use_events.is_empty():
		return

	check_eq(item_use_events[0]["item_id"], item_id, "item_used item ID")
	check_eq(item_use_events[0]["result"], result, "item_used result payload")
	check(item_use_events[0]["result"].is_read_only(), "item_used payload must be read-only")
