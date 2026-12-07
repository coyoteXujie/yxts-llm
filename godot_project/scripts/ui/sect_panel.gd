extends Control
class_name SectPanel
## 门派面板：左「山门」信息卡 + 右「门派任务 / 功法 / 兑换」分段页

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const PANEL_SIZE := Vector2(1120, 680)
const TAB_MISSION := 0
const TAB_SKILL := 1
const TAB_SHOP := 2

var tabs: HBoxContainer
var container: PanelContainer

var _page_stack: Control
var _pages: Array[Control] = []
var _tab_buttons: Array[Button] = []
var _group: ButtonGroup = ButtonGroup.new()
var _page: int = TAB_MISSION

var _sect_name: Label
var _sect_meta: Label
var _sect_desc: Label
var _sect_level: Control
var _sect_contrib: Control
var _skill_chips: HFlowContainer
var _empty_root: Control
var _main_root: Control

var _mission_container: VBoxContainer
var _skill_container: VBoxContainer
var _shop_container: VBoxContainer

var _accept_btn: Button
var _learn_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	if EventBus.sect_changed.is_connected(_on_sect_changed):
		EventBus.sect_changed.disconnect(_on_sect_changed)
	EventBus.sect_changed.connect(_on_sect_changed)
	if EventBus.sect_contribution_changed.is_connected(_on_contribution_changed):
		EventBus.sect_contribution_changed.disconnect(_on_contribution_changed)
	EventBus.sect_contribution_changed.connect(_on_contribution_changed)
	var ss: Node = _sect_system()
	if ss != null and ss.has_signal("sect_missions_changed") and not ss.is_connected("sect_missions_changed", Callable(self, "_refresh")):
		ss.connect("sect_missions_changed", Callable(self, "_refresh"))

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.SECT)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

## 门派系统挂在 main 场景下（/root/Main/SectSystem），走 SystemManager 更稳
func _sect_system() -> Node:
	var sys: Node = SystemManager.get_system("sect")
	if sys != null and is_instance_valid(sys):
		return sys
	return get_node_or_null("/root/Main/SectSystem")

func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "山门", "门派 · 贡献 · 功法")
	container = shell["panel"] as PanelContainer
	var body: VBoxContainer = shell["body"] as VBoxContainer

	var empty_scroll: ScrollContainer = PK.scroll()
	empty_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(empty_scroll)
	_empty_root = VBoxContainer.new()
	_empty_root.add_theme_constant_override("separation", 8)
	_empty_root.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_empty_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	empty_scroll.add_child(_empty_root)

	_main_root = HBoxContainer.new()
	_main_root.add_theme_constant_override("separation", 14)
	_main_root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_main_root)
	_main_root.add_child(_build_sect_card())
	_main_root.add_child(_build_pages())

	_build_empty_page()

func _build_sect_card() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_2)
	card.custom_minimum_size = Vector2(380, 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)
	head.add_child(PK.glyph_box("门", PK.GOLD_BRIGHT, 46, 20))

	var head_text: VBoxContainer = VBoxContainer.new()
	head_text.add_theme_constant_override("separation", 3)
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_text)
	_sect_name = PK.label("—", 21, PK.GOLD_BRIGHT)
	head_text.add_child(_sect_name)
	_sect_meta = PK.dim_label("", 12)
	head_text.add_child(_sect_meta)

	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	box.add_child(chips)
	_sect_level = PK.chip("门派等级 1", PK.GOLD, 12)
	chips.add_child(_sect_level)
	_sect_contrib = PK.chip("贡献 0", PK.WARN, 12)
	chips.add_child(_sect_contrib)
	chips.add_child(PK.spacer(true))

	box.add_child(PK.divider())
	_sect_desc = PK.label("", 13, PK.TEXT_DIM)
	_sect_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_sect_desc)

	box.add_child(PK.section_header("已解锁功法", ""))
	_skill_chips = HFlowContainer.new()
	_skill_chips.add_theme_constant_override("h_separation", 6)
	_skill_chips.add_theme_constant_override("v_separation", 6)
	box.add_child(_skill_chips)
	box.add_child(PK.spacer(true))
	return card

func _build_pages() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_DIM)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	box.add_child(tabs)
	_add_tab("门派任务", TAB_MISSION)
	_add_tab("功法", TAB_SKILL)
	_add_tab("贡献兑换", TAB_SHOP)

	_page_stack = Control.new()
	_page_stack.custom_minimum_size = Vector2(0, 320)
	_page_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	box.add_child(_page_stack)

	_mission_container = _add_page(TAB_MISSION)
	_skill_container = _add_page(TAB_SKILL)
	_shop_container = _add_page(TAB_SHOP)

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)
	_accept_btn = Button.new()
	_accept_btn.text = "接下第一桩任务"
	_accept_btn.custom_minimum_size = Vector2(0, 40)
	_accept_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_accept_btn)
	_accept_btn.pressed.connect(_accept_mission)
	actions.add_child(_accept_btn)

	_learn_btn = Button.new()
	_learn_btn.text = "兑换第一门功法"
	_learn_btn.custom_minimum_size = Vector2(0, 40)
	_learn_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_learn_btn)
	_learn_btn.pressed.connect(_unlock_skill)
	actions.add_child(_learn_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "出山"
	close_btn.custom_minimum_size = Vector2(120, 40)
	UI_ART.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	actions.add_child(close_btn)

	_tab_buttons[TAB_MISSION].button_pressed = true
	_switch_page(TAB_MISSION)
	return card

func _add_tab(text_value: String, index: int) -> void:
	var button: Button = PK.tab_button(text_value, Vector2(126, 34))
	button.button_group = _group
	button.button_pressed = false
	button.pressed.connect(func() -> void: _switch_page(index))
	tabs.add_child(button)
	_tab_buttons.append(button)

func _add_page(index: int) -> VBoxContainer:
	var scroll: ScrollContainer = PK.scroll()
	scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_page_stack.add_child(scroll)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(box)
	_pages.append(scroll)
	index = index
	return box

func _switch_page(index: int) -> void:
	_page = index
	for i in _pages.size():
		(_pages[i] as Control).visible = i == index
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index
	_accept_btn.visible = index == TAB_MISSION
	_learn_btn.visible = index == TAB_SKILL

func _build_empty_page() -> void:
	var ss: Node = _sect_system()
	_empty_root.add_child(PK.empty_state("门", "尚无门墙，江湖独行", "按 U 键可查看各派门规与入门条件"))
	var list: VBoxContainer = VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	_empty_root.add_child(list)
	if ss == null:
		return
	var all_sects: Dictionary = ss.get_all_sects()
	list.add_child(PK.section_header("可投之门", "%d 处" % all_sects.size()))
	for sid in all_sects.keys():
		var sdata: Dictionary = all_sects[sid] as Dictionary
		var row: PanelContainer = PK.accent_card(PK.PAPER_2, PK.GOLD_SOFT)
		var box: VBoxContainer = VBoxContainer.new()
		box.add_theme_constant_override("separation", 3)
		row.add_child(box)
		box.add_child(PK.label(str(sdata.get("name", sid)), 16, PK.TEXT))
		var desc: Label = PK.label(str(sdata.get("description", "")), 12, PK.TEXT_DIM)
		desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		box.add_child(desc)
		list.add_child(row)

func _refresh() -> void:
	var ss: Node = _sect_system()
	if ss == null:
		return
	var joined: bool = bool(ss.has_sect())
	_main_root.visible = joined
	_empty_root.visible = not joined
	if not joined:
		for child in _empty_root.get_children():
			child.queue_free()
		_build_empty_page()
		return

	var sect: Dictionary = ss.get("current_sect_data") as Dictionary
	if sect == null:
		sect = {}
	_sect_name.text = str(sect.get("name", "门派"))
	_sect_desc.text = str(sect.get("description", ""))
	var level: int = int(ss.get("level"))
	var contribution: int = int(ss.get("contribution"))
	_sect_meta.text = "第 %d 代门人 · 山门内外皆有照应" % (level + 1)
	_set_chip_text(_sect_level, "门派等级 %d" % level, PK.GOLD)
	_set_chip_text(_sect_contrib, "贡献 %d" % contribution, PK.WARN)

	for child in _skill_chips.get_children():
		child.queue_free()
	var unlocked: Array = ss.get("unlocked_skills") as Array
	if unlocked == null or unlocked.is_empty():
		_skill_chips.add_child(PK.dim_label("尚未习得本门功法", 12))
	else:
		for us in unlocked:
			var sname: String = GameData.get_skill_name(str(us))
			_skill_chips.add_child(PK.chip(sname, PK.GOLD_SOFT, 11))

	_refresh_missions(ss)
	_refresh_skills(ss)
	_refresh_shop(ss)

func _refresh_missions(ss: Node) -> void:
	for child in _mission_container.get_children():
		child.queue_free()

	var active: Array = ss.get("active_missions") as Array
	if active == null:
		active = []
	_mission_container.add_child(PK.section_header("进行中", "%d 桩" % active.size()))
	if active.is_empty():
		_mission_container.add_child(PK.dim_label("手上没有门派差事。", 12))
	else:
		for am_variant in active:
			var am: Dictionary = am_variant as Dictionary
			_mission_container.add_child(_make_mission_row(str(am.get("title", "")), int(am.get("progress", 0)), int(am.get("count", 1)), true))

	var avail: Array = ss.get_missions() if ss.has_method("get_missions") else []
	_mission_container.add_child(PK.section_header("可接取", "%d 桩" % avail.size()))
	if avail.is_empty():
		_mission_container.add_child(PK.dim_label("门中暂无新的差事，改日再来。", 12))
	else:
		for am_variant in avail:
			var am: Dictionary = am_variant as Dictionary
			var reward: int = int(am.get("reward_contribution", 0))
			_mission_container.add_child(_make_mission_row(str(am.get("title", "")), 0, 0, false, reward))

func _make_mission_row(title: String, progress: int, count: int, active: bool, reward: int = 0) -> Control:
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 50)
	row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, PK.SIDE if active else Color(0, 0, 0, 0)))
	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 10)
	margin.add_theme_constant_override("margin_right", 10)
	row.add_child(margin)
	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)
	line.add_child(PK.glyph_box("差" if active else "帖", PK.SIDE if active else PK.GOLD_SOFT, 30, 13))
	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 3)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)
	texts.add_child(PK.label(title, 14, PK.TEXT))
	if active:
		var sub_line: HBoxContainer = HBoxContainer.new()
		sub_line.add_theme_constant_override("separation", 8)
		texts.add_child(sub_line)
		var sub: Label = PK.label("已经手 %d / %d" % [progress, count], 12, PK.TEXT_DIM)
		sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sub_line.add_child(sub)
		sub_line.add_child(PK.progress_bar(progress, maxi(count, 1), PK.SIDE, 110, 5))
	else:
		texts.add_child(PK.label("完成后贡献 +%d" % reward, 12, PK.TEXT_FAINT))
	return row

func _refresh_skills(ss: Node) -> void:
	for child in _skill_container.get_children():
		child.queue_free()
	var avail_skills: Array = ss.get_available_skills() if ss.has_method("get_available_skills") else []
	var contribution: int = int(ss.get("contribution"))
	_skill_container.add_child(PK.section_header("可兑换功法", "%d 门" % avail_skills.size()))
	if avail_skills.is_empty():
		_skill_container.add_child(PK.dim_label("本门功法已尽数习得。", 12))
		return
	for info_variant in avail_skills:
		var info: Dictionary = info_variant as Dictionary
		var sid: String = str(info.get("skill_id", ""))
		var sname: String = GameData.get_skill_name(sid)
		if sname.is_empty():
			sname = sid
		var needed: int = int(info.get("needed_contribution", 0))
		var row: PanelContainer = PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 50)
		row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		row.add_child(margin)
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		margin.add_child(line)
		line.add_child(PK.glyph_box("功", PK.MP, 30, 13))
		var texts: VBoxContainer = VBoxContainer.new()
		texts.add_theme_constant_override("separation", 3)
		texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(texts)
		texts.add_child(PK.label(sname, 14, PK.TEXT))
		texts.add_child(PK.label("需贡献 %d" % needed, 12, PK.TEXT_FAINT))
		var enough: bool = contribution >= needed
		line.add_child(PK.chip("可兑换" if enough else "贡献不足", PK.OK if enough else PK.TEXT_FAINT, 11))
		_skill_container.add_child(row)

func _refresh_shop(ss: Node) -> void:
	for child in _shop_container.get_children():
		child.queue_free()
	var items: Dictionary = ss.get_contribution_items() if ss.has_method("get_contribution_items") else {}
	var contribution: int = int(ss.get("contribution"))
	_shop_container.add_child(PK.section_header("贡献兑换", "现有 %d" % contribution))
	if items == null or items.is_empty():
		_shop_container.add_child(PK.dim_label("门中库房暂未开列。", 12))
		return
	for item_id in items.keys():
		var cost: int = int(items[item_id])
		var item_data: Dictionary = GameData.get_item(str(item_id)) as Dictionary
		var item_name: String = str(item_data.get("name", item_id))
		var row: PanelContainer = PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 50)
		row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 10)
		margin.add_theme_constant_override("margin_right", 10)
		row.add_child(margin)
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		margin.add_child(line)
		line.add_child(PK.item_icon_box(str(item_id), item_data, 34))
		var name_label: Label = PK.label(item_name, 14, PK.TEXT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		var enough: bool = contribution >= cost
		line.add_child(PK.label("%d 贡献" % cost, 13, PK.OK if enough else PK.BAD))
		_shop_container.add_child(row)

func _set_chip_text(chip: Control, text_value: String, color: Color) -> void:
	if chip == null:
		return
	for child in chip.get_children():
		if child is Label:
			(child as Label).text = text_value
			(child as Label).add_theme_color_override("font_color", color)

func _on_sect_changed(_sect_id: String, _name: String) -> void:
	_refresh()

func _on_contribution_changed(_c: int) -> void:
	_refresh()

func _accept_mission() -> void:
	var ss: Node = _sect_system()
	if ss == null:
		return
	var avail: Array = ss.get_missions()
	if avail.is_empty():
		EventBus.emit_toast("没有可接取的任务")
		return
	var mid: String = str((avail[0] as Dictionary).get("id", ""))
	ss.accept_mission(mid)
	_refresh()

func _unlock_skill() -> void:
	var ss: Node = _sect_system()
	if ss == null:
		return
	var avail: Array = ss.get_available_skills()
	if avail.is_empty():
		EventBus.emit_toast("没有可兑换的功法")
		return
	var sid: String = str((avail[0] as Dictionary).get("skill_id", ""))
	ss.unlock_skill(sid)
	_refresh()

func _show_contribution_items() -> void:
	var ss: Node = _sect_system()
	if ss == null or not ss.has_sect():
		return
	_switch_page(TAB_SHOP)
