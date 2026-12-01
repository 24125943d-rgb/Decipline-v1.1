class_name BattleResult
extends RefCounted
## Plain data describing how one battle ended. Produced by BattleManager.
## Holds no node references and never touches home-base data: whoever receives it
## (adventure flow, home base, UI) decides what to do with it.

enum Outcome { NONE, VICTORY, DEFEAT, TIMEOUT, DRAW }

var outcome: Outcome = Outcome.NONE
var battle_id: StringName = &""
var random_seed: int = 0
var duration_seconds: float = 0.0
## One entry per fighter: {name: String, side: "ally"|"enemy", hp: int, max_hp: int, alive: bool}
var units: Array[Dictionary] = []


func is_victory() -> bool:
	return outcome == Outcome.VICTORY


func survivors(side: String = "ally") -> PackedStringArray:
	var names := PackedStringArray()
	for unit: Dictionary in units:
		if unit.side == side and unit.alive:
			names.append(unit.name)
	return names


func outcome_name() -> String:
	return Outcome.keys()[outcome]


## Serializable form, e.g. for saving or passing to UI.
func to_dictionary() -> Dictionary:
	return {
		"battle_id": str(battle_id),
		"random_seed": random_seed,
		"outcome": outcome_name(),
		"duration_seconds": duration_seconds,
		"units": units.duplicate(true),
	}
