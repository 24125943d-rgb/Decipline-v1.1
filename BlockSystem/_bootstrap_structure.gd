@tool
extends EditorScript
## 阶段零 · 结构引导脚本（EditorScript）
##
## 用途：在 res://BlockSystem/ 下幂等地重建标准沙盒解耦目录树，
## 并为每个叶子目录补上 .gitkeep，保证 Git 子模块能跟踪空目录。
## 已存在的目录与文件不会被覆盖。
##
## 运行方式（任选其一）：
##   1. 在脚本编辑器中打开本文件 → 菜单 File > Run（快捷键 Ctrl+Shift+X）
##   2. 在 FileSystem 面板右键本文件 → Run
##
## 本脚本是开发期工具，不属于 Core / Logic / Art / Prefabs 任何一层，不参与运行时逻辑。

const MODULE_ROOT: String = "res://BlockSystem"

## 叶子目录（相对 MODULE_ROOT），与 README 的结构规范一一对应，请勿随意增删。
const LAYOUT: PackedStringArray = [
	"Core",
	"Logic",
	"Art/Themes",
	"Art/Palettes",
	"Art/Icons",
	"Prefabs",
]

const GITKEEP_CONTENT: String = "# 占位文件：让 Git 跟踪该空目录，请勿删除。\n"

## 结构树说明，用于打印到输出面板。
const LAYOUT_DESCRIPTION: Dictionary = {
	"Core": "Pure data layer: AST nodes and parser",
	"Logic": "Interaction layer: drag-and-drop, snapping, undo/redo",
	"Art/Themes": "Art assets: .theme and StyleBox",
	"Art/Palettes": "Art assets: .tres palette resources",
	"Art/Icons": "Art assets: icon resources",
	"Prefabs": "Assembly layer: block template scenes (.tscn)",
}


func _run() -> void:
	print("=== BlockSystem structure bootstrap started ===")
	_ensure_directory(MODULE_ROOT)
	for relative_path: String in LAYOUT:
		_ensure_directory(MODULE_ROOT.path_join(relative_path))

	# 让新建目录立刻出现在 FileSystem 面板中。
	EditorInterface.get_resource_filesystem().scan()

	_print_layout()
	print("=== BlockSystem structure bootstrap finished ===")


## 创建目录（含中间层级）并补齐 .gitkeep；已存在时跳过。
func _ensure_directory(path: String) -> void:
	if DirAccess.dir_exists_absolute(path):
		print("  [EXISTS]  %s/" % path)
	else:
		var error: Error = DirAccess.make_dir_recursive_absolute(path)
		if error != OK:
			push_error("BlockSystem: failed to create directory %s (error %d)" % [path, error])
			return
		print("  [CREATED] %s/" % path)
	_ensure_gitkeep(path)


## 写入隐藏占位文件，使 Git 能跟踪空目录；已存在时不覆盖。
func _ensure_gitkeep(directory: String) -> void:
	var keep_path: String = directory.path_join(".gitkeep")
	if FileAccess.file_exists(keep_path):
		return
	var file: FileAccess = FileAccess.open(keep_path, FileAccess.WRITE)
	if file == null:
		push_warning("BlockSystem: failed to write %s (error %d)" % [keep_path, FileAccess.get_open_error()])
		return
	file.store_string(GITKEEP_CONTENT)
	file.close()


func _print_layout() -> void:
	print("")
	print("res://BlockSystem/")
	print("├── Core/          Pure data layer: AST nodes and parser")
	print("├── Logic/         Interaction layer: drag-and-drop, snapping, undo/redo")
	print("├── Art/           Art assets")
	print("│   ├── Themes/    .theme and StyleBox")
	print("│   ├── Palettes/  .tres palette resources")
	print("│   └── Icons/     icon resources")
	print("└── Prefabs/       Assembly layer: block template scenes (.tscn)")
	print("")
