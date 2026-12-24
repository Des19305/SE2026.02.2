extends "res://tests/test_case.gd"
## Core cards and screen changes ease in and out without touching the ticks.

const MainScene := preload("res://main.tscn")
const ModalScene := preload("res://scenes/ui/level_up_ui.tscn")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const MusicLibrary := preload("res://scripts/audio/music_library.gd")
const StaircaseScript := preload("res://scenes/dungeon/staircase.gd")
const FRAME := 1.0 / 60.0


func _make_main() -> Main:
	var tree := Engine.get_main_loop() as SceneTree
	var main := MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = "user://smooth/%d" % Time.get_ticks_usec()
	tree.root.add_child(main)
	main.set_process(false)
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Start")
	return main


func _free_overlay() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	ScreenTransitionScript.instant = true
	var overlay := tree.root.get_node_or_null(ScreenTransitionScript.OVERLAY_NAME)
	if overlay != null:
		# Tests resume from one of its signals, so let that finish first.
		await tree.process_frame
		overlay.queue_free()
		await tree.process_frame


func test_time_slows_down_before_the_cards_open_and_picks_up_after() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := _make_main()
	main._process(FRAME)
	main.level_progress.add(5)
	main._process(FRAME)
	check(not main.level_up_ui.is_open() and not tree.paused, "The game does not stop on the spot")
	var first_tick := main.current_tick
	var frames := 0
	while not main.level_up_ui.is_open() and frames < 60:
		main._process(FRAME)
		frames += 1
	check(main.level_up_ui.is_open() and tree.paused, "Cards open after the slow down")
	check(frames >= 15 and frames <= 25, "About a third of a second: %d frames" % frames)
	var ticks := main.current_tick - first_tick
	check(ticks > 0 and ticks < frames, "Fewer ticks than frames: %d of %d" % [ticks, frames])

	main.level_up_ui._process(1.0)
	main.level_up_ui._select(0)
	main.level_up_ui._process(0.5)
	check(not tree.paused, "Resumed")
	first_tick = main.current_tick
	for i in 18:
		main._process(FRAME)
	ticks = main.current_tick - first_tick
	check(ticks > 0 and ticks < 18, "Time eases back up: %d of 18" % ticks)
	first_tick = main.current_tick
	for i in 12:
		main._process(FRAME)
	check(main.current_tick - first_tick >= 11, "Full speed again")
	main.queue_free()
	await tree.process_frame


func test_core_cards_move_only_without_reduced_motion() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	for reduced in [false, true]:
		var ui := ModalScene.instantiate() as LevelUpUI
		tree.root.add_child(ui)
		ui.set_reduced_motion(reduced)
		var landed := [0]
		ui.card_landed.connect(func() -> void: landed[0] += 1)
		ui.open_choices(3, ["power", "haste", "heal"], {"power": 1, "haste": 2})
		ui._process(0.2)
		var card := ui.get_node("%Cards").get_child(0) as CoreCard
		check_eq(card.offset_transform_position != Vector2.ZERO, not reduced, "Rises unless motion is reduced")
		check(card.modulate.a > 0.0 and card.modulate.a < 1.0, "Fades in either way")
		ui._process(2.0)
		check_eq(landed[0], 3, "One cue per card")
		check_eq(card.offset_transform_position, Vector2.ZERO, "Rests exactly in place")
		check_eq(card.offset_transform_scale, Vector2.ONE, "Rests at full size")
		var tiers := ui.get_node("%Cards").get_children().map(func(c: CoreCard) -> int: return c.tier)
		check_eq(tiers, [CoreCard.Tier.GOLD, CoreCard.Tier.EMBER, CoreCard.Tier.HEAL], "Colours follow the level")
		ui._select(1)
		ui._process(0.3)
		check(card.modulate.a < 0.05, "Cards left behind are gone first")
		check((ui.get_node("%Cards").get_child(1) as CoreCard).modulate.a > 0.5, "The picked card stays longer")
		ui.close_choices()
		ui.queue_free()
	await tree.process_frame


func test_screen_change_happens_only_behind_full_black() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	ScreenTransitionScript.instant = false
	var alphas: Array[float] = []
	var overlay := ScreenTransitionScript.ensure_overlay(tree)
	var change := func() -> void: alphas.append(overlay.get_veil_alpha())
	ScreenTransitionScript.run_covered(tree, change, 0.05)
	check(alphas.is_empty(), "Nothing changes while the old screen is visible")
	check(ScreenTransitionScript.covering_overlay(tree) == overlay, "Covering")
	ScreenTransitionScript.run_covered(tree, change, 0.05)
	await overlay.revealing
	check_eq(alphas, [1.0], "Changed once, behind full black")
	check(ScreenTransitionScript.covering_overlay(tree) == null, "Input is free again when the picture returns")
	check(overlay.visible, "Still fading in")
	await _free_overlay()


func test_stairs_finish_their_tick_behind_the_black() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var main := _make_main()
	main._process(FRAME)
	main.staircase = StaircaseScript.new()
	main.dungeon_renderer.add_child(main.staircase)
	main.staircase.setup(main.player.cell)
	ScreenTransitionScript.instant = false
	main._descend_pending = true
	var tick := main.current_tick
	while not main._timeline_held:
		main._process(FRAME)
	tick = main.current_tick
	main.level_progress.add(5)
	for i in 30:
		main._process(FRAME)
	check_eq(main.current_floor, 1, "Old floor while fading out")
	check_eq(main.current_tick, tick, "No tick runs while fading out")
	var overlay := ScreenTransitionScript.covering_overlay(tree)
	check(overlay != null, "Screen is being covered")
	await overlay.revealing
	check_eq(main.current_floor, 2, "New floor")
	check_eq(main.current_tick, tick + 1, "The stairs still take exactly one tick")
	check(not main.level_up_ui.is_open(), "A level up does not open in the dark")
	await tree.process_frame
	check(not main._timeline_held, "The world moves again")
	await _free_overlay()
	main.queue_free()
	await tree.process_frame


func test_background_music_build_matches_the_direct_one() -> void:
	var direct := MusicLibrary.synthesize("boss_phase2").data
	MusicLibrary._cache.clear()
	MusicLibrary.prepare_all()
	check(MusicLibrary._tasks.size() == MusicLibrary.TRACKS.size() or not OS.has_feature("threads"), "Every loop is queued")
	for track in MusicLibrary.TRACKS:
		check(MusicLibrary.synthesize(track) != null, "%s is ready" % track)
	check_eq(MusicLibrary.synthesize("boss_phase2").data, direct, "Same bytes from a worker thread")
	check(MusicLibrary._tasks.is_empty(), "Finished tasks are collected")
