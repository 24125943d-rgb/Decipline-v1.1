class_name HomeRules
extends RefCounted
## 家园的可调规则（策划数值放这里，不散落在业务代码中）。

enum FailurePolicy { RETURN_READY, INJURED, PERMANENT_DEATH }

const SAVE_VERSION := 1
const DEFAULT_SAVE_PATH := "user://home_state.json"
const MAX_APPLIED_SETTLEMENTS := 100

## 冒险失败后角色状态：RETURN_READY 直接回家 / INJURED 受伤需疗伤 / PERMANENT_DEATH 永久死亡
var failure_policy: FailurePolicy = FailurePolicy.INJURED
## 疗伤花费
var heal_cost: Dictionary = {"gold": 10}
## 最多记住多少条已应用结算 ID（幂等保护窗口）
var max_applied_settlements: int = MAX_APPLIED_SETTLEMENTS
## 出征队伍人数上限
var max_team_size: int = 3


func failure_status() -> OwnedCharacter.Status:
	match failure_policy:
		FailurePolicy.RETURN_READY:
			return OwnedCharacter.Status.READY
		FailurePolicy.PERMANENT_DEATH:
			return OwnedCharacter.Status.DEAD
		_:
			return OwnedCharacter.Status.INJURED
