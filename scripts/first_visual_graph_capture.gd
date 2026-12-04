# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Saves and plays the documented graphs in a stock Godot editor.

const MESSAGE_FIELD := "Graph ready"
const MESSAGE_WIRE := "Graph ready from a wire"
const WORKSPACE_SIZE := Vector2i(1920, 1080)
const GAME_LOG := "user://first-graph.log"

var _editor_window: Window
var _canvas: GraphEdit
var _scene_path: String


func _enter_tree() -> void:
	_capture_tutorial.call_deferred()


func _capture_tutorial() -> void:
	await _frames(4)
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_editor_window = EditorInterface.get_base_control().get_window()
	_editor_window.size = WORKSPACE_SIZE
	if not await _save_and_open("first_graph", false):
		return
	if not await _capture_cards("ready-action", [1, 2]):
		return
	var output_dock := _editor_window.find_child("Output", true, false) as Control
	if not await _play_and_check_output(output_dock, MESSAGE_FIELD):
		return
	hide_bottom_panel()
	if not await _save_and_open("first_graph_value", true):
		return
	if not await _capture_cards("message-wire", [1, 2, 3]):
		return
	if not await _play_and_check_output(output_dock, MESSAGE_WIRE):
		return
	var output_bounds := output_dock.get_global_rect().grow_individual(5, 5, 5, 29)
	if not _capture("output-dock", output_bounds):
		return
	print("CRIMSON_FIRST_GRAPH_CAPTURE_PASSED")
	get_tree().quit()


func _save_and_open(asset_name: String, use_literal: bool) -> bool:
	var graph_asset := ClassDB.instantiate(&"VisualScript") as Script
	if not _require(graph_asset != null, "The installed VisualScript class is available."):
		return false
	var definition := {
		"version": 1,
		"nodes": [
			{"id": 1, "kind": &"ready", "position": Vector2(132, 104)},
			{"id": 2, "kind": &"print", "message": MESSAGE_FIELD, "position": Vector2(530 if use_literal else 425, 104)},
		],
		"connections": [{"from": 1, "from_pin": &"then", "to": 2, "to_pin": &"in"}],
	}
	if use_literal:
		definition.nodes.append({
			"id": 3, "kind": &"literal", "position": Vector2(132, 244),
			"pin": {"id": &"value", "title": "Value", "type": TYPE_STRING},
			"values": {&"value": MESSAGE_WIRE},
		})
		definition.connections.append({"from": 3, "from_pin": &"result", "to": 2, "to_pin": &"message"})
	graph_asset.call(&"set_graph_base", &"Node")
	graph_asset.call(&"set_graph", definition)
	var graph_path := "res://%s.crimsonscript" % asset_name
	if not _require(ResourceSaver.save(graph_asset, graph_path) == OK, "Save the graph."):
		return false
	graph_asset.take_over_path(graph_path)

	var scene_root := Node.new()
	scene_root.name = &"FirstGraph"
	scene_root.set_script(graph_asset)
	var packed := PackedScene.new()
	var packed_ok := packed.pack(scene_root) == OK
	scene_root.free()
	_scene_path = "res://%s.tscn" % asset_name
	if not _require(packed_ok and ResourceSaver.save(packed, _scene_path) == OK, "Save the attached scene."):
		return false

	EditorInterface.get_resource_filesystem().scan()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	EditorInterface.open_scene_from_path(_scene_path)
	EditorInterface.edit_script(graph_asset, -1, 0, true)
	await _frames(8)
	_canvas = _editor_window.find_child("GraphCanvas", true, false) as GraphEdit
	if not _require(_canvas != null and _canvas.is_visible_in_tree(), "The graph canvas is visible."):
		return false
	_canvas.scroll_offset = Vector2.ZERO
	await _frames(4)
	return true


func _capture_cards(figure: String, node_ids: Array[int]) -> bool:
	var bounds := Rect2()
	for node_id: int in node_ids:
		var card := _canvas.get_node_or_null(NodePath("GraphNode_%d" % node_id)) as GraphNode
		if not _require(card != null and card.is_visible_in_tree(), "Find the visible card for %s." % figure):
			return false
		bounds = bounds.merge(card.get_global_rect()) if bounds.has_area() else card.get_global_rect()
	bounds = bounds.grow(28)
	return _require(_canvas.get_global_rect().encloses(bounds), "All cards and their margins fit in the canvas.") and _capture(figure, bounds)


func _play_and_check_output(dock: Control, expected: String) -> bool:
	var log: RichTextLabel
	if dock != null:
		for item: Node in dock.find_children("*", "RichTextLabel", true, false):
			log = item as RichTextLabel
			break
	if not _require(log != null, "Locate the stock Godot Output log."):
		return false
	EditorInterface.play_custom_scene(_scene_path)
	for _frame_index: int in range(420):
		await get_tree().process_frame
		var lines := log.get_parsed_text().replace("\r", "").split("\n", false)
		if lines.count(expected) == 1 and not EditorInterface.is_playing_scene():
			await _frames(5)
			return _require(dock.is_visible_in_tree(), "The Output dock is visible after the scene runs.")
	var game_output := FileAccess.get_file_as_string(GAME_LOG) if FileAccess.file_exists(GAME_LOG) else "Missing game log."
	return _require(false, "Expected one '%s' in Godot Output. Output: %s\nGame log: %s\nScene: %s" % [
		expected, log.get_parsed_text(), game_output, FileAccess.get_file_as_string(_scene_path),
	])


func _capture(file_name: String, crop: Rect2 = Rect2()) -> bool:
	RenderingServer.force_draw()
	var image := _editor_window.get_texture().get_image()
	if not _require(image != null and image.get_width() >= WORKSPACE_SIZE.x and image.get_height() >= WORKSPACE_SIZE.y,
		"Read the full-size rendered editor viewport (%s)." % (_editor_window.size)):
		return false
	if crop.has_area():
		var pixels := Rect2i(_editor_window.get_final_transform() * crop)
		if not _require(Rect2i(Vector2i.ZERO, image.get_size()).encloses(pixels), "The screenshot region fits inside the rendered image."):
			return false
		image = image.get_region(pixels)
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	return _require(image.save_png(path) == OK, "Save %s." % path)


func _frames(count: int) -> void:
	for _frame_index: int in range(count):
		await get_tree().process_frame


func _require(condition: bool, message: String) -> bool:
	if not condition:
		push_error("First graph capture failed. " + message)
		get_tree().quit(1)
	return condition
