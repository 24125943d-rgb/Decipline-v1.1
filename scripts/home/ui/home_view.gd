class_name HomeView
extends Control

static func _program_lib() -> GDScript:
	return load("res://scripts/program_library.gd") as GDScript
## 家园场景视图（表现层）。只读取 HomeModule 的数据并调用其业务接口，不自行解释规则。
## 可独立 F6 运行：自动加载 res://data/home 定义并读写 user://home_state.json。
##
## 对外信号：
##   departure_requested(run_id, members)  玩家点击“出征”且快照构建成功
##   notice(text, ok)                       任意操作的结果提示

signal departure_requested(run_id: int, members: Array)
signal notice(text: String, ok: bool)

var module: HomeModule

var _res_box: HBoxContainer
var _status: Label
var _tabs: TabContainer
var _production_box: VBoxContainer
var _roster_box: VBoxContainer
var _items_box: VBoxContainer
var _team_label: Label
var _depart_btn: Button

const CODE_TEXT := {
	&"OK": "Success",
	&"UNKNOWN_DEFINITION": "Unknown definition ID",
	&"UNKNOWN_CHARACTER": "Character instance does not exist",
	&"INSUFFICIENT_RESOURCES": "Insufficient resources",
	&"FACILITY_LEVEL_TOO_LOW": "Facility level too low",
	&"ROSTER_FULL": "Character roster is full",
	&"INVENTORY_FULL": "Storage is full",
	&"MAX_LEVEL": "Already at maximum level",
	&"INVALID_INPUT": "Invalid parameters",
	&"DUPLICATE_SETTLEMENT": "Settlement has already been applied",
	&"CHARACTER_UNAVAILABLE": "Character unavailable (deceased)",
	&"NOT_INJURED": "Character is not injured",
	&"SAVE_FAILED": "Save failed",
	&"LOAD_FAILED": "Load failed",
	&"EMPTY_TEAM": "Please assign at least one character to the squad",
}


func _exit_tree() -> void:
	if module != null and module.state_changed.is_connected(_refresh):
		module.state_changed.disconnect(_refresh)
	module = null


func _ready() -> void:
	if module == null:
		module = HomeModule.create_default()
	if not module.state_changed.is_connected(_refresh):
		module.state_changed.connect(_refresh)
	_build_ui()
	_refresh()
	var rep: HomeResult = module.load_report
	if rep != null and rep.ok:
		_set_status("New save created. Welcome home." if bool(rep.data.get("fresh", false)) else "Save loaded.", true)
	elif rep != null:
		_set_status("Save corrupted; started fresh (original file preserved): %s" % rep.message, false)


# ====================================================================== 构建

func _build_ui() -> void:
	# 底层底色 ColorRect #0a0b19
	var bg := ColorRect.new()
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bg.color = Color(0.0392, 0.0431, 0.0980) # #0a0b19
	add_child(bg)

	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 24)
	margin.add_theme_constant_override("margin_right", 24)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	add_child(margin)

	var root := VBoxContainer.new()
	root.add_theme_constant_override("separation", 10)
	margin.add_child(root)

	# ---- 顶栏 ----
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	root.add_child(header)
	header.add_child(_label("🏠 Home Base", "Title"))
	_res_box = HBoxContainer.new()
	_res_box.add_theme_constant_override("separation", 16)
	_res_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(_res_box)
	header.add_child(_button("Save", _on_save))
	header.add_child(_button("Simulate Settlement", _on_simulate_settlement))
	header.add_child(_button("Reset Save", _on_reset))

	root.add_child(_hsep())

	_status = _label("")
	root.add_child(_status)

	# ---- 页签 ----
	var tab_bar := HBoxContainer.new()
	tab_bar.add_theme_constant_override("separation", 10)
	root.add_child(tab_bar)
	tab_bar.add_child(_button("🏭 Production", _select_tab.bind(0)))
	tab_bar.add_child(_button("🐭 Roster", _select_tab.bind(1)))
	tab_bar.add_child(_button("📦 Storage", _select_tab.bind(2)))

	_tabs = TabContainer.new()
	_tabs.tabs_visible = false
	_tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(_tabs)
	_production_box = _page(_tabs, "Production")
	_roster_box = _page(_tabs, "Roster")
	_items_box = _page(_tabs, "Storage")

	root.add_child(_hsep())

	# ---- 底栏 ----
	var footer := HBoxContainer.new()
	footer.add_theme_constant_override("separation", 16)
	root.add_child(footer)
	_team_label = _label("")
	_team_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	footer.add_child(_team_label)
	var block_lab_btn := _button("🧩 Edit Block Program", _on_open_block_lab)
	block_lab_btn.custom_minimum_size = Vector2(180, 44)
	footer.add_child(block_lab_btn)
	_depart_btn = _button("⚔ Depart", _on_departure)
	_depart_btn.custom_minimum_size = Vector2(160, 44)
	footer.add_child(_depart_btn)

	var menu_btn = _button("Main Menu", _on_back_to_mainmenu)
	menu_btn.custom_minimum_size = Vector2(160, 44)
	footer.add_child(menu_btn)


func _select_tab(idx: int) -> void:
	if _tabs != null:
		_tabs.current_tab = idx


func _page(tabs: TabContainer, title: String) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.name = title
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(scroll)
	var box := VBoxContainer.new()
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 10)
	scroll.add_child(box)
	return box


func _clear(box: Node) -> void:
	for c in box.get_children():
		box.remove_child(c)
		c.queue_free()


# ✅ 修复这里：改用 theme_type_variation
func _label(text: String, variation: String = "") -> Label:
	var l := Label.new()
	l.text = text
	if variation != "":
		l.theme_type_variation = variation
	return l


func _button(text: String, callback: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(callback)
	return b


func _hsep() -> HSeparator:
	return HSeparator.new()


func _cost_text(cost: Dictionary) -> String:
	var parts := PackedStringArray()
	var res_names: Array = cost.keys()
	res_names.sort()
	for rid in res_names:
		parts.append("%s x%d" % [_resource_name(str(rid)), int(cost[rid])])
	return ", ".join(parts) if not parts.is_empty() else "Free"


func _resource_name(rid: String) -> String:
	var def := module.registry.get_resource_def(StringName(rid))
	if def == null:
		return rid
	return "%s%s" % [def.icon, def.display_name]


# ====================================================================== 刷新

func _refresh() -> void:
	if module == null or module.state == null:
		return
	var state := module.state
	_clear(_res_box)
	var ids: Array = state.resources.keys()
	ids.sort()
	for rid in ids:
		var def := module.registry.get_resource_def(StringName(str(rid)))
		_res_box.add_child(_label("%s%s  %d" % [def.icon if def else "", def.display_name if def else str(rid), int(state.resources[rid])]))
	_refresh_production()
	_refresh_roster()
	_refresh_items()
	_refresh_team()


func _refresh_production() -> void:
	_clear(_production_box)
	var facilities: Array = []
	facilities.append_array(module.registry.list_facilities_of_kind(&"character"))
	facilities.append_array(module.registry.list_facilities_of_kind(&"item"))
	facilities.append_array(module.registry.list_facilities_of_kind(&"storage"))
	for f in facilities:
		_production_box.add_child(_facility_card(f))


func _facility_card(f: FacilityDefinition) -> Control:
	var state := module.state
	var level := state.get_facility_level(f.id)
	var panel := PanelContainer.new()
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 6)
	panel.add_child(box)

	var title := HBoxContainer.new()
	title.add_theme_constant_override("separation", 10)
	box.add_child(title)
	title.add_child(_label("%s %s  Lv.%d / %d" % [f.icon, f.display_name, level, f.max_level]))
	if f.kind == &"character":
		title.add_child(_label("Owned: %d / %d" % [state.characters.size(), f.get_capacity(level)]))
	elif f.kind == &"storage":
		title.add_child(_label("Stacks: %d / %d" % [state.items.size(), f.get_capacity(level)]))
	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.add_child(spacer)

	if level < f.max_level:
		var cost := f.get_upgrade_cost(level)
		var up := _button("Upgrade (%s)" % _cost_text(cost), _on_upgrade.bind(f.id))
		var check := module.production.check_upgrade_facility(state, module.registry, f.id)
		if not check.ok:
			up.disabled = true
			up.tooltip_text = _describe(check)
		title.add_child(up)
	else:
		title.add_child(_label("MAX LEVEL"))

	box.add_child(_label(f.description))

	var products := HBoxContainer.new()
	products.add_theme_constant_override("separation", 8)
	box.add_child(products)
	if f.product_ids.is_empty():
		products.add_child(_label("(Provides capacity only; produces no items)"))
	for pid in f.product_ids:
		var cdef := module.registry.get_character(StringName(pid))
		var idef := module.registry.get_item(StringName(pid))
		if cdef != null:
			products.add_child(_product_button(cdef.icon + cdef.display_name, cdef.description, cdef.production_cost, _on_produce_character.bind(cdef.id)))
		elif idef != null:
			products.add_child(_product_button(idef.icon + idef.display_name, idef.description, idef.production_cost, _on_produce_item.bind(idef.id)))
	return panel


func _product_button(title: String, desc: String, cost: Dictionary, callback: Callable) -> Button:
	var b := _button("%s  [%s]" % [title, _cost_text(cost)], callback)
	b.tooltip_text = desc
	b.custom_minimum_size = Vector2(0, 36)
	return b


func _refresh_roster() -> void:
	_clear(_roster_box)
	var state := module.state
	_roster_box.add_child(_label("Owned %d / %d Characters (Status: Ready / Injured / Deceased; 'Assign' adds to squad)" % [
		state.characters.size(), module.production.get_roster_capacity(state, module.registry)]))
	if state.characters.is_empty():
		_roster_box.add_child(_label("No characters yet. Go to 'Production' and hatch one at the Nest."))
	var status_text := {OwnedCharacter.Status.READY: "Ready", OwnedCharacter.Status.INJURED: "Injured", OwnedCharacter.Status.DEAD: "Deceased"}
	for c in state.characters:
		var def := module.registry.get_character(c.definition_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_roster_box.add_child(row)
		var name_text := "%s %s  Lv.%d  HP %d" % [def.icon if def else "", def.display_name if def else String(c.definition_id), c.level, def.max_hp if def else 0]
		row.add_child(_label(name_text))
		var st := _label(status_text.get(c.status, "?"))
		if c.status == OwnedCharacter.Status.DEAD:
			st.modulate = Color(0.9, 0.3, 0.3)
		elif c.status == OwnedCharacter.Status.INJURED:
			st.modulate = Color(0.95, 0.7, 0.2)
		row.add_child(st)
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
		var prog_btn := _button("Program: %s" % str(_program_lib().call("slot_label", c.program_id)), _on_cycle_program.bind(c.instance_id))
		prog_btn.tooltip_text = "Click to cycle which saved block program slot this unit runs in battle"
		row.add_child(prog_btn)
		if c.status == OwnedCharacter.Status.DEAD:
			row.add_child(_label("Cannot Depart"))
			continue
		var locked_text := "Remove from Squad" if c.locked else "Assign to Squad"
		var lock_btn := _button(locked_text, _on_toggle_lock.bind(c.instance_id))
		lock_btn.disabled = c.status == OwnedCharacter.Status.INJURED and not c.locked
		if lock_btn.disabled:
			lock_btn.tooltip_text = "Injured characters must be healed first"
		row.add_child(lock_btn)
		if c.status == OwnedCharacter.Status.INJURED:
			var heal := _button("Heal (%s)" % _cost_text(module.rules.heal_cost), _on_heal.bind(c.instance_id))
			row.add_child(heal)


func _refresh_items() -> void:
	_clear(_items_box)
	var state := module.state
	_items_box.add_child(_label("Stacks %d / %d" % [state.items.size(), module.inventory.get_item_capacity(state)]))
	if state.items.is_empty():
		_items_box.add_child(_label("Storage is empty."))
	for s in state.items:
		var def := module.registry.get_item(s.definition_id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		_items_box.add_child(row)
		row.add_child(_label("%s %s  x%d" % [def.icon if def else "", def.display_name if def else String(s.definition_id), s.amount]))
		var spacer := Control.new()
		spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(spacer)
		if def != null:
			row.add_child(_label("%s  %s" % [String(def.category), def.description]))


func _refresh_team() -> void:
	var team := module.inventory.get_team(module.state)
	var names := PackedStringArray()
	for c in team:
		var def := module.registry.get_character(c.definition_id)
		names.append(def.display_name if def else String(c.definition_id))
	_team_label.text = "Expedition Squad (%d/%d): %s" % [team.size(), module.rules.max_team_size, ", ".join(names) if not names.is_empty() else "None Assigned"]
	_depart_btn.disabled = team.is_empty()


# ====================================================================== 事件

func _on_produce_character(def_id: StringName) -> void:
	var res := module.production.produce_character(module.state, module.registry, def_id)
	if res.ok:
		module.save()
	_report(res)


func _on_produce_item(def_id: StringName) -> void:
	var res := module.production.produce_item(module.state, module.registry, def_id, 1)
	if res.ok:
		module.save()
	_report(res)


func _on_upgrade(facility_id: StringName) -> void:
	var res := module.production.upgrade_facility(module.state, module.registry, facility_id)
	if res.ok:
		module.save()
	_report(res)


func _on_toggle_lock(instance_id: String) -> void:
	var c := module.state.find_character(instance_id)
	if c == null:
		return
	var res := module.inventory.set_character_locked(module.state, instance_id, not c.locked)
	if res.ok:
		module.save()
	_report(res)


func _on_cycle_program(instance_id: String) -> void:
	var c := module.state.find_character(instance_id)
	if c == null:
		return
	var lib: GDScript = _program_lib()
	c.program_id = str(lib.call("next_slot_id", c.program_id))
	module.state.notify_changed()
	module.save()
	_set_status("Assigned %s to character %s." % [str(lib.call("slot_label", c.program_id)), c.instance_id], true)


func _on_heal(instance_id: String) -> void:
	var res := module.inventory.heal_character(module.state, instance_id)
	if res.ok:
		module.save()
	_report(res)


func _on_departure() -> void:
	var r := module.depart()
	if not r.ok:
		_report(r)
		return
	notice.emit("Departing! run_id=%d, squad size=%d." % [int(r.data.get("run_id", 0)), (r.data.get("members", []) as Array).size()], true)
	departure_requested.emit(int(r.data.get("run_id", 0)), r.data.get("members", []))
	_set_status("Departure snapshot saved. Switching to adventure map...", true)
	# 【11.30】：不再发信号，直接调用切换函数
	_on_departure_requested(int(r.data.get("run_id", 0)), r.data.get("members", []))


func _on_save() -> void:
	_report(module.save())


func _on_reset() -> void:
	_report(module.reset())
	_set_status("Save reset to initial state.", true)


## 开发用：模拟一次胜利结算，验证 D → C 的结算链路。
func _on_simulate_settlement() -> void:
	var sid := SettlementBuilder.new_id(module.state.run_counter + 1)
	var s := SettlementBuilder.make(sid, "victory", {"gold": 30, "herb": 5}, [{"id": "bandage", "amount": 1}], [], [], "simulated")
	var r := module.return_from_run(s)
	_report(r)
	if r.ok:
		_set_status("Simulated settlement applied: Gold +30, Herb +5, Bandage +1; squad released.", true)


# 新增：返回主菜单
func _on_back_to_mainmenu() -> void:
	get_tree().change_scene_to_file("res://scenes/app/MainMenu.tscn")


# ====================================================================== 辅助

func _report(r: HomeResult) -> void:
	_set_status(_describe(r), r.ok)
	notice.emit(_describe(r), r.ok)


func _describe(r: HomeResult) -> String:
	if r.ok:
		return r.message if not r.message.is_empty() else String(CODE_TEXT.get(r.code, "Success"))
	var base := String(CODE_TEXT.get(r.code, String(r.code)))
	if r.code == HomeCodes.INSUFFICIENT_RESOURCES and r.data.has("missing"):
		var parts := PackedStringArray()
		for rid in r.data["missing"]:
			parts.append("%s missing %d" % [_resource_name(str(rid)), int(r.data["missing"][rid])])
		return "%s: %s" % [base, ", ".join(parts)]
	if not r.message.is_empty():
		return "%s (%s)" % [base, r.message]
	return base


func _set_status(text: String, ok: bool) -> void:
	_status.text = text
	_status.modulate = Color(0.6, 0.9, 0.6) if ok else Color(0.95, 0.6, 0.5)

# 11.30
func _on_departure_requested(run_id: int, members: Array) -> void:
	print("[E Layer] Departure requested, switching to adventure scene...")
	
	# 1. 加载你在 app 文件夹下新建的占位场景
	var placeholder = load("res://scenes/app/PlaceholderRun.tscn").instantiate()
	
	# 2. 把刚才生成的 run_id、队伍 members 和当前的 module 传给它
	placeholder.setup(run_id, members, module)
	
	# 3. 切换到占位场景（仅当 HomeView 是当前主场景时才卸载 current_scene，避免单测环境下误删测试运行器）
	get_tree().root.add_child(placeholder)
	if get_tree().current_scene == self:
		get_tree().current_scene.queue_free()
		get_tree().current_scene = placeholder


## Home shortcut: open the block-program editor.
func _on_open_block_lab() -> void:
	get_tree().change_scene_to_file("res://scenes/block_lab.tscn")
