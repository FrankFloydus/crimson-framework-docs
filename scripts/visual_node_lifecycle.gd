# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends RefCounted
## Defines engine callback cards and two runnable motion graphs for the reference.

const BEACON_SPEED := 1.5
const LIFT_SPEED := 2.0


## Supply the editor's saved record format for each image.
func examples() -> Dictionary:
	return {
		"on-enter-tree": _callback_card(&"_enter_tree", "On Enter Tree"),
		"on-exit-tree": _callback_card(&"_exit_tree", "On Exit Tree"),
		"on-process": _callback_card(&"_process", "On Process"),
		"on-physics-process": _callback_card(&"_physics_process", "On Physics Process"),
		"on-input": _callback_card(&"_input", "On Input"),
		"on-shortcut-input": _callback_card(&"_shortcut_input", "On Shortcut Input"),
		"on-unhandled-key-input": _callback_card(&"_unhandled_key_input", "On Unhandled Key Input"),
		"on-unhandled-input": _callback_card(&"_unhandled_input", "On Unhandled Input"),
		"on-process-beacon": beacon_graph(),
		"on-physics-process-lift": lift_graph(),
	}


## Rotate the owner by the desired radians per second times each frame's Delta.
func beacon_graph() -> Dictionary:
	return {
		"version": 1,
		"base": &"Node3D",
		"nodes": [
			_callback(&"_process", Vector2(138, 172)),
			_multiply(Vector2(358, 287), BEACON_SPEED),
			_method(3, Vector2(565, 172), &"Node3D", &"rotate_y", [
				_pin(&"arg_0", "Angle", TYPE_FLOAT),
			]),
		],
		"connections": [
			_wire(1, &"then", 3, &"in"),
			_wire(1, &"delta", 2, &"a"),
			_wire(2, &"result", 3, &"arg_0"),
		],
		"titles": {1: "On Process", 2: "Multiply", 3: "Rotate Y"},
	}


## Move the owner up by the desired meters per second times each physics tick's Delta.
func lift_graph() -> Dictionary:
	return {
		"version": 1,
		"base": &"AnimatableBody3D",
		"nodes": [
			_callback(&"_physics_process", Vector2(115, 168)),
			_multiply(Vector2(330, 317), LIFT_SPEED),
			_node(3, &"make_value", Vector2(518, 317), {"value_type": TYPE_VECTOR3}),
			_method(4, Vector2(748, 168), &"PhysicsBody3D", &"move_and_collide", [
				_pin(&"arg_0", "Motion", TYPE_VECTOR3),
				_pin(&"arg_1", "Test Only", TYPE_BOOL).merged({"default": false}),
				_pin(&"arg_2", "Safe Margin", TYPE_FLOAT).merged({"default": 0.001}),
				_pin(&"arg_3", "Recovery As Collision", TYPE_BOOL).merged({"default": false}),
				_pin(&"arg_4", "Max Collisions", TYPE_INT).merged({"default": 1}),
			], _pin(&"result", "Result", TYPE_OBJECT).merged({"class": &"KinematicCollision3D"})),
		],
		"connections": [
			_wire(1, &"then", 4, &"in"),
			_wire(1, &"delta", 2, &"a"),
			_wire(2, &"result", 3, &"y"),
			_wire(3, &"value", 4, &"arg_0"),
		],
		"titles": {1: "On Physics Process", 2: "Multiply", 3: "Make Vector3", 4: "Move And Collide"},
	}


func _callback_card(callback: StringName, node_title: String) -> Dictionary:
	return {"nodes": [_callback(callback, Vector2(275, 200))], "titles": {1: node_title}}


func _callback(callback: StringName, position: Vector2) -> Dictionary:
	return _node(1, &"lifecycle", position, {"callback": callback})


func _multiply(position: Vector2, rate: float) -> Dictionary:
	return _node(2, &"operator", position, {
		"operator": &"multiply",
		"pin": _pin(&"value", "Value", TYPE_FLOAT),
		"values": {&"b": rate},
	})


func _method(node_id: int, position: Vector2, target_class: StringName, member_name: StringName, inputs: Array, output: Dictionary = {}) -> Dictionary:
	var member := {"class": target_class, "name": member_name, "inputs": inputs}
	if not output.is_empty():
		member["output"] = output
	return _node(node_id, &"call_method", position, {"member": member})


func _node(node_id: int, kind: StringName, position: Vector2, fields: Dictionary) -> Dictionary:
	return {"id": node_id, "kind": kind, "position": position}.merged(fields)


func _pin(pin_id: StringName, label: String, data_type: Variant.Type) -> Dictionary:
	return {"id": pin_id, "label": label, "type": data_type}


func _wire(source: int, output: StringName, destination: int, input_pin: StringName) -> Dictionary:
	return {"from": source, "from_pin": output, "to": destination, "to_pin": input_pin}
