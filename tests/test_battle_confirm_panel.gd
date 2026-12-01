extends Node

func test_central_confirmation_lifecycle() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	await get_tree().process_frame
	var c: Node = scene.get_node("BattleController")
	var ui: Node = c.get_node("BattleUI")
	var ok: bool = not ui.confirm_panel.visible and ui.buttons.Confirm.get_parent().get_parent().get_parent() == ui.confirm_panel
	c.start()
	for i: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing":
			break
	c.pause()
	ui._action("Turn")
	ok = ui.set_candidate(Vector3(2, 0, 2)) and ok
	ui._process(0)
	ok = ok and not ui.confirm_panel.visible
	ui.point_locked = true
	ui._process(0)
	ok = ok and ui.confirm_panel.visible and not ui.buttons.Confirm.disabled and "Confirm order" in ui.confirm_title.text
	ui.buttons.Confirm.pressed.emit()
	ok = ok and c.queue_status().size() == 1 and c.queue_status()[0].id == c.last_confirmed_id and not ui.confirm_panel.visible and not ui.has_candidate
	ui._action("Turn")
	ui.set_candidate(Vector3(3, 0, 2))
	ui.point_locked = true
	c.intervention_limit = 1
	ui._process(0)
	ok = ok and ui.buttons.Confirm.disabled and "remaining" in ui.confirm_reason.text
	ui._action("Confirm")
	ok = ok and c.queue_status().size() == 1
	ui._action("Cancel")
	ok = ok and not ui.confirm_panel.visible and c.queue_status().size() == 1
	ui._action("Turn")
	ui.set_candidate(Vector3(3, 0, 2))
	ui.point_locked = true
	ui._action("B")
	ui._action("Confirm")
	ok = ok and not ui.point_locked and c.queue_status().size() == 1 and ui.portraits.selected_letter == "B"
	ui._action("Turn")
	ui.set_candidate(Vector3(3, 0, 2))
	ui.point_locked = true
	var actor: Node = scene.selected
	ok = ok and scene.character_of(actor.get_node("Hurtbox")) == actor if actor.has_node("Hurtbox") else ok
	actor.queue_free()
	ui._process(0)
	ok = ok and not ui.confirm_panel.visible
	c.resume()
	ui._process(0)
	ok = ok and not ui.confirm_panel.visible
	var viewport_ref: WeakRef = weakref(ui.portraits.cards.A.get_node("PortraitViewport"))
	c.end()
	scene.free()
	ok = ok and viewport_ref.get_ref() == null and not get_tree().paused
	return null if ok else "Central confirmation lifecycle regression"
