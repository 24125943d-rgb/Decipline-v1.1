class_name FacilityDefinition
extends Resource
## 家园设施（静态）。运行时等级存放在 HomeState.facility_levels[id]。
## kind:
##   character  产出角色，并提供角色栏位容量（capacity_per_level）
##   item       产出道具
##   storage    提供仓库堆叠容量

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: String = ""
@export var kind: StringName = &"item"
@export var start_level: int = 1
@export var max_level: int = 3
## upgrade_costs[i] = 从 (i+1) 级升到 (i+2) 级的花费
@export var upgrade_costs: Array[Dictionary] = []
## capacity_per_level[i] = (i+1) 级时的容量；对 item 类设施无意义
@export var capacity_per_level: Array[int] = []
@export var product_ids: PackedStringArray = PackedStringArray()


func get_upgrade_cost(current_level: int) -> Dictionary:
	var index := current_level - 1
	if index < 0 or index >= upgrade_costs.size():
		return {}
	return upgrade_costs[index]


func get_capacity(current_level: int) -> int:
	if capacity_per_level.is_empty():
		return 0
	var index := clampi(current_level - 1, 0, capacity_per_level.size() - 1)
	return capacity_per_level[index]
