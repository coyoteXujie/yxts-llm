extends Control
class_name AchievementPanel
## 名录面板：成就 / NPC 图鉴 / 物品图鉴，分段 tab + 分组卡片列表

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const PANEL_SIZE := Vector2(1120, 680)
const TAB_ACH := 0
const TAB_NPC := 1
const TAB_ITEM := 2
const TYPE_LABELS := {
	"combat": "战斗",
	"explore": "探索",
	"character": "角色",
	"quest": "任务",
	"collect": "收集",
	"story": "剧情",
}
const TYPE_ORDER := ["combat", "explore", "character", "quest", "collect", "story"]
const TYPE_ACCENTS := {
	"combat": Color(0.880, 0.380, 0.310),
	"explore": Color(0.565, 0.760, 0.475),
	"character": Color(0.450, 0.640, 0.860),
	"quest": Color(0.520, 0.720, 0.700),
	"collect": Color(0.900, 0.700, 0.300),
	"story": Color(0.960, 0.780, 0.400),
}

var tabs: HBoxContainer
var ach_container: VBoxContainer
var bestiary_npc_container: VBoxContainer
var bestiary_item_container: VBoxContainer
var container: PanelContainer

var _page_host: Control
var _page: int = TAB_ACH
var _tab_buttons: Array[Button] = []
var _group: ButtonGroup = ButtonGroup.new()
var _summary_label: Label
var _content: PanelContainer
var _stack: Control
var _pages: Array[Control] = []

## 成就系统在 main 场景下名为 AchievementSystem（/root/Main/...），
## 通过 SystemManager 取更稳；取不到再退回老路径。
func _ach_system() -> Node:
	var sys: Node = SystemManager.get_system("achievement")
	if sys != null and is_instance_valid(sys):
		return sys
	return get_node_or_null("/root/Main/AchievementSystem")

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	if EventBus.achievement_unlocked.is_connected(_on_achievement_unlocked):
		EventBus.achievement_unlocked.disconnect(_on_achievement_unlocked)
	EventBus.achievement_unlocked.connect(_on_achievement_unlocked)

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.ACHIEVEMENT)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "名录", "成就 · 人物 · 藏品")
	container = shell["panel"] as PanelContainer
	var body: VBoxContainer = shell["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 12)

	_summary_label = PK.dim_label("", 13)
	body.add_child(_summary_label)

	tabs = HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 8)
	body.add_child(tabs)
	_add_tab("成就", TAB_ACH)
	_add_tab("NPC 图鉴", TAB_NPC)
	_add_tab("物品图鉴", TAB_ITEM)

	_content = PK.card(PK.PAPER_2)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_content)

	_stack = Control.new()
	_stack.custom_minimum_size = Vector2(0, 320)
	_stack.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(_stack)

	ach_container = _make_page()
	bestiary_npc_container = _make_page()
	bestiary_item_container = _make_page()
	for box in [ach_container, bestiary_npc_container, bestiary_item_container]:
		var scroll: ScrollContainer = PK.scroll()
		scroll.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_stack.add_child(scroll)
		# 右侧留出滚动条宽度，否则右对齐的数值会被滚动条压住
		var wrap: MarginContainer = MarginContainer.new()
		wrap.add_theme_constant_override("margin_right", 18)
		wrap.add_theme_constant_override("margin_top", 2)
		wrap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		scroll.add_child(wrap)
		wrap.add_child(box)
		_pages.append(scroll)

	_tab_buttons[TAB_ACH].button_pressed = true
	_switch_page(TAB_ACH)

func _add_tab(text_value: String, index: int) -> void:
	var button: Button = PK.tab_button(text_value, Vector2(132, 34))
	button.button_group = _group
	button.button_pressed = false
	button.pressed.connect(func() -> void: _switch_page(index))
	tabs.add_child(button)
	_tab_buttons.append(button)

func _make_page() -> VBoxContainer:
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return box

func _switch_page(index: int) -> void:
	_page = index
	for i in _pages.size():
		(_pages[i] as Control).visible = i == index
	for i in _tab_buttons.size():
		_tab_buttons[i].button_pressed = i == index

func _refresh() -> void:
	_refresh_achievements()
	_refresh_npc_bestiary()
	_refresh_item_bestiary()
	_refresh_summary()
	_switch_page(_page)

func _refresh_summary() -> void:
	var ach_sys: Node = _ach_system()
	if ach_sys == null:
		_summary_label.text = "名录未开"
		return
	var all_ach: Dictionary = ach_sys.get_all_achievements()
	var unlocked: int = 0
	for ach_id in all_ach.keys():
		if ach_sys.is_unlocked(ach_id):
			unlocked += 1
	var npc_names: Array = ach_sys.get_all_npc_names()
	var known: int = GameState.npc_memory.keys().size()
	var collected_list: Array = ach_sys.get("collected_items") as Array
	var collected: int = collected_list.size() if collected_list != null else 0
	var item_names: Array = ach_sys.get_all_item_names()
	_summary_label.text = "成就 %d / %d　·　相识 %d / %d　·　藏品 %d / %d" % [
		unlocked, all_ach.size(), known, npc_names.size(), collected, item_names.size()
	]

func _refresh_achievements() -> void:
	for child in ach_container.get_children():
		child.queue_free()

	var ach_sys: Node = _ach_system()
	if ach_sys == null:
		return

	var all_ach: Dictionary = ach_sys.get_all_achievements()
	for type_id in TYPE_ORDER:
		var entries: Array = []
		for ach_id in all_ach.keys():
			var ach: Dictionary = all_ach[ach_id] as Dictionary
			if str(ach.get("type", "")) != type_id:
				continue
			entries.append({"id": ach_id, "data": ach})
		if entries.is_empty():
			continue

		var unlocked_count: int = 0
		for entry in entries:
			if ach_sys.is_unlocked(str((entry as Dictionary).get("id", ""))):
				unlocked_count += 1

		var section: HBoxContainer = PK.section_header(str(TYPE_LABELS.get(type_id, type_id)), "%d / %d" % [unlocked_count, entries.size()])
		ach_container.add_child(section)

		for entry_variant in entries:
			var entry: Dictionary = entry_variant as Dictionary
			var ach_id: String = str(entry.get("id", ""))
			var ach: Dictionary = entry.get("data", {}) as Dictionary
			ach_container.add_child(_make_achievement_row(ach_sys, ach_id, ach, type_id))
		ach_container.add_child(PK.spacer(false))

func _make_achievement_row(ach_sys: Node, ach_id: String, ach: Dictionary, type_id: String) -> Control:
	var unlocked: bool = ach_sys.is_unlocked(ach_id)
	var prog: int = ach_sys.get_progress(ach_id)
	var needed: int = int(ach.get("count", 1))
	var accent: Color = TYPE_ACCENTS.get(type_id, PK.GOLD)
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 46)
	row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3 if unlocked else PK.PAPER_DIM, accent if unlocked else Color(0, 0, 0, 0)))

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 2)
	margin.add_theme_constant_override("margin_bottom", 2)
	row.add_child(margin)

	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)

	line.add_child(PK.glyph_box("成" if unlocked else "未", accent if unlocked else PK.TEXT_FAINT, 34, 15))

	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 1)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)

	var name_text: String = str(ach.get("name", ach_id))
	var desc: String = str(ach.get("description", ""))
	texts.add_child(PK.label(name_text, 14, PK.GOLD_BRIGHT if unlocked else PK.TEXT))

	var sub_line: HBoxContainer = HBoxContainer.new()
	sub_line.add_theme_constant_override("separation", 8)
	texts.add_child(sub_line)

	var sub: Label = PK.label(desc, 12, PK.TEXT_DIM)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.clip_text = true
	sub.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sub_line.add_child(sub)

	if unlocked:
		sub_line.add_child(PK.chip("已成", accent, 11))
	else:
		var pct: int = mini(int(float(prog) / float(maxi(needed, 1)) * 100.0), 100)
		sub_line.add_child(PK.progress_bar(prog, maxi(needed, 1), accent, 110, 5))
		sub_line.add_child(PK.label("%d / %d　%d%%" % [prog, needed, pct], 11, PK.TEXT_FAINT))
	return row

func _refresh_npc_bestiary() -> void:
	for child in bestiary_npc_container.get_children():
		child.queue_free()

	var ach_sys: Node = _ach_system()
	if ach_sys == null:
		return

	var npc_names: Array = ach_sys.get_all_npc_names()
	var known_npcs: Array = GameState.npc_memory.keys()

	bestiary_npc_container.add_child(PK.section_header("江湖人物", "已结识 %d / %d" % [known_npcs.size(), npc_names.size()]))
	if npc_names.is_empty():
		bestiary_npc_container.add_child(PK.empty_state("侠", "尚未与江湖人打过交道", "多走走，多搭话，人物自会添进名录"))
		return

	for nname_variant in npc_names:
		var nname: String = str(nname_variant)
		var met: bool = known_npcs.has(nname)
		var row: PanelContainer = PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 46)
		row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3 if met else PK.PAPER_DIM, Color(0, 0, 0, 0)))
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 10)
		row.add_child(margin)
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		margin.add_child(line)
		line.add_child(PK.glyph_box("侠" if met else "?", PK.OK if met else PK.TEXT_FAINT, 30, 14))
		var name_label: Label = PK.label(nname if met else "？？？", 14, PK.TEXT if met else PK.TEXT_FAINT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		var relation: String = GameState.get_npc_relation_label(nname) if met else ""
		if met and not relation.is_empty():
			line.add_child(PK.chip(relation, PK.GOLD_SOFT, 11))
		bestiary_npc_container.add_child(row)

func _refresh_item_bestiary() -> void:
	for child in bestiary_item_container.get_children():
		child.queue_free()

	var ach_sys: Node = _ach_system()
	if ach_sys == null:
		return

	var item_names: Array = ach_sys.get_all_item_names()
	var collected: Array = ach_sys.get("collected_items") as Array
	if collected == null:
		collected = []

	bestiary_item_container.add_child(PK.section_header("藏品", "已收 %d / %d" % [collected.size(), item_names.size()]))
	if item_names.is_empty():
		bestiary_item_container.add_child(PK.empty_state("匣", "藏品册还没翻开", "买过、捡过、用过的东西都会记在这里"))
		return

	for iname_variant in item_names:
		var iname: String = str(iname_variant)
		var has: bool = collected.has(iname)
		var row: PanelContainer = PanelContainer.new()
		row.custom_minimum_size = Vector2(0, 46)
		row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3 if has else PK.PAPER_DIM, Color(0, 0, 0, 0)))
		var margin: MarginContainer = MarginContainer.new()
		margin.add_theme_constant_override("margin_left", 8)
		margin.add_theme_constant_override("margin_right", 10)
		row.add_child(margin)
		var line: HBoxContainer = HBoxContainer.new()
		line.add_theme_constant_override("separation", 10)
		margin.add_child(line)
		line.add_child(PK.glyph_box("物" if has else "?", PK.WARN if has else PK.TEXT_FAINT, 30, 14))
		var name_label: Label = PK.label(iname if has else "？？？", 14, PK.TEXT if has else PK.TEXT_FAINT)
		name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		line.add_child(name_label)
		if has:
			line.add_child(PK.chip("已收", PK.WARN, 11))
		bestiary_item_container.add_child(row)

func _on_achievement_unlocked(_id: String, _name: String) -> void:
	if visible:
		_refresh()
