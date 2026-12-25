extends "res://tests/test_case.gd"
## The story and the goal are text on top of the run: they follow it, they are
## remembered between games and they never change it.

const MainScene := preload("res://main.tscn")
const StoryLayerScript := preload("res://scripts/ui/story_layer.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")
const Translations := preload("res://scripts/localization/translations.gd")
const L10nScript := preload("res://scripts/localization/l10n.gd")


func _make_main(folder: String) -> Main:
	var main := MainScene.instantiate() as Main
	main.auto_start_run = false
	main.records_dir = folder
	(Engine.get_main_loop() as SceneTree).root.add_child(main)
	main.set_process(false)
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Start")
	return main


func _folder() -> String:
	return "user://story/%d" % Time.get_ticks_usec()


func test_every_line_exists_in_both_languages() -> void:
	var vi: Dictionary = Translations.CATALOG["vi"]
	var en: Dictionary = Translations.CATALOG["en"]
	var found := 0
	for key: String in vi:
		if key.begins_with("story."):
			found += 1
			check(en.has(key), "%s has no English text" % key)
			check_eq(str(en.get(key, "")).count("%"), str(vi[key]).count("%"), "%s takes the same numbers" % key)
	check(found >= 25, "Story lines found: %d" % found)


func test_goal_follows_the_floor() -> void:
	var main := _make_main(_folder())
	check_eq(main.story.goal_label.text, "Mục tiêu: Tìm kẻ canh giữ tầng 1", "The words on screen")
	main._tell_boss_story()
	check_eq(main.story.goal_label.text, "Mục tiêu: Hạ kẻ canh giữ", "The words on screen")
	main._open_staircase()
	check_eq(main.story.goal_label.text, "Mục tiêu: Bước vào cầu thang xuống tầng 2", "The words on screen")
	check(main.run_manager.start_next_floor()["ok"], "Floor 2")
	check(main.run_manager.start_next_floor()["ok"], "Floor 3")
	check_eq(main.story.goal_label.text, "Mục tiêu: Tìm Trái Tim Hầm Ngục", "The last floor names the Heart")
	main.queue_free()


func test_hints_are_told_once_and_wait_for_their_turn() -> void:
	var folder := _folder()
	var layer := StoryLayerScript.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(layer)
	layer.setup(folder, null)
	layer.say("story.floor.1")
	layer.hint_once("coin")
	check_eq(layer.line_label.text, L10nScript.t("story.floor.1"), "The dungeon finishes its line first")
	layer._process(StoryLayerScript.LINE_SECONDS)
	check_eq(layer.line_label.text, L10nScript.t("story.hint.coin"), "The words on screen")
	layer._process(StoryLayerScript.LINE_SECONDS)
	layer.hint_once("coin")
	check(layer._line_left <= 0.0, "The same hint is not told twice")
	layer.free()

	var later := StoryLayerScript.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(later)
	later.setup(folder, null)
	check(not later.remember("coin"), "Remembered in the next game")
	check(later.remember("chest"), "Other hints are still new")
	later.free()


func test_first_combat_room_explains_the_locked_doors() -> void:
	var main := _make_main(_folder())
	for room_index in main.room_types.size():
		if main._is_wave_combat_room(room_index):
			main.room_controller.on_player_moved(main.room_controller.get_room_rect(room_index).get_center())
			break
	check(not main.story.remember("locked"), "Told when the doors lock for the first time")
	main.queue_free()


func test_death_and_victory_have_their_own_words() -> void:
	var folder := _folder()
	var main := _make_main(folder)
	var reason := main.result_popup.get_node("PanelContainer/VBoxContainer/ReasonLabel") as Label
	var again := main.result_popup.get_node("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	main._on_player_died(null)
	check_eq(reason.text, L10nScript.t("story.death.1"), "The words on screen")
	check_eq(again.text, "Tỉnh dậy", "The words on screen")
	check_eq(main.story.goal_label.text, "", "No goal behind the result")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "Second try")
	check_eq(main.story.line_label.text, L10nScript.t("story.floor.again"), "The dungeon knows the player")
	main._on_player_died(null)
	check_eq(reason.text, L10nScript.t("story.death.again", [2]), "The words on screen")
	check(main.start_run(42, Main.DEFAULT_RUN_CONFIG)["ok"], "Third try")
	main._finish_run(true, "boss defeated")
	check_eq(reason.text, L10nScript.t("story.victory"), "The words on screen")
	check_eq(again.text, L10nScript.t("result.play_again"), "The words on screen")
	main.queue_free()


func test_replays_are_silent_and_not_counted() -> void:
	var main := _make_main(_folder())
	main._on_player_died(null)
	check_eq(main.story.get_deaths(), 1, "The words on screen")
	check(main.replay_last_run()["ok"], "Replay")
	check(main.story._line_left <= 0.0, "Nobody speaks over a replay")
	main._on_player_died(null)
	check_eq(main.story.get_deaths(), 1, "A replayed death is not a new one")
	main.queue_free()


func test_opening_story_waits_for_a_key() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	ScreenTransitionScript.instant = false
	var overlay := ScreenTransitionScript.ensure_overlay(tree)
	ScreenTransitionScript.run_covered(tree, func() -> void: overlay.set_story("Story", "Hint"), 0.01)
	var frames := 0
	while not overlay._story_open and frames < 600:
		await tree.process_frame
		frames += 1
	check(overlay._story_open, "The story is on the black screen")
	for i in 20:
		await tree.process_frame
	check(overlay._covering and overlay._story_open, "It stays until a key is pressed")
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	overlay._input(key)
	frames = 0
	while overlay._covering and frames < 600:
		await tree.process_frame
		frames += 1
	check(not overlay._covering, "Any key goes on to the game")
	ScreenTransitionScript.instant = true
	await tree.process_frame
	overlay.queue_free()
	await tree.process_frame


func test_intro_is_not_marked_seen_if_transition_is_cancelled_before_display() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var folder := _folder()
	ScreenTransitionScript.instant = false
	var overlay := ScreenTransitionScript.ensure_overlay(tree)
	var holder := {"main": null}
	ScreenTransitionScript.run_covered(tree, func() -> void:
		var m := MainScene.instantiate() as Main
		m.auto_start_run = false
		m.records_dir = folder
		tree.root.add_child(m)
		m.set_process(false)
		check(m.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "Start run behind cover")
		holder["main"] = m
		# Cancel before _tell_story() runs.
		overlay.cancel_fade()
	, 0.01)
	var frames := 0
	while holder["main"] == null and frames < 600:
		await tree.process_frame
		frames += 1
	await tree.process_frame
	var main := holder["main"] as Main
	check(main != null, "Main instantiated")
	check(not main.story.has_seen("intro"), "Intro is not marked seen when transition is cancelled before display")
	var fresh_story := StoryLayerScript.new()
	tree.root.add_child(fresh_story)
	fresh_story.setup(folder, null)
	check(not fresh_story.has_seen("intro"), "Disk state still treats intro as unseen")
	fresh_story.free()
	main.queue_free()
	overlay.queue_free()
	ScreenTransitionScript.instant = true
	await tree.process_frame


func test_first_launch_intro_skip_restart_new_run_replay_play_again_and_record_persistence() -> void:
	var tree := Engine.get_main_loop() as SceneTree
	var folder := _folder()
	ScreenTransitionScript.instant = false
	var overlay := ScreenTransitionScript.ensure_overlay(tree)

	# 1. First launch with clean user data: Story Intro appears and is NOT marked seen until skipped/finished.
	var holder := {"main": null}
	ScreenTransitionScript.run_covered(tree, func() -> void:
		var m := MainScene.instantiate() as Main
		m.auto_start_run = false
		m.records_dir = folder
		tree.root.add_child(m)
		m.set_process(false)
		check(m.start_run(42, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "First launch start")
		holder["main"] = m
	, 0.01)

	var frames := 0
	while not overlay._story_open and frames < 600:
		await tree.process_frame
		frames += 1
	var main1 := holder["main"] as Main
	check(main1 != null, "First launch Main created")
	check(overlay._story_open, "First launch displays Story Intro")
	check_eq(overlay._story.text, L10nScript.t("story.intro"), "Story Intro uses story.intro translation")
	check(not main1.story.has_seen("intro"), "Intro is not marked seen before player skips or finishes it")

	# 2. Skip Intro: marks intro as seen and finishes transition.
	var key := InputEventKey.new()
	key.keycode = KEY_SPACE
	key.pressed = true
	overlay._input(key)
	frames = 0
	while overlay._covering and frames < 600:
		await tree.process_frame
		frames += 1
	check(not overlay._covering, "Transition finishes after skipping intro")
	check(main1.story.has_seen("intro"), "Skipping intro marks intro as seen")

	# Complete the run so records are saved on disk, then close ("quit").
	main1._finish_run(true, "boss defeated")
	var saved_seed := int(main1.run_manager.last_run.get("seed", 0))
	check_eq(saved_seed, 42, "Completed run record saved with seed 42")
	main1.queue_free()
	await tree.process_frame

	# 3. Restart game (new Main instance, same folder): records persist and Intro does NOT reappear.
	var holder2 := {"main": null, "saw_story": false}
	ScreenTransitionScript.run_covered(tree, func() -> void:
		var m := MainScene.instantiate() as Main
		m.auto_start_run = false
		m.records_dir = folder
		tree.root.add_child(m)
		m.set_process(false)
		check(m.run_manager.load_last_run().get("ok", false), "Saved run record persists after restart")
		check_eq(int(m.run_manager.last_run.get("seed", 0)), 42, "Persisted record matches previous seed")
		check(m.story.has_seen("intro"), "Intro seen state persists after restart")
		check(m.start_run(73, Main.DEFAULT_RUN_CONFIG.merged({"upgrade_cores": true}, true))["ok"], "New Run after restart")
		holder2["main"] = m
	, 0.01)
	frames = 0
	while overlay._covering and frames < 600:
		if overlay._story_open:
			holder2["saw_story"] = true
		await tree.process_frame
		frames += 1
	var main2 := holder2["main"] as Main
	check(not overlay._covering, "Restart transition completes")
	check(not holder2["saw_story"], "Restart / New Run does not show Story Intro again")

	# Finish run so Replay and Play Again can be tested behind ScreenTransition.
	main2._finish_run(true, "boss defeated")

	# 4. Replay: Intro does NOT reappear.
	var saw_story_replay := false
	ScreenTransitionScript.run_covered(tree, func() -> void:
		check(main2.replay_last_run()["ok"], "Replay starts")
	, 0.01)
	frames = 0
	while overlay._covering and frames < 600:
		if overlay._story_open:
			saw_story_replay = true
		await tree.process_frame
		frames += 1
	check(not saw_story_replay, "Replay does not show Story Intro")

	# 5. Play Again: Intro does NOT reappear.
	var saw_story_play_again := false
	main2._finish_run(true, "boss defeated")
	ScreenTransitionScript.run_covered(tree, func() -> void:
		main2._new_run_from_result()
	, 0.01)
	frames = 0
	while overlay._covering and frames < 600:
		if overlay._story_open:
			saw_story_play_again = true
		await tree.process_frame
		frames += 1
	check(not saw_story_play_again, "Play Again does not show Story Intro")

	main2.queue_free()
	overlay.queue_free()
	ScreenTransitionScript.instant = true
	await tree.process_frame
