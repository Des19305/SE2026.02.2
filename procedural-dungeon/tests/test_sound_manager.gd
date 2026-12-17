extends "res://tests/test_case.gd"
## Sound effects (Issue #69): synthesised streams, playback, volume, wiring.

const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const SoundManager := preload("res://scripts/audio/sound_manager.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")

var sound


func before_each() -> void:
	sound = SoundManager.new()
	(Engine.get_main_loop() as SceneTree).root.add_child(sound)


func after_each() -> void:
	if is_instance_valid(sound):
		sound.queue_free()
		await (Engine.get_main_loop() as SceneTree).process_frame
	sound = null


func test_every_sound_is_synthesised() -> void:
	for sound_name in SfxLibrary.NAMES:
		var stream := SfxLibrary.synthesize(sound_name)
		check(stream != null, "%s synthesised" % sound_name)
		if stream != null:
			check(stream.data.size() > 1000, "%s has samples" % sound_name)
			check(stream.get_length() < 1.5, "%s is short" % sound_name)
		check(sound.has_sound(sound_name), "%s loaded by the manager" % sound_name)
	check(SfxLibrary.synthesize("nope") == null, "unknown name gives null")


func test_synthesis_is_deterministic() -> void:
	check_eq(SfxLibrary.synthesize("hit").data, SfxLibrary.synthesize("hit").data, "same bytes every time")


func test_play_records_known_sounds_only() -> void:
	check(sound.play("shoot"), "known sound plays")
	check(not sound.play("explosion_9000"), "unknown sound refused")
	check_eq(sound.history, ["shoot"] as Array[String], "history")


func test_volume_is_clamped_and_mute_toggles() -> void:
	sound.set_volume(0.5)
	sound.change_volume(10)
	check_eq(sound.volume, 1.0, "clamped at 100%")
	sound.change_volume(-20)
	check_eq(sound.volume, 0.0, "clamped at 0%")
	sound.toggle_mute()
	check(sound.muted, "muted")
	check(sound.play("coin"), "muted play still accepted")
	sound.toggle_mute()
	check(not sound.muted, "unmuted")


func test_player_movement_plays_one_footstep_per_successful_step() -> void:
	var player := Node.new()
	player.add_user_signal("moved", [{"name": "cell"}])
	player.add_user_signal("dash_started", [{"name": "direction"}])
	player.set_script(_movement_script())
	sound.add_child(player)
	sound.watch_player(player)

	player.emit_signal("moved", Vector2i(1, 1))
	check_eq(sound.history, ["footstep_1"] as Array[String], "one successful step plays one footstep")

	player.emit_signal("moved", Vector2i(2, 1))
	check_eq(sound.history, ["footstep_1", "footstep_2"] as Array[String], "footsteps vary deterministically")

	player.set("dashing", true)
	player.emit_signal("dash_started", Vector2i.RIGHT)
	player.emit_signal("moved", Vector2i(3, 1))
	check_eq(sound.history, ["footstep_1", "footstep_2", "dash"] as Array[String],
		"dash plays once and suppresses footstep")


func test_muted_movement_does_not_play_audio_player() -> void:
	sound.toggle_mute()
	var player := Node.new()
	player.add_user_signal("moved", [{"name": "cell"}])
	player.set_script(_movement_script())
	sound.add_child(player)
	sound.watch_player(player)

	player.emit_signal("moved", Vector2i(1, 1))
	check(sound.muted, "movement remains under mute")
	for audio_player in sound._players:
		check(not audio_player.playing, "muted movement does not start an audio player")


func _movement_script() -> GDScript:
	var script := GDScript.new()
	script.source_code = """
extends Node
var dashing: bool = false
func is_dashing() -> bool:
	return dashing
"""
	script.reload()
	return script


func test_combat_hits_and_kills_play_sounds() -> void:
	var combat := CombatManagerScript.new()
	sound.add_child(combat)
	sound.watch_combat(combat)
	var target := Node.new()
	target.set_script(_alive_script(true))
	sound.add_child(target)
	combat.attack_resolved.emit(null, target, 1)
	target.set_script(_alive_script(false))
	combat.attack_resolved.emit(null, target, 1)
	check_eq(sound.history, ["hit", "enemy_death"] as Array[String], "hit then death")


func test_player_damage_plays_hurt_but_healing_does_not() -> void:
	var player := Node.new()
	player.add_user_signal("health_changed", [{"name": "current_hp"}, {"name": "max_hp"}])
	sound.add_child(player)
	sound.watch_player(player)
	player.emit_signal("health_changed", 100, 100)
	player.emit_signal("health_changed", 90, 100)
	player.emit_signal("health_changed", 95, 100)
	check_eq(sound.history, ["player_hurt"] as Array[String], "only the drop in HP")


func test_watch_rooms_replaces_controller_connections() -> void:
	var controller_script := _controller_signal_script()
	var first: Object = controller_script.new()
	var second: Object = controller_script.new()

	sound.watch_rooms(first)
	check_eq(first.room_locked.get_connections().size(), 1, "first controller receives one lock callback")
	check_eq(first.room_cleared.get_connections().size(), 1, "first controller receives one clear callback")
	check_eq(first.room_entered.get_connections().size(), 1, "first controller receives one enter callback")

	sound.watch_rooms(second)
	check_eq(first.room_locked.get_connections().size(), 0, "old lock callback is disconnected")
	check_eq(first.room_cleared.get_connections().size(), 0, "old clear callback is disconnected")
	check_eq(first.room_entered.get_connections().size(), 0, "old enter callback is disconnected")
	check_eq(second.room_locked.get_connections().size(), 1, "new lock callback is connected once")
	check_eq(second.room_cleared.get_connections().size(), 1, "new clear callback is connected once")
	check_eq(second.room_entered.get_connections().size(), 1, "new enter callback is connected once")

	sound.watch_rooms(second)
	check_eq(second.room_locked.get_connections().size(), 1, "repeated watch does not duplicate lock callbacks")
	check_eq(second.room_cleared.get_connections().size(), 1, "repeated watch does not duplicate clear callbacks")
	check_eq(second.room_entered.get_connections().size(), 1, "repeated watch does not duplicate enter callbacks")


func _controller_signal_script() -> GDScript:
	var script := GDScript.new()
	script.source_code = """
extends RefCounted
signal room_locked(room_index: int)
signal room_cleared(room_index: int)
signal room_entered(room_index: int)
var room_types: Array = []
func get_state(_room_index: int) -> int:
	return 0
enum State { UNVISITED, IN_COMBAT, CLEARED }
"""
	script.reload()
	return script


func _alive_script(alive: bool) -> GDScript:
	var script := GDScript.new()
	script.source_code = "extends Node\nfunc is_alive() -> bool:\n\treturn %s\n" % ("true" if alive else "false")
	script.reload()
	return script
