extends Node

func test_pause_clock_and_binding_gate() -> Variant:
	var actor: Character = Character.new()
	var host: CharacterCombatHost = CharacterCombatHost.new()
	var attack: CharacterAttack = CharacterAttack.new()
	var component: CharacterDecipline = CharacterDecipline.new()
	actor.add_child(host)
	actor.add_child(attack)
	actor.add_child(component)
	add_child(actor)
	component.battle_locked = true
	component.block_lab_path = NodePath("Changed")
	attack.set("_cooldown_remaining", 1.0)
	var before: float = host.active_seconds
	get_tree().paused = true
	for frame: int in 5:
		await get_tree().process_frame
	var failed: bool = host.execution_allowed() or host.active_seconds != before or attack.cooldown_remaining() != 1.0 or not component.block_lab_path.is_empty() or component.start()
	get_tree().paused = false
	actor.free()
	return "Paused clocks, execution gate or binding lock advanced" if failed else null

func test_manual_generation_rejects_stale_release() -> Variant:
	var actor: Character = Character.new()
	var host: CharacterCombatHost = CharacterCombatHost.new()
	actor.add_child(host)
	add_child(actor)
	var first: int = host.begin_manual_control()
	var second: int = host.begin_manual_control()
	var failed: bool = host.end_manual_control(first) or not host.manual_control or not host.end_manual_control(second)
	actor.free()
	return "Stale manual ownership token accepted" if failed else null
