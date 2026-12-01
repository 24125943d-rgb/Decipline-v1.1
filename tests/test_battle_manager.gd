extends Node

const CHARACTER_SCENE: String = "res://scenes/character.tscn"
var _spawned: Array[Node] = []


func after_each() -> void:
	for node in _spawned:
		if is_instance_valid(node):
			node.free()
	_spawned.clear()


## Builds a holder with `ally_count` stance-1 and `enemy_count` stance--1 characters plus a manager.
func _build(ally_count: int, enemy_count: int) -> Dictionary:
	var holder := Node.new()
	_spawned.append(holder)
	add_child(holder)
	var scene: PackedScene = load(CHARACTER_SCENE)
	var allies: Array[Character] = []
	var enemies: Array[Character] = []
	for i in ally_count:
		var ally := scene.instantiate() as Character
		ally.name = "Ally%d" % i
		ally.stance = 1
		holder.add_child(ally)
		allies.append(ally)
	for i in enemy_count:
		var enemy := scene.instantiate() as Character
		enemy.name = "Enemy%d" % i
		enemy.stance = -1
		holder.add_child(enemy)
		enemies.append(enemy)
	var manager := BattleManager.new()
	manager.enemy_ai = false # test characters have no Vision/Movement/Attack components
	holder.add_child(manager)
	return {"manager": manager, "allies": allies, "enemies": enemies}


func test_victory_when_all_enemies_downed() -> Variant:
	var b: Dictionary = _build(2, 2)
	var manager: BattleManager = b.manager
	var results: Array = []
	manager.battle_ended.connect(func(r: BattleResult) -> void: results.append(r))
	if not manager.start():
		return "start() should succeed"
	b.enemies[0].take_damage(9999)
	if not results.is_empty():
		return "Battle must not end while an enemy is still standing"
	b.enemies[1].take_damage(9999)
	if results.size() != 1:
		return "Expected exactly one battle_ended, got %d" % results.size()
	var result: BattleResult = results[0]
	if not result.is_victory():
		return "Expected VICTORY, got %s" % result.outcome_name()
	if result.survivors("ally").size() != 2:
		return "Both allies should survive"
	if not result.survivors("enemy").is_empty():
		return "No enemy should survive"
	return null


func test_defeat_when_all_allies_downed() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	b.allies[0].take_damage(9999)
	if manager.result == null or manager.result.outcome != BattleResult.Outcome.DEFEAT:
		return "Expected DEFEAT"
	return null


func test_result_is_produced_only_once() -> Variant:
	var b: Dictionary = _build(1, 2)
	var manager: BattleManager = b.manager
	var count: Array = [0]
	manager.battle_ended.connect(func(_r: BattleResult) -> void: count[0] += 1)
	manager.start()
	b.enemies[0].take_damage(9999)
	b.enemies[1].take_damage(9999)
	b.allies[0].take_damage(9999) # late event after the battle is over
	manager.advance(100.0)
	if count[0] != 1:
		return "battle_ended fired %d times" % count[0]
	if not manager.result.is_victory():
		return "A late event must not change the stored result"
	return null


func test_start_rejected_without_both_sides() -> Variant:
	var b: Dictionary = _build(1, 0)
	var manager: BattleManager = b.manager
	if manager.start():
		return "start() must fail without enemies"
	if manager.state != BattleManager.State.IDLE:
		return "Manager must stay IDLE after a rejected start"
	return null


func test_second_start_rejected() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	if manager.start():
		return "Second start() must be rejected"
	return null


func test_timeout() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.time_limit_seconds = 5.0
	manager.start()
	manager.advance(4.0)
	if manager.state != BattleManager.State.RUNNING:
		return "Should still be running before the limit"
	manager.advance(2.0)
	if manager.result == null or manager.result.outcome != BattleResult.Outcome.TIMEOUT:
		return "Expected TIMEOUT"
	return null


# ------------------------------------------------------------------ pause & adjust

func test_pause_freezes_and_resume_restores() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	var ally: Character = b.allies[0]
	var before: Node.ProcessMode = ally.process_mode
	if not manager.pause():
		return "pause() should succeed while running"
	if ally.process_mode != Node.PROCESS_MODE_DISABLED:
		return "Paused fighters must be frozen"
	if manager.state != BattleManager.State.PAUSED:
		return "State should be PAUSED"
	if not manager.resume():
		return "resume() should succeed while paused"
	await get_tree().process_frame
	if manager.state != BattleManager.State.RUNNING:
		return "State should be RUNNING after resume"
	if ally.process_mode != before:
		return "process_mode must be restored"
	return null


func test_clock_stops_while_paused() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	manager.advance(1.0)
	manager.pause()
	manager.advance(5.0)
	if not is_equal_approx(manager.elapsed, 1.0):
		return "Clock must not advance while paused (elapsed=%s)" % manager.elapsed
	return null


func test_queue_rejected_when_not_paused() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	var outcome: Dictionary = manager.queue_turn(b.allies[0], 90.0)
	if outcome.ok or outcome.reason != "not_paused":
		return "Expected not_paused, got %s" % outcome
	return null


func test_budget_and_undo() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.adjustment_budget = 2
	manager.start()
	manager.pause()
	if not manager.queue_turn(b.allies[0], 45.0).ok or not manager.queue_turn(b.allies[0], 45.0).ok:
		return "Two adjustments should fit the budget"
	var third: Dictionary = manager.queue_turn(b.allies[0], 45.0)
	if third.ok or third.reason != "budget_exhausted":
		return "Third adjustment must be refused: %s" % third
	if not manager.undo_last():
		return "undo_last should succeed"
	if manager.adjustments_remaining() != 1:
		return "Undo must refund one adjustment"
	return null


func test_invalid_units_and_missing_components() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	manager.pause()
	var enemy_try: Dictionary = manager.queue_turn(b.enemies[0], 10.0)
	if enemy_try.ok or enemy_try.reason != "invalid_unit":
		return "Enemies cannot be adjusted: %s" % enemy_try
	var move_try: Dictionary = manager.queue_move(b.allies[0], Vector3.FORWARD, 1.0)
	if move_try.ok or move_try.reason != "no_movement":
		return "Test character has no Movement: %s" % move_try
	return null


func test_turn_adjustment_executes_on_resume() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	manager.start()
	var ally: Character = b.allies[0]
	var yaw_before: float = ally.rotation.y
	manager.pause()
	manager.queue_turn(ally, 90.0)
	manager.resume()
	await get_tree().process_frame
	var turned: float = wrapf(ally.rotation.y - yaw_before, -PI, PI)
	if absf(turned - deg_to_rad(90.0)) > 0.01:
		return "Expected a 90 degree turn, got %s rad" % turned
	if manager.state != BattleManager.State.RUNNING:
		return "Battle should be running again"
	return null


func test_turn_then_move_forward_follows_new_facing() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	var ally: Character = b.allies[0]
	var mov := CharacterMovement.new()
	mov.name = "Movement"
	mov.speed = 12.0
	ally.add_child(mov)
	ally.position = Vector3.ZERO
	ally.rotation = Vector3.ZERO # facing -Z
	manager.start()
	manager.pause()
	# Queue a 90-degree left turn (+Y rotation makes forward point to -X), then a forward move
	if not manager.queue_turn(ally, 90.0).ok:
		return "queue_turn failed"
	if not manager.has_method("queue_move_forward") or not bool(manager.call("queue_move_forward", ally, 2.0).get("ok", false)):
		return "queue_move_forward missing or failed"
	manager.resume()
	for _i: int in 45:
		if manager.state == BattleManager.State.RUNNING:
			break
		await get_tree().physics_frame
	if ally.global_position.x > -1.2 or absf(ally.global_position.z) > 0.4:
		return "Expected Turn(90) + Move(2m) to displace along -X (new facing), got %s" % str(ally.global_position)
	return null


# ------------------------------------------------------------------ BattleRequest

func test_request_modifiers_and_result_id() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	var request := BattleRequest.new()
	request.battle_id = &"run1_node2"
	request.random_seed = 42
	request.enemy_hp_multiplier = 2.0
	request.adjustment_budget = 5
	if not manager.apply_request(request):
		return "A valid request should be accepted"
	if manager.apply_request(request):
		return "A request must only be applied once"
	if b.enemies[0].max_hp != 200 or b.enemies[0].hp != 200:
		return "Enemy HP should double and refill (max_hp=%d)" % b.enemies[0].max_hp
	if manager.adjustment_budget != 5:
		return "Budget should come from the request"
	manager.start()
	b.enemies[0].take_damage(9999)
	if manager.result == null or manager.result.battle_id != &"run1_node2" or manager.result.random_seed != 42:
		return "Result must carry battle_id and seed"
	return null


func test_invalid_request_rejected() -> Variant:
	var b: Dictionary = _build(1, 1)
	var manager: BattleManager = b.manager
	var request := BattleRequest.new()
	request.ally_hp_multiplier = 0.0
	if manager.apply_request(request):
		return "Multiplier 0 must be rejected"
	return null
