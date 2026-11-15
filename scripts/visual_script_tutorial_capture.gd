# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Builds the documented tutorial scenes and captures their live authoring views.

const WORKSPACE_SIZE := Vector2i(1920, 1080)
const PICKUP_SCENE := "res://pickup_prompts.tscn"
const SCANNER_SCENE := "res://scanner_panel.tscn"
const HINT_SCENE := "res://hint_hud.tscn"
const SMALL_PROMPT := "Pick up small health kit"
const LARGE_PROMPT := "Pick up large health kit"
const SCANNER_READY := "Scanner ready"
const SCANNER_RECHARGING := "Recharging…"

var _editor_window: Window
var _workspace: Control
var _canvas: GraphEdit


func _enter_tree() -> void:
	_capture_tutorials.call_deferred()


## Use the actual Godot editor in a disposable project.
func _capture_tutorials() -> void:
	await _frames(3)
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_editor_window = EditorInterface.get_base_control().get_window()
	var screen := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_editor_window.size = WORKSPACE_SIZE.min(screen.size - Vector2i(48, 96))
	_editor_window.position = screen.position + (screen.size - _editor_window.size) / 2
	var completed := false
	match OS.get_environment("CRIMSON_DOCS_TUTORIAL"):
		"pickup": completed = await _capture_pickups()
		"scanner": completed = await _capture_scanner()
		"hint": completed = await _capture_hint()
		_: _require(false, "Choose a tutorial to capture")
	if not completed:
		return
	print("CRIMSON_DOCS_CAPTURE_COMPLETE")
	get_tree().quit()


## Demonstrate a Label script and its saved per-instance override.
func _capture_pickups() -> bool:
	var graph := _save_graph("res://pickup_prompt.crimsonscript", &"Label", [
		_node(1, &"ready", Vector2(100, 130)),
		_setter(2, &"Label", &"text", TYPE_STRING, "", Vector2(420, 130)),
		_node(3, &"get_variable", Vector2(100, 280), {"scope": &"instance", "variable": 1}),
	], [_wire(1, 2), _wire(3, 2, &"value", &"value")], [
		{"id": 1, "name": &"pickup_prompt", "pin": _pin(TYPE_STRING), "value": SMALL_PROMPT},
	])
	if graph == null:
		return false
	var pickup_scene := _panel(&"PickupPrompts")
	var prompts := _list(pickup_scene)
	for label_node: Label in [_label(&"SmallPickup", "Small pickup placeholder"), _label(&"LargePickup", "Large pickup placeholder")]:
		_own(pickup_scene, prompts, label_node)
		label_node.set_script(graph)
	if not _save_scene(pickup_scene, PICKUP_SCENE) or not await _open_graph(PICKUP_SCENE, graph):
		return false
	var scene_instance := EditorInterface.get_edited_scene_root()
	var small_pickup := scene_instance.get_node(^"VBoxContainer/SmallPickup") as Label
	var large_pickup := scene_instance.get_node(^"VBoxContainer/LargePickup") as Label
	var shared := small_pickup.get_script() as Script
	if not _require(shared != null and shared == large_pickup.get_script(), "Both labels must use the same graph resource"):
		return false
	var declaration_tree := _workspace.find_child("VisualScriptDeclarations", true, false) as Tree
	var declaration := declaration_tree.get_root().get_first_child().get_first_child()
	if not _require(declaration != null, "Find pickup_prompt in Variables"):
		return false
	declaration.select(0)
	declaration_tree.item_selected.emit()
	await _frames(3)
	var exported := _workspace.find_child("VisualScriptVariableExported", true, false) as BaseButton
	if not _require(exported != null, "Show the variable's Export control"):
		return false
	exported.button_pressed = true
	await _frames(3)
	if not _require(small_pickup.get(&"pickup_prompt") == SMALL_PROMPT and large_pickup.get(&"pickup_prompt") == SMALL_PROMPT,
		"Both label placeholders must receive the default from the exported graph variable"):
		return false
	if not await _graph_frame("pickup-graph", [1, 2, 3]):
		return false

	# Author the override through the native property editor and persist it.
	EditorInterface.set_distraction_free_mode(false)
	EditorInterface.set_main_screen_editor("2D")
	EditorInterface.edit_node(large_pickup)
	await _frames(5)
	var inspector := EditorInterface.get_inspector()
	var inspector_dock := _widen_inspector(inspector)
	await _frames(4)
	if inspector_dock != null:
		for child in inspector_dock.find_children("*", "LineEdit", true, false):
			var filter := child as LineEdit
			if filter.placeholder_text == "Filter Properties" and filter.is_visible_in_tree():
				filter.text = "Pickup Prompt"
				filter.text_changed.emit(filter.text)
				break
	await _frames(4)
	for child in inspector.find_children("*", "EditorProperty", true, false):
		var property_editor := child as EditorProperty
		if property_editor.get_edited_property() == &"pickup_prompt" and property_editor.is_visible_in_tree():
			property_editor.emit_changed(&"pickup_prompt", LARGE_PROMPT)
			await _frames(3)
			if not _require(large_pickup.get(&"pickup_prompt") == LARGE_PROMPT and small_pickup.get(&"pickup_prompt") == SMALL_PROMPT
				and EditorInterface.save_scene() == OK, "Only LargePickup must acquire the saved override"):
				return false
			var property_rect := property_editor.get_global_rect()
			if not _require(property_rect.size.x >= 455, "Fit the full Pickup Prompt name and value in the Inspector"):
				return false
			var crop := property_rect
			if inspector_dock != null:
				crop = inspector_dock.get_global_rect()
				crop.end.y = property_rect.end.y + 14
			return await _capture(_editor_window, "pickup-inspector", crop)
	return _require(false, "Locate the Pickup Prompt Inspector property on LargePickup")


## Make room for the full label and override in the real Inspector dock.
func _widen_inspector(inspector: EditorInspector) -> Control:
	var dock: Control
	var branch: Node = inspector
	var container := branch.get_parent()
	while container != null:
		if container.get_class() == "InspectorDock":
			dock = container as Control
		if container is SplitContainer and not container.vertical and container.size.x > 900.0:
			var left_divider := -1
			for column in container.get_children():
				if column == branch:
					break
				if column is Control and column.visible:
					left_divider += 1
			var offsets: PackedInt32Array = container.split_offsets
			if left_divider >= 0 and left_divider < offsets.size():
				offsets[left_divider] -= 310
				container.split_offsets = offsets
			break
		branch = container
		container = container.get_parent()
	return dock


## Capture the signal picker and full sequence with both scene references.
func _capture_scanner() -> bool:
	var graph := _save_graph("res://scanner_panel.crimsonscript", &"Control", [
		_node(1, &"native_signal", Vector2(96, 114), {
			"class": &"BaseButton", "signal": &"pressed", "source": ^"VBoxContainer/ScanButton", "inputs": [],
		}),
		_node(2, &"scene_node", Vector2(96, 295), {"class": &"Button", "source": ^"VBoxContainer/ScanButton"}),
		_node(3, &"scene_node", Vector2(408, 370), {"class": &"Label", "source": ^"VBoxContainer/ScanStatus"}),
		_setter(4, &"BaseButton", &"disabled", TYPE_BOOL, true, Vector2(292, 114)),
		_setter(5, &"Label", &"text", TYPE_STRING, SCANNER_RECHARGING, Vector2(509, 114)),
		_node(6, &"delay", Vector2(727, 114), {"values": {&"duration": 1.0}}),
		_setter(7, &"Label", &"text", TYPE_STRING, SCANNER_READY, Vector2(921, 114)),
		_setter(8, &"BaseButton", &"disabled", TYPE_BOOL, false, Vector2(1146, 114)),
	], [
		_wire(1, 4), _wire(4, 5), _wire(5, 6), _wire(6, 7), _wire(7, 8),
		_wire(2, 4, &"node", &"target"), _wire(2, 8, &"node", &"target"),
		_wire(3, 5, &"node", &"target"), _wire(3, 7, &"node", &"target"),
	])
	if graph == null:
		return false
	var scanner := _panel(&"ScannerPanel")
	scanner.set_script(graph)
	var controls := _list(scanner)
	var action_button := Button.new()
	action_button.name = &"ScanButton"
	action_button.text = "Scan"
	action_button.custom_minimum_size = Vector2(276, 68)
	_own(scanner, controls, action_button)
	_own(scanner, controls, _label(&"ScanStatus", SCANNER_READY))
	if not _save_scene(scanner, SCANNER_SCENE) or not await _open_graph(SCANNER_SCENE, graph):
		return false
	if not await _graph_frame("scanner-graph", [1, 2, 3, 4, 5, 6, 7, 8]):
		return false

	var button_card := _card(2)
	_canvas.set_selected(button_card)
	_canvas.node_selected.emit(button_card)
	var right_split := _workspace.find_child("VisualScriptRightSplit", true, false) as VSplitContainer
	if right_split != null:
		right_split.split_offset = -220
	await _frames(4)
	var details := _workspace.find_child("VisualScriptDetailsFrame", true, false) as Control
	if not _require(details != null, "Locate the selected button reference Details"):
		return false
	var disclosure := details.find_child("VisualScriptSignalsDisclosure", true, false) as BaseButton
	if not _require(disclosure != null, "Locate the Signals disclosure"):
		return false
	disclosure.button_pressed = true
	await _frames(4)
	if not _require(_has_text(details, "On Pressed"), "Reveal the On Pressed signal"):
		return false
	var signal_frame := details.get_global_rect().grow(8)
	signal_frame.position.y += 7
	signal_frame.size.y -= 7
	return await _capture(_editor_window, "scanner-signal", signal_frame)


## Capture the native project binding and conditional HUD graph.
func _capture_hint() -> bool:
	var graph := _save_graph("res://hint_hud.crimsonscript", &"Control", [
		_node(1, &"lifecycle", Vector2(90, 100), {"callback": &"_process"}),
		_node(2, &"input_poll", Vector2(90, 255), {
			"operation": &"just_pressed", "label": "Is Action Just Pressed", "values": {&"action": &"toggle_hint"},
		}),
		_node(3, &"branch", Vector2(390, 100)),
		_node(4, &"operator", Vector2(650, 410), {"operator": &"not"}),
		_node(5, &"scene_node", Vector2(90, 462), {"source": ^"Hint", "class": &"Label"}),
		_node(6, &"get_property", Vector2(390, 410), {"member": {
			"class": &"CanvasItem", "name": &"visible", "inputs": [], "output": _pin(TYPE_BOOL),
		}}),
		_setter(7, &"CanvasItem", &"visible", TYPE_BOOL, true, Vector2(900, 100)),
	], [
		_wire(1, 3), _wire(2, 3, &"result", &"condition"), _wire(3, 7, &"true", &"in"),
		_wire(5, 6, &"node", &"target"), _wire(5, 7, &"node", &"target"),
		_wire(6, 4, &"value", &"a"), _wire(4, 7, &"result", &"value"),
	])
	if graph == null:
		return false
	var hud := _panel(&"HintHud")
	hud.set_script(graph)
	var instructions := _label(&"Instructions", "Press H to toggle the hint")
	var hint := _label(&"Hint", "The east door opens from inside.")
	instructions.position = Vector2(48, 52)
	hint.position = Vector2(48, 108)
	_own(hud, hud, instructions)
	_own(hud, hud, hint)
	if not _save_scene(hud, HINT_SCENE) or not await _open_graph(HINT_SCENE, graph):
		return false
	if not await _graph_frame("hint-graph", [1, 2, 3, 4, 5, 6, 7]):
		return false
	return await _input_map_frame()


func _input_map_frame() -> bool:
	var action_editor := _editor_window.find_child("Input Map", true, false) as Control
	if not _require(action_editor != null, "Open the standard Input Map tab"):
		return false
	var tabs := action_editor.get_parent() as TabContainer
	var dialog := tabs.get_window()
	dialog.popup_centered(Vector2i(1080, 512))
	tabs.current_tab = tabs.get_tab_idx_from_control(action_editor)
	await _frames(4)
	for child in action_editor.find_children("*", "Tree", true, false):
		var actions_tree := child as Tree
		var root_item := actions_tree.get_root()
		if root_item == null:
			continue
		for item in root_item.get_children():
			if item.get_text(0) == "toggle_hint":
				item.collapsed = false
				return await _capture(dialog, "hint-input-map")
	return _require(false, "Show the existing toggle_hint action and its key")


## Show the actual graph on a wide canvas and retain all of its wiring.
func _open_graph(scene_path: String, graph: Script) -> bool:
	EditorInterface.open_scene_from_path(scene_path)
	await _frames(5)
	var scene_root := EditorInterface.get_edited_scene_root()
	if not _require(scene_root != null and scene_root.scene_file_path == scene_path, "Open " + scene_path):
		return false
	EditorInterface.edit_script(graph, -1, 0, true)
	await _frames(8)
	_workspace = _editor_window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	if not _require(_workspace != null and _workspace.is_visible_in_tree(), "Open the tutorial's Visual Script workspace"):
		return false
	EditorInterface.set_distraction_free_mode(true)
	await _frames(3)
	_canvas = _workspace.find_child("GraphCanvas", true, false) as GraphEdit
	if not _require(_canvas != null, "Find GraphCanvas"):
		return false
	_canvas.scroll_offset = Vector2.ZERO
	return true


func _card(node_id: int) -> GraphNode:
	return _canvas.get_node_or_null(NodePath("GraphNode_%d" % node_id)) as GraphNode


func _graph_frame(file_name: String, nodes: Array[int]) -> bool:
	var graph_rect := Rect2()
	for node_id in nodes:
		var card := _card(node_id)
		if not _require(card != null, "Locate graph node %d" % node_id):
			return false
		graph_rect = card.get_global_rect() if not graph_rect.has_area() else graph_rect.merge(card.get_global_rect())
	if not _require(_canvas.get_global_rect().encloses(graph_rect), "Fit complete cards into the graph for " + file_name):
		return false
	return await _capture(_editor_window, file_name, graph_rect.grow(30))


## Find a signal label on either a Button or a Label in its visible subtree.
func _has_text(parent: Control, content: String) -> bool:
	for child in parent.find_children("*", "Control", true, false):
		if (child is Button or child is Label) and child.is_visible_in_tree() and child.text == content:
			return true
	return false


func _node(node_id: int, kind: StringName, position: Vector2, fields: Dictionary = {}) -> Dictionary:
	var record := {"id": node_id, "kind": kind, "position": position}
	record.merge(fields)
	return record


func _pin(pin_type: int) -> Dictionary:
	return {"id": &"value", "label": "Value", "type": pin_type}


func _setter(node_id: int, target_class: StringName, property_name: StringName, property_type: int, default_value: Variant, position: Vector2) -> Dictionary:
	return _node(node_id, &"set_property", position, {
		"member": {"class": target_class, "name": property_name, "inputs": [_pin(property_type)]},
		"values": {&"value": default_value},
	})


func _wire(from: int, to: int, from_pin: StringName = &"then", to_pin: StringName = &"in") -> Dictionary:
	return {"from": from, "to": to, "from_pin": from_pin, "to_pin": to_pin}


func _save_graph(path: String, base_type: StringName, nodes: Array, connections: Array, variables: Array = []) -> Script:
	var graph := ClassDB.instantiate(&"VisualScript") as Script
	if not _require(graph != null, "Load the installed Crimson Visual Script addon"):
		return null
	graph.call(&"set_graph_base", base_type)
	graph.call(&"set_graph", {"version": 1, "nodes": nodes, "connections": connections, "variables": variables})
	if not _require(ResourceSaver.save(graph, path) == OK, "Save " + path):
		return null
	return ResourceLoader.load(path, "Script") as Script


## Use the built-in controls from the tutorials with enlarged text for capture.
func _panel(panel_name: StringName) -> Control:
	var panel := Control.new()
	panel.name = panel_name
	panel.theme = Theme.new()
	panel.theme.default_font_size = 28
	return panel


func _list(panel: Control) -> VBoxContainer:
	var list := VBoxContainer.new()
	list.name = &"VBoxContainer"
	list.position = Vector2(48, 52)
	list.add_theme_constant_override("separation", 16)
	_own(panel, panel, list)
	return list


func _label(node_name: StringName, content: String) -> Label:
	var label_node := Label.new()
	label_node.name = node_name
	label_node.text = content
	return label_node


func _own(scene_root: Control, parent: Control, child: Control) -> void:
	parent.add_child(child)
	child.owner = scene_root


func _save_scene(scene_root: Control, path: String) -> bool:
	var packed := PackedScene.new()
	var result := packed.pack(scene_root)
	scene_root.free()
	return _require(result == OK and ResourceSaver.save(packed, path) == OK, "Save the tutorial scene " + path)


## Read the real editor viewport and crop to complete UI bounds when requested.
func _capture(surface: Window, file_name: String, crop_to: Rect2 = Rect2()) -> bool:
	await _frames(3)
	RenderingServer.force_draw()
	var frame := surface.get_texture().get_image()
	if not _require(frame != null and not frame.is_empty(), "Read the rendered viewport for " + file_name):
		return false
	if crop_to.has_area():
		var crop_pixels := Rect2i(surface.get_final_transform() * crop_to)
		crop_pixels = crop_pixels.intersection(Rect2i(Vector2i.ZERO, frame.get_size()))
		if not _require(crop_pixels.has_area(), "Find the visible rectangle for " + file_name):
			return false
		frame = frame.get_region(crop_pixels)
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	return _require(frame.save_png(path) == OK, "Write " + path)


func _frames(count: int) -> void:
	for _frame_index in range(count):
		await get_tree().process_frame


func _require(condition: bool, description: String) -> bool:
	if not condition:
		push_error("Visual Script tutorial capture failed. " + description)
		get_tree().quit(1)
	return condition
