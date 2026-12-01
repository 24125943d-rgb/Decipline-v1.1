class_name SettlementService
extends RefCounted
## 冒险结算入口（D → C）。D 只产出一份纯数据 settlement，由 E 在返回家园时调用这里；
## 禁止任何事件脚本直接修改 HomeState。
##
## settlement 结构（全部字段可选，除 settlement_id）：
##   settlement_id: String                 唯一 ID，用于幂等保护
##   outcome: String                       "victory" | "defeat" | "aborted"
##   permanent_resources: Dictionary       {resource_id: int}，可为负数（扣除）
##   items: Array[Dictionary]              [{"id": "bandage", "amount": 2}]
##   character_states: Array[Dictionary]   [{"instance_id": "oc_...", "status": "injured"}]
##   unlocks: Array[String]                永久解锁 ID
##   note: String
##
## 规则：
##   1. 重复的 settlement_id 直接拒绝，零副作用。
##   2. 资源/道具/角色 ID 不存在 → 整单拒绝，零副作用。
##   3. 仓库装不下的道具记入 data.overflow_items，不阻塞整单结算。
##   4. 不碰角色 locked 标记；E 应在结算后调用 InventoryService.release_team()。

var rules: HomeRules
var inventory: RefCounted = null


func _init(r: HomeRules) -> void:
	rules = r


func set_inventory(inv: RefCounted) -> void:
	inventory = inv


func apply_settlement(state: HomeState, registry: HomeDefinitionRegistry, settlement: Dictionary) -> HomeResult:
	var sid := str(settlement.get("settlement_id", ""))
	if sid.strip_edges().is_empty():
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "settlement_id is required")
	if state.has_applied_settlement(sid):
		return HomeResult.failure(HomeCodes.DUPLICATE_SETTLEMENT, "Settlement '%s' already applied" % sid,
			{"settlement_id": sid})

	# ---------- 1. 完整校验（不产生副作用） ----------
	var problems := PackedStringArray()
	var resources_in: Dictionary = _as_dict(settlement.get("permanent_resources", {}))
	for rid in resources_in:
		if registry.get_resource_def(StringName(str(rid))) == null:
			problems.append("unknown resource '%s'" % rid)
	var items_in: Array = _as_array(settlement.get("items", []))
	var item_entries: Array = []
	for raw in items_in:
		var e := _as_dict(raw)
		var iid := StringName(str(e.get("id", "")))
		var amt := int(e.get("amount", 0))
		if registry.get_item(iid) == null:
			problems.append("unknown item '%s'" % iid)
		elif amt <= 0:
			problems.append("item '%s' amount must be positive" % iid)
		else:
			item_entries.append({"id": iid, "amount": amt})
	var states_in: Array = _as_array(settlement.get("character_states", []))
	var state_entries: Array = []
	for raw in states_in:
		var e := _as_dict(raw)
		var cid := str(e.get("instance_id", ""))
		var c := state.find_character(cid)
		if c == null:
			problems.append("unknown character instance '%s'" % cid)
			continue
		var status_name := str(e.get("status", "ready"))
		if not OwnedCharacter.STATUS_NAMES.values().has(status_name):
			problems.append("invalid status '%s' for character '%s'" % [status_name, cid])
			continue
		state_entries.append({"instance_id": cid, "status": status_name})
	var unlocks: Array = []
	for u in _as_array(settlement.get("unlocks", [])):
		unlocks.append(str(u))
	if not problems.is_empty():
		return HomeResult.failure(HomeCodes.INVALID_INPUT, "Settlement '%s' invalid: %s" % [sid, "; ".join(problems)],
			{"settlement_id": sid, "problems": Array(problems)})

	# ---------- 2. 应用 ----------
	var applied_summary := {
		"resources": resources_in.duplicate(true),
		"items": [],
		"overflow_items": [],
		"character_states": state_entries.duplicate(true),
		"unlocks": unlocks.duplicate(),
	}
	for rid in resources_in:
		state.add_resource(StringName(str(rid)), int(resources_in[rid]))
	var inv: RefCounted = inventory if inventory != null else (load("res://scripts/home/services/inventory_service.gd") as GDScript).new(rules)
	for e in item_entries:
		var r: HomeResult = inv.call("add_item", state, e["id"], int(e["amount"])) as HomeResult
		if r.ok:
			applied_summary["items"].append({"id": String(e["id"]), "amount": int(e["amount"])})
		else:
			applied_summary["overflow_items"].append({"id": String(e["id"]), "amount": int(e["amount"]), "reason": String(r.code)})
	for e in state_entries:
		var c := state.find_character(e["instance_id"])
		c.status = OwnedCharacter.status_from_name(e["status"])
	for u in unlocks:
		state.unlock(u)

	var outcome := str(settlement.get("outcome", ""))
	state.bump_stat("runs_completed")
	if outcome == "victory":
		state.bump_stat("victories")
	elif outcome == "defeat":
		state.bump_stat("defeats")
	state.last_settlement_at = Time.get_datetime_string_from_system()
	state.record_settlement(sid, rules.max_applied_settlements)
	state.notify_changed()
	return HomeResult.success(HomeCodes.OK, "Settlement '%s' applied" % sid, {
		"settlement_id": sid,
		"outcome": outcome,
		"applied": applied_summary,
	})


static func _as_dict(v) -> Dictionary:
	return v if v is Dictionary else {}


static func _as_array(v) -> Array:
	return v if v is Array else []
