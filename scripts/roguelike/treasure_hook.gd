class_name TreasureHook
extends Resource
## 宝物（[Treasure]）的一条效果。kind 决定如何解释其余字段：
## [br]· "stat"     ：[member target] = 组件参数路径，[member op] = add/mul，[member value] = 数值
## [br]· "attr"     ：[member attribute] = 六属性序号，[member value] = 增减
## [br]· "resource" ：[member target] = 资源名（heal/sanity/shield/coin_mult/damage_reduction/sanity_reduction），[member value] = 数值
## [br]· "rule"     ：占位（战斗层后续接入），仅被 [RunState] 记录、不立即结算

@export var kind: String = "stat"
@export var target: String = ""
@export var op: String = "add"
@export var attribute: int = 0
@export var value: float = 0.0
