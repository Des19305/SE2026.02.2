class_name TreasureChoice
extends RefCounted
## "Choose 1 of 3" offers for Treasure Room chests (task B7).
##
## Each chest rolls 3 different offers from OFFERS with its own seeded RNG
## (TreasureLoot.chest_rng), so the same seed always shows the same 3 offers.
## The player takes exactly one; the other two are gone.
##
## Two kinds of offer:
## - "item": goes into the Inventory (fails while the bag is full, so the
##   player can pick something else or free a slot first).
## - "boon": grants an immediate reward or a combat effect for the run.

const OFFERS_PER_CHEST := 3
const L10nScript := preload("res://scripts/localization/l10n.gd")

## offer_id -> definition. Keys of an "item" offer: item_id, amount.
## Keys of a "boon" offer: boon, value.
const OFFERS := {
	"vital_charm": {
		"name": "Vital Charm",
		"description": "Accessory: +15 Max HP.",
		"kind": "item",
		"item_id": "vital_charm",
		"amount": 1,
	},
	"vital_helm": {
		"name": "Vital Helm",
		"description": "Helmet: +20 Max HP.",
		"kind": "item",
		"item_id": "vital_helm",
		"amount": 1,
	},
	"vital_armor": {
		"name": "Vital Armor",
		"description": "Armor: +30 Max HP.",
		"kind": "item",
		"item_id": "vital_armor",
		"amount": 1,
	},
	"potion_pack": {
		"name": "Potion Pack",
		"description": "2 Healing Potions (35 HP each).",
		"kind": "item",
		"item_id": "healing_potion",
		"amount": 2,
	},
	"sharp_arrows": {
		"name": "Sharpened Arrows",
		"description": "+5 attack damage for this run.",
		"kind": "boon",
		"boon": "attack_damage",
		"value": 5,
	},
	"swift_hands": {
		"name": "Swift Hands",
		"description": "Attack 25% faster for this run.",
		"kind": "boon",
		"boon": "attack_interval",
		"value": 0.75,
	},
	"coin_pouch": {
		"name": "Coin Pouch",
		"description": "+25 coins.",
		"kind": "boon",
		"boon": "coins",
		"value": 25,
	},
	"second_wind": {
		"name": "Second Wind",
		"description": "Restore HP to full.",
		"kind": "boon",
		"boon": "full_heal",
		"value": 0,
	},
	"piercing_arrows": {
		"name": "Piercing Arrows",
		"description": "Each arrow can hit one extra enemy.",
		"kind": "boon",
		"boon": "pierce_count",
		"value": 1,
	},
	"triple_shot": {
		"name": "Triple Shot",
		"description": "Fire two extra arrows at an angle with each shot.",
		"kind": "boon",
		"boon": "projectile_count",
		"value": 2,
	},
	"ricochet_arrows": {
		"name": "Ricochet Arrows",
		"description": "Each arrow can bounce one extra time off a wall.",
		"kind": "boon",
		"boon": "bounce_count",
		"value": 1,
	},
	"poison_arrows": {
		"name": "Poison Arrows",
		"description": "Poison deals 3 damage every half-second, up to 3 ticks. Hits refresh poison.",
		"kind": "boon",
		"boon": "poison",
		"value": 1,
	},
	"victors_respite": {
		"name": "Victor's Respite",
		"description": "Recover 10 HP when you clear a combat room.",
		"kind": "boon",
		"boon": "room_clear_heal",
		"value": 10,
	},
}

## Fixed order so a seeded roll never depends on Dictionary ordering.
## Older replays use only the first eight offers.
const LEGACY_OFFER_COUNT := 8
const OFFER_IDS: Array[String] = [
	"vital_charm",
	"vital_helm",
	"vital_armor",
	"potion_pack",
	"sharp_arrows",
	"swift_hands",
	"coin_pouch",
	"second_wind",
	"piercing_arrows",
	"triple_shot",
	"ricochet_arrows",
	"poison_arrows",
	"victors_respite",
]


static func has_offer(offer_id: String) -> bool:
	return OFFERS.has(offer_id)


static func get_offer(offer_id: String) -> Dictionary:
	return (OFFERS.get(offer_id, {}) as Dictionary).duplicate(true)


## Rolls OFFERS_PER_CHEST different offers. Returns chest entries:
## {"offer_id", "item_id", "amount"} (item_id is "" and amount 0 for boons).
static func roll_offers(rng: RandomNumberGenerator, include_combat_boons: bool = true, excluded: Array = []) -> Array[Dictionary]:
	var pool_size := OFFER_IDS.size() if include_combat_boons else LEGACY_OFFER_COUNT
	var pool: Array[String] = OFFER_IDS.slice(0, pool_size).filter(func(id: String) -> bool: return not excluded.has(id))
	# Partial Fisher-Yates: the first OFFERS_PER_CHEST slots are the picks.
	var picks := mini(OFFERS_PER_CHEST, pool.size())
	for i in picks:
		var j: int = rng.randi_range(i, pool.size() - 1)
		var tmp := pool[i]
		pool[i] = pool[j]
		pool[j] = tmp
	var offers: Array[Dictionary] = []
	for i in picks:
		offers.append(make_entry(pool[i]))
	return offers


static func make_entry(offer_id: String) -> Dictionary:
	var offer: Dictionary = OFFERS.get(offer_id, {})
	return {
		"offer_id": offer_id,
		"item_id": str(offer.get("item_id", "")),
		"amount": int(offer.get("amount", 0)),
	}


static func is_offer_entry(entry: Dictionary) -> bool:
	return has_offer(str(entry.get("offer_id", "")))


## Gives [param offer_id] to the player. [param context] keys (all optional):
## "inventory_manager", "player", "reward_manager".
## Returns {"ok": bool, "error": String, "offer_id": String}. Nothing changes
## when ok is false.
static func apply_offer(offer_id: String, context: Dictionary) -> Dictionary:
	if not has_offer(offer_id):
		return _result(false, "invalid_offer", offer_id)
	var offer: Dictionary = OFFERS[offer_id]
	var player: Node = context.get("player")
	var core_id := UpgradeCores.core_for_offer(offer_id)
	if player is Player and player.cores_enabled and not core_id.is_empty():
		var result: Dictionary = player.gain_core(core_id)
		return _result(result["ok"], result["error"], offer_id)
	if str(offer["kind"]) == "item":
		var inventory: InventoryManager = context.get("inventory_manager")
		if inventory == null:
			return _result(false, "missing_inventory", offer_id)
		# add_item is all-or-nothing, so a choice never gives half a reward.
		if not inventory.add_item(str(offer["item_id"]), int(offer["amount"])):
			return _result(false, "inventory_full", offer_id)
		return _result(true, "", offer_id)

	match str(offer["boon"]):
		"coins":
			var rewards: Node = context.get("reward_manager")
			if rewards == null or not rewards.has_method("add_coins"):
				return _result(false, "missing_reward_manager", offer_id)
			rewards.add_coins(int(offer["value"]))
		"full_heal":
			if player == null:
				return _result(false, "missing_player", offer_id)
			var missing: int = player.get_max_hp() - player.get_current_hp()
			# Refused at full HP so the pick is not wasted.
			if missing <= 0:
				return _result(false, "hp_full", offer_id)
			player.heal(missing)
		_:
			if player == null or not player.has_method("add_run_boon"):
				return _result(false, "missing_player", offer_id)
			var res: Dictionary = player.add_run_boon(str(offer["boon"]), float(offer["value"]))
			if not bool(res.get("ok", false)):
				return _result(false, str(res.get("error", "boon_failed")), offer_id)
	return _result(true, "", offer_id)


static func display_info(offer_id: String, player: Node, received: bool = false) -> Array:
	var id := UpgradeCores.core_for_offer(offer_id)
	if player is Player and player.cores_enabled and not id.is_empty():
		var level: int = player.get_core_level(id)
		if not received and level >= UpgradeCores.max_level(id):
			return [UpgradeCores.name_of(id), L10nScript.t("shop.err_boon_full")]
		return [UpgradeCores.name_of(id), UpgradeCores.describe(id, level if received else level + 1)]
	return HudIcons.item_info(offer_id)


static func _result(ok: bool, error: String, offer_id: String) -> Dictionary:
	return {"ok": ok, "error": error, "offer_id": offer_id}
