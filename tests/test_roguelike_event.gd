extends Node
## 事件系统（EventNode / EventOption / EventCatalog）单元测试。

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


func test_event_catalog_has_eight_events() -> Variant:
	_check_eq(EventCatalog.build_all().size(), 8, "8 个事件")
	return _verdict("test_event_catalog_has_eight_events")


func test_shop_option_requires_and_spends_coins() -> Variant:
	TreasureTable.load_catalog()
	var run := RunState.new()
	var event: EventNode = _event("E1")
	_check(not event.can_choose(0, run).ok, "钱不够不能买")

	run.add_coins(15)
	_check(event.can_choose(0, run).ok, "15⚙ 能买白宝物")
	var result := event.resolve(0, run)
	_check(result.ok, "结算成功")
	_check_eq(run.coins, 0, "扣了 15⚙")
	_check(result["treasure"] != null, "拿到一件宝物")
	_check_eq(run.treasures.size(), 1, "宝物进背包")
	return _verdict("test_shop_option_requires_and_spends_coins")


func test_heal_option_affects_character() -> Variant:
	var hero := _spawn_hero()
	hero.take_damage(hero.hp - 20)          # → 20
	hero.take_sanity_damage(hero.sanity - 30)  # → 30
	var run := RunState.new()
	run.bind_character(hero)
	run.add_coins(5)

	var event: EventNode = _event("E5")
	_check(event.can_choose(0, run).ok, "帮机器人可选")
	event.resolve(0, run)
	_check_eq(hero.hp, 40, "回 20 HP")
	_check_eq(hero.sanity, 40, "回 10 理智")
	_check_eq(run.coins, 0, "扣 5⚙")
	return _verdict("test_heal_option_affects_character")


func test_attribute_gate_option() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)
	var event: EventNode = _event("E6")

	_check(event.can_choose(1, run).ok, "体质 ≥6 可无损下去")
	var result := event.resolve(1, run)
	_check(result.ok, "无损结算成功")
	_check_eq(hero.hp, hero.max_hp, "没掉血")
	_check(result["treasure"] != null, "拿到蓝宝物")

	var hp_before: int = hero.hp
	event.resolve(0, run)
	_check_eq(hero.hp, hp_before - 10, "直接跳掉 10 HP")
	return _verdict("test_attribute_gate_option")


func test_tag_gate_option() -> Variant:
	TreasureTable.load_catalog()
	var hero := _spawn_hero()
	var run := RunState.new()
	run.bind_character(hero)
	var event: EventNode = _event("E8")

	_check(not event.can_choose(0, run).ok, "没有范围宝物不能拿槽位")
	run.apply_treasure(TreasureTable.find("range_lens"))
	run.apply_treasure(TreasureTable.find("eagle_eye"))
	_check_eq(run.tag_count("range"), 2, "两件范围宝物")
	_check(event.can_choose(0, run).ok, "门槛达成")
	event.resolve(0, run)
	_check_eq(run.program_slots, 7, "程序槽 +1")
	return _verdict("test_tag_gate_option")


func test_gamble_deterministic_outcomes() -> Variant:
	var win_run := RunState.new()
	win_run.add_coins(20)
	var always_win := EventOption.new()
	always_win.gamble_cost = 20
	always_win.gamble_reward = 45
	always_win.gamble_chance = 1.0
	var win_result := _resolve_option(always_win, win_run)
	_check_eq(win_result["won"], true, "100% 胜率必赢")
	_check_eq(win_run.coins, 45, "赢了返还 45")

	var lose_run := RunState.new()
	lose_run.add_coins(20)
	var always_lose := EventOption.new()
	always_lose.gamble_cost = 20
	always_lose.gamble_reward = 45
	always_lose.gamble_chance = 0.0
	var lose_result := _resolve_option(always_lose, lose_run)
	_check_eq(lose_result["won"], false, "0% 胜率必输")
	_check_eq(lose_run.coins, 0, "输了血本无归")
	return _verdict("test_gamble_deterministic_outcomes")


# ------------------------------------------------------------------ 工具
func _event(id: String) -> EventNode:
	for event: EventNode in EventCatalog.build_all():
		if event.id == id:
			return event
	return null


func _resolve_option(option: EventOption, run: RunState) -> Dictionary:
	var event := EventNode.new()
	event.options = [option]
	return event.resolve(0, run)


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
