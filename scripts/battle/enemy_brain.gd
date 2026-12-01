class_name EnemyBrain
extends Node
## Minimal code-driven enemy behaviour: see the nearest hostile -> chase until in range -> attack.
## It issues the same CombatHost commands a block program would (program_chase / program_attack),
## so vision, range, cooldown and stance rules are identical for every fighter.
## Child of a Character; never replaces the Character's script. BattleManager adds and stops it.

var running: bool = false
var _generation: int = 0
var _chasing: bool = false
var _character: Character = null
var _host: CharacterCombatHost = null


func _ready() -> void:
	set_physics_process(false)


func _exit_tree() -> void:
	stop()


func is_running() -> bool:
	return running


## Returns false if already running or the parent is not a Character.
func start() -> bool:
	if running:
		return false
	_character = get_parent() as Character
	if _character == null:
		return false
	_host = _resolve_host()
	if _host == null:
		return false
	_generation += 1
	_chasing = false
	running = true
	set_physics_process(true)
	return true


func stop() -> void:
	if not running:
		return
	running = false
	_generation += 1
	_chasing = false
	set_physics_process(false)
	if is_instance_valid(_host):
		_host.cancel()


func _resolve_host() -> CharacterCombatHost:
	for child: Node in _character.get_children():
		if child is CharacterCombatHost:
			return child as CharacterCombatHost
	var created := CharacterCombatHost.new()
	created.name = "CombatHost"
	_character.add_child(created) # its _ready finds the Attack / Movement / Vision siblings
	return created


func _physics_process(_delta: float) -> void:
	if not is_instance_valid(_character) or not is_instance_valid(_host) or _character.is_downed:
		stop()
		return
	if _chasing:
		return
	var target: Character = _host.program_visible_closest
	if target == null:
		return # nothing visible: stand still until something shows up
	var attack_component: CharacterAttack = _host.attack_range
	if not is_instance_valid(attack_component):
		return
	if attack_component.is_in_range(target):
		_host.program_attack(target) # returns false while on cooldown; just try again next tick
	else:
		_chase(target, _generation)


func _chase(target: Character, token: int) -> void:
	var host_ref: WeakRef = weakref(_host)
	_chasing = true
	var host_obj: CharacterCombatHost = host_ref.get_ref() as CharacterCombatHost
	if host_obj != null:
		await host_obj.program_chase(target)
	if is_instance_valid(self) and token == _generation:
		_chasing = false
