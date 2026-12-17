class_name HudIcons
extends RefCounted
## Deterministic 16x16 pixel-art ImageTexture sprites for the Player HUD.
## Built purely in memory so icons render crisply in live play and headless tests.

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
}

static var _cache: Dictionary = {}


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
