extends SceneTree
## Child process of test_music.gd: quits while the menu's music loops are still
## in the background, like a player who closes the game from the menu.

const MusicLibrary := preload("res://scripts/audio/music_library.gd")


func _initialize() -> void:
	MusicLibrary.prepare_all()
	quit()
