class_name BattleRequest
extends RefCounted
## Everything the adventure flow tells the battle module BEFORE a fight starts.
## Plain data: no node references, safe to build, save and pass around.
## Which characters take part is defined by the battle scene itself (stance 1 = ally, -1 = enemy);
## the request tunes the fight (limits, per-run modifiers) and identifies it.

## Free-form id of this fight (e.g. "run3_node2"); copied into the BattleResult.
var battle_id: StringName = &""
## 0 = unseeded. Otherwise BattleManager.rng is seeded with it for reproducible randomness.
var random_seed: int = 0
## 0 = no limit. When reached the battle ends as TIMEOUT.
var time_limit_seconds: float = 0.0
## How many pause-and-adjust actions the player may queue in this fight.
var adjustment_budget: int = 3
## Per-run modifiers (1.0 = unchanged). HP also refills to the new maximum.
var ally_hp_multiplier: float = 1.0
var ally_damage_multiplier: float = 1.0
var enemy_hp_multiplier: float = 1.0
var enemy_damage_multiplier: float = 1.0


## Returns a list of problems; empty means the request is valid.
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	if time_limit_seconds < 0.0:
		problems.append("time_limit_seconds must be >= 0.")
	if adjustment_budget < 0:
		problems.append("adjustment_budget must be >= 0.")
	for pair: Array in [
		["ally_hp_multiplier", ally_hp_multiplier], ["ally_damage_multiplier", ally_damage_multiplier],
		["enemy_hp_multiplier", enemy_hp_multiplier], ["enemy_damage_multiplier", enemy_damage_multiplier]]:
		if pair[1] <= 0.0:
			problems.append("%s must be > 0." % pair[0])
	return problems


func to_dictionary() -> Dictionary:
	return {
		"battle_id": str(battle_id), "random_seed": random_seed,
		"time_limit_seconds": time_limit_seconds, "adjustment_budget": adjustment_budget,
		"ally_hp_multiplier": ally_hp_multiplier, "ally_damage_multiplier": ally_damage_multiplier,
		"enemy_hp_multiplier": enemy_hp_multiplier, "enemy_damage_multiplier": enemy_damage_multiplier,
	}


static func from_dictionary(data: Dictionary) -> RefCounted:
	var built: RefCounted = (load("res://scripts/battle/battle_request.gd") as GDScript).new()
	built.battle_id = StringName(str(data.get("battle_id", "")))
	built.random_seed = int(data.get("random_seed", 0))
	built.time_limit_seconds = float(data.get("time_limit_seconds", 0.0))
	built.adjustment_budget = int(data.get("adjustment_budget", 3))
	built.ally_hp_multiplier = float(data.get("ally_hp_multiplier", 1.0))
	built.ally_damage_multiplier = float(data.get("ally_damage_multiplier", 1.0))
	built.enemy_hp_multiplier = float(data.get("enemy_hp_multiplier", 1.0))
	built.enemy_damage_multiplier = float(data.get("enemy_damage_multiplier", 1.0))
	return built
