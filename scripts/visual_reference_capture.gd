# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Renders the worked reference graphs through the installed Crimson editor.

const VIEWPORT_SIZE := Vector2i(1920, 1080)
const CROP_MARGIN := 32.0
const ROOT_TYPES: Dictionary[String, StringName] = {"typed-signal": &"Control"}

var _editor_window: Window


## Wait for the extension and the editor to register their resource editors.
func _enter_tree() -> void:
	_capture_references.call_deferred()


## Save each documented graph, render it, and leave its scene for runtime validation.
func _capture_references() -> void:
	await _settle()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_editor_window = EditorInterface.get_base_control().get_window()
	var screen_bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_editor_window.size = VIEWPORT_SIZE
	_editor_window.position = screen_bounds.position + (screen_bounds.size - _editor_window.size) / 2
	await _settle()
	if _editor_window.size.x < VIEWPORT_SIZE.x or _editor_window.size.y < VIEWPORT_SIZE.y:
		_fail("The reference capture requires a workspace of at least 1920 by 1080.")
		get_tree().quit(1)
		return
	var examples := {
		"branch-routes": _branch_graph(),
		"for-each": _loop_graph(),
		"dictionary-lookup": _dictionary_graph(),
		"typed-signal": _signal_graph(),
	}
	for file_name: String in examples:
		if not await _capture_example(file_name, examples[file_name]):
			get_tree().quit(1)
			return
	print("CRIMSON_REFERENCE_FIGURES_CAPTURED")
	get_tree().quit()


## The two access results share one decision and read the same instance value.
func _branch_graph() -> Dictionary:
	return {
		"version": 1,
		"variables": [{"id": 1, "name": &"has_access", "pin": _pin(TYPE_BOOL), "value": false}],
		"nodes": [
			_card(1, &"ready", Vector2(112, 232)),
			_card(2, &"get_variable", Vector2(112, 364), {"variable": 1}),
			_card(3, &"branch", Vector2(418, 232)),
			_print_card(4, Vector2(708, 156), "Hangar access granted"),
			_print_card(5, Vector2(708, 328), "Hangar access denied"),
		],
		"connections": [
			_wire(1, &"then", 3, &"in"),
			_wire(2, &"value", 3, &"condition"),
			_wire(3, &"true", 4, &"in"),
			_wire(3, &"false", 5, &"in"),
		],
	}


## Print each typed route checkpoint and one final status.
func _loop_graph() -> Dictionary:
	return {
		"version": 1,
		"variables": [{
			"id": 1, "name": &"checkpoints", "pin": _pin(TYPE_ARRAY, {"element": {"type": TYPE_STRING}}),
			"value": ["Hangar", "Operations", "Exit"],
		}],
		"nodes": [
			_card(1, &"ready", Vector2(112, 216)),
			_card(2, &"get_variable", Vector2(112, 362), {"variable": 1}),
			_card(3, &"foreach", Vector2(418, 216)),
			_print_card(4, Vector2(718, 156), ""),
			_print_card(5, Vector2(718, 342), "Route checked"),
		],
		"connections": [
			_wire(1, &"then", 3, &"in"),
			_wire(2, &"value", 3, &"array"),
			_wire(3, &"body", 4, &"in"),
			_wire(3, &"item", 4, &"message"),
			_wire(3, &"completed", 5, &"in"),
		],
	}


## Gate a call-sign lookup on its presence flag before consuming the result.
func _dictionary_graph() -> Dictionary:
	return {
		"version": 1,
		"variables": [{
			"id": 1, "name": &"radio_callsigns",
			"pin": _pin(TYPE_DICTIONARY, {"key": {"type": TYPE_STRING}, "value": {"type": TYPE_STRING}}),
			"value": {"pilot": "Falcon"},
		}],
		"nodes": [
			_card(1, &"ready", Vector2(112, 144)),
			_card(2, &"get_variable", Vector2(112, 316), {"variable": 1}),
			_card(3, &"get_dictionary_value", Vector2(382, 292)),
			_card(4, &"branch", Vector2(636, 144)),
			_print_card(5, Vector2(866, 220), ""),
			_print_card(6, Vector2(866, 380), "Unknown pilot"),
			_card(7, &"literal", Vector2(112, 398), {"pin": _pin(TYPE_STRING), "values": {&"value": "pilot"}}),
		],
		"connections": [
			_wire(1, &"then", 4, &"in"),
			_wire(2, &"value", 3, &"dictionary"),
			_wire(7, &"result", 3, &"key"),
			_wire(3, &"found", 4, &"condition"),
			_wire(4, &"true", 5, &"in"),
			_wire(3, &"value", 5, &"message"),
			_wire(4, &"false", 6, &"in"),
		],
	}


## Forward the slider's emitted float to the separate progress bar receiver.
func _signal_graph() -> Dictionary:
	return {
		"version": 1,
		"nodes": [
			_card(1, &"scene_node", Vector2(112, 250), {"class": &"HSlider", "source": ^"VBoxContainer/ShieldDial"}),
			_card(2, &"native_signal", Vector2(428, 208), {
				"class": &"Range", "signal": &"value_changed", "wired_target": true,
				"inputs": [{"id": &"arg_0", "label": "Value", "type": TYPE_FLOAT}],
			}),
			_card(3, &"scene_node", Vector2(428, 383), {"class": &"ProgressBar", "source": ^"VBoxContainer/ShieldMeter"}),
			_card(4, &"set_property", Vector2(783, 215), {"member": {
				"class": &"Range", "name": &"value", "inputs": [_pin(TYPE_FLOAT)],
			}}),
		],
		"connections": [
			_wire(1, &"node", 2, &"target"),
			_wire(2, &"then", 4, &"in"),
			_wire(2, &"arg_0", 4, &"value"),
			_wire(3, &"node", 4, &"target"),
		],
	}


## Author a typed value descriptor.
func _pin(value_kind: Variant.Type, details: Dictionary = {}) -> Dictionary:
	var pin := {"id": &"value", "label": "Value", "type": value_kind}
	pin.merge(details)
	return pin


## Author a saved graph node with its optional operation fields.
func _card(node_id: int, kind: StringName, location: Vector2, details: Dictionary = {}) -> Dictionary:
	var record := {"id": node_id, "kind": kind, "position": location}
	record.merge(details)
	return record


## Author the dedicated Debug Print card.
func _print_card(node_id: int, location: Vector2, message: String) -> Dictionary:
	return _card(node_id, &"print", location, {"message": message})


## Author a wire between stable pin names.
func _wire(source_id: int, output_pin: StringName, target_id: int, input_pin: StringName) -> Dictionary:
	return {"from": source_id, "from_pin": output_pin, "to": target_id, "to_pin": input_pin}


## Save and open the example, then fit the full rendered cards before cropping.
func _capture_example(file_name: String, definition: Dictionary) -> bool:
	var graph_script := ClassDB.instantiate(&"VisualScript") as Script
	if graph_script == null:
		return _fail("The installed addon does not register VisualScript.")
	graph_script.call(&"set_graph_base", ROOT_TYPES.get(file_name, &"Node"))
	graph_script.call(&"set_graph", definition)
	var script_path := "res://%s.crimsonscript" % file_name
	if ResourceSaver.save(graph_script, script_path) != OK:
		return _fail("Cannot save %s." % file_name)
	graph_script.take_over_path(script_path)
	if not _save_scene(file_name, graph_script):
		return false
	EditorInterface.edit_script(graph_script, -1, 0, true)
	await _settle()
	var workspace := _editor_window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	var canvas := workspace.find_child("GraphCanvas", true, false) as GraphEdit if workspace != null else null
	if canvas == null or not canvas.is_visible_in_tree():
		return _fail("Cannot open the live graph for %s." % file_name)
	canvas.scroll_offset = Vector2.ZERO
	await _settle()
	var bounds := _card_bounds(canvas, definition.nodes, file_name)
	if not bounds.has_area():
		return false
	var canvas_bounds := canvas.get_global_rect()
	if not canvas_bounds.encloses(bounds.grow(CROP_MARGIN)):
		var occupied := bounds.end - canvas_bounds.position
		var available := canvas_bounds.size - Vector2.ONE * CROP_MARGIN
		var factor := minf(available.x / occupied.x, available.y / occupied.y)
		canvas.zoom *= minf(factor * 0.98, 0.94)
		canvas.scroll_offset = Vector2.ZERO
		await _settle()
		bounds = _card_bounds(canvas, definition.nodes, file_name)
	if not bounds.has_area() or not canvas.get_global_rect().encloses(bounds.grow(CROP_MARGIN)):
		return _fail("Cannot fit all cards in the canvas for %s." % file_name)
	await _settle()
	RenderingServer.force_draw()
	var snapshot := _editor_window.get_texture().get_image()
	var pixel_bounds := Rect2i(_editor_window.get_final_transform() * bounds.grow(CROP_MARGIN))
	if snapshot == null or not Rect2i(Vector2i.ZERO, snapshot.get_size()).encloses(pixel_bounds):
		return _fail("Cannot capture the full graph region for %s." % file_name)
	var file_path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join("%s.png" % file_name)
	if snapshot.get_region(pixel_bounds).save_png(file_path) != OK:
		return _fail("Cannot write %s." % file_name)
	print("Captured ", file_name)
	return true


## Read the live widget rectangles so columns and overflow cannot clip the crop.
func _card_bounds(canvas: GraphEdit, records: Array, file_name: String) -> Rect2:
	var bounds := Rect2()
	for record: Dictionary in records:
		var widget := canvas.get_node_or_null(NodePath("GraphNode_%d" % record.id)) as GraphNode
		if widget == null or not widget.is_visible_in_tree() or not widget.get_global_rect().has_area():
			_fail("Missing visible card %s in %s." % [record.id, file_name])
			return Rect2()
		var rect := widget.get_global_rect()
		bounds = bounds.merge(rect) if bounds.has_area() else rect
	return bounds


## Pack the same scene hierarchy that readers build for the signal example.
func _save_scene(file_name: String, graph_script: Script) -> bool:
	var root_node: Node = Node.new()
	root_node.name = file_name.replace("-", "_").to_pascal_case()
	if file_name == "typed-signal":
		root_node.free()
		root_node = Control.new()
		root_node.name = &"ShieldCalibration"
		var controls := VBoxContainer.new()
		controls.name = &"VBoxContainer"
		root_node.add_child(controls)
		controls.owner = root_node
		var slider := HSlider.new()
		slider.name = &"ShieldDial"
		controls.add_child(slider)
		slider.owner = root_node
		var meter := ProgressBar.new()
		meter.name = &"ShieldMeter"
		controls.add_child(meter)
		meter.owner = root_node
	root_node.set_script(graph_script)
	var scene := PackedScene.new()
	var packed := scene.pack(root_node)
	root_node.free()
	if packed != OK or ResourceSaver.save(scene, "res://%s.tscn" % file_name) != OK:
		return _fail("Cannot save the runtime scene for %s." % file_name)
	return true


## Allow canvas layout and wire routing to settle before measuring.
func _settle() -> void:
	for frame_index in range(6):
		await get_tree().process_frame


## Publish a useful diagnostic to the capture driver.
func _fail(message: String) -> bool:
	push_error("Visual Script reference capture failed. " + message)
	return false
