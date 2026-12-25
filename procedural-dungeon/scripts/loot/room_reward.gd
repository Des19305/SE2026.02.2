extends RefCounted
## Rewards dropped when a combat room is cleared (Issue #69, group 2).
##
## Pure functions, no nodes. Each room gets its own RNG stream built from the
## run seed and the room index, so the same seed always drops the same rewards
## in the same room, whatever order the rooms are cleared in, and loot rolls
## never shift spawns or room types (they use other salts).

const EquipmentRewards := preload("res://scripts/loot/equipment_rewards.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

## Distinct from Main.SPAWN_RNG_SALT and RoomTypes.ROOM_RNG_SALT.
const LOOT_RNG_SALT := 6_700_417
## Large prime between room streams so neighbouring rooms do not share seeds.
const ROOM_STRIDE := 1_000_003

## Separate streams for deaths and broken crates. The event index names the enemy
## (Enemy.loot_index) or the crate cell, never the order of events, so each one
## drops the same loot whenever it is destroyed.
const POTION_DROP_RNG_SALT := 7_834_609
const POTION_EVENT_STRIDE := 1_000_033
const ENEMY_POTION_CHANCE := 20
const CRATE_POTION_CHANCE := 35
const BOSS_POTION_CHANCE := 100
const ENEMY_DROP_RNG_SALT := 8_305_271
const ENEMY_COIN_CHANCE := 60
const ENEMY_HEART_CHANCE := 8
const SHOP_ENEMY_POTION_CHANCE := 6
const SHOP_CRATE_POTION_CHANCE := 15
const CRATE_FLASK_RNG_SALT := 9_182_437
const CRATE_FLASK_CHANCE := 6

enum Kind { COIN, HEART, POTION, EQUIPMENT }

## Coins dropped by every cleared combat room, inclusive.
const COIN_RANGE := Vector2i(1, 3)
const BOSS_COINS := 10
## Runs without merchants spend coins only on levels, so they pay more.
## Runs with a shop keep the values above: its prices are balanced on them.
const LEVEL_RUN_ENEMY_COIN_CHANCE := 75
const LEVEL_RUN_ROOM_COIN_BONUS := 1
const LEVEL_RUN_BOSS_COIN_BONUS := 5
## Chance in percent (of 100) for one extra healing drop.
const HEART_CHANCE := 30
const POTION_CHANCE := 15
## Chance in percent for a helmet or armour piece (EquipmentRewards.ITEMS).
const EQUIPMENT_CHANCE := 20
## HP restored on heart pickup.
const HEART_HEAL := 15

## Sprite regions in 0x72_DungeonTilesetII_v1.7.png (tile_list_v1.7).
const COIN_REGION := Rect2(289, 385, 6, 7)    # coin_anim_f0
const COIN_FRAMES := 4
const COIN_FRAME_STRIDE := 8.0
const HEART_REGION := Rect2(289, 370, 13, 12) # ui_heart_full
const POTION_REGION := Atlas.FLASK_BIG_RED


## coin_anim_f0..f3: a full spin whose second frame is an all-white glint.
static func coin_frame(frame: int) -> Rect2:
	return Rect2(COIN_REGION.position + Vector2(COIN_FRAME_STRIDE * posmod(frame, COIN_FRAMES), 0.0), COIN_REGION.size)


static func loot_rng(run_seed: int, room_index: int) -> RandomNumberGenerator:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed + LOOT_RNG_SALT + room_index * ROOM_STRIDE
	return rng


static func rolls_potion(floor_seed: int, event_index: int, chance: int) -> bool:
	var rng := RandomNumberGenerator.new()
	rng.seed = floor_seed + POTION_DROP_RNG_SALT + event_index * POTION_EVENT_STRIDE
	return rng.randi_range(0, 99) < chance


## The healing roll has precedence. On its miss, use a separate stream with
## an 85-point range to give each new flask a marginal 6% chance.
static func roll_crate_flask(floor_seed: int, crate_index: int) -> String:
	var rng := RandomNumberGenerator.new()
	rng.seed = floor_seed + CRATE_FLASK_RNG_SALT + crate_index * POTION_EVENT_STRIDE
	var roll := rng.randi_range(0, 99 - SHOP_CRATE_POTION_CHANCE)
	if roll < CRATE_FLASK_CHANCE:
		return TreasureLoot.EXPLOSIVE_FLASK_ID
	if roll < CRATE_FLASK_CHANCE * 2:
		return TreasureLoot.SPEED_FLASK_ID
	return ""


## Drops for one cleared room: always coins, sometimes a heart or a potion,
## sometimes a helmet or armour piece.
## Each drop is {"kind": Kind, "amount": int}; amount is coins, HP healed,
## or item count. Equipment drops also carry "item_id".
## The equipment roll comes after the others, so adding it did not change
## which rooms drop coins, hearts or potions for a given seed.
static func roll_room_reward(rng: RandomNumberGenerator) -> Array:
	var drops: Array = [{"kind": Kind.COIN, "amount": rng.randi_range(COIN_RANGE.x, COIN_RANGE.y)}]
	var roll := rng.randi_range(0, 99)
	if roll < POTION_CHANCE:
		drops.append({"kind": Kind.POTION, "amount": 1})
	elif roll < POTION_CHANCE + HEART_CHANCE:
		drops.append({"kind": Kind.HEART, "amount": HEART_HEAL})
	if rng.randi_range(0, 99) < EQUIPMENT_CHANCE:
		drops.append({"kind": Kind.EQUIPMENT, "amount": 1, "item_id": EquipmentRewards.roll_item(rng)})
	return drops


## Rewards for [param room_index] of a run: same seed and room, same drops.
static func room_reward(run_seed: int, room_index: int, _shop_rooms: bool = false) -> Array:
	return roll_room_reward(loot_rng(run_seed, room_index))


## Each enemy has its own stream and independent coin and healing rolls.
static func enemy_reward(floor_seed: int, event_index: int, archetype: Enemy.Archetype,
		coin_chance: int = ENEMY_COIN_CHANCE) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = floor_seed + ENEMY_DROP_RNG_SALT + event_index * POTION_EVENT_STRIDE
	var drops: Array = []
	var coin_roll := rng.randi_range(0, 99)
	var heal_roll := rng.randi_range(0, 99)
	if coin_roll < coin_chance:
		var amount := 1
		if archetype in [
			Enemy.Archetype.RUSHER,
			Enemy.Archetype.POISON_SLIME,
			Enemy.Archetype.EXPLODER,
			Enemy.Archetype.CRYPT_GUARD,
			Enemy.Archetype.LAVA_ORC,
			Enemy.Archetype.BIG_ZOMBIE,
		]:
			amount = rng.randi_range(1, 2)
		drops.append({"kind": Kind.COIN, "amount": amount})
	if heal_roll < SHOP_ENEMY_POTION_CHANCE:
		drops.append({"kind": Kind.POTION, "amount": 1})
	elif heal_roll < SHOP_ENEMY_POTION_CHANCE + ENEMY_HEART_CHANCE:
		drops.append({"kind": Kind.HEART, "amount": HEART_HEAL})
	return drops


## Up to [param count] cells of [param rect] for drops, nearest the centre
## first (ties broken by y then x, so the order is stable).
## [param is_free] is called with a Vector2i and returns true when a drop may
## lie there.
static func drop_cells(rect: Rect2i, count: int, is_free: Callable,
		origin: Vector2i = Vector2i(-1, -1)) -> Array[Vector2i]:
	var center := rect.position + rect.size / 2 if origin == Vector2i(-1, -1) else origin
	var cells: Array[Vector2i] = []
	for y in range(rect.position.y, rect.end.y):
		for x in range(rect.position.x, rect.end.x):
			var cell := Vector2i(x, y)
			if is_free.call(cell):
				cells.append(cell)
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool:
		var da := absi(a.x - center.x) + absi(a.y - center.y)
		var db := absi(b.x - center.x) + absi(b.y - center.y)
		if da != db:
			return da < db
		if a.y != b.y:
			return a.y < b.y
		return a.x < b.x)
	return cells.slice(0, mini(count, cells.size()))


static func kind_name(kind: int) -> String:
	match kind:
		Kind.COIN:
			return "coin"
		Kind.HEART:
			return "heart"
		Kind.POTION:
			return "potion"
		Kind.EQUIPMENT:
			return "equipment"
	return "unknown"


static func sprite_region(kind: int, item_id: String = "") -> Rect2:
	match kind:
		Kind.HEART:
			return HEART_REGION
		Kind.POTION:
			match item_id:
				TreasureLoot.EXPLOSIVE_FLASK_ID: return Atlas.FLASK_BIG_YELLOW
				TreasureLoot.SPEED_FLASK_ID: return Atlas.FLASK_BIG_BLUE
			return POTION_REGION
	return COIN_REGION
