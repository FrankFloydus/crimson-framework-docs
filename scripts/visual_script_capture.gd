# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Captures the real Crimson editor with a disposable supply-pickup graph.

const SCENE_PATH: String = "res://supply_pickup.tscn"
const SCRIPT_PATH: String = "res://supply_pickup.crimsonscript"
const MESSAGE: String = "Supply pickup ready"
const DESCRIPTION: String = "Message printed when the pickup enters the scene."
const WORKSPACE_SIZE := Vector2i(2240, 1260)
const MIN_WORKSPACE_SIZE := Vector2i(1920, 1080)
const SOURCE: String = "#@input\nvar amount: int = 5\n#@output\nvar message: String\n\nmessage = \"Supplies: %d\" % amount"

var _editor_window: Window
var _workspace: Control
var _canvas: GraphEdit


## Run after both plugins register their editor controls.
func _enter_tree() -> void:
	_capture_guide.call_deferred()


## Build the tutorial scene and open the guide's authoring views.
func _capture_guide() -> void:
	await _frames(3)
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_editor_window = EditorInterface.get_base_control().get_window()
	var bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_editor_window.size = WORKSPACE_SIZE.min(bounds.size - Vector2i(48, 96)).max(MIN_WORKSPACE_SIZE)
	_editor_window.position = bounds.position + (bounds.size - _editor_window.size) / 2
	await _frames(3)
	if not _require(_editor_window.size.x >= MIN_WORKSPACE_SIZE.x and _editor_window.size.y >= MIN_WORKSPACE_SIZE.y,
		"Use at least a 1920 by 1080 workspace for the full editor capture"):
		return
	var definition := {
		"version": 1,
		"nodes": [
			{"id": 1, "kind": &"ready", "position": Vector2(110, 148)},
			{"id": 2, "kind": &"print", "message": MESSAGE, "position": Vector2(414, 148)},
		],
		"connections": [{"from": 1, "from_pin": &"then", "to": 2, "to_pin": &"in"}],
	}
	var first_graph := _save_graph(definition, "res://first_graph.crimsonscript")
	if first_graph == null:
		return
	EditorInterface.edit_script(first_graph, -1, 0, true)
	await _frames(5)
	_workspace = _editor_window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	if not _require(_workspace != null and _workspace.is_visible_in_tree(), "Open Crimson's docked Visual Script screen"):
		return
	_canvas = _workspace.find_child("GraphCanvas", true, false) as GraphEdit
	if not _require(_canvas != null, "Locate the live graph canvas"):
		return
	_canvas.scroll_offset = Vector2.ZERO
	if not await _capture_first_graph():
		return

	var overview := definition.duplicate(true)
	overview.variables = [
		{
			"id": 1, "name": &"pickup_message", "exported": true,
			"description": DESCRIPTION, "inspector": {"group": "Pickup"},
			"pin": {"id": &"value", "type": TYPE_STRING}, "value": MESSAGE,
		},
	]
	overview.nodes.append({"id": 3, "kind": &"get_variable", "scope": &"instance", "variable": 1, "position": Vector2(110, 320)})
	overview.connections.append({"from": 3, "from_pin": &"value", "to": 2, "to_pin": &"message"})
	var graph_asset := _save_graph(overview, SCRIPT_PATH)
	if graph_asset == null or not _save_scene(graph_asset):
		return
	EditorInterface.open_scene_from_path(SCENE_PATH)
	EditorInterface.edit_script(graph_asset, -1, 0, true)
	EditorInterface.inspect_object(EditorInterface.get_edited_scene_root())
	await _frames(4)
	if not await _widen_inspector():
		return
	_canvas.scroll_offset = Vector2.ZERO
	var right_split := _workspace.find_child("VisualScriptRightSplit", true, false) as VSplitContainer
	var workspace_split := right_split.get_parent() as HSplitContainer if right_split != null else null
	if not _require(workspace_split != null, "Find the resizable canvas and sidebar split"):
		return
	workspace_split.split_offset = -170
	if not _select_message_declaration():
		return
	var details := _workspace.find_child("VisualScriptDetailsFrame", true, false) as Control
	if not _require(details != null and details.is_visible_in_tree(), "Locate the variable Details panel"):
		return
	if not await _expand_variable_inspector(details):
		return
	if not await _capture(_editor_window, "workspace"):
		return
	if not await _capture(_editor_window, "variable-details", details.get_global_rect().grow(8)):
		return
	if not await _capture_pickers():
		return
	if not await _capture_code(overview):
		return
	print("CRIMSON_DOCS_CAPTURE_COMPLETE")
	get_tree().quit()


## Frame both quickstart nodes with a margin based on the rendered card bounds.
func _capture_first_graph() -> bool:
	await _frames(3)
	var ready_card := _canvas.get_node_or_null(^"GraphNode_1") as GraphNode
	var print_card := _canvas.get_node_or_null(^"GraphNode_2") as GraphNode
	if not _require(ready_card != null and print_card != null, "Find the quickstart event and Print cards"):
		return false
	var graph_bounds := ready_card.get_global_rect().merge(print_card.get_global_rect()).grow(36)
	if not _require(_canvas.get_global_rect().encloses(graph_bounds), "Fit both quickstart cards and their margins inside the canvas"):
		return false
	return await _capture(_editor_window, "first-graph", graph_bounds)


## Give the stock Inspector enough space to display the attached script's name.
func _widen_inspector() -> bool:
	var inspector := EditorInterface.get_inspector()
	var branch: Node = inspector
	var container := branch.get_parent()
	while container != null:
		if container is SplitContainer and not container.vertical and container.size.x > 900.0:
			var divider := -1
			for column in container.get_children():
				if column == branch:
					break
				if column is Control and column.visible:
					divider += 1
			var offsets: PackedInt32Array = container.split_offsets
			if divider >= 0 and divider < offsets.size():
				offsets[divider] -= 288
				container.split_offsets = offsets
			break
		branch = container
		container = container.get_parent()
	await _frames(4)
	for child in inspector.find_children("*", "EditorProperty", true, false):
		var property_editor := child as EditorProperty
		if property_editor.get_edited_property() == &"script" and property_editor.is_visible_in_tree():
			for button_child in property_editor.find_children("*", "Button", true, false):
				var button := button_child as Button
				if button.text != SCRIPT_PATH.get_file() or not button.is_visible_in_tree():
					continue
				var font := button.get_theme_font(&"font")
				var font_size := button.get_theme_font_size(&"font_size")
				var style := button.get_theme_stylebox(&"normal")
				var needed := font.get_string_size(button.text, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
				needed += style.get_minimum_size().x
				if button.icon != null:
					needed += button.icon.get_width() + button.get_theme_constant(&"h_separation")
				return _require(button.size.x >= needed, "Fit the complete attached script filename in Godot's Inspector")
	return _require(false, "Show the attached script field in Godot's Inspector")


## Keep the displayed settings, including the optional Inspector group, in the panel.
func _expand_variable_inspector(details: Control) -> bool:
	await _frames(3)
	var disclosure := details.find_child("VisualScriptInspectorDisclosure", true, false) as BaseButton
	if not _require(disclosure != null, "Find the exported variable's Inspector options"):
		return false
	disclosure.button_pressed = true
	await _frames(3)
	var fields := [
		"VisualScriptDeclarationName", "VisualScriptDeclarationDescription", "VisualScriptDeclarationType",
		"VisualScriptVariableContainer", "VisualScriptVariableExported", "VisualScriptVariableDefault",
		"VisualScriptInspectorGroup",
	]
	if not _require(_surface_contains(_editor_window, details, fields), "Show all variable fields fully inside Details"):
		return false
	var description := details.find_child("VisualScriptDeclarationDescription", true, false) as LineEdit
	return _require(description != null and description.text == DESCRIPTION and _text_fits(description),
		"Show the complete variable description without clipping")


## Test named controls against the window and every ancestor that clips its children.
func _surface_contains(surface: Window, scope: Control, names: Array) -> bool:
	var window_bounds := Rect2(Vector2.ZERO, Vector2(surface.size))
	for control_name: String in names:
		var control := scope.find_child(control_name, true, false) as Control
		if control == null or not control.is_visible_in_tree() or control.get_window() != surface:
			return false
		var control_bounds := control.get_global_rect()
		if not scope.get_global_rect().encloses(control_bounds) or not window_bounds.encloses(control_bounds):
			return false
		var ancestor := control.get_parent()
		while ancestor is Control:
			if (ancestor.clip_contents or ancestor is ScrollContainer) and not ancestor.get_global_rect().encloses(control_bounds):
				return false
			ancestor = ancestor.get_parent()
	return true


## Measure the text and its native LineEdit padding with the actual editor font.
func _text_fits(field: LineEdit) -> bool:
	var font := field.get_theme_font("font")
	var style := field.get_theme_stylebox("normal")
	var width := font.get_string_size(field.text, HORIZONTAL_ALIGNMENT_LEFT, -1, field.get_theme_font_size("font_size")).x
	return field.size.x >= width + style.get_margin(SIDE_LEFT) + style.get_margin(SIDE_RIGHT)


## Save a scripted graph before opening it in the editor.
func _save_graph(definition: Dictionary, path: String) -> Script:
	var graph_asset := ClassDB.instantiate(&"VisualScript") as Script
	if not _require(graph_asset != null, "Load the installed Crimson Visual Script addon"):
		return null
	graph_asset.call(&"set_graph_base", &"Node")
	graph_asset.call(&"set_graph", definition)
	if not _require(ResourceSaver.save(graph_asset, path) == OK, "Save " + path):
		return null
	var saved_graph := ResourceLoader.load(path) as Script
	if not _require(saved_graph != null and saved_graph.resource_path == path, "Open " + path + " as an external script"):
		return null
	return saved_graph


## Store a real scene attachment in the fixture project.
func _save_scene(graph_asset: Script) -> bool:
	var pickup := Node.new()
	pickup.name = &"SupplyPickup"
	pickup.set_script(graph_asset)
	var scene_asset := PackedScene.new()
	var packed := scene_asset.pack(pickup)
	pickup.free()
	return _require(packed == OK and ResourceSaver.save(scene_asset, SCENE_PATH) == OK, "Attach the script and save SupplyPickup")


## Select the exported declaration in the same panel readers use.
func _select_message_declaration() -> bool:
	var declarations := _workspace.find_child("VisualScriptDeclarations", true, false) as Tree
	if not _require(declarations != null and declarations.get_root() != null, "Find the declaration sidebar"):
		return false
	for group: TreeItem in declarations.get_root().get_children():
		if group.get_metadata(0) == &"variables" and group.get_first_child() != null:
			group.get_first_child().select(0)
			declarations.item_selected.emit()
			return true
	return _require(false, "Select pickup_message and reveal its Details")


## Show the two different searches with their real editor controls.
func _capture_pickers() -> bool:
	var picker := _workspace.find_child("GraphPaletteSearch", true, false) as LineEdit
	var finder := _workspace.find_child("GraphFindQuery", true, false) as LineEdit
	var find_results := _workspace.find_child("GraphFindResults", true, false) as Tree
	if not _require(picker != null and finder != null and find_results != null, "Find the add and find tools"):
		return false
	_canvas.popup_request.emit(Vector2(300, 190))
	await _frames(3)
	if not _require(picker.is_visible_in_tree(), "Open the add-node picker on the canvas"):
		return false
	var picker_window := picker.get_window()
	picker_window.size = Vector2i(500, 416)
	_enter_query(picker, "print")
	await _frames(3)
	var picker_scope := picker_window.get_child(0) as Control
	if not _require(picker_scope != null and _surface_contains(picker_window, picker_scope,
		["GraphPaletteSearch", "GraphPaletteResults", "InsertGraphNode"]), "Fit the picker search, results, and Add Node button"):
		return false
	if not await _capture(picker_window, "add-node-picker"):
		return false
	picker_window.hide()
	await _frames(3)
	finder.grab_focus()
	_enter_query(finder, "print")
	await _frames(3)
	if not _require(_surface_contains(_editor_window, _workspace, ["GraphFindQuery", "GraphFindResults"]),
		"Fit the toolbar search and the results underneath it"):
		return false
	var find_bounds := finder.get_global_rect().merge(find_results.get_global_rect()).grow(8.0)
	if not await _capture(_editor_window, "find-nodes", find_bounds):
		return false
	var close_search := InputEventKey.new()
	close_search.keycode = KEY_ESCAPE
	close_search.pressed = true
	_editor_window.push_input(close_search, true)
	await _frames(2)
	return true


## Drive the search text field's production filtering callback.
func _enter_query(field: LineEdit, query: String) -> void:
	field.text = query
	field.caret_column = field.text.length()
	field.text_changed.emit(field.text)


## Open the embedded GDScript code editor with real pin declarations.
func _capture_code(overview: Dictionary) -> bool:
	var document := overview.duplicate(true)
	document.nodes.append({
		"id": 4, "kind": &"custom_script", "title": "Format Supply Count",
		"position": Vector2(420, 260), "code": SOURCE,
	})
	var graph_asset := _save_graph(document, "res://format_supply_count.crimsonscript")
	if graph_asset == null:
		return false
	EditorInterface.edit_script(graph_asset, -1, 0, true)
	await _frames(3)
	if not _select_card(4):
		return false
	await _frames(3)
	var edit_button := _workspace.find_child("VisualScriptEditCustomCode", true, false) as Button
	if not _require(edit_button != null, "Find the Custom Script editing action"):
		return false
	edit_button.pressed.emit()
	await _frames(3)
	var snippet := _workspace.find_child("VisualScriptCustomCodeEdit", true, false) as CodeEdit
	if not _require(snippet != null and snippet.is_visible_in_tree() and snippet.text.strip_edges() == SOURCE, "Display the typed Custom Script example"):
		return false
	var code_window := snippet.get_window()
	code_window.size = Vector2i(920, 510)
	await _frames(3)
	var code_buttons := ["VisualScriptApplyCustomCode", "VisualScriptCancelCustomCode", "VisualScriptCustomCodeDiagnosticsTrigger"]
	var editor_bounds := Rect2(Vector2.ZERO, Vector2(code_window.size))
	for button_name: String in code_buttons:
		var button := code_window.find_child(button_name, true, false) as Control
		if not _require(button != null and button.is_visible_in_tree() and editor_bounds.encloses(button.get_global_rect()),
			"Fit the complete Custom Script control %s" % button_name):
			return false
	if not _require(editor_bounds.encloses(snippet.get_global_rect()) and snippet.get_line_count() <= snippet.get_visible_line_count(),
		"Show every line inside the Custom Script editor"):
		return false
	for line_index: int in snippet.get_line_count():
		if not _require(snippet.get_line_width(line_index) + 64.0 <= snippet.size.x, "Fit source line %d" % (line_index + 1)):
			return false
	if not await _capture(code_window, "custom-script"):
		return false
	code_window.hide()
	await _frames(3)
	return true


## Select by graph record ID and invoke the node Details callback.
func _select_card(node_id: int) -> bool:
	var card := _canvas.get_node_or_null(NodePath("GraphNode_%d" % node_id)) as GraphNode
	if not _require(card != null, "Find graph card %d" % node_id):
		return false
	_canvas.set_selected(card)
	_canvas.node_selected.emit(card)
	return true


## Read the actual viewport after rendering and crop only when a panel is requested.
func _capture(surface: Window, file_name: String, crop_to: Rect2 = Rect2()) -> bool:
	await _frames(3)
	RenderingServer.force_draw()
	var image := surface.get_texture().get_image()
	if not _require(image != null and not image.is_empty(), "Read the rendered %s viewport" % file_name):
		return false
	if crop_to.has_area():
		var pixel_rectangle := Rect2i(surface.get_final_transform() * crop_to)
		if not _require(pixel_rectangle.has_area() and Rect2i(Vector2i.ZERO, image.get_size()).encloses(pixel_rectangle),
			"Fit the entire %s region inside the rendered viewport" % file_name):
			return false
		image = image.get_region(pixel_rectangle)
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	if not _require(image.save_png(path) == OK, "Write %s" % path):
		return false
	if file_name == "workspace":
		var callouts := Image.load_from_file("res://addons/visual_script_capture/workspace-callouts.png")
		if not _require(callouts != null and not callouts.is_empty(), "Read the numbered workspace callouts"):
			return false
		image.convert(Image.FORMAT_RGBA8)
		callouts.convert(Image.FORMAT_RGBA8)
		# Move the existing toolbar badge clear of the inline Find nodes field.
		var toolbar_mark := Rect2i(530, 56, 70, 70)
		var toolbar_badge := callouts.get_region(toolbar_mark)
		callouts.fill_rect(toolbar_mark, Color.TRANSPARENT)
		callouts.blit_rect(toolbar_badge, Rect2i(Vector2i.ZERO, toolbar_badge.get_size()), Vector2i(429, 56))
		callouts.resize(image.get_width(), image.get_height(), Image.INTERPOLATE_LANCZOS)
		image.blend_rect(callouts, Rect2i(Vector2i.ZERO, image.get_size()), Vector2i.ZERO)
		if not _require(image.save_png(path.get_base_dir().path_join("workspace-annotated.png")) == OK,
			"Write the numbered workspace figure"):
			return false
	print("Captured ", file_name)
	return true


## Wait for layout and deferred editor rebuilds.
func _frames(count: int) -> void:
	for _frame_index: int in range(count):
		await get_tree().process_frame


## Exit quickly if the installed editor cannot deliver a requested figure.
func _require(condition: bool, description: String) -> bool:
	if not condition:
		push_error("Visual Script guide capture failed. " + description)
		get_tree().quit(1)
	return condition
