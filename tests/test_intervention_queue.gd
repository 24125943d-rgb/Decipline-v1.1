extends Node
var scene: Node
var c: Node
var a: Node
var b: Node

func setup() -> bool:
	scene = load("res://scenes/stance_trial_controller.tscn").instantiate()
	scene.get_node("AIBootstrap").autostart = false
	add_child(scene)
	c = scene.get_node("BattleController")
	a = scene.get_node("CharacterA")
	b = scene.get_node("CharacterB")
	if c.state != "preparation" or not c.start(): return false
	for i: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing": break
	if c.state != "running": return false
	for actor: Node in c.friendly_roster(): actor.get_node("Decipline").stop()
	return c.pause()

func after_each() -> void:
	if is_instance_valid(scene):
		c.end()
		scene.free()
	get_tree().paused = false
	for i: int in 3: await get_tree().process_frame

func enqueue(actor: Node, yaw: float) -> bool:
	return c.preview_turn(actor, yaw) and c.confirm_preview(actor)

func test_fifo_snapshot_budget_delete_freeze() -> Variant:
	if not await setup(): return "start failed"
	c.facing_hold_seconds = 0.12
	if not enqueue(a, 0.1) or not enqueue(a, 0.2) or not enqueue(b, 0.3): return "append failed"
	var q: Array = c.queue_status()
	if q.size() != 3 or q[0].id == q[1].id or q[1].id == q[2].id: return "unique IDs"
	var first: int = q[0].id
	var middle: int = q[1].id
	var last: int = q[2].id
	q[0].yaw = 99.0
	q[0].status = "done"
	if c.queue_status()[0].yaw != 0.1 or c.queue_status()[0].status != "queued": return "mutable snapshot"
	if enqueue(a, 0.4) or c.spent != 0: return "budget overconfirmation"
	if not c.delete_command(middle) or c.intervention_status(a).remaining != 1: return "reservation refund"
	if not enqueue(a, 0.5): return "refund unavailable"
	c.resume()
	if c.queue_status()[0].id != first or not a.get_node("CombatHost").manual_control or b.get_node("CombatHost").manual_control: return "global active order"
	c.pause()
	var elapsed: float = c.queue_status()[0].elapsed
	for i: int in 5: await get_tree().physics_frame
	if c.queue_status()[0].elapsed != elapsed: return "active not frozen"
	if not c.delete_command(first): return "cancel active"
	if c.spent != 1 or a.get_node("CombatHost").manual_control or b.get_node("CombatHost").manual_control or c.queue_status()[0].id != last: return "paused cancellation advanced/refunded"
	c.resume()
	var history: Array = []
	for i: int in 90:
		await get_tree().physics_frame
		var active_count: int = 0
		for actor: Node in c.friendly_roster():
			if actor.get_node("CombatHost").manual_control: active_count += 1
		if active_count > 1: return "concurrent manual owners"
		if c.queue_status().is_empty(): break
	history = c.history_status()
	if not c.queue_status().is_empty() or c.spent != 3 or history.size() != 4 or history[2].id != last or history[2].status != "done" or history[3].status != "done": return "terminal FIFO history"
	return null

func test_rejected_states_and_resume_append() -> Variant:
	if not await setup(): return "start failed"
	c.intervention_limit = 5
	c.facing_hold_seconds = 2.0
	if not enqueue(a, 0.2): return "enqueue"
	c.resume()
	var before: Array = c.queue_status()
	if c.preview_turn(a, 0.4) or c.preview_move(a, a.global_position) or c.confirm_preview(a) or c.delete_command(before[0].id): return "running edit"
	if c.queue_status() != before: return "running mutation"
	c.pause()
	if not enqueue(a, 0.5) or not enqueue(b, 0.6): return "append frozen active"
	var token: int = a.get_node("CombatHost").manual_generation
	c.resume()
	c.pause()
	if a.get_node("CombatHost").manual_generation != token or c.queue_status().size() != 3: return "resume restarted"
	c.end()
	if c.preview_turn(a, 0.4) or c.confirm_preview(a) or c.delete_command(1) or not c.queue_status().is_empty(): return "ended edit"
	return null

func test_invalid_queued_actors_skip_and_revalidate() -> Variant:
	if not await setup(): return "start failed"
	if not enqueue(a, 0.1) or not enqueue(b, 0.2) or not enqueue(scene.get_node("CharacterC"), 0.3): return "enqueue"
	a.is_downed = true
	b.free()
	c.resume()
	if c.spent != 1 or c.queue_status().size() != 1 or c.history_status().size() != 2 or a.get_node("CombatHost").manual_control: return "invalid queued actor skip/leak"
	return null

func test_predicted_move_origin_actual_start_no_snap() -> Variant:
	if not await setup(): return "start failed"
	var origin: Vector3 = a.global_position
	var target: Vector3 = origin + Vector3(1, 0, 0)
	if not c.preview_move(a, target) or not c.confirm_preview(a): return c.last_error
	if not c.begin_preview(a) or c.intervention_status(a).command.origin != target: return "predicted origin"
	if c.preview_move(a, target + Vector3(3.01, 0, 0)): return "prediction radius overflow"
	if not c.preview_move(a, target + Vector3(1, 0, 0)) or not c.confirm_preview(a): return "chained move"
	a.global_position = origin - Vector3(3, 0, 0)
	var displaced: Vector3 = a.global_position
	c.resume()
	if a.global_position != displaced or c.spent != 0 or not c.queue_status().is_empty() or c.history_status().size() != 2 or a.get_node("CombatHost").manual_control: return "actual-start radius revalidation/snap"
	return null
