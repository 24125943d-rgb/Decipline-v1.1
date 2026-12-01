class_name OwnedCharacter
extends RefCounted
## 玩家拥有的某一个角色实例（运行状态，可序列化）。
## 这里只存数据；绝不持有场景中的 Character 节点。战斗实例化是 A/E 的事。

enum Status { READY, INJURED, DEAD }

const STATUS_NAMES := {
	Status.READY: "ready",
	Status.INJURED: "injured",
	Status.DEAD: "dead",
}

var instance_id: String = ""
var definition_id: StringName = &""
var level: int = 1
var xp: int = 0
var status: Status = Status.READY
## true = 已编入出征队伍，不可再次编入；战斗期间由 E 调用 set_character_locked 维护
var locked: bool = false
var acquired_at: String = ""
var produced_run: int = 0   # 第几次冒险期间产出，用于统计
## B 的行为程序绑定（实例级）。C 只负责保存这个 ID，不解释、不校验程序内容。
var program_id: String = ""


static func create(def_id: StringName, run_index: int = 0) -> RefCounted:
	var c: RefCounted = (load("res://scripts/home/state/owned_character.gd") as GDScript).new()
	c.instance_id = "oc_%d_%d" % [int(Time.get_unix_time_from_system() * 1000.0), randi() % 100000]
	c.definition_id = def_id
	c.acquired_at = Time.get_datetime_string_from_system()
	c.produced_run = run_index
	return c


func is_available() -> bool:
	return status != Status.DEAD and not locked


func status_name() -> String:
	return STATUS_NAMES.get(status, "unknown")


static func status_from_name(name: String) -> Status:
	for key in STATUS_NAMES:
		if STATUS_NAMES[key] == name:
			return key
	return Status.READY


func to_dict() -> Dictionary:
	return {
		"instance_id": instance_id,
		"definition_id": String(definition_id),
		"level": level,
		"xp": xp,
		"status": status_name(),
		"locked": locked,
		"acquired_at": acquired_at,
		"produced_run": produced_run,
		"program_id": program_id,
	}


static func from_dict(d: Dictionary) -> RefCounted:
	var c: RefCounted = (load("res://scripts/home/state/owned_character.gd") as GDScript).new()
	c.instance_id = str(d.get("instance_id", ""))
	c.definition_id = StringName(str(d.get("definition_id", "")))
	c.level = int(d.get("level", 1))
	c.xp = int(d.get("xp", 0))
	c.status = status_from_name(str(d.get("status", "ready")))
	c.locked = bool(d.get("locked", false))
	c.acquired_at = str(d.get("acquired_at", ""))
	c.produced_run = int(d.get("produced_run", 0))
	c.program_id = str(d.get("program_id", ""))
	return c
