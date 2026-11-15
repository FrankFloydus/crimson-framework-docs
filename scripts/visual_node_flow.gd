# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends RefCounted
## Supplies isolated flow-control cards with the same saved records as the picker.

const CARD_POSITION := Vector2(275, 200)


## Map documented PNG slugs to the exact graph cards each figure should contain.
func examples() -> Dictionary:
	var door_type := &"GraphEnum.Enum_1"
	var door_members := [
		{"id": 1, "name": "Closed", "value": 0},
		{"id": 2, "name": "Open", "value": 1},
	]
	return {
		"branch": _single(&"branch"),
		"switch": _single(&"switch", {"cases": [10, 20], "pin": {"id": &"value", "type": TYPE_INT, "default": 10}}),
		"switch-on-enum": {
			"nodes": [_card(1, &"switch_enum", CARD_POSITION, {
				"enum_type": door_type,
				"pin": {"id": &"value", "label": "Selection", "type": TYPE_INT, "default": 0, "enum_type": door_type},
				"values": {&"value": 1},
				"cases": [
					{"id": &"case_member_1", "label": "Closed", "value": 0},
					{"id": &"case_member_2", "label": "Open", "value": 1},
				],
			})],
			"enums": [{"id": 1, "name": "DoorState", "entries": door_members, "next_entry_id": 3}],
			"titles": {1: "Switch on DoorState"},
		},
		"sequence": _single(&"sequence"),
		"for": _single(&"for"),
		"for-each": _single(&"foreach"),
		"while": _single(&"while"),
		"break-and-continue": {"nodes": [
			_card(1, &"break", CARD_POSITION), _card(2, &"continue", CARD_POSITION + Vector2(210, 0)),
		]},
		"gate": _single(&"gate"),
		"do-once": _single(&"do_once"),
		"do-n": _single(&"do_n"),
		"flip-flop": _single(&"flip_flop"),
		"delay": _single(&"delay"),
		"await-signal": _single(&"await_signal"),
	}


## Place one stock card on the common capture background.
func _single(kind: StringName, details: Dictionary = {}) -> Dictionary:
	return {"nodes": [_card(1, kind, CARD_POSITION, details)]}


## Add optional authored fields to the saved node record.
func _card(node_id: int, kind: StringName, position: Vector2, details: Dictionary = {}) -> Dictionary:
	var record := {"id": node_id, "kind": kind, "position": position}
	record.merge(details)
	return record
