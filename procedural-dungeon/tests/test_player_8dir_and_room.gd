extends RefCounted

const PlayerScript := preload("res://scenes/player/player.gd")
const ProjectileScript := preload("res://scenes/combat/projectile.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const CombatDummyScript := preload("res://scripts/combat/combat_dummy.gd")
const MainScript := preload("res://main.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const RoomTypesScript := preload("res://scripts/rooms/room_types.gd")
const Atlas := preload("res://scripts/rendering/dungeon_tileset_atlas.gd")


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


func test_atlas_player_frames_and_arrow_rotation() -> String:
	var grid := _open_grid()
	var player := PlayerScript.new()
	player.setup(grid)
	var projectile := ProjectileScript.new()
	projectile.setup(player, Vector2i.UP, grid)
	var up_rotation := projectile._get_sprite_rotation()
	projectile.setup(player, Vector2i.RIGHT, grid)
	var right_rotation := projectile._get_sprite_rotation()
	projectile.setup(player, Vector2i(1, -1), grid)
	var diagonal_rotation := projectile._get_sprite_rotation()

	var message := ""
	if player.player_class != "ranger":
		message = "Player.player_class should default to 'ranger', got '%s'" % player.player_class
	elif Atlas.PLAYER_IDLE_FRAMES.size() != 4 or Atlas.PLAYER_RUN_FRAMES.size() != 4:
		message = "Expected four elf_m frames each for idle and run"
	elif Atlas.PLAYER_HIT_FRAMES != [Rect2(256, 36, 16, 28)]:
		message = "Expected the elf_m hit frame from the atlas"
	elif player.has_sprite_texture() != (Atlas.get_texture() != null):
		message = "Player should use the shared atlas texture when it is available"
	elif not is_equal_approx(up_rotation, 0.0):
		message = "Up arrow rotation should be 0.0"
	elif not is_equal_approx(right_rotation, PI * 0.5):
		message = "Right arrow rotation should be PI/2"
	elif not is_equal_approx(diagonal_rotation, PI * 0.25):
		message = "Up-right arrow rotation should be PI/4"
	elif player.texture_filter != CanvasItem.TEXTURE_FILTER_NEAREST:
		message = "Player should use TEXTURE_FILTER_NEAREST"

	projectile.free()
	player.free()
	return message


func test_atlas_animation_cycling_flip_h_and_missing_fallback() -> String:
	var grid := _open_grid()
	# Simulate an unavailable atlas without changing the assets on disk.
	Atlas.clear_cache()
	Atlas._load_attempted = true
	var player := PlayerScript.new()
	player.setup(grid)
	var fallback_has_tex: bool = player.has_sprite_texture()
	var proj := ProjectileScript.new()
	proj.setup(player, Vector2i(1, -1), grid)
	var fallback_arrow: Texture2D = proj._sprite_sheet
	Atlas.clear_cache()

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

	var message := ""
	if fallback_has_tex or fallback_arrow != null:
		message = "Player and projectile should fall back when the atlas is unavailable"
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
	player.set_auto_target_enabled(true)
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
	elif not player.get_aim_vector().is_equal_approx(Vector2(1, 1).normalized()):
		message = "Locked-target projectile vector should point toward the target center"
	elif not proj.velocity_dir.is_equal_approx(player.get_aim_vector()):
		message = "Projectile velocity should use the exact locked-target vector"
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
	player.set_auto_target_enabled(true)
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


func test_smooth_visual_movement_retargets_without_changing_gameplay_position() -> String:
	var grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var visual_sprite: Sprite2D = player._visual_sprite
	if visual_sprite == null:
		player.free()
		return "Player must create a visual sprite child"

	var setup_position := player.position
	var setup_visual_world := player._visual_world_position
	var first_move: Dictionary = player.try_move(Vector2i.RIGHT)
	var after_first_position := player.position
	var after_first_visual_world := player._visual_world_position

	player._update_visual_move(PlayerScript.MOVE_INTERVAL * 0.5)
	var mid_visual_world := player._visual_world_position
	player._move_anim_timer = 0.1
	player._visual_bob_time = 0.125
	var rendered_movement_world := player._get_rendered_movement_world_position()
	var bob_offset := player._get_visual_bob_offset()
	player._update_visual_sprite()
	var bob_applied_to_sprite := false
	if visual_sprite.region_rect != Rect2():
		var sprite_draw_size: Vector2 = visual_sprite.region_rect.size * 1.45
		var sprite_base_y: float = (
			float(GridScript.CELL_SIZE) * 0.45 - sprite_draw_size.y * 0.5
		)
		var movement_relative_y: float = (
			player._visual_world_position - player.position
		).y
		var extra_y: float = visual_sprite.position.y - sprite_base_y - movement_relative_y
		bob_applied_to_sprite = absf(extra_y - bob_offset) < 0.01
	var second_move: Dictionary = player.try_move(Vector2i.RIGHT)
	var retarget_from := player._visual_move_from
	var gameplay_position := player.position

	player._update_visual_move(PlayerScript.MOVE_INTERVAL)
	var final_visual_world := player._visual_world_position

	var message := ""
	if not first_move["ok"] or not second_move["ok"]:
		message = "Both smooth movement steps should succeed"
	elif player.cell != Vector2i(3, 1):
		message = "Gameplay cell should advance by exactly two ticks: %s" % str(player.cell)
	elif after_first_position != grid.cell_center(Vector2i(2, 1)):
		message = "Gameplay position should snap to the tick's new cell"
	elif after_first_visual_world != setup_visual_world:
		message = "Visual world position should remain at the previous visual position before interpolation"
	elif setup_position != grid.cell_center(Vector2i(1, 1)):
		message = "Player setup should snap to start-cell center"
	elif retarget_from + Vector2(0.0, bob_offset) != rendered_movement_world:
		message = "Second step should retarget from the current rendered visual position"
	elif absf(bob_offset) < 0.1:
		message = "Bob offset should be non-zero during movement"
	elif not bob_applied_to_sprite:
		message = "Player sprite should apply the bob offset exactly once"
	elif retarget_from == mid_visual_world and bob_offset == 0.0:
		message = "Continuous retarget should preserve the active bob offset"
	elif gameplay_position != grid.cell_center(Vector2i(3, 1)):
		message = "Gameplay position should snap to the second tick's cell"
	elif final_visual_world != gameplay_position:
		message = "Rendered visual world position should finish at the gameplay cell center"
	elif visual_sprite.position == Vector2.ZERO:
		message = "Visual sprite should exist as a separate render transform"
	else:
		player.position = grid.cell_center(Vector2i(6, 1))
		player._sync_visual_position_after_external_reset()
		if player._visual_move_active:
			message = "External teleport/reset should clear active visual interpolation"
		elif player._visual_world_position != player.position:
			message = "External teleport/reset should snap visual world position"

	player.free()
	return message


func test_space_key_triggers_attack_and_standalone_setup() -> String:
	InputMap.action_erase_events("attack")
	PlayerScript.ensure_attack_input_action()

	var space_event := InputEventKey.new()
	space_event.physical_keycode = KEY_SPACE
	space_event.keycode = KEY_SPACE
	space_event.pressed = true

	var grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var fired: Array = []
	player.projectile_fired.connect(func(p: Node, _d: Vector2i) -> void: fired.append(p))

	player.step_tick(1.0 / 60.0, Vector2i.ZERO, space_event.is_action_pressed("attack"))

	var message := ""
	if not space_event.is_action_pressed("attack"):
		message = "KEY_SPACE must trigger the 'attack' input action"
	elif fired.size() != 1:
		message = "Pressing Space should fire 1 projectile via step_tick, got %d" % fired.size()

	for p in fired:
		if is_instance_valid(p):
			p.free()
	player.free()
	return message


func test_try_move_updates_facing_and_triggers_redraw_when_blocked() -> String:
	var grid := _open_grid(6, 6)
	grid.set_cell_locked(Vector2i(2, 1), true)
	var player: Player = PlayerScript.new()
	var tree := Engine.get_main_loop() as SceneTree
	tree.root.add_child(player)
	player.setup(grid)
	await tree.process_frame

	var draw_count := 0
	player.draw.connect(func() -> void: draw_count += 1)
	var has_renderer := DisplayServer.get_name() != "headless"

	# Blocked by border wall at (0, 1) while facing LEFT
	draw_count = 0
	var redraws_before_wall: int = player.get_redraw_request_count()
	var wall_res: Dictionary = player.try_move(Vector2i.LEFT)
	await tree.process_frame
	var left_points := player.get_facing_indicator_points()

	var message := ""
	if wall_res.get("ok", true):
		message = "Moving into border wall (0, 1) must be blocked"
	elif player.cell != Vector2i(1, 1):
		message = "Blocked move into wall must not change cell"
	elif player.facing_direction != Vector2i.LEFT or not player.is_sprite_flipped_h():
		message = "Blocked move LEFT must update facing_direction and flip sprite horizontally"
	elif player.get_aim_direction() != Vector2i.LEFT:
		message = "Blocked move LEFT must update aim direction immediately"
	elif player.get_redraw_request_count() <= redraws_before_wall:
		message = "try_move() must schedule queue_redraw() immediately when blocked by a wall"
	elif has_renderer and draw_count < 1:
		message = "CanvasItem.draw must fire on next frame after blocked move LEFT"
	elif left_points != player.get_facing_indicator_points(Vector2i.LEFT) or left_points[0].x >= 0.0:
		message = "Blocked move LEFT must orient facing indicator geometry toward (-1, 0)"
	else:
		# Blocked by locked door at (2, 1) while facing RIGHT
		draw_count = 0
		var redraws_before_door: int = player.get_redraw_request_count()
		var door_res: Dictionary = player.try_move(Vector2i.RIGHT)
		await tree.process_frame
		var right_points := player.get_facing_indicator_points()
		if door_res.get("ok", true):
			message = "Moving into locked door (2, 1) must be blocked"
		elif player.cell != Vector2i(1, 1):
			message = "Blocked move into locked door must not change cell"
		elif player.facing_direction != Vector2i.RIGHT or player.is_sprite_flipped_h():
			message = "Blocked move RIGHT must update facing_direction and unflip sprite horizontally"
		elif player.get_aim_direction() != Vector2i.RIGHT:
			message = "Blocked move RIGHT must update aim direction immediately"
		elif player.get_redraw_request_count() <= redraws_before_door:
			message = "try_move() must schedule queue_redraw() immediately when blocked by a locked door"
		elif has_renderer and draw_count < 1:
			message = "CanvasItem.draw must fire on next frame after blocked move RIGHT"
		elif right_points != player.get_facing_indicator_points(Vector2i.RIGHT) or right_points[0].x <= 0.0 or right_points == left_points:
			message = "Blocked move RIGHT must orient facing indicator geometry toward (1, 0) distinct from LEFT"

	player.queue_free()
	await tree.process_frame
	return message


func test_diagonal_los_ignores_occupied_side_enemy_but_blocks_on_wall_and_locked_door() -> String:
	# Living enemy on adjacent orthogonal cell (2, 1) must NOT block diagonal LOS to (2, 2).
	var open_grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(open_grid)
	player.set_auto_target_enabled(true)
	player.set_facing_direction(Vector2i.UP)

	var side_enemy := CombatDummyScript.new()
	side_enemy.setup(Vector2i(2, 1), open_grid, 20)
	var diag_target := CombatDummyScript.new()
	diag_target.setup(Vector2i(2, 2), open_grid, 20)

	# Movement blocker marks both enemy cells as occupied, while auto-target only considers diag_target
	# (or side_enemy is farther/excluded) to isolate diagonal LOS to (2, 2).
	var blocked_cells := {
		Vector2i(2, 1): true,
		Vector2i(2, 2): true,
	}
	player.set_cell_blocked_checker(func(c: Vector2i) -> bool: return blocked_cells.has(c))
	player.set_target_provider(func() -> Array: return [diag_target])

	var locked := player.get_locked_target()
	var aim := player.get_aim_direction()
	var message := ""
	if locked != diag_target:
		message = "Living enemy on orthogonal side cell (2, 1) must not block diagonal LOS to (2, 2)"
	elif aim != Vector2i(1, 1):
		message = "Diagonal auto-target should aim (1, 1) past occupied side cell, got %s" % str(aim)

	side_enemy.free()
	diag_target.free()
	player.free()
	if not message.is_empty():
		return message

	# Static wall on orthogonal side cell (2, 1) MUST block diagonal LOS to (2, 2).
	var walled_grid := _open_grid(8, 8, [Vector2i(2, 1)])
	var player_wall: Player = PlayerScript.new()
	player_wall.setup(walled_grid)
	player_wall.set_auto_target_enabled(true)
	player_wall.set_facing_direction(Vector2i.UP)
	var wall_diag_target := CombatDummyScript.new()
	wall_diag_target.setup(Vector2i(2, 2), walled_grid, 20)
	player_wall.set_target_provider(func() -> Array: return [wall_diag_target])

	if player_wall.get_locked_target() != null:
		message = "Static wall on orthogonal side cell (2, 1) must block diagonal LOS to (2, 2)"

	wall_diag_target.free()
	player_wall.free()
	if not message.is_empty():
		return message

	# Locked door on orthogonal side cell (1, 2) MUST block diagonal LOS to (2, 2).
	var door_grid := _open_grid(8, 8)
	door_grid.set_cell_locked(Vector2i(1, 2), true)
	var player_door: Player = PlayerScript.new()
	player_door.setup(door_grid)
	player_door.set_auto_target_enabled(true)
	player_door.set_facing_direction(Vector2i.UP)
	var door_diag_target := CombatDummyScript.new()
	door_diag_target.setup(Vector2i(2, 2), door_grid, 20)
	player_door.set_target_provider(func() -> Array: return [door_diag_target])

	if player_door.get_locked_target() != null:
		message = "Locked door on orthogonal side cell (1, 2) must block diagonal LOS to (2, 2)"

	door_diag_target.free()
	player_door.free()
	return message


func test_diagonal_projectile_hits_target_past_occupied_side_cell_but_blocks_on_wall() -> String:
	# Case 1: Adjacent orthogonal cell (2, 1) is occupied by another enemy (not a wall).
	# Diagonal shot toward (2, 2) must NOT be blocked by the enemy at (2, 1).
	var open_grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(open_grid)
	player.auto_target_enabled = false
	player.set_facing_direction(Vector2i(1, 1))

	var enemy_side := CombatDummyScript.new()
	enemy_side.setup(Vector2i(2, 1), open_grid, 20)
	var enemy_diag := CombatDummyScript.new()
	enemy_diag.setup(Vector2i(2, 2), open_grid, 20)

	var targets_by_cell := {
		Vector2i(2, 1): enemy_side,
		Vector2i(2, 2): enemy_diag,
	}
	player.set_cell_blocked_checker(func(c: Vector2i) -> bool: return targets_by_cell.has(c))
	player.setup_combat(null, func(c: Vector2i) -> Node: return targets_by_cell.get(c, null))

	var fire_res: Dictionary = player.fire_projectile()
	var proj: Node2D = fire_res.get("projectile", null)
	var hit_obstacle_cells: Array = []
	if proj != null:
		proj.hit_obstacle.connect(func(c: Vector2i) -> void: hit_obstacle_cells.append(c))
		proj.advance(0.5)

	var message := ""
	if not fire_res.get("ok", false) or proj == null:
		message = "Diagonal projectile should fire successfully"
	elif not hit_obstacle_cells.is_empty():
		message = "Diagonal projectile must not treat occupied orthogonal side enemy as a wall, got %s" % str(hit_obstacle_cells)
	elif enemy_diag.get_current_hp() >= 20:
		message = "Diagonal projectile must hit target at destination cell (2, 2)"
	elif enemy_side.get_current_hp() != 20:
		message = "Diagonal projectile must not damage unrelated enemy on side cell (2, 1)"

	if proj != null and is_instance_valid(proj):
		proj.free()
	enemy_side.free()
	enemy_diag.free()
	player.free()
	if not message.is_empty():
		return message

	# Case 2: Adjacent orthogonal cell (2, 1) is a static wall.
	# Diagonal shot toward (2, 2) must still be blocked by corner-cutting prevention.
	var walled_grid := _open_grid(8, 8, [Vector2i(2, 1)])
	var player2: Player = PlayerScript.new()
	player2.setup(walled_grid)
	player2.auto_target_enabled = false
	player2.set_facing_direction(Vector2i(1, 1))

	var enemy_behind_corner := CombatDummyScript.new()
	enemy_behind_corner.setup(Vector2i(2, 2), walled_grid, 20)
	player2.set_cell_blocked_checker(func(c: Vector2i) -> bool: return c == Vector2i(2, 2))
	player2.setup_combat(null, func(c: Vector2i) -> Node: return enemy_behind_corner if c == Vector2i(2, 2) else null)

	var fire_res2: Dictionary = player2.fire_projectile()
	var proj2: Node2D = fire_res2.get("projectile", null)
	var wall_hits: Array = []
	if proj2 != null:
		proj2.hit_obstacle.connect(func(c: Vector2i) -> void: wall_hits.append(c))
		proj2.advance(0.5)

	if not fire_res2.get("ok", false) or proj2 == null:
		message = "Diagonal projectile against wall corner should still fire"
	elif wall_hits.is_empty():
		message = "Diagonal projectile must still be blocked by static wall at side cell (2, 1)"
	elif enemy_behind_corner.get_current_hp() != 20:
		message = "Diagonal projectile blocked by wall corner must not hit target at (2, 2)"

	if proj2 != null and is_instance_valid(proj2):
		proj2.free()
	enemy_behind_corner.free()
	player2.free()
	return message


func test_off_axis_lock_on_hits_the_selected_cell_in_every_quadrant() -> String:
	var grid := _open_grid(12, 12)
	var player := PlayerScript.new()
	player.setup(grid)
	player.set_auto_target_enabled(true)
	player.cell = Vector2i(5, 5)
	var combat := CombatManagerScript.new()
	var message := ""
	for offset in [Vector2i(3, 1), Vector2i(-3, 1), Vector2i(3, -1), Vector2i(-3, -1)]:
		var dummy := CombatDummyScript.new()
		var target_cell: Vector2i = player.cell + offset
		dummy.setup(target_cell, grid, 20)
		player.set_target_provider(func() -> Array: return [dummy])
		player.setup_combat(combat, func(c: Vector2i) -> Node: return dummy if c == target_cell else null)
		var projectile: Projectile = player.fire_projectile()["projectile"]
		projectile.advance(1.0)
		if dummy.get_current_hp() != 10:
			message = "A lock-on shot should hit the off-axis target at %s" % target_cell
		projectile.free()
		dummy.free()
		player._attack_cooldown = 0.0
		if not message.is_empty():
			break
	player.free()
	combat.free()
	return message


func test_auto_target_lock_on_reticle_and_combat_feedback_polish() -> String:
	var grid := _open_grid(10, 10)
	var combat := CombatManagerScript.new()
	var hud: HUD = preload("res://scenes/hud/hud.tscn").instantiate()
	var run_manager := preload("res://scripts/run_management/run_manager.gd").new()
	var item_db := preload("res://scripts/inventory/item_database.gd").new()
	var inventory := preload("res://scripts/inventory/inventory_manager.gd").new(item_db, run_manager)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_auto_target_enabled(true)
	var equipment := preload("res://scripts/inventory/equipment_manager.gd").new(item_db, inventory, run_manager, player)
	hud.setup(player, equipment, inventory, run_manager, combat)

	var dummy := CombatDummyScript.new()
	dummy.setup(Vector2i(4, 1), grid, 20)
	var targets: Array = [dummy]
	player.set_target_provider(func() -> Array: return targets)

	var reticle_on_locked: bool = player.has_lock_on_reticle()
	var reticle_cell: Vector2i = player.get_lock_on_reticle_cell()

	var fire_res: Dictionary = player.fire_projectile(combat)
	var proj: Node = fire_res.get("projectile", null)
	var flash_after_bow: float = player._attack_flash_timer
	var attack_label: Label = hud.get_node("MarginContainer/VBoxContainer/AttackLabel")
	var shoot_text: String = attack_label.text

	dummy.take_damage(20, player)
	player.update_aim()
	var reticle_after_death: bool = player.has_lock_on_reticle()

	player.take_damage(10)
	var alpha_on_hit: float = player.modulate.a
	player._process(0.6)
	var alpha_after_iframes: float = player.modulate.a

	var message := ""
	if not reticle_on_locked or reticle_cell != Vector2i(4, 1):
		message = "Lock-on reticle should be active on dummy at (4, 1), got active=%s cell=%s" % [str(reticle_on_locked), str(reticle_cell)]
	elif flash_after_bow != 0.0:
		message = "Ranged bow attack must not trigger red melee flash, got timer=%f" % flash_after_bow
	elif not attack_label.visible or shoot_text != "Attack: Shoot":
		message = "HUD should display 'Attack: Shoot' on bow fire, got '%s'" % shoot_text
	elif reticle_after_death:
		message = "Lock-on reticle must hide when locked target dies"
	elif alpha_on_hit >= 0.5:
		message = "Player alpha must visibly pulse below 0.5 during i-frames, got %f" % alpha_on_hit
	elif not is_equal_approx(alpha_after_iframes, 1.0):
		message = "Player alpha must reset cleanly to 1.0 after i-frames expire, got %f" % alpha_after_iframes

	if proj != null and is_instance_valid(proj):
		proj.free()
	dummy.free()
	hud.free()
	player.free()
	run_manager.free()
	combat.free()
	return message


func test_projectile_arbitrary_vector_and_seed_1000_crawler_regression() -> String:
	# 1. Verify Projectile.setup supports arbitrary normalized Vector2 flight vectors
	#    while keeping 8-directional Vector2i direction compatibility.
	var grid := _open_grid(15, 11)
	var combat := CombatManagerScript.new()
	var player: Player = PlayerScript.new()
	player.setup(grid)
	player.set_auto_target_enabled(true)
	player.cell = Vector2i(2, 2)
	player.position = grid.cell_center(player.cell)

	var off_axis_dummy := CombatDummyScript.new()
	off_axis_dummy.setup(Vector2i(5, 4), grid, 30)  # delta (3, 2) -> snaps to (1, 1), which misses!
	player.setup_combat(combat, func(c: Vector2i) -> Node:
		return off_axis_dummy if c == off_axis_dummy.cell else null
	)
	player.set_target_provider(func() -> Array: return [off_axis_dummy])

	var fire_res: Dictionary = player.fire_projectile()
	var proj: Node2D = fire_res.get("projectile", null)
	var expected_vec: Vector2 = (grid.cell_center(Vector2i(5, 4)) - grid.cell_center(Vector2i(2, 2))).normalized()
	var message := ""
	if not fire_res.get("ok", false) or proj == null:
		message = "fire_projectile should succeed against off-axis locked target"
	elif not proj.velocity_dir.is_equal_approx(expected_vec):
		message = "projectile velocity_dir %s should match exact vector %s" % [str(proj.velocity_dir), str(expected_vec)]
	elif proj.direction != Vector2i(1, 1):
		message = "projectile direction should keep 8-way snapped Vector2i(1, 1), got %s" % str(proj.direction)
	else:
		for _i in range(40):
			if not is_instance_valid(proj) or not proj.is_active():
				break
			proj.step_tick(1.0 / 60.0)
		if off_axis_dummy.get_current_hp() != 20:
			message = "off-axis projectile should hit dummy at (5, 4) reducing HP to 20, got %d" % off_axis_dummy.get_current_hp()

	if proj != null and is_instance_valid(proj):
		proj.free()
	off_axis_dummy.free()
	player.free()
	combat.free()
	if not message.is_empty():
		return message

	# 2. Seed 1000 regression: generate a valid Crawler in a combat room, lock onto it
	#    from an off-axis walkable cell, and verify a clean 60 Hz projectile hit.
	var main_scene: PackedScene = preload("res://main.tscn")
	var tree := Engine.get_main_loop() as SceneTree
	var temp_dir := "user://test_seed_1000_runs_%d" % Time.get_ticks_usec()
	var main: Main = main_scene.instantiate() as Main
	main.records_dir = temp_dir
	tree.root.add_child(main)
	await tree.process_frame
	main.set_process(false)
	main.run_manager.end_run(false, "switch to seed 1000")
	var start_res: Dictionary = main.start_run(1000, Main.DEFAULT_RUN_CONFIG)
	await tree.process_frame

	if not start_res.get("ok", false):
		message = "Failed to start seed 1000 run: %s" % str(start_res)
	else:
		main.player.set_auto_target_enabled(true)
		main.player.set_target_visibility_checker(func(_target: Node) -> bool: return true)
		var candidates: Array = []
		var preferred_cell := Vector2i(41, 14)
		var preferred_enemy: Node = main._combat_targets_by_cell.get(preferred_cell, null)
		if preferred_enemy == null:
			for room_index in range(main.room_controller.rooms.size()):
				if main.room_types[room_index] != RoomTypesScript.Type.COMBAT:
					continue
				var rect: Rect2i = main.room_controller.get_room_rect(room_index)
				var spawn_cell := Vector2i(-1, -1)
				for y in range(rect.position.y, rect.end.y):
					if spawn_cell != Vector2i(-1, -1):
						break
					for x in range(rect.position.x, rect.end.x):
						var candidate := Vector2i(x, y)
						if main.dungeon_grid.is_walkable(candidate) \
								and candidate != main.player.cell \
								and main._get_attack_target_at_cell(candidate) == null:
							spawn_cell = candidate
							break
				if spawn_cell != Vector2i(-1, -1):
					var crawler_res: Dictionary = main._spawn_enemy_for_archetype(
						spawn_cell,
						main._get_archetype_initial_hp(EnemyScript.Archetype.CRAWLER, false),
						EnemyScript.Archetype.CRAWLER,
						room_index
					)
					preferred_enemy = crawler_res.get("enemy", null)
					break
		if preferred_enemy != null and is_instance_valid(preferred_enemy):
			candidates.append(preferred_enemy)
		for enemy in main._combat_targets_by_cell.values():
			if enemy != null and is_instance_valid(enemy) and enemy != preferred_enemy:
				candidates.append(enemy)

		var target_enemy: Node = null
		var target_cell := Vector2i(-1, -1)
		var shooter_cell := Vector2i(-1, -1)
		for enemy in candidates:
			var e_cell: Vector2i = enemy.get_cell()
			var e_room: int = main.room_controller.room_at(e_cell) if main.room_controller != null else -1
			for dy in range(-5, 6):
				if shooter_cell != Vector2i(-1, -1):
					break
				for dx in range(-5, 6):
					if dx == 0 or dy == 0 or absi(dx) == absi(dy):
						continue
					var candidate: Vector2i = e_cell + Vector2i(dx, dy)
					if not main.dungeon_grid.in_bounds(candidate) or not main.dungeon_grid.is_walkable(candidate):
						continue
					if e_room != -1 and main.room_controller.room_at(candidate) != e_room:
						continue
					main.player.cell = candidate
					main.player.position = main.dungeon_grid.cell_center(candidate)
					main.player.update_aim()
					if main.player.get_locked_target() == enemy:
						target_enemy = enemy
						target_cell = e_cell
						shooter_cell = candidate
						break
			if shooter_cell != Vector2i(-1, -1):
				break

		if target_enemy == null or shooter_cell == Vector2i(-1, -1):
			message = "Could not find off-axis walkable cell locking onto a seed 1000 enemy"
		else:
			var initial_hp: int = int(target_enemy.get_current_hp())
			main.player.set_facing_direction(Vector2i.LEFT)
			main.set_tick_input(Vector2i.ZERO, true)
			main.advance_fixed_tick()
			main.clear_tick_input()
			main.advance_fixed_ticks(40)
			if int(target_enemy.get_current_hp()) >= initial_hp:
				message = "Seed 1000 enemy at %s was missed from %s (HP stayed %d)" % [str(target_cell), str(shooter_cell), int(target_enemy.get_current_hp())]

	if is_instance_valid(main):
		tree.root.remove_child(main)
		main.free()
	var dir := DirAccess.open(temp_dir)
	if dir != null:
		for f in dir.get_files():
			dir.remove(f)
		DirAccess.remove_absolute(temp_dir)
	return message
func test_dash_moves_two_cells_tracks_active_and_cooldown() -> String:
	var grid := _open_grid(8, 8)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var start: Vector2i = player.cell
	player.set_facing_direction(Vector2i.RIGHT)

	var dash_res: Dictionary = player.step_tick(
		1.0 / 60.0,
		Vector2i.RIGHT,
		false,
		true,
		Vector2i.ZERO
	)
	var message := ""
	if not bool(dash_res.get("dashed", false)):
		message = "Right-direction Dash should activate"
	elif player.cell != start + Vector2i(2, 0):
		message = "Dash should move exactly 2 cells, got %s" % str(player.cell)
	elif not player.is_dashing():
		message = "Dash should expose active state"
	elif player.get_dash_cooldown_ticks() != Player.DASH_COOLDOWN_TICKS:
		message = "Dash cooldown should start at 48 ticks"

	if message.is_empty():
		player.step_tick(1.0 / 60.0, Vector2i.RIGHT, false, true, Vector2i.ZERO)
		if player.cell != start + Vector2i(2, 0):
			message = "Dash pressed during cooldown must not move"
		for _i in range(Player.DASH_ACTIVE_TICKS):
			player.step_tick(1.0 / 60.0, Vector2i.ZERO, false, false, Vector2i.ZERO)
		if player.is_dashing():
			message = "Dash active state should end after 9 ticks"
		elif player.get_dash_cooldown_ticks() != 38:
			message = "Dash cooldown should have 38 ticks after one repeated edge and 9 active ticks"
		if message.is_empty():
			for _i in range(39):
				player.step_tick(1.0 / 60.0, Vector2i.ZERO, false, false, Vector2i.ZERO)
			if player.get_dash_cooldown_ticks() != 0:
				message = "Dash cooldown should finish at 48 ticks"

	player.free()
	return message


func test_dash_active_tick_boundary_resumes_normal_movement_on_tick_9() -> String:
	var grid := _open_grid(10, 10)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var start: Vector2i = player.cell

	var start_res: Dictionary = player.step_tick(
		1.0 / 60.0,
		Vector2i.RIGHT,
		false,
		true,
		Vector2i.ZERO
	)
	var message := ""
	if not bool(start_res.get("dashed", false)):
		message = "Dash should start on the activation tick"
	elif player._dash_active_ticks_remaining != 8:
		message = "Activation tick should leave 8 ticks of active Dash remainder"
	else:
		for tick_index in range(1, 9):
			var res: Dictionary = player.step_tick(
				1.0 / 60.0,
				Vector2i.RIGHT,
				false,
				false,
				Vector2i.ZERO
			)
			if bool(res.get("moved", false)):
				message = "Normal movement must stay blocked on active Dash tick %d" % tick_index
				break
		if message.is_empty():
			if player.is_dashing():
				message = "Dash should end after exactly 9 active ticks"
			else:
				var resume: Dictionary = player.step_tick(
					1.0 / 60.0,
					Vector2i.RIGHT,
					false,
					false,
					Vector2i.ZERO
				)
				if not bool(resume.get("moved", false)):
					message = "Normal movement should resume on the first tick after active duration"
				elif player.cell != start + Vector2i(3, 0):
					message = "Resume tick should move one normal grid step"

	if message.is_empty():
		for _i in range(48):
			player.step_tick(1.0 / 60.0, Vector2i.ZERO, false, false, Vector2i.ZERO)
		if player.get_dash_cooldown_ticks() != 0:
			message = "Dash cooldown should reach zero after exactly 48 ticks"
		else:
			var retry: Dictionary = player.step_tick(
				1.0 / 60.0,
				Vector2i.RIGHT,
				false,
				true,
				Vector2i.ZERO
			)
			if not bool(retry.get("dashed", false)):
				message = "Dash should activate again once cooldown expires"

	player.free()
	return message


func test_dash_rejects_diagonal_corner_cutting_and_manual_aim_controls_projectile() -> String:
	var grid := _open_grid(8, 8)
	grid.set_cell_solid(Vector2i(2, 1), true)
	var player: Player = PlayerScript.new()
	player.setup(grid)
	var start: Vector2i = player.cell
	player.set_fixed_tick_managed(true)

	var blocked: Dictionary = player.step_tick(
		1.0 / 60.0,
		Vector2i.ZERO,
		false,
		true,
		Vector2i(1, 1)
	)
	var message := ""
	if player.cell != start:
		message = "Diagonal Dash must not cut through a blocked side cell"
	elif bool(blocked.get("dashed", false)):
		message = "Blocked Dash must not activate"
	else:
		player.step_tick(1.0 / 60.0, Vector2i.ZERO, false, false, Vector2i.RIGHT)
		if player.get_aim_direction() != Vector2i.RIGHT:
			message = "Manual Aim should remain RIGHT in fixed-tick managed mode"
		else:
			var combat := CombatManagerScript.new()
			var fire: Dictionary = player.fire_projectile(combat)
			var projectile: Node = fire.get("projectile", null)
			if projectile == null or not is_instance_valid(projectile):
				message = "Manual Aim should allow a projectile to fire"
			elif "direction" in projectile and projectile.direction != Vector2i.RIGHT:
				message = "Projectile should use manual Aim RIGHT"
			elif "velocity_dir" in projectile and not projectile.velocity_dir.is_equal_approx(Vector2.RIGHT):
				message = "Projectile should use the normalized manual free-aim vector RIGHT"
			if projectile != null and is_instance_valid(projectile):
				projectile.free()
			combat.free()

	player.free()
	return message


func test_right_mouse_is_dash_input_action() -> String:
	PlayerScript.ensure_dash_input_action()
	if not InputMap.has_action("dash"):
		return "dash action must exist"
	for event in InputMap.action_get_events("dash"):
		if event is InputEventMouseButton \
				and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_RIGHT:
			return ""
	return "dash action must be bound to the right mouse button"
