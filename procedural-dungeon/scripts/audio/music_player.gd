extends Node
## Plays the background music loops and crossfades between them (Issue #69).
##
## SoundManager owns one MusicPlayer, picks the track (normal rooms or boss)
## and forwards its volume and mute, so the N / - / = keys cover music too.
## Output only: nothing here reads or changes gameplay state.

const MusicLibrary := preload("res://scripts/audio/music_library.gd")

signal track_changed(track: String)

const CROSSFADE_SECONDS := 1.5
## Music sits under the sound effects: this share of the shared volume.
const MUSIC_GAIN := 0.45
const TELEGRAPH_DUCK_GAIN := 0.22

## Track now playing or fading in; "" when the music is off.
var current_track := ""
var volume := 0.8
var muted := false

var _players: Array[AudioStreamPlayer] = []
## Loudness of each player, 0..1, moving toward _targets.
var _weights: Array[float] = [0.0, 0.0]
var _targets: Array[float] = [0.0, 0.0]
var _active := 0
var _duck_remaining := 0.0
var _duck_gain := 1.0
## The current track is still being built; it starts once it is ready.
var _waiting_for_stream := false


func _ready() -> void:
	for i in 2:
		var audio_player := AudioStreamPlayer.new()
		audio_player.name = "Music%d" % i
		add_child(audio_player)
		_players.append(audio_player)
	_apply_volume()


## Crossfades to [param track] (one of MusicLibrary.TRACKS, or "" to fade the
## music out). Returns false for an unknown name. Asking for the track that is
## already playing does nothing, so it never restarts.
func play_track(track: String) -> bool:
	if track != "" and not MusicLibrary.TRACKS.has(track):
		return false
	if track == current_track:
		return true
	current_track = track
	_targets[_active] = 0.0
	_waiting_for_stream = track != "" and MusicLibrary.is_preparing(track)
	if track != "" and not _waiting_for_stream:
		_start_current_track()
	track_changed.emit(track)
	_apply_volume()
	return true


func _start_current_track() -> void:
	if _players.is_empty():
		return
	_active = 1 - _active
	var audio_player := _players[_active]
	_weights[_active] = 0.0
	audio_player.stream = MusicLibrary.load_stream(current_track)
	audio_player.play()
	audio_player.stream_paused = muted
	_targets[_active] = 1.0


func stop() -> void:
	play_track("")


func set_volume(new_volume: float, new_muted: bool) -> void:
	volume = clampf(new_volume, 0.0, 1.0)
	muted = new_muted
	_apply_volume()


func duck_for(duration: float) -> void:
	_duck_remaining = maxf(_duck_remaining, maxf(duration, 0.0))


## Loudness (0..1) of the player that holds [param track], for tests.
func get_weight(track: String) -> float:
	for i in _players.size():
		var stream := _players[i].stream
		if stream != null and stream == MusicLibrary.load_stream(track):
			return _weights[i]
	return 0.0


func is_fading() -> bool:
	return _weights[0] != _targets[0] or _weights[1] != _targets[1]


func _process(delta: float) -> void:
	if _waiting_for_stream and not MusicLibrary.is_preparing(current_track):
		_waiting_for_stream = false
		_start_current_track()
	var was_ducked := _duck_gain < 0.999
	_duck_remaining = maxf(_duck_remaining - delta, 0.0)
	var duck_target := TELEGRAPH_DUCK_GAIN if _duck_remaining > 0.0 else 1.0
	_duck_gain = move_toward(_duck_gain, duck_target, delta * (8.0 if duck_target < _duck_gain else 2.0))
	var duck_changed := was_ducked or _duck_gain < 0.999
	if not is_fading() and not duck_changed:
		return
	var step := delta / CROSSFADE_SECONDS
	for i in _players.size():
		if is_fading():
			_weights[i] = move_toward(_weights[i], _targets[i], step)
			if _weights[i] == 0.0 and _targets[i] == 0.0:
				_players[i].stop()
				_players[i].stream = null
	_apply_volume()


func _apply_volume() -> void:
	for i in _players.size():
		var level := volume * MUSIC_GAIN * _weights[i] * _duck_gain
		_players[i].volume_db = linear_to_db(level) if level > 0.0 else -80.0
		_players[i].stream_paused = muted
