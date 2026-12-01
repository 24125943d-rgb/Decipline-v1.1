class_name HomeDefinitionRegistry
extends Resource
## 静态定义注册表。两种来源：
##   1. 目录扫描：res://data/home/**/*.tres（项目内的正式数据）
##   2. 内置默认：create_builtin()，与 .tres 内容一致，保证无导入环境也能跑测试
## 定义一旦加载即视为只读；运行状态一律放 HomeState，禁止修改这里的 Resource。

var resources: Dictionary = {}     # String(id) -> HomeResourceDefinition
var characters: Dictionary = {}    # String(id) -> CharacterDefinition
var items: Dictionary = {}         # String(id) -> ItemDefinition
var facilities: Dictionary = {}    # String(id) -> FacilityDefinition
var source: String = "empty"
var load_errors: PackedStringArray = PackedStringArray()


func add_definition(def: Resource) -> bool:
	if def == null or not def.get("id"):
		return false
	var key := String(def.get("id"))
	if def is HomeResourceDefinition:
		resources[key] = def
	elif def is CharacterDefinition:
		characters[key] = def
	elif def is ItemDefinition:
		items[key] = def
	elif def is FacilityDefinition:
		facilities[key] = def
	else:
		return false
	return true


func get_resource_def(id: StringName) -> HomeResourceDefinition:
	return resources.get(String(id)) as HomeResourceDefinition


func get_character(id: StringName) -> CharacterDefinition:
	return characters.get(String(id)) as CharacterDefinition


func get_item(id: StringName) -> ItemDefinition:
	return items.get(String(id)) as ItemDefinition


func get_facility(id: StringName) -> FacilityDefinition:
	return facilities.get(String(id)) as FacilityDefinition


## 以下列表函数返回按 ID 排序的新数组，元素类型已由表格保证，调用方可直接当 Definition 使用。
func list_characters() -> Array:
	return _sorted(characters)


func list_items() -> Array:
	return _sorted(items)


func list_facilities() -> Array:
	return _sorted(facilities)


func list_facilities_of_kind(kind: StringName) -> Array:
	var out := []
	for f in list_facilities():
		if f.kind == kind:
			out.append(f)
	return out


func _sorted(table: Dictionary) -> Array:
	var keys := table.keys()
	keys.sort()
	var out := []
	for k in keys:
		out.append(table[k])
	return out


## 校验定义之间的引用完整性（设施产品 ID、成本资源 ID 等）。返回问题列表，空 = 通过。
func validate() -> PackedStringArray:
	var problems := PackedStringArray()
	for cid in characters:
		var c: CharacterDefinition = characters[cid]
		problems.append_array(_validate_product(c.id, c.production_cost, c.facility_id, "character"))
	for iid in items:
		var it: ItemDefinition = items[iid]
		problems.append_array(_validate_product(it.id, it.production_cost, it.facility_id, "item"))
	for fid in facilities:
		var f: FacilityDefinition = facilities[fid]
		for pid in f.product_ids:
			var has_def := characters.has(pid) or items.has(pid)
			if not has_def:
				problems.append("facility '%s' lists unknown product '%s'" % [fid, pid])
	return problems


func _validate_product(def_id: StringName, cost: Dictionary, facility_id: StringName, kind: String) -> PackedStringArray:
	var problems := PackedStringArray()
	for rid in cost:
		if not resources.has(String(rid)):
			problems.append("%s '%s' cost uses unknown resource '%s'" % [kind, def_id, rid])
	var facility := get_facility(facility_id)
	if facility == null:
		problems.append("%s '%s' references unknown facility '%s'" % [kind, def_id, facility_id])
	elif not facility.product_ids.has(String(def_id)):
		problems.append("%s '%s' is not listed in facility '%s'.product_ids" % [kind, def_id, facility_id])
	return problems


# ------------------------------------------------------------------ 加载

## 优先目录；目录不存在或为空则回退内置默认。
static func load_default(directory: String = "res://data/home") -> Resource:
	var reg := load_from_directory(directory)
	if reg != null and not reg.facilities.is_empty():
		return reg
	return create_builtin()


## 递归扫描目录下所有 .tres；导出包内 .tres.remap 也能处理。目录不存在返回 null。
static func load_from_directory(directory: String) -> Resource:
	var dir := DirAccess.open(directory)
	if dir == null:
		return null
	var reg: Resource = (load("res://scripts/home/core/home_definition_registry.gd") as GDScript).new()
	reg.source = directory
	_scan_into(dir, directory, reg)
	return reg


static func _scan_into(dir: DirAccess, path: String, reg: Resource) -> void:
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		var full := path.path_join(name)
		if dir.current_is_dir():
			if not name.begins_with("."):
				var sub := DirAccess.open(full)
				if sub != null:
					_scan_into(sub, full, reg)
		else:
			var file_name := name
			if file_name.ends_with(".remap"):
				file_name = file_name.trim_suffix(".remap")
			if file_name.ends_with(".tres"):
				var res_path := path.path_join(file_name)
				var loaded: Resource = load(res_path) if ResourceLoader.exists(res_path) else null
				if loaded == null:
					reg.load_errors.append("failed to load %s" % res_path)
				elif not reg.add_definition(loaded):
					reg.load_errors.append("unsupported definition type in %s" % res_path)
		name = dir.get_next()
	dir.list_dir_end()


## 内置默认数据，与 data/home/*.tres 保持一致。
static func create_builtin() -> Resource:
	var reg: Resource = (load("res://scripts/home/core/home_definition_registry.gd") as GDScript).new()
	reg.source = "builtin"

	reg.add_definition(_resource("gold", "Gold", "Standard home base currency", "🪙", 100))
	reg.add_definition(_resource("crystal", "Crystal", "Advanced production and upgrade material", "💎", 20))
	reg.add_definition(_resource("herb", "Herb", "Basic production material", "🌿", 30))

	reg.add_definition(_facility("character_nest", "Nest", "Consumes resources to hatch new mouse units and determines roster capacity.", "🥚", "character",
		[3, 5, 8], [{"gold": 80, "herb": 10}, {"gold": 200, "crystal": 5}], ["mouse_scout", "mouse_guard"]))
	reg.add_definition(_facility("item_workshop", "Workshop", "Consumes resources to craft items.", "🔨", "item",
		[], [{"gold": 60}, {"gold": 150, "crystal": 3}], ["bandage", "sharpen_stone", "crystal_tonic"]))
	reg.add_definition(_facility("storage", "Storage", "Determines item stack capacity.", "📦", "storage",
		[6, 10, 16], [{"gold": 50}, {"gold": 120, "herb": 5}], []))

	reg.add_definition(_character("mouse_scout", "Mouse Scout", "Fast and nimble with low HP; ideal for chasing and scouting.", "🐭",
		8, {"attack": 2, "speed": 4.5}, {"gold": 20, "herb": 5}, "character_nest", 1))
	reg.add_definition(_character("mouse_guard", "Mouse Guard", "High HP and armored; suited for frontline tanking.", "🐹",
		14, {"attack": 3, "speed": 3.0, "armor": 1}, {"gold": 35, "crystal": 2}, "character_nest", 2))

	reg.add_definition(_item("bandage", "Bandage", "Restores a small amount of HP.", "🩹", "consumable", 5, {"heal": 5},
		{"herb": 4}, "item_workshop", 1))
	reg.add_definition(_item("sharpen_stone", "Whetstone", "Increases attack power when equipped.", "🪨", "equipment", 3, {"attack_bonus": 1},
		{"gold": 8, "crystal": 1}, "item_workshop", 1))
	reg.add_definition(_item("crystal_tonic", "Crystal Tonic", "Restores sanity.", "🧪", "consumable", 5, {"mp_restore": 3},
		{"crystal": 2, "herb": 3}, "item_workshop", 2))
	return reg


static func _resource(id: String, name: String, desc: String, icon: String, start: int) -> HomeResourceDefinition:
	var r := HomeResourceDefinition.new()
	r.id = StringName(id)
	r.display_name = name
	r.description = desc
	r.icon = icon
	r.start_amount = start
	return r


static func _facility(id: String, name: String, desc: String, icon: String, kind: String,
		capacity: Array, costs: Array, products: Array) -> FacilityDefinition:
	var f := FacilityDefinition.new()
	f.id = StringName(id)
	f.display_name = name
	f.description = desc
	f.icon = icon
	f.kind = StringName(kind)
	f.start_level = 1
	f.max_level = costs.size() + 1
	f.capacity_per_level.assign(capacity)
	var typed_costs: Array[Dictionary] = []
	for c in costs:
		typed_costs.append(c)
	f.upgrade_costs = typed_costs
	f.product_ids = PackedStringArray(products)
	return f


static func _character(id: String, name: String, desc: String, icon: String, hp: int, stats: Dictionary,
		cost: Dictionary, facility: String, req_level: int) -> CharacterDefinition:
	var c := CharacterDefinition.new()
	c.id = StringName(id)
	c.display_name = name
	c.description = desc
	c.icon = icon
	c.stance = 1
	c.scene_path = "res://scenes/attribute_character.tscn" # fallback combat prefab for owned mouse units
	c.max_hp = hp
	c.stats = stats
	c.production_cost = cost
	c.facility_id = StringName(facility)
	c.required_facility_level = req_level
	return c


static func _item(id: String, name: String, desc: String, icon: String, category: String, stack: int,
		effects: Dictionary, cost: Dictionary, facility: String, req_level: int) -> ItemDefinition:
	var it := ItemDefinition.new()
	it.id = StringName(id)
	it.display_name = name
	it.description = desc
	it.icon = icon
	it.category = StringName(category)
	it.stack_limit = stack
	it.effects = effects
	it.production_cost = cost
	it.facility_id = StringName(facility)
	it.required_facility_level = req_level
	return it
