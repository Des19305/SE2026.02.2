class_name UIPanelStack
extends RefCounted
## Centralized single-visible-panel navigation stack.
## Ensures at most one primary interactive panel is visible at a time:
## opening a new panel suspends & hides the current panel on the stack,
## and closing it pops & restores the previous panel with its state intact.

var _active_panel: Control = null
var _suspended_stack: Array[Control] = []


func set_root_panel(panel: Control) -> void:
	_suspended_stack.clear()
	_active_panel = panel
	if is_instance_valid(_active_panel):
		_active_panel.visible = true


func push_panel(panel: Control) -> bool:
	if not is_instance_valid(panel):
		return false
	if _active_panel == panel:
		return false
	# Prevent duplicate stack entries if panel is already suspended.
	var existing_idx := _suspended_stack.find(panel)
	if existing_idx >= 0:
		_suspended_stack.remove_at(existing_idx)
	if is_instance_valid(_active_panel):
		_active_panel.visible = false
		_suspended_stack.append(_active_panel)
	_active_panel = panel
	_active_panel.visible = true
	return true


func pop_panel() -> Control:
	if is_instance_valid(_active_panel):
		_active_panel.visible = false
	_active_panel = null
	while not _suspended_stack.is_empty():
		var prev: Control = _suspended_stack.pop_back()
		if is_instance_valid(prev):
			_active_panel = prev
			_active_panel.visible = true
			return _active_panel
	return null


func get_active_panel() -> Control:
	return _active_panel if is_instance_valid(_active_panel) else null


func is_panel_active(panel: Control) -> bool:
	return is_instance_valid(panel) and _active_panel == panel


func get_stack_depth() -> int:
	return _suspended_stack.size()


func clear() -> void:
	_suspended_stack.clear()
	_active_panel = null
