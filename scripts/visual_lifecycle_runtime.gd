# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree
## Verifies the exact graphs rendered by the lifecycle capture provider.

const EXAMPLES := preload("res://addons/node_capture/examples.gd")
const SAMPLE_FRAMES := 8
const COLLISION_SETTLE_TICKS := 60
const CEILING_HEIGHT := 0.8
const BOX_SIZE := Vector3(0.5, 0.2, 0.5)


func _initialize() -> void:
	_verify.call_deferred()


func _verify() -> void:
	var examples := EXAMPLES.new()
	var beacon := Node3D.new()
	var lift := AnimatableBody3D.new()
	lift.sync_to_physics = false
	lift.add_child(_box_collision())

	var ceiling := StaticBody3D.new()
	ceiling.position.y = CEILING_HEIGHT
	ceiling.add_child(_box_collision())
	root.add_child(ceiling)
	if not _attach_graph(beacon, examples.beacon_graph()) or not _attach_graph(lift, examples.lift_graph()):
		beacon.free()
		lift.free()
		_fail("The installed addon could not attach both example graphs.")
		return

	root.add_child(beacon)
	root.add_child(lift)
	lift.set_physics_process(false)
	for _sample: int in range(SAMPLE_FRAMES):
		await process_frame
	if not _need(beacon.rotation.y > 0.0, "On Process applies a frame-scaled turn.") or not _need(
			is_zero_approx(lift.position.y), "The lift stays still with physics callbacks disabled."
	):
		return
	var frame_angle := beacon.rotation.y
	var expected_turn := EXAMPLES.BEACON_SPEED * beacon.get_process_delta_time()
	await process_frame
	if not _need(is_equal_approx(beacon.rotation.y - frame_angle, expected_turn), "The turn scales with the frame's Delta."):
		return

	beacon.set_process(false)
	var stopped_angle := beacon.rotation.y
	lift.set_physics_process(true)
	for _sample: int in range(SAMPLE_FRAMES):
		await physics_frame
	if not _need(lift.position.y > 0.0, "On Physics Process moves the lift up on physics ticks.") or not _need(
			is_equal_approx(beacon.rotation.y, stopped_angle), "Disabling frame processing stops the beacon."
	):
		return
	var tick_height := lift.position.y
	var expected_rise := EXAMPLES.LIFT_SPEED * lift.get_physics_process_delta_time()
	await physics_frame
	if not _need(is_equal_approx(lift.position.y - tick_height, expected_rise), "The lift's rise scales with the physics Delta."):
		return

	for _sample: int in range(COLLISION_SETTLE_TICKS):
		await physics_frame
	var contact_height := CEILING_HEIGHT - BOX_SIZE.y
	if not _need(absf(lift.position.y - contact_height) < 0.01, "Move And Collide stops the lift at the ceiling."):
		return
	print("CRIMSON_DOCS_LIFECYCLE_EXAMPLES_PASSED")
	quit()


func _attach_graph(host: Node, source: Dictionary) -> bool:
	var graph_script := ClassDB.instantiate(&"VisualScript") as Script
	if graph_script == null:
		return false
	var document := source.duplicate(true)
	var owner_class: StringName = document["base"]
	document.erase("base")
	document.erase("titles")
	graph_script.call(&"set_graph_base", owner_class)
	graph_script.call(&"set_graph", document)
	host.set_script(graph_script)
	return host.get_script() == graph_script


func _box_collision() -> CollisionShape3D:
	var box := BoxShape3D.new()
	box.size = BOX_SIZE
	var collision := CollisionShape3D.new()
	collision.shape = box
	return collision


func _need(condition: bool, message: String) -> bool:
	if not condition:
		_fail(message)
	return condition


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
