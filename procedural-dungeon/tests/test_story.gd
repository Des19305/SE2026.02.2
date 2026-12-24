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
