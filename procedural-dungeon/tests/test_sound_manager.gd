extends "res://tests/test_case.gd"
## Sound effects (Issue #69): synthesised streams, playback, volume, wiring.

const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const SoundManager := preload("res://scripts/audio/sound_manager.gd")
const CombatManagerScript := preload("res://scripts/combat/combat_manager.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")
const BossScript := preload("res://scenes/enemies/boss.gd")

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
	check_eq(sound.history, ["hit", "hit_heavy", "enemy_death"] as Array[String], "hit, then a heavy blow with the death")


func test_each_enemy_archetype_has_a_distinct_death_sound() -> void:
	var expected := [
		"crawler_death",
		"spitter_death",
		"rusher_death",
		"poison_slime_death",
		"exploder_blast",
		"crypt_guard_death",
		"bone_archer_death",
		"fire_imp_death",
		"lava_orc_death",
		"big_zombie_death",
		"tiny_zombie_death",
	]
	for archetype in EnemyScript.Archetype.values():
		var enemy := EnemyScript.new()
		enemy._set_archetype(archetype)
		sound.watch_enemy(enemy)
		enemy.died.emit(null)
		enemy.free()
	check_eq(sound.history, expected, "each enemy death maps to its own sound")


func test_enemy_ability_sounds_are_wired_once_and_mute_stops_them() -> void:
	var enemy := EnemyScript.new()
	sound.watch_enemy(enemy)
	sound.watch_enemy(enemy)

	enemy.sound_requested.emit(&"crawler_bite")
	enemy.sound_requested.emit(&"rusher_warning")
	enemy.aggro_entered.emit(enemy)
	check_eq(sound.history, ["crawler_bite", "rusher_warning", "enemy_aggro"] as Array[String],
		"each actor event plays once even when watched repeatedly")

	sound.toggle_mute()
	enemy.sound_requested.emit(&"exploder_warning")
	check_eq(sound.history, ["crawler_bite", "rusher_warning", "enemy_aggro", "exploder_warning"] as Array[String],
		"muted events remain observable without starting audio")
	for audio_player in sound._players:
		check(not audio_player.playing, "mute stops every combat voice")
	enemy.free()


func test_boss_telegraphs_attacks_phase_and_summons_have_distinct_cues() -> void:
	var boss := BossScript.new()
	sound.watch_boss(boss)
	sound.watch_boss(boss)

	boss.ranged_telegraph_started.emit(Vector2i(2, 2))
	boss.ranged_attack_fired.emit([])
	boss.ground_slam_telegraph_started.emit(Vector2i(3, 3))
	boss.ground_slam_impacted.emit(Vector2i(3, 3), false, 0)
	var charge_path: Array[Vector2i] = [Vector2i.RIGHT]
	boss.charge_telegraph_started.emit(Vector2i.RIGHT, charge_path)
	boss.charge_started.emit(Vector2i.RIGHT)
	boss.phase_changed.emit(2)
	boss.burst_telegraph_started.emit(Vector2i.UP)
	boss.burst_attack_fired.emit([])
	var spawn_cells: Array[Vector2i] = []
	boss.summon_minions_requested.emit(spawn_cells, 42)

	check_eq(sound.history, [
		"boss_energy",
		"boss_spread",
		"boss_slam_warning",
		"boss_slam",
		"boss_charge_warning",
		"boss_charge",
		"boss_phase2",
		"boss_burst_warning",
		"boss_burst",
		"boss_summon",
	] as Array[String], "boss cues map one-to-one to attack signal stages")
	check(sound.music._duck_remaining >= 1.0, "burst warning ducks background music")
	boss.free()


func test_voice_limit_prioritizes_player_shots_over_enemy_cues() -> void:
	for _index in SoundManager.POOL_SIZE:
		sound.play("rusher_warning")
	var voices_before := 0
	for audio_player in sound._players:
		if audio_player.playing:
			voices_before += 1
	check_eq(voices_before, SoundManager.POOL_SIZE, "all available voices are occupied")

	sound.play("enemy_spawn")
	check_eq(_count_playing_voices(),
		SoundManager.POOL_SIZE, "crowd sounds do not exceed the voice limit")
	check_eq(_count_playing_voices("enemy_spawn"), 0,
		"low-priority crowd cues are dropped before cutting active telegraphs")

	sound.play("shoot")
	check_eq(_count_playing_voices("shoot"), 1, "a player shot takes priority over an enemy cue")
	check_eq(_count_playing_voices(),
		SoundManager.POOL_SIZE, "player shot still respects the hard cap")
	for _index in SoundManager.POOL_SIZE - 1:
		sound.play("shoot")
	sound.play("boss_slam")
	check_eq(_count_playing_voices("shoot"), SoundManager.POOL_SIZE,
		"boss cues never replace active player shots")


func _count_playing_voices(sound_name: String = "") -> int:
	var count := 0
	for audio_player in sound._players:
		var matches_sound: bool = sound_name.is_empty() or audio_player.stream == sound._streams[sound_name]
		if audio_player.playing and matches_sound:
			count += 1
	return count


func test_repeated_sfx_vary_pitch_in_a_seed_independent_cycle() -> void:
	for _index in 3:
		sound.play("crawler_bite")
	check(is_equal_approx(sound._players[0].pitch_scale, SoundManager.VARIATION_PITCHES[0]),
		"first take uses first fixed pitch")
	check_eq(sound._players[1].pitch_scale, SoundManager.VARIATION_PITCHES[1], "second take uses second fixed pitch")
	check(is_equal_approx(sound._players[2].pitch_scale, SoundManager.VARIATION_PITCHES[2]),
		"third take uses third fixed pitch")
	check_eq(sound._sound_play_counts["crawler_bite"], 3, "the deterministic variation counter advances")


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


## Issue #175: attack sounds are layered, so their start carries real low end.
func test_attack_sounds_have_low_end_and_do_not_clip() -> void:
	for sound_name in ["shoot", "slash", "slash_finisher", "hit", "hit_heavy"]:
		var data: PackedByteArray = SfxLibrary.synthesize(sound_name).data
		var count := data.size() / 2
		var total_energy := 0.0
		var low_energy := 0.0
		var low := 0.0
		var peak := 0.0
		# One-pole low-pass at about 200 Hz.
		var weight := 1.0 - exp(-TAU * 200.0 / SfxLibrary.MIX_RATE)
		for i in count:
			var value := float(data.decode_s16(i * 2)) / 32767.0
			low += (value - low) * weight
			total_energy += value * value
			low_energy += low * low
			peak = maxf(peak, absf(value))
		check(low_energy / total_energy > 0.2, "%s has low end, got %.2f" % [sound_name, low_energy / total_energy])
		check(peak > 0.4 and peak < 0.99, "%s is loud without clipping, peak %.2f" % [sound_name, peak])


func test_one_sweep_over_many_enemies_plays_one_thump() -> void:
	for _enemy in 4:
		sound.play("hit")
	check_eq(sound.history.count("hit"), 4, "every hit is still reported")
	check_eq(_count_playing_voices("hit"), 1, "but only one voice sounds in the same frame")
