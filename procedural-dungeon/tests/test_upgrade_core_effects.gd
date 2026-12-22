extends "res://tests/test_case.gd"

func _player(character: String = "ranger") -> Player:
	var p := Player.new()
	p.set_character(character)
	p.reset_hp()
	p.cores_enabled = true
	var grid := DungeonGrid.new()
	grid.width = 140
	grid.height = 3
	grid._cells.resize(420)
	grid._cells.fill(DungeonGrid.FLOOR)
	grid.start_cell = Vector2i(1, 1)
	p.setup(grid)
	return p

func test_numeric_cores() -> void:
	var p := _player()
	for level in range(1, 6):
		check(p.gain_core("vitality")["ok"], "Vitality")
		check_eq(p.get_max_hp(), 100 + 20 * level, "Max HP")
		check_eq(p.get_current_hp(), p.get_max_hp(), "Heal 20")
		check(p.gain_core("power")["ok"], "Power")
		check_eq(p.get_attack_damage(), roundi(10 * (1.0 + 0.15 * level)), "Damage")
		check(p.gain_core("haste")["ok"], "Haste")
		check(is_equal_approx(p.get_attack_interval(), 0.35 / (1.0 + 0.1 * level)), "Interval")
	var before := p.get_core_levels()
	var copied := p.get_core_levels()
	copied.clear()
	check_eq(p.get_core_levels(), before, "Levels returned by copy")
	check_eq(p.gain_core("vitality")["error"], "core_maxed", "Cap")
	check_eq(p.get_core_levels(), before, "No change")
	p.set_max_hp_effects({"helm": {"type": "stat", "stat": "max_hp", "operation": "add", "value": 15, "hp_behavior": "increase_max_and_current"}})
	check_eq(p.get_max_hp(), 215, "Equipment adds to core HP")
	check_eq(p.get_current_hp(), 215, "Equipment heals")
	p.set_max_hp_effects({})
	check_eq(p.get_max_hp(), 200, "Unequip preserves vitality")
	check_eq(p.get_current_hp(), 200, "Unequip clamps HP")
	for level in range(1, 4):
		check(p.gain_core("pierce")["ok"], "Pierce")
		check_eq(p.get_projectile_pierce_count(), level, "Pierce count")
		check(p.gain_core("ricochet")["ok"], "Ricochet")
		check_eq(p.get_projectile_bounce_count(), level, "Bounce count")
		check(p.gain_core("poison")["ok"], "Poison")
		check(p.has_poison_boon(), "Poison enabled")
		check_eq(p.get_poison_damage(), 1 + 2 * level, "Poison damage")
		check(p.gain_core("respite")["ok"], "Respite")
		p._current_hp = 50
		p.heal_after_room_clear()
		check_eq(p.get_current_hp(), 55 + 5 * level, "Heal per room")
	for level in range(1, 3):
		check(p.gain_core("multishot")["ok"], "Multishot")
		check_eq(p.get_projectile_count(), 1 + 2 * level, "Arrows")
	p.reset_hp()
	check_eq(p.get_core_levels(), {}, "Reset")
	check_eq(p.get_max_hp(), 100, "Reset HP")
	p.free()

func test_skill_unlock_and_focus() -> void:
	var p := _player()
	check_eq(p.get_active_skills().size(), 0, "Skills locked")
	check_eq(p.use_active_skill("fan_shot")["error"], "skill_locked", "Q locked")
	check_eq(p.use_active_skill("explosive_arrow")["error"], "skill_locked", "E locked")
	check(not p.can_gain_core("focus"), "Focus requires skill")
	check(p.gain_core("fan_shot")["ok"], "Unlock Q")
	check(p.is_skill_ready("fan_shot"), "Ready Q")
	check(p.gain_core("explosive_arrow")["ok"], "Unlock E")
	for level in range(1, 4):
		check(p.gain_core("focus")["ok"], "Focus")
		check_eq(p.get_skill_definition("fan_shot")["cooldown_ticks"], roundi(180 * (1.0 - 0.1 * level)), "Q cooldown")
		check_eq(p.get_skill_definition("explosive_arrow")["cooldown_ticks"], roundi(360 * (1.0 - 0.1 * level)), "E cooldown")
	p.free()

func test_swiftness_ticks() -> void:
	for level in range(4):
		var p := _player()
		for i in range(level):
			p.gain_core("swiftness")
		var ticks := 0
		while p.cell.x < 62 and ticks < 500:
			p.step_tick(1.0 / 60.0, Vector2i.RIGHT)
			ticks += 1
		check(absf(float(ticks - 1) - 480.0 / (1.0 + 0.08 * level)) <= 1.0, "60 intervals at level %d, ticks %d" % [level, ticks])
		p.free()

func test_melee_arc() -> void:
	var p := _player("warrior")
	check(not p.can_gain_core("multishot"), "Wrong character")
	var open := func(_at: Vector2i) -> bool: return true
	for level in range(3):
		var cells := MeleeAttack.arc_cells(Vector2i.ZERO, Vector2i.RIGHT, open, open, 0, level)
		check_eq(cells.size(), [4, 6, 9][level], "Arc includes origin")
		var finisher := MeleeAttack.arc_cells(Vector2i.ZERO, Vector2i.RIGHT, open, open, MeleeAttack.COMBO_LENGTH - 1, level)
		check_eq(finisher.size(), [5, 7, 10][level], "Finisher reaches one more cell at level %d" % level)
		check(finisher.has(Vector2i(2, 0)), "Finisher thrust keeps its reach at level %d" % level)
	p.free()


func test_reward_mapping_and_caps() -> void:
	var p := _player()
	var rewards := preload("res://scripts/loot/room_reward_manager.gd").new()
	var earned := LevelProgress.new()
	rewards.coins_earned.connect(earned.add)
	for offer_id in UpgradeCores.OFFER_CORES:
		var id := UpgradeCores.core_for_offer(offer_id)
		check(TreasureChoice.apply_offer(offer_id, {"player": p})["ok"], "Mapped offer")
		check_eq(p.get_core_level(id), 1, "Mapped core")
	check(TreasureChoice.apply_offer("coin_pouch", {"reward_manager": rewards})["ok"], "Coin pouch")
	check_eq(rewards.coins, 25, "Coins")
	check_eq(earned.level, 1, "Pouch gives no XP")
	var shop := ShopMerchant.new()
	shop.cell = p.cell + Vector2i.RIGHT
	shop.goods = [{"id": "sharp_arrows", "price": 10, "stock": 1, "offer": true}]
	for i in range(4):
		p.gain_core("power")
	check_eq(shop.buy(0, p, null, rewards)["error"], "boon_full", "Maxed shop core")
	check_eq(rewards.coins, 25, "No payment")
	check_eq(shop.goods[0]["stock"], 1, "Stock stays")
	check(not TreasureChoice.apply_offer("sharp_arrows", {"player": p})["ok"], "Maxed chest core")
	shop.free()
	rewards.free()
	p.free()

func test_skill_damage_and_recovery() -> void:
	var parent := Node2D.new()
	var p := _player()
	parent.add_child(p)
	for level in range(1, 4):
		check(p.gain_core("fan_shot")["ok"], "Fan Shot level")
		check(p.gain_core("explosive_arrow")["ok"], "Explosive Arrow level")
		check(p.gain_core("focus")["ok"], "Focus level")
		p.reset_active_skill_cooldowns()
		for id in ["fan_shot", "explosive_arrow"]:
			var result := p.use_active_skill(id)
			check(result["ok"], "Skill fires")
			var base_damage := 10 if id == "fan_shot" else 25
			for projectile in result["projectiles"]:
				check_eq(projectile.damage, roundi(base_damage * (1.0 + 0.25 * (level - 1))), "Skill damage")
			var expected_ticks := roundi((180 if id == "fan_shot" else 360) * (1.0 - 0.1 * level))
			check_eq(p.get_skill_cooldown_ticks_remaining(id), expected_ticks, "Skill cooldown applied")
			check_eq(p.get_skill_cooldown_ratio(id), 1.0, "Full cooldown ratio")
	parent.free()

func test_dash_slash_effect() -> void:
	var p := _player("warrior")
	var damages: Array[int] = []
	var target := Node.new()
	p._attack_target_provider = func(at: Vector2i) -> Node: return target if at.x == 2 else null
	p.melee_dashed.connect(func(_from: Vector2i, _cells: Array[Vector2i], damage: int) -> void: damages.append(damage))
	for level in range(1, 4):
		p.gain_core("dash_slash")
		p.setup(p.grid)
		p._dash_cooldown_ticks_remaining = 0
		p._try_dash(Vector2i.RIGHT, 1.0 / 60.0)
		check_eq(damages.back(), roundi(18 * (1.0 + 0.4 * level)), "Dash damage")
	target.free()
	p.free()
