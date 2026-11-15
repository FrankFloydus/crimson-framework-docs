# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Renders native Crimson editor cards in temporary projects for the node reference.

const VIEWPORT_SIZE := Vector2i(1920, 1080)
const CROP_MARGIN := 24.0
const EXAMPLES := preload("res://addons/node_capture/examples.gd")

var _editor_window: Window


## Wait for native extension registration and filesystem startup before capturing.
func _enter_tree() -> void:
	_capture_nodes.call_deferred()


## Render each saved example and count its generated figures for the Python driver.
func _capture_nodes() -> void:
	await _settle()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_editor_window = EditorInterface.get_base_control().get_window()
	var screen_bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_editor_window.size = VIEWPORT_SIZE.min(screen_bounds.size - Vector2i(48, 96))
	_editor_window.position = screen_bounds.position + (screen_bounds.size - _editor_window.size) / 2
	var provider: RefCounted = EXAMPLES.new()
	if provider.has_method(&"prepare") and not provider.call(&"prepare"):
		_fail("The example provider could not prepare its resources.")
		get_tree().quit(1)
		return
	var examples: Dictionary = provider.call(&"examples")
	for slug: String in examples:
		if not await _capture_example(slug, examples[slug]):
			get_tree().quit(1)
			return
	print("CRIMSON_NODE_CARDS_CAPTURED ", examples.size())
	get_tree().quit()


## Render the specified cards and reject a capture if any card or its margin is clipped.
func _capture_example(slug: String, definition: Dictionary) -> bool:
	var document := definition.duplicate(true)
	var capture_ids: Array = document.get("capture_ids", [])
	if capture_ids.is_empty():
		for record: Dictionary in document.nodes:
			capture_ids.append(record.id)
	var expected_titles: Dictionary = document.get("titles", {})
	var owner_type: StringName = document.get("base", &"Node")
	var output_socket: int = document.get("output_socket", -1)
	for capture_key: String in ["capture_ids", "titles", "base", "output_socket"]:
		document.erase(capture_key)
	document["version"] = 1
	document["connections"] = document.get("connections", [])
	var graph_script := ClassDB.instantiate(&"VisualScript") as Script
	if graph_script == null:
		return _fail("The installed addon does not register VisualScript.")
	graph_script.call(&"set_graph_base", owner_type)
	graph_script.call(&"set_graph", document)
	var graph_path := "res://%s.crimsonscript" % slug
	if ResourceSaver.save(graph_script, graph_path) != OK:
		return _fail("Cannot save %s." % slug)
	graph_script.take_over_path(graph_path)
	EditorInterface.edit_script(graph_script, -1, 0, true)
	await _settle()
	var workspace := _editor_window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	var canvas := workspace.find_child("GraphCanvas", true, false) as GraphEdit if workspace != null else null
	if canvas == null or not canvas.is_visible_in_tree():
		return _fail("Cannot see the graph for %s." % slug)
	canvas.zoom = 1.0
	canvas.scroll_offset = Vector2.ZERO
	await _settle()
	var bounds := _card_bounds(canvas, capture_ids, expected_titles, slug).grow(CROP_MARGIN)
	if bounds.size.x <= 2.0 * CROP_MARGIN or not canvas.get_global_rect().encloses(bounds):
		return _fail("The full crop for %s does not fit the graph canvas." % slug)
	if output_socket >= 0:
		var card := canvas.get_node_or_null(NodePath("GraphNode_%d" % capture_ids[0])) as GraphNode
		if card == null or output_socket >= card.get_output_port_count():
			return _fail("Socket %d is missing from %s." % [output_socket, slug])
		var position := card.get_global_transform() * card.get_output_port_position(output_socket)
		var margin := Vector2(16, 11)
		bounds = Rect2(position - margin, margin * 2)
	RenderingServer.force_draw()
	var snapshot := _editor_window.get_texture().get_image()
	var pixel_bounds := Rect2i(_editor_window.get_final_transform() * bounds)
	if snapshot == null or not Rect2i(Vector2i.ZERO, snapshot.get_size()).encloses(pixel_bounds):
		return _fail("The full crop for %s does not fit the editor viewport." % slug)
	var file_path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join("%s.png" % slug)
	if snapshot.get_region(pixel_bounds).save_png(file_path) != OK:
		return _fail("Cannot write %s." % file_path)
	print("Captured ", slug)
	return true


## Use post-layout widget geometry rather than guessing card sizes from their inputs.
func _card_bounds(canvas: GraphEdit, capture_ids: Array, expected_titles: Dictionary, slug: String) -> Rect2:
	var bounds := Rect2()
	for node_id: int in capture_ids:
		var card := canvas.get_node_or_null(NodePath("GraphNode_%d" % node_id)) as GraphNode
		if card == null or not card.is_visible_in_tree():
			_fail("Cannot see card %d in %s." % [node_id, slug])
			return Rect2()
		if expected_titles.has(node_id) and card.title != expected_titles[node_id]:
			_fail("Card %d in %s is titled %s, expected %s." % [node_id, slug, card.title, expected_titles[node_id]])
			return Rect2()
		var card_bounds := card.get_global_rect()
		bounds = bounds.merge(card_bounds) if bounds.has_area() else card_bounds
	return bounds


## Allow deferred layout and graph rebuilds to settle before reading geometry.
func _settle() -> void:
	for frame_index in range(6):
		await get_tree().process_frame


## Return a failing state and forward a specific capture diagnostic.
func _fail(message: String) -> bool:
	push_error("Visual Script node capture failed. " + message)
	return false
