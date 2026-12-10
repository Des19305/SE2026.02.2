extends RefCounted

const PlayerScript := preload("res://scenes/player/player.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const MainScript := preload("res://main.gd")
const DungeonTilesetSpritesScript := preload("res://scripts/visuals/dungeon_tileset_sprites.gd")


func _open_grid(w: int = 14, h: int = 7, walls: Array = []) -> DungeonGrid:
	var tiles: Array = []
	for y in range(h):
		var row: Array = []
		for x in range(w):
			if x == 0 or y == 0 or x == w - 1 or y == h - 1:
				row.append(0)
			else:
				row.append(1)
		tiles.append(row)
	for wcell in walls:
		tiles[wcell.y][wcell.x] = 0
	var dungeon := {
		"ok": true,
		"error": "",
		"seed": 1,
		"width": w,
		"height": h,
		"tiles": tiles,
		"rooms": [],
		"start_cell": Vector2i(1, 1),
		"boss_cell": Vector2i(w - 2, h - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func test_8dir_input_combining() -> String:
	if PlayerScript.combine_direction_inputs(true, false, false, true) != Vector2i(1, -1):
		return "W+D should combine to (1, -1)"
	if PlayerScript.combine_direction_inputs(false, true, true, false) != Vector2i(-1, 1):
		return "S+A should combine to (-1, 1)"
	if PlayerScript.combine_direction_inputs(true, false, true, false) != Vector2i(-1, -1):
		return "W+A should combine to (-1, -1)"
	if PlayerScript.combine_direction_inputs(false, true, false, true) != Vector2i(1, 1):
		return "S+D should combine to (1, 1)"
	if PlayerScript.combine_direction_inputs(true, true, false, false) != Vector2i.ZERO:
		return "W+S should cancel to ZERO"
	if PlayerScript.combine_direction_inputs(false, false, true, true) != Vector2i.ZERO:
		return "A+D should cancel to ZERO"
	if PlayerScript.combine_direction_inputs(true, false, false, false) != Vector2i.UP:
		return "W alone should return UP"
	return ""


func test_4dir_backward_compatibility_and_8dir_movement() -> String:
	var grid := _open_grid()
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	if player.try_move(Vector2i(1, 1))["ok"] != false:
		message = "default try_move must reject diagonal for 4-dir backward compatibility"
	elif player.cell != Vector2i(1, 1):
		message = "rejected 4-dir try_move must not move player"
	elif not player.set_facing_direction(Vector2i(1, -1)) or player.facing_direction != Vector2i(1, -1):
		message = "set_facing_direction must accept 8-dir unit vectors"
	elif player.set_facing_direction(Vector2i.ZERO) or player.set_facing_direction(Vector2i(2, 0)):
		message = "set_facing_direction must reject ZERO and non-unit vectors"
	else:
		var diag: Dictionary = player.try_move_8dir(Vector2i(1, 1))
		if not diag.get("ok", false) or player.cell != Vector2i(2, 2):
			message = "try_move_8dir should move diagonally to (2, 2)"
		elif player.facing_direction != Vector2i(1, 1):
			message = "facing_direction should update to (1, 1) after diagonal move"
		else:
			var diag2: Dictionary = player.try_move(Vector2i(1, -1), true)
			if not diag2.get("ok", false) or player.cell != Vector2i(3, 1):
				message = "try_move(dir, true) should move diagonally to (3, 1)"
			elif player.facing_direction != Vector2i(1, -1):
				message = "facing_direction should update to (1, -1)"

	player.free()
	return message


func test_diagonal_corner_cutting_prevented_by_walls_and_locked_doors() -> String:
	var grid := _open_grid(6, 6, [Vector2i(2, 1)])
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	if player.try_move_8dir(Vector2i(1, 1))["ok"] != false or player.cell != Vector2i(1, 1):
		message = "diagonal move must be blocked when horizontal corner neighbor (2, 1) is a wall"
	else:
		grid = _open_grid(6, 6, [Vector2i(1, 2)])
		player.setup(grid)
		if player.try_move_8dir(Vector2i(1, 1))["ok"] != false or player.cell != Vector2i(1, 1):
			message = "diagonal move must be blocked when vertical corner neighbor (1, 2) is a wall"
		else:
			grid = _open_grid(6, 6)
			player.setup(grid)
			grid.set_cell_locked(Vector2i(2, 1), true)
			if player.try_move_8dir(Vector2i(1, 1))["ok"] != false or player.cell != Vector2i(1, 1):
				message = "diagonal move must be blocked when corner neighbor (2, 1) is a locked door"

	player.free()
	return message


func test_cell_changed_signal_and_locked_door_hooks() -> String:
	var grid := _open_grid(6, 6)
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var cell_events: Array = []
	player.cell_changed.connect(
		func(old_cell: Vector2i, new_cell: Vector2i) -> void:
			cell_events.append([old_cell, new_cell])
	)

	var blocked_set := {Vector2i(3, 1): true}
	player.set_cell_blocked_checker(func(c: Vector2i) -> bool: return blocked_set.has(c))

	var r1: Dictionary = player.try_move(Vector2i.RIGHT)
	var r_blocked: Dictionary = player.try_move(Vector2i.RIGHT)
	var r2: Dictionary = player.try_move_8dir(Vector2i(-1, 1))

	var message := ""
	if not r1["ok"] or r_blocked["ok"] or not r2["ok"]:
		message = "expected first move and diagonal move to succeed and locked door (3, 1) to block"
	elif cell_events != [[Vector2i(1, 1), Vector2i(2, 1)], [Vector2i(2, 1), Vector2i(1, 2)]]:
		message = "cell_changed emitted %s, expected [[(1,1),(2,1)], [(2,1),(1,2)]]" % str(cell_events)

	player.free()
	return message


func test_projectile_normalized_speed_cardinal_vs_diagonal() -> String:
	var grid := _open_grid(14, 14)
	var player: Player = PlayerScript.new()
	player.setup(grid)

	player.set_facing_direction(Vector2i.RIGHT)
	var card_res: Dictionary = player.fire_projectile()
	player._attack_cooldown = 0.0
	player.set_facing_direction(Vector2i(1, 1))
	var diag_res: Dictionary = player.fire_projectile()

	var p_card: Node2D = card_res["projectile"]
	var p_diag: Node2D = diag_res["projectile"]
	var start_pos := grid.cell_center(Vector2i(1, 1))

	p_card.advance(0.1)
	p_diag.advance(0.1)

	var dist_card: float = p_card.position.distance_to(start_pos)
	var dist_diag: float = p_diag.position.distance_to(start_pos)
	var expected: float = ProjectileScript.SPEED * 0.1

	var message := ""
	if absf(dist_card - expected) > 0.01 or absf(dist_diag - expected) > 0.01:
		message = "cardinal (%f) and diagonal (%f) projectile speeds must both equal %f" % [dist_card, dist_diag, expected]

	p_card.free()
	p_diag.free()
	player.free()
	return message


func test_projectile_substepping_prevents_wall_and_door_tunneling() -> String:
	var grid := _open_grid(12, 5, [Vector2i(3, 1)])
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_facing_direction(Vector2i.RIGHT)

	var wall_hits: Array = []
	var p_wall: Node2D = player.fire_projectile()["projectile"]
	p_wall.hit_obstacle.connect(func(c: Vector2i) -> void: wall_hits.append(c))
	p_wall.advance(0.5)  # 240 px > 7 cells: would tunnel past 1-tile wall at (3, 1) without substepping

	var message := ""
	if p_wall.is_active():
		message = "projectile must despawn when hitting 1-tile wall"
	elif wall_hits != [Vector2i(3, 1)]:
		message = "projectile should hit wall at (3, 1), got %s" % str(wall_hits)
	else:
		p_wall.free()
		grid = _open_grid(12, 5)
		player.setup(grid)
		player._attack_cooldown = 0.0
		grid.set_cell_locked(Vector2i(3, 1), true)
		var door_hits: Array = []
		var p_door: Node2D = player.fire_projectile()["projectile"]
		p_door.hit_obstacle.connect(func(c: Vector2i) -> void: door_hits.append(c))
		p_door.advance(0.5)
		if p_door.is_active() or door_hits != [Vector2i(3, 1)]:
			message = "projectile must be blocked by locked door at (3, 1) without tunneling"
		p_door.free()

	player.free()
	return message


func test_projectile_hits_enemy_respects_cooldown_and_max_range() -> String:
	var grid := _open_grid(16, 5)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var dummy: Node2D = CombatDummyScript.new()
	dummy.setup(Vector2i(4, 1), grid, 25)

	player.setup_combat(combat, func(c: Vector2i) -> Node:
		return dummy if c == dummy.cell else null
	)
	player.set_facing_direction(Vector2i.RIGHT)

	var resolved_events: Array = []
	combat.attack_resolved.connect(func(a: Node, t: Node, d: int) -> void: resolved_events.append([a, t, d]))

	var fire_1: Dictionary = player.fire_projectile()
	var fire_2: Dictionary = player.fire_projectile()
	var proj: Node2D = fire_1["projectile"]

	var message := ""
	if not fire_1.get("ok", false) or proj == null:
		message = "fire_projectile should succeed when alive and off cooldown"
	elif fire_2.get("ok", true) or fire_2.get("error", "") != "attack_on_cooldown":
		message = "fire_projectile must respect player.get_attack_cooldown()"
	else:
		proj.advance(0.5)
		if proj.is_active():
			message = "projectile must despawn after hitting enemy"
		elif dummy.get_current_hp() != 15:
			message = "enemy HP should drop from 25 to 15, got %d" % dummy.get_current_hp()
		elif resolved_events.size() != 1 or resolved_events[0][1] != dummy or resolved_events[0][2] != player.get_attack_damage():
			message = "CombatManager.resolve_attack should resolve projectile hit with player.get_attack_damage()"
		else:
			player._attack_cooldown = 0.0
			player.setup_combat(combat, func(_c: Vector2i) -> Node: return null)
			var p_range: Node2D = player.fire_projectile()["projectile"]
			var expired_events: Array = []
			p_range.expired.connect(func() -> void: expired_events.append(true))
			p_range.advance(1.0)
			if p_range.is_active() or expired_events.size() != 1:
				message = "projectile must despawn and emit expired after exceeding PROJECTILE_RANGE"
			p_range.free()

	if is_instance_valid(proj):
		proj.free()
	dummy.free()
	player.free()
	combat.free()
	return message


func test_player_hp_heal_and_death_triggers_game_over() -> String:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScript.new()
	var temp_dir := "user://test_player_8dir_runs_%d" % Time.get_ticks_usec()
	main.records_dir = temp_dir
	tree.root.add_child(main)

	var ended_events: Array = []
	main.run_manager.run_ended.connect(
		func(won: bool, reason: String) -> void:
			ended_events.append([won, reason])
	)

	var p: Player = main.player
	p.set_invulnerability_duration(0.0)
	var dmg_res: Dictionary = p.take_damage(30)
	var hp_after_dmg: int = p.get_current_hp()
	var heal_res: Dictionary = p.heal(10)
	var hp_after_heal: int = p.get_current_hp()
	var fatal_res: Dictionary = p.take_damage(999)

	var message := ""
	if not dmg_res.get("ok", false) or hp_after_dmg != 70:
		message = "take_damage(30) should reduce HP to 70 (res=%s, hp=%d)" % [str(dmg_res), hp_after_dmg]
	elif not heal_res.get("ok", false) or hp_after_heal != 80:
		message = "heal(10) should restore HP to 80 (hp=%d)" % hp_after_heal
	elif not fatal_res.get("defeated", false) or p.is_alive():
		message = "fatal damage should mark player defeated"
	elif ended_events != [[false, "player died"]]:
		message = "player.died should trigger Main._on_player_died -> run_ended(false, 'player died'), got %s" % str(ended_events)

	tree.root.remove_child(main)
	main.free()
	return message


func test_0x72_sprite_frames_and_arrow_rotation() -> String:
	var grid := _open_grid()
	var player := PlayerScript.new()
	player.setup(grid)

	var idle_names: Array[String] = DungeonTilesetSpritesScript.get_player_frame_names("ranger", "idle")
	var run_names: Array[String] = DungeonTilesetSpritesScript.get_player_frame_names("ranger", "run")
	var hit_names: Array[String] = DungeonTilesetSpritesScript.get_player_frame_names("ranger", "hit")
	var boss_names: Array[String] = DungeonTilesetSpritesScript.get_boss_frame_names("idle")

	var message := ""
	if player.player_class != "ranger":
		message = "Player.player_class should default to 'ranger', got '%s'" % player.player_class
	elif idle_names.size() != 4 or run_names.size() != 4 or hit_names != ["elf_m_hit_anim_f0.png"]:
		message = "Expected 4 idle, 4 run, and 1 hit elf_m frame names (got %d, %d, %s)" % [idle_names.size(), run_names.size(), str(hit_names)]
	elif boss_names.size() != 4 or boss_names[0] != "big_demon_idle_anim_f0.png":
		message = "Expected 4 big_demon idle frame names, got %s" % str(boss_names)
	elif not is_equal_approx(DungeonTilesetSpritesScript.arrow_rotation_for_direction(Vector2i.UP), 0.0):
		message = "Up arrow rotation should be 0.0"
	elif not is_equal_approx(DungeonTilesetSpritesScript.arrow_rotation_for_direction(Vector2i.RIGHT), PI * 0.5):
		message = "Right arrow rotation should be PI/2"
	elif not is_equal_approx(DungeonTilesetSpritesScript.arrow_rotation_for_direction(Vector2i(1, -1)), PI * 0.25):
		message = "Up-right arrow rotation should be PI/4"
	elif player.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		message = "Player should use TEXTURE_FILTER_NEAREST"

	player.free()
	return message


func test_0x72_animation_cycling_flip_h_and_missing_fallback() -> String:
	DungeonTilesetSpritesScript.clear_cache()
	var missing_tex := DungeonTilesetSpritesScript.load_texture("res://assets/0x72_dungeon/frames/elf_m_idle_anim_f0.png")
	var missing_frames := DungeonTilesetSpritesScript.get_player_frames("ranger", "idle")
	var missing_arrow := DungeonTilesetSpritesScript.get_arrow_texture()

	var grid := _open_grid()
	var player := PlayerScript.new()
	player.setup(grid)
	var fallback_has_tex: bool = player.has_sprite_texture()

	# Inject synthetic 16x16 textures to verify animation cycling and state transitions without disk PNGs.
	var img := Image.create(16, 16, false, Image.FORMAT_RGBA8)
	var tex_a := ImageTexture.create_from_image(img)
	var tex_b := ImageTexture.create_from_image(img)
	player._idle_frames = [tex_a, tex_b]
	player._run_frames = [tex_a, tex_b]
	player._hit_frames = [tex_a]
	player._update_active_sprite_frame()

	var start_frame: int = player.get_animation_frame_index()
	player._process(0.2)
	var next_idle_frame: int = player.get_animation_frame_index()

	player.try_move_8dir(Vector2i.RIGHT)
	var run_state: String = player.get_animation_state()
	var flipped_right: bool = player.is_sprite_flipped_h()
	player.try_move_8dir(Vector2i.LEFT)
	var flipped_left: bool = player.is_sprite_flipped_h()

	player.take_damage(10)
	player._process(0.01)
	var hit_state: String = player.get_animation_state()

	var proj := ProjectileScript.new()
	proj.setup(player, Vector2i(1, -1), grid)

	var message := ""
	if missing_tex != null or not missing_frames.is_empty() or missing_arrow != null or fallback_has_tex:
		message = "Absent 0x72 textures must safely fall back to null / empty arrays"
	elif start_frame != 0 or next_idle_frame == start_frame:
		message = "Idle animation should cycle frames over delta (start=%d, next=%d)" % [start_frame, next_idle_frame]
	elif run_state != "run":
		message = "Moving should switch animation state to 'run', got '%s'" % run_state
	elif hit_state != "hit":
		message = "Post-hit invulnerability should switch animation state to 'hit', got '%s'" % hit_state
	elif not flipped_left or flipped_right:
		message = "Player sprite flip_h should be true when facing left and false when facing right"
	elif proj.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		message = "Projectile should use TEXTURE_FILTER_NEAREST"

	proj.free()
	player.free()
	return message


func test_facing_indicator_points_update_across_all_8_directions() -> String:
	var grid := _open_grid()
	var player := PlayerScript.new()
	player.setup(grid)

	var dirs: Array[Vector2i] = [
		Vector2i.UP,
		Vector2i(1, -1),
		Vector2i.RIGHT,
		Vector2i(1, 1),
		Vector2i.DOWN,
		Vector2i(-1, 1),
		Vector2i.LEFT,
		Vector2i(-1, -1),
	]
	var expected_tip_len: float = (
		PlayerScript.FACING_INDICATOR_DISTANCE + PlayerScript.FACING_INDICATOR_LENGTH * 0.5
	)
	var message := ""
	for dir in dirs:
		if not player.set_facing_direction(dir):
			message = "set_facing_direction(%s) failed" % str(dir)
			break
		var pts: PackedVector2Array = player.get_facing_indicator_points()
		if pts.size() != 3:
			message = "Facing indicator must return 3 triangle vertices for %s" % str(dir)
			break
		var expected_tip := Vector2(dir).normalized() * expected_tip_len
		if not pts[0].is_equal_approx(expected_tip):
			message = "Facing indicator tip mismatch for %s: expected %s, got %s" % [str(dir), str(expected_tip), str(pts[0])]
			break

	player.free()
	return message


func test_auto_target_snaps_to_nearest_visible_enemy_and_falls_back() -> String:
	var grid := _open_grid(14, 14)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_facing_direction(Vector2i.LEFT)

	var near_enemy := CombatDummyScript.new()
	near_enemy.setup(Vector2i(3, 3), grid, 20)
	var far_enemy := CombatDummyScript.new()
	far_enemy.setup(Vector2i(1, 6), grid, 20)
	var targets: Array = [far_enemy, near_enemy]
	player.set_target_provider(func() -> Array: return targets)

	var aim_dir: Vector2i = player.get_aim_direction()
	var fire_res: Dictionary = player.fire_projectile()
	var proj: Node2D = fire_res.get("projectile", null)

	var message := ""
	if player.get_locked_target() != near_enemy:
		message = "Auto-target should lock onto nearest visible enemy"
	elif aim_dir != Vector2i(1, 1):
		message = "Auto-target should snap aim to Vector2i(1, 1), got %s" % str(aim_dir)
	elif not fire_res.get("ok", false) or proj == null or proj.direction != Vector2i(1, 1):
		message = "Projectile should fire along snapped auto-target direction (1, 1)"
	else:
		player.auto_target_enabled = false
		var fallback_dir: Vector2i = player.get_aim_direction()
		if fallback_dir != Vector2i.LEFT or player.get_locked_target() != null:
			message = "Disabling auto_target_enabled should fall back to facing_direction LEFT"
		else:
			player.auto_target_enabled = true
			targets.clear()
			if player.get_aim_direction() != Vector2i.LEFT or player.get_locked_target() != null:
				message = "Empty target list should fall back to facing_direction LEFT"

	if proj != null and is_instance_valid(proj):
		proj.free()
	near_enemy.free()
	far_enemy.free()
	player.free()
	return message


func test_auto_target_ignores_wall_locked_door_and_out_of_range() -> String:
	var grid := _open_grid(14, 14, [Vector2i(6, 5)])
	grid.set_cell_locked(Vector2i(5, 6), true)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.cell = Vector2i(5, 5)
	player.position = grid.cell_center(player.cell)
	player.set_facing_direction(Vector2i.UP)

	var wall_blocked := CombatDummyScript.new()
	wall_blocked.setup(Vector2i(7, 5), grid, 20)
	var door_blocked := CombatDummyScript.new()
	door_blocked.setup(Vector2i(5, 7), grid, 20)
	var out_of_range := CombatDummyScript.new()
	out_of_range.setup(Vector2i(12, 12), grid, 20)
	var valid_target := CombatDummyScript.new()
	valid_target.setup(Vector2i(2, 2), grid, 20)

	var targets: Array = [wall_blocked, door_blocked, out_of_range, valid_target]
	player.set_target_provider(func() -> Array: return targets)

	var locked := player.get_locked_target()
	var aim := player.get_aim_direction()
	var message := ""
	if locked != valid_target:
		message = "Auto-target must skip walled, locked-door, and out-of-range enemies, got %s" % str(locked)
	elif aim != Vector2i(-1, -1):
		message = "Auto-target should snap to valid diagonal target (-1, -1), got %s" % str(aim)

	wall_blocked.free()
	door_blocked.free()
	out_of_range.free()
	valid_target.free()
	player.free()
	return message


func test_post_hit_invulnerability_prevents_burst_damage() -> String:
	var grid := _open_grid()
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var first_hit: Dictionary = player.take_damage(15)
	var second_hit: Dictionary = player.take_damage(15)
	var invuln_during: bool = player.is_invulnerable()

	player._process(0.6)
	var invuln_after: bool = player.is_invulnerable()
	var third_hit: Dictionary = player.take_damage(15)

	var message := ""
	if not first_hit.get("ok", false) or first_hit.get("hp", -1) != 85:
		message = "First hit should deal 15 damage (hp=85)"
	elif not invuln_during:
		message = "Player should be invulnerable immediately after taking damage"
	elif second_hit.get("ok", true) or second_hit.get("error", "") != "Player is invulnerable":
		message = "Second hit during i-frames should be ignored, got %s" % str(second_hit)
	elif invuln_after:
		message = "Invulnerability should expire after 0.6s (> 0.5s)"
	elif not third_hit.get("ok", false) or player.get_current_hp() != 70:
		message = "Hit after i-frames expire should deal damage (hp=70)"

	player.free()
	return message


func test_try_move_updates_facing_and_triggers_redraw_when_blocked() -> String:
	var grid := _open_grid(6, 6)
	grid.set_cell_locked(Vector2i(2, 1), true)
	var player: Player = PlayerScript.new()
	player.setup(grid)

	# Blocked by border wall at (0, 1) while facing LEFT
	var wall_res: Dictionary = player.try_move(Vector2i.LEFT)

	var message := ""
	if wall_res.get("ok", true):
		message = "Moving into border wall (0, 1) must be blocked"
	elif player.cell != Vector2i(1, 1):
		message = "Blocked move into wall must not change cell"
	elif player.facing_direction != Vector2i.LEFT or not player.is_sprite_flipped_h():
		message = "Blocked move LEFT must update facing_direction and flip sprite horizontally"
	elif player.get_aim_direction() != Vector2i.LEFT:
		message = "Blocked move LEFT must update aim direction immediately"
	elif player.get_facing_indicator_points() != player.get_facing_indicator_points(Vector2i.LEFT):
		message = "Blocked move LEFT must update facing indicator geometry immediately"
	else:
		# Blocked by locked door at (2, 1) while facing RIGHT
		var door_res: Dictionary = player.try_move(Vector2i.RIGHT)
		if door_res.get("ok", true):
			message = "Moving into locked door (2, 1) must be blocked"
		elif player.cell != Vector2i(1, 1):
			message = "Blocked move into locked door must not change cell"
		elif player.facing_direction != Vector2i.RIGHT or player.is_sprite_flipped_h():
			message = "Blocked move RIGHT must update facing_direction and unflip sprite horizontally"
		elif player.get_aim_direction() != Vector2i.RIGHT:
			message = "Blocked move RIGHT must update aim direction immediately"

	player.free()
	return message
