extends Node
## RunState 钩子分派单元测试：stat / attr / resource 落到真实组件与角色上。

const ATTRIBUTE_SCENE: PackedScene = preload("res://scenes/attribute_character.tscn")

var _failures: PackedStringArray = PackedStringArray()
var _spawned: Array[Node] = []


func before_each() -> void:
	_failures.clear()
	TreasureTable.clear()


func after_each() -> void:
	for node: Node in _spawned:
		if is_instance_valid(node):
			node.free()
	_spawned.clear()
	TreasureTable.clear()


func test_stat_hook_modifies_components() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)

	var attack: CharacterAttack = CharacterTraits.attack_of(hero)
	var movement: CharacterMovement = CharacterTraits.movement_of(hero)
	_check(attack != null and movement != null, "角色装配了攻击与移动")
	if attack == null or movement == null:
		return _verdict("test_stat_hook_modifies_components")

	var base_damage: int = attack.damage
	var base_range: float = attack.attack_range
	var base_cooldown: float = attack.cooldown_seconds
	var base_speed: float = movement.speed

	run.apply_treasure(TreasureTable.find("tungsten_edge"))
	run.apply_treasure(TreasureTable.find("range_lens"))
	run.apply_treasure(TreasureTable.find("heatsink"))
	run.apply_treasure(TreasureTable.find("polish_gear"))

	_check_eq(attack.damage, base_damage + 3, "伤害 +3")
	_check_eq(attack.attack_range, base_range * 1.25, "范围 ×1.25")
	_check_eq(attack.cooldown_seconds, base_cooldown * 0.85, "冷却 ×0.85")
	_check_eq(movement.speed, base_speed * 1.10, "速度 ×1.10")
	return _verdict("test_stat_hook_modifies_components")


func test_attr_hook_applies_attribute_modifier() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)
	_check_eq(hero.get_attribute(AttributeCharacter.ATTR_STR), 10, "初始力量 10")

	var attack: CharacterAttack = CharacterTraits.attack_of(hero)
	var base_damage: int = attack.damage

	run.apply_treasure(TreasureTable.find("deep_core"))
	_check_eq(hero.get_attribute(AttributeCharacter.ATTR_STR), 13, "力量 +3（attr 钩子）")
	_check_eq(attack.damage, base_damage + 8, "伤害 +8（stat 钩子）")
	return _verdict("test_attr_hook_applies_attribute_modifier")


func test_resource_hooks_and_run_totals() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)

	run.apply_treasure(TreasureTable.find("patch_bandage"))
	run.apply_treasure(TreasureTable.find("hard_coating"))
	_check_eq(run.shield, 25, "护盾 10 + 15")

	run.apply_treasure(TreasureTable.find("coin_magnet"))
	_check_eq(run.add_coins(100), 115, "齿轮币 +15% 倍率")
	_check_eq(run.coins, 115, "到手 115")
	_check(run.spend_coins(15), "扣 15 成功")
	_check(not run.spend_coins(9999), "钱不够扣失败")

	_check(run.has_treasure("coin_magnet"), "has_treasure 命中")
	_check(not run.has_treasure("none"), "没有的宝物返回 false")
	_check_eq(run.tag_count("shield"), 2, "护盾标签 2 件")
	return _verdict("test_resource_hooks_and_run_totals")


func test_incoming_damage_shield_then_reduction() -> Variant:
	var run := RunState.new()
	run.add_shield(12)
	run.damage_reduction = 2
	run.sanity_reduction = 3
	var result := run.incoming_damage(20, 10)
	_check_eq(result["hp"], 6, "20 伤 → -2 减伤 → 护盾吸 12 → 剩 6")
	_check_eq(run.shield, 0, "护盾耗尽")
	_check_eq(result["sanity"], 7, "10 理智 → -3 减伤 → 7")
	return _verdict("test_incoming_damage_shield_then_reduction")


func test_cursed_treasure_tradeoffs() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)
	var attack: CharacterAttack = CharacterTraits.attack_of(hero)
	var base_max_hp: int = hero.max_hp
	var base_damage: int = attack.damage

	run.apply_treasure(TreasureTable.find("leak_battery"))
	_check_eq(hero.max_hp, base_max_hp - 10, "漏液电池 -10 上限")
	_check_eq(attack.damage, int(round(float(base_damage) * 1.40)), "漏液电池伤害 ×1.40")

	run.apply_treasure(TreasureTable.find("infinite_energy"))
	_check_eq(attack.cooldown_seconds, 0.0, "无限能源冷却归零")
	return _verdict("test_cursed_treasure_tradeoffs")


func test_wide_arc_expands_fov() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)
	var attack: CharacterAttack = CharacterTraits.attack_of(hero)
	var base_fov: float = attack.fov_degrees
	run.apply_treasure(TreasureTable.find("wide_arc"))
	_check_eq(attack.fov_degrees, base_fov + 120.0, "张角 +120°")
	return _verdict("test_wide_arc_expands_fov")


# ------------------------------------------------------------------ 工具
func _spawn_hero() -> AttributeCharacter:
	var hero: AttributeCharacter = ATTRIBUTE_SCENE.instantiate() as AttributeCharacter
	add_child(hero)
	_spawned.append(hero)
	CharacterTraits.add_trait(hero, CharacterTraits.TRAIT_ATTACK)
	CharacterTraits.add_trait(hero, CharacterTraits.TRAIT_MOVEMENT)
	CharacterTraits.add_trait(hero, CharacterTraits.TRAIT_VISION)
	return hero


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
