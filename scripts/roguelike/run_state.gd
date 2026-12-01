class_name RunState
extends RefCounted
## 一局肉鸽的局内状态 + 宝物钩子分派。
## 纯逻辑（RefCounted），持有对角色（Character）的引用并就地改写其组件参数。

## 组件参数路径 → 解析信息。trait 为空表示直接落在 Character 身上。
var STAT_TARGETS := {
	"attack.damage": {"trait": &"attack", "field": &"damage", "type": "int"},
	"attack.sanity_damage": {"trait": &"attack", "field": &"sanity_damage", "type": "int"},
	"attack.attack_range": {"trait": &"attack", "field": &"attack_range", "type": "float"},
	"attack.cooldown_seconds": {"trait": &"attack", "field": &"cooldown_seconds", "type": "float"},
	"attack.fov_degrees": {"trait": &"attack", "field": &"fov_degrees", "type": "float"},
	"movement.speed": {"trait": &"movement", "field": &"speed", "type": "float"},
	"vision.view_radius": {"trait": &"vision", "field": &"view_radius", "type": "float"},
	"vision.fov_degrees": {"trait": &"vision", "field": &"fov_degrees", "type": "float"},
	"max_hp": {"trait": &"", "field": &"max_hp", "type": "int"},
	"max_sanity": {"trait": &"", "field": &"max_sanity", "type": "int"},
}

var coins: int = 0
var shield: int = 0
var coin_multiplier: float = 0.0
var damage_reduction: int = 0
var sanity_reduction: int = 0
var program_slots: int = 6
var treasures: Array[Treasure] = []
## 规则钩子（kind = "rule"）只记录、不立即结算，留给战斗层后续接入。
var rules: Array[TreasureHook] = []

var _character: Character = null


func bind_character(character: Character) -> void:
	_character = character


func get_character() -> Character:
	return _character


# ------------------------------------------------------------------ 资源
## 加齿轮币，吃 [member coin_multiplier] 倍率，返回实际到手数量。
func add_coins(amount: int) -> int:
	var gained := int(round(float(maxi(amount, 0)) * (1.0 + coin_multiplier)))
	coins += gained
	return gained


func spend_coins(amount: int) -> bool:
	if amount < 0 or coins < amount:
		return false
	coins -= amount
	return true


func add_shield(amount: int) -> void:
	shield = maxi(shield + amount, 0)


## 护盾先吸收，再做减伤。返回 {"hp": int, "sanity": int}。
func incoming_damage(damage: int, sanity: int = 0) -> Dictionary:
	var hp := maxi(damage - damage_reduction, 0)
	var san := maxi(sanity - sanity_reduction, 0)
	if shield > 0 and hp > 0:
		var absorbed := mini(shield, hp)
		shield -= absorbed
		hp -= absorbed
	return {"hp": hp, "sanity": san}


# ------------------------------------------------------------------ 宝物
## 应用一件宝物：记录进 [member treasures]，并逐条结算钩子。
func apply_treasure(treasure: Treasure) -> bool:
	if treasure == null:
		return false
	treasures.append(treasure)
	for i in treasure.hooks.size():
		_apply_hook(treasure.hooks[i], treasure, i)
	return true


func has_treasure(id: String) -> bool:
	for t: Treasure in treasures:
		if t.id == id:
			return true
	return false


func tag_count(tag: String) -> int:
	var count := 0
	for t: Treasure in treasures:
		if tag in t.tags:
			count += 1
	return count


# ------------------------------------------------------------------ 钩子
func _apply_hook(hook: TreasureHook, treasure: Treasure, index: int) -> void:
	match hook.kind:
		"stat":
			_apply_stat(hook)
		"attr":
			_apply_attr(hook, treasure, index)
		"resource":
			_apply_resource(hook)
		"rule":
			rules.append(hook)
		_:
			pass


func _apply_stat(hook: TreasureHook) -> void:
	if _character == null or not is_instance_valid(_character):
		return
	var spec: Dictionary = STAT_TARGETS.get(hook.target, {})
	if spec.is_empty():
		return
		
	var trait_name: StringName = spec["trait"]
	var target: Object = _character
	if trait_name != &"":
		# 【修改点】：因为 A 没有提供 CharacterTraits 类，我们直接找同名子节点（A 的角色组件都是标准命名的）
		target = _character.get_node_or_null(String(trait_name).capitalize())
		if target == null:
			target = _character.get_node_or_null(String(trait_name))
		
	if target == null or not is_instance_valid(target):
		return
		
	var field: StringName = spec["field"]
	var current: float = float(target.get(field))
	var next: float = current
	match hook.op:
		"add":
			next = current + hook.value
		"mul":
			next = current * hook.value
		_:
			return
	var was_full_hp: bool = (target == _character and field == &"max_hp" and _character.hp == _character.max_hp)
	var was_full_sanity: bool = (target == _character and field == &"max_sanity" and _character.sanity == _character.max_sanity)
	if spec["type"] == "int":
		target.set(field, int(round(next)))
	else:
		target.set(field, next)
	if was_full_hp and _character.max_hp > _character.hp:
		_character.hp = _character.max_hp
	if was_full_sanity and _character.max_sanity > _character.sanity:
		_character.sanity = _character.max_sanity


func _apply_attr(hook: TreasureHook, treasure: Treasure, index: int) -> void:
	if _character == null or not is_instance_valid(_character):
		return
	if not (_character is AttributeCharacter):
		return
	var character := _character as AttributeCharacter
	var modifier := AttributeModifier.new()
	modifier.kind = AttributeModifier.Kind.IN_RUN_PERMANENT
	modifier.id = StringName("treasure.%s.%d" % [treasure.id, index])
	modifier.label = treasure.name
	modifier.stackable = false
	modifier.set_delta(clampi(hook.attribute, 0, AttributeModifier.ATTRIBUTE_COUNT - 1), int(hook.value))
	character.apply_modifier(modifier)


func _apply_resource(hook: TreasureHook) -> void:
	match hook.target:
		"heal":
			_heal(int(hook.value))
		"sanity":
			_restore_sanity(int(hook.value))
		"shield":
			shield += int(hook.value)
		"coin_mult":
			coin_multiplier += hook.value
		"damage_reduction":
			damage_reduction += int(hook.value)
		"sanity_reduction":
			sanity_reduction += int(hook.value)
		_:
			pass


func _heal(amount: int) -> void:
	if _character != null and is_instance_valid(_character):
		_character.heal(amount)


func _restore_sanity(amount: int) -> void:
	if _character != null and is_instance_valid(_character):
		_character.restore_sanity(amount)
