class_name TreasureCatalog
extends RefCounted
## 宝物代码目录：所有可玩宝物的唯一数据来源。
## 用代码而非 .tres 是为了避开手写子资源序列化格式的坑；数值都在这里改。

static func build_all() -> Array[Treasure]:
	var list: Array[Treasure] = []

	# 白（常见）
	list.append(_make("polish_gear", "Polished Gear", Treasure.RARITY_COMMON, ["chase"], "Movement speed +10%", [
		_stat("movement.speed", "mul", 1.10)
	]))
	list.append(_make("range_lens", "Range Lens", Treasure.RARITY_COMMON, ["range"], "Attack range +25%", [
		_stat("attack.attack_range", "mul", 1.25)
	]))
	list.append(_make("tungsten_edge", "Tungsten Edge", Treasure.RARITY_COMMON, ["attack"], "Attack damage +3", [
		_stat("attack.damage", "add", 3.0)
	]))
	list.append(_make("heatsink", "Heatsink", Treasure.RARITY_COMMON, ["overload"], "Attack cooldown -15%", [
		_stat("attack.cooldown_seconds", "mul", 0.85)
	]))
	list.append(_make("coin_magnet", "Coin Magnet", Treasure.RARITY_COMMON, ["economy"], "Gears gained +15%", [
		_resource("coin_mult", 0.15)
	]))
	list.append(_make("patch_bandage", "Patch Bandage", Treasure.RARITY_COMMON, ["shield"], "Gain 10 Shield", [
		_resource("shield", 10.0)
	]))

	# 蓝（稀有）
	list.append(_make("hard_coating", "Hard Coating", Treasure.RARITY_RARE, ["shield"], "Gain 15 Shield", [
		_resource("shield", 15.0)
	]))
	list.append(_make("battery", "Spare Battery", Treasure.RARITY_RARE, ["sanity"], "Max Sanity +10", [
		_stat("max_sanity", "add", 10.0)
	]))
	list.append(_make("oil_flask", "Emergency Oil Flask", Treasure.RARITY_RARE, ["health"], "Max HP +10", [
		_stat("max_hp", "add", 10.0)
	]))
	list.append(_make("eagle_eye", "Eagle Eye", Treasure.RARITY_RARE, ["range"], "Vision radius +20%", [
		_stat("vision.view_radius", "mul", 1.20)
	]))

	# 紫（史诗）
	list.append(_make("overdrive_capacitor", "Overdrive Capacitor", Treasure.RARITY_EPIC, ["overload"], "Attack damage +30%", [
		_stat("attack.damage", "mul", 1.30)
	]))
	list.append(_make("wide_arc", "Wide Arc", Treasure.RARITY_EPIC, ["range"], "Attack FOV +120 deg", [
		_stat("attack.fov_degrees", "add", 120.0)
	]))
	list.append(_make("deep_core", "Deep Core", Treasure.RARITY_EPIC, ["attack"], "Attack damage +8, Strength +3", [
		_stat("attack.damage", "add", 8.0),
		_attr(AttributeModifier.STR, 3)
	]))

	# 金（传说）
	list.append(_make("infinite_energy", "Infinite Energy", Treasure.RARITY_LEGENDARY, ["overload"], "Attack cooldown reduced to 0", [
		_stat("attack.cooldown_seconds", "mul", 0.0)
	]))
	list.append(_make("iron_curtain", "Iron Curtain", Treasure.RARITY_LEGENDARY, ["shield"], "Max HP +40, Shield +30", [
		_stat("max_hp", "add", 40.0),
		_resource("shield", 30.0)
	]))

	# 黑（锈蚀 / 诅咒）
	list.append(_make("rusted_gear", "Rusted Gear", Treasure.RARITY_CURSED, ["chase"], "Move speed -15%, Attack damage +4", [
		_stat("movement.speed", "mul", 0.85),
		_stat("attack.damage", "add", 4.0)
	]))
	list.append(_make("leak_battery", "Leaking Battery", Treasure.RARITY_CURSED, ["attack"], "Max HP -10, Attack damage +40%", [
		_stat("max_hp", "add", -10.0),
		_stat("attack.damage", "mul", 1.40)
	]))

	return list


# ------------------------------------------------------------------ 构造器
static func _make(
	id: String,
	display: String,
	rarity: int,
	tags: Array[String],
	desc: String,
	hooks: Array[TreasureHook]
) -> Treasure:
	var treasure := Treasure.new()
	treasure.id = id
	treasure.name = display
	treasure.rarity = rarity
	treasure.tags = PackedStringArray(tags)
	treasure.description = desc
	treasure.hooks = hooks
	return treasure


static func _stat(target: String, op: String, value: float) -> TreasureHook:
	var hook := TreasureHook.new()
	hook.kind = "stat"
	hook.target = target
	hook.op = op
	hook.value = value
	return hook


static func _resource(target: String, value: float) -> TreasureHook:
	var hook := TreasureHook.new()
	hook.kind = "resource"
	hook.target = target
	hook.value = value
	return hook


static func _attr(attribute: int, value: int) -> TreasureHook:
	var hook := TreasureHook.new()
	hook.kind = "attr"
	hook.attribute = attribute
	hook.value = float(value)
	return hook
