class_name InfernalAmbience
extends CryptAmbience
## Fire torches, rising embers, smoke and a lava lake around the rooms of the
## infernal floor. Visual only, same rules as CryptAmbience.

const LavaShader := preload("res://scripts/rendering/infernal_lava.gdshader")

const FIRE_PALETTE := {
	"k": Color("#1a0f11"),
	"i": Color("#4a3436"),
	"l": Color("#7d5a54"),
	"w": Color("#4a2a20"),
	"d": Color("#9c2412"),
	"m": Color("#ee6a1c"),
	"c": Color("#ffc04a"),
	"h": Color("#fff2c0"),
}

var _lava: Node2D
var _lava_material: ShaderMaterial


func _init(cloud_noise: Texture2D) -> void:
	super(cloud_noise)
	name = "InfernalAmbience"
	glow_color = Color(1.0, 0.46, 0.16, 0.34)
	torch_palette = FIRE_PALETTE
	mote_color = Color(1.0, 0.56, 0.20, 0.75)
	mote_count = 30
	mote_speed = Vector2(12.0, 30.0)
	_mist_material.set_shader_parameter("tint", Vector3(0.62, 0.34, 0.28))
	_mist_material.set_shader_parameter("strength", 0.10)
	_lava_material = ShaderMaterial.new()
	_lava_material.shader = LavaShader
	_lava_material.set_shader_parameter("cloud_noise", cloud_noise)
	_lava = _add_layer("Lava", _draw_lava)
	_lava.material = _lava_material
	move_child(_lava, 0)


func build(grid: DungeonGrid, rooms) -> void:
	# Lava fills only the cells behind the walls, so nobody ever stands on it.
	var mask := Image.create(grid.width, grid.height, false, Image.FORMAT_L8)
	for y in grid.height:
		for x in grid.width:
			if is_lava_cell(grid, Vector2i(x, y)):
				mask.set_pixel(x, y, Color.WHITE)
	_lava_material.set_shader_parameter("lava_mask", ImageTexture.create_from_image(mask))
	_lava_material.set_shader_parameter("map_size", Vector2(grid.width, grid.height) * TILE)
	super(grid, rooms)


## True for solid cells that touch no floor, the ones DungeonRenderer leaves empty.
static func is_lava_cell(grid: DungeonGrid, cell: Vector2i) -> bool:
	for dy in range(-1, 2):
		for dx in range(-1, 2):
			if grid.is_floor(cell + Vector2i(dx, dy)):
				return false
	return true


func refresh() -> void:
	super()
	_lava.queue_redraw()


func _process(delta: float) -> void:
	super(delta)
	if _grid != null and not _reduced_motion:
		_lava_material.set_shader_parameter("drift_time", _time)


func _draw_lava() -> void:
	if _grid != null:
		_lava.draw_rect(Rect2(Vector2.ZERO, Vector2(_grid.width, _grid.height) * TILE), Color.WHITE)
