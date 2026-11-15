# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends EditorPlugin
## Serializes one saved graph from Crimson's live editor widgets and stable wire endpoints.

const LAYOUT_FRAMES := 8
const UNKNOWN_INK := "#a2a4ae"
const ENUM_INK := "#e497ce"
const CLIPBOARD_PREFIX := "Crimson Visual Script Document 1\n"
const CLIPBOARD_TEXT_LIMIT := 4 * 1024 * 1024
const CLIPBOARD_DEPTH_LIMIT := 24
const CLIPBOARD_VALUE_LIMIT := 200000
const CLIPBOARD_NODE_LIMIT := 4096
const CLIPBOARD_WIRE_LIMIT := CLIPBOARD_NODE_LIMIT * 8
const NON_PORTABLE_KINDS := [
	"custom_script", "scene_node", "preload_resource", "load_resource", "create_script_instance", "autoload",
]
const EVENT_NODES := ["ready", "lifecycle", "native_signal", "custom_event", "emit_event"]
const CALL_NODES := ["call_method", "call_function", "call_macro", "create_node", "add_child",
		"print", "macro_entry", "function_entry", "return"]
const VALUE_NODES := ["get_property", "get_variable", "literal", "operator", "scene_node", "self", "select"]
## GraphNode exposes the primary slot color. Match editor_graph.cpp for the Dictionary's second lane.
const LANE_INK: Dictionary[int, String] = {
	TYPE_BOOL: "#e0636b", TYPE_INT: "#69c9bf", TYPE_FLOAT: "#9bcf6d", TYPE_STRING: "#d775b7",
	TYPE_STRING_NAME: "#b78dcf", TYPE_NODE_PATH: "#c99acb", TYPE_OBJECT: "#71a7e4",
	TYPE_ARRAY: "#9494ed", TYPE_DICTIONARY: "#eca36e",
	TYPE_VECTOR2: "#e2bd62", TYPE_VECTOR2I: "#e2bd62", TYPE_VECTOR3: "#e2bd62",
	TYPE_VECTOR3I: "#e2bd62", TYPE_VECTOR4: "#e2bd62", TYPE_VECTOR4I: "#e2bd62",
	TYPE_TRANSFORM2D: "#de9764", TYPE_TRANSFORM3D: "#de9764", TYPE_PROJECTION: "#de9764",
	TYPE_BASIS: "#de9764", TYPE_QUATERNION: "#de9764", TYPE_RECT2: "#e2bd62",
	TYPE_RECT2I: "#e2bd62", TYPE_PLANE: "#e2bd62", TYPE_AABB: "#e2bd62",
	TYPE_RID: "#83b6cb", TYPE_CALLABLE: "#c498e2", TYPE_SIGNAL: "#e58c97", TYPE_COLOR: "#ecc187",
}


## Wait for the native editor plugin to finish registering before opening a graph.
func _enter_tree() -> void:
	_export_graph.call_deferred()


## Load through the normal editor, then measure the actual cards and ports it lays out.
func _export_graph() -> void:
	await _settle()
	while EditorInterface.get_resource_filesystem().is_scanning():
		await get_tree().process_frame
	var resource_path := OS.get_environment("CRIMSON_DOCS_GRAPH_SCRIPT")
	var graph_asset := ResourceLoader.load(resource_path) as Script
	if graph_asset == null or not graph_asset.has_method(&"get_graph"):
		_fail("Cannot load the saved Crimson Visual Script at %s. Check that the source project has the matching addon." % resource_path)
		return
	var scene_path := OS.get_environment("CRIMSON_DOCS_GRAPH_SCENE")
	if not scene_path.is_empty():
		EditorInterface.open_scene_from_path(scene_path)
		await _settle()
		var scene_root := EditorInterface.get_edited_scene_root()
		if scene_root == null or scene_root.scene_file_path != scene_path:
			_fail("Cannot open the saved scene at %s." % scene_path)
			return
	EditorInterface.edit_script(graph_asset, -1, 0, true)
	await _settle()
	var workspace := EditorInterface.get_base_control().find_child("CrimsonVisualScriptWorkspace", true, false) as Control
	var canvas := workspace.find_child("GraphCanvas", true, false) as GraphEdit if workspace != null else null
	if canvas == null or not canvas.is_visible_in_tree():
		_fail("The Crimson Visual Script editor did not open %s." % resource_path)
		return
	var document: Dictionary = graph_asset.call(&"get_graph")
	var graph_name := OS.get_environment("CRIMSON_DOCS_GRAPH_NAME")
	var graph_body := document
	if not graph_name.is_empty():
		var declarations := workspace.find_child("VisualScriptDeclarations", true, false) as Tree
		var definition := _activate_named_graph(declarations, document, graph_name)
		if definition.is_empty():
			return
		graph_body = definition.get("graph", {})
		await _settle()
	var capture := _capture_canvas(canvas, graph_body, "Event Graph" if graph_name.is_empty() else graph_name)
	if capture.is_empty():
		return
	if graph_name.is_empty():
		var clipboard_text := _portable_clipboard(graph_asset, document)
		if not clipboard_text.is_empty():
			capture["clipboard"] = clipboard_text
	else:
		_preview_only("Copy graph is available for the complete Event Graph.")
	var output_path := OS.get_environment("CRIMSON_DOCS_GRAPH_OUTPUT")
	var output_file := FileAccess.open(output_path, FileAccess.WRITE)
	if output_file == null:
		_fail("Cannot write export to %s." % output_path)
		return
	output_file.store_string(JSON.stringify(capture))
	output_file.close()
	print("CRIMSON_GRAPH_EXPORT_COMPLETE")
	get_tree().quit()


## Activate the matching declaration through the same tree action as the editor.
func _activate_named_graph(declarations: Tree, document: Dictionary, graph_name: String) -> Dictionary:
	if declarations == null or declarations.get_root() == null:
		_fail("Cannot find the function and macro declarations.")
		return {}
	var definition: Dictionary = {}
	var matching_section := ""
	for section_name: String in ["functions", "macros"]:
		for record: Dictionary in document.get(section_name, []):
			if String(record.get("name", "")) != graph_name:
				continue
			if not definition.is_empty():
				_fail("More than one function or macro is named %s." % graph_name)
				return {}
			definition = record
			matching_section = section_name
	if definition.is_empty():
		_fail("No function or macro is named %s." % graph_name)
		return {}
	for group: TreeItem in declarations.get_root().get_children():
		if group.get_metadata(0) != matching_section:
			continue
		for item: TreeItem in group.get_children():
			var address: Dictionary = item.get_metadata(0)
			if address.get("id") == definition.get("id"):
				item.select(0)
				declarations.item_activated.emit()
				return definition
	_fail("Cannot activate %s in the declarations panel." % graph_name)
	return {}


## Collect cards in canvas order and translate displayed wires to stable saved IDs.
func _capture_canvas(canvas: GraphEdit, graph_body: Dictionary, graph_title: String) -> Dictionary:
	var records: Dictionary[int, Dictionary] = {}
	for record: Dictionary in graph_body.get("nodes", []):
		records[int(record.get("id", 0))] = record
	var cards: Array[Dictionary] = []
	var pin_maps: Dictionary[StringName, Dictionary] = {}
	for child: Node in canvas.get_children():
		if child is GraphNode and child.has_meta(&"visual_script_node_id"):
			var card := child as GraphNode
			var node_id := int(card.get_meta(&"visual_script_node_id"))
			if not records.has(node_id) or not card.position_offset.is_finite() or not card.size.is_finite() or card.size.x <= 0.0 or card.size.y <= 0.0:
				_fail("Cannot measure the rendered card for node %d." % node_id)
				return {}
			var pin_layout := _card_ports(card)
			cards.append(_card_record(card, node_id, records[node_id], pin_layout.rows))
			pin_maps[card.name] = {"node": str(node_id), "inputs": pin_layout.inputs, "outputs": pin_layout.outputs}
		elif child is GraphFrame and String(child.name).begins_with("GraphComment_"):
			cards.append(_comment_record(child))
	for node_id: int in records:
		if node_id > 0 and not pin_maps.has(StringName("GraphNode_%s" % node_id)):
			_fail("Crimson did not render the saved card for node %d." % node_id)
			return {}
	var edges: Array[Dictionary] = []
	for connection: Dictionary in canvas.get_connection_list():
		var source: Dictionary = pin_maps.get(connection.from_node, {})
		var target: Dictionary = pin_maps.get(connection.to_node, {})
		if source.is_empty() or target.is_empty() or not source.outputs.has(connection.from_port) or not target.inputs.has(connection.to_port):
			_fail("A displayed wire does not resolve to its saved node and pin IDs.")
			return {}
		var start_pin: Dictionary = source.outputs[connection.from_port]
		var end_pin: Dictionary = target.inputs[connection.to_port]
		edges.append({
			"from": {"node": source.node, "pin": start_pin.id},
			"to": {"node": target.node, "pin": end_pin.id},
			"kind": start_pin.kind, "color": start_pin.color,
		})
	return {"version": 1, "title": graph_title, "nodes": cards, "edges": edges}


## Identify visual styles from the card and authored roles from the matching saved record.
func _card_record(card: GraphNode, node_id: int, record: Dictionary, rows: Array[Dictionary]) -> Dictionary:
	var kind := String(record.get("kind", ""))
	var card_style := "standard"
	var card_title := card.title
	if card.has_meta(&"visual_script_routing_dot"):
		card_style = "reroute"
		card_title = "Reroute"
	elif not card.get_titlebar_hbox().visible:
		card_style = "compact-value"
		if not rows.is_empty() and rows[0].has("output"):
			card_title = rows[0].output.label
	elif kind == "set_variable":
		card_style = "variable-setter"
	return {
		"id": str(node_id), "kind": kind, "title": card_title, "style": card_style, "role": _card_role(kind, record),
		"x": card.position_offset.x, "y": card.position_offset.y, "width": card.size.x, "height": card.size.y,
		"rows": rows, "disabled": bool(record.get("disabled", false)),
	}


## Export comment frames as independently positioned, non-connectable elements.
func _comment_record(frame: GraphFrame) -> Dictionary:
	return {
		"id": "comment:" + String(frame.name).trim_prefix("GraphComment_"),
		"kind": "comment", "title": frame.title, "style": "comment", "role": "control",
		"x": frame.position_offset.x, "y": frame.position_offset.y,
		"width": frame.size.x, "height": frame.size.y, "rows": [],
	}


## Match the editor's titlebar role for standard cards.
func _card_role(kind: String, record: Dictionary) -> String:
	if kind in EVENT_NODES:
		return "event"
	if kind == "custom_script":
		return "custom-code"
	if kind in CALL_NODES:
		var member: Dictionary = record.get("member", {})
		return "value" if member.get("const", false) else "call"
	return "value" if kind in VALUE_NODES else "control"


## Pair visible inputs and outputs by their native slot, retaining one-sided rows and socket positions.
func _card_ports(card: GraphNode) -> Dictionary:
	var slots: Dictionary[int, Dictionary] = {}
	var input_pins: Dictionary[int, Dictionary] = {}
	var output_pins: Dictionary[int, Dictionary] = {}
	for outgoing: bool in [false, true]:
		var count := card.get_output_port_count() if outgoing else card.get_input_port_count()
		for port_index: int in range(count):
			var slot_index := card.get_output_port_slot(port_index) if outgoing else card.get_input_port_slot(port_index)
			var port_row := card.get_child(slot_index)
			var entry := _read_pin(card, port_row, slot_index, outgoing)
			var row: Dictionary = slots.get(slot_index, {})
			var socket := card.get_output_port_position(port_index) if outgoing else card.get_input_port_position(port_index)
			row["y"] = socket.y
			if outgoing:
				row["output"] = entry
				output_pins[port_index] = entry
			else:
				row["input"] = entry
				input_pins[port_index] = entry
				var default_text := _row_default(port_row)
				if not default_text.is_empty():
					row["default"] = default_text
			slots[slot_index] = row
	var ordered_slots := slots.keys()
	ordered_slots.sort()
	var rows: Array[Dictionary] = []
	for slot_index: int in ordered_slots:
		rows.append(slots[slot_index])
	return {"rows": rows, "inputs": input_pins, "outputs": output_pins}


## Read the displayed pin label, type and color while retaining its stable contract identity.
func _read_pin(card: GraphNode, port_row: Node, slot_index: int, outgoing: bool) -> Dictionary:
	var contract: Dictionary = card.get_slot_metadata_right(slot_index) if outgoing else card.get_slot_metadata_left(slot_index)
	var presentation_key := &"crimson_output_presentation" if outgoing else &"crimson_input_presentation"
	var descriptor: Dictionary = port_row.get_meta(presentation_key, contract)
	var caption_key := &"crimson_output_caption" if outgoing else &"crimson_input_caption"
	var caption := String(port_row.get_meta(caption_key, descriptor.get("label", "")))
	var execution := bool(contract.get("exec", false))
	var color_value := card.get_slot_color_right(slot_index) if outgoing else card.get_slot_color_left(slot_index)
	var pin_type := int(descriptor.get("type", TYPE_NIL))
	var pin_shape := _pin_shape(pin_type, descriptor)
	var pin_type_name := "Execution" if execution else _pin_type_name(port_row, outgoing, caption, pin_type)
	var entry := {
		"id": String(contract.get("id", "")), "label": caption, "type": pin_type_name,
		"kind": "execution" if execution else "data", "shape": pin_shape, "color": "#" + color_value.to_html(false),
		"showLabel": _has_pin_label(port_row, outgoing, execution),
	}
	if pin_shape == "dictionary":
		entry["secondaryColor"] = _lane_color(descriptor.get("value", {}))
	return entry


## Use the editor's type tooltip, including resolved collection lanes and object class names.
func _pin_type_name(port_row: Node, outgoing: bool, caption: String, pin_type: int) -> String:
	var hint_key := &"crimson_output_hint" if outgoing else &"crimson_input_hint"
	var hint := String(port_row.get_meta(hint_key, ""))
	var display_type := hint.get_slice("\n", 0 if caption.is_empty() else 1)
	if display_type.is_empty():
		return "Variant" if pin_type == TYPE_NIL else type_string(pin_type)
	return display_type + " or null" if hint.contains("\nMay be null.") else display_type


## Export the socket shape used by the renderer, including Godot's packed array types.
func _pin_shape(pin_type: int, descriptor: Dictionary) -> String:
	if not String(descriptor.get("enum_type", "")).is_empty():
		return "enum"
	if pin_type == TYPE_DICTIONARY:
		return "dictionary"
	return "array" if pin_type == TYPE_ARRAY or pin_type >= TYPE_PACKED_BYTE_ARRAY else "scalar"


## Resolve the value lane of a Dictionary with the same neutral fallback as Crimson.
func _lane_color(lane: Dictionary) -> String:
	var pin_type := int(lane.get("type", TYPE_NIL))
	if not String(lane.get("enum_type", "")).is_empty():
		return ENUM_INK
	if pin_type >= TYPE_PACKED_BYTE_ARRAY:
		return LANE_INK[TYPE_ARRAY]
	return LANE_INK.get(pin_type, UNKNOWN_INK)


## Preserve the editor's hidden In/Then and Reroute captions.
func _has_pin_label(port_row: Node, outgoing: bool, execution: bool) -> bool:
	var direction_key := &"crimson_flow_hover_output" if execution else &"crimson_pin_output"
	for child: Node in port_row.get_children():
		if child is Label and child.is_visible_in_tree() and child.has_meta(direction_key) and child.get_meta(direction_key) == outgoing:
			return true
	return false


## Read the currently rendered literal control without inventing a default for a wired input.
func _row_default(port_row: Node) -> String:
	for child: Node in port_row.get_children():
		if child is Control and child.is_visible_in_tree() and (String(child.name).begins_with("Literal_") or child.name == &"PrintMessage"):
			var fields := PackedStringArray()
			_read_literal(child, fields)
			return ", ".join(fields)
	return ""


## Use literal display values so enum labels, resources and vectors match the visible editor.
func _read_literal(field: Control, values: PackedStringArray) -> void:
	if not field.is_visible_in_tree():
		return
	if field is LineEdit:
		if not field.text.is_empty():
			values.append(field.text)
	elif field is CheckBox:
		if field.get_accessibility_description() != "No Boolean value set.":
			values.append(str(field.button_pressed))
	elif field is Button:
		if not field.text.is_empty():
			values.append(field.text)
	else:
		for child: Node in field.get_children():
			if child is Control:
				_read_literal(child, values)


## Serialize the complete self-contained script in the native paste command's versioned format.
func _portable_clipboard(graph_asset: Script, document: Dictionary) -> String:
	var issue := _graph_body_issue(document)
	if issue.is_empty():
		for section_name: String in ["functions", "macros"]:
			for declaration: Dictionary in document.get(section_name, []):
				issue = _graph_body_issue(declaration.get("graph"))
				if not issue.is_empty():
					break
			if not issue.is_empty():
				break
	if not issue.is_empty():
		_preview_only(issue)
		return ""
	var base_class := StringName(graph_asset.call(&"get_graph_base"))
	var envelope := {"base": base_class, "document": document}
	var remaining: Array[int] = [CLIPBOARD_VALUE_LIMIT]
	issue = _portability_issue(envelope, 0, remaining)
	if not issue.is_empty():
		_preview_only(issue)
		return ""
	var encoded := Marshalls.variant_to_base64(envelope, false)
	if encoded.is_empty():
		_preview_only("Godot could not serialize the clipboard document.")
		return ""
	if CLIPBOARD_PREFIX.length() + encoded.length() > CLIPBOARD_TEXT_LIMIT:
		_preview_only("The document exceeds Crimson's clipboard size limit.")
		return ""
	return CLIPBOARD_PREFIX + encoded


## Portable documents carry each function and macro body along with the Event Graph.
func _graph_body_issue(body: Variant) -> String:
	if not body is Dictionary or not body.get("nodes") is Array or not body.get("connections") is Array:
		return "A graph body does not have saved node and connection lists."
	var nodes: Array = body.nodes
	if nodes.size() > CLIPBOARD_NODE_LIMIT or body.connections.size() > CLIPBOARD_WIRE_LIMIT:
		return "A graph body exceeds Crimson's clipboard node or wire limits."
	for record: Variant in nodes:
		if not record is Dictionary:
			return "A graph body contains a malformed saved node."
		var kind_value: Variant = record.get("kind")
		var kind := String(kind_value) if kind_value is String or kind_value is StringName else ""
		if kind in NON_PORTABLE_KINDS or (kind == "singleton" and record.get("source") == &"autoload"):
			return "The graph contains a %s card that depends on the source project." % kind
	return ""


## Reject data that can only be understood with code, objects, or assets from the source project.
func _portability_issue(saved_value: Variant, depth: int, remaining: Array[int]) -> String:
	remaining[0] -= 1
	if depth > CLIPBOARD_DEPTH_LIMIT or remaining[0] < 0:
		return "The document exceeds Crimson's clipboard value limits."
	match typeof(saved_value):
		TYPE_OBJECT, TYPE_CALLABLE, TYPE_SIGNAL, TYPE_RID:
			return "The graph contains a live object, callable, signal, or RID value."
		TYPE_ARRAY:
			var values: Array = saved_value
			if values.get_typed_builtin() == TYPE_OBJECT:
				return "The graph contains an Array of objects."
			for element: Variant in values:
				var issue := _portability_issue(element, depth + 1, remaining)
				if not issue.is_empty():
					return issue
		TYPE_DICTIONARY:
			var fields: Dictionary = saved_value
			var key_type := fields.get_typed_key_builtin()
			if key_type == TYPE_OBJECT or fields.get_typed_value_builtin() == TYPE_OBJECT:
				return "The graph contains a Dictionary typed to store objects."
			if key_type == TYPE_NIL or key_type == TYPE_STRING or key_type == TYPE_STRING_NAME:
				if fields.has("script_path") or _is_asset_reference(fields):
					return "The graph contains a saved asset or project script reference."
			for key: Variant in fields:
				var issue := _portability_issue(key, depth + 1, remaining)
				if issue.is_empty():
					issue = _portability_issue(fields[key], depth + 1, remaining)
				if not issue.is_empty():
					return issue
	return ""


## Recognize the same canonical resource path and optional UID as Crimson's saved asset decoder.
func _is_asset_reference(fields: Dictionary) -> bool:
	var asset_path: Variant = fields.get("path")
	if not asset_path is String or not fields.get("uid", "") is String:
		return false
	if not asset_path.begins_with("res://") or asset_path.get_file().is_empty() or asset_path != asset_path.simplify_path():
		return false
	var relative := String(asset_path).trim_prefix("res://")
	return relative != ".." and not relative.begins_with("../") and not relative.contains(":")


## Print the reason why the exported preview does not offer a clipboard action.
func _preview_only(reason: String) -> void:
	printerr("Crimson Graph Export: Preview available without Copy graph. " + reason)


## Allow Godot to complete deferred container layout and native wire attachment.
func _settle() -> void:
	for frame_index: int in range(LAYOUT_FRAMES):
		await get_tree().process_frame


## Terminate the isolated editor with a diagnostic and no published graph.
func _fail(reason: String) -> void:
	push_error(reason)
	get_tree().quit(1)
