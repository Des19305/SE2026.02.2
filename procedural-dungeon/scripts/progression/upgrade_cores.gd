class_name UpgradeCores
extends RefCounted

const OFFERS_PER_LEVEL := 3
const HEAL_CARD := "heal"
const COINS_CARD := "coins"
const HEAL_CARD_HP := 30
const COINS_CARD_AMOUNT := 10
const CORE_IDS: Array[String] = [
	"vitality", "power", "haste", "swiftness", "respite", "focus",
	"poison", "multishot", "pierce", "ricochet", "wide_slash", "dash_slash",
	"fan_shot", "explosive_arrow",
]
const CORES: Dictionary = {
	"vitality": {"max_level": 5, "character": ""},
	"power": {"max_level": 5, "character": ""},
	"haste": {"max_level": 5, "character": ""},
	"swiftness": {"max_level": 3, "character": ""},
	"respite": {"max_level": 3, "character": ""},
	"focus": {"max_level": 3, "character": ""},
	"poison": {"max_level": 3, "character": ""},
	"multishot": {"max_level": 2, "character": "ranger"},
	"pierce": {"max_level": 3, "character": "ranger"},
	"ricochet": {"max_level": 3, "character": "ranger"},
	"wide_slash": {"max_level": 2, "character": "warrior"},
	"dash_slash": {"max_level": 3, "character": "warrior"},
	"fan_shot": {"max_level": 3, "character": ""},
	"explosive_arrow": {"max_level": 3, "character": ""},
}
const OFFER_CORES := {
	"sharp_arrows": "power",
	"swift_hands": "haste",
	"piercing_arrows": "pierce",
	"triple_shot": "multishot",
	"ricochet_arrows": "ricochet",
	"poison_arrows": "poison",
	"victors_respite": "respite",
}
const L10nScript := preload("res://scripts/localization/l10n.gd")


static func has(id: String) -> bool:
	return CORES.has(id)


static func max_level(id: String) -> int:
	return int(CORES.get(id, {}).get("max_level", 0))


static func available(character: String, levels: Dictionary) -> Array[String]:
	var result: Array[String] = []
	for id in CORE_IDS:
		var restriction: String = CORES[id]["character"]
		if not restriction.is_empty() and restriction != character:
			continue
		if int(levels.get(id, 0)) >= max_level(id):
			continue
		if id == "focus" and int(levels.get("fan_shot", 0)) == 0 and int(levels.get("explosive_arrow", 0)) == 0:
			continue
		result.append(id)
	return result


static func roll(run_seed: int, level: int, character: String, levels: Dictionary) -> Array[String]:
	var pool := available(character, levels)
	var result: Array[String] = []
	var owned: Array[String] = []
	var offensive: Array[String] = []
	for id in pool:
		if int(levels.get(id, 0)) > 0:
			owned.append(id)
		if CORE_IDS.find(id) >= 6:
			offensive.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, level, "upgrade_cores"])
	if not owned.is_empty() and rng.randf() < 0.4:
		var first: String = owned[rng.randi_range(0, owned.size() - 1)]
		result.append(first)
		pool.erase(first)
	while result.size() < OFFERS_PER_LEVEL and not pool.is_empty():
		var id: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		result.append(id)
	if not offensive.is_empty() and not result.any(func(id: String) -> bool: return offensive.has(id)):
		result[result.size() - 1] = offensive[rng.randi_range(0, offensive.size() - 1)]
	for fallback in [HEAL_CARD, COINS_CARD]:
		if result.size() < OFFERS_PER_LEVEL:
			result.append(fallback)
	return result


static func core_for_offer(offer_id: String) -> String:
	return OFFER_CORES.get(offer_id, "")


static func name_of(id: String) -> String:
	return L10nScript.t("core." + id + ".name")


static func describe(id: String, next_level: int) -> String:
	var key := "core." + id + ".description"
	match id:
		"respite": return L10nScript.t(key, [5 + 5 * next_level])
		"poison": return L10nScript.t(key, [1 + 2 * next_level])
		"multishot": return L10nScript.t(key, [1 + 2 * next_level])
		"wide_slash": return L10nScript.t(key, [5 if next_level == 1 else 8])
		"fan_shot", "explosive_arrow":
			if next_level == 1:
				return L10nScript.t("core." + id + ".unlock")
	return L10nScript.t(key)

