class_name UpgradeCores
extends RefCounted

const OFFERS_PER_LEVEL := 3
const HEAL_CARD := "heal"
const HEAL_CARD_HP := 30
const CORE_IDS: Array[String] = [
	"vitality", "power", "haste", "swiftness", "respite", "focus",
	"poison", "multishot", "pierce", "ricochet", "wide_slash", "dash_slash",
	"fan_shot", "explosive_arrow", "arrow_rain", "earthshatter",
]
## One entry per core. "character": the PlayerCharacters ID that can get it, ""
## for everyone. "attack": counts as an attack or skill core, and every roll
## offers at least one of those. Adding a core, also one for a single
## character: see "Thêm lõi mới" in docs/upgrade-cores-design.md.
const CORES: Dictionary = {
	"vitality": {"max_level": 5, "character": "", "attack": false},
	"power": {"max_level": 5, "character": "", "attack": false},
	"haste": {"max_level": 5, "character": "", "attack": false},
	"swiftness": {"max_level": 3, "character": "", "attack": false},
	"respite": {"max_level": 3, "character": "", "attack": false},
	"focus": {"max_level": 3, "character": "", "attack": false},
	"poison": {"max_level": 3, "character": "", "attack": true},
	"multishot": {"max_level": 2, "character": "ranger", "attack": true},
	"pierce": {"max_level": 3, "character": "ranger", "attack": true},
	"ricochet": {"max_level": 3, "character": "ranger", "attack": true},
	"wide_slash": {"max_level": 2, "character": "warrior", "attack": true},
	"dash_slash": {"max_level": 3, "character": "warrior", "attack": true},
	"fan_shot": {"max_level": 3, "character": "", "attack": true},
	"explosive_arrow": {"max_level": 3, "character": "", "attack": true},
	"arrow_rain": {"max_level": 3, "character": "ranger", "attack": true},
	"earthshatter": {"max_level": 3, "character": "warrior", "attack": true},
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
const RangerSkillsScript := preload("res://scripts/combat/ranger_skills.gd")
const WarriorSkillsScript := preload("res://scripts/combat/warrior_skills.gd")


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
		if id == "focus" and int(levels.get("fan_shot", 0)) == 0 \
				and int(levels.get("explosive_arrow", 0)) == 0 \
				and int(levels.get("arrow_rain", 0)) == 0 \
				and int(levels.get("earthshatter", 0)) == 0:
			continue
		result.append(id)
	return result


## Same arguments, same cards. [param stream] separates level ups from chests.
static func roll(run_seed: int, level: int, character: String, levels: Dictionary, stream: String = "upgrade_cores") -> Array[String]:
	var pool := available(character, levels)
	var result: Array[String] = []
	var owned: Array[String] = []
	var offensive: Array[String] = []
	for id in pool:
		if int(levels.get(id, 0)) > 0:
			owned.append(id)
		if CORES[id]["attack"]:
			offensive.append(id)
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([run_seed, level, stream])
	if not owned.is_empty() and rng.randf() < 0.4:
		var first: String = owned[rng.randi_range(0, owned.size() - 1)]
		result.append(first)
		pool.erase(first)
	while result.size() < OFFERS_PER_LEVEL and not pool.is_empty():
		var id: String = pool.pop_at(rng.randi_range(0, pool.size() - 1))
		result.append(id)
	if not offensive.is_empty() and not result.any(func(id: String) -> bool: return offensive.has(id)):
		result[result.size() - 1] = offensive[rng.randi_range(0, offensive.size() - 1)]
	if result.size() < OFFERS_PER_LEVEL:
		result.append(HEAL_CARD)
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
		"earthshatter":
			if next_level == 1:
				return L10nScript.t("core.earthshatter.unlock")
			return L10nScript.t(key, [roundi(WarriorSkillsScript.earthshatter_lifesteal_ratio(next_level) * 100.0)])
		"arrow_rain":
			return L10nScript.t(key, [RangerSkillsScript.waves_for_level(next_level)])
	return L10nScript.t(key)

