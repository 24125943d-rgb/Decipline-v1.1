class_name EventOption
extends Resource
## 事件（[EventNode]）里的一个选项：cost_* 是代价，reward_* 是收益，
## requires_* 是选择门槛。值为 0 / 空 / -1 表示不启用该项。
## gamble_* 三字段同时给出时表示一个赌博型选项（只涉及齿轮币）。

@export_multiline var text: String = ""

@export_group("Cost")
@export var cost_coins: int = 0
@export var cost_hp: int = 0
@export var cost_sanity: int = 0

@export_group("Gate")
@export var requires_tag: String = ""
@export var requires_tag_count: int = 0
@export var requires_attribute: int = -1
@export var requires_attribute_min: int = 0

@export_group("Reward")
@export var reward_coins: int = 0
@export var reward_heal: int = 0
@export var reward_sanity: int = 0
@export var reward_shield: int = 0
@export var reward_treasure_rarity: int = -1
@export var reward_program_slots: int = 0

@export_group("Gamble")
@export var gamble_cost: int = 0
@export var gamble_reward: int = 0
@export var gamble_chance: float = 0.0
