# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends RefCounted
## Supplies saved node records for the value and collection reference figures.


## Describe isolated cards with the same pins and inline values the editor saves.
func examples() -> Dictionary:
	return {
		"select": _example(&"select", {
			"pin": {"id": &"value", "label": "Value", "type": TYPE_STRING},
			"values": {&"true": "Shield online", &"false": "Shield offline"},
		}),
		"make-vector2": _example(&"make_value", {
			"value_type": TYPE_VECTOR2,
			"values": {&"x": 40.0, &"y": 20.0},
		}),
		"break-vector2": _example(&"break_value", {
			"value_type": TYPE_VECTOR2,
			"values": {&"value": Vector2(40.0, 20.0)},
		}),
		"make-array": _example(&"make_array", {
			"collection_size": 2,
			"values": {&"item_1": "Hangar", &"item_2": "Operations"},
		}),
		"make-dictionary": _example(&"make_dictionary", {
			"collection_size": 2,
			"dictionary_types": {"key": {"type": TYPE_STRING}, "value": {"type": TYPE_INT}},
			"values": {&"key_1": "health", &"value_1": 25, &"key_2": "armor", &"value_2": 50},
		}),
		"get-array-item": _example(&"get_array_item"),
		"get-dictionary-value": _example(&"get_dictionary_value", {
			"values": {&"key": "pilot"},
		}),
		"set-array-item": _example(&"set_array_item", {
			"values": {&"value": "Workshop"},
		}),
		"append-array-item": _example(&"append_array_item", {
			"values": {&"value": "Loading bay"},
		}),
		"remove-array-item": _example(&"remove_array_item"),
		"set-dictionary-value": _example(&"set_dictionary_value", {
			"values": {&"key": "armor", &"value": 75},
		}),
		"erase-dictionary-key": _example(&"erase_dictionary_key", {
			"values": {&"key": "armor"},
		}),
	}


## Place one card far enough from the canvas edges to preserve its frame.
func _example(kind: StringName, settings: Dictionary = {}) -> Dictionary:
	var card: Dictionary = {"id": 1, "kind": kind, "position": Vector2(275, 200)}
	card.merge(settings)
	return {"nodes": [card]}
