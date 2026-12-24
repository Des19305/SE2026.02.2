class_name CoreCard
extends Button
## One choice in the core selection: a stone niche with banners in the colour of
## its tier. LevelUpUI drives the motion through pose(); the card only draws itself.
## The motion uses Control's visual-only offset transform, so the clickable area
## stays where the layout put it and hovering never flickers.

const Art := preload("res://scripts/ui/core_card_art.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")
const FxShader := preload("res://scripts/ui/shaders/core_card_fx.gdshader")
const SIZE := Vector2(Art.CARD * Art.PIXEL)
const PLAQUE_SIZE := Vector2.ONE * Art.PLAQUE * Art.PIXEL
const ICON_SIZE := Vector2.ONE * 64.0
const TORCH_LIGHT := Color("#ff9d3c")

## Colour set by the level this pick would give.
enum Tier { BRONZE, GOLD, EMBER, HEAL }
const TIER_COLORS := {
	Tier.BRONZE: Color("#b88742"),
	Tier.GOLD: Color("#f2c757"),
	Tier.EMBER: Color("#e8603c"),
	Tier.HEAL: Color("#6fb554"),
}
const TIER_BANNERS := {
	Tier.BRONZE: Atlas.WALL_BANNER_BLUE,
	Tier.GOLD: Atlas.WALL_BANNER_YELLOW,
	Tier.EMBER: Atlas.WALL_BANNER_RED,
	Tier.HEAL: Atlas.WALL_BANNER_GREEN,
}

var tier: Tier = Tier.BRONZE
## 0..1, eased by LevelUpUI.
var hover := 0.0
var glow := 0.0

var _plaque: Control
var _fx: ColorRect
var _fx_material := ShaderMaterial.new()


static func tier_for(id: String, next_level: int) -> Tier:
	if not UpgradeCores.has(id):
		return Tier.HEAL
	if next_level <= 1:
		return Tier.BRONZE
	return Tier.GOLD if next_level == 2 else Tier.EMBER


## Builds the pictures ahead of time, so opening the first cards costs nothing.
static func prepare_art() -> void:
	for each in TIER_COLORS:
		Art.card(TIER_BANNERS[each], TIER_COLORS[each])
		Art.plaque(TIER_COLORS[each])


func _init() -> void:
	custom_minimum_size = SIZE
	focus_mode = Control.FOCUS_NONE
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for state in ["normal", "hover", "pressed", "disabled", "focus"]:
		add_theme_stylebox_override(state, StyleBoxEmpty.new())
	offset_transform_enabled = true
	offset_transform_visual_only = true
	offset_transform_pivot_ratio = Vector2(0.5, 0.5)


## Adds the content box (always the first child) and the light layer over it.
func build(content: Control, icon: Texture2D) -> void:
	add_child(content)
	content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT, Control.PRESET_MODE_MINSIZE,
		(Art.FRAME + 1) * Art.PIXEL)
	_plaque = Control.new()
	_plaque.custom_minimum_size = PLAQUE_SIZE
	_plaque.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_plaque.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_plaque.draw.connect(_draw_plaque.bind(icon))
	content.add_child(_plaque)
	content.move_child(_plaque, 1)
	_fx_material.shader = FxShader
	_fx_material.set_shader_parameter("card_size", SIZE)
	_fx_material.set_shader_parameter("color", TORCH_LIGHT.lerp(TIER_COLORS[tier], 0.5))
	_fx = ColorRect.new()
	_fx.material = _fx_material
	_fx.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_fx)
	_fx.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)


func pose(offset: Vector2, card_scale: float, alpha: float, shine: float, flash: float) -> void:
	offset_transform_position = offset
	offset_transform_scale = Vector2.ONE * card_scale
	modulate.a = alpha
	_fx_material.set_shader_parameter("shine", shine)
	_fx_material.set_shader_parameter("flash", flash)
	queue_redraw()


func _draw() -> void:
	# Torch light around the card, in blocks like the art.
	var light := maxf(glow, hover)
	if light > 0.01:
		var color := TORCH_LIGHT.lerp(TIER_COLORS[tier], 0.5)
		for i in 4:
			draw_rect(Rect2(Vector2.ZERO, SIZE).grow(Art.PIXEL * (i + 1)), Color(color, 0.16 * light))
	draw_texture_rect(Art.card(TIER_BANNERS[tier], TIER_COLORS[tier]), Rect2(Vector2.ZERO, SIZE), false,
		Color.WHITE.lerp(Color(1.28, 1.2, 1.08), hover))


func _draw_plaque(icon: Texture2D) -> void:
	_plaque.draw_texture_rect(Art.plaque(TIER_COLORS[tier]), Rect2(Vector2.ZERO, PLAQUE_SIZE), false)
	_plaque.draw_texture_rect(icon, Rect2((PLAQUE_SIZE - ICON_SIZE) * 0.5, ICON_SIZE), false)
