class_name ItemDefinition
extends Resource
## 道具类型（静态）。玩家实际拥有的是 ItemStack（definition_id + amount）。

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: String = ""
@export var category: StringName = &"material"    # consumable | equipment | material
@export var stack_limit: int = 1                  # 0 = 不限堆叠
@export var effects: Dictionary = {}              # 例 {"heal": 5}；效果由 A/D 解释，C 不执行
@export var production_cost: Dictionary = {}
@export var facility_id: StringName = &""
@export var required_facility_level: int = 1
