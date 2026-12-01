class_name CharacterDefinition
extends Resource
## 角色类型的公共配置（静态）。玩家拥有的具体角色是 OwnedCharacter，二者不可混用。

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: String = ""
@export var stance: int = 1                       # 与项目立场约定一致：-1 / 0 / 1
@export var max_hp: int = 10
@export var stats: Dictionary = {}                # 例 {"attack": 3, "speed": 4.0}
@export var scene_path: String = ""               # 战斗场景预制体路径，由 A/E 填写并实例化
@export var production_cost: Dictionary = {}      # {"gold": 20, "herb": 5}
@export var facility_id: StringName = &""         # 在哪个设施生产
@export var required_facility_level: int = 1
@export var tags: PackedStringArray = PackedStringArray()
