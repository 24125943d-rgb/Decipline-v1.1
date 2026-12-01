class_name HomeState
extends RefCounted
## 永久进度（家园侧）的唯一数据容器。纯数据，不依赖任何场景节点。
## E 负责把 to_dict() 的结果写到磁盘并在启动时 from_dict() 还原；
## C 的业务代码只修改这里的数据，不直接碰文件。

signal changed

var resources: Dictionary = {}                       # resource_id(String) -> int
var characters: Array[OwnedCharacter] = []
var items: Array[ItemStack] = []
var facility_levels: Dictionary = {}                 # facility_id(String) -> int
var unlocked_ids: PackedStringArray = PackedStringArray()
var applied_settlement_ids: PackedStringArray = PackedStringArray()
var stats: Dictionary = {}                           # 统计计数器
var run_counter: int = 0                             # 已出发的冒险次数
var last_settlement_at: String = ""


static func create_new(registry: HomeDefinitionRegistry) -> RefCounted:
	var s: RefCounted = (load("res://scripts/home/state/home_state.gd") as GDScript).new()
	s.stats = {
		"characters_produced": 0,
		"items_produced": 0,
		"runs_completed": 0,
		"victories": 0,
		"defeats": 0,
	}
	s.ensure_resources(registry)
	s.ensure_facility_levels(registry)
	return s


## 保证注册表中的每种资源都有键（缺的补 start_amount，已有的不动）
func ensure_resources(registry: HomeDefinitionRegistry) -> void:
	for rid in registry.resources:
		var def: HomeResourceDefinition = registry.resources[rid]
		if not resources.has(String(rid)):
			resources[String(rid)] = def.start_amount


func ensure_facility_levels(registry: HomeDefinitionRegistry) -> void:
	for fid in registry.facilities:
		var def: FacilityDefinition = registry.facilities[fid]
		if not facility_levels.has(String(fid)):
			facility_levels[String(fid)] = def.start_level


func get_resource(id: StringName) -> int:
	return int(resources.get(String(id), 0))


func add_resource(id: StringName, amount: int) -> void:
	var key := String(id)
	resources[key] = int(resources.get(key, 0)) + amount


func get_facility_level(id: StringName) -> int:
	return int(facility_levels.get(String(id), 0))


func set_facility_level(id: StringName, level: int) -> void:
	facility_levels[String(id)] = level


func find_character(instance_id: String) -> OwnedCharacter:
	for c in characters:
		if c.instance_id == instance_id:
			return c
	return null


func has_unlock(id: String) -> bool:
	return unlocked_ids.has(id)


func unlock(id: String) -> void:
	if not unlocked_ids.has(id):
		unlocked_ids.append(id)


func has_applied_settlement(settlement_id: String) -> bool:
	return applied_settlement_ids.has(settlement_id)


func record_settlement(settlement_id: String, max_keep: int) -> void:
	applied_settlement_ids.append(settlement_id)
	while applied_settlement_ids.size() > max_keep:
		applied_settlement_ids.remove_at(0)


func bump_stat(key: String, amount: int = 1) -> void:
	stats[key] = int(stats.get(key, 0)) + amount


func notify_changed() -> void:
	changed.emit()


# ------------------------------------------------------------------ 序列化

func to_dict() -> Dictionary:
	var chars: Array = []
	for c in characters:
		chars.append(c.to_dict())
	var stacks: Array = []
	for s in items:
		stacks.append(s.to_dict())
	return {
		"version": HomeRules.SAVE_VERSION,
		"resources": resources.duplicate(true),
		"characters": chars,
		"items": stacks,
		"facility_levels": facility_levels.duplicate(true),
		"unlocked_ids": Array(unlocked_ids),
		"applied_settlement_ids": Array(applied_settlement_ids),
		"stats": stats.duplicate(true),
		"run_counter": run_counter,
		"last_settlement_at": last_settlement_at,
	}


static func from_dict(raw: Dictionary) -> RefCounted:
	var d := _migrate(raw)
	var s: RefCounted = (load("res://scripts/home/state/home_state.gd") as GDScript).new()
	var res_in: Dictionary = d.get("resources", {})
	for key in res_in:
		s.resources[String(key)] = int(res_in[key])
	for c in d.get("characters", []):
		if c is Dictionary:
			s.characters.append(OwnedCharacter.from_dict(c))
	for i in d.get("items", []):
		if i is Dictionary:
			s.items.append(ItemStack.from_dict(i))
	var lv: Dictionary = d.get("facility_levels", {})
	for key in lv:
		s.facility_levels[String(key)] = int(lv[key])
	s.unlocked_ids = _to_string_array(d.get("unlocked_ids", []))
	s.applied_settlement_ids = _to_string_array(d.get("applied_settlement_ids", []))
	var st: Dictionary = d.get("stats", {})
	for key in st:
		s.stats[String(key)] = st[key]
	# 新版本新增的统计键补默认值，避免 UI/结算读到 null
	for default_key in ["characters_produced", "items_produced", "runs_completed", "victories", "defeats"]:
		if not s.stats.has(default_key):
			s.stats[default_key] = 0
	s.run_counter = int(d.get("run_counter", 0))
	s.last_settlement_at = str(d.get("last_settlement_at", ""))
	return s


## 版本迁移入口：当前只有 v1；以后字段变更在这里逐级升级。
static func _migrate(raw: Dictionary) -> Dictionary:
	var d := raw.duplicate(true)
	var version := int(d.get("version", 0))
	if version < 1:
		d["version"] = 1
	return d


static func _to_string_array(v) -> PackedStringArray:
	var out := PackedStringArray()
	if v is PackedStringArray:
		return v
	if v is Array:
		for item in v:
			out.append(str(item))
	return out
