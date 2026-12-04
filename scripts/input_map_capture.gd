# Copyright Francesco Di Blasi 2026 - All Rights Reserved

@tool
extends EditorPlugin
## Capture the installed editor with the addon's starter map open.

const STARTER: String = "res://addons/crimson-framework/input/fps.tres"


func _enter_tree() -> void:
	_capture.call_deferred()


func _capture() -> void:
	await _frames(5)
	var starter := load(STARTER) as InputActionMap
	if starter == null:
		_fail("The installed FPS starter map could not be opened.")
		return
	EditorInterface.inspect_object(starter)
	await _frames(5)
	var open := _button(EditorInterface.get_inspector(), "Edit Input Map")
	if open == null:
		_fail("The map Inspector did not expose Edit Input Map.")
		return
	open.pressed.emit()
	await _frames(5)
	var editor := get_tree().root.find_child("CrimsonInputMap", true, false) as Window
	if editor == null or not editor.visible:
		_fail("The native Input Map editor did not open.")
		return
	editor.size = Vector2i(1320, 540)
	await _frames(5)
	var bindings := editor.find_child("ActionBindingTree", true, false)
	var forward := _button(bindings, OS.get_keycode_string(KEY_W))
	if forward == null:
		_fail("Find the authored W binding.")
		return
	for candidate: Node in forward.get_parent().get_children():
		var button := candidate as Button
		if button != null and button.tooltip_text.begins_with("Listen for input."):
			button.pressed.emit()
			button.pressed.emit()
			break
	await _frames(6)
	var modifiers := editor.find_child("BindingModifiers", true, false)
	var add_modifier := _button(modifiers, "Add modifier")
	if add_modifier == null or not add_modifier.is_visible_in_tree():
		_fail("Selecting W must show the modifier controls.")
		return
	RenderingServer.force_draw()
	var image := editor.get_texture().get_image()
	var bounds := Rect2(Vector2.ZERO, Vector2(editor.size))
	if image.is_empty() or not bounds.encloses(add_modifier.get_global_rect()):
		_fail("The full Input Map editor must fit inside the captured viewport.")
		return
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join("input-map.png")
	if image.save_png(path) != OK:
		_fail("Could not write the input map figure.")
		return
	editor.hide()
	print("CRIMSON_INPUT_MAP_CAPTURED")
	get_tree().quit()


func _button(group: Node, caption: String) -> Button:
	if group == null:
		return null
	for candidate: Button in group.find_children("*", "Button", true, false):
		if candidate.text == caption:
			return candidate
	return null


func _frames(count: int) -> void:
	for frame_index in count:
		await get_tree().process_frame


func _fail(message: String) -> void:
	push_error(message)
	get_tree().quit(1)
