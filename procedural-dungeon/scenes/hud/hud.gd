class_name HUD
extends CanvasLayer

const HudIconsScript := preload("res://scripts/ui/hud_icons.gd")
const PixelUIThemeScript := preload("res://scripts/ui/pixel_ui_theme.gd")
const ATTACK_STATUS_DURATION := 1.5
const LOOT_STATUS_DURATION := 3.0
const BOSS_PHASE1_FILL_COLOR := Color(0.75, 0.24, 0.29, 1.0)
const BOSS_PHASE2_FILL_COLOR := Color(0.96, 0.36, 0.12, 1.0)
const BOSS_PHASE2_TITLE_COLOR := Color(1.0, 0.62, 0.36, 1.0)
const BOSS_PHASE2_TITLE_SUFFIX := " [PHASE 2]"
const PLAYER_HUD_MARGIN_LEFT := 16.0
const PLAYER_HUD_MARGIN_TOP := 16.0
const PLAYER_HUD_MAX_WIDTH := 320.0
const PLAYER_HUD_MIN_WIDTH := 180.0
const BOSS_BANNER_HALF_WIDTH := 188.0
const HUD_SAFE_GAP := 16.0
const HP_COLOR_HIGH := Color(0.26, 0.75, 0.41, 1.0)
const HP_COLOR_MID := Color(0.88, 0.68, 0.22, 1.0)
const HP_COLOR_LOW := Color(0.86, 0.25, 0.28, 1.0)
const ICON_TOOLTIPS := {
	"MarginContainer/VBoxContainer/HPRow/HeartIcon": "Health (HP): Current / Max HP",
	"MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinIcon": "Coins: Gold collected during this run",
	"MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedIcon": "Move Speed: Current movement speed multiplier",
	"MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagIcon": "Bag: Used / Total inventory slots",
	"MarginContainer/VBoxContainer/BagGearRow/GearGroup/ArmorIcon": "Equipped Gear: Total equipped armor & gear",
	"MarginContainer/VBoxContainer/BagGearRow/GearGroup/HelmIcon": "Equipped Gear: Total equipped helmets & gear",
	"MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorIcon": "Floor: Current dungeon floor / Total floors",
	"MarginContainer/VBoxContainer/BuffsRow/BuffIcon": "Active Boons: Run buffs & stat modifiers",
}

var _player: Player
var _equipment_manager: EquipmentManager
var _inventory_manager: InventoryManager
var _run_manager: Node
var _combat_manager: Node
var _reward_manager: Node = null
var _current_hp: int = 100
var _max_hp: int = 100
var _coins: int = 0
var _speed_multiplier: float = 1.0
var _attack_damage_bonus: int = 0
var _attack_interval_multiplier: float = 1.0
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
var _hp_bar_fill_style: StyleBoxFlat = null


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
	if is_inside_tree() and get_viewport() != null:
		if not get_viewport().size_changed.is_connected(_enforce_layout_bounds):
			get_viewport().size_changed.connect(_enforce_layout_bounds)
	var margin_container := get_node_or_null("MarginContainer") as MarginContainer
	if margin_container != null and not margin_container.minimum_size_changed.is_connected(_fit_player_hud_height):
		margin_container.minimum_size_changed.connect(_fit_player_hud_height)
	_apply_icons()
	_refresh_ui()


func _process(delta: float) -> void:
	# Slow effects and direct stat changes may occur without signals; keep synced.
	if _player != null and is_instance_valid(_player):
		var stats_dirty := false
		var speed_multiplier: float = _player.get_movement_speed_multiplier()
		if not is_equal_approx(speed_multiplier, _speed_multiplier):
			_speed_multiplier = speed_multiplier
			stats_dirty = true
		var damage_bonus: int = _player.get_attack_damage() - Player.BASE_ATTACK_DAMAGE
		if damage_bonus != _attack_damage_bonus:
			_attack_damage_bonus = damage_bonus
			stats_dirty = true
		var interval_mult: float = _player.get_attack_interval() / Player.ATTACK_INTERVAL
		if not is_equal_approx(interval_mult, _attack_interval_multiplier):
			_attack_interval_multiplier = interval_mult
			stats_dirty = true
		if stats_dirty:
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
	if is_inside_tree() and get_viewport() != null:
		update_icon_tooltip(get_viewport().get_mouse_position())


func setup(
	player: Player,
	equipment_manager: EquipmentManager,
	inventory_manager: InventoryManager,
	run_manager: Node,
	combat_manager: Node = null,
	reward_manager: Node = null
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
	if _player.has_signal("run_boons_changed"):
		_player.run_boons_changed.connect(_refresh_boons)
	if _player.has_signal("movement_speed_changed"):
		_player.movement_speed_changed.connect(_on_movement_speed_changed)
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
	if reward_manager != null:
		bind_reward_manager(reward_manager)

	_refresh_initial_state()


func bind_reward_manager(reward_manager: Node) -> void:
	if _reward_manager != null and is_instance_valid(_reward_manager):
		if _reward_manager.has_signal("coins_changed") and _reward_manager.coins_changed.is_connected(_on_coins_changed):
			_reward_manager.coins_changed.disconnect(_on_coins_changed)
	_reward_manager = reward_manager
	if _reward_manager != null and is_instance_valid(_reward_manager):
		var raw_coins: Variant = _reward_manager.get("coins")
		_coins = int(raw_coins) if raw_coins != null else 0
		if _reward_manager.has_signal("coins_changed") and not _reward_manager.coins_changed.is_connected(_on_coins_changed):
			_reward_manager.coins_changed.connect(_on_coins_changed)
	else:
		_coins = 0
	_refresh_ui()


func set_coins(coins: int) -> void:
	_coins = maxi(coins, 0)
	_refresh_ui()


func get_coins() -> int:
	return _coins


func get_active_buffs() -> Array[String]:
	var buffs: Array[String] = []
	if _attack_damage_bonus > 0:
		buffs.append("Damage +%d" % _attack_damage_bonus)
	if _attack_interval_multiplier < 0.9999:
		var fire_rate_pct := roundi((1.0 / maxf(_attack_interval_multiplier, 0.01) - 1.0) * 100.0)
		if fire_rate_pct > 0:
			buffs.append("Fire Rate +%d%%" % fire_rate_pct)
	if _speed_multiplier > 1.001:
		buffs.append("Speed +%d%%" % roundi((_speed_multiplier - 1.0) * 100.0))
	elif _speed_multiplier < 0.999:
		buffs.append("Slow -%d%%" % roundi((1.0 - _speed_multiplier) * 100.0))
	var max_hp_bonus: int = _max_hp - Player._INITIAL_MAX_HP
	if max_hp_bonus > 0:
		buffs.append("Max HP +%d" % max_hp_bonus)
	if _player != null and is_instance_valid(_player):
		var multi_shot := _player.get_projectile_count() - 1
		if multi_shot > 0:
			buffs.append("Multi-Shot +%d" % multi_shot)
		var pierce := _player.get_projectile_pierce_count()
		if pierce > 0:
			buffs.append("Pierce +%d" % pierce)
		var bounce := _player.get_projectile_bounce_count()
		if bounce > 0:
			buffs.append("Bounce +%d" % bounce)
	return buffs


func get_player_hud_rect() -> Rect2:
	var margin_container := get_node_or_null("MarginContainer") as Control
	if margin_container == null:
		return Rect2()
	return margin_container.get_global_rect()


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


func get_player_status_state() -> Dictionary:
	var state := get_display_state()
	state["coins"] = _coins
	state["buffs"] = get_active_buffs()
	state["speed_multiplier"] = _speed_multiplier
	state["floor_text"] = _floor_text
	return state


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
	_current_hp = _player.get_current_hp()
	_max_hp = _player.get_max_hp()
	_speed_multiplier = _player.get_movement_speed_multiplier()
	_attack_damage_bonus = _player.get_attack_damage() - Player.BASE_ATTACK_DAMAGE
	_attack_interval_multiplier = _player.get_attack_interval() / Player.ATTACK_INTERVAL
	if _reward_manager != null and is_instance_valid(_reward_manager):
		var raw_coins: Variant = _reward_manager.get("coins")
		_coins = int(raw_coins) if raw_coins != null else 0
	_inventory_used = _inventory_manager.get_used_slots()
	_inventory_capacity = _inventory_manager.get_max_slots()
	_equipment = _equipment_manager.get_equipment().duplicate()
	_refresh_ui()


func _refresh_hp(current_hp: int, max_hp: int) -> void:
	_current_hp = current_hp
	_max_hp = max_hp
	_refresh_ui()


func _refresh_max_hp(max_hp: int) -> void:
	_max_hp = max_hp
	_refresh_ui()


func _refresh_boons() -> void:
	if _player != null and is_instance_valid(_player):
		_attack_damage_bonus = _player.get_attack_damage() - Player.BASE_ATTACK_DAMAGE
		_attack_interval_multiplier = _player.get_attack_interval() / Player.ATTACK_INTERVAL
		_speed_multiplier = _player.get_movement_speed_multiplier()
	_refresh_ui()


func _on_movement_speed_changed(speed_multiplier: float) -> void:
	_speed_multiplier = speed_multiplier
	_refresh_ui()


func _on_coins_changed(coins: int) -> void:
	_coins = maxi(coins, 0)
	_refresh_ui()


func _refresh_equipment() -> void:
	var snapshot: Dictionary = _equipment_manager.get_equipment()
	_equipment = snapshot.duplicate()
	_refresh_boons()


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
			_boss_bar_fill_style.set_corner_radius_all(0)
			_boss_bar_fill_style.anti_aliasing = false
		else:
			_boss_bar_fill_style = PixelUIThemeScript.make_pixel_bar_fill(get_boss_bar_fill_color())
		boss_hp_bar.add_theme_stylebox_override("fill", _boss_bar_fill_style)
	return _boss_bar_fill_style


func _apply_icons() -> void:
	var icon_bindings := {
		"MarginContainer/VBoxContainer/HPRow/HeartIcon": "heart",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinIcon": "coin",
		"MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedIcon": "speed",
		"MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagIcon": "bag",
		"MarginContainer/VBoxContainer/BagGearRow/GearGroup/ArmorIcon": "armor",
		"MarginContainer/VBoxContainer/BagGearRow/GearGroup/HelmIcon": "helm",
		"MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorIcon": "stairs",
		"MarginContainer/VBoxContainer/BuffsRow/BuffIcon": "buff",
	}
	for node_path in icon_bindings:
		var icon_rect := get_node_or_null(node_path) as TextureRect
		if icon_rect != null:
			icon_rect.texture = HudIconsScript.get_icon(str(icon_bindings[node_path]))
			icon_rect.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			icon_rect.tooltip_text = str(ICON_TOOLTIPS.get(node_path, ""))


func update_icon_tooltip(pointer_pos: Vector2) -> void:
	var tooltip_panel := get_node_or_null("IconTooltip") as Control
	var tooltip_label := get_node_or_null("IconTooltip/TooltipLabel") as Label
	if tooltip_panel == null or tooltip_label == null:
		return
	if is_inside_tree() and get_tree().paused:
		tooltip_panel.visible = false
		tooltip_label.text = ""
		return
	for node_path in ICON_TOOLTIPS:
		var icon_rect := get_node_or_null(node_path) as Control
		if icon_rect == null or not icon_rect.is_visible_in_tree():
			continue
		var global_rect := icon_rect.get_global_rect()
		if global_rect.grow(2.0).has_point(pointer_pos):
			tooltip_label.text = str(ICON_TOOLTIPS[node_path])
			tooltip_panel.visible = true
			tooltip_panel.reset_size()
			var target_pos := Vector2(global_rect.position.x, global_rect.end.y + 6.0)
			if is_inside_tree() and get_viewport() != null:
				var viewport_size := get_viewport().get_visible_rect().size
				var panel_size := tooltip_panel.get_combined_minimum_size()
				target_pos.x = clampf(target_pos.x, 8.0, maxf(8.0, viewport_size.x - panel_size.x - 8.0))
				target_pos.y = clampf(target_pos.y, 8.0, maxf(8.0, viewport_size.y - panel_size.y - 8.0))
			tooltip_panel.position = target_pos
			return
	tooltip_panel.visible = false
	tooltip_label.text = ""


func get_icon_tooltip_state() -> Dictionary:
	var tooltip_panel := get_node_or_null("IconTooltip") as Control
	var tooltip_label := get_node_or_null("IconTooltip/TooltipLabel") as Label
	return {
		"visible": tooltip_panel != null and tooltip_panel.visible,
		"text": tooltip_label.text if tooltip_label != null else "",
	}


func _get_equipped_gear_count() -> int:
	var count := 0
	var counted_bow := false
	for slot_id in _equipment:
		var item_id: String = str(_equipment[slot_id])
		if item_id.is_empty():
			continue
		if item_id == "bow":
			if not counted_bow:
				count += 1
				counted_bow = true
		else:
			count += 1
	return count


func _refresh_ui() -> void:
	var hp_label := get_node_or_null("MarginContainer/VBoxContainer/HPRow/HPLabel")
	if hp_label != null:
		hp_label.text = "%d / %d" % [_current_hp, _max_hp]

	var hp_bar := get_node_or_null("MarginContainer/VBoxContainer/HPRow/HPBar") as ProgressBar
	if hp_bar != null:
		hp_bar.max_value = maxf(float(_max_hp), 1.0)
		hp_bar.value = clampf(float(_current_hp), 0.0, float(_max_hp))
		_update_hp_bar_color(hp_bar)

	var coins_label := get_node_or_null("MarginContainer/VBoxContainer/CoinsSpeedRow/CoinGroup/CoinsLabel")
	if coins_label != null:
		coins_label.text = "%d" % _coins

	var speed_label := get_node_or_null("MarginContainer/VBoxContainer/CoinsSpeedRow/SpeedGroup/SpeedLabel")
	if speed_label != null:
		speed_label.text = "%d%%" % roundi(_speed_multiplier * 100.0)

	var bag_label := get_node_or_null("MarginContainer/VBoxContainer/BagGearRow/BagGroup/BagLabel")
	if bag_label != null:
		bag_label.text = "%d/%d" % [_inventory_used, _inventory_capacity]

	var gear_label := get_node_or_null("MarginContainer/VBoxContainer/BagGearRow/GearGroup/GearLabel")
	if gear_label != null:
		gear_label.text = "%d" % _get_equipped_gear_count()

	var floor_group := get_node_or_null("MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup") as Control
	var floor_label := get_node_or_null("MarginContainer/VBoxContainer/FloorSeedRow/FloorGroup/FloorLabel")
	var has_floor := not _floor_text.is_empty()
	if floor_group != null:
		floor_group.visible = has_floor
	if floor_label != null:
		floor_label.text = _floor_text.trim_prefix("Floor ") if has_floor else ""

	var seed_label := get_node_or_null("MarginContainer/VBoxContainer/FloorSeedRow/SeedLabel")
	if seed_label != null:
		seed_label.text = "Seed: %s" % _seed

	var buffs_row := get_node_or_null("MarginContainer/VBoxContainer/BuffsRow") as Control
	var buffs_label := get_node_or_null("MarginContainer/VBoxContainer/BuffsRow/BuffsLabel")
	var buffs := get_active_buffs()
	var has_buffs := not buffs.is_empty()
	if buffs_row != null:
		buffs_row.visible = has_buffs
	if buffs_label != null:
		buffs_label.visible = has_buffs
		buffs_label.text = "(%d) %s" % [buffs.size(), ", ".join(buffs)] if has_buffs else ""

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

	_enforce_layout_bounds()


func _update_hp_bar_color(hp_bar: ProgressBar) -> void:
	if _hp_bar_fill_style == null:
		var existing_style := hp_bar.get_theme_stylebox("fill")
		if existing_style is StyleBoxFlat:
			_hp_bar_fill_style = existing_style.duplicate() as StyleBoxFlat
			_hp_bar_fill_style.set_corner_radius_all(0)
			_hp_bar_fill_style.anti_aliasing = false
		else:
			_hp_bar_fill_style = PixelUIThemeScript.make_pixel_bar_fill(HP_COLOR_HIGH)
		hp_bar.add_theme_stylebox_override("fill", _hp_bar_fill_style)
	var ratio := float(_current_hp) / maxf(float(_max_hp), 1.0)
	if ratio > 0.6:
		_hp_bar_fill_style.bg_color = HP_COLOR_HIGH
	elif ratio > 0.3:
		_hp_bar_fill_style.bg_color = HP_COLOR_MID
	else:
		_hp_bar_fill_style.bg_color = HP_COLOR_LOW


func _measure_label_width(label: Label) -> float:
	if label == null or not label.visible or label.text.is_empty():
		return 0.0
	var font: Font = label.get_theme_font("font")
	var font_size: int = label.get_theme_font_size("font_size")
	if font == null:
		return float(label.text.length()) * 8.0
	return font.get_string_size(label.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x


func _enforce_layout_bounds() -> void:
	var margin_container := get_node_or_null("MarginContainer") as MarginContainer
	if margin_container == null:
		return
	var viewport_width := 1152.0
	if is_inside_tree() and get_viewport() != null:
		var visible_size := get_viewport().get_visible_rect().size
		if visible_size.x > 0.0:
			viewport_width = visible_size.x
	var boss_clear_width := viewport_width * 0.5 - BOSS_BANNER_HALF_WIDTH - HUD_SAFE_GAP - PLAYER_HUD_MARGIN_LEFT
	var minimap_clear_width := viewport_width - 188.0 - PLAYER_HUD_MARGIN_LEFT
	var max_allowed_width := clampf(minf(boss_clear_width, minimap_clear_width), PLAYER_HUD_MIN_WIDTH, PLAYER_HUD_MAX_WIDTH)

	margin_container.custom_minimum_size = Vector2.ZERO
	var margin_left := margin_container.get_theme_constant("margin_left")
	var margin_right := margin_container.get_theme_constant("margin_right")
	var h_padding := float(margin_left + margin_right)
	var natural_width := margin_container.get_combined_minimum_size().x
	var buffs_label := get_node_or_null("MarginContainer/VBoxContainer/BuffsRow/BuffsLabel") as Label
	if buffs_label != null and buffs_label.visible:
		natural_width = maxf(natural_width, _measure_label_width(buffs_label) + 21.0 + h_padding)
	for status_path in [
		"MarginContainer/VBoxContainer/AttackLabel",
		"MarginContainer/VBoxContainer/PromptLabel",
		"MarginContainer/VBoxContainer/LootLabel",
	]:
		var status_label := get_node_or_null(status_path) as Label
		if status_label != null and status_label.visible:
			natural_width = maxf(natural_width, _measure_label_width(status_label) + h_padding)
	var target_width := clampf(natural_width, PLAYER_HUD_MIN_WIDTH, max_allowed_width)

	margin_container.anchor_left = 0.0
	margin_container.anchor_top = 0.0
	margin_container.anchor_right = 0.0
	margin_container.anchor_bottom = 0.0
	margin_container.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	margin_container.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	margin_container.offset_left = PLAYER_HUD_MARGIN_LEFT
	margin_container.offset_top = PLAYER_HUD_MARGIN_TOP
	margin_container.offset_right = PLAYER_HUD_MARGIN_LEFT + target_width
	margin_container.custom_minimum_size.x = target_width
	margin_container.size.x = target_width

	var inner_width := maxf(target_width - h_padding, 1.0)
	var vbox := get_node_or_null("MarginContainer/VBoxContainer") as VBoxContainer
	if vbox != null:
		vbox.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
		vbox.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
		vbox.size.x = inner_width
		for child in vbox.get_children():
			if child is Label:
				var label := child as Label
				if label.autowrap_mode != TextServer.AUTOWRAP_OFF and label.size.x < inner_width:
					label.size.x = inner_width
	var floor_seed_row := get_node_or_null("MarginContainer/VBoxContainer/FloorSeedRow") as HBoxContainer
	if floor_seed_row != null:
		floor_seed_row.size.x = inner_width
	var buffs_row := get_node_or_null("MarginContainer/VBoxContainer/BuffsRow") as HBoxContainer
	if buffs_row != null:
		buffs_row.size.x = inner_width
		if buffs_label != null:
			var target_buffs_w := maxf(inner_width - 21.0, 40.0)
			if buffs_label.size.x < target_buffs_w:
				buffs_label.size.x = target_buffs_w

	_fit_player_hud_height()
	if is_inside_tree():
		call_deferred("_fit_player_hud_height")


func _fit_player_hud_height() -> void:
	var margin_container := get_node_or_null("MarginContainer") as MarginContainer
	if margin_container == null or not is_instance_valid(margin_container):
		return
	var target_width := margin_container.custom_minimum_size.x
	if target_width <= 0.0:
		target_width = PLAYER_HUD_MIN_WIDTH
	var target_height := maxf(margin_container.get_combined_minimum_size().y, 0.0)
	margin_container.offset_bottom = PLAYER_HUD_MARGIN_TOP + target_height
	margin_container.size = Vector2(target_width, target_height)
