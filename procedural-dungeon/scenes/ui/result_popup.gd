class_name ResultPopup
extends Control

signal replay_requested
signal retry_save_requested
signal new_run_requested

const SeedUtilsScript := preload(
	"res://scripts/generation/seed_utils.gd"
)

var _won := false
var _reason := ""
var _seed := 0
var _save_error := ""
var _discard_confirmation_pending := false


func _ready() -> void:
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.pressed.connect(_on_replay_pressed)

	var new_run_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	if new_run_button != null:
		new_run_button.pressed.connect(_on_new_run_pressed)

	_refresh_ui()
	visible = false


func setup(won: bool, reason: String, run_seed: int) -> void:
	_won = won
	_reason = reason
	_seed = run_seed
	_refresh_ui()


func show_result(won: bool, reason: String, run_seed: int) -> void:
	setup(won, reason, run_seed)
	visible = true


func hide_result() -> void:
	visible = false


func get_display_state() -> Dictionary:
	return {
		"won": _won,
		"outcome": "Victory" if _won else "Defeat",
		"reason": _reason,
		"seed": SeedUtilsScript.format_seed(_seed),
		"visible": visible,
	}


func set_error(error: String) -> void:
	var error_label := get_node_or_null("PanelContainer/VBoxContainer/ErrorLabel") as Label
	if error_label == null:
		return
	error_label.text = error
	error_label.visible = not error.is_empty()


func set_save_error(error: String) -> void:
	_save_error = error
	if _save_error.is_empty():
		_discard_confirmation_pending = false
	_refresh_save_state()


func _refresh_save_state() -> void:
	var save_retry_pending := not _save_error.is_empty()
	set_error("Discard this unsaved result?" if _discard_confirmation_pending else _save_error)
	var replay_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/ReplayButton") as Button
	if replay_button != null:
		replay_button.text = "Retry Save" if save_retry_pending else "Watch Replay"
	var new_run_button := get_node_or_null("PanelContainer/VBoxContainer/Buttons/NewRunButton") as Button
	if new_run_button != null:
		new_run_button.text = "Discard & New Run" if save_retry_pending else "New Run"
		if _discard_confirmation_pending:
			new_run_button.text = "Confirm Discard"


func _refresh_ui() -> void:
	var title_label := get_node_or_null("PanelContainer/VBoxContainer/TitleLabel") as Label
	if title_label != null:
		title_label.text = "Victory" if _won else "Defeat"

	var reason_label := get_node_or_null("PanelContainer/VBoxContainer/ReasonLabel") as Label
	if reason_label != null:
		reason_label.text = "Reason: %s" % _reason

	var seed_label := get_node_or_null("PanelContainer/VBoxContainer/SeedLabel") as Label
	if seed_label != null:
		seed_label.text = "Seed: %s" % SeedUtilsScript.format_seed(_seed)

	set_save_error("")


func _on_replay_pressed() -> void:
	if not _save_error.is_empty():
		_discard_confirmation_pending = false
		_refresh_save_state()
		retry_save_requested.emit()
	else:
		replay_requested.emit()


func _on_new_run_pressed() -> void:
	if not _save_error.is_empty():
		_discard_confirmation_pending = not _discard_confirmation_pending
		_refresh_save_state()
		if _discard_confirmation_pending:
			return
	new_run_requested.emit()
