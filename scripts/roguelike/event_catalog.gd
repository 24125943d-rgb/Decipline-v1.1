class_name EventCatalog
extends RefCounted
## 事件代码目录：一章的事件清单（8 个，覆盖交易 / 风险 / 强化 / 诅咒 / 叙事）。
## 数值都在这里改；纯积木奖励（新指令块）不在本切片内，留待后续接入程序词汇表。

static func build_all() -> Array[EventNode]:
	var list: Array[EventNode] = []

	list.append(_event("E1", "Abandoned Vending Machine", "Trade", "A still-humming vending machine flashes 'IN STOCK'.", [
		_option("Spend 15 Gears for a random Common treasure", {"cost_coins": 15, "reward_treasure_rarity": Treasure.RARITY_COMMON}),
		_option("Spend 30 Gears for a random Rare treasure", {"cost_coins": 30, "reward_treasure_rarity": Treasure.RARITY_RARE}),
		_option("Spend 10 Gears to restore 20 HP", {"cost_coins": 10, "reward_heal": 20}),
	]))

	list.append(_event("E2", "Rusted Altar", "Risk", "The altar whispers: 'Offer gears for a sharper edge.'", [
		_option("Offer 30 Gears for a random Epic treasure", {"cost_coins": 30, "reward_treasure_rarity": Treasure.RARITY_EPIC}),
		_option("Offer 10 Gears for a random Rare treasure", {"cost_coins": 10, "reward_treasure_rarity": Treasure.RARITY_RARE}),
		_option("Leave", {}),
	]))

	list.append(_event("E3", "Crashed Compiler", "Risk", "It demands: 'Insert code to verify logic.'", [
		_option("Wager 20 Gears: 50% chance to win 45 Gears", {"gamble_cost": 20, "gamble_reward": 45, "gamble_chance": 0.5}),
		_option("Insert 5 Gears: safely gain 6 Gears", {"cost_coins": 5, "reward_coins": 6}),
		_option("Leave", {}),
	]))

	list.append(_event("E4", "Runaway Forge", "Upgrade", "The forging arm is still operating and asks for materials.", [
		_option("Spend 40 Gears to forge a random Epic treasure", {"cost_coins": 40, "reward_treasure_rarity": Treasure.RARITY_EPIC}),
		_option("Spend 15 Gears to forge a random Rare treasure", {"cost_coins": 15, "reward_treasure_rarity": Treasure.RARITY_RARE}),
		_option("Leave", {}),
	]))

	list.append(_event("E5", "Stranded Repair Bot", "Story", "Stuck beneath a conveyor belt, it waves at you.", [
		_option("Spend 5 Gears to help it", {"cost_coins": 5, "reward_heal": 20, "reward_sanity": 10}),
		_option("Ignore it and scavenge its dropped parts", {"reward_coins": 10}),
	]))

	list.append(_event("E6", "Code Fissure", "Risk", "A crack in the floor glows with faint light.", [
		_option("Jump right in (-10 HP)", {"cost_hp": 10, "reward_treasure_rarity": Treasure.RARITY_RARE}),
		_option("Climb down carefully (Requires CON >= 6, no damage)", {"requires_attribute": AttributeCharacter.ATTR_CON, "requires_attribute_min": 6, "reward_treasure_rarity": Treasure.RARITY_RARE}),
		_option("Detour around", {}),
	]))

	list.append(_event("E7", "Abandoned Lab Pod", "Curse", "The nameplate reads 'Subject: Corrosion'.", [
		_option("Implant corrosion for a random Cursed treasure", {"reward_treasure_rarity": Treasure.RARITY_CURSED}),
		_option("Leave", {}),
	]))

	list.append(_event("E8", "Echo of Expansion", "Upgrade", "An afterimage loops a wide-area attack on the wall.", [
		_option("If holding >= 2 'range' treasures: Program Slots +1", {"requires_tag": "range", "requires_tag_count": 2, "reward_program_slots": 1}),
		_option("Watch closely and gain 5 Gears", {"reward_coins": 5}),
	]))

	return list


# ------------------------------------------------------------------ 构造器
static func _event(
	id: String, title: String, kind: String, desc: String, options: Array[EventOption]
) -> EventNode:
	var event := EventNode.new()
	event.id = id
	event.title = title
	event.kind = kind
	event.description = desc
	event.options = options
	return event


static func _option(text: String, fields: Dictionary) -> EventOption:
	var option := EventOption.new()
	option.text = text
	for key: Variant in fields:
		option.set(StringName(key), fields[key])
	return option
