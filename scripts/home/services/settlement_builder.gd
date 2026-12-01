class_name SettlementBuilder
extends RefCounted
## D 侧构造 settlement 字典的辅助工具，保证字段名与 SettlementService 一致。


static func make(settlement_id: String, outcome: String, permanent_resources: Dictionary = {},
		items: Array = [], character_states: Array = [], unlocks: Array = [], note: String = "") -> Dictionary:
	return {
		"settlement_id": settlement_id,
		"outcome": outcome,
		"permanent_resources": permanent_resources.duplicate(true),
		"items": items.duplicate(true),
		"character_states": character_states.duplicate(true),
		"unlocks": unlocks.duplicate(),
		"note": note,
	}


## 根据队伍结果一键生成结算：
##   胜利 → 全员 ready；失败 → 按 rules.failure_policy 决定（回家 / 受伤 / 永久死亡）
## `downed_ids` 中的角色在胜利时也按失败策略处理（战斗中倒地的角色）。
static func from_team_outcome(settlement_id: String, outcome: String, team: Array[OwnedCharacter],
		rules: HomeRules, downed_ids: Array = [], permanent_resources: Dictionary = {}, items: Array = [],
		unlocks: Array = [], note: String = "") -> Dictionary:
	var states: Array = []
	var victory := outcome == "victory"
	for c in team:
		var downed := downed_ids.has(c.instance_id)
		var status := "ready"
		if not victory or downed:
			match rules.failure_status():
				OwnedCharacter.Status.READY: status = "ready"
				OwnedCharacter.Status.INJURED: status = "injured"
				OwnedCharacter.Status.DEAD: status = "dead"
		states.append({"instance_id": c.instance_id, "status": status})
	return make(settlement_id, outcome, permanent_resources, items, states, unlocks, note)


## 生成一个足够唯一的结算 ID：run 序号 + 时间戳。
static func new_id(run_id: int) -> String:
	return "run_%d_%d" % [run_id, int(Time.get_unix_time_from_system() * 1000.0)]
