class_name HomeResult
extends RefCounted
## 所有家园业务接口的统一返回值。
## ok      : 是否成功
## code    : HomeCodes 中的 StringName
## message : 英文诊断信息（与项目现有测试/日志风格一致）
## data    : 附加数据，例如 {"character": OwnedCharacter}、{"missing": {"gold": 5}}

var ok: bool = false
var code: StringName = &""
var message: String = ""
var data: Dictionary = {}


static func success(p_code: StringName = HomeCodes.OK, p_message: String = "", p_data: Dictionary = {}) -> RefCounted:
	var r: RefCounted = (load("res://scripts/home/core/home_result.gd") as GDScript).new()
	r.ok = true
	r.code = p_code
	r.message = p_message
	r.data = p_data
	return r


static func failure(p_code: StringName, p_message: String, p_data: Dictionary = {}) -> RefCounted:
	var r: RefCounted = (load("res://scripts/home/core/home_result.gd") as GDScript).new()
	r.ok = false
	r.code = p_code
	r.message = p_message
	r.data = p_data
	return r
