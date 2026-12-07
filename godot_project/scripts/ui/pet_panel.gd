extends Control
class_name PetPanel
## 灵宠面板：左「名册」可选列表 + 右「详情」属性、经验、技能与操作

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const PANEL_SIZE := Vector2(1120, 660)

var tabs: Control
var roster_container: VBoxContainer
var container: PanelContainer
var current_detail_pet: String = ""
var detail_label: Label

var _rows: Array[PanelContainer] = []
var _detail_name: Label
var _detail_state: Control
var _chips_row: Control
var _detail_rarity: Control
var _detail_desc: Label
var _level_label: Label
var _exp_row: HBoxContainer
var _stats_label: Label
var _skills_container: VBoxContainer
var _detail_card: Control
var _empty_detail: Control
var _feed_btn: Button
var _toggle_btn: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	if EventBus.pet_roster_changed.is_connected(_refresh):
		EventBus.pet_roster_changed.disconnect(_refresh)
	EventBus.pet_roster_changed.connect(_refresh)
	EventBus.pet_added.connect(_on_pet_changed)
	EventBus.pet_removed.connect(_on_pet_changed)

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.PET)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

## 灵宠系统挂在 main 场景下（/root/Main/PetSystem），走 SystemManager 更稳
func _pet_system() -> Node:
	var sys: Node = SystemManager.get_system("pet")
	if sys != null and is_instance_valid(sys):
		return sys
	return get_node_or_null("/root/Main/PetSystem")

func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "灵宠", "随行 · 喂养 · 出战")
	container = shell["panel"] as PanelContainer
	var body: VBoxContainer = shell["body"] as VBoxContainer

	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)

	columns.add_child(_build_roster())
	columns.add_child(_build_detail())

func _build_roster() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_2)
	card.custom_minimum_size = Vector2(430, 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(PK.section_header("灵宠名册", "点选查看"))

	roster_container = VBoxContainer.new()
	roster_container.add_theme_constant_override("separation", 6)
	roster_container.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll: ScrollContainer = PK.scroll()
	scroll.add_child(roster_container)
	box.add_child(scroll)
	return card

func _build_detail() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_DIM)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_detail_card = card
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 10)
	box.add_child(head)

	var head_text: VBoxContainer = VBoxContainer.new()
	head_text.add_theme_constant_override("separation", 3)
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_text)
	_detail_name = PK.label("—", 20, PK.GOLD_BRIGHT)
	head_text.add_child(_detail_name)

	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 6)
	head_text.add_child(chips)
	_chips_row = chips
	_detail_rarity = PK.chip("普通", PK.GOLD_SOFT, 11)
	chips.add_child(_detail_rarity)
	_detail_state = PK.chip("休整", PK.TEXT_DIM, 11)
	chips.add_child(_detail_state)

	_level_label = PK.label("", 13, PK.TEXT_DIM)
	_level_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	head.add_child(_level_label)

	box.add_child(PK.divider())

	_detail_desc = PK.label("", 13, PK.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_detail_desc)

	_exp_row = HBoxContainer.new()
	_exp_row.add_theme_constant_override("separation", 8)
	box.add_child(_exp_row)

	box.add_child(PK.section_header("属性", ""))
	_stats_label = PK.label("", 13, PK.TEXT_DIM)
	_stats_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_stats_label)

	box.add_child(PK.section_header("技能", ""))
	_skills_container = VBoxContainer.new()
	_skills_container.add_theme_constant_override("separation", 4)
	box.add_child(_skills_container)
	box.add_child(PK.vspacer())

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)

	_feed_btn = Button.new()
	_feed_btn.text = "喂养丹药"
	_feed_btn.custom_minimum_size = Vector2(0, 42)
	_feed_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_feed_btn)
	_feed_btn.pressed.connect(_feed_current_pet)
	actions.add_child(_feed_btn)

	_toggle_btn = Button.new()
	_toggle_btn.text = "切换出战"
	_toggle_btn.custom_minimum_size = Vector2(0, 42)
	_toggle_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_toggle_btn)
	_toggle_btn.pressed.connect(_toggle_active)
	actions.add_child(_toggle_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "收起"
	close_btn.custom_minimum_size = Vector2(110, 42)
	UI_ART.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	actions.add_child(close_btn)
	return card

func _refresh() -> void:
	_refresh_roster()
	_refresh_detail()

func _refresh_roster() -> void:
	for child in roster_container.get_children():
		child.queue_free()
	_rows.clear()

	var ps: Node = _pet_system()
	if ps == null:
		roster_container.add_child(PK.empty_state("宠", "名册未开", "灵宠系统尚未就绪"))
		return

	var owned: Dictionary = ps.get_owned_pets()
	if owned.is_empty():
		roster_container.add_child(PK.empty_state("宠", "尚无灵宠随行", "灵宠可在探索、市集或任务中结缘"))
		_refresh_detail()
		return

	for pid in owned.keys():
		roster_container.add_child(_make_pet_row(ps, str(pid), owned[pid] as Dictionary))
	if current_detail_pet.is_empty() or not owned.has(current_detail_pet):
		current_detail_pet = str(owned.keys()[0])
	_refresh_detail()

func _make_pet_row(ps: Node, pid: String, data: Dictionary) -> PanelContainer:
	var def_data: Dictionary = ps.get_pet_def(pid) as Dictionary
	if def_data == null:
		def_data = {}
	var rarity: String = str(def_data.get("rarity", "common"))
	var rarity_color: Color = PK.quality_color(rarity)
	var lv: int = int(data.get("level", 1))
	var active: bool = bool(ps.is_active(pid))

	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 58)
	var selected: bool = pid == current_detail_pet
	row.add_theme_stylebox_override("panel", PK.row_style(PK.ROW_SELECTED if selected else PK.PAPER_3, rarity_color if selected else Color(0, 0, 0, 0)))
	row.set_meta("pet_id", pid)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	row.add_child(margin)

	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)

	line.add_child(PK.glyph_box(str(def_data.get("glyph", "宠")), rarity_color, 38, 16))

	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)
	texts.add_child(PK.label(str(def_data.get("name", pid)), 15, PK.TEXT))
	var sub_label: Label = PK.label("Lv.%d · %s" % [lv, "出战中" if active else "在册休整"], 12, PK.TEXT_FAINT)
	sub_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub_label.clip_text = true
	texts.add_child(sub_label)

	if active:
		line.add_child(PK.chip("出战", PK.OK, 11))

	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				current_detail_pet = pid
				_refresh()
	)
	_rows.append(row)
	return row

func _refresh_detail() -> void:
	var ps: Node = _pet_system()
	if ps == null:
		return
	var owned: Dictionary = ps.get_owned_pets()
	if current_detail_pet.is_empty() or not owned.has(current_detail_pet):
		_detail_name.text = "尚未择宠"
		_detail_desc.text = "左侧名册里挑一只灵宠，替它取个名字，喂颗丹药。"
		_level_label.text = ""
		_stats_label.text = "—"
		for child in _exp_row.get_children():
			child.queue_free()
		_exp_row.add_child(PK.label("修行　—", 12, PK.TEXT_FAINT))
		if _chips_row != null:
			_chips_row.visible = false
		for child in _skills_container.get_children():
			child.queue_free()
		_feed_btn.disabled = true
		_toggle_btn.disabled = true
		return

	_feed_btn.disabled = false
	_toggle_btn.disabled = false

	var data: Dictionary = owned[current_detail_pet] as Dictionary
	var def_data: Dictionary = ps.get_pet_def(current_detail_pet) as Dictionary
	if def_data == null:
		def_data = {}
	var name_str: String = str(def_data.get("name", current_detail_pet))
	var desc: String = str(def_data.get("description", ""))
	var lv: int = int(data.get("level", 1))
	var exp: int = int(data.get("exp", 0))
	var exp_needed: int = 100 * lv
	var stats: Dictionary = data.get("stats", {}) as Dictionary
	if stats == null:
		stats = {}
	var skills: Array = data.get("skills", []) as Array
	if skills == null:
		skills = []
	var rarity: String = str(def_data.get("rarity", "common"))
	var active: bool = bool(ps.is_active(current_detail_pet))

	_detail_name.text = name_str
	_detail_desc.text = desc if not desc.is_empty() else "它安静地看着你，眼里有点滴信任。"
	_level_label.text = "Lv.%d" % lv
	if _chips_row != null:
		_chips_row.visible = true
	_set_chip_text(_detail_rarity, PK.quality_name(rarity), PK.quality_color(rarity))
	_set_chip_text(_detail_state, "出战中" if active else "休整中", PK.OK if active else PK.TEXT_DIM)

	for child in _exp_row.get_children():
		child.queue_free()
	_exp_row.add_child(PK.label("修行", 12, PK.TEXT_FAINT))
	var bar: Control = PK.progress_bar(exp, maxi(exp_needed, 1), PK.MP, 0, 6)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_exp_row.add_child(bar)
	_exp_row.add_child(PK.label("%d / %d" % [exp, exp_needed], 11, PK.TEXT_FAINT))

	_stats_label.text = "攻 %d　防 %d　速 %d　灵 %d" % [
		int(stats.get("attack", 0)), int(stats.get("defense", 0)),
		int(stats.get("speed", 0)), int(stats.get("spirit", 0))
	]

	for child in _skills_container.get_children():
		child.queue_free()
	if skills.is_empty():
		_skills_container.add_child(PK.dim_label("尚未习得技能", 12))
	else:
		for s_variant in skills:
			if not (s_variant is Dictionary):
				continue
			var s: Dictionary = s_variant as Dictionary
			var line: HBoxContainer = HBoxContainer.new()
			line.add_theme_constant_override("separation", 8)
			var skill_name: Label = PK.label(str(s.get("name", "")), 13, PK.TEXT)
			skill_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			line.add_child(skill_name)
			line.add_child(PK.label("威力 %d" % int(s.get("power", 0)), 12, PK.TEXT_FAINT))
			_skills_container.add_child(line)

func _set_chip_text(chip: Control, text_value: String, color: Color) -> void:
	if chip == null:
		return
	for child in chip.get_children():
		if child is Label:
			(child as Label).text = text_value
			(child as Label).add_theme_color_override("font_color", color)

func _feed_current_pet() -> void:
	if current_detail_pet.is_empty():
		EventBus.emit_toast("请先选择一只灵宠")
		return
	var ps: Node = _pet_system()
	if ps == null:
		return
	if ps.feed_pet(current_detail_pet):
		_refresh()

func _toggle_active() -> void:
	if current_detail_pet.is_empty():
		EventBus.emit_toast("请先选择一只灵宠")
		return
	var ps: Node = _pet_system()
	if ps == null:
		return
	var active: bool = not ps.is_active(current_detail_pet)
	ps.set_active(current_detail_pet, active)
	_refresh()

func _on_pet_changed(_id: String) -> void:
	if visible:
		_refresh()
