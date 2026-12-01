class_name ItemStack
extends RefCounted
## 玩家实际拥有的道具数量。同一个 definition_id 可能对应多个堆叠（受 stack_limit 限制）。

var definition_id: StringName = &""
var amount: int = 0


static func create(def_id: StringName, count: int) -> RefCounted:
	var s: RefCounted = (load("res://scripts/home/state/item_stack.gd") as GDScript).new()
	s.definition_id = def_id
	s.amount = count
	return s


func to_dict() -> Dictionary:
	return {"definition_id": String(definition_id), "amount": amount}


static func from_dict(d: Dictionary) -> RefCounted:
	return create(StringName(str(d.get("definition_id", ""))), int(d.get("amount", 0)))
