# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Run the shipped graph editor commands and capture their results.

const WINDOW_SIZE := Vector2i(1920, 1080)
const GRAPH_MARGIN := 32.0

var _window: Window
var _workspace: Control
var _canvas: GraphEdit
var _graph_script: Script


func _enter_tree() -> void:
	_capture_all.call_deferred()


func _capture_all() -> void:
	await _settle()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	_window = EditorInterface.get_base_control().get_window()
	var bounds := DisplayServer.screen_get_usable_rect(DisplayServer.SCREEN_PRIMARY)
	_window.size = WINDOW_SIZE.min(bounds.size - Vector2i(48, 96))
	_window.position = bounds.position + (bounds.size - _window.size) / 2

	if "--wiring-only" not in OS.get_cmdline_user_args():
		if not (await _capture_straighten() and await _capture_alignment() and await _capture_arrange() and await _capture_find()):
			get_tree().quit(1)
			return
	if not (await _capture_auto_insert() and await _capture_auto_connect() and await _capture_multi_connect()):
		get_tree().quit(1)
		return
	print("CRIMSON_GRAPH_TOOLS_CAPTURED")
	get_tree().quit()


func _capture_straighten() -> bool:
	var definition := {
		"version": 1,
		"nodes": [_card(1, &"ready", Vector2(128, 192)), _print_card(2, Vector2(492, 300), "Console ready")],
		"connections": [_wire(1, &"then", 2, &"in")],
	}
	if not await _open_graph("straighten", definition):
		return false
	var tools := _workspace.find_child("GraphTools", true, false) as MenuButton
	if not _require(tools != null, "locate Graph Tools"):
		return false
	tools.show_popup()
	if not await _capture(tools.get_popup(), "graph-tools-menu"):
		return false
	tools.get_popup().hide()
	_select([1, 2])
	var ready := _card_widget(1)
	var report := _card_widget(2)
	var saved_x := report.position_offset.x
	var original_bounds := _card_bounds([1, 2])
	if not await _capture_cards("straighten-before", original_bounds):
		return false
	_press(KEY_Q)
	await _settle()
	ready = _card_widget(1)
	report = _card_widget(2)
	var output_y := ready.position_offset.y + ready.get_output_port_position(0).y
	var input_y := report.position_offset.y + report.get_input_port_position(0).y
	if not _require(absf(output_y - input_y) < 1.0 and is_equal_approx(report.position_offset.x, saved_x), "Q straightens the execution wire without changing X"):
		return false
	return await _capture_cards("straighten-after", original_bounds.merge(_card_bounds([1, 2])))


func _capture_alignment() -> bool:
	var definition := {
		"version": 1,
		"nodes": [_card(1, &"ready", Vector2(224, 144)), _print_card(2, Vector2(476, 320), "Console ready")],
		"connections": [_wire(1, &"then", 2, &"in")],
	}
	if not await _open_graph("align", definition):
		return false
	_select([1, 2])
	var original_bounds := _card_bounds([1, 2])
	if not await _capture_cards("align-before", original_bounds):
		return false
	var card := _card_widget(1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_RIGHT
	click.position = card.global_position + Vector2(22, 14)
	click.global_position = click.position
	click.pressed = true
	_window.push_input(click, true)
	await _settle()
	var context := _workspace.find_child("GraphContextMenu", true, false) as PopupMenu
	var alignment := _workspace.find_child("GraphAlignmentMenu", true, false) as PopupMenu
	if not _require(context != null and context.visible and alignment != null, "open the selected nodes' context menu"):
		return false
	alignment.popup(Rect2i(context.position + Vector2i(context.size.x, 0), alignment.get_contents_minimum_size()))
	if not await _capture(alignment, "alignment-menu"):
		return false
	if not _choose(alignment, "Align Left"):
		return false
	alignment.hide()
	context.hide()
	await _settle()
	if not _require(is_equal_approx(_card_widget(1).position_offset.x, _card_widget(2).position_offset.x), "Align Left matches the selected cards' left edges"):
		return false
	return await _capture_cards("align-after", original_bounds.merge(_card_bounds([1, 2])))


func _capture_arrange() -> bool:
	var definition := {
		"version": 1,
		"nodes": [
			_card(1, &"ready", Vector2(150, 354)),
			_card(2, &"branch", Vector2(454, 258)),
			_print_card(3, Vector2(234, 108), "Door unlocked"),
			_print_card(4, Vector2(602, 440), "Door locked"),
		],
		"connections": [_wire(1, &"then", 2, &"in"), _wire(2, &"true", 3, &"in"), _wire(2, &"false", 4, &"in")],
	}
	if not await _open_graph("arrange", definition):
		return false
	_select([1, 2, 3, 4])
	var original_bounds := _card_bounds([1, 2, 3, 4])
	original_bounds.size.x += 64.0
	if not await _capture_cards("arrange-before", original_bounds):
		return false
	_press(KEY_R, true)
	await _settle()
	var ready_x := _card_widget(1).position_offset.x
	var branch_x := _card_widget(2).position_offset.x
	var unlocked_x := _card_widget(3).position_offset.x
	var locked_x := _card_widget(4).position_offset.x
	if not _require(ready_x < branch_x and branch_x < unlocked_x and is_equal_approx(locked_x, unlocked_x), "Alt+R places both branch destinations in the next column"):
		return false
	return await _capture_cards("arrange-after", original_bounds.merge(_card_bounds([1, 2, 3, 4])))


func _capture_find() -> bool:
	var definition := {
		"version": 1,
		"nodes": [_card(1, &"ready", Vector2(112, 632)), _print_card(2, Vector2(454, 632), "Door controller ready")],
		"connections": [_wire(1, &"then", 2, &"in")],
		"functions": [{"id": 1, "name": &"report_door_status", "graph": {
			"nodes": [_card(1, &"function_entry", Vector2(140, 220), {"definition": 1}), _print_card(2, Vector2(415, 220), "Door ready")],
			"connections": [_wire(1, &"then", 2, &"in")],
		}}],
	}
	if not await _open_graph("find", definition):
		return false
	var query := _workspace.find_child("GraphFindQuery", true, false) as LineEdit
	var results := _workspace.find_child("GraphFindResults", true, false) as Tree
	if not _require(query != null and results != null, "locate the toolbar search and its results"):
		return false
	query.grab_focus()
	query.text = "print"
	query.text_changed.emit(query.text)
	await _settle()
	var root := results.get_root()
	if not _require(results.is_visible_in_tree() and root != null and root.get_child_count() == 2 and
			_card_widget(1).modulate.a < _card_widget(2).modulate.a, "show both Print results and dim On Ready"):
		return false
	var workspace_bounds := _workspace.get_global_rect()
	if not await _capture(_window, "find-in-script", workspace_bounds):
		return false
	root.get_child(1).select(0)
	query.text_submitted.emit(query.text)
	await _settle()
	if not _require(_card_widget(1).title != "On Ready" and _card_widget(2).selected, "open the function's result and select its Print card"):
		return false
	var target := _card_widget(2).get_global_rect()
	workspace_bounds.size.x = _canvas.get_global_rect().end.x - workspace_bounds.position.x
	workspace_bounds.size.y = minf(workspace_bounds.size.y, target.end.y - workspace_bounds.position.y + GRAPH_MARGIN)
	return await _capture(_window, "find-result", workspace_bounds)


func _capture_auto_insert() -> bool:
	var direct := _wire(1, &"then", 2, &"in")
	var definition := {
		"version": 1,
		"nodes": [
			_card(1, &"ready", Vector2(96, 232)), _print_card(2, Vector2(636, 232), "Door unlocked"),
			_card(3, &"branch", Vector2(366, 435)),
		],
		"connections": [direct],
	}
	if not await _open_graph("auto-insert", definition):
		return false
	var splice := [_wire(1, &"then", 3, &"in"), _wire(3, &"true", 2, &"in")]
	var start := _card_widget(3).global_position + Vector2(40, 12)
	var finish := start + Vector2(0, -172)
	await _start_drag(start, finish)
	if not _require(_saved_wires().has(direct) and _displayed_wire(1, 3) and _displayed_wire(3, 2)
		and not _displayed_wire(1, 2), "preview two splice wires and hide the original while preserving the saved path"):
		return false
	var bounds := _card_bounds([1, 2, 3])
	if not await _capture_cards("auto-insert-preview", bounds):
		return false
	await _end_drag(finish)
	if not _require(_saved_wires().size() == 2 and _saved_wires().has(splice[0]) and _saved_wires().has(splice[1]),
		"commit the splice through Branch True on release"):
		return false
	return await _capture_cards("auto-insert-result", bounds.merge(_card_bounds([1, 2, 3])))


func _capture_auto_connect() -> bool:
	var definition := {
		"version": 1,
		"nodes": [_card(1, &"ready", Vector2(128, 232)), _print_card(2, Vector2(560, 342), "Console ready")],
		"connections": [],
	}
	if not await _open_graph("auto-connect", definition):
		return false
	if not await _enable_graph_tool("Turn On Auto Connect"):
		return false
	var start := _card_widget(2).global_position + Vector2(40, 12)
	var finish := start + Vector2(-244, -88)
	await _start_drag(start, finish)
	if not _require(_saved_wires().is_empty() and _displayed_wire(1, 2), "preview the Ready to Print wire before committing it"):
		return false
	var bounds := _card_bounds([1, 2])
	if not await _capture_cards("auto-connect-preview", bounds):
		return false
	await _end_drag(finish)
	if not _require(_saved_wires().has(_wire(1, &"then", 2, &"in")), "commit the Ready to Print wire on release"):
		return false
	return await _capture_cards("auto-connect-result", bounds.merge(_card_bounds([1, 2])))


func _capture_multi_connect() -> bool:
	var definition := {
		"version": 1,
		"nodes": [
			_card(1, &"ready", Vector2(112, 224)),
			_print_card(2, Vector2(410, 240), ""), _print_card(3, Vector2(695, 380), ""),
			_card(4, &"literal", Vector2(112, 404), {
				"pin": {"id": &"value", "label": "Value", "type": TYPE_STRING},
				"values": {&"value": "Sector online"},
			}),
		],
		"connections": [_wire(1, &"then", 2, &"in"), _wire(2, &"then", 3, &"in")],
	}
	if not await _open_graph("multi-connect", definition):
		return false
	if not await _enable_graph_tool("Turn On Click Multi-Connect"):
		return false
	var source := _card_widget(4)
	_click(source.global_position + source.get_output_port_position(0))
	var first := _card_widget(2)
	_click(first.global_position + first.get_input_port_position(1))
	await _settle()
	var next := _card_widget(3)
	var target := next.global_position + next.get_input_port_position(1)
	var motion := InputEventMouseMotion.new()
	motion.position = target - Vector2(24, 5)
	motion.global_position = motion.position
	_window.push_input(motion, true)
	var bounds := _card_bounds([1, 2, 3, 4])
	if not _require(_saved_wires().has(_wire(4, &"result", 2, &"message")) and not _displayed_wire(4, 3), "connect the first Message and keep a preview for the second"):
		return false
	if not await _capture_cards("multi-connect-preview", bounds):
		return false
	_click(target)
	await _settle()
	_press(KEY_ESCAPE)
	await _settle()
	if not _require(_saved_wires().has(_wire(4, &"result", 2, &"message")) and _saved_wires().has(_wire(4, &"result", 3, &"message")), "commit both Message wires in one click multi-connect session"):
		return false
	return await _capture_cards("multi-connect-result", bounds.merge(_card_bounds([1, 2, 3, 4])))


func _enable_graph_tool(label: String) -> bool:
	var tools := _workspace.find_child("GraphTools", true, false) as MenuButton
	if not _require(tools != null, "find the Graph Tools toolbar menu"):
		return false
	tools.show_popup()
	await _settle()
	var applied := _choose(tools.get_popup(), label)
	tools.get_popup().hide()
	await _settle()
	return applied


func _saved_wires() -> Array:
	var saved: Dictionary = _graph_script.call(&"get_graph")
	return saved.connections


func _displayed_wire(source: int, target: int) -> bool:
	for wire: Dictionary in _canvas.get_connection_list():
		if wire.from_node == _card_widget(source).name and wire.to_node == _card_widget(target).name:
			return true
	return false


func _start_drag(start: Vector2, finish: Vector2) -> void:
	_mouse_button(start, true)
	for step: int in range(1, 5):
		var motion := InputEventMouseMotion.new()
		motion.position = start.lerp(finish, step / 4.0)
		motion.global_position = motion.position
		motion.relative = (finish - start) / 4.0
		motion.button_mask = MOUSE_BUTTON_MASK_LEFT
		_window.push_input(motion, true)
		await get_tree().process_frame
	await _settle()


func _end_drag(finish: Vector2) -> void:
	_mouse_button(finish, false)
	await _settle()
	_canvas.set_selected(null)


func _mouse_button(point: Vector2, pressed: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.position = point
	button.global_position = point
	button.pressed = pressed
	button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	_window.push_input(button, true)


func _click(point: Vector2) -> void:
	_mouse_button(point, true)
	_mouse_button(point, false)


func _open_graph(file_name: String, definition: Dictionary) -> bool:
	var graph_script := ClassDB.instantiate(&"VisualScript") as Script
	if not _require(graph_script != null, "register the installed Visual Script addon"):
		return false
	graph_script.call(&"set_graph_base", &"Node")
	graph_script.call(&"set_graph", definition)
	var path := "res://%s.crimsonscript" % file_name
	if not _require(ResourceSaver.save(graph_script, path) == OK, "save " + path):
		return false
	graph_script.take_over_path(path)
	EditorInterface.edit_script(graph_script, -1, 0, true)
	_graph_script = graph_script
	await _settle()
	_workspace = _window.find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	_canvas = _workspace.find_child("GraphCanvas", true, false) as GraphEdit if _workspace != null else null
	if not _require(_canvas != null and _canvas.is_visible_in_tree(), "open " + file_name):
		return false
	_canvas.scroll_offset = Vector2.ZERO
	await _settle()
	return true


func _select(ids: Array[int]) -> void:
	for node_id: int in ids:
		_card_widget(node_id).selected = true
	_canvas.grab_focus()


func _press(code: Key, alt: bool = false) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.pressed = true
	event.alt_pressed = alt
	Input.parse_input_event(event)


func _choose(menu: PopupMenu, label: String) -> bool:
	for index: int in range(menu.item_count):
		if menu.get_item_text(index) == label:
			menu.id_pressed.emit(menu.get_item_id(index))
			return true
	return _require(false, "find " + label)


func _card(node_id: int, kind: StringName, location: Vector2, fields: Dictionary = {}) -> Dictionary:
	var card := {"id": node_id, "kind": kind, "position": location}
	card.merge(fields)
	return card


func _print_card(node_id: int, location: Vector2, message: String) -> Dictionary:
	return _card(node_id, &"print", location, {"message": message})


func _wire(source: int, outgoing: StringName, target: int, incoming: StringName) -> Dictionary:
	return {"from": source, "from_pin": outgoing, "to": target, "to_pin": incoming}


func _card_widget(node_id: int) -> GraphNode:
	return _canvas.get_node_or_null(NodePath("GraphNode_%d" % node_id)) as GraphNode


func _card_bounds(ids: Array[int]) -> Rect2:
	var bounds := _card_widget(ids[0]).get_global_rect()
	for node_id: int in ids:
		bounds = bounds.merge(_card_widget(node_id).get_global_rect())
	return bounds


func _capture_cards(file_name: String, bounds: Rect2) -> bool:
	var region := bounds.grow(GRAPH_MARGIN)
	if not _require(_canvas.get_global_rect().encloses(region), "keep every card in frame for " + file_name):
		return false
	return await _capture(_window, file_name, region)


func _capture(surface: Window, file_name: String, bounds: Rect2 = Rect2()) -> bool:
	await _settle()
	RenderingServer.force_draw()
	var image := surface.get_texture().get_image()
	if not _require(image != null and not image.is_empty(), "read the rendered viewport for " + file_name):
		return false
	if bounds.has_area():
		var pixels := Rect2i(surface.get_final_transform() * bounds)
		if not _require(Rect2i(Vector2i.ZERO, image.get_size()).encloses(pixels), "verify the image crop for " + file_name):
			return false
		image = image.get_region(pixels)
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	return _require(image.save_png(path) == OK, "write " + file_name)


func _settle() -> void:
	for frame: int in range(5):
		await get_tree().process_frame


func _require(condition: bool, reason: String) -> bool:
	if not condition:
		push_error("Graph Tools capture failed. Cannot " + reason + ".")
	return condition
