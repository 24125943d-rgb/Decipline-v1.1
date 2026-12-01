class_name Treasure
extends Resource
## 宝物：局内永久被动，把效果拆成若干 [TreasureHook]。
## 数据由 [TreasureCatalog] 以代码方式提供，经 [TreasureTable] 统一查取。

const RARITY_COMMON := 0
const RARITY_RARE := 1
const RARITY_EPIC := 2
const RARITY_LEGENDARY := 3
const RARITY_CURSED := 4

@export var id: String = ""
@export var name: String = ""
@export var rarity: int = RARITY_COMMON
@export var tags: PackedStringArray = PackedStringArray()
@export_multiline var description: String = ""
@export var hooks: Array[TreasureHook] = []


func rarity_name() -> String:
	match rarity:
		RARITY_COMMON:
			return "COMMON"
		RARITY_RARE:
			return "RARE"
		RARITY_EPIC:
			return "EPIC"
		RARITY_LEGENDARY:
			return "LEGENDARY"
		RARITY_CURSED:
			return "CURSED"
	return "UNKNOWN"


func is_cursed() -> bool:
	return rarity == RARITY_CURSED


func has_tag(tag: String) -> bool:
	return tag in tags
