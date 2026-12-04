# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree
## Exercise the exact scripts from the two quickstarts in clean Godot processes.

const TIMEOUT_MS := 15000


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	var mode: String = OS.get_cmdline_user_args()[0]
	var scene := load("res://entry.tscn") as PackedScene
	var entry: Node = scene.instantiate()
	root.add_child(entry)
	var game: Game = Game.for_node(entry)
	if game == null or not game.boot_result().ok or game.get_world() != null:
		_fail("Expected an idle, booted game with no mounted world.")
		return
	if mode == "solo":
		await _solo(entry, game)
	else:
		await _lan(entry, game, mode)


func _solo(entry: Node, game: Game) -> void:
	var button := entry.get_node("SessionButton") as Button
	if button.disabled or button.text != "New Game":
		_fail("Expected the menu to be ready before play.")
		return
	button.pressed.emit()
	if not await _wait_for(func() -> bool: return button.text == "Leave"):
		_fail("New Game did not mount the level.")
		return
	if not _verify_view(game, Vector3(0, 0, 5), false) or not await _capture("solo"):
		_fail("The solo spawn or its captured viewport did not match the guide.")
		return
	button.pressed.emit()
	if not await _wait_for(func() -> bool: return button.text == "New Game") or game.get_world() != null:
		_fail("Leave did not restore the menu and unload the world.")
		return
	button.pressed.emit()
	if not await _wait_for(func() -> bool: return button.text == "Leave"):
		_fail("The menu could not start a second session.")
		return
	button.pressed.emit()
	if not await _wait_for(func() -> bool: return button.text == "New Game"):
		_fail("The second session could not leave.")
		return
	print("QUICKSTART_SOLO_PASSED")
	quit()


func _lan(entry: Node, game: Game, mode: String) -> void:
	var hosting: bool = mode == "host"
	var key := InputEventKey.new()
	key.keycode = KEY_H if hosting else KEY_J
	key.pressed = true
	entry.call(&"_unhandled_key_input", key)
	if not await _wait_for(func() -> bool: return game.get_phase() == Game.RUNNING):
		_fail("The %s did not enter its world." % mode)
		return
	var ready_path: String = OS.get_environment("CRIMSON_QUICKSTART_READY")
	if hosting:
		FileAccess.open(ready_path, FileAccess.WRITE).close()
	if not await _wait_for(func() -> bool:
		var actor: Node3D = game.get_local_player()
		return is_instance_valid(actor) and actor.get_parent().get_child_count() == 2
	):
		_fail("The %s did not receive both players." % mode)
		return
	var position := Vector3(0, 0, 5) if hosting else Vector3(2, 0, 2)
	if not _verify_view(game, position, true) or (hosting and not await _capture("multiplayer-host")):
		_fail("The %s camera or peer mesh did not match the guide." % mode)
		return
	FileAccess.open(ready_path + "." + mode, FileAccess.WRITE).close()
	var peer_path: String = ready_path + (".guest" if hosting else ".host")
	if not await _wait_for(func() -> bool: return FileAccess.file_exists(peer_path)):
		_fail("The other copy did not finish its checks.")
		return
	print("QUICKSTART_%s_PASSED" % mode.to_upper())
	quit()


func _verify_view(game: Game, position: Vector3, networked: bool) -> bool:
	var actor: Node3D = game.get_local_player()
	if not is_instance_valid(actor) or not actor.global_position.is_equal_approx(position):
		return false
	var camera := actor.get_node("View") as Camera3D
	if root.get_camera_3d() != camera:
		return false
	if networked:
		var local_mesh := actor.get_node("Capsule") as MeshInstance3D
		if local_mesh.is_visible_in_tree():
			return false
		for candidate: Node in actor.get_parent().get_children():
			if candidate != actor:
				var remote_mesh := candidate.get_node("Capsule") as MeshInstance3D
				if not remote_mesh.is_visible_in_tree() or not camera.is_position_in_frustum(remote_mesh.global_position):
					return false
	return true


func _capture(name: String) -> bool:
	var folder: String = OS.get_environment("CRIMSON_QUICKSTART_CAPTURE")
	if folder.is_empty():
		return true
	await process_frame
	await process_frame
	RenderingServer.force_draw()
	var image := root.get_texture().get_image()
	return image != null and image.save_png(folder.path_join(name + ".png")) == OK


func _wait_for(check: Callable) -> bool:
	var deadline: int = Time.get_ticks_msec() + TIMEOUT_MS
	while not check.call():
		if Time.get_ticks_msec() > deadline:
			return false
		await process_frame
	return true


func _fail(message: String) -> void:
	push_error(message)
	quit(1)
