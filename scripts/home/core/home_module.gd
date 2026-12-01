class_name HomeModule
extends RefCounted
## 家园模块对外唯一入口（E/D 只和这个类打交道）。
##
## 用法：
##   var home: HomeModule = HomeModule.create_default()        # 自动加载注册表 + 读档
##   home.production.produce_character(home.state, home.registry, &"mouse_scout")
##   home.settlement.apply_settlement(home.state, home.registry, settlement_dict)
##   home.save()
##
## state_changed 会在任何业务修改后触发，UI 只需监听它并整体刷新。

signal state_changed

var registry: HomeDefinitionRegistry
var rules: HomeRules
var state: HomeState
var production: ProductionService
var inventory: InventoryService
var settlement: SettlementService
var storage: HomeSaveAdapter
var save_path: String = HomeRules.DEFAULT_SAVE_PATH
var load_report: HomeResult          # 最近一次读档结果（data.fresh 表示新档）


static func create_default(directory: String = "res://data/home", with_save: bool = true, path: String = HomeRules.DEFAULT_SAVE_PATH) -> RefCounted:
	var m: RefCounted = (load("res://scripts/home/core/home_module.gd") as GDScript).new()
	m.registry = HomeDefinitionRegistry.load_default(directory)
	m.rules = HomeRules.new()
	m.save_path = path
	m._wire()
	if with_save:
		m.load()
	else:
		m.state = HomeState.create_new(m.registry)
		m.load_report = HomeResult.success(HomeCodes.OK, "Fresh state", {"fresh": true})
		m._attach_state_signal()
	return m


func _wire() -> void:
	production = ProductionService.new(rules)
	inventory = InventoryService.new(rules)
	inventory.set_registry(registry)
	production.set_inventory(inventory)
	settlement = SettlementService.new(rules)
	settlement.set_inventory(inventory)
	storage = HomeSaveAdapter.new(rules)


func _attach_state_signal() -> void:
	if state != null and not state.changed.is_connected(_on_state_changed):
		state.changed.connect(_on_state_changed)


func _on_state_changed() -> void:
	state_changed.emit()


## 读档；不存在则新建。读档后补齐注册表新增的资源键 / 设施等级键（向前兼容）。
func load() -> HomeResult:
	load_report = storage.load(save_path)
	if not load_report.ok:
		# 存档损坏：不覆盖原文件，退化为新档并保留报告供 E 提示玩家
		state = HomeState.create_new(registry)
		_attach_state_signal()
		return load_report
	state = load_report.data.get("state", HomeState.new()) as HomeState
	state.ensure_resources(registry)
	state.ensure_facility_levels(registry)
	_attach_state_signal()
	state_changed.emit()
	return load_report


func save() -> HomeResult:
	return storage.save(state, save_path)


## 重置为全新存档（会覆盖磁盘文件）。
func reset() -> HomeResult:
	state = HomeState.create_new(registry)
	_attach_state_signal()
	state_changed.emit()
	return save()


## 出征入口（E 调用）：成功返回 data.run_id + data.members，失败则不应切场景。
func depart() -> HomeResult:
	var snap := inventory.build_team_snapshot(state, registry)
	if snap.ok:
		save()
	return snap


## 冒险返回入口（E 调用）：应用结算 → 释放队伍锁定 → 存档。
## 返回结算结果；即使结算失败（例如重复应用），队伍锁定仍会释放，避免角色被永久卡死。
func return_from_run(settlement_dict: Dictionary) -> HomeResult:
	var result := settlement.apply_settlement(state, registry, settlement_dict)
	inventory.release_team(state)
	save()
	return result
