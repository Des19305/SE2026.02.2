class_name FloorRoster
extends RefCounted
## What lives on each floor: room enemies, boss, boss minions and visual theme.
## How to add an enemy or a boss: docs/floor-roster.md.

const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")
const BroodMotherScript := preload("res://scenes/enemies/brood_mother.gd")
const CryptWardenScript := preload("res://scenes/enemies/crypt_warden.gd")
const InfernalOverlordScript := preload("res://scenes/enemies/infernal_overlord.gd")

## Floors without a row of their own use DEFAULT. A row only lists what differs.
##
## The order inside "enemies" and "minions" is part of the seed contract: the
## RNG picks an index, so inserting or reordering changes every seeded run.
const DEFAULT := {
	"enemies": [
		EnemyScript.Archetype.CRAWLER,
		EnemyScript.Archetype.SPITTER,
		EnemyScript.Archetype.RUSHER,
		EnemyScript.Archetype.POISON_SLIME,
		EnemyScript.Archetype.EXPLODER,
	],
	"minions": [
		EnemyScript.Archetype.CRAWLER,
		EnemyScript.Archetype.SPITTER,
	],
	"boss": BossScript,
	## HP on floor 1 terms; Main adds the per-floor bonus on top unless boss_hp_exact is true.
	"boss_max_hp": BossScript.BOSS_MAX_HP,
	"boss_hp_exact": false,
	"boss_room_obstacles": true,
	## Translation key of the name on the HP bar and intro; "" shows "BOSS".
	"boss_name": "",
	"theme": "default",
	## Translation key shown with the floor banner; "" shows the number only.
	"floor_name": "",
}
const FLOORS := {
	1: {
		"boss": BroodMotherScript,
		"boss_name": "boss.brood_mother",
	},
	2: {
		"boss": CryptWardenScript,
		"boss_max_hp": CryptWardenScript.WARDEN_BASE_HP,
		"boss_name": "boss.crypt_warden",
		"theme": "crypt",
		"floor_name": "floor.crypt",
		"enemies": [
			# 20% Crypt Guard (5/25)
			EnemyScript.Archetype.CRYPT_GUARD,
			EnemyScript.Archetype.CRYPT_GUARD,
			EnemyScript.Archetype.CRYPT_GUARD,
			EnemyScript.Archetype.CRYPT_GUARD,
			EnemyScript.Archetype.CRYPT_GUARD,
			# 20% Bone Archer (5/25)
			EnemyScript.Archetype.BONE_ARCHER,
			EnemyScript.Archetype.BONE_ARCHER,
			EnemyScript.Archetype.BONE_ARCHER,
			EnemyScript.Archetype.BONE_ARCHER,
			EnemyScript.Archetype.BONE_ARCHER,
			# 20% Grave Witch (5/25)
			EnemyScript.Archetype.GRAVE_WITCH,
			EnemyScript.Archetype.GRAVE_WITCH,
			EnemyScript.Archetype.GRAVE_WITCH,
			EnemyScript.Archetype.GRAVE_WITCH,
			EnemyScript.Archetype.GRAVE_WITCH,
			# 40% Existing Floor 1 enemies (10/25: 2 of each)
			EnemyScript.Archetype.CRAWLER,
			EnemyScript.Archetype.CRAWLER,
			EnemyScript.Archetype.SPITTER,
			EnemyScript.Archetype.SPITTER,
			EnemyScript.Archetype.RUSHER,
			EnemyScript.Archetype.RUSHER,
			EnemyScript.Archetype.POISON_SLIME,
			EnemyScript.Archetype.POISON_SLIME,
			EnemyScript.Archetype.EXPLODER,
			EnemyScript.Archetype.EXPLODER,
		],
	},
	3: {
		"boss": InfernalOverlordScript,
		"boss_max_hp": InfernalOverlordScript.OVERLORD_MAX_HP,
		"boss_hp_exact": true,
		"boss_name": "boss.infernal_overlord",
		"boss_room_obstacles": false,
		"theme": "infernal",
		"floor_name": "floor.infernal",
		"enemies": [
			EnemyScript.Archetype.FIRE_IMP,
			EnemyScript.Archetype.LAVA_ORC,
			EnemyScript.Archetype.EXPLODER,
		],
	},
}

## The table in use. Only tests replace it, to try a row without shipping it.
static var floors: Dictionary = FLOORS


static func value(floor_number: int, key: String) -> Variant:
	var row: Dictionary = floors.get(floor_number, {})
	return row.get(key, DEFAULT[key])


## Exactly one RNG draw, so the rest of the room's rolls stay in step.
static func roll_enemy(floor_number: int, rng: RandomNumberGenerator) -> EnemyScript.Archetype:
	return _pick(value(floor_number, "enemies"), rng)


static func roll_minion(floor_number: int, rng: RandomNumberGenerator) -> EnemyScript.Archetype:
	return _pick(value(floor_number, "minions"), rng)


static func new_boss(floor_number: int) -> Boss:
	return (value(floor_number, "boss") as GDScript).new() as Boss


static func boss_max_hp(floor_number: int) -> int:
	return int(value(floor_number, "boss_max_hp"))


static func _pick(pool: Array, rng: RandomNumberGenerator) -> EnemyScript.Archetype:
	return pool[rng.randi_range(0, pool.size() - 1)]
