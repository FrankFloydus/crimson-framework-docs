# Copyright Francesco Di Blasi 2026 - All Rights Reserved

extends SceneTree
## Exercises the exact handbook snippets against fixture-owned scenes and input bindings.

const PLAYER_SCRIPT = preload("res://player.gd")
const LOCK_ON_SCRIPT = preload("res://lock_on_player.gd")
const INTERACT_SCRIPT = preload("res://interact.gd")
const REBIND_SCRIPT = preload("res://bind_key.gd")
const DRONE_SCRIPT = preload("res://supply_drone.gd")
const INTERACT: StringName = &"interact"
const FLOOR_SIZE := Vector3(20.0, 1.0, 20.0)
const PLAYER_START := Vector3(0.0, 0.1, 0.0)

var _failures: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var room := _test_room()
	if "--capture-room" in OS.get_cmdline_user_args():
		await _ticks(10)
		RenderingServer.force_draw()
		var image := root.get_texture().get_image()
		var path := OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join("test-room.png")
		if image.is_empty() or image.save_png(path) != OK:
			push_error("Could not capture the live walking room.")
			quit(1)
			return
		print("CRIMSON_PLAYER_ROOM_CAPTURED")
		quit()
		return

	await _walk_and_jump(room.get_node(^"Player") as CharacterBody3D)
	await _lock_on(room)
	room.free()
	await _rebind_interact()
	await _fly_drone()
	if _failures == 0:
		print("CRIMSON_PLAYER_CONTROLS_EXAMPLES_PASSED")
	quit(int(_failures != 0))


## Build the handbook room with a static floor and two visible landmarks.
func _test_room() -> Node3D:
	var room := Node3D.new()
	var ground := StaticBody3D.new()
	ground.position.y = -0.5
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = FLOOR_SIZE
	shape.shape = box
	ground.add_child(shape)
	ground.add_child(_visual_box(FLOOR_SIZE, Color("#55606f")))
	room.add_child(ground)
	var teal := _visual_box(Vector3(1.0, 2.0, 1.0), Color("#46b1a7"))
	teal.position = Vector3(-2.0, 1.0, -5.0)
	room.add_child(teal)
	var orange := _visual_box(Vector3(1.0, 2.0, 1.0), Color("#e88d57"))
	orange.position = Vector3(3.0, 1.0, -7.0)
	room.add_child(orange)
	var light := DirectionalLight3D.new()
	light.rotation_degrees = Vector3(-52.0, -35.0, 0.0)
	room.add_child(light)
	var player := _player(PLAYER_SCRIPT, MoverComponent.FPS_AIM)
	room.add_child(player)
	root.add_child(room)
	return room


func _visual_box(size: Vector3, color: Color) -> MeshInstance3D:
	var mesh_instance := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	var material := StandardMaterial3D.new()
	material.albedo_color = color
	box.material = material
	mesh_instance.mesh = box
	return mesh_instance


## Use fixture-owned bindings with the same action IDs and device roles as the starter map.
func _player(script: GDScript, style: MoverComponent.ControllerStyle) -> CharacterBody3D:
	var body := CharacterBody3D.new()
	body.name = &"Player"
	body.position = PLAYER_START
	var collision := CollisionShape3D.new()
	var capsule := CapsuleShape3D.new()
	capsule.radius = 0.35
	capsule.height = 1.8
	collision.shape = capsule
	collision.position.y = 0.9
	body.add_child(collision)
	var view := Camera3D.new()
	view.name = &"Camera3D"
	view.position.y = 1.6
	view.current = true
	body.add_child(view)
	var move := MoverComponent.new()
	move.controller_style = style
	body.add_child(move)
	var controls := ControlsComponent.new()
	controls.input_layout = InputLayout.create().add_move(&"move").add_button(&"jump", KEY_SPACE) \
		.add_mouse_motion(&"mouse_aim").add_right_stick(&"stick_aim")
	body.add_child(controls)
	body.set_script(script)
	return body


func _walk_and_jump(body: CharacterBody3D) -> void:
	await _ticks(12)
	_expect(Controls.for_node(body) != null, "The published player script must mount local Controls.")
	_expect(body.is_on_floor(), "The capsule must settle onto the test room floor.")
	var starting_z := body.position.z
	_key(KEY_W, true)
	await _ticks(15)
	_key(KEY_W, false)
	await _ticks(3)
	_expect(body.position.z < starting_z - 0.5, "The starter movement action must move toward the landmarks.")
	var stick_event := InputEventJoypadMotion.new()
	stick_event.device = 0
	stick_event.axis = JOY_AXIS_RIGHT_X
	stick_event.axis_value = 1.0
	root.push_input(stick_event, true)
	await _ticks(10)
	stick_event.axis_value = 0.0
	root.push_input(stick_event, true)
	var view := body.get_node(^"Camera3D") as Camera3D
	_expect(absf(view.global_rotation.y) > 0.1, "The authored stick look action must rotate the view.")
	_key(KEY_SPACE, true)
	await _ticks(6)
	_key(KEY_SPACE, false)
	_expect(body.position.y > 0.25, "The authored jump action must lift the body.")


func _lock_on(room: Node3D) -> void:
	room.get_node(^"Player").free()
	await _ticks(2)
	var target := Node3D.new()
	target.position = Vector3(5.0, 0.0, -4.0)
	room.add_child(target)
	var body := _player(LOCK_ON_SCRIPT, MoverComponent.LOCK_ON)
	body.set("practice_target", target)
	room.add_child(body)
	await _ticks(8)
	_key(KEY_L, true)
	await _ticks(4)
	_key(KEY_L, false)
	var forward := -body.global_transform.basis.z
	_expect(forward.dot(body.global_position.direction_to(target.global_position)) > 0.99,
		"Press L must turn the body toward Practice Target.")
	_key(KEY_L, true)
	await _ticks(4)
	_key(KEY_L, false)
	_expect(absf(body.rotation.y) < 0.02, "Press L again must restore view-facing movement.")


## Verify the map's local button state and a replacement key through the published UI script.
func _rebind_interact() -> void:
	var owner_node := Node.new()
	owner_node.set_script(INTERACT_SCRIPT)
	var map := InputActionMap.create(&"Gameplay")
	var definition := InputAction.create(InputAction.BUTTON)
	definition.display_name = "Interact"
	var mapping := map.add_action(INTERACT, definition)
	var slot := InputBinding.new()
	slot.id = &"interact/key"
	var key := InputEventKey.new()
	key.physical_keycode = KEY_E
	slot.event = key
	mapping.add_binding(slot)
	owner_node.set("input_layout", InputLayout.create().with_map(map))
	var status := Label.new()
	status.name = &"Status"
	owner_node.add_child(status)
	var bind_button := Button.new()
	bind_button.name = &"BindKey"
	bind_button.position.y = 40.0
	bind_button.set_script(REBIND_SCRIPT)
	owner_node.add_child(bind_button)
	root.add_child(owner_node)
	await _ticks(2)
	_expect(status.text == "Press E to open the door.", "The authored button must boot with its default key.")
	_key(KEY_E, true)
	await _ticks(2)
	_key(KEY_E, false)
	_expect(status.text == "Door opened.", "Default Interact must update the label.")
	status.text = ""
	bind_button.pressed.emit()
	await _ticks(2)
	_key(KEY_J, true)
	await _ticks(2)
	_key(KEY_J, false)
	await _ticks(2)
	_expect(bind_button.text == "Interact: J", "Rebinding must capture J and show the updated device label.")
	_expect(status.text.is_empty(), "The capture press must not activate gameplay.")
	_key(KEY_E, true)
	await _ticks(2)
	_key(KEY_E, false)
	_expect(status.text.is_empty(), "The previous binding must no longer activate Interact.")
	_key(KEY_J, true)
	await _ticks(2)
	_key(KEY_J, false)
	_expect(status.text == "Door opened.", "The runtime override must update the live action.")
	owner_node.free()


func _fly_drone() -> void:
	var drone := Node3D.new()
	drone.set_script(DRONE_SCRIPT)
	root.add_child(drone)
	await _ticks(132)
	_expect(absf(drone.position.x - 4.0) < 0.06, "The drone must travel about four metres.")
	var final_position := drone.position
	await _ticks(10)
	_expect(drone.position.is_equal_approx(final_position), "The drone must stay stopped.")
	drone.free()


func _key(code: Key, down: bool) -> void:
	var event := InputEventKey.new()
	event.keycode = code
	event.physical_keycode = code
	event.pressed = down
	root.push_input(event, true)


func _ticks(count: int) -> void:
	for tick in count:
		await physics_frame


func _expect(condition: bool, description: String) -> void:
	if not condition:
		_failures += 1
		push_error(description)
