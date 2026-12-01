extends Node
## 宝物系统（Treasure / TreasureHook / TreasureTable / TreasureCatalog）单元测试。

var _failures: PackedStringArray = PackedStringArray()


func before_each() -> void:
	_failures.clear()
	TreasureTable.clear()


func after_each() -> void:
	TreasureTable.clear()


func test_catalog_builds_all_treasures() -> Variant:
	TreasureTable.load_catalog()
	_check_eq(TreasureTable.size(), 17, "目录里 17 件宝物")

	var edge: Treasure = TreasureTable.find("tungsten_edge")
	_check(edge != null, "能查到钨制刀头")
	if edge != null:
		_check_eq(edge.rarity, Treasure.RARITY_COMMON, "钨制刀头是白")
		_check_eq(edge.hooks.size(), 1, "一个钩子")
		_check_eq(edge.hooks[0].kind, "stat", "钩子种类 stat")
		_check_eq(edge.hooks[0].target, "attack.damage", "目标是 attack.damage")
		_check_eq(edge.hooks[0].op, "add", "加法")
		_check_eq(edge.hooks[0].value, 3.0, "数值 3")

	var deep: Treasure = TreasureTable.find("deep_core")
	if deep != null:
		_check_eq(deep.hooks.size(), 2, "深核有两个钩子（stat + attr）")
		_check_eq(deep.hooks[1].kind, "attr", "第二个钩子是 attr")
		_check_eq(deep.hooks[1].attribute, AttributeModifier.STR, "属性是力量")
		_check_eq(deep.hooks[1].value, 3.0, "力量 +3")

	var cursed: Treasure = TreasureTable.find("rusted_gear")
	if cursed != null:
		_check(cursed.is_cursed(), "锈蚀齿轮是诅咒")
		_check_eq(cursed.rarity_name(), "CURSED", "稀有度名 CURSED")
	return _verdict("test_catalog_builds_all_treasures")


func test_register_rejects_bad_entries() -> Variant:
	_check(not TreasureTable.register(null).is_empty(), "空宝物被拒绝")
	var no_id := Treasure.new()
	_check(not TreasureTable.register(no_id).is_empty(), "缺 id 被拒绝")
	var no_name := Treasure.new()
	no_name.id = "x"
	_check(not TreasureTable.register(no_name).is_empty(), "缺 name 被拒绝")

	var good := Treasure.new()
	good.id = "x"
	good.name = "X"
	_check(TreasureTable.register(good).is_empty(), "正常登记成功")
	_check(not TreasureTable.register(good).is_empty(), "重复 id 被拒绝")
	_check_eq(TreasureTable.size(), 1, "表里只有一件")
	_check(TreasureTable.has("x"), "has 能查到")
	_check(not TreasureTable.has("y"), "has 查不到返回 false")
	return _verdict("test_register_rejects_bad_entries")


func test_find_by_rarity_and_tag() -> Variant:
	TreasureTable.load_catalog()
	_check_eq(TreasureTable.find_by_rarity(Treasure.RARITY_COMMON).size(), 6, "白 6 件")
	_check_eq(TreasureTable.find_by_rarity(Treasure.RARITY_RARE).size(), 4, "蓝 4 件")
	_check_eq(TreasureTable.find_by_rarity(Treasure.RARITY_EPIC).size(), 3, "紫 3 件")
	_check_eq(TreasureTable.find_by_rarity(Treasure.RARITY_LEGENDARY).size(), 2, "金 2 件")
	_check_eq(TreasureTable.find_by_rarity(Treasure.RARITY_CURSED).size(), 2, "黑 2 件")
	_check_eq(TreasureTable.find_by_tag("range").size(), 3, "范围标签 3 件")
	_check_eq(TreasureTable.find_by_tag("chase").size(), 2, "追击标签 2 件")
	_check_eq(TreasureTable.find_by_tag("nonexistent").size(), 0, "未知标签 0 件")
	return _verdict("test_find_by_rarity_and_tag")


func test_random_of_rarity_is_repeatable() -> Variant:
	TreasureTable.load_catalog()
	var rng := RandomNumberGenerator.new()
	rng.seed = 12345
	var first: Treasure = TreasureTable.random_of_rarity(Treasure.RARITY_RARE, rng)
	rng.seed = 12345
	var again: Treasure = TreasureTable.random_of_rarity(Treasure.RARITY_RARE, rng)
	_check(first != null and again != null, "抽得到蓝宝物")
	if first != null and again != null:
		_check_eq(first.id, again.id, "同种子抽到同一件")
		_check_eq(first.rarity, Treasure.RARITY_RARE, "抽到的确实是蓝")
	_check(TreasureTable.random_of_rarity(999) == null, "不存在的稀有度返回 null")
	return _verdict("test_random_of_rarity_is_repeatable")


# ------------------------------------------------------------------ 工具
func _check(condition: bool, label: String) -> void:
	if not condition:
		_failures.append(label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(actual == expected, "%s（期望 %s，实际 %s）" % [label, expected, actual])


func _verdict(test_name: String) -> Variant:
	if _failures.is_empty():
		print("PASS  ", test_name)
		return null
	var message := ""
	for failure: String in _failures:
		message += "\n   - " + failure
	print("FAIL  ", test_name, message)
	return message
