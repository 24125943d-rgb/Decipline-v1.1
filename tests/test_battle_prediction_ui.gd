extends Node
const Renderer = preload("res://scripts/battle_prediction_renderer.gd")

class PointerHarness:
	extends "res://scripts/battle_player_ui.gd"
	var picks: int = 0
	func _ready() -> void:
		pass
	func _process(_delta: float) -> void:
		pass
	func pick_ground(screen_position: Vector2) -> bool:
		picks += 1
		candidate_point = Vector3(screen_position.x, 0, screen_position.y)
		has_candidate = true
		return true

func test_motion_then_left_lock_handler() -> Variant:
	var ui: PointerHarness = PointerHarness.new()
	var controller: Node = load("res://scripts/battle_controller.gd").new()
	ui.controller = controller
	controller.state = "paused"
	ui.mode = "move"
	ui.feedback = Label.new()
	# Harness avoids ray/GUI dependencies; exercises actual event branching.
	var motion: InputEventMouseMotion = InputEventMouseMotion.new()
	motion.position = Vector2(20, 30)
	ui._unhandled_input(motion)
	var ok: bool = ui.has_candidate and not ui.point_locked and ui.picks == 1
	add_child(ui)
	var click: InputEventMouseButton = InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(40, 50)
	ui._unhandled_input(click)
	ok = ok and ui.point_locked and ui.picks == 2
	ui._unhandled_input(motion)
	ok = ok and ui.picks == 2
	ui.feedback.free()
	ui.free()
	controller.free()
	return null if ok else "Motion candidate or locked motion branching failed"

func test_arrow_geometry() -> Variant:
	var origin: Vector3 = Vector3(3, 1, 2)
	var turn: PackedVector3Array = Renderer.arrow_vertices(origin, origin + Vector3(20, 0, 0), "turn")
	if turn.size() != 6 or not is_equal_approx(turn[0].distance_to(turn[1]), 1.5):
		return "Turn must be a fixed 1.5m solid shaft"
	var move: PackedVector3Array = Renderer.arrow_vertices(origin, origin + Vector3(1, 0, 0), "move")
	if move.size() != 12 or not is_equal_approx(move[1].x - move[0].x, 0.18) or not is_equal_approx(move[2].x - move[1].x, 0.12) or not is_equal_approx(move[8].x, 4.0):
		return "Move dashes/gaps/head endpoint differ"
	return null

func test_queue_candidate_geometry_is_read_only() -> Variant:
	var scene: Node = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	await get_tree().physics_frame
	var c: Node = scene.get_node("BattleController")
	var ui: Node = c.get_node("BattleUI")
	var actor: Node3D = scene.get_node("CharacterA")
	scene.select_character(actor)
	c.start()
	for i: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing":
			break
	c.pause()
	var before: Transform3D = actor.global_transform
	var vision_before: Transform3D = actor.get_node("Vision").global_transform
	var ok: bool = c.preview_turn(actor, 0.7) and c.confirm_preview(actor)
	var camera: Node = scene.get_node("Camera3D")
	camera._set_dragging(true)
	ui._action("Move")
	ok = ok and not camera._dragging
	var camera_click: InputEventMouseButton = InputEventMouseButton.new()
	camera_click.button_index = MOUSE_BUTTON_LEFT
	camera_click.pressed = true
	camera._unhandled_input(camera_click)
	ok = ok and not camera._dragging
	ok = ok and ui.set_candidate(actor.global_position + Vector3(100, 0, 0))
	ok = ok and is_equal_approx(Vector2(ui.candidate_point.x-before.origin.x, ui.candidate_point.z-before.origin.z).length(), c.move_radius)
	var candidate_before_gui: Vector3 = ui.candidate_point
	ok = ok and not ui.pick_ground(ui.panel.get_global_rect().get_center()) and ui.candidate_point == candidate_before_gui and ui.has_candidate
	ui._action("Confirm")
	ok = ok and c.queue_status().size() == 1
	ui.point_locked = true
	var locked: Vector3 = ui.candidate_point
	ok = ok and not ui.set_candidate(before.origin) and ui.candidate_point == locked
	ui._action("Confirm")
	ok = ok and not ui.has_candidate and c.queue_status().size() == 2
	ui._action("Turn")
	ok = ok and ui.set_candidate(locked + Vector3(0, 0, -2))
	ui.renderer.refresh()
	ok = ok and ui.renderer.last_pose.preview.origin.is_equal_approx(locked)
	var geometry: CharacterRange = CharacterRange.new()
	geometry.offset = Vector3(0.5, 0, -0.3)
	geometry.yaw_offset_degrees = 25
	var predicted: Transform3D = Renderer.predicted_transform(actor, ui.renderer.last_pose)
	var points: PackedVector3Array = Renderer.range_vertices(geometry, predicted, 0.04)
	var p: Vector2 = geometry.boundary_points()[0]
	var expected: Vector3 = predicted * (geometry.offset + Vector3(p.x, 0, p.y))
	expected.y = 0.04
	ok = ok and points[0].is_equal_approx(expected)
	var disk: Dictionary = Renderer.collision_disk(actor, predicted)
	ok = ok and is_equal_approx(disk.radius, 0.4 * actor.global_transform.basis.x.length())
	c.delete_command(c.queue_status()[1].id)
	ui.renderer.refresh()
	ok = ok and ui.renderer.last_pose.preview.origin.is_equal_approx(before.origin)
	ui._action("Cancel")
	ui.renderer.refresh()
	ok = ok and not ui.renderer.last_pose.has("preview") and is_equal_approx(ui.renderer.last_pose.yaw, 0.7)
	ok = ok and actor.global_transform == before and actor.get_node("Vision").global_transform == vision_before
	c.end()
	scene.free()
	return null if ok else "Candidate/queue/clamp/transform/read-only regression"
