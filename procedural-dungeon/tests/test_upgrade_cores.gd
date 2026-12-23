extends "res://tests/test_case.gd"

func test_progress() -> void:
	var progress := LevelProgress.new()
	for n in range(1, 4):
		check_eq(LevelProgress.cost(n), 5 + 2 * (n - 1), "Cost")
	progress.add(12)
	check_eq([progress.level, progress.pending, progress.xp], [3, 2, 0], "Two levels")
	progress.add(0)
	progress.add(-5)
	check_eq([progress.level, progress.pending, progress.xp], [3, 2, 0], "Ignore nonpositive")
	check(progress.consume_pending(), "Consume first")
	check(progress.consume_pending(), "Consume second")
	check(not progress.consume_pending(), "No pending")
	progress.add(10)
	check_eq([progress.level, progress.pending, progress.xp], [4, 1, 1], "Carry excess")
	progress.reset()
	check_eq([progress.level, progress.pending, progress.xp], [1, 0, 0], "Reset")

func test_roll_invariants() -> void:
	var seen := {}
	for character in ["ranger", "warrior"]:
		var states: Array[Dictionary] = [{}, {"power": 2, "fan_shot": 1}, {"vitality": 5, "poison": 3, "explosive_arrow": 3}, {"arrow_rain" if character == "ranger" else "earthshatter": 1}]
		for levels in states:
			var eligible := UpgradeCores.available(character, levels)
			for seed_value in range(2000):
				var offers := UpgradeCores.roll(seed_value, 4, character, levels)
				check_eq(offers, UpgradeCores.roll(seed_value, 4, character, levels), "Deterministic")
				check_eq(offers.size(), 3, "Three cards")
				var distinct := {}
				var offensive := false
				for id in offers:
					distinct[id] = true
					check(eligible.has(id), "Eligible core")
					check(int(levels.get(id, 0)) < UpgradeCores.max_level(id), "Below cap")
					check(id != "focus" or levels.has("fan_shot") or levels.has("explosive_arrow") or levels.has("arrow_rain") or levels.has("earthshatter"), "Focus prerequisite")
					check(not (character == "warrior" and id in ["multishot", "pierce", "ricochet", "arrow_rain"]), "Warrior restriction")
					check(not (character == "ranger" and id in ["wide_slash", "dash_slash", "earthshatter"]), "Ranger restriction")
					offensive = offensive or UpgradeCores.CORE_IDS.find(id) >= 6
				check_eq(distinct.size(), 3, "Unique cards")
				check(offensive, "Offensive card")
				if seed_value < 100:
					seen[str(offers)] = true
	check(seen.size() >= 10, "Seed diversity")

func test_fallback_and_caps() -> void:
	var levels := {}
	for id in UpgradeCores.CORE_IDS:
		levels[id] = UpgradeCores.max_level(id)
	check_eq(UpgradeCores.roll(42, 9, "ranger", levels), ["heal"], "Exhausted")
	levels["power"] = 4
	check_eq(UpgradeCores.roll(42, 9, "ranger", levels), ["power", "heal"], "One remaining")
