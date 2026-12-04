# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Capture real declaration controls, a stock dock drag, and the resulting graph cards.

const SCRIPT_PATH := "res://charging_station.crimsonscript"
const SCENE_PATH := "res://charging_station.tscn"
const ENUM_TYPE := &"GraphEnum.Enum_1"
const WINDOW_SIZE := Vector2i(1920, 1080)

var _window: Window
var _workspace: Control
var _canvas: GraphEdit
var _outline: Tree
var _details: Control
var _script_asset: Script


func _enter_tree() -> void:
	_capture_declarations.call_deferred()


## Open a real saved scene and run each capture against its live editor widgets.
func _capture_declarations() -> void:
	await _frames()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_window = EditorInterface.get_base_control().get_window()
	var screen_bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_window.size = WINDOW_SIZE.min(screen_bounds.size - Vector2i(48, 96))
	_window.position = screen_bounds.position + (screen_bounds.size - _window.size) / 2
	if not _save_fixture():
		return
	EditorInterface.open_scene_from_path(SCENE_PATH)
	EditorInterface.edit_script(_script_asset, -1, 0, true)
	EditorInterface.set_distraction_free_mode(true)
	await _frames()
	_workspace = _window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	if not _need(_workspace != null and _workspace.is_visible_in_tree(), "Open Visual Script workspace"):
		return
	_canvas = _workspace.find_child("GraphCanvas", true, false) as GraphEdit
	_outline = _workspace.find_child("VisualScriptDeclarations", true, false) as Tree
	_details = _workspace.find_child("VisualScriptDetails", true, false) as Control
	var split := _workspace.find_child("VisualScriptRightSplit", true, false) as VSplitContainer
	var horizontal := split.get_parent() as HSplitContainer if split != null else null
	if not _need(_canvas != null and _outline != null and _details != null and horizontal != null, "Find the canvas and declaration controls"):
		return
	horizontal.split_offset = -155
	split.split_offset = 100
	_canvas.scroll_offset = Vector2.ZERO
	await _frames()
	if not await _select("charge_seconds") or not await _capture("dock", _outline.get_global_rect()):
		return
	split.split_offset = -355
	if not await _expand("VisualScriptInspectorDisclosure") or not await _capture_details("export-options", "VisualScriptInspectorSlider"):
		return
	if not await _select("checkpoints") or not await _capture_details("array-default", "VisualScriptCollectionValue"):
		return
	if not await _select("call_signs") or not await _capture_details("dictionary-default", "VisualScriptCollectionValue"):
		return
	if not await _select("DoorState") or not await _expand("VisualScriptMembersDisclosure") or not await _capture_details("enum-members", "VisualScriptEnumMemberValue"):
		return
	if not await _select("door_state") or not await _capture_details("enum-variable", "VisualScriptVariableDefault"):
		return
	if not await _capture_cards("enum-switch", [1, 2, 3, 4, 5, 6, 7]) or not await _capture_cards("function-call", [8, 9]):
		return
	if not await _select("status_text") or not await _expand("VisualScriptInputsDisclosure") or not await _expand("VisualScriptOutputsDisclosure"):
		return
	if not await _capture_details("function-signature", "VisualScriptSignature_message"):
		return
	if not await _capture_cards("macro-routes", [10]) or not await _capture_cards("event-payload", [11, 12, 13]):
		return
	if not await _capture_drag():
		return
	if not _need(ResourceSaver.save(_script_asset, SCRIPT_PATH) == OK, "Save the authored graph and dock drops"):
		return
	print("CRIMSON_DECLARATION_FIGURES_CAPTURED")
	get_tree().quit()


## Save the declaration resource and one attached scene instance.
func _save_fixture() -> bool:
	_script_asset = ClassDB.instantiate(&"VisualScript") as Script
	if not _need(_script_asset != null, "Load the installed Visual Script addon"):
		return false
	_script_asset.call(&"set_graph_base", &"Node")
	_script_asset.call(&"set_graph", _document())
	if not _need(ResourceSaver.save(_script_asset, SCRIPT_PATH, ResourceSaver.FLAG_CHANGE_PATH) == OK, "Save the declaration fixture"):
		return false
	_script_asset.take_over_path(SCRIPT_PATH)
	var station := Node.new()
	station.name = &"ChargingStation"
	station.set_script(_script_asset)
	var scene := PackedScene.new()
	var packed := scene.pack(station)
	station.free()
	return _need(packed == OK and ResourceSaver.save(scene, SCENE_PATH) == OK, "Save the script attachment")


## Seed typed declarations and their independently runnable uses.
func _document() -> Dictionary:
	var state_pin := _pin(&"value", "Value", TYPE_INT, {"enum_type": ENUM_TYPE})
	var members := [
		{"id": 1, "name": "Idle", "value": 0}, {"id": 2, "name": "Charging", "value": 10}, {"id": 3, "name": "Ready", "value": 20},
	]
	var cases: Array[Dictionary] = []
	for member: Dictionary in members:
		cases.append({"id": StringName("case_member_%d" % member.id), "label": member.name, "value": member.value})
	var status_function := {
		"id": 101, "name": &"status_text", "description": "Choose a message for the charging station.",
		"inputs": [_pin(&"ready", "Ready", TYPE_BOOL, {"default": false})], "outputs": [_pin(&"message", "Message", TYPE_STRING)],
		"graph": {"nodes": [
			_card(1, &"function_entry", Vector2(90, 160), {"definition": 101}),
			_card(2, &"select", Vector2(350, 305), {"pin": _pin(&"value", "Value", TYPE_STRING), "values": {&"true": "Ready", &"false": "Charging"}}),
			_card(3, &"return", Vector2(675, 160), {"definition": 101}),
		], "connections": [_wire(1, 3), _wire(1, 2, &"ready", &"condition"), _wire(2, 3, &"result", &"message")]},
	}
	var macro := {
		"id": 102, "name": &"route_request", "description": "Separate accepted and blocked requests.",
		"inputs": [_pin(&"allowed", "Allowed", TYPE_BOOL)],
		"outputs": [_pin(&"accepted", "Accepted", TYPE_NIL, {"exec": true}), _pin(&"blocked", "Blocked", TYPE_NIL, {"exec": true})],
		"graph": {"nodes": [_card(1, &"macro_entry", Vector2.ZERO), _card(2, &"branch", Vector2(250, 40)), _card(3, &"return", Vector2(540, 40))],
			"connections": [_wire(1, 2), _wire(1, 2, &"allowed", &"condition"), _wire(2, 3, &"true", &"accepted"), _wire(2, 3, &"false", &"blocked")]},
	}
	return {
		"version": 1, "enums": [{"id": 1, "name": "DoorState", "entries": members, "next_entry_id": 4}],
		"variables": [
			{"id": 1, "name": &"charge_seconds", "pin": _pin(&"value", "Value", TYPE_FLOAT), "value": 2.5,
				"exported": true, "inspector": {"group": "Charging", "suffix": "s", "range": {"min": 0.0, "max": 10.0, "step": 0.1, "slider": true}}},
			{"id": 2, "name": &"door_state", "pin": state_pin, "value": 10, "exported": true},
			{"id": 3, "name": &"checkpoints", "pin": _pin(&"value", "Value", TYPE_ARRAY, {"element": {"type": TYPE_STRING}}), "value": ["Hangar", "Exit"]},
			{"id": 4, "name": &"call_signs", "pin": _pin(&"value", "Value", TYPE_DICTIONARY, {"key": {"type": TYPE_STRING}, "value": {"type": TYPE_STRING}}),
				"value": {"pilot": "Falcon", "medic": "Lark"}, "default_key_order": ["pilot", "medic"]},
		],
		"functions": [status_function], "macros": [macro],
		"events": [{"id": 103, "name": &"announce", "inputs": [_pin(&"message", "Message", TYPE_STRING)]}],
		"nodes": [
			_card(1, &"ready", Vector2(95, 139)),
			_card(2, &"get_variable", Vector2(95, 274), {"variable": 2, "scope": &"instance"}),
			_card(3, &"switch_enum", Vector2(430, 139), {"enum_type": ENUM_TYPE, "pin": state_pin.merged({"default": 0}), "cases": cases}),
			_meta(4, Vector2(760, 80), &"route", "Idle path"), _meta(5, Vector2(760, 268), &"route", "Charging path"),
			_meta(6, Vector2(760, 456), &"route", "Ready path"), _meta(7, Vector2(760, 644), &"route", "Fallback path"),
			_card(8, &"call_function", Vector2(1450, 140), {"definition": 101, "values": {&"ready": true}}),
			_card(9, &"print", Vector2(1790, 140)),
			_card(10, &"call_macro", Vector2(1450, 450), {"definition": 102}),
			_card(11, &"emit_event", Vector2(1450, 760), {"definition": 103, "values": {&"message": "Door unlocked"}}),
			_card(12, &"custom_event", Vector2(1790, 760), {"definition": 103}),
			_meta(13, Vector2(2075, 760), &"announcement", ""),
		],
		"connections": [
			_wire(1, 3), _wire(2, 3, &"value", &"value"), _wire(3, 4, &"case_member_1", &"in"), _wire(3, 5, &"case_member_2", &"in"),
			_wire(3, 6, &"case_member_3", &"in"), _wire(3, 7, &"default", &"in"), _wire(8, 9), _wire(8, 9, &"message", &"message"),
			_wire(12, 13), _wire(12, 13, &"message", &"arg_1"),
		],
	}


func _pin(id: StringName, label: String, value_kind: Variant.Type, options: Dictionary = {}) -> Dictionary:
	return {"id": id, "label": label, "type": value_kind}.merged(options)


func _card(id: int, kind: StringName, location: Vector2, fields: Dictionary = {}) -> Dictionary:
	return {"id": id, "kind": kind, "position": location}.merged(fields)


func _wire(source: int, target: int, from_pin: StringName = &"then", to_pin: StringName = &"in") -> Dictionary:
	return {"from": source, "to": target, "from_pin": from_pin, "to_pin": to_pin}


func _meta(id: int, location: Vector2, prop: StringName, payload: String) -> Dictionary:
	return _card(id, &"call_method", location, {"member": {
		"class": &"Object", "name": &"set_meta", "inputs": [_pin(&"arg_0", "Name", TYPE_STRING_NAME), _pin(&"arg_1", "Value", TYPE_NIL)],
	}, "values": {&"arg_0": prop, &"arg_1": payload}})


## Traverse controls by stable IDs and declarations by exact text.
func _find_row(item: TreeItem, label: String) -> TreeItem:
	if item == null:
		return null
	for column: int in range(_outline.columns):
		if item.get_text(column) == label:
			return item
	for child: TreeItem in item.get_children():
		var match_row := _find_row(child, label)
		if match_row != null:
			return match_row
	return null


func _select(label: String) -> bool:
	var row := _find_row(_outline.get_root(), label)
	if not _need(row != null, "Find declaration " + label):
		return false
	row.select(0)
	_outline.item_selected.emit()
	await _frames()
	return true


func _expand(disclosure: String) -> bool:
	var control := _details.find_child(disclosure, true, false) as Button
	if not _need(control != null, "Find the disclosure " + disclosure):
		return false
	if not control.button_pressed:
		control.button_pressed = true
		await _frames()
	return true


## Keep all visible fields in the screenshot and reject the crop if expected controls are clipped.
func _capture_details(file_name: String, expected_field: String) -> bool:
	var frame := _workspace.find_child("VisualScriptDetailsFrame", true, false) as Control
	if not _need(frame != null, "Locate the live Details frame"):
		return false
	for candidate: Node in _details.find_children(expected_field + "*", "Control", true, false):
		var visible_field := candidate as Control
		if visible_field.is_visible_in_tree() and not _need(frame.get_global_rect().encloses(visible_field.get_global_rect()), "Fit the full %s control for %s" % [expected_field, file_name]):
			return false
	var field := _details.find_child(expected_field, true, false) as Control
	if not _need(field != null and field.is_visible_in_tree(), "Show " + expected_field + " for " + file_name):
		return false
	var crop := frame.get_global_rect()
	var content_end := crop.position.y + 64.0
	for child: Node in _details.find_children("*", "Control", true, false):
		var control := child as Control
		if (control is Label or control is BaseButton or control is LineEdit) and control.is_visible_in_tree():
			var rect := control.get_global_rect()
			if crop.encloses(rect) and rect.has_area():
				content_end = maxf(content_end, rect.end.y)
	crop.end.y = minf(crop.end.y, content_end + 17.0)
	return await _capture(file_name, crop)


func _card_control(id: int) -> GraphNode:
	return _canvas.get_node_or_null(NodePath("GraphNode_%d" % id)) as GraphNode


## Bring whole graph cards into view and add framing space around their edges.
func _capture_cards(file_name: String, ids: Array[int]) -> bool:
	var crop := Rect2()
	_canvas.scroll_offset = Vector2.ZERO
	await _frames()
	for id in ids:
		var card := _card_control(id)
		if not _need(card != null, "Find card %d for %s" % [id, file_name]):
			return false
		crop = card.get_global_rect() if not crop.has_area() else crop.merge(card.get_global_rect())
	var viewport_bounds := _canvas.get_global_rect().grow(-32)
	var center_offset := crop.get_center() - viewport_bounds.get_center()
	_canvas.scroll_offset = center_offset
	await _frames()
	crop = Rect2()
	for id in ids:
		var card_rect := _card_control(id).get_global_rect()
		crop = card_rect if not crop.has_area() else crop.merge(card_rect)
	return await _capture(file_name, crop.grow(28)) if _need(_canvas.get_global_rect().encloses(crop.grow(28)), "Frame every card for " + file_name) else false


## Exercise stock drag with a normal drop followed by the Ctrl drop modifier.
func _capture_drag() -> bool:
	var records: Dictionary = _script_asset.call(&"get_graph")
	var before: int = records.nodes.size()
	_canvas.scroll_offset = Vector2(-1120, 0)
	if not await _select("charge_seconds"):
		return false
	var target := _canvas.get_global_rect().get_center()
	if not await _drag_variable(target - Vector2(210, 68), false, true):
		return false
	if not await _drag_variable(target + Vector2(65, 50), true, false):
		return false
	records = _script_asset.call(&"get_graph")
	if not _need(records.nodes.size() == before + 2 and records.nodes[before].kind == &"get_variable" and records.nodes[before + 1].kind == &"set_variable", "Drop getter and setter through the declaration dock"):
		return false
	return await _capture_cards("variable-access", [records.nodes[before].id, records.nodes[before + 1].id])


func _motion(origin: Vector2, destination: Vector2, modified: bool) -> void:
	var move := InputEventMouseMotion.new()
	move.position = destination
	move.global_position = destination
	move.relative = destination - origin
	move.button_mask = MOUSE_BUTTON_MASK_LEFT
	move.ctrl_pressed = modified
	_window.push_input(move, true)


func _mouse(location: Vector2, pressed: bool, modified: bool) -> void:
	var click := InputEventMouseButton.new()
	click.position = location
	click.global_position = location
	click.button_index = MOUSE_BUTTON_LEFT
	click.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	click.pressed = pressed
	click.ctrl_pressed = modified
	_window.push_input(click, true)


func _drag_variable(target: Vector2, setter: bool, capture_preview: bool) -> bool:
	var row := _find_row(_outline.get_root(), "charge_seconds")
	var content_column := 1 if _outline.columns > 1 and not row.get_tooltip_text(1).is_empty() else 0
	var origin := _outline.get_global_transform_with_canvas() * _outline.get_item_area_rect(row, content_column).get_center()
	_mouse(origin, true, false)
	_motion(origin, origin + Vector2(24, 0), false)
	await _frames()
	if not _need(_window.gui_is_dragging(), "Start the native declaration drag"):
		return false
	var ctrl := InputEventKey.new()
	ctrl.keycode = KEY_CTRL
	ctrl.physical_keycode = KEY_CTRL
	ctrl.pressed = true
	if setter:
		Input.parse_input_event(ctrl)
		await _frames()
	_window.warp_mouse(target)
	_motion(origin, target, setter)
	await _frames()
	if capture_preview:
		var badge := _window.find_child("GraphDragPreview", true, false) as Control
		if not _need(badge != null, "Display the live declaration drag badge") or not await _capture("variable-drag", Rect2(target - Vector2(30, 36), Vector2(320, 126))):
			return false
	_mouse(target, false, setter)
	if setter:
		ctrl.pressed = false
		Input.parse_input_event(ctrl)
	await _frames()
	return _need(not _window.gui_is_dragging(), "Finish the native declaration drag")


func _capture(file_name: String, crop: Rect2) -> bool:
	await _frames()
	RenderingServer.force_draw()
	var pixels := _window.get_texture().get_image()
	var bounds := Rect2i(_window.get_final_transform() * crop)
	if not _need(Rect2i(Vector2i.ZERO, pixels.get_size()).encloses(bounds) and bounds.has_area(), "Capture a complete viewport region for " + file_name):
		return false
	var output := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	return _need(pixels.get_region(bounds).save_png(output) == OK, "Write " + file_name)


func _frames() -> void:
	for index: int in range(4):
		await get_tree().process_frame


func _need(condition: bool, label: String) -> bool:
	if not condition:
		push_error("Declaration capture failed: " + label)
		get_tree().quit(1)
	return condition
