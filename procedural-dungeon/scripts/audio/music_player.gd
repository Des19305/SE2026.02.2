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

## Track now playing or fading in; "" when the music is off.
var current_track := ""
var volume := 0.8
var muted := false

var _players: Array[AudioStreamPlayer] = []
## Loudness of each player, 0..1, moving toward _targets.
var _weights: Array[float] = [0.0, 0.0]
var _targets: Array[float] = [0.0, 0.0]
var _active := 0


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
	if track != "" and not _players.is_empty():
		_active = 1 - _active
		var audio_player := _players[_active]
		audio_player.stream = MusicLibrary.load_stream(track)
		audio_player.play()
		audio_player.stream_paused = muted
		_targets[_active] = 1.0
	track_changed.emit(track)
	_apply_volume()
	return true


func stop() -> void:
	play_track("")


func set_volume(new_volume: float, new_muted: bool) -> void:
	volume = clampf(new_volume, 0.0, 1.0)
	muted = new_muted
	_apply_volume()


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
	if not is_fading():
		return
	var step := delta / CROSSFADE_SECONDS
	for i in _players.size():
		_weights[i] = move_toward(_weights[i], _targets[i], step)
		if _weights[i] == 0.0 and _targets[i] == 0.0:
			_players[i].stop()
			_players[i].stream = null
	_apply_volume()


func _apply_volume() -> void:
	for i in _players.size():
		var level := volume * MUSIC_GAIN * _weights[i]
		_players[i].volume_db = linear_to_db(level) if level > 0.0 else -80.0
		_players[i].stream_paused = muted
