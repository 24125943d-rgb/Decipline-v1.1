extends Node
## Bounded real-scene acceptance; no mouse-input claims. Reset covered as end + fresh instance.
var scene: Node
var c: Node
var actor: Character
var host: CharacterCombatHost
var component: CharacterDecipline
var victim: Character

func frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame

func setup() -> bool:
	scene = load("res://scenes/stance_trial_controller.tscn").instantiate()
	add_child(scene)
	c = scene.get_node("BattleController")
	actor = scene.get_node("CharacterA")
	component = actor.get_node("Decipline")
	victim = scene.get_node("CharacterD")
	for letter: String in ["B", "C", "E", "F", "G"]:
		var other: Character = scene.get_node("Character" + letter)
		other.stance = 1
		other.position = Vector3(40, 0.9, 40)
	victim.position = Vector3(0, 0.9, -10)
	actor.get_node("Vision").fov_degrees = 360
	c.start()
	for i: int in 180:
		await get_tree().physics_frame
		if c.state != "preparing":
			break
	if c.state != "running":
		return false
	host = actor.get_node("CombatHost")
	host.chase_timeout_seconds = 10.0
	for i: int in 90:
		await frames(1)
		if host.chase_result == CharacterCombatHost.ChaseResult.RUNNING: break
	return host.chase_result == CharacterCombatHost.ChaseResult.RUNNING

func after_each() -> void:
	if is_instance_valid(scene):
		c.end()
		await frames(3)
		scene.free()
	get_tree().paused = false

func test_same_chase_resume_and_frozen_clocks() -> Variant:
	if not await setup(): return "setup did not enter strict Chase: result=%s state=%s target=%s" % [host.chase_result, component.state, host.program_visible_closest]
	var runner: RefCounted = component._runner
	var generation: int = host.command_generation
	var commands: int = host.chase_commands
	if host.program_visible_closest != victim: return "wrong initial target"
	c.pause()
	var before: Vector3 = actor.position
	var clock: float = host.active_seconds
	actor.get_node("Attack").set("_cooldown_remaining", 1.0)
	if not c.preview_move(actor, before + Vector3(-0.5, 0, 0)) or not c.confirm_preview(actor): return c.last_error
	await frames(40)
	if actor.position != before or host.active_seconds != clock or actor.get_node("Attack").cooldown_remaining() != 1.0 or host.chase_result != CharacterCombatHost.ChaseResult.RUNNING: return "pause advanced motion/clock/cooldown/chase"
	c.resume()
	await frames(2)
	if not host.manual_control or actor.position.x >= before.x or actor.position.x <= before.x - 0.49: return "manual direction/progress invalid"
	if component._runner != runner or host.command_generation != generation or host.chase_commands != commands: return "runner advanced early"
	for i: int in 50:
		await frames(1)
		if not host.manual_control: break
	if host.manual_control or actor.position.x > before.x - 0.49: return "manual move not completed"
	await frames(3)
	if component._runner != runner or host.command_generation != generation or host.chase_commands != commands or host.program_visible_closest != victim or not actor.get_node("Movement").is_moving(): return "Chase continuation: same_runner=%s generation=%s/%s commands=%s/%s target_same=%s moving=%s result=%s" % [component._runner == runner, host.command_generation, generation, host.chase_commands, commands, host.program_visible_closest == victim, actor.get_node("Movement").is_moving(), host.chase_result]
	return null

func test_wall_fixed_origin_and_paused_preview() -> Variant:
	if not await setup(): return "setup failed"
	component.stop()
	var wall := StaticBody3D.new()
	var shape := CollisionShape3D.new()
	var box := BoxShape3D.new()
	box.size = Vector3(0.2, 3, 4)
	shape.shape = box
	wall.add_child(shape)
	scene.add_child(wall)
	wall.position = actor.position + Vector3(1, 0, 0)
	await frames(2)
	c.pause()
	var origin: Vector3 = actor.position
	if not c.preview_move(actor, origin + Vector3(2, 0, 0)) or not c.confirm_preview(actor): return c.last_error
	if c.preview_move(actor, origin + Vector3(5.01, 0, 0)): return "accepted radius overflow"
	if c.intervention_status(actor).command.origin != origin + Vector3(2, 0, 0): return "preview recentered origin"
	await frames(4)
	if actor.position != origin or c.spent != 0: return "paused confirm moved/charged"
	c.cancel_preview(actor)
	c.resume()
	await frames(65)
	if host.manual_control or not c._orders.is_empty() or actor.position.x >= origin.x + 0.7 or actor.position.distance_to(origin + Vector3(2, 0, 0)) < 0.1: return "wall did not terminate safely short of destination"
	return null

func test_three_charges_queue_cancel_and_exhaustion() -> Variant:
	if not await setup(): return "setup failed"
	component.stop()
	c.facing_hold_seconds = 0.01
	c.pause()
	for n: int in 3:
		if not c.preview_turn(actor, n * 0.1) or not c.confirm_preview(actor): return "queue confirm failed"
	if c.spent != 0 or c.queue_status().size() != 3: return "reservation charged early"
	c.preview_turn(actor, 0.9)
	if c.confirm_preview(actor): return "over-reserved budget"
	c.cancel_preview(actor)
	c.resume()
	await frames(10)
	if c.spent != 3 or host.manual_control: return "FIFO charge/release mismatch"
	c.pause()
	c.preview_turn(actor, 0.4)
	if c.confirm_preview(actor) or c.intervention_status(actor).remaining != 0: return "exhausted budget accepted"
	return null

func test_invalidation_generation_and_reset_boundary() -> Variant:
	for mode: int in 5:
		if not await setup(): return "setup failed mode %d" % mode
		c.pause()
		c.preview_turn(actor, 0.2)
		c.confirm_preview(actor)
		c.resume()
		c.pause()
		var token: int = host.manual_generation
		if mode == 0:
			var newer: int = host.begin_manual_control()
			c.cancel_preview(actor)
			if not host.manual_control or host.end_manual_control(token): return "stale cancellation stole newer ownership"
			host.end_manual_control(newer)
		elif mode == 1:
			actor.is_downed = true
		elif mode == 2:
			victim.free()
		elif mode == 3:
			actor.remove_child(host)
		else:
			actor.remove_child(component)
		await frames(4)
		if mode in [1, 2, 3, 4] and (host.manual_control or not c._orders.is_empty()): return "invalidation retained manual/order mode %d" % mode
		c.end()
		if get_tree().paused or not c._orders.is_empty() or component._runner != null or component.battle_locked or host.manual_control: return "end/reset cleanup failed mode %d" % mode
		await frames(3)
		if mode == 3: host.free()
		if mode == 4: component.free()
		scene.free()
		await frames(2)
	return null
