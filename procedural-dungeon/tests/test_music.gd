extends "res://tests/test_case.gd"
## Background music: synthesised loops, crossfade, volume/mute, room wiring.

const MusicLibrary := preload("res://scripts/audio/music_library.gd")
const MusicPlayerScript := preload("res://scripts/audio/music_player.gd")
const SoundManager := preload("res://scripts/audio/sound_manager.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")


class FakeRooms extends RefCounted:
	signal room_entered(room_index: int)
	signal room_locked(room_index: int)
	signal room_cleared(room_index: int)
	enum State { UNVISITED, IN_COMBAT, CLEARED }
	var room_types: Array = [RoomTypes.Type.START, RoomTypes.Type.COMBAT, RoomTypes.Type.BOSS, RoomTypes.Type.SHOP]
	var states: Array = [State.CLEARED, State.UNVISITED, State.UNVISITED, State.UNVISITED]

	func get_state(room_index: int) -> int:
		return states[room_index]


class FakeRun extends Node:
	signal run_started(run_seed: int, dungeon: Dictionary)
	signal run_ended(won: bool, reason: String)


var sound


func before_each() -> void:
	sound = SoundManager.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sound)


func after_each() -> void:
	if is_instance_valid(sound):
		sound.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	sound = null


func test_every_track_is_a_seamless_loop() -> void:
	for track in MusicLibrary.TRACKS:
		var stream := MusicLibrary.synthesize(track)
		check(stream != null, "%s synthesised" % track)
		if stream == null:
			continue
		check(stream.get_length() > 5.0, "%s is a real loop, not a blip" % track)
		check_eq(stream.loop_mode, AudioStreamWAV.LOOP_FORWARD, "%s loops" % track)
		check_eq(stream.loop_end, stream.data.size() / 2, "%s loops over every frame" % track)
		# Last frame near silence: no click when the loop wraps.
		check(absi(stream.data.decode_s16(stream.data.size() - 2)) < 500, "%s ends quietly" % track)
	check(MusicLibrary.synthesize("disco") == null, "unknown track gives null")
	check(MusicLibrary.load_stream("disco") == null, "unknown track not loaded")


func test_tracks_differ_and_are_deterministic() -> void:
	var explore := MusicLibrary.synthesize("explore")
	var boss := MusicLibrary.synthesize("boss")
	var phase_two := MusicLibrary.synthesize("boss_phase2")
	var shop := MusicLibrary.synthesize("shop")
	check(explore.data != boss.data, "boss music is its own track")
	check(boss.data != phase_two.data, "phase two has more urgent music")
	check(explore.data != shop.data, "shop music is its own track")
	MusicLibrary._cache.clear()
	check_eq(MusicLibrary.synthesize("boss_phase2").data, phase_two.data, "same bytes after a rebuild")


func test_crossfade_moves_from_one_track_to_the_other() -> void:
	var music = sound.music
	check(music.play_track("explore"), "explore accepted")
	music._process(10.0)
	check_eq(music.get_weight("explore"), 1.0, "explore fully in")
	check(music.play_track("boss"), "boss accepted")
	music._process(music.CROSSFADE_SECONDS / 2.0)
	check(music.get_weight("explore") > 0.0 and music.get_weight("boss") > 0.0, "both heard mid-fade")
	music._process(music.CROSSFADE_SECONDS)
	check_eq(music.get_weight("boss"), 1.0, "boss fully in")
	check_eq(music.get_weight("explore"), 0.0, "explore gone")
	check(not music.is_fading(), "fade finished")
	check(not music.play_track("disco"), "unknown track refused")
	check_eq(music.current_track, "boss", "refused track changes nothing")


func test_rapid_track_change_keeps_a_crossfade() -> void:
	var music = sound.music
	music.play_track("explore")
	music._process(MusicPlayerScript.CROSSFADE_SECONDS * 0.5)
	music.play_track("boss")
	music._process(0.1)
	music.play_track("boss_phase2")
	check(music.get_weight("boss") > 0.0, "outgoing boss track remains audible during the switch")
	check_eq(music.get_weight("boss_phase2"), 0.0, "new track starts silently during an interrupted fade")
	music._process(0.05)
	check(music.get_weight("boss") > 0.0 and music.get_weight("boss_phase2") > 0.0,
		"interrupted switch crossfades instead of cutting")


func test_same_track_does_not_restart() -> void:
	var music = sound.music
	var changes: Array[String] = []
	music.track_changed.connect(func(track: String) -> void: changes.append(track))
	music.play_track("explore")
	music.play_track("explore")
	check_eq(changes, ["explore"] as Array[String], "one change only")


func test_volume_and_mute_reach_the_music() -> void:
	var music = sound.music
	music.play_track("explore")
	music._process(10.0)
	sound.set_volume(0.5)
	check_eq(music.volume, 0.5, "volume forwarded")
	sound.toggle_mute()
	check(music.muted, "mute forwarded")
	check(music._players[music._active].stream_paused, "music paused while muted")
	sound.toggle_mute()
	check(not music.muted, "unmute forwarded")
	check(not music._players[music._active].stream_paused, "music resumes")


func test_telegraph_ducks_music_and_restores_it() -> void:
	var music = sound.music
	music.play_track("boss")
	music._process(10.0)
	music.duck_for(1.0)
	music._process(0.1)
	check(music._duck_gain < 0.3, "music drops beneath boss telegraph audio")
	music._process(1.0)
	check_eq(music._duck_gain, 1.0, "music returns to its normal level after the warning")


func test_boss_room_switches_music_until_cleared() -> void:
	var rooms := FakeRooms.new()
	sound.watch_rooms(rooms)
	check_eq(sound.music.current_track, "explore", "normal music when the floor starts")
	rooms.room_entered.emit(1)
	check_eq(sound.music.current_track, "explore", "combat room keeps normal music")
	rooms.room_entered.emit(2)
	check_eq(sound.music.current_track, "boss", "boss music in the boss room")
	var boss := BossScript.new()
	sound.add_child(boss)
	sound.watch_boss(boss)
	boss.phase_changed.emit(2)
	check_eq(sound.music.current_track, "boss_phase2", "phase two crossfades to its own boss track")
	rooms.room_entered.emit(2)
	check_eq(sound.music.current_track, "boss_phase2", "re-entering the boss room keeps phase two music")
	rooms.states[2] = FakeRooms.State.CLEARED
	rooms.room_cleared.emit(2)
	check_eq(sound.music.current_track, "explore", "normal music once the boss falls")
	rooms.room_entered.emit(3)
	check_eq(sound.music.current_track, "shop", "shop room has its own relaxed track")
	rooms.room_entered.emit(1)
	rooms.room_entered.emit(2)
	check_eq(sound.music.current_track, "explore", "cleared boss room stays calm")


func test_run_end_fades_music_out_and_new_run_brings_it_back() -> void:
	var run_manager := FakeRun.new()
	sound.add_child(run_manager)
	sound.watch_run(run_manager)
	run_manager.run_started.emit(1, {})
	check_eq(sound.music.current_track, "explore", "music on run start")
	run_manager.run_ended.emit(true, "boss defeated")
	check_eq(sound.music.current_track, "", "music fades out at the end")
	check_eq(sound.history, ["victory"] as Array[String], "victory jingle still plays")
	run_manager.run_started.emit(2, {})
	check_eq(sound.music.current_track, "explore", "music back for the next run")


func test_quitting_with_background_loops_exits_cleanly() -> void:
	if not OS.has_feature("threads"):
		return
	var pid := OS.create_process(OS.get_executable_path(), [
		"--headless", "--audio-driver", "Dummy", "--path", ProjectSettings.globalize_path("res://"),
		"-s", "res://tests/quit_with_music_tasks.gd",
	])
	check(pid > 0, "The child game starts")
	# Without the fix it may hang instead of crashing, so do not wait forever.
	var deadline := Time.get_ticks_msec() + 30000
	while OS.is_process_running(pid) and Time.get_ticks_msec() < deadline:
		OS.delay_msec(50)
	var hung := OS.is_process_running(pid)
	if hung:
		OS.kill(pid)
	check(not hung, "The game closes instead of hanging")
	check_eq(OS.get_process_exit_code(pid), 0, "The game closes without crashing")
