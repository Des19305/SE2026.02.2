extends Node
## Plays sound effects for game events (Issue #69, group 1).
##
## Main creates one SoundManager and calls the watch_* functions; everything
## else is wired through signals that already exist, so gameplay code does not
## know about audio. Sounds are output only: nothing here changes gameplay
## state, so a replay plays the same sounds and reaches the same result.
##
## Background music: exploration and shop loops, plus distinct tracks for both
## boss phases. MusicPlayer crossfades tracks and ducks under attack warnings;
## volume and mute apply to music and sounds alike.
##
## Keys (handled by Main): N mute / unmute, - and = volume down / up.

const SfxLibrary := preload("res://scripts/audio/sfx_library.gd")
const MusicPlayerScript := preload("res://scripts/audio/music_player.gd")
const RoomTypes := preload("res://scripts/rooms/room_types.gd")
const HitstopControllerScript := preload("res://scripts/hitstop_controller.gd")
const EnemyScript := preload("res://scenes/enemies/enemy.gd")

signal played(sound_name: String)
signal ui_played(sound_name: String)
signal volume_changed(volume: float, muted: bool)
signal ui_sound_changed(enabled: bool)

## Players in the pool: at most this many sounds overlap.
const POOL_SIZE := 8
const VOLUME_STEP := 0.1
const DEFAULT_VOLUME := 0.8
const HISTORY_SIZE := 32
const VARIATION_PITCHES: Array[float] = [0.97, 1.0, 1.035]
const ENEMY_DEATH_SOUNDS: Array[String] = [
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

var volume: float = DEFAULT_VOLUME
var muted: bool = false
## Independent toggle for UI click feedback only; never alters gameplay SFX or music.
var ui_sound_enabled: bool = true
## Suppresses gameplay SFX playback (e.g. during Continue fast-forward replay)
## without altering volume, mute, UI sounds, or gameplay state.
var gameplay_sfx_suppressed: bool = false
## Most recent sound names, oldest first (for tests and debugging).
var history: Array[String] = []
## Most recent UI sound names, oldest first (isolated from gameplay history).
var ui_history: Array[String] = []

var _streams: Dictionary = {}
var _players: Array[AudioStreamPlayer] = []
var _player_priorities: Array[int] = []
var _ui_player: AudioStreamPlayer = null
var _next_player := 0
var _last_impact_sound := ""
var _last_impact_frame := -1
var _sound_play_counts: Dictionary = {}
var _player_node: Node = null
var _player_last_hp := -1
var _locked_rooms: Dictionary = {}
var _room_controller: Object = null
var _room_locked_callback: Callable = Callable()
var _room_cleared_callback: Callable = Callable()
var _room_entered_callback: Callable = Callable()
var _footstep_index := 0
var _player_moved_callback: Callable = Callable()
var _player_dash_callback: Callable = Callable()
var _watched_actors: Dictionary = {}
var _watched_bosses: Dictionary = {}
var _boss_phase_two := false
## Background music; created in _ready.
var music: Node = null


func _ready() -> void:
	for sound_name in SfxLibrary.NAMES:
		_streams[sound_name] = SfxLibrary.load_stream(sound_name)
	for i in POOL_SIZE:
		var audio_player := AudioStreamPlayer.new()
		audio_player.name = "Sfx%d" % i
		add_child(audio_player)
		_players.append(audio_player)
		_player_priorities.append(0)
	_ui_player = AudioStreamPlayer.new()
	_ui_player.name = "UISfx"
	_ui_player.process_mode = Node.PROCESS_MODE_ALWAYS
	add_child(_ui_player)
	music = MusicPlayerScript.new()
	music.name = "Music"
	add_child(music)
	_apply_volume()


## Plays [param sound_name] (one of SfxLibrary.NAMES). Returns false for an
## unknown name. A muted manager still records the sound in history.
func play(sound_name: String) -> bool:
	if not _streams.has(sound_name):
		return false
	history.append(sound_name)
	if history.size() > HISTORY_SIZE:
		history.remove_at(0)
	played.emit(sound_name)
	if gameplay_sfx_suppressed or muted or _players.is_empty() or _streams[sound_name] == null:
		return true
	if sound_name == "hit" or sound_name == "hit_heavy":
		# One sweep or volley can hit many enemies at once: one thump is enough,
		# several identical ones would only add up and clip.
		var frame := Engine.get_process_frames()
		if _last_impact_sound == sound_name and _last_impact_frame == frame:
			return true
		_last_impact_sound = sound_name
		_last_impact_frame = frame
	var player_index := _select_player(sound_name)
	if player_index < 0:
		return true
	var audio_player := _players[player_index]
	if not is_inside_tree() or not audio_player.is_inside_tree():
		return true
	var variation_index := int(_sound_play_counts.get(sound_name, 0)) % VARIATION_PITCHES.size()
	_sound_play_counts[sound_name] = int(_sound_play_counts.get(sound_name, 0)) + 1
	# Level-up plays while its selection modal has paused the tree.
	audio_player.process_mode = Node.PROCESS_MODE_ALWAYS if sound_name == "level_up" else Node.PROCESS_MODE_INHERIT
	audio_player.pitch_scale = VARIATION_PITCHES[variation_index]
	audio_player.stream = _streams[sound_name]
	audio_player.play()
	_player_priorities[player_index] = _priority_for(sound_name)
	_next_player = (player_index + 1) % _players.size()
	return true


func _priority_for(sound_name: String) -> int:
	if sound_name == "level_up":
		return 110
	if sound_name in ["shoot", "slash", "slash_finisher", "arrow_rain"]:
		return 100
	if sound_name == "player_hurt":
		return 90
	if sound_name.begins_with("boss_") or sound_name == "boss_death":
		return 50
	# The blow lands on top of the swing, so it must not lose its voice to enemy cues.
	if sound_name == "hit" or sound_name == "hit_heavy":
		return 60
	if sound_name == "dash" or sound_name == "heal":
		return 35
	if sound_name in ["rusher_warning", "exploder_warning"]:
		return 30
	if sound_name in ["rusher_charge", "rusher_wall", "poison_pool", "spitter_impact"]:
		return 22
	if sound_name.begins_with("enemy_") or sound_name.ends_with("_death"):
		return 15
	return 25


func _select_player(sound_name: String) -> int:
	for offset in _players.size():
		var index := (_next_player + offset) % _players.size()
		if not _players[index].playing:
			return index

	var incoming_priority := _priority_for(sound_name)
	var lowest_priority := 2147483647
	var candidate := -1
	for offset in _players.size():
		var index := (_next_player + offset) % _players.size()
		if _player_priorities[index] < lowest_priority:
			lowest_priority = _player_priorities[index]
			candidate = index
	if incoming_priority <= lowest_priority:
		return -1
	return candidate


func has_sound(sound_name: String) -> bool:
	return _streams.has(sound_name) and _streams[sound_name] != null


func is_gameplay_sfx_suppressed() -> bool:
	return gameplay_sfx_suppressed


## Suppresses or restores gameplay SFX playback without touching volume, mute,
## or UI feedback sounds. Stops any currently playing gameplay SFX when enabled.
func set_gameplay_sfx_suppressed(suppressed: bool) -> void:
	gameplay_sfx_suppressed = suppressed
	if gameplay_sfx_suppressed:
		for audio_player in _players:
			audio_player.stop()


func is_ui_sound_enabled() -> bool:
	return ui_sound_enabled


## Enables or disables UI sounds only without changing gameplay SFX, music, volume, or mute.
func set_ui_sound_enabled(enabled: bool) -> void:
	var changed := ui_sound_enabled != enabled
	ui_sound_enabled = enabled
	if not ui_sound_enabled and _ui_player != null:
		_ui_player.stop()
	if changed:
		ui_sound_changed.emit(ui_sound_enabled)


## Plays a UI feedback sound (default "ui_click") when ui_sound_enabled is true.
## Never mutates gameplay SFX history or simulation state.
func play_ui(sound_name: String = "ui_click") -> bool:
	if not ui_sound_enabled:
		return false
	if not _streams.has(sound_name):
		return false
	ui_history.append(sound_name)
	if ui_history.size() > HISTORY_SIZE:
		ui_history.remove_at(0)
	ui_played.emit(sound_name)
	if muted or _ui_player == null or _streams[sound_name] == null:
		return true
	if not is_inside_tree() or not _ui_player.is_inside_tree():
		return true
	_ui_player.stream = _streams[sound_name]
	_ui_player.play()
	return true


func play_ui_click() -> bool:
	return play_ui("ui_click")


func set_volume(new_volume: float) -> void:
	volume = clampf(snappedf(new_volume, 0.01), 0.0, 1.0)
	_apply_volume()


func change_volume(steps: int) -> void:
	set_volume(volume + VOLUME_STEP * steps)


func toggle_mute() -> void:
	muted = not muted
	_apply_volume()


func set_muted(new_muted: bool) -> void:
	if muted == new_muted:
		return
	muted = new_muted
	_apply_volume()


func _apply_volume() -> void:
	var db := linear_to_db(volume) if volume > 0.0 else -80.0
	for audio_player in _players:
		audio_player.volume_db = db
		if muted:
			audio_player.stop()
	if _ui_player != null:
		_ui_player.volume_db = db
		if muted:
			_ui_player.stop()
	if music != null:
		music.set_volume(volume, muted)
	volume_changed.emit(volume, muted)


# --- Wiring ---------------------------------------------------------------

## Shots and damage taken by the player.
func watch_player(player: Node) -> void:
	_player_node = player
	if player.has_signal("attack_succeeded"):
		player.connect("attack_succeeded", _on_player_attack_succeeded)
	if player.has_signal("health_changed"):
		player.connect("health_changed", _on_player_health_changed)
	if player.has_signal("moved"):
		_player_moved_callback = _on_player_moved.bind(player)
		player.connect("moved", _player_moved_callback)
	if player.has_signal("dash_started"):
		_player_dash_callback = _on_player_dash_started
		player.connect("dash_started", _player_dash_callback)
	if player.has_signal("active_skill_triggered") and not player.is_connected("active_skill_triggered", _on_player_active_skill_triggered):
		player.connect("active_skill_triggered", _on_player_active_skill_triggered)


func _on_player_active_skill_triggered(skill_id: StringName, _aim_vector: Vector2) -> void:
	if skill_id == &"arrow_rain":
		play("arrow_rain")


func _on_player_attack_succeeded(combo_step: int) -> void:
	if combo_step < 0:
		play("shoot")
	else:
		play("slash_finisher" if combo_step == 2 else "slash")


func reset_run_state() -> void:
	_footstep_index = 0
	_locked_rooms.clear()
	_boss_phase_two = false
	_play_music("explore")
	_player_last_hp = -1
	if _player_node != null and _player_node.has_method("get_current_hp"):
		_player_last_hp = int(_player_node.get_current_hp())


func _on_player_moved(_cell: Vector2i, player: Node) -> void:
	if player.has_method("is_dashing") and bool(player.is_dashing()):
		return
	play("footstep_%d" % (_footstep_index + 1))
	_footstep_index = (_footstep_index + 1) % 3


func _on_player_dash_started(_direction: Vector2i) -> void:
	play("dash")


## Hits on enemies and the boss, and their deaths.
func watch_combat(combat_manager: Node) -> void:
	if combat_manager.has_signal("attack_resolved"):
		combat_manager.attack_resolved.connect(_on_attack_resolved)


func watch_enemy(enemy: Node) -> void:
	if enemy == null or not is_instance_valid(enemy):
		return
	var actor_id := enemy.get_instance_id()
	var previous: WeakRef = _watched_actors.get(actor_id)
	if previous != null and previous.get_ref() == enemy:
		return
	_watched_actors[actor_id] = weakref(enemy)
	if enemy.has_signal("sound_requested"):
		enemy.sound_requested.connect(_on_enemy_sound_requested)
	if enemy.has_signal("aggro_entered"):
		enemy.aggro_entered.connect(_on_enemy_aggro_entered)
	if enemy.has_signal("died"):
		enemy.died.connect(_on_enemy_died.bind(enemy))
	enemy.tree_exiting.connect(_on_actor_tree_exiting.bind(actor_id), CONNECT_ONE_SHOT)


func watch_boss(boss: Node) -> void:
	if boss == null or not is_instance_valid(boss):
		return
	watch_enemy(boss)
	_boss_phase_two = boss.has_method("is_phase_two") and bool(boss.is_phase_two())
	var boss_id := boss.get_instance_id()
	var previous: WeakRef = _watched_bosses.get(boss_id)
	if previous != null and previous.get_ref() == boss:
		return
	_watched_bosses[boss_id] = weakref(boss)
	if boss.has_signal("phase_changed"):
		boss.phase_changed.connect(_on_boss_phase_changed)
	if boss.has_signal("ranged_telegraph_started"):
		boss.ranged_telegraph_started.connect(_on_boss_ranged_telegraph)
	if boss.has_signal("ranged_attack_fired"):
		boss.ranged_attack_fired.connect(_on_boss_ranged_fired)
	if boss.has_signal("ground_slam_telegraph_started"):
		boss.ground_slam_telegraph_started.connect(_on_boss_slam_telegraph)
	if boss.has_signal("ground_slam_impacted"):
		boss.ground_slam_impacted.connect(_on_boss_slam_impacted)
	if boss.has_signal("charge_telegraph_started"):
		boss.charge_telegraph_started.connect(_on_boss_charge_telegraph)
	if boss.has_signal("charge_started"):
		boss.charge_started.connect(_on_boss_charge_started)
	if boss.has_signal("summon_minions_requested"):
		boss.summon_minions_requested.connect(_on_boss_summon_requested)
	if boss.has_signal("burst_telegraph_started"):
		boss.burst_telegraph_started.connect(_on_boss_burst_telegraph)
	if boss.has_signal("burst_attack_fired"):
		boss.burst_attack_fired.connect(_on_boss_burst_fired)


func _on_actor_tree_exiting(actor_id: int) -> void:
	_watched_actors.erase(actor_id)
	_watched_bosses.erase(actor_id)


func _on_enemy_sound_requested(sound_name: StringName) -> void:
	play(String(sound_name))


func _on_enemy_aggro_entered(_enemy: Node) -> void:
	play("enemy_aggro")


func _on_enemy_died(_source: Node, enemy: Node) -> void:
	if enemy is Boss:
		play("boss_death")
		return
	var archetype := int(EnemyScript.Archetype.CRAWLER)
	if enemy.has_method("get_archetype"):
		archetype = int(enemy.get_archetype())
	if archetype >= 0 and archetype < ENEMY_DEATH_SOUNDS.size():
		play(ENEMY_DEATH_SOUNDS[archetype])
	else:
		play("enemy_death")


func _on_boss_phase_changed(phase: int) -> void:
	play("boss_phase2")
	_boss_phase_two = phase >= 2
	if music != null and music.current_track in ["boss", "boss_phase2"]:
		_play_music("boss_phase2" if _boss_phase_two else "boss")


func _on_boss_ranged_telegraph(_target_cell: Vector2i) -> void:
	play("boss_energy")
	_duck_music_for_telegraph(Boss.BOSS_RANGED_TELEGRAPH_DURATION)


func _on_boss_ranged_fired(_projectiles: Array) -> void:
	play("boss_spread")


func _on_boss_slam_telegraph(_center_cell: Vector2i) -> void:
	play("boss_slam_warning")
	_duck_music_for_telegraph(0.7)


func _on_boss_slam_impacted(_center_cell: Vector2i, _hit_player: bool, _damage: int) -> void:
	play("boss_slam")


func _on_boss_charge_telegraph(_direction: Vector2i, _path: Array[Vector2i]) -> void:
	play("boss_charge_warning")
	_duck_music_for_telegraph(0.5)


func _on_boss_charge_started(_direction: Vector2i) -> void:
	play("boss_charge")


func _on_boss_summon_requested(_spawn_cells: Array[Vector2i], _seed_value: int) -> void:
	play("boss_summon")


func _on_boss_burst_telegraph(_gap_direction: Vector2i) -> void:
	play("boss_burst_warning")
	_duck_music_for_telegraph(1.0)


func _on_boss_burst_fired(_projectiles: Array) -> void:
	play("boss_burst")


func _duck_music_for_telegraph(duration: float) -> void:
	if music != null:
		music.duck_for(duration)


## Doors closing when a fight starts and opening when the room is cleared.
## Call again for every new run (Main builds a new RoomController each run).
func watch_rooms(room_controller: Object) -> void:
	_locked_rooms.clear()
	_disconnect_room_controller()
	_room_controller = room_controller
	if room_controller == null:
		_play_music("explore")
		return
	_room_locked_callback = _on_room_locked.bind(room_controller.get_instance_id())
	_room_cleared_callback = _on_room_cleared.bind(room_controller.get_instance_id())
	_room_entered_callback = _on_room_entered.bind(room_controller.get_instance_id())
	room_controller.room_locked.connect(_room_locked_callback)
	room_controller.room_cleared.connect(_room_cleared_callback)
	room_controller.room_entered.connect(_room_entered_callback)
	_play_music("explore")


func _disconnect_room_controller() -> void:
	if not is_instance_valid(_room_controller):
		_room_locked_callback = Callable()
		_room_cleared_callback = Callable()
		_room_entered_callback = Callable()
		return
	if _room_controller.has_signal("room_locked") \
			and not _room_locked_callback.is_null() \
			and _room_controller.room_locked.is_connected(_room_locked_callback):
		_room_controller.room_locked.disconnect(_room_locked_callback)
	if _room_controller.has_signal("room_cleared") \
			and not _room_cleared_callback.is_null() \
			and _room_controller.room_cleared.is_connected(_room_cleared_callback):
		_room_controller.room_cleared.disconnect(_room_cleared_callback)
	if _room_controller.has_signal("room_entered") \
			and not _room_entered_callback.is_null() \
			and _room_controller.room_entered.is_connected(_room_entered_callback):
		_room_controller.room_entered.disconnect(_room_entered_callback)
	_room_locked_callback = Callable()
	_room_cleared_callback = Callable()
	_room_entered_callback = Callable()


func watch_run(run_manager: Node) -> void:
	if run_manager.has_signal("run_started"):
		run_manager.run_started.connect(func(_s: int, _d: Dictionary) -> void: reset_run_state())
	if run_manager.has_signal("run_ended"):
		run_manager.run_ended.connect(_on_run_ended)




func _on_player_health_changed(current_hp: int, _max_hp: int) -> void:
	if _player_last_hp >= 0 and current_hp < _player_last_hp:
		play("player_hurt")
	_player_last_hp = current_hp


func _on_attack_resolved(_attacker: Node, target: Node, damage: int) -> void:
	if target == null or target == _player_node:
		return  # Player damage is played from health_changed (covers poison too).
	var alive := true
	if is_instance_valid(target) and target.has_method("is_alive"):
		alive = bool(target.is_alive())
	# A killing blow keeps its thump; the death cry plays over it.
	var is_heavy := not alive or damage >= HitstopControllerScript.HEAVY_HIT_DAMAGE_THRESHOLD
	play("hit_heavy" if is_heavy else "hit")
	if alive:
		return
	if is_instance_valid(target) and not _watched_actors.has(target.get_instance_id()):
		if target is Boss:
			play("boss_death")
		else:
			play("enemy_death")


func _on_room_locked(room_index: int, controller_id: int) -> void:
	if _room_controller == null or controller_id != _room_controller.get_instance_id():
		return
	_locked_rooms[room_index] = true
	play("door_close")


func _on_run_ended(won: bool, _reason: String) -> void:
	_play_music("")
	play("victory" if won else "defeat")


func _play_music(track: String) -> void:
	if music != null:
		music.play_track(track)


func _is_boss_room(room_index: int, room_controller: Object) -> bool:
	var types: Array = room_controller.room_types
	return room_index >= 0 and room_index < types.size() and types[room_index] == RoomTypes.Type.BOSS


func _is_shop_room(room_index: int, room_controller: Object) -> bool:
	var types: Array = room_controller.room_types
	return room_index >= 0 and room_index < types.size() and types[room_index] == RoomTypes.Type.SHOP


## Boss music while the boss room is not cleared yet; normal music elsewhere.
func _on_room_entered(room_index: int, controller_id: int) -> void:
	if _room_controller == null or controller_id != _room_controller.get_instance_id():
		return
	var fighting_boss: bool = _is_boss_room(room_index, _room_controller) \
		and _room_controller.get_state(room_index) != _room_controller.State.CLEARED
	if fighting_boss:
		_play_music("boss_phase2" if _boss_phase_two else "boss")
	elif _is_shop_room(room_index, _room_controller):
		_play_music("shop")
	else:
		_play_music("explore")


func _on_room_cleared(room_index: int, controller_id: int) -> void:
	if _room_controller == null or controller_id != _room_controller.get_instance_id():
		return
	if _is_boss_room(room_index, _room_controller):
		_play_music("explore")
	if not _locked_rooms.has(room_index):
		return
	_locked_rooms.erase(room_index)
	play("door_open")
