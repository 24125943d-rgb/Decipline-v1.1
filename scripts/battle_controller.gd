extends Node
## Scene-local lifecycle. Camera transforms are never touched.
signal state_changed(state: String)
signal battle_started
signal battle_paused
signal battle_resumed
signal battle_ended(result: BattleResult)
var state: String = "preparation"
var _owns_pause: bool = false
var _bootstrap: Node
@export var enemy_ai: bool = false
@export var time_limit_seconds: float = 0.0
var request: BattleRequest = null
var result: BattleResult = null
var rng: RandomNumberGenerator = RandomNumberGenerator.new()
var allies: Array[Character] = []
var enemies: Array[Character] = []
var elapsed: float = 0.0

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_bootstrap = get_node("../AIBootstrap")
	for child: Node in get_parent().get_children():
		if child is Camera3D:
			child.process_mode = Node.PROCESS_MODE_ALWAYS

func friendly_roster() -> Array[Node]:
	var result_list: Array[Node] = []
	for letter: String in ["A", "B", "C"]:
		var actor: Node = get_node_or_null("../Character" + letter)
		if is_instance_valid(actor):
			result_list.append(actor)
	return result_list

func enemy_roster() -> Array[Character]:
	var result_list: Array[Character] = []
	for letter: String in ["D", "E", "F", "G"]:
		var actor: Character = get_node_or_null("../Character" + letter) as Character
		if is_instance_valid(actor):
			result_list.append(actor)
	return result_list

func _collect_fighters() -> void:
	allies.clear()
	enemies.clear()
	var parent_node: Node = get_parent()
	if parent_node == null:
		return
	for child: Node in parent_node.get_children():
		var fighter: Character = child as Character
		if fighter != null:
			if fighter.stance == 1:
				allies.append(fighter)
			elif fighter.stance == -1:
				enemies.append(fighter)

func apply_request(new_request: BattleRequest) -> bool:
	if state != "preparation" or request != null or new_request == null:
		return false
	var problems: PackedStringArray = new_request.validate()
	if not problems.is_empty():
		push_warning("BattleController: invalid BattleRequest: %s" % ", ".join(problems))
		return false
	request = new_request
	time_limit_seconds = request.time_limit_seconds
	intervention_limit = request.adjustment_budget
	if request.random_seed != 0:
		rng.seed = request.random_seed
	_collect_fighters()
	for fighter: Character in allies:
		_apply_modifiers(fighter, request.ally_hp_multiplier, request.ally_damage_multiplier)
	for fighter: Character in enemies:
		_apply_modifiers(fighter, request.enemy_hp_multiplier, request.enemy_damage_multiplier)
	return true

func _apply_modifiers(fighter: Character, hp_multiplier: float, damage_multiplier: float) -> void:
	if not is_equal_approx(hp_multiplier, 1.0):
		fighter.max_hp = maxi(1, roundi(fighter.max_hp * hp_multiplier))
		fighter.hp = fighter.max_hp
	if not is_equal_approx(damage_multiplier, 1.0):
		var attack_component: CharacterAttack = fighter.get_node_or_null("Attack") as CharacterAttack
		if attack_component != null:
			attack_component.damage = roundi(attack_component.damage * damage_multiplier)

func _state(value: String) -> void:
	state = value
	state_changed.emit(value)

func start() -> bool:
	if state != "preparation" or get_tree().paused:
		return false
	_collect_fighters()
	elapsed = 0.0
	result = null
	_state("preparing")
	_bootstrap.prepare_and_start()
	return true

func _process(delta: float) -> void:
	if state == "preparing":
		if _bootstrap.state == "started":
			_collect_fighters()
			for fighter: Character in allies + enemies:
				if is_instance_valid(fighter) and not fighter.downed.is_connected(_on_fighter_downed):
					fighter.downed.connect(_on_fighter_downed)
			_state("running")
			battle_started.emit()
			if enemy_ai:
				_start_enemy_brains()
			_check_end()
		elif _bootstrap.state == "failed":
			end()
	elif state == "running" and not get_tree().paused:
		advance(delta)

func advance(delta: float) -> void:
	if state != "running":
		return
	elapsed += delta
	if time_limit_seconds > 0.0 and elapsed >= time_limit_seconds:
		_finish_outcome(BattleResult.Outcome.TIMEOUT)

func _start_enemy_brains() -> void:
	for enemy: Character in enemies:
		if not is_instance_valid(enemy):
			continue
		var decipline: CharacterDecipline = enemy.get_node_or_null("Decipline") as CharacterDecipline
		if decipline != null and decipline.is_running():
			continue
		var brain: EnemyBrain = enemy.get_node_or_null("EnemyBrain") as EnemyBrain
		if brain == null:
			brain = EnemyBrain.new()
			brain.name = "EnemyBrain"
			enemy.add_child(brain)
		brain.start()

func _on_fighter_downed() -> void:
	_check_end()

func _check_end() -> void:
	if state != "running":
		return
	if allies.is_empty() or enemies.is_empty():
		return
	var allies_down: bool = _all_downed(allies)
	var enemies_down: bool = _all_downed(enemies)
	if allies_down:
		_finish_outcome(BattleResult.Outcome.DEFEAT)
	elif enemies_down:
		_finish_outcome(BattleResult.Outcome.VICTORY)

func _all_downed(group: Array[Character]) -> bool:
	for fighter: Character in group:
		if is_instance_valid(fighter) and fighter.is_alive():
			return false
	return true

func _finish_outcome(outcome: BattleResult.Outcome) -> void:
	if state != "running":
		return
	result = _build_result(outcome)
	end()
	battle_ended.emit(result)

func _build_result(outcome: BattleResult.Outcome) -> BattleResult:
	var built: BattleResult = BattleResult.new()
	built.outcome = outcome
	built.duration_seconds = elapsed
	if request != null:
		built.battle_id = request.battle_id
		built.random_seed = request.random_seed
	for fighter: Character in allies:
		built.units.append(_unit_entry(fighter, "ally"))
	for fighter: Character in enemies:
		built.units.append(_unit_entry(fighter, "enemy"))
	return built

func _unit_entry(fighter: Character, side: String) -> Dictionary:
	if not is_instance_valid(fighter):
		return {"name": "", "side": side, "hp": 0, "max_hp": 0, "alive": false}
	return {
		"name": str(fighter.name),
		"side": side,
		"hp": fighter.hp,
		"max_hp": fighter.max_hp,
		"alive": fighter.is_alive(),
	}

func pause() -> bool:
	if state != "running":
		return false
	_owns_pause = not get_tree().paused
	get_tree().paused = true
	_state("paused")
	battle_paused.emit()
	return true

func resume() -> bool:
	if state != "paused":
		return false
	_activate_orders()
	_release_pause()
	_state("running")
	battle_resumed.emit()
	return true

func end() -> void:
	_finish_active("cancelled")
	_queue.clear()
	_history.clear()
	_orders.clear()
	for fighter: Character in allies + enemies:
		if is_instance_valid(fighter) and fighter.downed.is_connected(_on_fighter_downed):
			fighter.downed.disconnect(_on_fighter_downed)
		if is_instance_valid(fighter):
			var brain: EnemyBrain = fighter.get_node_or_null("EnemyBrain") as EnemyBrain
			if brain != null:
				brain.stop()
	for actor: Node in friendly_roster():
		var component: Node = actor.get_node_or_null("Decipline")
		var host: Node = actor.get_node_or_null("CombatHost")
		if host != null:
			host.battle_suspended = false
		if component != null:
			component.stop()
			component.battle_locked = false
			component.prepared_snapshot = {}
		if host != null:
			host.end_manual_control(host.manual_generation)
	if is_instance_valid(_bootstrap):
		_bootstrap.state = "ended"
		_bootstrap.set_process(false)
	_release_pause()
	_state("ended")

func _release_pause() -> void:
	if _owns_pause and is_inside_tree():
		get_tree().paused = false
	_owns_pause = false

func _exit_tree() -> void:
	end()

@export var intervention_limit: int = 3
@export var move_radius: float = 3.0
@export var facing_hold_seconds: float = 0.4
@export var manual_timeout_seconds: float = 5.0
var spent: int = 0
var last_error: String = ""
var _orders: Dictionary = {}
var _queue: Array[Dictionary] = []
var _active: Dictionary = {}
var _history: Array[Dictionary] = []
var _next_id: int = 1
var last_confirmed_id: int = -1

func _reject(message: String) -> bool:
	last_error = message
	return false

func _eligible(actor: Node) -> bool:
	return is_instance_valid(actor) and actor.is_inside_tree() and not actor.is_queued_for_deletion() and friendly_roster().has(actor) and not actor.is_downed and actor.get_node_or_null("CombatHost") != null

func get_predicted_pose(actor: Node3D) -> Dictionary:
	if not is_instance_valid(actor) or not actor.is_inside_tree():
		return {}
	var pose: Dictionary = {"position": actor.global_position, "yaw": actor.global_rotation.y, "valid": true, "steps": []}
	var commands: Array[Dictionary] = []
	if not _active.is_empty() and _active.actor == actor:
		commands.append(_active)
	for command: Dictionary in _queue:
		if command.actor == actor:
			commands.append(command)
	for command: Dictionary in commands:
		var step: Dictionary = command.duplicate(true)
		step.origin = pose.position
		_apply_predicted_command(pose, step)
		pose.steps.append(step)
	return pose.duplicate(true)

func _apply_predicted_command(pose: Dictionary, command: Dictionary) -> void:
	command.valid = true
	if command.kind == "move":
		var offset: Vector3 = command.destination - pose.position
		offset.y = 0.0
		command.valid = offset.is_finite() and offset.length() <= maxf(0.0, move_radius) + 0.0001
		pose.yaw = _direction_yaw(offset, pose.yaw)
		pose.position = command.destination
	elif command.kind == "turn":
		pose.yaw = command.yaw
	pose.valid = pose.valid and command.valid
	command.predicted_position = pose.position
	command.predicted_yaw = pose.yaw

func _direction_yaw(direction: Vector3, fallback: float) -> float:
	if not direction.is_finite() or Vector2(direction.x, direction.z).length_squared() < 0.000001:
		return fallback
	return atan2(-direction.x, -direction.z)

## UI-only candidate clamping; preview_move/confirmation remain strict.
func clamp_preview_point(actor: Node3D, point: Vector3) -> Vector3:
	var pose: Dictionary = get_predicted_pose(actor)
	if pose.is_empty():
		return point
	var origin: Vector3 = pose.position
	if not point.is_finite():
		return origin
	var offset: Vector3 = point - origin
	offset.y = 0.0
	return origin + offset.limit_length(maxf(0.0, move_radius))

## Pure overlay for either hover or locked UI point; never writes the actor.
func get_preview_pose(actor: Node3D, kind: String, point: Vector3) -> Dictionary:
	var pose: Dictionary = get_predicted_pose(actor)
	if pose.is_empty():
		return pose
	var command: Dictionary = {"actor": actor, "kind": kind, "point": point, "origin": pose.position}
	if kind == "move":
		command.destination = Vector3(point.x, pose.position.y, point.z)
	elif kind == "turn":
		command.yaw = _direction_yaw(point - pose.position, pose.yaw)
	_apply_predicted_command(pose, command)
	pose.preview = command
	return pose.duplicate(true)

func preview_turn_point(actor: Node3D, point: Vector3) -> bool:
	if not point.is_finite() or not begin_preview(actor):
		return false
	_orders[actor].kind = "turn"
	_orders[actor].point = point
	_refresh_preview(actor)
	return true

func _refresh_preview(actor: Node3D) -> void:
	if not _orders.has(actor):
		return
	var pose: Dictionary = get_predicted_pose(actor)
	if pose.is_empty():
		return
	var order: Dictionary = _orders[actor]
	order.origin = pose.position
	if order.kind == "turn" and order.has("point"):
		order.yaw = _direction_yaw(order.point - pose.position, pose.yaw)
	_apply_predicted_command(pose, order)

func begin_preview(actor: Node) -> bool:
	if state != "paused" or not _eligible(actor):
		return _reject("Only live friendly actors may edit while paused.")
	if _orders.has(actor):
		_refresh_preview(actor)
		return true
	var pose: Dictionary = get_predicted_pose(actor)
	_orders[actor] = {"actor": actor, "origin": pose.position, "kind": "", "active": false}
	last_error = ""
	return true

func preview_turn(actor: Node, yaw: float) -> bool:
	if not is_finite(yaw) or not begin_preview(actor):
		return _reject("Invalid facing or battle state.")
	if _orders[actor].active:
		return _reject("Cancel active command before replacing it.")
	_orders[actor].confirmed = false
	_orders[actor].kind = "turn"
	_orders[actor].erase("point")
	_orders[actor].yaw = yaw
	return true

## destination uses world X/Z. This planar arena requires the named Floor below it.
func preview_move(actor: Node, destination: Vector3) -> bool:
	if not destination.is_finite() or not begin_preview(actor):
		return _reject("Invalid destination or battle state.")
	var order: Dictionary = _orders[actor]
	if order.active:
		return _reject("Cancel active command before replacing it.")
	var offset: Vector3 = destination - order.origin
	offset.y = 0.0
	if offset.length() > maxf(0.0, move_radius):
		return _reject("Destination exceeds movement radius.")
	var floor_node: Node = get_node_or_null("../Floor")
	var ray := PhysicsRayQueryParameters3D.create(Vector3(destination.x, order.origin.y + 2.0, destination.z), Vector3(destination.x, order.origin.y - 3.0, destination.z), 1)
	var hit: Dictionary = actor.get_world_3d().direct_space_state.intersect_ray(ray)
	if hit.is_empty() or hit.collider != floor_node or hit.normal.y < 0.9:
		return _reject("Destination has no safe arena ground.")
	destination.y = order.origin.y
	order.kind = "move"
	order.destination = destination
	order.point = destination
	last_error = ""
	return true

func confirm_preview(actor: Node) -> bool:
	if state != "paused" or not _eligible(actor) or not _orders.has(actor):
		return _reject("No eligible paused preview.")
	if _orders[actor].kind == "":
		return _reject("No editable command.")
	_refresh_preview(actor)
	if not _orders[actor].get("valid", false):
		return _reject("Preview exceeds movement radius after queue change.")
	if _orders[actor].kind == "move" and not preview_move(actor, _orders[actor].destination):
		return false
	if spent + _queue.size() >= maxi(0, intervention_limit):
		return _reject("No unreserved interventions remaining.")
	var command: Dictionary = _orders[actor].duplicate(true)
	command.erase("confirmed")
	command.erase("active")
	command.merge({"id": _next_id, "actor": actor, "actor_name": str(actor.name), "status": "queued"})
	last_confirmed_id = _next_id
	_next_id += 1
	_queue.append(command)
	_orders.erase(actor)
	last_error = ""
	return true

func cancel_preview(actor: Node) -> bool:
	if state != "paused":
		return _reject("Editing requires Pause.")
	return _orders.erase(actor)

func delete_command(id: int) -> bool:
	if state != "paused":
		return _reject("Deleting requires Pause.")
	if not _active.is_empty() and _active.id == id:
		return cancel_current(id)
	for index: int in _queue.size():
		if _queue[index].id == id:
			var command: Dictionary = _queue.pop_at(index)
			command.status = "cancelled"
			_history.append(command)
			last_error = ""
			return true
	return _reject("Select a queued or running command.")

func cancel_current(id: int) -> bool:
	if state != "paused" or _active.is_empty() or _active.id != id:
		return _reject("Only the paused active command can be cancelled.")
	_finish_active("cancelled")
	last_error = ""
	return true

func queue_status() -> Array[Dictionary]:
	var result: Array[Dictionary] = []
	if not _active.is_empty():
		result.append(_active.duplicate(true))
	for command: Dictionary in _queue:
		result.append(command.duplicate(true))
	for command: Dictionary in result:
		if is_instance_valid(command.actor):
			for step: Dictionary in get_predicted_pose(command.actor).steps:
				if step.id == command.id:
					command.merge(step, true)
	return result

func history_status() -> Array[Dictionary]:
	return _history.duplicate(true)

func intervention_status(actor: Node) -> Dictionary:
	if is_instance_valid(actor):
		_refresh_preview(actor)
	return {"state": state, "remaining": maxi(0, intervention_limit - spent - _queue.size()), "reserved": _queue.size(), "error": last_error, "command": _orders.get(actor, {}).duplicate(true)}

func _finish_active(status: String) -> void:
	if _active.is_empty():
		return
	var host: Variant = _active.get("host")
	if is_instance_valid(host):
		host.end_manual_control(_active.token)
	_active.status = status
	_history.append(_active.duplicate(true))
	_active = {}

func _activate_orders() -> void:
	# Resume retains the existing token and elapsed time. Never restart it.
	while _active.is_empty() and not _queue.is_empty():
		var command: Dictionary = _queue.pop_front()
		var actor: Variant = command.actor
		if not is_instance_valid(actor) or not _eligible(actor) or spent >= intervention_limit:
			command.status = "failed"
			_history.append(command)
			continue
		var origin: Vector3 = actor.global_position
		if command.kind == "move":
			var offset: Vector3 = command.destination - origin
			offset.y = 0
			var ray := PhysicsRayQueryParameters3D.create(origin + Vector3(offset.x, 2, offset.z), origin + Vector3(offset.x, -3, offset.z), 1)
			var hit: Dictionary = actor.get_world_3d().direct_space_state.intersect_ray(ray)
			if offset.length() > maxf(0, move_radius) + 0.0001 or hit.is_empty() or hit.collider != get_node_or_null("../Floor") or hit.normal.y < 0.9:
				command.status = "failed"
				_history.append(command)
				continue
		command.merge({"execution_origin": origin, "host": actor.get_node("CombatHost"), "elapsed": 0.0, "blocked": 0.0})
		command.token = command.host.begin_manual_control()
		command.status = "running"
		_active = command
		spent += 1
		if command.kind == "turn":
			_set_actor_yaw(actor, command.yaw)

func _physics_process(delta: float) -> void:
	if not _active.is_empty():
		var actor: Variant = _active.actor
		var host: Variant = _active.host
		if not is_instance_valid(actor) or not _eligible(actor) or not is_instance_valid(host) or not host.is_inside_tree() or not host.manual_control or host.manual_generation != _active.token:
			_finish_active("failed")
	if state != "running" or get_tree().paused:
		return
	_activate_orders()
	if _active.is_empty():
		return
	var order: Dictionary = _active
	var actor: Node = order.actor
	order.elapsed += delta
	var terminal: String = ""
	if order.kind == "turn":
		if order.elapsed >= maxf(0, facing_hold_seconds):
			terminal = "done"
	else:
		var displacement: Vector3 = order.destination - actor.global_position
		displacement.y = 0
		var movement: Node = actor.get_node_or_null("Movement")
		if displacement.length() < 0.005:
			terminal = "done"
		elif movement == null or order.elapsed >= manual_timeout_seconds or order.blocked >= 0.5:
			terminal = "failed"
		else:
			var before: Vector3 = actor.global_position
			_set_actor_yaw(actor, _direction_yaw(displacement, actor.global_rotation.y))
			actor.velocity = displacement.normalized() * minf(movement.speed, displacement.length() / maxf(delta, 0.000001))
			actor.move_and_slide()
			order.blocked = order.blocked + delta if before.distance_to(actor.global_position) < 0.0001 else 0.0
	if terminal != "":
		_finish_active(terminal)
		# Synchronous transfer: no AI frame between consecutive commands.
		_activate_orders()

func _set_actor_yaw(actor: Node3D, yaw: float) -> void:
	var transform: Transform3D = actor.global_transform
	transform.basis = transform.basis.rotated(Vector3.UP, yaw - actor.global_rotation.y)
	actor.global_transform = transform
