class_name PlayerCharacters
extends RefCounted
## Playable characters as data (Issue #146). Player, the start menu, the shop and
## the treasure chests all read this table, so a new character is one new entry.
##
## The chosen ID is saved in the run config under CONFIG_KEY. A config without
## the key is an older run (or the default one) and plays as the ranger.

const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")

const CONFIG_KEY := "character"
const RANGER := "ranger"
const WARRIOR := "warrior"
const DEFAULT_ID := RANGER
const IDS: Array[String] = [RANGER, WARRIOR]

## name_key / description_key: L10n keys. melee: swings instead of shooting, and
## dashes through enemies. skin "" keeps the look chosen by the armour.
## excluded_offers: TreasureChoice offers that would do nothing for them.
const CHARACTERS := {
	RANGER: {
		"name_key": "character.ranger.name",
		"description_key": "character.ranger.description",
		"max_hp": 100,
		"attack_damage": 10,
		"attack_interval": 0.35,
		"melee": false,
		"dash_cells": 2,
		"skin": "",
		"weapon": "bow",
		"excluded_offers": [],
	},
	WARRIOR: {
		"name_key": "character.warrior.name",
		"description_key": "character.warrior.description",
		"max_hp": 160,
		"attack_damage": 18,
		"attack_interval": 0.45,
		"melee": true,
		"dash_cells": 3,
		"skin": "knight_m",
		"weapon": "sword",
		"excluded_offers": ["piercing_arrows", "triple_shot", "ricochet_arrows"],
	},
}


static func has(id: Variant) -> bool:
	return id is String and CHARACTERS.has(id)


## Definition of [param id]; unknown IDs fall back to the default character.
static func find(id: String) -> Dictionary:
	return CHARACTERS.get(id, CHARACTERS[DEFAULT_ID])


static func from_config(config: Dictionary) -> String:
	var id: Variant = config.get(CONFIG_KEY, DEFAULT_ID)
	return id if has(id) else DEFAULT_ID


## Copy of [param config] that plays as [param id]. The default character leaves
## the key out, so its configs stay identical to those of older records.
static func with_character(config: Dictionary, id: String) -> Dictionary:
	var result := config.duplicate(true)
	result.erase(CONFIG_KEY)
	if has(id) and id != DEFAULT_ID:
		result[CONFIG_KEY] = id
	return result


## Sprite sheet region shown on the character's menu button.
static func portrait_region(id: String) -> Rect2:
	var skin: String = find(id)["skin"]
	return Atlas.PLAYER_SKIN_FRAMES[skin if not skin.is_empty() else Atlas.DEFAULT_PLAYER_SKIN]["idle"][0]
