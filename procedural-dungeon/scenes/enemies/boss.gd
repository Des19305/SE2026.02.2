class_name Boss
extends Enemy
## Boss actor for the Boss Room encounter (Issue #35).

const BOSS_MAX_HP: int = 100
const BOSS_ATTACK_DAMAGE: int = 15
const BOSS_DETECTION_RANGE: int = 16
const BOSS_BODY_COLOR := Color("#ebcb8b")
const BOSS_AGGRO_COLOR := Color("#bf616a")
const BOSS_BORDER_COLOR := Color("#eceff4")


func _init() -> void:
	_attack_damage = BOSS_ATTACK_DAMAGE


func setup(
	new_grid: DungeonGrid,
	target_cell: Vector2i,
	initial_hp: int = BOSS_MAX_HP
) -> Dictionary:
	var result: Dictionary = super.setup(new_grid, target_cell, initial_hp)
	if result.get("ok", false):
		_attack_damage = BOSS_ATTACK_DAMAGE
	return result


func get_detection_range() -> int:
	return BOSS_DETECTION_RANGE


func _get_archetype_frames() -> Array[Rect2]:
	return Atlas.BIG_DEMON_RUN_FRAMES if _move_cooldown > 0.0 else Atlas.BIG_DEMON_IDLE_FRAMES


func _update_visual_sprite() -> void:
	if _visual_sprite == null or not is_instance_valid(_visual_sprite):
		return
	_visual_sprite.texture = _sprite_sheet
	if _sprite_sheet == null:
		return
	var frames := _get_archetype_frames()
	var region: Rect2 = frames[_anim_frame % frames.size()]
	var side := DungeonGrid.CELL_SIZE * 0.85
	var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
	_visual_sprite.region_enabled = true
	_visual_sprite.region_rect = region
	_visual_sprite.flip_h = _facing_left
	_visual_sprite.scale = Vector2(
		draw_size.x / region.size.x,
		draw_size.y / region.size.y
	)
	_visual_sprite.modulate = Color.WHITE
	var base_position := Vector2(
		0.0,
		float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y * 0.5
	)
	_visual_sprite.position = base_position \
		+ (_visual_world_position - position) \
		+ Vector2(0.0, _get_visual_bob_offset())
	_apply_hit_feedback_to_sprite()


func _draw() -> void:
	if not _initialized or _is_dead:
		return
	var side := DungeonGrid.CELL_SIZE * 0.85
	var hp_y := -side * 0.65
	var visual_offset := Vector2.ZERO
	if _visual_sprite != null:
		visual_offset = _get_visual_health_bar_offset()
	if _sprite_sheet != null:
		if _visual_sprite == null:
			var frames := _get_archetype_frames()
			var region: Rect2 = frames[_anim_frame % frames.size()]
			var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
			hp_y = _draw_atlas_sprite(region, draw_size) - 3.0
		else:
			var frames := _get_archetype_frames()
			var region: Rect2 = frames[_anim_frame % frames.size()]
			var draw_size := region.size * (side / maxf(region.size.x, region.size.y))
			hp_y = float(DungeonGrid.CELL_SIZE) * 0.45 - draw_size.y - 3.0
	else:
		var rect := Rect2(Vector2.ONE * (-side * 0.5), Vector2.ONE * side)
		var fill_color := BOSS_AGGRO_COLOR if _state == State.AGGRO else BOSS_BODY_COLOR
		draw_rect(rect, fill_color)
		draw_rect(rect, BOSS_BORDER_COLOR, false, 2.0)
	var font := ThemeDB.fallback_font
	if font != null:
		draw_string(
			font,
			Vector2(
				-side * 0.5 + visual_offset.x,
				hp_y + visual_offset.y
			),
			"%d" % _current_hp,
			HORIZONTAL_ALIGNMENT_CENTER,
			side,
			12,
			TEXT_COLOR
		)
