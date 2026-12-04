# Copyright Francesco Di Blasi 2026 - All Rights Reserved
@tool
extends RefCounted
## Provides Godot calls, assets, and input cards for the node reference captures.

const MARKER_SCENE := "res://poi.tscn"
const CONSTRUCTOR_SCRIPT := "res://beacon_config.gd"
const CARD_POSITION := Vector2(275, 200)


## Build the project assets and Input Map entry used by the Godot cards.
func prepare() -> bool:
	var key_event := InputEventKey.new()
	key_event.physical_keycode = KEY_E
	ProjectSettings.set_setting("input/interact", {"deadzone": 0.2, "events": [key_event]})
	var marker := Marker3D.new()
	marker.name = &"SpawnMarker"
	var visual := MeshInstance3D.new()
	visual.name = &"MarkerMesh"
	var mesh := BoxMesh.new()
	mesh.size = Vector3(0.4, 1.0, 0.4)
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.72, 0.63)
	mesh.material = material
	visual.mesh = mesh
	marker.add_child(visual)
	visual.owner = marker
	var scene := PackedScene.new()
	var pack_status := scene.pack(marker)
	marker.free()
	if pack_status != OK or ResourceSaver.save(scene, MARKER_SCENE) != OK:
		return false
	var constructor_file := FileAccess.open(CONSTRUCTOR_SCRIPT, FileAccess.WRITE)
	if constructor_file == null:
		return false
	constructor_file.store_string("class_name BeaconConfig\nextends RefCounted\n\nvar active: bool\n\nfunc _init(is_active: bool = true) -> void:\n\tactive = is_active\n")
	return constructor_file.get_error() == OK


## Define the saved graph and isolated card for each figure.
func examples() -> Dictionary:
	var visible_pin := _pin(&"value", "Value", TYPE_BOOL)
	var edit_state_pin := _pin(&"arg_0", "Edit State", TYPE_INT).merged({
		"enum_type": &"PackedScene.GenEditState", "default": 0,
	})
	var result_node_pin := _pin(&"result", "Result", TYPE_OBJECT).merged({"class": &"Node"})
	var script_arg := _pin(&"arg_0", "Is Active", TYPE_BOOL).merged({"default": true, "script_optional": true})
	var instantiate := _card(&"call_method", {
		"member": {"class": &"PackedScene", "name": &"instantiate", "inputs": [edit_state_pin], "output": result_node_pin},
		"values": {&"target": {"path": MARKER_SCENE, "uid": ""}},
	})
	instantiate.nodes[0].position = CARD_POSITION + Vector2(225, 0)
	instantiate.nodes.append({"id": 2, "kind": &"get_variable", "variable": 1, "scope": &"instance", "position": CARD_POSITION + Vector2(0, 95)})
	instantiate.variables = [{
		"id": 1, "name": &"runtime_edit_state", "value": 0,
		"pin": _pin(&"value", "Value", TYPE_INT).merged({"enum_type": &"PackedScene.GenEditState"}),
	}]
	instantiate.connections = [{"from": 2, "from_pin": &"value", "to": 1, "to_pin": &"arg_0"}]
	return {
		"print": _card(&"print", {"message": "Training room ready."}),
		"call-method": _card(&"call_method", {
			"member": {
				"class": &"String", "name": &"replace", "variant_type": TYPE_STRING, "const": true,
				"inputs": [_pin(&"arg_0", "What", TYPE_STRING), _pin(&"arg_1", "Forwhat", TYPE_STRING)],
				"output": _pin(&"result", "Result", TYPE_STRING),
			},
			"values": {&"target": "STATUS_PENDING", &"arg_0": "_", &"arg_1": " "},
		}),
		"get-property": _card(&"get_property", {"member": {
			"class": &"CanvasItem", "name": &"visible", "inputs": [], "output": visible_pin,
		}}, &"Label"),
		"set-property": _card(&"set_property", {"member": {
			"class": &"CanvasItem", "name": &"visible", "inputs": [visible_pin],
		}, "values": {&"value": true}}, &"Label"),
		"listen-signal": _card(&"native_signal", {
			"class": &"BaseButton", "signal": &"pressed", "wired_target": true, "inputs": [],
		}),
		"cast": _card(&"cast", {
			"label": "Cast To Camera3D", "pin": _pin(&"result", "As Camera3D", TYPE_OBJECT).merged({"class": &"Camera3D"}),
		}),
		"preload-resource": _card(&"preload_resource", {
			"class": &"PackedScene", "asset_class": &"PackedScene",
			"values": {&"asset": {"path": MARKER_SCENE, "uid": ""}},
		}),
		"load-resource": _card(&"load_resource", {"class": &"PackedScene", "values": {&"path": MARKER_SCENE}}),
		"add-child": _card(&"add_child"),
		"self": _card(&"self", {}, &"Node3D"),
		"scene-reference": _card(&"scene_node", {"class": &"Marker3D", "source": ^"Anchor"}, &"Node3D"),
		"instantiate": instantiate,
		"create-node": _card(&"create_node", {"class": &"Timer"}),
		"create-from-script": _card(&"create_script_instance", {
			"class": &"RefCounted", "script_path": CONSTRUCTOR_SCRIPT, "script_name": &"BeaconConfig", "inputs": [script_arg],
		}),
		"singleton": _card(&"singleton", {"singleton": &"Engine", "source": &"engine", "pin": {"class": &"Engine"}}),
		"global-constant": _card(&"literal", {"global_constant": &"TYPE_STRING"}),
		"is-action-just-pressed": _card(&"input_poll", {
			"operation": &"just_pressed", "label": "Is Action Just Pressed", "values": {&"action": &"interact"},
		}),
	}


## Use the same graph record shape as a saved single-card graph.
func _card(kind: StringName, details: Dictionary = {}, owner_class: StringName = &"Node") -> Dictionary:
	var node_record := {"id": 1, "kind": kind, "position": CARD_POSITION}
	node_record.merge(details)
	return {"nodes": [node_record], "base": owner_class}


## Describe a pin using the stable ID saved by the node picker.
func _pin(pin_id: StringName, pin_label: String, pin_type: Variant.Type) -> Dictionary:
	return {"id": pin_id, "label": pin_label, "type": pin_type}
