extends Label
## Top-right sound status line above the minimap (Coins moved to top-left Player HUD in Issue #87).

const PixelUIThemeScript := preload("res://scripts/ui/pixel_ui_theme.gd")


var _coins := 0
var _volume := 0.0
var _muted := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	offset_left = -220.0
	offset_right = -12.0
	offset_top = 18.0
	horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var shared_theme := PixelUIThemeScript.load_shared_theme()
	if shared_theme != null:
		theme = shared_theme
		theme_type_variation = &"PixelSubtleLabel"
	_refresh()


func setup(reward_manager: Node, sound_manager: Node) -> void:
	if reward_manager != null:
		_coins = reward_manager.coins
		reward_manager.coins_changed.connect(func(coins: int) -> void:
			_coins = coins
			_refresh())
	if sound_manager != null:
		_volume = sound_manager.volume
		_muted = sound_manager.muted
		sound_manager.volume_changed.connect(func(volume: float, muted: bool) -> void:
			_volume = volume
			_muted = muted
			_refresh())
	_refresh()


func get_coins() -> int:
	return _coins


func _refresh() -> void:
	text = "Sound: off (N)" if _muted else "Sound: %d%% (-/=, N)" % roundi(_volume * 100.0)
