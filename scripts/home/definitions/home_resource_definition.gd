class_name HomeResourceDefinition
extends Resource
## 永久资源类型（金币、晶体、草药……）。静态定义，可做成 .tres 共享。

@export var id: StringName = &""
@export var display_name: String = ""
@export var description: String = ""
@export var icon: String = ""          # UI 用的 emoji 或图标路径
@export var start_amount: int = 0      # 新存档初始数量
