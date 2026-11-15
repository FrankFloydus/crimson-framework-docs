# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree
## Verifies each saved tutorial scene and captures the actual outcome of its graph.

const PICKUP_SCENE := "res://pickup_prompts.tscn"
const SCANNER_SCENE := "res://scanner_panel.tscn"
const HINT_SCENE := "res://hint_hud.tscn"
const SCANNER_READY := "Scanner ready"
const SCANNER_RECHARGING := "Recharging…"


func _initialize() -> void:
	_capture_game.call_deferred()


func _capture_game() -> void:
	if await _pickup() and await _scanner() and await _hint():
		print("CRIMSON_DOCS_TUTORIAL_GAME_PASSED")
		quit()


func _pickup() -> bool:
	var pickup := _enter_scene(PICKUP_SCENE)
	if pickup == null:
		return false
	var small_pickup := pickup.get_node(^"VBoxContainer/SmallPickup") as Label
	var large_pickup := pickup.get_node(^"VBoxContainer/LargePickup") as Label
	if not _require(small_pickup.text == "Pick up small health kit" and large_pickup.text == "Pick up large health kit",
		"Both labels must show the values supplied by the shared graph"):
		return false
	var saved := await _capture("pickup-running")
	pickup.free()
	return saved


func _scanner() -> bool:
	var scanner := _enter_scene(SCANNER_SCENE)
	if scanner == null:
		return false
	await _frames(3)
	var scan_button := scanner.get_node(^"VBoxContainer/ScanButton") as Button
	var status_label := scanner.get_node(^"VBoxContainer/ScanStatus") as Label
	if not _require(not scan_button.disabled and status_label.text == SCANNER_READY, "The initial status must be Scanner ready"):
		return false
	_click(scan_button)
	if not _require(scan_button.disabled and status_label.text == SCANNER_RECHARGING, "The click must start the recharge and disable Scan"):
		return false
	if not await _capture("scanner-recharging"):
		return false
	await create_timer(1.0).timeout
	if not _require(not scan_button.disabled and status_label.text == SCANNER_READY, "The real Delay must restore the button and label"):
		return false
	if not await _capture("scanner-ready"):
		return false
	_click(scan_button)
	if not _require(scan_button.disabled and status_label.text == SCANNER_RECHARGING, "The scanner must be usable again"):
		return false
	scanner.free()
	return true


func _hint() -> bool:
	var hud := _enter_scene(HINT_SCENE)
	if hud == null:
		return false
	var instructions := hud.get_node(^"Instructions") as Label
	var hint := hud.get_node(^"Hint") as Label
	if not _require(instructions.visible and hint.visible and InputMap.has_action(&"toggle_hint"), "Show both labels with the action registered"):
		return false
	if not await _capture("hint-visible"):
		return false
	_key_h(true)
	await _frames(4)
	if not _require(instructions.visible and not hint.visible, "One H press must hide only the hint"):
		return false
	if not await _capture("hint-hidden"):
		return false
	if not _require(not hint.visible, "Holding H during capture must not re-toggle the hint"):
		return false
	_key_h(false)
	await _frames(2)
	_key_h(true)
	await _frames(3)
	_key_h(false)
	return _require(hint.visible, "Release and another H press must show the hint again")


## Instantiate the packed scene written by the editor capture.
func _enter_scene(path: String) -> Control:
	var scene := ResourceLoader.load(path, "PackedScene") as PackedScene
	if not _require(scene != null, "Load " + path):
		return null
	var panel := scene.instantiate() as Control
	if not _require(panel != null, "Instantiate " + path):
		return null
	root.add_child(panel)
	return panel


## Send a normal local GUI click through the game's viewport.
func _click(button: Button) -> void:
	var point := button.get_global_rect().get_center()
	root.notify_mouse_entered()
	for held: bool in [true, false]:
		var click := InputEventMouseButton.new()
		click.button_index = MOUSE_BUTTON_LEFT
		click.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
		click.pressed = held
		click.position = point
		click.global_position = point
		root.push_input(click, true)
	root.notify_mouse_exited()
	button.release_focus()


## Route a real key event through the action defined by the tutorial.
func _key_h(held: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = KEY_H
	event.pressed = held
	Input.parse_input_event(event)
	Input.flush_buffered_events()


func _capture(file_name: String) -> bool:
	await _frames(3)
	RenderingServer.force_draw()
	var frame := root.get_texture().get_image()
	if not _require(frame != null and not frame.is_empty(), "Read the live game viewport"):
		return false
	var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(file_name + ".png")
	return _require(frame.save_png(path) == OK, "Write " + path)


func _frames(count: int) -> void:
	for _frame_index in range(count):
		await process_frame


func _require(condition: bool, description: String) -> bool:
	if not condition:
		push_error("Visual Script tutorial capture failed. " + description)
		quit(1)
	return condition
