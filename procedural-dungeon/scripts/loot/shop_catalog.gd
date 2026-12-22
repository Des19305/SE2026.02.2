class_name ShopCatalog
extends RefCounted
## The catalogue uses existing item IDs and TreasureChoice effects.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const EquipmentRewards := preload("res://scripts/loot/equipment_rewards.gd")
const RNG_SALT := 8_472_913
const PRICE_PER_FLOOR := 3
const POTION := {"id": TreasureLoot.HEALING_POTION_ID, "name": "Bình máu", "description": "Hồi 35 HP khi sử dụng.", "price": 10, "stock": 2, "icon": "potion"}
const FLASKS: Array[Dictionary] = [
	{"id": TreasureLoot.EXPLOSIVE_FLASK_ID, "name": "Bình nổ", "description": "Ném xa 6 ô, gây 30 sát thương trong bán kính 1,5 ô.", "price": 11, "stock": 2, "icon": "explosive_flask"},
	{"id": TreasureLoot.SPEED_FLASK_ID, "name": "Bình chạy nhanh", "description": "Tăng 40% tốc độ di chuyển trong 8 giây.", "price": 10, "stock": 2, "icon": "speed_flask"},
]
const EQUIPMENT := {
	"leather_cap": {"name": "Mũ da", "price": 15},
	"leather_vest": {"name": "Áo da", "price": 18},
	"iron_helm": {"name": "Mũ sắt", "price": 22},
	"chain_mail": {"name": "Áo giáp xích", "price": 26},
}
## Each entry refers to a TreasureChoice offer. Add new combat offers here.
const BOONS: Array[Dictionary] = [
	{"id": "sharp_arrows", "name": "Mũi tên sắc", "description": "+5 sát thương trong lượt chơi.", "price": 23, "icon": "arrow"},
	{"id": "swift_hands", "name": "Tay nhanh", "description": "Giảm 25% thời gian giữa các đòn đánh.", "price": 26, "icon": "speed"},
	{"id": "second_wind", "name": "Hồi sức", "description": "Hồi đầy HP ngay lập tức.", "price": 20, "icon": "heart"},
	{"id": "piercing_arrows", "name": "Tên xuyên", "description": "Mỗi tên xuyên thêm 1 kẻ địch.", "price": 27, "icon": "arrow"},
	{"id": "triple_shot", "name": "Bắn ba", "description": "Bắn thêm 2 mũi tên mỗi lần đánh.", "price": 35, "icon": "bow"},
	{"id": "ricochet_arrows", "name": "Tên nảy", "description": "Tên nảy thêm 1 lần khi chạm tường.", "price": 24, "icon": "arrow"},
	{"id": "poison_arrows", "name": "Tên độc", "description": "Độc gây 3 sát thương mỗi 0,5 giây, tối đa 3 lần.", "price": 28, "icon": "poison"},
	{"id": "victors_respite", "name": "Sức sống", "description": "Hồi 10 HP sau mỗi phòng chiến đấu.", "price": 31, "icon": "buff"},
]


static func roll(floor_seed: int, room_index: int, floor_number: int = 1, excluded: Array = []) -> Array[Dictionary]:
	var rng := RandomNumberGenerator.new()
	rng.seed = floor_seed + RNG_SALT + room_index * 1_000_033
	var equipment_id := EquipmentRewards.roll_item(rng)
	var equipment := EquipmentRewards.find(equipment_id)
	var entry: Dictionary = EQUIPMENT[equipment_id].duplicate()
	entry.merge({
		"id": equipment_id,
		"description": "+%d HP tối đa." % equipment["max_hp"],
		"stock": 1,
		"icon": "helm" if equipment["slot"] == "helmet" else "armor",
	})
	var boons := BOONS.filter(func(entry: Dictionary) -> bool: return not excluded.has(entry["id"]))
	var boon: Dictionary = boons[rng.randi_range(0, boons.size() - 1)].duplicate()
	boon["stock"] = 1
	boon["offer"] = true
	var flask: Dictionary = FLASKS[rng.randi_range(0, FLASKS.size() - 1)].duplicate()
	var goods: Array[Dictionary] = [POTION.duplicate(), flask, entry, boon]
	for product in goods:
		product["price"] += maxi(0, floor_number - 1) * PRICE_PER_FLOOR
	return goods


static func icon_for(entry: Dictionary) -> Texture2D:
	return HudIcons.item_icon(entry["id"])
