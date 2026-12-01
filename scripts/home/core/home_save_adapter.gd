class_name HomeSaveAdapter
extends RefCounted
## 存档参考实现（JSON）。按分工，磁盘 I/O 属于 E；E 可以用自己的存档基础设施替换本类，
## 只要保证写入的是 HomeState.to_dict()、读取时用 HomeState.from_dict()。
##
## 本类刻意只做三件事：原子写入、缺失时返回新档、加载后补齐新增定义的键。

var rules: HomeRules


func _init(r: HomeRules) -> void:
	rules = r


func save(state: HomeState, path: String = HomeRules.DEFAULT_SAVE_PATH) -> HomeResult:
	var json := JSON.stringify(state.to_dict(), "  ")
	var tmp := path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return HomeResult.failure(HomeCodes.SAVE_FAILED, "Cannot open '%s': %s" % [tmp, error_string(FileAccess.get_open_error())])
	f.store_string(json)
	f.flush()
	f.close()
	# 先写临时文件再改名，避免写一半崩溃导致存档损坏
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp), ProjectSettings.globalize_path(path))
	if err != OK:
		return HomeResult.failure(HomeCodes.SAVE_FAILED, "Rename failed for '%s': %s" % [path, error_string(err)])
	return HomeResult.success(HomeCodes.OK, "Saved to %s" % path, {"path": path, "bytes": json.length()})


## 文件不存在时返回 success + data.fresh = true + 空 HomeState（调用方再 create/ensure）。
func load(path: String = HomeRules.DEFAULT_SAVE_PATH) -> HomeResult:
	if not FileAccess.file_exists(path):
		return HomeResult.success(HomeCodes.OK, "No save at %s" % path, {"state": HomeState.new(), "fresh": true, "path": path})
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		return HomeResult.failure(HomeCodes.LOAD_FAILED, "Cannot open '%s': %s" % [path, error_string(FileAccess.get_open_error())])
	var text := f.get_as_text()
	f.close()
	var parsed = JSON.parse_string(text)
	if parsed == null or not (parsed is Dictionary):
		return HomeResult.failure(HomeCodes.LOAD_FAILED, "Save file is not valid JSON: %s" % path)
	var state: HomeState = HomeState.from_dict(parsed)
	return HomeResult.success(HomeCodes.OK, "Loaded from %s" % path, {"state": state, "fresh": false, "path": path})


func delete(path: String = HomeRules.DEFAULT_SAVE_PATH) -> HomeResult:
	if FileAccess.file_exists(path):
		var err := DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		if err != OK:
			return HomeResult.failure(HomeCodes.SAVE_FAILED, "Delete failed: %s" % error_string(err))
	return HomeResult.success(HomeCodes.OK)
