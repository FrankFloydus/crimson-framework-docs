# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends RefCounted
## Provides isolated editor captures for graph declarations and the first lesson.


## Describe each graph using the same node records the editor saves.
func examples() -> Dictionary:
	return {
		"on-ready": {
			"nodes": [_node(1, &"ready", Vector2(275, 200))],
		},
		"variable": {
			"variables": [{"id": 1, "name": "message", "pin": _pin(&"value", "Value", TYPE_STRING), "value": "Graph ready"}],
			"nodes": [
				_node(1, &"get_variable", Vector2(275, 229), {"variable": 1, "scope": &"instance"}),
				_node(2, &"set_variable", Vector2(470, 200), {
					"variable": 1, "scope": &"instance", "values": {&"value": "Graph ready"},
				}),
			],
		},
		"call-function": {
			"functions": [_format_function()],
			"nodes": [_node(1, &"call_function", Vector2(275, 200), {
				"definition": 1, "values": {&"message": "Door unlocked"},
			})],
		},
		"call-macro": {
			"macros": [_route_macro()],
			"nodes": [_node(1, &"call_macro", Vector2(275, 200), {"definition": 1})],
		},
		"custom-event": {
			"events": [{"id": 1, "name": "alarm_raised", "inputs": [_pin(&"location", "Location", TYPE_STRING)]}],
			"nodes": [
				_node(1, &"emit_event", Vector2(275, 200), {
					"definition": 1, "values": {&"location": "Engine room"},
				}),
				_node(2, &"custom_event", Vector2(550, 200), {"definition": 1}),
			],
		},
		"custom-script": {
			"nodes": [_node(1, &"custom_script", Vector2(275, 200), {
				"title": "Clamp Supplies",
				"inputs": [_pin(&"input_1", "amount", TYPE_INT)],
				"outputs": [_pin(&"output_1", "remaining", TYPE_INT)],
				"values": {&"input_1": -2},
				"code": "remaining = maxi(amount, 0)",
			})],
		},
		"first-graph": {
			"nodes": [
				_node(1, &"ready", Vector2(220, 200)),
				_node(2, &"print", Vector2(497, 200), {"message": "Graph ready"}),
			],
			"connections": [_wire(1, &"then", 2, &"in")],
		},
		"first-graph-value": {
			"nodes": [
				_node(1, &"ready", Vector2(220, 200)),
				_node(2, &"print", Vector2(497, 200)),
				_node(3, &"literal", Vector2(220, 345), {
					"pin": _pin(&"value", "Value", TYPE_STRING), "values": {&"value": "Graph ready"},
				}),
			],
			"connections": [_wire(1, &"then", 2, &"in"), _wire(3, &"result", 2, &"message")],
		},
	}


## Give the photographic example a complete function signature and body.
func _format_function() -> Dictionary:
	return {
		"id": 1, "name": "status_message",
		"inputs": [_pin(&"message", "Message", TYPE_STRING)],
		"outputs": [_pin(&"text", "Text", TYPE_STRING)],
		"graph": {
			"nodes": [
				_node(1, &"function_entry", Vector2.ZERO, {"definition": 1}),
				_node(2, &"return", Vector2(260, 0), {"definition": 1}),
			],
			"connections": [_wire(1, &"then", 2, &"in"), _wire(1, &"message", 2, &"text")],
		},
	}


## Show both declared macro exits and a valid path to each one.
func _route_macro() -> Dictionary:
	return {
		"id": 1, "name": "route_access",
		"inputs": [_pin(&"allowed", "Allowed", TYPE_BOOL)],
		"outputs": [_execution(&"accepted", "Accepted"), _execution(&"denied", "Denied")],
		"graph": {
			"nodes": [
				_node(1, &"macro_entry", Vector2.ZERO, {"definition": 1}),
				_node(2, &"branch", Vector2(240, 0)),
				_node(3, &"return", Vector2(480, 0), {"definition": 1}),
			],
			"connections": [
				_wire(1, &"then", 2, &"in"), _wire(1, &"allowed", 2, &"condition"),
				_wire(2, &"true", 3, &"accepted"), _wire(2, &"false", 3, &"denied"),
			],
		},
	}


## Define a labeled data pin.
func _pin(pin_id: StringName, label: String, data_type: int) -> Dictionary:
	return {"id": pin_id, "label": label, "type": data_type}


## Define one named control-flow route.
func _execution(pin_id: StringName, label: String) -> Dictionary:
	return {"id": pin_id, "label": label, "type": TYPE_NIL, "exec": true}


## Put an editor card at a known position with optional node properties.
func _node(node_id: int, kind: StringName, position: Vector2, fields: Dictionary = {}) -> Dictionary:
	var record := {"id": node_id, "kind": kind, "position": position}
	record.merge(fields)
	return record


## Join stable pin identifiers for a saved graph record.
func _wire(source: int, output: StringName, destination: int, input_pin: StringName) -> Dictionary:
	return {"from": source, "from_pin": output, "to": destination, "to_pin": input_pin}
