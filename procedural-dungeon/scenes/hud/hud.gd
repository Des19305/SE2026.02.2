class_name HUD
extends CanvasLayer

const ATTACK_STATUS_DURATION := 1.5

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
var _wired := false
var _boss: Node = null
var _boss_visible: bool = false
var _boss_title: String = "BOSS"
var _boss_hp: int = 0
var _boss_max_hp: int = 0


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
	if _attack_status_timer <= 0.0:
		return
	_attack_status_timer = maxf(_attack_status_timer - delta, 0.0)
	if _attack_status_timer == 0.0:
		_attack_status = ""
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
	if _player.has_signal("projectile_fired"):
		_player.projectile_fired.connect(_on_projectile_fired)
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


func bind_boss(boss_node: Node, title: String = "BOSS") -> void:
	if _boss != null and is_instance_valid(_boss):
		if _boss.has_signal("health_changed") and _boss.health_changed.is_connected(_on_boss_health_changed):
			_boss.health_changed.disconnect(_on_boss_health_changed)
		if _boss.has_signal("aggro_entered") and _boss.aggro_entered.is_connected(_on_boss_aggro_entered):
			_boss.aggro_entered.disconnect(_on_boss_aggro_entered)
		if _boss.has_signal("died") and _boss.died.is_connected(_on_boss_died):
			_boss.died.disconnect(_on_boss_died)

	_boss = boss_node
	_boss_title = title
	if _boss == null or not is_instance_valid(_boss):
		_boss_visible = false
		_boss_hp = 0
		_boss_max_hp = 0
		_refresh_ui()
		return

	_boss_hp = int(_boss.get_current_hp()) if _boss.has_method("get_current_hp") else 0
	_boss_max_hp = int(_boss.get_max_hp()) if _boss.has_method("get_max_hp") else 0
	if _boss.has_signal("health_changed") and not _boss.health_changed.is_connected(_on_boss_health_changed):
		_boss.health_changed.connect(_on_boss_health_changed)
	if _boss.has_signal("aggro_entered") and not _boss.aggro_entered.is_connected(_on_boss_aggro_entered):
		_boss.aggro_entered.connect(_on_boss_aggro_entered)
	if _boss.has_signal("died") and not _boss.died.is_connected(_on_boss_died):
		_boss.died.connect(_on_boss_died)

	_boss_visible = _boss.has_method("is_aggro") and bool(_boss.is_aggro()) and (
		not _boss.has_method("is_alive") or bool(_boss.is_alive())
	)
	_refresh_ui()


func show_boss_health_bar() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	if _boss.has_method("is_alive") and not bool(_boss.is_alive()):
		return
	_boss_visible = true
	_refresh_ui()


func hide_boss_health_bar() -> void:
	_boss_visible = false
	_refresh_ui()


func get_boss_bar_state() -> Dictionary:
	return {
		"visible": _boss_visible,
		"title": _boss_title,
		"current_hp": _boss_hp,
		"max_hp": _boss_max_hp,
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
	_boss_visible = false
	_refresh_initial_state()


func _on_attack_triggered(_direction: Vector2i) -> void:
	if _attack_status_timer <= 0.0 or _attack_status == "Attack: Swing":
		_attack_status = "Attack: Swing"
		_attack_status_timer = ATTACK_STATUS_DURATION
		_refresh_ui()


func _on_projectile_fired(_projectile: Node, _direction: Vector2i) -> void:
	_attack_status = "Attack: Shoot"
	_attack_status_timer = ATTACK_STATUS_DURATION
	_refresh_ui()


func _on_attack_resolved(attacker: Node, _target: Node, damage: int) -> void:
	if attacker != _player:
		return
	_attack_status = "Attack: Hit (-%d HP)" % damage
	_attack_status_timer = ATTACK_STATUS_DURATION
	_refresh_ui()


func _on_boss_health_changed(current_hp: int, max_hp: int) -> void:
	_boss_hp = current_hp
	_boss_max_hp = max_hp
	_refresh_ui()


func _on_boss_aggro_entered(_enemy: Node) -> void:
	show_boss_health_bar()


func _on_boss_died(_source: Node) -> void:
	_boss_hp = 0
	hide_boss_health_bar()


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

	var boss_banner := get_node_or_null("BossHealthBanner")
	if boss_banner != null:
		boss_banner.visible = _boss_visible
	var boss_title_label := get_node_or_null("BossHealthBanner/VBoxContainer/BossTitleLabel")
	if boss_title_label != null:
		boss_title_label.text = _boss_title
	var boss_hp_bar := get_node_or_null("BossHealthBanner/VBoxContainer/BossHPBar") as ProgressBar
	if boss_hp_bar != null:
		boss_hp_bar.max_value = maxf(float(_boss_max_hp), 1.0)
		boss_hp_bar.value = clampf(float(_boss_hp), 0.0, float(_boss_max_hp))
	var boss_hp_label := get_node_or_null("BossHealthBanner/VBoxContainer/BossHPLabel")
	if boss_hp_label != null:
		boss_hp_label.text = "%d / %d" % [_boss_hp, _boss_max_hp]
