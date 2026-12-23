class_name HudIcons
extends RefCounted
## Deterministic 16x16 pixel-art ImageTexture sprites for the Player HUD.
## Built purely in memory so icons render crisply in live play and headless tests.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")
const ICON_SIZE := 16

const PALETTE := {
	".": Color(0.0, 0.0, 0.0, 0.0),
	"O": Color("#14161e"),
	"W": Color("#fff5f7"),
	"R": Color("#e03c48"),
	"r": Color("#9e202c"),
	"G": Color("#f6c945"),
	"g": Color("#c9871c"),
	"Y": Color("#fff3b0"),
	"L": Color("#d69f62"),
	"B": Color("#9e5b2c"),
	"b": Color("#5c3118"),
	"S": Color("#d8e2ec"),
	"M": Color("#8d99ae"),
	"m": Color("#566378"),
	"D": Color("#252936"),
	"C": Color("#cfe8f7"),
	"T": Color("#64d6a3"),
	"t": Color("#28866a"),
	"P": Color("#b69af2"),
}

const GRIDS := {
	"heart": [
		"................",
		"..OOOO....OOOO..",
		".ORRRRO..ORRRRO.",
		"ORWWRRROORRRRrrO",
		"ORWRRRRRRRRRRrrO",
		"ORRRRRRRRRRRRrrO",
		"ORRRRRRRRRRRRrrO",
		".ORRRRRRRRRRrrO.",
		".ORRRRRRRRRRrrO.",
		"..ORRRRRRRRrrO..",
		"...ORRRRRRrrO...",
		"....ORRRRrrO....",
		".....ORRRrO.....",
		"......ORrO......",
		".......OO.......",
		"................",
	],
	"coin": [
		"................",
		".....OOOOOO.....",
		"...OOGGGGGGOO...",
		"..OGGYYYYYYGGO..",
		".OGGYGGGGGGgGGO.",
		".OGGYGGYYGGgGGO.",
		"OGGGYGGYYGGggGGO",
		"OGGGYGGYYGGggGGO",
		"OGGGYGGYYGGggGGO",
		"OGGGYGGYYGGggGGO",
		".OGGYGGGGGGgGGO.",
		".OGGGgggggggGGO.",
		"..OGGggggggGGO..",
		"...OOGGGGGGOO...",
		".....OOOOOO.....",
		"................",
	],
	"speed": [
		"................",
		"......OOOOOO....",
		".....OLLLLLLO...",
		".....OBBBBBbO...",
		"..OO.OBBBBBbO...",
		".OSSOOBBBBBbO...",
		"..OSSOBBBBBbO...",
		"...OOOBBBBBbOO..",
		"....OBBBBBBBBBO.",
		"....OBBBBBBBBBO.",
		"....OLLLLLLLLLO.",
		"....ObbbbbbbbbO.",
		"....ObbbbbbbbbO.",
		".....OOOOOOOOO..",
		"................",
		"................",
	],
	"bag": [
		"................",
		".....OOOOOO.....",
		"....ObbbbbbO....",
		"...OOBBBBBBOO...",
		"..OLLLLLLLLLLO..",
		"..OLBBBBBBBBLO..",
		"..OBBBBGGbbbBO..",
		"..OBBBBGGbbbBO..",
		"..ObbbbbbbbbbO..",
		"..OBBBBBBBBBBO..",
		"..OBBbbbbbbBBO..",
		"..OBBBBBBBBBBO..",
		"..ObbbbbbbbbbO..",
		"...OOOOOOOOOO...",
		"................",
		"................",
	],
	"armor": [
		"................",
		"..OOOO....OOOO..",
		".OSSSSO..OSSSSO.",
		"OSSMMMSOOSMMMmmO",
		"OSMMMMMOOMMMMMmO",
		"OOMMMMMMMMMMMmOO",
		"..OMMMSSSSMMMmO.",
		"..OMMMMMMMMMMmO.",
		"..OMMMmmmmMMMmO.",
		"..OMMMMMMMMMMmO.",
		"..OMMMmmmmMMMmO.",
		"..OMMMMMMMMMMmO.",
		"..OmmmmmmmmmmmO.",
		"...OOOOOOOOOOO..",
		"................",
		"................",
	],
	"helm": [
		"................",
		"......OOOO......",
		".....ORRRRO.....",
		"....OSSSSSSO....",
		"...OSSMMMMMMO...",
		"..OSSMMMMMMMMO..",
		"..OMMMMMMMMMmO..",
		"..OMOOOOOOOOmO..",
		"..OMOSSSSSSOmO..",
		"..OMOmmOOmmOmO..",
		"..OMMMMMMMMMmO..",
		"..OMMMmOOmmMmO..",
		"...OMMmOOmmmO...",
		"....OOOOOOOO....",
		"................",
		"................",
	],
	"stairs": [
		"................",
		".OOOOOOOOOOOOOO.",
		".OSSSSSSDDDDDDO.",
		".OMMMMMMDDDDDDO.",
		".OOOSSSSSSDDDDO.",
		".ODOMMMMMMDDDDO.",
		".ODDOOSSSSSSDDO.",
		".ODDDOMMMMMMDDO.",
		".ODDDDOOSSSSSSO.",
		".ODDDDDOMMMMMMO.",
		".ODDDDDDOOSSSSO.",
		".ODDDDDDDOMMMMO.",
		".ODDDDDDDDOmmMO.",
		".OOOOOOOOOOOOOO.",
		"................",
		"................",
	],
	"buff": [
		"................",
		"..OOOOOOOOOOOO..",
		"..ORRRRRRRRRrO..",
		"..OOOOOOOOOOOO..",
		"...OCCCCCCCCO...",
		"...OCGGGGGGCO...",
		"....OCGGGGCO....",
		".....OCGGCO.....",
		".....OCGGCO.....",
		"....OCCGGCCO....",
		"...OCCGGGGCCO...",
		"...OCGGGGGGCO...",
		"..OOOOOOOOOOOO..",
		"..ORRRRRRRRRrO..",
		"..OOOOOOOOOOOO..",
		"................",
	],
	"speaker": [
		"................",
		"......OO........",
		".....OSSO.......",
		"....OSSMO...OO..",
		".OOOSSSMO..OCCO.",
		"OSSMMMMMO....CO.",
		"OSSMMMMMO.OO.CO.",
		"OSSMMMMMO..CO.O.",
		"OSSMMMMMO..CO.O.",
		"OSSMMMMMO.OO.CO.",
		"OSSMMMMMO....CO.",
		".OOOMMMMO..OCCO.",
		"....OMMMO...OO..",
		".....OmmO.......",
		"......OO........",
		"................",
	],
	"speaker_muted": [
		"................",
		"......OO........",
		".....OSSO.......",
		"....OSSMO.......",
		".OOOSSSMO.OO..OO",
		"OSSMMMMMO.OROORO",
		"OSSMMMMMO..ORRO.",
		"OSSMMMMMO...OO..",
		"OSSMMMMMO..ORRO.",
		"OSSMMMMMO.ORrOrO",
		"OSSMMMMMO.OO..OO",
		".OOOMMMMO.......",
		"....OMMMO.......",
		".....OmmO.......",
		"......OO........",
		"................",
	],
	"gear": [
		".....OO..OO.....",
		".....OSOOSO.....",
		"..OOOOSSSSOOOO..",
		"..OSSSSSSSSSSO..",
		"...OSSOOOOSSO...",
		"OOOSSODDDOSSSOOO",
		"OSSSODDDDOSSSSO.",
		"OSSSODDDDOSSSSO.",
		"OOOSSODDDOSSSOOO",
		"...OSSOOOOSSO...",
		"..OSSSSSSSSSSO..",
		"..OOOOSSSSOOOO..",
		".....OSOOSO.....",
		".....OO..OO.....",
	],
	"charm": [
		"......OOO.......",
		".....OGYGO......",
		"....OGYGYGO.....",
		"...OGYPPYGO.....",
		"...OGPPPPGO.....",
		"....OGPPGO......",
		".....OGGO.......",
		"......OO........",
		".....OGGO.......",
		"....OGGGGO......",
		".....OGGO.......",
		"......OO........",
	],
	"ring": [
		"................",
		".....OOOOOO.....",
		"...OOGYYYYGOO...",
		"..OGYGOOOOGYGO..",
		"..OGGO....OGGO..",
		".OGGO......OGGO.",
		".OGGO......OGGO.",
		".OGGO......OGGO.",
		"..OGGO....OGGO..",
		"..OGGGOOOOGGGO..",
		"...OOGGGGGGOO...",
		".....OOOOOO.....",
	],
	"sharp": [
		"..........OOO...",
		".........OSSO...",
		"........OSSO....",
		".......OSSO.....",
		"......OSSO......",
		".....OSSO.......",
		"....OSSO........",
		"...OSSO.........",
		"..OSSO..........",
		".OBBO...........",
		"OBBO............",
		"OBO.............",
		"OO..............",
	],
	"pierce": [
		"...........OO...",
		"..........OSO...",
		".........OSSO...",
		"........OSS.....",
		"...OOOOOSSO.....",
		"...ORROSSO......",
		"...OROSSOOO.....",
		"...OOSSOORO.....",
		"....OSSOORO.....",
		"...OSSOOOOO.....",
		"..OSSO..........",
		".OBBO...........",
		"OOO.............",
	],
	"triple": [
		"..........OOO...",
		".........OSSO...",
		".......OSSO.....",
		".....OSSO.......",
		"...OSSO.........",
		"..OOO...........",
		"............OOO.",
		"...OBSSSSSSSSSO.",
		"..OOO.......OOO.",
		"...OSSO.........",
		".....OSSO.......",
		".......OSSO.....",
		".........OSSO...",
		"..........OOO...",
	],
	"ricochet": [
		".........OOOOOO.",
		".........OMMMMM.",
		"........OSSOOOM.",
		".......OSSO..OM.",
		"......OSSO...OM.",
		".....OSSO....OM.",
		"....OSSO.....OM.",
		"...OSSO......OM.",
		"..OOO........OM.",
		"...OSS.......OM.",
		"....OSS......OM.",
		".....OSS.....OM.",
		"......OOO....OM.",
	],
	"poison_arrow": [
		"..........OOO...",
		".........OTTO...",
		"........OTTO....",
		".......OTTO.....",
		"......OTTO......",
		".....OTTO.......",
		"....OTTO........",
		"...OTTO.........",
		"..OTTO.....OO...",
		"..OBO.....OTTO..",
		".OBO.....OTTTTO.",
		"OOO......OTTTTO.",
		"..........OttO..",
		"...........OO...",
	],
	"revive": [
		"......OOOO......",
		".....ORRRRO.....",
		"....ORWWRRO.....",
		"....ORWWRRO.....",
		".OOOORRRRROOOO..",
		".ORRRRRRRRRRRO..",
		".ORRRRRRRRRRRO..",
		".OOOORRRRROOOO..",
		"....ORRRRRO.....",
		"....ORRRRRO.....",
		".....OOOO.......",
	],
	"swift": [
		"..........OOO...",
		".........OGYO...",
		"......O.OGYO....",
		".....OGOGYO.....",
		"....OGYGYOO.....",
		"...OGYYGGO......",
		"..OGYYGO........",
		".OGYYGO.........",
		".OOOGYO.........",
		"...OGYO.........",
		"..OGYO..........",
		".OGYO...........",
		"OOO.............",
	],
	"dash_slash": [
		"................",
		"............OOO.",
		"..OOOOO....OSWO.",
		".OCCCCO...OSSMO.",
		"..OOOO...OSSMO..",
		"........OSSMO...",
		".OOOO..OSSMO....",
		"OCCTO.OSSMO.....",
		".OOO.OSSMO......",
		"....OSSMO.......",
		"..OOGGMO........",
		"...OBBOGO.......",
		"..OBBO.OO.......",
		".OBBO...........",
		"..OO............",
		"................",
	],
	"potion_pack": [
		"...OO.....OO....",
		"...OBO....OBO...",
		"...OOO....OOO...",
		"..ORRRO..ORRRO..",
		".ORWRRROORWRRRO.",
		".ORRRRROORRRRRO.",
		".ORRRRROORRRRRO.",
		".ORRRrrOORRRrrO.",
		"..OOOOO..OOOOO..",
	],
	"fan_shot": [
		"................",
		"....OO....OO....",
		"...OSSO..OSSO...",
		"...OSCO..OCSO...",
		"....OSC..CSO....",
		"..OO.OS..SO.OO..",
		".OSSO.O..O.OSSO.",
		"..OSCO.OO.OCSO..",
		"...OSCOSSOOCSO..",
		"....OSCSSCSO....",
		".....OOOOOO.....",
		"......OBBO......",
		"......OBBO......",
		".......OO.......",
		"................",
		"................",
	],
	"explosive_arrow": [
		"................",
		".........OOOO...",
		"........ORYYRO..",
		".......ORWYYRRO.",
		".......ORRYRRrO.",
		"......OOSRROrO..",
		".....OSSO.OOO...",
		"....OSSO........",
		"...OSSO.........",
		"..OSSO..........",
		".OBBO...........",
		"OBBO............",
		"OBO.............",
		"OO..............",
		"................",
		"................",
	],
	"arrow_rain": [
		"................",
		"...OO......OO...",
		"..OCCO....OCCO..",
		"...OCO.....OCO..",
		"...OBO..OO.OBO..",
		"..OSBO.OCCOSBO..",
		"..OSSO..OCOSSO..",
		"...OO...OBO.OO..",
		".......OSBO.....",
		"..OO...OSSO..OO.",
		".OCCO...OO..OCCO",
		"..OCO.......OCO.",
		"..OBO..OOOO.OBO.",
		".OSSO.OCCCCOSSO.",
		"..OO...OOOO..OO.",
		"................",
	],
	"earthshatter": [
		"................",
		".......OO.......",
		"......ODDO......",
		".....ODDDDO.....",
		"...OOODDDDOOO...",
		"..ODDDODDDDDDO..",
		".ODDDDDDDDDDDDO.",
		"ODDDDDDDDDDDDDDO",
		"ODDDDDDDDDDDDDDO",
		".ODDDODDDDDDDO..",
		"..OOODDDDDOOO...",
		".....ODDDO......",
		".......ODO......",
		".......O........",
		"................",
		"................",
	],
}

static var _cache: Dictionary = {}


const CORE_SYMBOLS := {
	"vitality": "heart", "power": "sharp", "haste": "swift", "swiftness": "speed",
	"respite": "revive", "focus": "charm", "poison": "poison_arrow",
	"multishot": "triple", "pierce": "pierce", "ricochet": "ricochet",
	"dash_slash": "dash_slash",
	"fan_shot": "fan_shot", "explosive_arrow": "explosive_arrow", "arrow_rain": "arrow_rain",
	"earthshatter": "earthshatter",
	"heal": "heart",
}


static func core_icon(id: String) -> Texture2D:
	if id == "wide_slash":
		return item_icon("sword")
	return get_icon(CORE_SYMBOLS.get(id, "charm"))


static func core_badge(id: String, level: int) -> Control:
	var badge := HBoxContainer.new()
	badge.add_theme_constant_override("separation", 1)
	badge.tooltip_text = "%s · %s\n%s" % [UpgradeCores.name_of(id),
		L10nScript.t("core.level", [level]), UpgradeCores.describe(id, level)]
	badge.mouse_filter = Control.MOUSE_FILTER_PASS
	var icon := TextureRect.new()
	icon.texture = core_icon(id)
	icon.custom_minimum_size = Vector2(16, 16)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(icon)
	var label := Label.new()
	label.text = str(level)
	label.add_theme_font_size_override("font_size", 14)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.add_child(label)
	return badge


static func get_icon(icon_name: String) -> ImageTexture:
	if _cache.has(icon_name):
		return _cache[icon_name] as ImageTexture
	if not GRIDS.has(icon_name):
		return null
	var rows: Array = GRIDS[icon_name]
	var img := Image.create_empty(ICON_SIZE, ICON_SIZE, false, Image.FORMAT_RGBA8)
	for y in range(mini(rows.size(), ICON_SIZE)):
		var row: String = rows[y]
		for x in range(mini(row.length(), ICON_SIZE)):
			var ch: String = row[x]
			var color: Color = PALETTE.get(ch, PALETTE["."])
			img.set_pixel(x, y, color)
	var tex := ImageTexture.create_from_image(img)
	_cache[icon_name] = tex
	return tex

# Display metadata is shared by all item surfaces.
const ITEMS := {
	"healing_potion": ["Bình máu", "+35 HP", "Hồi 35 máu khi uống."],
	"explosive_flask": ["Bình nổ", "30 sát thương", "Ném xa 6 ô, gây 30 sát thương trong bán kính 1,5 ô. Cần đóng túi để ném."],
	"speed_flask": ["Bình tốc", "+40% tốc độ · 8 giây", "Tăng 40% tốc độ di chuyển trong 8 giây."],
	"vital_charm": ["Bùa sinh lực", "+15 HP tối đa", "Trang sức tăng 15 máu tối đa."],
	"vital_helm": ["Mũ sinh lực", "+20 HP tối đa", "Mũ tăng 20 máu tối đa."],
	"vital_armor": ["Giáp sinh lực", "+30 HP tối đa", "Giáp tăng 30 máu tối đa."],
	"leather_cap": ["Mũ da", "+10 HP tối đa", "Mũ tăng 10 máu tối đa."],
	"leather_vest": ["Áo da", "+15 HP tối đa", "Áo tăng 15 máu tối đa."],
	"iron_helm": ["Mũ sắt", "+20 HP tối đa", "Mũ tăng 20 máu tối đa."],
	"chain_mail": ["Giáp xích", "+30 HP tối đa", "Giáp tăng 30 máu tối đa."],
	"potion_pack": ["Cặp bình máu", "2 × 35 HP", "Nhận 2 bình máu, mỗi bình hồi 35 máu."],
	"sharp_arrows": ["Vũ khí sắc", "+5 sát thương", "Tăng 5 sát thương trong lượt chơi."],
	"swift_hands": ["Tay nhanh", "-25% hồi đòn", "Giảm 25% thời gian giữa các đòn đánh."],
	"coin_pouch": ["Túi xu", "+25 xu", "Nhận ngay 25 xu."],
	"second_wind": ["Hồi sức", "Hồi đầy HP", "Hồi đầy máu ngay lập tức."],
	"piercing_arrows": ["Tên xuyên", "+1 lần xuyên", "Mỗi tên xuyên thêm một kẻ địch."],
	"triple_shot": ["Bắn ba", "+2 mũi tên", "Bắn thêm hai mũi tên chếch sang hai bên."],
	"ricochet_arrows": ["Tên nảy", "+1 lần nảy", "Mỗi tên nảy thêm một lần khi chạm tường."],
	"poison_arrows": ["Vũ khí độc", "3 ST / 0,5 giây", "Gây độc mỗi 0,5 giây, tối đa 3 lần. Bắn trúng làm mới độc."],
	"victors_respite": ["Sức sống", "+10 HP / phòng", "Hồi 10 máu sau khi dọn phòng chiến đấu."],
	"bow": ["Cung", "Vũ khí hai tay", "Cung sử dụng cả hai ô vũ khí."],
	"sword": ["Kiếm", "Vũ khí", "Vũ khí cận chiến."],
}
const REGIONS := {
	"healing_potion": Atlas.FLASK_BIG_RED,
	"explosive_flask": Atlas.FLASK_BIG_YELLOW,
	"speed_flask": Atlas.FLASK_BIG_BLUE,
	"bow": Atlas.WEAPON_BOW,
	"sword": Atlas.WEAPON_REGULAR_SWORD,
	"weapon": Atlas.WEAPON_REGULAR_SWORD,
}
const SYMBOLS := {
	"vital_charm": "charm", "vital_helm": "helm", "vital_armor": "armor",
	"leather_cap": "helm", "leather_vest": "armor", "iron_helm": "helm", "chain_mail": "armor",
	"potion_pack": "potion_pack", "sharp_arrows": "sharp", "swift_hands": "swift",
	"coin_pouch": "coin", "second_wind": "heart", "piercing_arrows": "pierce",
	"triple_shot": "triple", "ricochet_arrows": "ricochet", "poison_arrows": "poison_arrow",
	"victors_respite": "revive", "helmet": "helm", "boots": "speed", "accessory": "ring",
}
const GEAR_TINTS := {
	"leather_cap": Color("#d6a16b"), "leather_vest": Color("#d6a16b"),
	"vital_helm": Color("#a6e3b6"), "vital_armor": Color("#a6e3b6"),
}
const ITEMS_EN := {
	"healing_potion": ["Healing Potion", "+35 HP", "Restores 35 HP when consumed."],
	"explosive_flask": ["Explosive Flask", "30 damage", "Throw up to 6 tiles, dealing 30 damage in a 1.5-tile radius. Close inventory to throw."],
	"speed_flask": ["Speed Flask", "+40% speed · 8s", "Increases movement speed by 40% for 8 seconds."],
	"vital_charm": ["Vital Charm", "+15 Max HP", "Accessory that increases Max HP by 15."],
	"vital_helm": ["Vital Helm", "+20 Max HP", "Helmet that increases Max HP by 20."],
	"vital_armor": ["Vital Armor", "+30 Max HP", "Armor that increases Max HP by 30."],
	"leather_cap": ["Leather Cap", "+10 Max HP", "Helmet that increases Max HP by 10."],
	"leather_vest": ["Leather Vest", "+15 Max HP", "Armor that increases Max HP by 15."],
	"iron_helm": ["Iron Helm", "+20 Max HP", "Helmet that increases Max HP by 20."],
	"chain_mail": ["Chain Mail", "+30 Max HP", "Armor that increases Max HP by 30."],
	"potion_pack": ["Potion Pack", "2 × 35 HP", "Grants 2 healing potions, each restoring 35 HP."],
	"sharp_arrows": ["Sharp Weapon", "+5 damage", "Increases attack damage by 5 for this run."],
	"swift_hands": ["Swift Hands", "-25% cooldown", "Reduces time between attacks by 25%."],
	"coin_pouch": ["Coin Pouch", "+25 coins", "Immediately grants 25 coins."],
	"second_wind": ["Second Wind", "Full HP", "Immediately restores HP to full."],
	"piercing_arrows": ["Piercing Arrows", "+1 pierce", "Arrows pierce through one additional enemy."],
	"triple_shot": ["Triple Shot", "+2 arrows", "Fires two additional angled arrows."],
	"ricochet_arrows": ["Ricochet Arrows", "+1 bounce", "Arrows bounce once more off walls."],
	"poison_arrows": ["Poison Weapon", "3 DMG / 0.5s", "Deals poison damage every 0.5s, up to 3 ticks. Hits refresh poison."],
	"victors_respite": ["Victor's Respite", "+10 HP / room", "Restores 10 HP after clearing a combat room."],
	"bow": ["Bow", "Two-handed", "Bow occupies both weapon slots."],
	"sword": ["Sword", "Weapon", "Melee weapon."],
}
const SLOT_NAMES := {"weapon": "Vũ khí", "helmet": "Mũ", "armor": "Giáp", "boots": "Giày", "accessory": "Trang sức"}
const SLOT_NAMES_EN := {"weapon": "Weapon", "helmet": "Helmet", "armor": "Armor", "boots": "Boots", "accessory": "Accessory"}


static func item_icon(id: String, definition: ItemData = null) -> Texture2D:
	if REGIONS.has(id):
		if not _cache.has(id):
			var tex := AtlasTexture.new()
			tex.atlas = Atlas.get_texture()
			tex.region = REGIONS[id]
			_cache[id] = tex
		return _cache[id]
	if SYMBOLS.has(id):
		var symbol: String = SYMBOLS[id]
		if GEAR_TINTS.has(id):
			if not _cache.has(id):
				# Copy first: the headless renderer returns the shared image itself.
				var image: Image = get_icon(symbol).get_image().duplicate()
				for y in image.get_height():
					for x in image.get_width():
						image.set_pixel(x, y, image.get_pixel(x, y) * GEAR_TINTS[id])
				_cache[id] = ImageTexture.create_from_image(image)
			return _cache[id]
		return get_icon(symbol)
	if definition != null:
		if definition.icon != null:
			return definition.icon
		if definition.item_type == "equipment" and not definition.allowed_slot_types.is_empty():
			return item_icon(definition.allowed_slot_types[0])
		if definition.item_type == "consumable":
			return item_icon("healing_potion")
	var existing := get_icon(id)
	return existing if existing != null else get_icon("bag")


static func item_info(id: String, definition: ItemData = null) -> Array:
	if id in ["fan_shot", "explosive_arrow", "arrow_rain", "earthshatter"]:
		return [
			L10nScript.t("skill.%s.name" % id),
			L10nScript.t("skill.%s.short" % id),
			L10nScript.t("skill.%s.description" % id),
		]
	var is_en := L10nScript.get_locale() == L10nScript.LOCALE_EN
	var table := ITEMS_EN if is_en else ITEMS
	if table.has(id):
		return table[id]
	if definition != null:
		return [definition.name, definition.description, definition.description]
	var slot_table := SLOT_NAMES_EN if is_en else SLOT_NAMES
	if is_en:
		return [slot_table.get(id, id.capitalize()), "Equipment slot", "Place matching equipment in this slot."]
	return [slot_table.get(id, id.capitalize()), "Ô trang bị", "Đặt trang bị phù hợp vào ô này."]


static func tooltip(id: String, definition: ItemData = null) -> String:
	var info := item_info(id, definition)
	return "%s\n%s" % [info[0], info[2]]
