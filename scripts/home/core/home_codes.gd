class_name HomeCodes
extends RefCounted
## 家园模块全部业务错误码。E 层只需把 code 映射成提示文案，不必理解业务规则。
## 约定：每个操作要么成功并产生副作用，要么失败且零副作用。

const OK := &"OK"
const UNKNOWN_DEFINITION := &"UNKNOWN_DEFINITION"       # 定义 ID 不存在
const UNKNOWN_CHARACTER := &"UNKNOWN_CHARACTER"         # 角色实例 ID 不存在
const INSUFFICIENT_RESOURCES := &"INSUFFICIENT_RESOURCES"
const FACILITY_LEVEL_TOO_LOW := &"FACILITY_LEVEL_TOO_LOW"
const ROSTER_FULL := &"ROSTER_FULL"                     # 角色栏位已满
const INVENTORY_FULL := &"INVENTORY_FULL"               # 仓库堆叠已满
const MAX_LEVEL := &"MAX_LEVEL"
const INVALID_INPUT := &"INVALID_INPUT"
const DUPLICATE_SETTLEMENT := &"DUPLICATE_SETTLEMENT"   # 结算已被应用（幂等保护）
const CHARACTER_UNAVAILABLE := &"CHARACTER_UNAVAILABLE" # 已阵亡 / 不可操作
const NOT_INJURED := &"NOT_INJURED"
const SAVE_FAILED := &"SAVE_FAILED"
const LOAD_FAILED := &"LOAD_FAILED"
const EMPTY_TEAM := &"EMPTY_TEAM"
