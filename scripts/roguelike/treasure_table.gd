class_name TreasureTable
extends RefCounted
## 宝物表：游戏里所有 [Treasure] 的静态库，按 id 唯一索引。
## 与 [TemporaryModifierTable] 同构：都是静态门面 + 懒加载目录，无需 Autoload。

static var _by_id: Dictionary = {}
static var _catalog_loaded: bool = false


# ------------------------------------------------------------------ 注册 / 注销
## 登记一件宝物。成功返回空字符串，失败返回原因（不写日志，调用方自己决定要不要记）。
static func register(treasure: Treasure) -> String:
	if treasure == null:
		return "treasure is null"
	if treasure.id.is_empty():
		return "missing id"
	if treasure.name.is_empty():
		return "missing name"
	if _by_id.has(treasure.id):
		return "id '%s' already registered" % treasure.id
	_by_id[treasure.id] = treasure
	return ""


## 批量登记，返回成功条数（失败的被跳过）。
static func register_all(treasures: Array) -> int:
	var registered: int = 0
	for entry: Variant in treasures:
		if register(entry as Treasure).is_empty():
			registered += 1
	return registered


static func clear() -> void:
	_by_id.clear()


# ------------------------------------------------------------------ 查询
static func find(id: String) -> Treasure:
	return _by_id.get(id) as Treasure


static func has(id: String) -> bool:
	return _by_id.has(id)


static func size() -> int:
	return _by_id.size()


static func all() -> Array[Treasure]:
	var result: Array[Treasure] = []
	for key: Variant in _by_id:
		result.append(_by_id[key] as Treasure)
	return result


static func find_by_rarity(rarity: int) -> Array[Treasure]:
	var result: Array[Treasure] = []
	for treasure: Treasure in all():
		if treasure.rarity == rarity:
			result.append(treasure)
	return result


static func find_by_tag(tag: String) -> Array[Treasure]:
	var result: Array[Treasure] = []
	for treasure: Treasure in all():
		if tag in treasure.tags:
			result.append(treasure)
	return result


## 随机抽一件指定稀有度的宝物。传 [param rng] 可复现（测试用）。
static func random_of_rarity(rarity: int, rng: RandomNumberGenerator = null) -> Treasure:
	var pool: Array[Treasure] = find_by_rarity(rarity)
	if pool.is_empty():
		return null
	var rand: RandomNumberGenerator = rng if rng != null else RandomNumberGenerator.new()
	if rng == null:
		rand.randomize()
	return pool[rand.randi_range(0, pool.size() - 1)]


# ------------------------------------------------------------------ 装载
## 从代码目录装载全部宝物（可重复调用，测试重置用）。
static func load_catalog() -> int:
	return register_all(TreasureCatalog.build_all())


## 保证代码目录只被自动装一次；重复调用无额外效果。返回本次装进来的条数。
static func ensure_loaded() -> int:
	if _catalog_loaded:
		return 0
	_catalog_loaded = true
	return load_catalog()
