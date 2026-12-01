class_name BattleManager
extends Node
## Owns the lifecycle of ONE battle: start -> running <-> paused -> ended.
##
## Fighters are the Character nodes found under [member fighters_root_path] (default: the scene
## root this node belongs to). stance == 1 is the player's side, stance == -1 the enemy side,
## 0 is ignored.
##
## WIN/LOSE: when a side is completely downed (or the time limit passes) the battle ends exactly
## once: all behaviour is stopped, then [signal battle_ended] fires with a BattleResult.
##
## PAUSE & ADJUST: [method pause] freezes everybody. While paused the player may queue a limited
## number of adjustments (turn / short move / attack) for allied units. [method resume] runs the
## queue in order, then unfreezes the world and restarts the stopped programs.
## The UI only calls queue_* / pause / resume; the rules live here.
##
## The manager never edits home-base data, rewards or inventory.

signal battle_started
signal battle_paused
signal battle_resumed
signal battle_ended(result: BattleResult)
## Fired whenever the queue changes; UI shows "used / budget".
signal adjustments_changed(used: int, budget: int)
## Fired for each queued adjustment while resuming, with whether it actually worked.
signal adjustment_executed(index: int, kind: String, success: bool)

enum State { IDLE, RUNNING, PAUSED, RESUMING, ENDED }

@export var autostart: bool = false
## Node whose Character descendants fight. Empty = the scene root this node belongs to.
@export var fighters_root_path: NodePath = NodePath("")
## 0 = no time limit. When reached the battle ends as TIMEOUT. (BattleRequest overrides it.)
@export var time_limit_seconds: float = 0.0
## Give enemies a simple chase-and-attack brain when the battle starts
## (skipped for enemies that already run a block program).
@export var enemy_ai: bool = true
## How many adjustments may be queued per battle. (BattleRequest overrides it.)
@export var adjustment_budget: int = 3
## Longest single move adjustment, in metres.
@export var max_move_distance: float = 4.0
## DEBUG ONLY: P pause/resume, T turn 90, M move 2m, G attack nearest enemy, U undo (first ally).
@export var debug_keys: bool = false

var state: State = State.IDLE
var result: BattleResult = null
var request: BattleRequest = null
var rng := RandomNumberGenerator.new()
var allies: Array[Character] = []
var enemies: Array[Character] = []
var elapsed: float = 0.0

var _queue: Array[Dictionary] = []
var _frozen: Dictionary = {} # Character -> process_mode before freezing
var _resume_deciplines: Array[CharacterDecipline] = []
var _resume_brains: Array[EnemyBrain] = []


func _ready() -> void:
	set_process(false)
	if autostart:
		start.call_deferred()


func _exit_tree() -> void:
	_stop_all_behaviour()
	_disconnect_signals()
	_unfreeze_all()
	result = null
	request = null
	rng = null
	allies.clear()
	enemies.clear()
	_queue.clear()
	_resume_deciplines.clear()
	_resume_brains.clear()


func _process(delta: float) -> void:
	advance(delta)


func _unhandled_input(event: InputEvent) -> void:
	var key := event as InputEventKey
	if not debug_keys or key == null or not key.pressed or key.echo:
		return
	match key.keycode:
		KEY_P:
			if state == State.RUNNING:
				pause()
			elif state == State.PAUSED:
				resume()
		KEY_T:
			print("queue_turn: ", queue_turn(_first_ally(), 90.0))
		KEY_M:
			var unit: Character = _first_ally()
			if unit != null:
				print("queue_move: ", queue_move_forward(unit, 2.0))
		KEY_G:
			print("queue_attack: ", queue_attack(_first_ally(), _first_living(enemies)))
		KEY_U:
			print("undo_last: ", undo_last())


# ------------------------------------------------------------------ setup

## Optional. Call BEFORE start(). Applies limits and per-run modifiers from the request.
## Returns false if the request is invalid, already applied, or the battle already started.
func apply_request(new_request: BattleRequest) -> bool:
	if state != State.IDLE or request != null or new_request == null:
		return false
	var problems: PackedStringArray = new_request.validate()
	if not problems.is_empty():
		push_warning("BattleManager: invalid BattleRequest: %s" % ", ".join(problems))
		return false
	request = new_request
	time_limit_seconds = request.time_limit_seconds
	adjustment_budget = request.adjustment_budget
	if request.random_seed != 0:
		rng.seed = request.random_seed
	_collect_fighters()
	for fighter: Character in allies:
		_apply_modifiers(fighter, request.ally_hp_multiplier, request.ally_damage_multiplier)
	for fighter: Character in enemies:
		_apply_modifiers(fighter, request.enemy_hp_multiplier, request.enemy_damage_multiplier)
	return true


## Returns false (and does nothing) if already started or if a side has no fighters.
func start() -> bool:
	if state != State.IDLE:
		return false
	_collect_fighters()
	if allies.is_empty() or enemies.is_empty():
		push_warning("BattleManager: needs at least one ally (stance 1) and one enemy (stance -1).")
		allies.clear()
		enemies.clear()
		return false
	for fighter: Character in allies + enemies:
		fighter.downed.connect(_on_fighter_downed.bind(fighter))
		fighter.hit_received.connect(_on_fighter_hit_received.bind(fighter))
	elapsed = 0.0
	state = State.RUNNING
	set_process(true)
	print("BattleManager: started, allies=%d enemies=%d" % [allies.size(), enemies.size()])
	battle_started.emit()
	# Start the compiled, linked ally programs before enemy brains so both teams
	# enter the same running lifecycle. A missing/invalid program is logged clearly.
	for ally: Character in allies:
		var discipline := ally.get_node_or_null("Decipline") as CharacterDecipline
		if discipline != null and not discipline.is_running() and not discipline.block_lab_path.is_empty():
			if not discipline.start():
				push_warning("BattleManager: allied program did not start for %s: %s" % [ally.name, discipline.last_problems])
	if enemy_ai:
		_start_enemy_brains()
	_check_end()
	return true


## Advances the battle clock (only while RUNNING; pausing stops the clock).
## Called every frame by _process; public so tests can drive time.
func advance(delta: float) -> void:
	if state != State.RUNNING:
		return
	elapsed += delta
	if time_limit_seconds > 0.0 and elapsed >= time_limit_seconds:
		_finish(BattleResult.Outcome.TIMEOUT)


func is_running() -> bool:
	return state == State.RUNNING


func is_paused() -> bool:
	return state == State.PAUSED


# ------------------------------------------------------------------ pause & adjust

## Freezes the battle. Programs and enemy brains are stopped (and restarted on resume).
func pause() -> bool:
	if state != State.RUNNING:
		return false
	state = State.PAUSED
	set_process(false)
	_resume_deciplines.clear()
	_resume_brains.clear()
	for fighter: Character in allies + enemies:
		if not is_instance_valid(fighter):
			continue
		var decipline := fighter.get_node_or_null("Decipline") as CharacterDecipline
		if decipline != null and not decipline.block_lab_path.is_empty():
			_resume_deciplines.append(decipline)
			if decipline.is_running():
				decipline.stop()
		var brain := fighter.get_node_or_null("EnemyBrain") as EnemyBrain
		if brain != null and brain.is_running():
			_resume_brains.append(brain)
			brain.stop()
		var host := fighter.get_node_or_null("CombatHost") as CharacterCombatHost
		if host != null:
			host.cancel()
		_freeze(fighter)
	_queue.clear()
	battle_paused.emit()
	adjustments_changed.emit(0, adjustment_budget)
	return true


## Runs the queued adjustments in order, then resumes the battle.
## Returns true if resuming started; [signal battle_resumed] fires when it is done.
func resume() -> bool:
	if state != State.PAUSED:
		return false
	state = State.RESUMING
	_run_resume()
	return true


## Each queue_* returns {ok: bool, reason: String, index: int, remaining: int}.
## reason is one of: not_paused, invalid_unit, unit_downed, budget_exhausted, no_movement,
## no_attack, bad_direction, bad_distance, invalid_target.
func queue_turn(unit: Character, yaw_degrees: float) -> Dictionary:
	var check: Dictionary = _check_queueable(unit)
	if not check.ok:
		return check
	return _push({"kind": "turn", "unit": unit, "yaw_degrees": yaw_degrees})


func queue_move(unit: Character, direction: Vector3, distance: float) -> Dictionary:
	var check: Dictionary = _check_queueable(unit)
	if not check.ok:
		return check
	if unit.get_node_or_null("Movement") as CharacterMovement == null:
		return _fail("no_movement")
	var flat := Vector3(direction.x, 0.0, direction.z)
	if flat.is_zero_approx():
		return _fail("bad_direction")
	if distance <= 0.0 or distance > max_move_distance:
		return _fail("bad_distance")
	return _push({"kind": "move", "unit": unit, "direction": flat.normalized(), "distance": distance, "use_current_forward": false})


## Queues a forward move that evaluates the unit's live facing at execution time
## (so queuing Turn + Move moves along the new turned heading rather than the pre-turn heading).
func queue_move_forward(unit: Character, distance: float) -> Dictionary:
	var check: Dictionary = _check_queueable(unit)
	if not check.ok:
		return check
	if unit.get_node_or_null("Movement") as CharacterMovement == null:
		return _fail("no_movement")
	if distance <= 0.0 or distance > max_move_distance:
		return _fail("bad_distance")
	var fallback := Vector3(-unit.global_transform.basis.z.x, 0.0, -unit.global_transform.basis.z.z).normalized()
	return _push({"kind": "move", "unit": unit, "direction": fallback, "distance": distance, "use_current_forward": true})


## "Trigger an action directly": the unit faces the target and attacks it once.
## Range is checked when the adjustment runs, not when it is queued.
func queue_attack(unit: Character, target: Character) -> Dictionary:
	var check: Dictionary = _check_queueable(unit)
	if not check.ok:
		return check
	if unit.get_node_or_null("Attack") as CharacterAttack == null:
		return _fail("no_attack")
	if target == null or not enemies.has(target) or not target.is_alive():
		return _fail("invalid_target")
	return _push({"kind": "attack", "unit": unit, "target": target})


## Removes the last queued adjustment and refunds it.
func undo_last() -> bool:
	if state != State.PAUSED or _queue.is_empty():
		return false
	_queue.pop_back()
	adjustments_changed.emit(_queue.size(), adjustment_budget)
	return true


func adjustments_used() -> int:
	return _queue.size()


func adjustments_remaining() -> int:
	return maxi(adjustment_budget - _queue.size(), 0)


## Read-only summary for the UI.
func get_snapshot() -> Dictionary:
	var kinds: Array[String] = []
	for item: Dictionary in _queue:
		kinds.append(item.kind)
	return {
		"state": State.keys()[state], "elapsed": elapsed,
		"budget": adjustment_budget, "used": _queue.size(), "queued": kinds,
	}


func _check_queueable(unit: Character) -> Dictionary:
	if state != State.PAUSED:
		return _fail("not_paused")
	if unit == null or not allies.has(unit):
		return _fail("invalid_unit")
	if not unit.is_alive():
		return _fail("unit_downed")
	if _queue.size() >= adjustment_budget:
		return _fail("budget_exhausted")
	return {"ok": true}


func _fail(reason: String) -> Dictionary:
	return {"ok": false, "reason": reason, "index": -1, "remaining": adjustments_remaining()}


func _push(item: Dictionary) -> Dictionary:
	_queue.append(item)
	adjustments_changed.emit(_queue.size(), adjustment_budget)
	return {"ok": true, "reason": "", "index": _queue.size() - 1, "remaining": adjustments_remaining()}


func _run_resume() -> void:
	var index: int = 0
	for item: Dictionary in _queue.duplicate():
		var unit: Character = item.unit
		var success: bool = false
		if state == State.RESUMING and is_instance_valid(unit) and unit.is_alive():
			_unfreeze(unit) # only the acting unit moves; the rest of the world stays frozen
			success = await _execute(item)
			if is_instance_valid(unit):
				_freeze(unit)
		adjustment_executed.emit(index, item.kind, success)
		index += 1
	_queue.clear()
	if state != State.RESUMING: # freed or ended while executing
		return
	_unfreeze_all()
	for fighter: Character in allies + enemies:
		if not is_instance_valid(fighter):
			continue
		var vision := fighter.get_node_or_null("Vision") as CharacterVision
		if vision != null:
			vision.request_update()
	state = State.RUNNING
	set_process(true)
	_check_end() # an adjustment may have decided the fight
	if state != State.RUNNING:
		return
	for decipline: CharacterDecipline in _resume_deciplines:
		if is_instance_valid(decipline):
			decipline.start()
	for brain: EnemyBrain in _resume_brains:
		if is_instance_valid(brain):
			brain.start()
	_resume_deciplines.clear()
	_resume_brains.clear()
	battle_resumed.emit()


func _execute(item: Dictionary) -> bool:
	var unit: Character = item.unit
	match item.kind:
		"turn":
			unit.rotate_y(deg_to_rad(item.yaw_degrees))
			return true
		"move":
			var dir: Vector3 = item.direction
			if bool(item.get("use_current_forward", false)) and is_instance_valid(unit):
				var live_fwd := Vector3(-unit.global_transform.basis.z.x, 0.0, -unit.global_transform.basis.z.z)
				if not live_fwd.is_zero_approx():
					dir = live_fwd.normalized()
			return await _execute_move(unit, dir, item.distance)
		"attack":
			var attack_component := unit.get_node_or_null("Attack") as CharacterAttack
			var target: Character = item.target
			if attack_component == null or not is_instance_valid(target) or not target.is_alive():
				return false
			var heading: Vector3 = target.global_position - unit.global_position
			heading.y = 0.0
			if heading.length_squared() > 0.000001:
				unit.global_rotation = Vector3(0.0, atan2(-heading.x, -heading.z), 0.0)
			return attack_component.attack(target)
	return false


## Walks `distance` metres (stops early if blocked). Counts real displacement per physics frame.
func _execute_move(unit: Character, direction: Vector3, distance: float) -> bool:
	var movement := unit.get_node_or_null("Movement") as CharacterMovement
	if movement == null or not is_inside_tree():
		return false
	var origin: Vector3 = unit.global_position
	var last: Vector3 = origin
	var stalled: int = 0
	var frames: int = 0
	movement.move(direction)
	while is_instance_valid(unit) and frames < 600:
		await get_tree().physics_frame
		frames += 1
		if not is_instance_valid(unit):
			return false
		var here: Vector3 = unit.global_position
		if origin.distance_to(here) >= distance:
			break
		stalled = stalled + 1 if last.distance_to(here) < 0.0001 else 0
		if stalled >= 20: # blocked
			break
		last = here
	if is_instance_valid(movement):
		movement.stop()
	return is_instance_valid(unit) and origin.distance_to(unit.global_position) > 0.01


func _freeze(fighter: Character) -> void:
	if not is_instance_valid(fighter) or _frozen.has(fighter):
		return
	_frozen[fighter] = fighter.process_mode
	fighter.process_mode = Node.PROCESS_MODE_DISABLED


func _unfreeze(fighter: Variant) -> void:
	if _frozen.has(fighter):
		if is_instance_valid(fighter):
			(fighter as Node).process_mode = _frozen[fighter]
		_frozen.erase(fighter)


func _unfreeze_all() -> void:
	for fighter: Variant in _frozen.keys():
		_unfreeze(fighter)


# ------------------------------------------------------------------ fighters & win/lose

func _collect_fighters() -> void:
	allies.clear()
	enemies.clear()
	var root: Node = null
	if not fighters_root_path.is_empty():
		root = get_node_or_null(fighters_root_path)
	else:
		# Runtime-added fighters have owner == null. Scan the live scene tree, not
		# the scene-owner metadata, so BattleEntry.add_child() characters are found.
		var live_scene: Node = get_tree().current_scene
		if live_scene != null:
			root = live_scene
		else:
			root = get_parent()
	if root == null:
		push_error("BattleManager: fighter scan root is null")
		return
	_collect_from(root)
	print("[BattleManager] fighter scan root=%s -> allies=%d enemies=%d" % [root.get_path(), allies.size(), enemies.size()])
	if allies.is_empty() or enemies.is_empty():
		push_warning("[BattleManager] fighter collection empty: allies=%d enemies=%d" % [allies.size(), enemies.size()])


func _collect_from(node: Node) -> void:
	for child: Node in node.get_children():
		var fighter := child as Character
		if fighter != null:
			if fighter.stance == 1:
				allies.append(fighter)
			elif fighter.stance == -1:
				enemies.append(fighter)
			continue
		_collect_from(child)


func _apply_modifiers(fighter: Character, hp_multiplier: float, damage_multiplier: float) -> void:
	if not is_equal_approx(hp_multiplier, 1.0):
		fighter.max_hp = maxi(1, roundi(fighter.max_hp * hp_multiplier))
		fighter.hp = fighter.max_hp
	if not is_equal_approx(damage_multiplier, 1.0):
		var attack_component := fighter.get_node_or_null("Attack") as CharacterAttack
		if attack_component != null:
			attack_component.damage = roundi(attack_component.damage * damage_multiplier)


func _start_enemy_brains() -> void:
	for enemy: Character in enemies:
		var decipline := enemy.get_node_or_null("Decipline") as CharacterDecipline
		if decipline != null and decipline.is_running():
			continue
		var brain := enemy.get_node_or_null("EnemyBrain") as EnemyBrain
		if brain == null:
			brain = EnemyBrain.new()
			brain.name = "EnemyBrain"
			enemy.add_child(brain)
		brain.start()


func _on_fighter_hit_received(damage: int, _sanity_damage: int, source: Node, target: Character) -> void:
	var source_name: String = str(source.name) if is_instance_valid(source) else "unknown"
	if target != null:
		print("[BattleDamage] %s hit %s for %d HP -> %d/%d" % [source_name, target.name, damage, target.hp, target.max_hp])

func _on_fighter_downed(fighter: Character) -> void:
	if is_instance_valid(fighter):
		fighter.visible = false
	print("[BattleManager] downed signal: %s" % fighter.name if is_instance_valid(fighter) else "[BattleManager] downed signal: invalid fighter")
	_check_end()


func _check_end() -> void:
	if state != State.RUNNING:
		return
	var allies_down: bool = _all_downed(allies)
	var enemies_down: bool = _all_downed(enemies)
	print("[BattleCheck] allies_down=%s enemies_down=%s allies=%s enemies=%s" % [allies_down, enemies_down, _hp_summary(allies), _hp_summary(enemies)])
	if allies_down and enemies_down:
		print("[BattleManager] simultaneous wipe-out -> DRAW")
		_finish(BattleResult.Outcome.DRAW)
	elif allies_down:
		_finish(BattleResult.Outcome.DEFEAT)
	elif enemies_down:
		_finish(BattleResult.Outcome.VICTORY)


func _hp_summary(group: Array[Character]) -> String:
	var entries: PackedStringArray = []
	for fighter: Character in group:
		if is_instance_valid(fighter):
			entries.append("%s=%d/%d" % [fighter.name, fighter.hp, fighter.max_hp])
	return ", ".join(entries)


func _all_downed(group: Array[Character]) -> bool:
	for fighter: Character in group:
		if is_instance_valid(fighter) and fighter.is_alive():
			return false
	return true


func _first_ally() -> Character:
	return _first_living(allies)


func _first_living(group: Array[Character]) -> Character:
	for fighter: Character in group:
		if is_instance_valid(fighter) and fighter.is_alive():
			return fighter
	return null


func _finish(outcome: BattleResult.Outcome) -> void:
	if state != State.RUNNING: # guarantees a single result, however many signals arrive
		return
	state = State.ENDED
	set_process(false)
	_disconnect_signals()
	_stop_all_behaviour()
	result = _build_result(outcome)
	print("BattleManager: battle ended -> %s (%.1fs)" % [result.outcome_name(), result.duration_seconds])
	battle_ended.emit(result)


## Stops block programs and any chase/attack command still in flight.
func _stop_all_behaviour() -> void:
	for fighter: Character in allies + enemies:
		if not is_instance_valid(fighter):
			continue
		var decipline := fighter.get_node_or_null("Decipline") as CharacterDecipline
		if decipline != null:
			decipline.stop()
		var brain := fighter.get_node_or_null("EnemyBrain") as EnemyBrain
		if brain != null:
			brain.stop()
		var host := fighter.get_node_or_null("CombatHost") as CharacterCombatHost
		if host != null:
			host.cancel()


func _disconnect_signals() -> void:
	for fighter: Character in allies + enemies:
		if not is_instance_valid(fighter):
			continue
		var downed_callable: Callable = _on_fighter_downed.bind(fighter)
		if fighter.downed.is_connected(downed_callable):
			fighter.downed.disconnect(downed_callable)
		var hit_callable: Callable = _on_fighter_hit_received.bind(fighter)
		if fighter.hit_received.is_connected(hit_callable):
			fighter.hit_received.disconnect(hit_callable)


func _build_result(outcome: BattleResult.Outcome) -> BattleResult:
	var built := BattleResult.new()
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
