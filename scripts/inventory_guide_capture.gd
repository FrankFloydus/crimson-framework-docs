# Copyright Francesco Di Blasi 2026 - All Rights Reserved
extends SceneTree
## Exercises the published backpack checkpoints and the aid-station example.

const GRAB_RADIO: Vector2 = Vector2(224, 184)
const DROP_RADIO: Vector2 = Vector2(264, 224)
const BLOCKED_DROP: Vector2 = Vector2(64, 184)
const RADIO_MOVED: Vector2i = Vector2i(3, 1)
const OUTSIDE_DROP: Vector2 = Vector2(384, 264)
const MEDKIT_CELL: Vector2 = Vector2(64, 104)
const GRID_END: Vector2 = Vector2(344, 304)
const RADIO_ID: StringName = &"radio"
const MEDKIT_ID: StringName = &"medkit"
const GUIDE_TIMEOUT_FRAMES: int = 180
const CONTENT_MARGIN: Vector2 = Vector2(24, 24)


func _initialize() -> void:
    _run.call_deferred()


func _run() -> void:
    if await _verify_backpack_checkpoints() and await _verify_backpack() \
            and await _verify_drag_checkpoints() and await _verify_drag() and await _verify_pickups():
        print("CRIMSON_INVENTORY_GUIDE_PASSED")
        quit()
        return
    quit(1)


func _mount(node: Node, script_name: String, parent: Node = null) -> Node:
    node.set_script(load("res://%s.gd" % script_name))
    if parent == null:
        parent = root
    parent.add_child(node)
    return node


func _unmount(node: Node) -> void:
    root.remove_child(node)
    node.queue_free()


func _make_backpack_surface() -> SubViewport:
    # Keep synthetic input independent of the current desktop mouse position.
    var surface: SubViewport = SubViewport.new()
    surface.size = root.size
    surface.render_target_update_mode = SubViewport.UPDATE_ALWAYS
    root.add_child(surface)
    return surface


func _mount_backpack(script_name: String, surface: SubViewport, button_count: int = 3) -> Control:
    var backpack: Control = Control.new()
    _backpack_label(backpack, &"Title", "Supply backpack", Vector2(24, 20))
    if button_count > 0:
        var actions: HBoxContainer = HBoxContainer.new()
        actions.name = &"Actions"
        actions.position = Vector2(24, 320)
        backpack.add_child(actions)
        _backpack_button(actions, &"PackMedkit", "Pack medkit")
        if button_count >= 2:
            _backpack_button(actions, &"Rotate", "Rotate selected")
        if button_count >= 3:
            _backpack_button(actions, &"Remove", "Remove selected")
    _backpack_label(backpack, &"Status", "Empty backpack.", Vector2(24, 364))

    _mount(backpack, script_name, surface)
    backpack.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
    return backpack


func _backpack_label(backpack: Control, label_name: StringName, caption: String, point: Vector2) -> void:
    var label: Label = Label.new()
    label.name = label_name
    label.text = caption
    label.position = point
    backpack.add_child(label)


func _backpack_button(actions: HBoxContainer, button_name: StringName, caption: String) -> void:
    var button: Button = Button.new()
    button.name = button_name
    button.text = caption
    actions.add_child(button)


func _backpack_bounds(backpack: Control) -> Rect2:
    var bounds: Rect2 = Rect2(Vector2.ZERO, GRID_END)
    for node: Node in backpack.get_children():
        var control: Control = node as Control
        if control != null:
            bounds = bounds.merge(control.get_global_rect())
    return bounds


func _verify_backpack_checkpoints() -> bool:
    var script_names: Array[String] = [
        "backpack_empty", "backpack_model", "backpack_items", "backpack_pack", "backpack_select", "backpack_rotate",
    ]
    var button_counts: Array[int] = [0, 0, 0, 1, 1, 2]
    for step: int in range(script_names.size()):
        var surface: SubViewport = _make_backpack_surface()
        var backpack: Control = _mount_backpack(script_names[step], surface, button_counts[step])
        await process_frame
        var status: Label = backpack.get_node("Status") as Label
        if step == 0:
            if status.text != "Empty backpack." or not await _capture("quickstart-empty", _backpack_bounds(backpack), surface):
                return _failure("The empty grid checkpoint must show the initial status and fit in the viewport.")
        else:
            var bag: SpatialInventory = backpack.get(&"_bag")
            if not _has_starting_items(bag):
                return _failure("The medkit and radio must start in the published cells.")
            match step:
                1:
                    if status.text != "Two items packed.":
                        return _failure("The model checkpoint must report that both starting items were packed.")
                    if not await _capture("quickstart-model", _backpack_bounds(backpack), surface):
                        return false
                2:
                    if not await _capture("quickstart-placements", _backpack_bounds(backpack), surface):
                        return false
                3:
                    var pack: Button = backpack.get_node("Actions/PackMedkit") as Button
                    for click: int in range(4):
                        pack.pressed.emit()
                    if bag.items().size() != 5 or status.text != "Medkit does not fit.":
                        return _failure("The packing checkpoint should fit three medkits and reject the fourth.")
                    if not await _capture("quickstart-full", _backpack_bounds(backpack), surface):
                        return false
                4:
                    _button(surface, GRAB_RADIO, true)
                    _button(surface, GRAB_RADIO, false)
                    if backpack.get(&"_selected") != RADIO_ID or status.text != "Selected Radio.":
                        return _failure("Clicking the lower cell must select the radio.")
                    _button(surface, DROP_RADIO, true)
                    _button(surface, DROP_RADIO, false)
                    if backpack.get(&"_selected") != &"" or status.text != "Select an item first.":
                        return _failure("Clicking an empty cell must clear the selection.")
                5:
                    _button(surface, GRAB_RADIO, true)
                    _button(surface, GRAB_RADIO, false)
                    var rotate: Button = backpack.get_node("Actions/Rotate") as Button
                    rotate.pressed.emit()
                    var radio: InventoryItemView = bag.item_at(Vector2i(3, 0))
                    if radio == null or radio.id != RADIO_ID or not radio.rotated or radio.origin != Vector2i(2, 0):
                        return _failure("The rotate checkpoint must cover two columns at the same origin.")
                    if not await _capture("quickstart-rotated", _backpack_bounds(backpack), surface):
                        return false
        print("Inventory checkpoint passed: ", script_names[step])
        _unmount(surface)
    return true


func _has_starting_items(bag: SpatialInventory) -> bool:
    if bag == null:
        return false
    var initial: Array[InventoryItemView] = bag.items()
    return initial.size() == 2 and initial[0].id == MEDKIT_ID and initial[0].origin == Vector2i.ZERO \
            and initial[1].id == RADIO_ID and initial[1].origin == Vector2i(2, 0)


func _verify_backpack() -> bool:
    var surface: SubViewport = _make_backpack_surface()
    var backpack: Control = _mount_backpack("backpack", surface)
    await process_frame
    var pack: Button = backpack.get_node("Actions/PackMedkit") as Button
    var rotate: Button = backpack.get_node("Actions/Rotate") as Button
    var remove: Button = backpack.get_node("Actions/Remove") as Button
    var status: Label = backpack.get_node("Status") as Label
    var bag: SpatialInventory = backpack.get(&"_bag")
    if not _has_starting_items(bag):
        return _failure("The starting medkit and radio must have the published placements.")
    if not await _capture("quickstart", _backpack_bounds(backpack), surface):
        return false

    _button(surface, GRAB_RADIO, true)
    _button(surface, GRAB_RADIO, false)
    rotate.pressed.emit()
    var sideways: InventoryItemView = bag.item_at(Vector2i(3, 0))
    if sideways == null or sideways.id != RADIO_ID or not sideways.rotated or sideways.origin != Vector2i(2, 0):
        return _failure("The radio should rotate in place and cover the next column. " + status.text)
    rotate.pressed.emit()
    var upright: InventoryItemView = bag.item_at(Vector2i(2, 1))
    if upright == null or upright.id != RADIO_ID or upright.rotated or upright.origin != Vector2i(2, 0):
        return _failure("A second rotation should restore the original radio shape.")

    pack.pressed.emit()
    _button(surface, MEDKIT_CELL, true)
    _button(surface, MEDKIT_CELL, false)
    rotate.pressed.emit()
    var medkit: InventoryItemView = bag.item_at(Vector2i(1, 0))
    if medkit == null or medkit.id != MEDKIT_ID or medkit.rotated or status.text != "Medkit cannot rotate here.":
        return _failure("A medkit with an occupied row below must keep its original shape.")

    for click: int in range(3):
        pack.pressed.emit()
    if bag.items().size() != 5 or status.text != "Medkit does not fit.":
        return _failure("Only three additional medkits should fit. " + status.text)
    remove.pressed.emit()
    if bag.items().size() != 4 or bag.item_at(Vector2i.ZERO) != null \
            or bag.item_at(Vector2i(1, 0)) != null or status.text != "Removed Medkit.":
        return _failure("Removing the selected medkit must release both of its cells.")
    if not await _capture("quickstart-space-freed", _backpack_bounds(backpack), surface):
        return false
    pack.pressed.emit()
    var repacked: InventoryItemView = bag.item_at(Vector2i.ZERO)
    if bag.items().size() != 5 or repacked == null or repacked.id == MEDKIT_ID \
            or repacked.origin != Vector2i.ZERO or status.text != "Packed Medkit.":
        return _failure("Packing after removal must reuse the freed cells with a new ID.")

    _unmount(surface)
    print("Inventory checkpoint passed: backpack removes and reuses freed cells")
    return true


func _verify_drag_checkpoints() -> bool:
    var script_names: Array[String] = ["drag_grab", "drag_preview", "drag_check"]
    for step: int in range(script_names.size()):
        var surface: SubViewport = _make_backpack_surface()
        var backpack: Control = _mount_backpack(script_names[step], surface)
        await process_frame
        var bag: SpatialInventory = backpack.get(&"_bag")
        var status: Label = backpack.get_node("Status") as Label
        await _drag(surface, OUTSIDE_DROP, GRAB_RADIO)
        if status.text.begins_with("Grabbed"):
            return _failure("Starting on an empty cell must leave the item ungrabbed.")
        await _start_drag(surface, GRAB_RADIO, DROP_RADIO)
        if not surface.gui_is_dragging() or not _has_starting_items(bag):
            return _failure("Dragging must start without changing committed placements.")
        if step < 2:
            if status.text != "Grabbed Radio at (2, 1) (offset (0, 1)).":
                return _failure("Grabbing the lower cell must preserve its one-row offset. " + status.text)
            var figure: String = "drag-grabbed" if step == 0 else "drag-preview"
            if not await _capture(figure, _backpack_bounds(backpack), surface):
                return false
            _button(surface, DROP_RADIO, false)
        else:
            if status.text != "Drop at (3, 1).":
                return _failure("The candidate origin must allow a drop one row above the cursor. " + status.text)
            _move_pointer(surface, BLOCKED_DROP, BLOCKED_DROP - DROP_RADIO, MOUSE_BUTTON_MASK_LEFT)
            await process_frame
            if status.text != "Blocked at (0, 0)." or not _has_starting_items(bag):
                return _failure("A blocked candidate may report feedback but cannot move the item. " + status.text)
            if not await _capture("drag-blocked-preview", _backpack_bounds(backpack), surface):
                return false
            _button(surface, BLOCKED_DROP, false)
        await process_frame
        if surface.gui_is_dragging() or not _has_starting_items(bag):
            return _failure("No drag checkpoint before commit may alter the grid.")
        print("Inventory checkpoint passed: ", script_names[step])
        _unmount(surface)
    return true


func _verify_drag() -> bool:
    var surface: SubViewport = _make_backpack_surface()
    var backpack: Control = _mount_backpack("backpack_with_drag", surface)
    await process_frame
    var bag: SpatialInventory = backpack.get(&"_bag")
    var status: Label = backpack.get_node("Status") as Label
    await _drag(surface, GRAB_RADIO, DROP_RADIO)
    var moved: InventoryItemView = bag.item_at(RADIO_MOVED)
    if moved == null or moved.id != RADIO_ID or moved.origin != RADIO_MOVED:
        return _failure("The radio should land one row above the drop pointer. Status: " + status.text)
    if not await _capture("radio-moved", _backpack_bounds(backpack), surface):
        return false

    await _drag(surface, DROP_RADIO, BLOCKED_DROP)
    var still_placed: InventoryItemView = bag.item_at(RADIO_MOVED)
    if still_placed == null or still_placed.id != RADIO_ID or status.text != "The item stayed in its original cells.":
        return _failure("A drop over the medkit should preserve the previous placement.")
    if not await _capture("radio-blocked", _backpack_bounds(backpack), surface):
        return false

    await _drag(surface, DROP_RADIO, OUTSIDE_DROP)
    still_placed = bag.item_at(RADIO_MOVED)
    if still_placed == null or still_placed.id != RADIO_ID or status.text != "The item stayed in its original cells.":
        return _failure("A drop outside the grid should preserve the previous placement.")

    var pack: Button = backpack.get_node("Actions/PackMedkit") as Button
    pack.pressed.emit()
    if bag.items().size() != 3 or status.text != "Packed Medkit.":
        return _failure("The completed tutorial must retain the packing controls.")
    _unmount(surface)
    print("Inventory checkpoint passed: backpack_with_drag commits valid drops and preserves blocked drops")
    return true


func _drag(surface: Viewport, from: Vector2, to: Vector2) -> void:
    await _start_drag(surface, from, to)
    _button(surface, to, false)
    await process_frame


func _start_drag(surface: Viewport, from: Vector2, to: Vector2) -> void:
    _move_pointer(surface, from, Vector2.ZERO, 0)
    _button(surface, from, true)
    await process_frame
    var threshold: Vector2 = Vector2(16, 0)
    _move_pointer(surface, from + threshold, threshold, MOUSE_BUTTON_MASK_LEFT)
    await process_frame
    _move_pointer(surface, to, to - (from + threshold), MOUSE_BUTTON_MASK_LEFT)
    await process_frame


func _move_pointer(surface: Viewport, point: Vector2, relative: Vector2, buttons: int) -> void:
    var motion: InputEventMouseMotion = InputEventMouseMotion.new()
    motion.position = point
    motion.global_position = point
    motion.relative = relative
    motion.button_mask = buttons
    surface.push_input(motion, true)


func _button(surface: Viewport, point: Vector2, pressed: bool) -> void:
    var event: InputEventMouseButton = InputEventMouseButton.new()
    event.position = point
    event.global_position = point
    event.button_index = MOUSE_BUTTON_LEFT
    event.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
    event.pressed = pressed
    surface.push_input(event, true)


func _verify_pickups() -> bool:
    var menu: Node = Node.new()
    var panel: VBoxContainer = VBoxContainer.new()
    panel.position = CONTENT_MARGIN
    menu.add_child(panel)
    var medkit: Button = Button.new()
    medkit.text = "Take medkit"
    panel.add_child(medkit)
    var flare: Button = Button.new()
    flare.text = "Take flare"
    panel.add_child(flare)
    var status: Label = Label.new()
    panel.add_child(status)
    menu.set_script(load("res://pickups.gd"))
    menu.set(&"medkit_button", medkit)
    menu.set(&"flare_button", flare)
    menu.set(&"status", status)
    root.add_child(menu)
    if not await _wait_until(func() -> bool: return not medkit.disabled):
        return _failure("The aid station never started. Status: " + status.text)
    medkit.pressed.emit()
    if not await _wait_until(func() -> bool: return not medkit.visible):
        return _failure("Taking the medkit did not hide it. Status: " + status.text)
    if status.text != "Packed medkit_17 at (0, 0).":
        return _failure("The medkit should be packed at the only cell. Status: " + status.text)
    flare.pressed.emit()
    if not await _wait_until(func() -> bool: return status.text != "Packed medkit_17 at (0, 0)."):
        return _failure("The flare request did not finish.")
    if not flare.visible or "no room" not in status.text.to_lower():
        return _failure("A full backpack should leave the flare available. Status: " + status.text)
    var game: Game = menu.get(&"_game")
    var stores: TransactionCoordinator = game.transactions()
    var supplies: Dictionary = stores.read_store("aid_station_supplies")
    if supplies != {"medkit_17": false, "flare_08": true} or stores.get_revision() != 1:
        return _failure("Only the successful medkit pickup should change the store and revision.")
    if not await _capture("aid-station-full", panel.get_global_rect()):
        return false
    var left: GameResult = await game.leave()
    if not left.ok:
        return _failure("Cannot leave the fixture session. " + left.message)
    _unmount(menu)
    return true


func _wait_until(condition: Callable) -> bool:
    for frame: int in range(GUIDE_TIMEOUT_FRAMES):
        if condition.call():
            return true
        await process_frame
    return false


func _capture(name: String, content_bounds: Rect2, surface: Viewport = null) -> bool:
    for frame: int in range(3):
        await process_frame
    RenderingServer.force_draw()
    if surface == null:
        surface = root
    var image: Image = surface.get_texture().get_image()
    var image_bounds: Rect2i = Rect2i(Vector2i.ZERO, image.get_size())
    var target: Rect2i = Rect2i(Vector2i.ZERO, Vector2i(ceil(content_bounds.end.x), ceil(content_bounds.end.y)) + Vector2i(CONTENT_MARGIN))
    if not image_bounds.encloses(target):
        return _failure("Guide capture would clip the %s controls." % name)
    var capture_path: String = OS.get_environment("CRIMSON_DOCS_CAPTURE").path_join(name + ".png")
    return image.get_region(target).save_png(capture_path) == OK


func _failure(message: String) -> bool:
    push_error(message)
    return false
