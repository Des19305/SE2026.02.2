class_name HUD
extends CanvasLayer

const ATTACK_STATUS_DURATION := 1.5
const LOOT_STATUS_DURATION := 3.0

var _player: Player
var _equipment_manager: EquipmentManager
var _inventory_manager: InventoryManager
var _run_manager: Node
var _combat_manager: Node
var _current_hp: int = 100
var _max_hp: int = 100
var _speed_multiplier: float = 1.0
var _seed: String = "—"
var _inventory_used: int = 0
var _inventory_capacity: int = 12
var _equipment: Dictionary = {}
var _attack_status: String = ""
var _attack_status_timer: float = 0.0
var _interaction_prompt: String = ""
var _loot_status: String = ""
var _loot_status_timer: float = 0.0
var _wired := false


func _init(
	player: Player = null,
	equipment_manager: EquipmentManager = null,
	inventory_manager: InventoryManager = null,
	run_manager: Node = null
) -> void:
	if (
		player != null
		and equipment_manager != null
		and inventory_manager != null
		and run_manager != null
	):
		setup(player, equipment_manager, inventory_manager, run_manager)


func _ready() -> void:
	_refresh_ui()


func _process(delta: float) -> void:
	# Slow effects change without a signal, so poll the multiplier.
	if _player != null and is_instance_valid(_player):
		var speed_multiplier: float = _player.get_movement_speed_multiplier()
		if not is_equal_approx(speed_multiplier, _speed_multiplier):
			_speed_multiplier = speed_multiplier
			_refresh_ui()
	var status_dirty := false
	if _attack_status_timer > 0.0:
		_attack_status_timer = maxf(_attack_status_timer - delta, 0.0)
		if _attack_status_timer == 0.0:
			_attack_status = ""
			status_dirty = true
	if _loot_status_timer > 0.0:
		_loot_status_timer = maxf(_loot_status_timer - delta, 0.0)
		if _loot_status_timer == 0.0:
			_loot_status = ""
			status_dirty = true
	if status_dirty:
		_refresh_ui()


func setup(
	player: Player,
	equipment_manager: EquipmentManager,
	inventory_manager: InventoryManager,
	run_manager: Node,
	combat_manager: Node = null
) -> void:
	if _wired:
		return

	_player = player
	_equipment_manager = equipment_manager
	_inventory_manager = inventory_manager
	_run_manager = run_manager
	_combat_manager = combat_manager
	_wired = true

	_player.health_changed.connect(_refresh_hp)
	_player.max_hp_changed.connect(_refresh_max_hp)
	if _player.has_signal("attack_triggered"):
		_player.attack_triggered.connect(_on_attack_triggered)
	if _combat_manager != null and _combat_manager.has_signal("attack_resolved"):
		_combat_manager.attack_resolved.connect(_on_attack_resolved)
	_equipment_manager.equipment_changed.connect(_refresh_equipment)
	_equipment_manager.equipment_slots_changed.connect(_refresh_equipment)
	_inventory_manager.inventory_changed.connect(_refresh_inventory)
	_run_manager.run_started.connect(_on_run_started)

	_refresh_initial_state()


func get_display_state() -> Dictionary:
	var snapshot := _equipment.duplicate()
	snapshot.make_read_only()
	return {
		"current_hp": _current_hp,
		"max_hp": _max_hp,
		"seed": _seed,
		"inventory_used": _inventory_used,
		"inventory_capacity": _inventory_capacity,
		"equipment": snapshot,
	}


func _refresh_initial_state() -> void:
	_refresh_hp(_player.get_current_hp(), _player.get_max_hp())
	_refresh_inventory([])
	_refresh_equipment()
	_refresh_ui()


func _refresh_hp(current_hp: int, max_hp: int) -> void:
	_current_hp = current_hp
	_max_hp = max_hp
	_refresh_ui()


func _refresh_max_hp(max_hp: int) -> void:
	_max_hp = max_hp
	_refresh_ui()


func _refresh_equipment() -> void:
	var snapshot: Dictionary = _equipment_manager.get_equipment()
	_equipment = snapshot.duplicate()
	_refresh_ui()


func _refresh_inventory(_items: Array) -> void:
	_inventory_used = _inventory_manager.get_used_slots()
	_inventory_capacity = _inventory_manager.get_max_slots()
	_refresh_ui()


func _on_run_started(run_seed: int, _dungeon: Dictionary) -> void:
	_seed = str(run_seed)
	_attack_status = ""
	_attack_status_timer = 0.0
	_interaction_prompt = ""
	_loot_status = ""
	_loot_status_timer = 0.0
	_refresh_initial_state()


func set_interaction_prompt(prompt_text: String) -> void:
	if _interaction_prompt == prompt_text:
		return
	_interaction_prompt = prompt_text
	_refresh_ui()


func get_interaction_prompt() -> String:
	return _interaction_prompt


func show_loot_status(status_text: String) -> void:
	_loot_status = status_text
	_loot_status_timer = LOOT_STATUS_DURATION if not status_text.is_empty() else 0.0
	_refresh_ui()


func get_loot_status() -> String:
	return _loot_status


func _on_attack_triggered(_direction: Vector2i) -> void:
	if _attack_status_timer <= 0.0 or _attack_status == "Attack: Swing":
		_attack_status = "Attack: Swing"
		_attack_status_timer = ATTACK_STATUS_DURATION
		_refresh_ui()


func _on_attack_resolved(attacker: Node, _target: Node, damage: int) -> void:
	if attacker != _player:
		return
	_attack_status = "Attack: Hit (-%d HP)" % damage
	_attack_status_timer = ATTACK_STATUS_DURATION
	_refresh_ui()


func _refresh_ui() -> void:
	var hp_label := get_node_or_null("MarginContainer/VBoxContainer/HPLabel")
	if hp_label != null:
		hp_label.text = "HP: %d / %d" % [_current_hp, _max_hp]

	var speed_label := get_node_or_null("MarginContainer/VBoxContainer/SpeedLabel")
	if speed_label != null:
		speed_label.text = "Speed: %d%%" % roundi(_speed_multiplier * 100.0)

	var seed_label := get_node_or_null("MarginContainer/VBoxContainer/SeedLabel")
	if seed_label != null:
		seed_label.text = "Seed: %s" % _seed

	var inventory_label := get_node_or_null(
		"MarginContainer/VBoxContainer/InventoryLabel"
	)
	if inventory_label != null:
		inventory_label.text = "Inventory: %d / %d" % [
			_inventory_used,
			_inventory_capacity,
		]

	var equipment_label := get_node_or_null(
		"MarginContainer/VBoxContainer/EquipmentLabel"
	)
	if equipment_label != null:
		var lines: Array[String] = []
		var slot_ids: Array = _equipment.keys()
		slot_ids.sort()
		for slot_id in slot_ids:
			var item_id: String = _equipment[slot_id]
			lines.append("%s: %s" % [slot_id, item_id if item_id != "" else "—"])
		equipment_label.text = "Equipment:\n" + "\n".join(lines)

	var attack_label := get_node_or_null(
		"MarginContainer/VBoxContainer/AttackLabel"
	)
	if attack_label != null:
		attack_label.visible = not _attack_status.is_empty()
		attack_label.text = _attack_status

	var prompt_label := get_node_or_null(
		"MarginContainer/VBoxContainer/PromptLabel"
	)
	if prompt_label != null:
		prompt_label.visible = not _interaction_prompt.is_empty()
		prompt_label.text = _interaction_prompt

	var loot_label := get_node_or_null(
		"MarginContainer/VBoxContainer/LootLabel"
	)
	if loot_label != null:
		loot_label.visible = not _loot_status.is_empty()
		loot_label.text = _loot_status
