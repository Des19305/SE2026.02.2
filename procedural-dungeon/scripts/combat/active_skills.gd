class_name ActiveSkills
extends RefCounted
## Shared Active Skill definitions and deterministic combat rules (Issue #130).
##
## Exposes the canonical skill schema consumed by Player, HUD (#129), Shop (#132),
## and deterministic 60 Hz replay validation:
## {
##   "id": StringName,
##   "name": String,
##   "description": String,
##   "key": String,
##   "cooldown_ticks": int,
##   "cooldown_seconds": float,
##   "icon": Texture2D,
##   "charges": int,
##   "target_type": StringName,
## }

const HudIconsScript := preload("res://scripts/ui/hud_icons.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")

const TICK_HZ: int = 60

const FAN_SHOT_ID: StringName = &"fan_shot"
const EXPLOSIVE_ARROW_ID: StringName = &"explosive_arrow"
const ARROW_RAIN_ID: StringName = &"arrow_rain"
const EARTHSHATTER_ID: StringName = &"earthshatter"
const SKILL_ORDER: Array[StringName] = [FAN_SHOT_ID, EXPLOSIVE_ARROW_ID, ARROW_RAIN_ID, EARTHSHATTER_ID]

const TARGET_TYPE_CONE: StringName = &"cone"
const TARGET_TYPE_AOE_PROJECTILE: StringName = &"aoe_projectile"
const TARGET_TYPE_AOE_ZONE: StringName = &"aoe_zone"
const TARGET_TYPE_SELF_AOE: StringName = &"self_aoe"

const FAN_SHOT_COOLDOWN_TICKS: int = 180
const FAN_SHOT_BASE_COUNT: int = 3
const FAN_SHOT_STEP_RAD: float = deg_to_rad(15.0)
## Controlled maximum total cone angle (48 deg = +-24 deg) so stacking with
## Triple Shot (+2 -> 5 arrows) distributes shots cleanly without overlap.
const FAN_SHOT_MAX_TOTAL_SPREAD_RAD: float = deg_to_rad(48.0)
const FAN_SHOT_WARRIOR_RANGE_CELLS: float = 3.5

const EXPLOSIVE_ARROW_COOLDOWN_TICKS: int = 360
const EXPLOSIVE_ARROW_RADIUS_CELLS: float = 1.5
const EXPLOSIVE_ARROW_RANGER_DAMAGE_MULT: float = 2.5
const EXPLOSIVE_ARROW_WARRIOR_DAMAGE_MULT: float = 1.5
const EXPLOSIVE_ARROW_MIN_DAMAGE: int = 20
const EXPLOSIVE_ARROW_WARRIOR_RANGE_CELLS: float = 4.0
const EARTHSHATTER_COOLDOWN_TICKS: int = 360

const ARROW_RAIN_COOLDOWN_TICKS: int = 420

const _DEFINITIONS := {
	FAN_SHOT_ID: {
		"id": FAN_SHOT_ID,
		"key": "Q",
		"cooldown_ticks": FAN_SHOT_COOLDOWN_TICKS,
		"icon_name": "fan_shot",
		"charges": 1,
		"target_type": TARGET_TYPE_CONE,
		"character": "",
	},
	EXPLOSIVE_ARROW_ID: {
		"id": EXPLOSIVE_ARROW_ID,
		"key": "E",
		"cooldown_ticks": EXPLOSIVE_ARROW_COOLDOWN_TICKS,
		"icon_name": "explosive_arrow",
		"charges": 1,
		"target_type": TARGET_TYPE_AOE_PROJECTILE,
		"character": "",
	},
	ARROW_RAIN_ID: {
		"id": ARROW_RAIN_ID,
		"key": "C",
		"cooldown_ticks": ARROW_RAIN_COOLDOWN_TICKS,
		"icon_name": "arrow_rain",
		"charges": 1,
		"target_type": TARGET_TYPE_AOE_ZONE,
		"character": PlayerCharacters.RANGER,
	},
	EARTHSHATTER_ID: {
		"id": EARTHSHATTER_ID,
		"character": "warrior",
		"key": "C",
		"cooldown_ticks": EARTHSHATTER_COOLDOWN_TICKS,
		"icon_name": "earthshatter",
		"charges": 1,
		"target_type": TARGET_TYPE_SELF_AOE,
	},
}


## Normalizes a String or StringName skill identifier, returning &"" if unknown.
static func normalize_skill_id(skill_id: Variant) -> StringName:
	if skill_id is StringName:
		var sn := skill_id as StringName
		return sn if _DEFINITIONS.has(sn) else &""
	if skill_id is String:
		var s := StringName((skill_id as String).strip_edges().to_lower())
		return s if _DEFINITIONS.has(s) else &""
	return &""


static func has_skill(skill_id: Variant) -> bool:
	return normalize_skill_id(skill_id) != &""


static func skill_id_for_key(keycode: Key, character: String) -> StringName:
	match keycode:
		KEY_Q:
			return FAN_SHOT_ID
		KEY_E:
			return EXPLOSIVE_ARROW_ID
		KEY_C:
			if character == PlayerCharacters.RANGER:
				return ARROW_RAIN_ID
			if character == PlayerCharacters.WARRIOR:
				return EARTHSHATTER_ID
			return &""
		_:
			return &""


static func is_skill_available_for_character(skill_id: Variant, character: String) -> bool:
	var id := normalize_skill_id(skill_id)
	if id == &"":
		return false
	var restriction := str(_DEFINITIONS[id].get("character", ""))
	return restriction.is_empty() or restriction == character


static func definitions_for_character(character: String) -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in SKILL_ORDER:
		if is_skill_available_for_character(id, character):
			result.append(get_definition(id))
	return result


static func key_for_skill(skill_id: Variant) -> String:
	var id := normalize_skill_id(skill_id)
	if id == &"":
		return ""
	return str(_DEFINITIONS[id]["key"])


## Returns a fresh schema dictionary for [param skill_id], or {} if unknown.
static func get_definition(skill_id: Variant) -> Dictionary:
	var id := normalize_skill_id(skill_id)
	if id == &"":
		return {}
	var raw: Dictionary = _DEFINITIONS[id]
	var cd_ticks: int = int(raw["cooldown_ticks"])
	return {
		"id": id,
		"name": L10nScript.t("skill.%s.name" % id),
		"description": L10nScript.t("skill.%s.description" % id),
		"key": str(raw["key"]),
		"cooldown_ticks": cd_ticks,
		"cooldown_seconds": float(cd_ticks) / float(TICK_HZ),
		"icon": HudIconsScript.get_icon(str(raw["icon_name"])),
		"charges": int(raw["charges"]),
		"target_type": raw["target_type"] as StringName,
	}


## Returns all active skill schema dictionaries in deterministic display order.
static func all_definitions() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	for id in SKILL_ORDER:
		result.append(get_definition(id))
	return result


## Computes symmetric spread offsets (in radians) for Fan Shot.
## Base count is 3 (-15, 0, +15 deg). When Triple Shot (+2 projectiles) or
## equipment projectile bonuses are active, extra projectiles add to the fan
## while clamping total spread within FAN_SHOT_MAX_TOTAL_SPREAD_RAD (48 deg).
static func fan_shot_angles(base_count: int = FAN_SHOT_BASE_COUNT, extra_projectiles: int = 0) -> Array[float]:
	var total := maxi(base_count + maxi(extra_projectiles, 0), 1)
	var angles: Array[float] = []
	if total == 1:
		angles.append(0.0)
		return angles
	var step := minf(FAN_SHOT_STEP_RAD, FAN_SHOT_MAX_TOTAL_SPREAD_RAD / float(total - 1))
	for i in range(total):
		var offset_index := float(i) - float(total - 1) * 0.5
		angles.append(offset_index * step)
	return angles


## Computes deterministic explosive AoE damage scaled from the player's attack damage.
static func explosive_arrow_damage(base_damage: int, is_melee_class: bool) -> int:
	var mult := EXPLOSIVE_ARROW_WARRIOR_DAMAGE_MULT if is_melee_class else EXPLOSIVE_ARROW_RANGER_DAMAGE_MULT
	return maxi(int(round(float(maxi(base_damage, 1)) * mult)), EXPLOSIVE_ARROW_MIN_DAMAGE)
