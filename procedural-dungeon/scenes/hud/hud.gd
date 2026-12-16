class_name HUD
extends CanvasLayer

const ATTACK_STATUS_DURATION := 1.5
const LOOT_STATUS_DURATION := 3.0
const BOSS_PHASE1_FILL_COLOR := Color(0.75, 0.24, 0.29, 1.0)
const BOSS_PHASE2_FILL_COLOR := Color(0.96, 0.36, 0.12, 1.0)
const BOSS_PHASE2_TITLE_COLOR := Color(1.0, 0.62, 0.36, 1.0)
const BOSS_PHASE2_TITLE_SUFFIX := " [PHASE 2]"

var _player: Player
var _equipment_manager: EquipmentManager
var _inventory_manager: InventoryManager
var _run_manager: Node
var _combat_manager: Node
var _current_hp: int = 100
var _max_hp: int = 100
var _speed_multiplier: float = 1.0
var _seed: String = "—"
## "Floor 2/3" next to the seed; empty for one-floor runs.
var _floor_text: String = ""
var _inventory_used: int = 0
var _inventory_capacity: int = 12
var _equipment: Dictionary = {}
var _attack_status: String = ""
var _attack_status_timer: float = 0.0
var _interaction_prompt: String = ""
var _loot_status: String = ""
var _loot_status_timer: float = 0.0
var _wired := false
var _boss: Node = null
var _boss_visible: bool = false
var _boss_title: String = "BOSS"
var _boss_hp: int = 0
var _boss_max_hp: int = 0
var _boss_phase: int = 1
var _boss_bar_fill_style: StyleBoxFlat = null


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
		"boss_phase": _boss_phase,
		"boss_bar_color": get_boss_bar_fill_color(),
	}


func _disconnect_boss_signals() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	if _boss.has_signal("health_changed") and _boss.health_changed.is_connected(_on_boss_health_changed):
		_boss.health_changed.disconnect(_on_boss_health_changed)
	if _boss.has_signal("aggro_entered") and _boss.aggro_entered.is_connected(_on_boss_aggro_entered):
		_boss.aggro_entered.disconnect(_on_boss_aggro_entered)
	if _boss.has_signal("phase_changed") and _boss.phase_changed.is_connected(_on_boss_phase_changed):
		_boss.phase_changed.disconnect(_on_boss_phase_changed)
	if _boss.has_signal("died") and _boss.died.is_connected(_on_boss_died):
		_boss.died.disconnect(_on_boss_died)


func _sync_boss_phase_from_node() -> int:
	if _boss != null and is_instance_valid(_boss):
		if _boss.has_method("is_phase_two") and bool(_boss.is_phase_two()):
			return 2
		if _boss.has_method("get_phase"):
			return maxi(1, int(_boss.get_phase()))
	return 1


func bind_boss(boss_node: Node, title: String = "BOSS") -> void:
	_disconnect_boss_signals()

	_boss = boss_node
	_boss_title = title
	_boss_phase = 1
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
	if _boss.has_signal("phase_changed") and not _boss.phase_changed.is_connected(_on_boss_phase_changed):
		_boss.phase_changed.connect(_on_boss_phase_changed)
	if _boss.has_signal("died") and not _boss.died.is_connected(_on_boss_died):
		_boss.died.connect(_on_boss_died)

	_boss_phase = _sync_boss_phase_from_node()
	_boss_visible = _boss.has_method("is_aggro") and bool(_boss.is_aggro()) and (
		not _boss.has_method("is_alive") or bool(_boss.is_alive())
	)
	_refresh_ui()


func show_boss_health_bar() -> void:
	if _boss == null or not is_instance_valid(_boss):
		return
	if _boss.has_method("is_alive") and not bool(_boss.is_alive()):
		return
	_boss_phase = _sync_boss_phase_from_node()
	_boss_visible = true
	_refresh_ui()


func hide_boss_health_bar() -> void:
	_boss_visible = false
	_boss_phase = 1
	if _boss == null or not is_instance_valid(_boss) or (_boss.has_method("is_alive") and not bool(_boss.is_alive())):
		_disconnect_boss_signals()
		_boss = null
	_refresh_ui()


func set_boss_phase(phase: int) -> void:
	var normalized_phase: int = 2 if phase >= 2 else 1
	if _boss_phase == normalized_phase:
		return
	_boss_phase = normalized_phase
	_refresh_ui()


func get_boss_bar_phase() -> int:
	return _boss_phase


func get_boss_bar_fill_color() -> Color:
	return BOSS_PHASE2_FILL_COLOR if _boss_phase >= 2 else BOSS_PHASE1_FILL_COLOR


func _get_boss_display_title() -> String:
	return _boss_title + BOSS_PHASE2_TITLE_SUFFIX if _boss_phase >= 2 else _boss_title


func get_boss_bar_state() -> Dictionary:
	return {
		"visible": _boss_visible,
		"title": _get_boss_display_title(),
		"base_title": _boss_title,
		"phase": _boss_phase,
		"fill_color": get_boss_bar_fill_color(),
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
	_interaction_prompt = ""
	_loot_status = ""
	_loot_status_timer = 0.0
	_disconnect_boss_signals()
	_boss = null
	_boss_visible = false
	_boss_phase = 1
	_boss_hp = 0
	_boss_max_hp = 0
	_refresh_initial_state()


## Shows the current floor (Main calls it whenever a floor is built).
func set_floor(floor_number: int, floor_count: int) -> void:
	_floor_text = "Floor %d/%d" % [floor_number, floor_count] if floor_count > 1 else ""
	_refresh_ui()


func get_floor_text() -> String:
	return _floor_text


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


func _on_boss_phase_changed(new_phase: int) -> void:
	set_boss_phase(new_phase)


func _on_boss_died(_source: Node) -> void:
	_boss_hp = 0
	_disconnect_boss_signals()
	_boss = null
	hide_boss_health_bar()


func _ensure_boss_bar_fill_style(boss_hp_bar: ProgressBar) -> StyleBoxFlat:
	if _boss_bar_fill_style == null:
		var existing := boss_hp_bar.get_theme_stylebox("fill")
		if existing is StyleBoxFlat:
			_boss_bar_fill_style = (existing as StyleBoxFlat).duplicate() as StyleBoxFlat
		else:
			_boss_bar_fill_style = StyleBoxFlat.new()
			_boss_bar_fill_style.corner_radius_top_left = 4
			_boss_bar_fill_style.corner_radius_top_right = 4
			_boss_bar_fill_style.corner_radius_bottom_right = 4
			_boss_bar_fill_style.corner_radius_bottom_left = 4
		boss_hp_bar.add_theme_stylebox_override("fill", _boss_bar_fill_style)
	return _boss_bar_fill_style


func _refresh_ui() -> void:
	var hp_label := get_node_or_null("MarginContainer/VBoxContainer/HPLabel")
	if hp_label != null:
		hp_label.text = "HP: %d / %d" % [_current_hp, _max_hp]

	var speed_seed_label := get_node_or_null("MarginContainer/VBoxContainer/SpeedSeedLabel")
	if speed_seed_label != null:
		speed_seed_label.text = "Speed: %d%% | Seed: %s" % [
			roundi(_speed_multiplier * 100.0),
			_seed,
		]
		if not _floor_text.is_empty():
			speed_seed_label.text += " | " + _floor_text

	var bag_gear_label := get_node_or_null("MarginContainer/VBoxContainer/BagGearLabel")
	if bag_gear_label != null:
		var equipped_items: Array[String] = []
		var slot_ids: Array = _equipment.keys()
		slot_ids.sort()
		for slot_id in slot_ids:
			var item_id: String = str(_equipment[slot_id])
			if item_id != "" and not equipped_items.has(item_id):
				equipped_items.append(item_id)
		var gear_text := "0" if equipped_items.is_empty() else ", ".join(equipped_items)
		bag_gear_label.text = "Bag: %d/%d | Gear: %s" % [
			_inventory_used,
			_inventory_capacity,
			gear_text,
		]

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

	var boss_banner := get_node_or_null("BossHealthBanner")
	if boss_banner != null:
		boss_banner.visible = _boss_visible
	var boss_title_label := get_node_or_null("BossHealthBanner/VBoxContainer/BossTitleLabel") as Label
	if boss_title_label != null:
		boss_title_label.text = _get_boss_display_title()
		if _boss_phase >= 2:
			boss_title_label.add_theme_color_override("font_color", BOSS_PHASE2_TITLE_COLOR)
		else:
			boss_title_label.remove_theme_color_override("font_color")
	var boss_hp_bar := get_node_or_null("BossHealthBanner/VBoxContainer/BossHPBar") as ProgressBar
	if boss_hp_bar != null:
		var fill_style := _ensure_boss_bar_fill_style(boss_hp_bar)
		fill_style.bg_color = get_boss_bar_fill_color()
		boss_hp_bar.max_value = maxf(float(_boss_max_hp), 1.0)
		boss_hp_bar.value = clampf(float(_boss_hp), 0.0, float(_boss_max_hp))
	var boss_hp_label := get_node_or_null("BossHealthBanner/VBoxContainer/BossHPLabel")
	if boss_hp_label != null:
		boss_hp_label.text = "%d / %d" % [_boss_hp, _boss_max_hp]
