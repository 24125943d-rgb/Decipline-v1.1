class_name InventoryService
extends RefCounted
## 库存与角色收藏业务：道具增减、角色编入/移出队伍、状态变更、疗伤、出征快照。
## 道具“何时扣除”由 D/E 决定（出征时 / 使用时 / 结算时），这里只提供可靠的增减原语。

var rules: HomeRules
## 由 HomeModule 注入；用于 stack_limit 与仓库容量。为空时使用保守默认值。
var registry: HomeDefinitionRegistry = null


func _init(r: HomeRules) -> void:
	rules = r


func set_registry(reg: HomeDefinitionRegistry) -> void:
	registry = reg


# ------------------------------------------------------------------ 道具

func count_item(state: HomeState, definition_id: StringName) -> int:
	var total := 0
	for s in state.items:
		if s.definition_id == definition_id:
			total += s.amount
	return total


func has_item(state: HomeState, definition_id: StringName, amount: int = 1) -> bool:
	return count_item(state, definition_id) >= amount


func _stack_limit(definition_id: StringName) -> int:
	if registry != null:
		var def := registry.get_item(definition_id)
		if def != null:
			return def.stack_limit
	return 1


func get_item_capacity(state: HomeState) -> int:
	if registry != null:
		return ((load("res://scripts/home/services/production_service.gd") as GDScript).new(rules) as RefCounted).call("get_item_capacity", state, registry)
	return 6  # 无注册表时的保守默认，等于 1 级仓库


## 需要新开多少个堆叠才能放下 amount 个（0 = 现有堆叠就能装下）
func stacks_needed(state: HomeState, definition_id: StringName, amount: int) -> int:
	var limit := _stack_limit(definition_id)
	var remaining := amount
	for s in state.items:
		if remaining <= 0:
			break
		if s.definition_id != definition_id:
			continue
		if limit <= 0:
			return 0
		if s.amount < limit:
			remaining -= mini(limit - s.amount, remaining)
	if remaining <= 0:
		return 0
	return 1 if limit <= 0 else ceili(float(remaining) / float(limit))


## 入库。遵守 stack_limit，并受仓库容量约束；装不下则失败且零副作用（不静默丢货）。
func add_item(state: HomeState, definition_id: StringName, amount: int) -> HomeResult:
	if amount <= 0:
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "amount must be positive, got %d" % amount)
	if definition_id == &"":
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "definition_id is empty")
	if registry != null and registry.get_item(definition_id) == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Unknown item definition: %s" % definition_id)
	var needed := stacks_needed(state, definition_id, amount)
	var capacity := get_item_capacity(state)
	if state.items.size() + needed > capacity:
		return HomeResult.failure(HomeCodes.INVENTORY_FULL,
			"Inventory full: %d stacks + %d needed > capacity %d" % [state.items.size(), needed, capacity],
			{"capacity": capacity, "stacks": state.items.size(), "needed_stacks": needed})
	# ---- 校验通过，开始应用 ----
	var limit := _stack_limit(definition_id)
	var remaining := amount
	for s in state.items:
		if remaining <= 0:
			break
		if s.definition_id != definition_id:
			continue
		if limit <= 0 or s.amount < limit:
			var room := remaining if limit <= 0 else mini(limit - s.amount, remaining)
			s.amount += room
			remaining -= room
	while remaining > 0:
		var put := remaining if limit <= 0 else mini(limit, remaining)
		state.items.append(ItemStack.create(definition_id, put))
		remaining -= put
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Added %d x %s" % [amount, definition_id], {"added": amount})


func remove_item(state: HomeState, definition_id: StringName, amount: int) -> HomeResult:
	if amount <= 0:
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "amount must be positive, got %d" % amount)
	var have := count_item(state, definition_id)
	if have < amount:
		return HomeResult.failure(HomeCodes.INSUFFICIENT_RESOURCES, "Has %d x %s, need %d" % [have, definition_id, amount],
			{"missing": {String(definition_id): amount - have}})
	_remove_raw(state, definition_id, amount)
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Removed %d x %s" % [amount, definition_id], {"removed": amount})


func _remove_raw(state: HomeState, definition_id: StringName, amount: int) -> void:
	var remaining := amount
	for i in range(state.items.size() - 1, -1, -1):
		var s := state.items[i]
		if s.definition_id != definition_id:
			continue
		var take := mini(s.amount, remaining)
		s.amount -= take
		remaining -= take
		if s.amount <= 0:
			state.items.remove_at(i)
		if remaining <= 0:
			break


# ------------------------------------------------------------------ 角色

func get_available_characters(state: HomeState) -> Array[OwnedCharacter]:
	var out: Array[OwnedCharacter] = []
	for c in state.characters:
		if c.is_available():
			out.append(c)
	return out


## 当前编入出征队伍的角色（locked = true 且未阵亡）
func get_team(state: HomeState) -> Array[OwnedCharacter]:
	var out: Array[OwnedCharacter] = []
	for c in state.characters:
		if c.locked and c.status != OwnedCharacter.Status.DEAD:
			out.append(c)
	return out


## 编入 / 移出出征队伍。编入受 max_team_size 限制；DEAD 不可编入。
func set_character_locked(state: HomeState, instance_id: String, locked: bool) -> HomeResult:
	var c := state.find_character(instance_id)
	if c == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_CHARACTER, "Unknown character instance: %s" % instance_id)
	if locked:
		if c.status == OwnedCharacter.Status.DEAD:
			return HomeResult.failure(HomeCodes.CHARACTER_UNAVAILABLE, "Character %s is dead" % instance_id)
		if not c.locked and get_team(state).size() >= rules.max_team_size:
			return HomeResult.failure(HomeCodes.INVALID_INPUT, "Team is full (%d)" % rules.max_team_size,
				{"max_team_size": rules.max_team_size})
	c.locked = locked
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "locked=%s" % str(locked), {"character": c})


func set_character_status(state: HomeState, instance_id: String, status: OwnedCharacter.Status) -> HomeResult:
	var c := state.find_character(instance_id)
	if c == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_CHARACTER, "Unknown character instance: %s" % instance_id)
	c.status = status
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "status=%s" % c.status_name(), {"character": c})


func heal_character(state: HomeState, instance_id: String) -> HomeResult:
	var c := state.find_character(instance_id)
	if c == null:
		return HomeResult.failure(HomeCodes.UNKNOWN_CHARACTER, "Unknown character instance: %s" % instance_id)
	if c.status != OwnedCharacter.Status.INJURED:
		return HomeResult.failure(HomeCodes.NOT_INJURED, "Character %s is not injured" % instance_id)
	var cost: Dictionary = rules.heal_cost.duplicate(true)
	var production: RefCounted = (load("res://scripts/home/services/production_service.gd") as GDScript).new(rules)
	var missing: Dictionary = production.call("get_missing_cost", state, cost)
	if not missing.is_empty():
		return HomeResult.failure(HomeCodes.INSUFFICIENT_RESOURCES, "Heal cost missing %s" % str(missing),
			{"missing": missing, "cost": cost})
	for rid in cost:
		state.add_resource(StringName(str(rid)), -int(cost[rid]))
	c.status = OwnedCharacter.Status.READY
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Healed %s" % c.definition_id, {"character": c, "paid": cost})


## 冒险结束返回家园后，由 E 调用：释放整支出征队伍的锁定（状态由结算另行决定）。
func release_team(state: HomeState) -> int:
	var released := 0
	for c in state.characters:
		if c.locked:
			c.locked = false
			released += 1
	if released > 0:
		state.notify_changed()
	return released


## 出征队伍快照（C → D/E 的契约）。只含数据与稳定 ID，不含任何节点引用。
## 调用成功即视为“出发”，run_counter +1。
func build_team_snapshot(state: HomeState, registry_: HomeDefinitionRegistry) -> HomeResult:
	var team := get_team(state)
	if team.is_empty():
		return HomeResult.failure(HomeCodes.EMPTY_TEAM, "No characters locked into the team")
	var members: Array = []
	for c in team:
		var def := registry_.get_character(c.definition_id)
		if def == null:
			return HomeResult.failure(HomeCodes.UNKNOWN_DEFINITION, "Team member %s has unknown definition %s" % [c.instance_id, c.definition_id])
		members.append({
			"instance_id": c.instance_id,
			"definition_id": String(c.definition_id),
			"level": c.level,
			"status": c.status_name(),
			"scene_path": def.scene_path,
			"stats": def.stats.duplicate(true),
			"max_hp": def.max_hp,
			"program_id": c.program_id,
		})
	state.run_counter += 1
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Team snapshot built", {
		"run_id": state.run_counter,
		"members": members,
	})
