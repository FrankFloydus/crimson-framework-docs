# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree
## Reopen the captured graph and scene in a fresh process and exercise saved definitions.

const SCRIPT_PATH := "res://charging_station.crimsonscript"
const SCENE_PATH := "res://charging_station.tscn"
const OVERRIDE_PATH := "user://charging_station_override.tscn"


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var script_asset := ResourceLoader.load(SCRIPT_PATH, "Script", ResourceLoader.CACHE_MODE_IGNORE) as Script
	var scene_asset := ResourceLoader.load(SCENE_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not _need(script_asset != null and scene_asset != null, "Reopen the declaration graph and attached scene"):
		return
	var document: Dictionary = script_asset.call(&"get_graph")
	if not _need(document.enums[0].entries.map(func(entry: Dictionary) -> int: return entry.value) == [0, 10, 20], "Preserve authored enum values"):
		return
	if not _need(document.variables[0].value == 2.5 and document.variables[2].value == ["Hangar", "Exit"] and
		document.variables[3].default_key_order == ["pilot", "medic"] and document.variables[3].value == {"pilot": "Falcon", "medic": "Lark"},
		"Preserve script defaults and the order of the collection row editors"):
		return
	if not _need(document.nodes[-2].kind == &"get_variable" and document.nodes[-1].kind == &"set_variable", "Reload both dock drops with their original kinds"):
		return
	var authored := scene_asset.instantiate()
	if authored.get(&"charge_seconds") != 2.5:
		var details := "Read the script default, got %s with script %s in %s" % [authored.get(&"charge_seconds"), authored.get_script(), FileAccess.get_file_as_string(SCENE_PATH)]
		authored.free()
		_need(false, details)
		return
	authored.set(&"charge_seconds", 4.0)
	var overridden := PackedScene.new()
	var packed := overridden.pack(authored)
	authored.free()
	if not _need(packed == OK and ResourceSaver.save(overridden, OVERRIDE_PATH) == OK, "Save the scene export override with Godot's serializer"):
		return
	var reopened := ResourceLoader.load(OVERRIDE_PATH, "PackedScene", ResourceLoader.CACHE_MODE_IGNORE) as PackedScene
	if not _need(reopened != null, "Reload the scene's saved override"):
		return
	var station := reopened.instantiate()
	root.add_child(station)
	if not _need(station.get(&"charge_seconds") == 4.0, "Reopen the saved override, got %s" % station.get(&"charge_seconds")):
		return
	if not _need(station.get_meta(&"route", "") == "Charging path", "Run the saved Charging route, got %s" % station.get_meta(&"route", "missing")):
		return
	if not _need(station.call(&"status_text", true) == "Ready" and station.call(&"status_text") == "Charging", "Call the saved function with its typed parameter, default, and return values"):
		return
	station.call(&"announce", "Door unlocked")
	if not _need(station.get_meta(&"announcement", "") == "Door unlocked", "Dispatch the saved custom event with its typed payload"):
		return
	station.free()
	var other_station := scene_asset.instantiate()
	other_station.set(&"door_state", 999)
	root.add_child(other_station)
	if not _need(other_station.get_meta(&"route", "") == "Fallback path", "Run the Default branch for a stored integer absent from the enum"):
		return
	other_station.free()
	print("CRIMSON_DECLARATION_RELOAD_PASSED")
	quit()


func _need(condition: bool, message: String) -> bool:
	if not condition:
		push_error(message)
		quit(1)
	return condition
