extends Node

func test_explicit_start_ui_and_queue_append() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	var c: Node = scene.get_node("BattleController")
	var ui: Node = c.get_node("BattleUI")
	var ok: bool = c.state == "preparation" and scene.get_node("AIBootstrap").state == "idle" and ui.buttons.Start.visible and ui.buttons.Start.custom_minimum_size == Vector2(200, 64)
	ok = ok and not c.preview_turn(scene.get_node("CharacterA"), 0.1) and not c.confirm_preview(scene.get_node("CharacterA")) and not c.delete_command(1) and c.queue_status().is_empty()
	c.start()
	for i: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing":
			break
	ok = ok and c.state == "running"
	c.pause()
	var actor: Node = scene.get_node("CharacterA")
	var before: Vector3 = actor.global_position
	ok = ok and c.preview_turn(actor, 0.7) and c.confirm_preview(actor)
	ok = ok and c.preview_turn(actor, 0.8) and c.queue_status().size() == 1 and c.intervention_status(actor).command.yaw == 0.8
	c.cancel_preview(actor)
	ui._process(0.0)
	ok = ok and ui.queue_list.item_count == 1
	ui.queue_list.item_selected.emit(0)
	ui._process(0.0)
	ok = ok and not ui.buttons.Delete.disabled
	ui._action("Delete")
	ui._process(0.0)
	ok = ok and c.queue_status().is_empty() and c.history_status()[0].status == "cancelled" and "cancelled" in ui.feedback.text and ui.buttons.Delete.disabled
	ok = ok and actor.global_position == before and c.spent == 0
	scene.select_character(scene.get_node("CharacterD"))
	ui._process(0.0)
	ok = ok and ui.buttons.Move.disabled and ui.buttons.Turn.disabled
	c.end()
	ok = ok and not get_tree().paused and c._orders.is_empty() and not actor.get_node("Decipline").battle_locked
	scene.free()
	return null if ok else "Start/UI/queue/cleanup regression"
