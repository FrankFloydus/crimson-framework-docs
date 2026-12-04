# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends "res://tests/visual_scripting/editor_debugger.gd"
## Captures a real paused invocation during the existing debugger regression.

const CAPTURE_SIZE := Vector2i(1920, 1080)


## Widen the editor before the verified breakpoint and stepping sequence begins.
func _verify() -> void:
	var editor_window := EditorInterface.get_base_control().get_window()
	var screen_bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	editor_window.size = CAPTURE_SIZE.min(screen_bounds.size - Vector2i(48, 96))
	editor_window.position = screen_bounds.position + (screen_bounds.size - editor_window.size) / 2
	await super._verify()


## Take the screenshot after the fixture has verified the sum, local, and watch.
func _advance(control_name: String, node_id: int) -> bool:
	if control_name == STEP_OUT and node_id == AFTER_FUNCTION:
		if not await _capture_assignment_pause():
			return false
	return await super._advance(control_name, node_id)


## Show the real paused setter and the values supplied by Godot's editor debugger.
func _capture_assignment_pause() -> bool:
	var vertical_split := _workspace.find_child("VisualScriptRightSplit", true, false) as VSplitContainer
	var horizontal_split := vertical_split.get_parent() as HSplitContainer if vertical_split != null else null
	var inspection_split := _debug_panel.get_parent() as VSplitContainer
	if not _require(horizontal_split != null and inspection_split != null and _paused_at(FUNCTION_ASSIGN),
		"The capture shows the live function assignment pause."):
		return false
	var assignment_card := _card(FUNCTION_ASSIGN)
	_canvas.set_selected(null)
	_canvas.node_deselected.emit(assignment_card)
	hide_bottom_panel()
	horizontal_split.split_offset = -184
	vertical_split.split_offset = -200
	inspection_split.split_offset = -160
	_debug_panel.size_flags_stretch_ratio = 1.8
	for section: TreeItem in _values.get_root().get_children():
		section.collapsed = section.get_text(0) == "Instance Variables"
	_canvas.scroll_offset = Vector2(-32, -168)
	for frame_index in range(6):
		await get_tree().process_frame
	RenderingServer.force_draw()
	var editor_window := _workspace.get_window()
	var capture := editor_window.get_texture().get_image()
	var bounds := Rect2i(editor_window.get_final_transform() * _workspace.get_global_rect())
	if not _require(capture != null and Rect2i(Vector2i.ZERO, capture.get_size()).encloses(bounds),
		"Read all of the rendered debugger workspace."):
		return false
	var output_path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join("paused-graph.png")
	if not _require(capture.get_region(bounds).save_png(output_path) == OK, "Save the live debugger screenshot."):
		return false
	_canvas.set_selected(assignment_card)
	print("Captured paused-graph")
	return true
