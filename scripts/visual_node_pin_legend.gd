# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends RefCounted
## Render the actual socket icons for the handbook's type table.

const ENUM_TYPE := &"GraphEnum.Enum_1"


func examples() -> Dictionary:
	var types := {
		"bool": _pin("bool", TYPE_BOOL),
		"int": _pin("int", TYPE_INT),
		"float": _pin("float", TYPE_FLOAT),
		"string": _pin("String", TYPE_STRING),
		"name": _pin("StringName", TYPE_STRING_NAME),
		"path": _pin("NodePath", TYPE_NODE_PATH),
		"object": _pin("PackedScene", TYPE_OBJECT, {"class": &"PackedScene"}),
		"vector": _pin("Vector3", TYPE_VECTOR3),
		"transform": _pin("Transform3D", TYPE_TRANSFORM3D),
		"color": _pin("Color", TYPE_COLOR),
		"rid": _pin("RID", TYPE_RID),
		"callable": _pin("Callable", TYPE_CALLABLE),
		"signal": _pin("Signal", TYPE_SIGNAL),
		"variant": _pin("Variant", TYPE_NIL, {"variant": true}),
		"enum": _pin("DoorState", TYPE_INT, {"enum_type": ENUM_TYPE}),
		"array": _pin("Array[String]", TYPE_ARRAY, {"element": _pin("", TYPE_STRING)}),
		"packed": _pin("PackedStringArray", TYPE_PACKED_STRING_ARRAY),
		"dictionary": _pin("Dictionary[String, int]", TYPE_DICTIONARY, {
			"key": _pin("", TYPE_STRING), "value": _pin("", TYPE_INT),
		}),
	}
	var result := {"pin-execution": _figure([], 0)}
	for slug: String in types:
		result["pin-" + slug] = _figure([types[slug]], 1)
	var array_card := {"id": 1, "kind": &"make_array", "position": Vector2(180, 200),
		"collection_size": 1, "values": {&"item_1": "Hangar"}}
	var dictionary_card := {"id": 2, "kind": &"make_dictionary", "position": Vector2(440, 200),
		"collection_size": 1, "dictionary_types": {"key": {"type": TYPE_STRING}, "value": {"type": TYPE_INT}},
		"values": {&"key_1": "charges", &"value_1": 3}}
	result["pin-array-string"] = {"nodes": [array_card], "output_socket": 0}
	result["pin-dictionary-string-int"] = {"nodes": [dictionary_card], "output_socket": 0}
	result["pin-collection-examples"] = {"nodes": [array_card, dictionary_card]}
	return result


func _figure(pins: Array, socket_index: int) -> Dictionary:
	var definition := {
		"events": [{"id": 1, "name": "sample", "inputs": pins}],
		"enums": [{"id": 1, "name": "DoorState", "entries": [{"id": 1, "name": "Closed", "value": 0}]}],
		"nodes": [{"id": 1, "kind": &"custom_event", "definition": 1, "position": Vector2(275, 200)}],
	}
	if socket_index >= 0:
		definition["output_socket"] = socket_index
	return definition


func _pin(label: String, type: int, properties: Dictionary = {}) -> Dictionary:
	var pin := {"id": StringName(label.to_snake_case()), "label": label, "type": type}
	pin.merge(properties)
	return pin
