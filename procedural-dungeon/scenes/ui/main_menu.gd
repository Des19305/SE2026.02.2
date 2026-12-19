extends Control
class_name MainMenu

const SeedUtils := preload("res://scripts/generation/seed_utils.gd")
const SoundManagerScript := preload("res://scripts/audio/sound_manager.gd")
const SettingsUIScript := preload("res://scenes/ui/settings_ui.gd")
const UISoundControllerScript := preload("res://scripts/ui/ui_sound_controller.gd")
const ScreenTransitionScript := preload("res://scripts/ui/screen_transition.gd")

@onready var seed_input: LineEdit = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/SeedInput
@onready var error_label: Label = $Background/CenterPanel/MarginContainer/VBoxContainer/SeedSection/ErrorLabel

var sound_manager: Node = null


func _ready() -> void:
	error_label.text = ""
	seed_input.text_changed.connect(_on_seed_text_changed)
	seed_input.text_submitted.connect(_on_seed_text_submitted)

	sound_manager = SoundManagerScript.new()
	add_child(sound_manager)
	if DisplayServer.get_name() != "headless":
		sound_manager.set_ui_sound_enabled(SettingsUIScript.read_persisted_ui_sound_enabled())
	UISoundControllerScript.bind_root(self, sound_manager)


func validate_and_queue_seed() -> bool:
	var text := seed_input.text
	error_label.text = ""

	if text.strip_edges().is_empty():
		Main.queue_start_seed(Main.RANDOM_SEED)
		return true

	var parsed: Dictionary = SeedUtils.parse_seed(text)
	if not bool(parsed["ok"]):
		error_label.text = str(parsed["error"])
		return false

	Main.queue_start_seed(int(parsed["seed"]))
	return true


func _on_start_pressed() -> void:
	if not validate_and_queue_seed():
		return

	var change_error: Error = ScreenTransitionScript.change_scene_with_fade(
		get_tree(),
		"res://main.tscn"
	)
	if change_error != OK:
		Main.take_queued_start_seed()
		error_label.text = "Không thể mở màn chơi."


func _on_quit_pressed() -> void:
	get_tree().quit()


func _on_seed_text_changed(_text: String) -> void:
	if not error_label.text.is_empty():
		error_label.text = ""


func _on_seed_text_submitted(_text: String) -> void:
	_on_start_pressed()
