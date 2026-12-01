extends Node

func test_manual_motion_pause_stop_and_turn() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	var controller: Node = scene.get_node("BattleController")
	var actor: Character = scene.get_node("CharacterA")
	var host: CharacterCombatHost = CharacterCombatHost.new()
	host.name = "CombatHost"
	actor.add_child(host)
	controller.state = "running"
	controller.pause()
	var before: Vector3 = actor.global_position
	var accepted: bool = controller.preview_move(actor, before + Vector3(0.5, 0, 0)) and controller.confirm_preview(actor)
	for i: int in 3:
		await get_tree().process_frame
	var frozen: bool = actor.global_position == before and controller.spent == 0
	controller.resume()
	host.cancel_ast_execution()
	for i: int in 25:
		await get_tree().physics_frame
	var moved: bool = actor.global_position.x > before.x + 0.4 and actor.global_position.x <= before.x + 0.501
	controller.pause()
	accepted = accepted and controller.preview_turn(actor, 1.0) and controller.confirm_preview(actor)
	controller.resume()
	var facing: bool = absf(actor.global_rotation.y - 1.0) < 0.001 and host.manual_control
	controller.end()
	var clean: bool = not host.manual_control and not get_tree().paused
	scene.free()
	return null if accepted and frozen and moved and facing and clean else "Manual movement/pause/ownership/facing failed."

func test_preview_limits_cancel_and_lock() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	var controller: Node = scene.get_node("BattleController")
	var actor: Character = scene.get_node("CharacterA")
	controller.state = "running"
	controller.pause()
	var rejected: bool = not controller.preview_move(actor, actor.global_position + Vector3(4, 0, 0))
	rejected = rejected and not controller.begin_preview(scene.get_node("CharacterD"))
	controller.preview_turn(actor, 0.4)
	controller.cancel_preview(actor)
	var free_cancel: bool = controller.spent == 0
	controller.intervention_limit = 0
	controller.preview_turn(actor, 0.5)
	rejected = rejected and not controller.confirm_preview(actor)
	controller.end()
	scene.free()
	return null if rejected and free_cancel else "Limits or cancellation failed."
