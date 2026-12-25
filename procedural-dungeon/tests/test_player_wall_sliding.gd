extends RefCounted

const PlayerScript := preload("res://scenes/player/player.gd")
const GridScript := preload("res://scenes/dungeon/dungeon_grid.gd")
const TICK_DELTA: float = 1.0 / 60.0


func _make_grid(w: int = 9, h: int = 9, walls: Array = [], start_cell: Vector2i = Vector2i(4, 4)) -> DungeonGrid:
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
		"start_cell": start_cell,
		"boss_cell": Vector2i(w - 2, h - 2),
	}
	return GridScript.from_dungeon(dungeon)["grid"]


func _step_ticks(player: Player, direction: Vector2i, tick_count: int) -> void:
	for _i in range(tick_count):
		player.step_tick(TICK_DELTA, direction)


func test_wall_sliding_blocked_by_wall_without_passing_through() -> String:
	var grid := _make_grid(7, 7, [], Vector2i(5, 3))
	var player: Player = PlayerScript.new()
	player.setup(grid)

	# Holding D against right wall at x=6 must remain blocked at (5, 3).
	_step_ticks(player, Vector2i.RIGHT, 20)
	var message := ""
	if player.cell != Vector2i(5, 3):
		message = "Player should remain blocked at (5, 3) against right wall, got %s" % str(player.cell)

	# Concave corner: (5, 5) has walls at (6, 5) and (5, 6); holding D+S must stay at (5, 5).
	if message.is_empty():
		player.cell = Vector2i(5, 5)
		player.position = grid.cell_center(player.cell)
		player._cooldown = 0.0
		_step_ticks(player, Vector2i(1, 1), 20)
		if player.cell != Vector2i(5, 5):
			message = "Player in concave corner (5, 5) must stay blocked, got %s" % str(player.cell)

	player.free()
	return message


func test_wall_sliding_vertical_along_right_and_left_walls() -> String:
	var grid := _make_grid(7, 7, [], Vector2i(5, 3))
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	# Right wall at x=6: hold D+W -> should slide UP to (5, 2)
	player.step_tick(TICK_DELTA, Vector2i(1, -1))
	if player.cell != Vector2i(5, 2):
		message = "Holding D+W against right wall should slide up to (5, 2), got %s" % str(player.cell)

	# Right wall at x=6: hold D+S -> should slide DOWN back to (5, 3)
	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(1, 1))
		if player.cell != Vector2i(5, 3):
			message = "Holding D+S against right wall should slide down to (5, 3), got %s" % str(player.cell)

	# Left wall at x=0: place player at (1, 3)
	if message.is_empty():
		player.cell = Vector2i(1, 3)
		player.position = grid.cell_center(player.cell)
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(-1, -1))
		if player.cell != Vector2i(1, 2):
			message = "Holding A+W against left wall should slide up to (1, 2), got %s" % str(player.cell)

	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(-1, 1))
		if player.cell != Vector2i(1, 3):
			message = "Holding A+S against left wall should slide down to (1, 3), got %s" % str(player.cell)

	player.free()
	return message


func test_wall_sliding_horizontal_along_top_and_bottom_walls() -> String:
	var grid := _make_grid(7, 7, [], Vector2i(3, 1))
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	# Top wall at y=0: hold W+D -> should slide RIGHT to (4, 1)
	player.step_tick(TICK_DELTA, Vector2i(1, -1))
	if player.cell != Vector2i(4, 1):
		message = "Holding W+D against top wall should slide right to (4, 1), got %s" % str(player.cell)

	# Top wall at y=0: hold W+A -> should slide LEFT back to (3, 1)
	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(-1, -1))
		if player.cell != Vector2i(3, 1):
			message = "Holding W+A against top wall should slide left to (3, 1), got %s" % str(player.cell)

	# Bottom wall at y=6: place player at (3, 5)
	if message.is_empty():
		player.cell = Vector2i(3, 5)
		player.position = grid.cell_center(player.cell)
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(1, 1))
		if player.cell != Vector2i(4, 5):
			message = "Holding S+D against bottom wall should slide right to (4, 5), got %s" % str(player.cell)

	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(-1, 1))
		if player.cell != Vector2i(3, 5):
			message = "Holding S+A against bottom wall should slide left to (3, 5), got %s" % str(player.cell)

	player.free()
	return message


func test_wall_sliding_near_corners() -> String:
	# Side-wall corner: wall only at (2, 1). Player at (1, 1) holds D+S.
	# Diagonal (2, 2) is blocked by corner-cutting prevention, so player should slide down to (1, 2).
	var grid := _make_grid(7, 7, [Vector2i(2, 1)], Vector2i(1, 1))
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	player.step_tick(TICK_DELTA, Vector2i(1, 1))
	if player.cell != Vector2i(1, 2):
		message = "Near side-wall corner (2, 1), holding D+S should slide down to (1, 2), got %s" % str(player.cell)

	# Next step from (1, 2) holding D+S now has clear space diagonally to (2, 3).
	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(1, 1))
		if player.cell != Vector2i(2, 3):
			message = "After clearing corner, holding D+S should move diagonally to (2, 3), got %s" % str(player.cell)

	# Convex diagonal corner: wall only at (2, 2). Player at (1, 1) holds D+S.
	# Both (2, 1) and (1, 2) are open, so player should slide into an unobstructed neighbor.
	if message.is_empty():
		var convex_grid := _make_grid(7, 7, [Vector2i(2, 2)], Vector2i(1, 1))
		player.setup(convex_grid)
		player.step_tick(TICK_DELTA, Vector2i(1, 1))
		if player.cell != Vector2i(2, 1) and player.cell != Vector2i(1, 2):
			message = "Near convex corner (2, 2), holding D+S should slide to (2, 1) or (1, 2), got %s" % str(player.cell)

	player.free()
	return message


func test_wall_sliding_preserves_unobstructed_speed() -> String:
	# Compare distance traveled over 30 ticks: normal UP vs sliding UP against right wall (D+W).
	var open_grid := _make_grid(12, 12, [], Vector2i(5, 10))
	var wall_grid := _make_grid(12, 12, [], Vector2i(10, 10))

	var normal_player: Player = PlayerScript.new()
	normal_player.setup(open_grid)
	var sliding_player: Player = PlayerScript.new()
	sliding_player.setup(wall_grid)

	_step_ticks(normal_player, Vector2i.UP, 30)
	_step_ticks(sliding_player, Vector2i(1, -1), 30)

	var normal_dy: int = 10 - normal_player.cell.y
	var sliding_dy: int = 10 - sliding_player.cell.y

	var message := ""
	if normal_dy <= 0:
		message = "Normal unobstructed movement should advance vertically, got dy=%d" % normal_dy
	elif sliding_dy != normal_dy:
		message = "Wall sliding speed (dy=%d) must match unobstructed movement speed (dy=%d)" % [sliding_dy, normal_dy]
	elif sliding_player.cell.x != 10:
		message = "Wall sliding must stay at x=10 without entering right wall, got x=%d" % sliding_player.cell.x

	normal_player.free()
	sliding_player.free()
	return message


func test_normal_unobstructed_movement_unchanged() -> String:
	var grid := _make_grid(9, 9, [], Vector2i(4, 4))
	var player: Player = PlayerScript.new()
	player.setup(grid)

	var message := ""
	player.step_tick(TICK_DELTA, Vector2i.RIGHT)
	if player.cell != Vector2i(5, 4):
		message = "Normal RIGHT step should move to (5, 4), got %s" % str(player.cell)

	if message.is_empty():
		player._cooldown = 0.0
		player.step_tick(TICK_DELTA, Vector2i(-1, -1))
		if player.cell != Vector2i(4, 3):
			message = "Normal diagonal UP-LEFT step should move to (4, 3), got %s" % str(player.cell)

	player.free()
	return message
