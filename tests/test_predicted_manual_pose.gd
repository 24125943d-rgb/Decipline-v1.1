extends "res://tests/test_intervention_queue.gd"

func test_pose_fold_delete_overlay_and_snapshot() -> Variant:
	if not await setup(): return "setup failed"
	c.intervention_limit = 8
	var original: Transform3D = a.global_transform
	var origin: Vector3 = a.global_position
	if not c.preview_move(a, origin + Vector3(2, 0, 0)) or not c.confirm_preview(a): return "move one"
	var first: int = c.last_confirmed_id
	if not enqueue(b, 0.8) or not enqueue(a, 0.7): return "turn"
	if not c.preview_move(a, origin + Vector3(4, 0, 0)) or not c.confirm_preview(a): return "move two"
	var pose: Dictionary = c.get_predicted_pose(a)
	if pose.position != origin + Vector3(4, 0, 0) or absf(pose.yaw + PI / 2) > 0.001: return "fold yaw/position"
	if c.get_predicted_pose(b).yaw != 0.8: return "cross actor"
	pose.steps[0].destination = Vector3.ZERO
	if c.get_predicted_pose(a).steps[0].destination == Vector3.ZERO: return "snapshot alias"
	var overlay: Dictionary = c.get_preview_pose(a, "turn", c.get_predicted_pose(a).position)
	if not is_finite(overlay.yaw) or a.global_transform != original: return "overlay modified real pose"
	if not c.begin_preview(a) or not c.delete_command(first): return "delete"
	if c.get_predicted_pose(a).valid or c.queue_status()[2].valid: return "deleted chain should be invalid"
	if c.intervention_status(a).command.origin != origin + Vector3(4, 0, 0): return "refresh origin"
	var clamped: Vector3 = c.clamp_preview_point(a, origin + Vector3(100, 0, 0))
	if absf(clamped.distance_to(c.get_predicted_pose(a).position) - c.move_radius) > 0.001: return "clamp"
	return null

func test_active_remaining_pose_and_actual_facing_gate() -> Variant:
	if not await setup(): return "setup failed"
	var origin: Vector3 = a.global_position
	if not c.preview_move(a, origin + Vector3(0.5, 0, 0)) or not c.confirm_preview(a): return "move"
	if not enqueue(a, 0.6): return "turn"
	var host: Node = a.get_node("CombatHost")
	c.resume()
	var seconds: float = host.active_seconds
	for i: int in 3: await get_tree().physics_frame
	if host.execution_allowed() or host.active_seconds != seconds: return "AI gate advanced"
	if absf(a.global_rotation.y + PI / 2) > 0.001: return "actual move yaw"
	c.pause()
	var pose: Dictionary = c.get_predicted_pose(a)
	if pose.position != origin + Vector3(0.5, 0, 0) or pose.yaw != 0.6: return "active accumulated twice"
	c.resume()
	for i: int in 120:
		await get_tree().physics_frame
		if c.queue_status().is_empty(): break
	if not c.queue_status().is_empty() or host.manual_control: return "bounded completion"
	return null
