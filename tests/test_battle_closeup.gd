extends Node

func press(key: int, echo: bool = false) -> void:
	var event := InputEventKey.new()
	event.physical_keycode = key
	event.pressed = true
	event.echo = echo
	get_viewport().push_input(event)

func test_events_follow_restore_and_freed_target() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	var controller: Node = scene.get_node("BattleController")
	var ui: Node = controller.get_node("BattleUI")
	var view: Node = ui.closeup
	var overview: Camera3D = scene.get_node("Camera3D")
	var original := overview.transform
	var orbit: Dictionary = overview.get_state()
	var original_fov := overview.fov
	press(KEY_SPACE)
	var preparation_ok: bool = controller.state == "preparation"
	controller._state("running")
	press(KEY_SPACE)
	var ok: bool = preparation_ok and controller.state == "paused" and get_tree().paused
	await get_tree().process_frame
	await get_tree().process_frame
	ok = ok and ui.buttons.Resume.size.x >= 200 and ui.buttons.Resume.size.y >= 64
	for field: Control in [LineEdit.new(), TextEdit.new()]:
		ui.add_child(field)
		field.grab_focus()
		press(KEY_SPACE)
		press(KEY_F)
		ok = ok and controller.state == "paused" and not view.active
		field.free()
	press(KEY_SPACE, true)
	ok = ok and controller.state == "paused"
	press(KEY_F)
	ok = ok and view.active and view.camera.current
	var target: Node3D = scene.selected
	var before: Vector3 = view.camera.global_position
	target.global_position += Vector3(2, 0, 0)
	await get_tree().process_frame
	await get_tree().process_frame
	ok = ok and view.camera.global_position.is_equal_approx(before + Vector3(2, 0, 0)) and overview.transform == original
	overview.zoom_by(0.8)
	overview.fov = 50.0
	press(KEY_F)
	ok = ok and overview.get_state() == orbit and overview.fov == original_fov
	ok = ok and not view.active and overview.current and overview.transform == original
	press(KEY_F)
	target.free()
	await get_tree().process_frame
	await get_tree().process_frame
	ok = ok and not view.active and overview.current
	press(KEY_SPACE)
	ok = ok and controller.state == "running" and not get_tree().paused
	controller.end()
	scene.free()
	return null if ok else "Key event / pause / follow / restore / freed target regression"
