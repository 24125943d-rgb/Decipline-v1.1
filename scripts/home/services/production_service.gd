class_name ProductionService
extends RefCounted
## 家园生产业务：产出角色 / 道具、升级设施。
## 所有 produce_*/upgrade_* 都是“先完整校验，再一次性应用”，失败时零副作用。

var rules: HomeRules
## 由 HomeModule 注入的共享库存服务（已绑定 registry），用于 produce_item 入库。
var inventory: RefCounted = null


func _init(r: HomeRules) -> void:
	rules = r


func set_inventory(inv: RefCounted) -> void:
	inventory = inv


# ------------------------------------------------------------------ 容量

## 角色栏位 = 所有 character 类设施当前容量之和
func get_roster_capacity(state: HomeState, registry: HomeDefinitionRegistry) -> int:
	var total := 0
	for f in registry.list_facilities_of_kind(&"character"):
		total += f.get_capacity(state.get_facility_level(f.id))
	return total


## 仓库堆叠上限 = 所有 storage 类设施当前容量之和
func get_item_capacity(state: HomeState, registry: HomeDefinitionRegistry) -> int:
	var total := 0
	for f in registry.list_facilities_of_kind(&"storage"):
		total += f.get_capacity(state.get_facility_level(f.id))
	return total


# ------------------------------------------------------------------ 资源

## 返回 {resource_id: 缺少数量}；空字典 = 足够
func get_missing_cost(state: HomeState, cost: Dictionary) -> Dictionary:
	var missing := {}
	for rid in cost:
		var need := int(cost[rid])
		var have := state.get_resource(StringName(str(rid)))
		if have < need:
			missing[str(rid)] = need - have
	return missing


func can_afford(state: HomeState, cost: Dictionary) -> bool:
	return get_missing_cost(state, cost).is_empty()


func _check_cost(state: HomeState, cost: Dictionary, context: String) -> HomeResult:
	var missing := get_missing_cost(state, cost)
	if missing.is_empty():
		return HomeResult.success(HomeCodes.OK)
	return HomeResult.failure(
		HomeCodes.INSUFFICIENT_RESOURCES,
		"%s: insufficient resources, missing %s" % [context, str(missing)],
		{"missing": missing, "cost": cost.duplicate(true)}
	)


func _pay(state: HomeState, cost: Dictionary) -> void:
	for rid in cost:
		state.add_resource(StringName(str(rid)), -int(cost[rid]))


# ------------------------------------------------------------------ 角色生产

func check_produce_character(state: HomeState, registry: HomeDefinitionRegistry, definition_id: StringName) -> HomeResult:
	var def := registry.get_character(definition_id)
	if def == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Unknown character definition: %s" % definition_id)
	var facility := registry.get_facility(def.facility_id)
	if facility == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Character '%s' references unknown facility '%s'" % [def.id, def.facility_id])
	var level := state.get_facility_level(facility.id)
	if level < def.required_facility_level:
		return HomeResult.failure(
			HomeCodes.FACILITY_LEVEL_TOO_LOW,
			"'%s' requires facility '%s' level %d, current %d" % [def.id, facility.id, def.required_facility_level, level],
			{"facility_id": String(facility.id), "required_level": def.required_facility_level, "current_level": level}
		)
	var capacity := get_roster_capacity(state, registry)
	if state.characters.size() >= capacity:
		return HomeResult.failure(HomeCodes.ROSTER_FULL, "Roster full: %d/%d" % [state.characters.size(), capacity],
			{"capacity": capacity, "count": state.characters.size()})
	return _check_cost(state, def.production_cost, "produce '%s'" % def.id)


func produce_character(state: HomeState, registry: HomeDefinitionRegistry, definition_id: StringName) -> HomeResult:
	var check := check_produce_character(state, registry, definition_id)
	if not check.ok:
		return check
	var def := registry.get_character(definition_id)
	var paid: Dictionary = def.production_cost.duplicate(true)
	_pay(state, paid)
	var c: OwnedCharacter = OwnedCharacter.create(def.id, state.run_counter)
	state.characters.append(c)
	state.bump_stat("characters_produced")
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Produced %s" % def.display_name, {"character": c, "paid": paid})


# ------------------------------------------------------------------ 道具生产

## 若道具可堆进现有堆叠则不需要新堆叠位；返回需要的新堆叠数
func _stacks_needed(state: HomeState, def: ItemDefinition, amount: int) -> int:
	if def.stack_limit <= 0:
		var existing: ItemStack = null
		for s in state.items:
			if s.definition_id == def.id:
				existing = s
				break
		if existing != null:
			return 0
		return 1
	var remaining := amount
	for s in state.items:
		if s.definition_id == def.id and s.amount < def.stack_limit:
			var room := def.stack_limit - s.amount
			remaining -= mini(room, remaining)
			if remaining <= 0:
				return 0
	return ceili(float(remaining) / float(def.stack_limit))


func check_produce_item(state: HomeState, registry: HomeDefinitionRegistry, definition_id: StringName, amount: int = 1) -> HomeResult:
	if amount <= 0:
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "amount must be positive, got %d" % amount)
	var def := registry.get_item(definition_id)
	if def == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Unknown item definition: %s" % definition_id)
	var facility := registry.get_facility(def.facility_id)
	if facility == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Item '%s' references unknown facility '%s'" % [def.id, def.facility_id])
	var level := state.get_facility_level(facility.id)
	if level < def.required_facility_level:
		return HomeResult.failure(
			HomeCodes.FACILITY_LEVEL_TOO_LOW,
			"'%s' requires facility '%s' level %d, current %d" % [def.id, facility.id, def.required_facility_level, level],
			{"facility_id": String(facility.id), "required_level": def.required_facility_level, "current_level": level}
		)
	var needed := _stacks_needed(state, def, amount)
	var capacity := get_item_capacity(state, registry)
	if state.items.size() + needed > capacity:
		return HomeResult.failure(HomeCodes.INVENTORY_FULL,
			"Inventory full: %d stacks + %d needed > capacity %d" % [state.items.size(), needed, capacity],
			{"capacity": capacity, "stacks": state.items.size(), "needed_stacks": needed})
	var total_cost := _scaled_cost(def.production_cost, amount)
	return _check_cost(state, total_cost, "produce %d x '%s'" % [amount, def.id])


func produce_item(state: HomeState, registry: HomeDefinitionRegistry, definition_id: StringName, amount: int = 1) -> HomeResult:
	var check := check_produce_item(state, registry, definition_id, amount)
	if not check.ok:
		return check
	var def := registry.get_item(definition_id)
	var paid := _scaled_cost(def.production_cost, amount)
	_pay(state, paid)
	var inventory_svc: RefCounted = inventory if inventory != null else (load("res://scripts/home/services/inventory_service.gd") as GDScript).new(rules)
	var add_result: HomeResult = inventory_svc.call("add_item", state, def.id, amount) as HomeResult
	# 校验已保证容量足够；若仍失败说明状态被并发修改，此处回滚花费
	if not add_result.ok:
		for rid in paid:
			state.add_resource(StringName(str(rid)), int(paid[rid]))
		return add_result
	state.bump_stat("items_produced", amount)
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Produced %d x %s" % [amount, def.display_name],
		{"definition_id": String(def.id), "amount": amount, "paid": paid})


static func _scaled_cost(cost: Dictionary, amount: int) -> Dictionary:
	var out := {}
	for rid in cost:
		out[str(rid)] = int(cost[rid]) * amount
	return out


# ------------------------------------------------------------------ 设施升级

func get_upgrade_cost(state: HomeState, registry: HomeDefinitionRegistry, facility_id: StringName) -> Dictionary:
	var facility := registry.get_facility(facility_id)
	if facility == null:
		return {}
	return facility.get_upgrade_cost(state.get_facility_level(facility_id)).duplicate(true)


func check_upgrade_facility(state: HomeState, registry: HomeDefinitionRegistry, facility_id: StringName) -> HomeResult:
	var facility := registry.get_facility(facility_id)
	if facility == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Unknown facility: %s" % facility_id)
	var level := state.get_facility_level(facility_id)
	if level >= facility.max_level:
		return HomeResult.failure(HomeCodes.MAX_LEVEL, "'%s' already at max level %d" % [facility_id, facility.max_level],
			{"level": level, "max_level": facility.max_level})
	var cost := facility.get_upgrade_cost(level)
	if cost.is_empty():
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "'%s' has no upgrade cost defined for level %d" % [facility_id, level])
	return _check_cost(state, cost, "upgrade '%s'" % facility_id)


func upgrade_facility(state: HomeState, registry: HomeDefinitionRegistry, facility_id: StringName) -> HomeResult:
	var check := check_upgrade_facility(state, registry, facility_id)
	if not check.ok:
		return check
	var facility := registry.get_facility(facility_id)
	var level := state.get_facility_level(facility_id)
	var paid := facility.get_upgrade_cost(level).duplicate(true)
	_pay(state, paid)
	state.set_facility_level(facility_id, level + 1)
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "'%s' upgraded to level %d" % [facility.display_name, level + 1],
		{"facility_id": String(facility_id), "level": level + 1, "paid": paid})
