extends Node

func test_portrait_selection_and_gate() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().process_frame
	await get_tree().process_frame
	var ui: Node = scene.get_node("BattleController/BattleUI")
	var c: Node = ui.controller
	var p: Node = ui.portraits
	var ok: bool = p.cards.size() == 3
	ui._action("B")
	ok = ok and scene.selected == scene.get_node("CharacterB") and p.selected_letter == "B"
	ok = ok and p.menus.B.get_child(0).disabled
	c.start()
	for index: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing":
			break
	c.pause()
	p.refresh_gate()
	ok = ok and not p.menus.B.get_child(0).disabled
	ui._action("Turn")
	ui.set_candidate(Vector3(2, 0, 2))
	ui.point_locked = true
	ui._action("C")
	ok = ok and ui.mode == "" and not ui.point_locked and c._orders.is_empty()
	await get_tree().create_timer(0.2, true).timeout
	ok = ok and is_equal_approx(p.cards.C.position.y, p.size.y - 172.0) and is_equal_approx(p.cards.B.position.y, p.size.y - 156.0)
	scene.select_character(scene.get_node("CharacterD"))
	ok = ok and p.selected_letter == "" and not p.menus.C.visible
	ok = ok and scene.character_of(scene.get_node("Floor")) == null
	ok = ok and scene.character_of(scene.get_node("CharacterA")) == scene.get_node("CharacterA")
	c.end()
	scene.free()
	return null if ok else "Portrait regression; see individual assertions"
