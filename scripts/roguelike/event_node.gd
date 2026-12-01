class_name EventNode
extends Resource
## 一个地图事件：若干 [EventOption] 的集合，是资源权衡（金币 / 生命 / 理智 / 宝物 / 程序槽）。
## 数据由 [EventCatalog] 以代码方式提供。

@export var id: String = ""
@export var title: String = ""
@export var kind: String = ""
@export_multiline var description: String = ""
@export var options: Array[EventOption] = []


## 选项当前能否被选择。返回 {"ok": bool, "reason": String}。
func can_choose(index: int, run: RunState) -> Dictionary:
	if run == null:
		return {"ok": false, "reason": "no run state"}
	var option := _option(index)
	if option == null:
		return {"ok": false, "reason": "no such option"}
	var character: Character = run.get_character()
	var coins_needed := option.cost_coins + option.gamble_cost
	if coins_needed > 0 and run.coins < coins_needed:
		return {"ok": false, "reason": "not enough coins"}
	if option.cost_hp > 0:
		if character == null or not is_instance_valid(character):
			return {"ok": false, "reason": "no character"}
		if character.hp < option.cost_hp:
			return {"ok": false, "reason": "not enough hp"}
	if option.cost_sanity > 0:
		if character == null or not is_instance_valid(character):
			return {"ok": false, "reason": "no character"}
		if character.sanity < option.cost_sanity:
			return {"ok": false, "reason": "not enough sanity"}
	if not option.requires_tag.is_empty():
		if run.tag_count(option.requires_tag) < option.requires_tag_count:
			return {"ok": false, "reason": "tag requirement not met"}
	if option.requires_attribute >= 0:
		if character == null or not (character is AttributeCharacter):
			return {"ok": false, "reason": "no attributes"}
		var value := (character as AttributeCharacter).get_attribute(
			clampi(option.requires_attribute, 0, AttributeModifier.ATTRIBUTE_COUNT - 1)
		)
		if value < option.requires_attribute_min:
			return {"ok": false, "reason": "attribute requirement not met"}
	return {"ok": true, "reason": ""}


## 结算一个选项：先付代价、再发奖励。传 [param rng] 可复现（测试用）。
## 返回 {"ok": bool, "reason": String, "treasure": Treasure|null, "won": bool|null}。
func resolve(index: int, run: RunState, rng: RandomNumberGenerator = null) -> Dictionary:
	var gate := can_choose(index, run)
	if not gate.ok:
		return gate
	var option := _option(index)
	var character: Character = run.get_character()

	# 赌博型：先扣本，再按概率返还
	if option.gamble_cost > 0:
		run.spend_coins(option.gamble_cost)
		var rand: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
		if rng == null:
			rand.randomize()
		var won := rand.randf() < option.gamble_chance
		if won:
			run.add_coins(option.gamble_reward)
		return {"ok": true, "reason": "", "won": won}

	# 普通型
	if option.cost_coins > 0:
		run.spend_coins(option.cost_coins)
	if option.cost_hp > 0 and character != null and is_instance_valid(character):
		character.take_damage(option.cost_hp)
	if option.cost_sanity > 0 and character != null and is_instance_valid(character):
		character.take_sanity_damage(option.cost_sanity)
	if option.reward_coins > 0:
		run.add_coins(option.reward_coins)
	if option.reward_heal > 0 and character != null and is_instance_valid(character):
		character.heal(option.reward_heal)
	if option.reward_sanity > 0 and character != null and is_instance_valid(character):
		character.restore_sanity(option.reward_sanity)
	if option.reward_shield > 0:
		run.add_shield(option.reward_shield)
	if option.reward_program_slots > 0:
		run.program_slots += option.reward_program_slots

	var granted: Treasure = null
	if option.reward_treasure_rarity >= 0:
		granted = TreasureTable.random_of_rarity(option.reward_treasure_rarity, rng)
		if granted != null:
			run.apply_treasure(granted)
	return {"ok": true, "reason": "", "treasure": granted}


func _option(index: int) -> EventOption:
	if index < 0 or index >= options.size():
		return null
	return options[index]
