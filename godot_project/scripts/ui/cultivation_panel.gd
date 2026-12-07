extends Control
class_name CultivationPanel
## 修炼面板：左「所修武学」列表 + 右「精进」详情（等级、消耗、要诀、修炼/打坐）

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const PANEL_SIZE := Vector2(1080, 640)

var skill_list: VBoxContainer
var skill_preview: TextureRect
var summary_label: Label
var details: Label
var skill_ids: Array[String] = []

var _rows: Array[PanelContainer] = []
var _selected_index: int = -1
var _chip_pot: Control
var _chip_learned: Control
var _chip_faction: Control

var _detail_name: Label
var _detail_meta: Label
var _detail_glyph: Control
var _detail_desc: Label
var _detail_cost: Label
var _practice_btn: Button
var _empty_detail: Control

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	EventBus.player_changed.connect(func(_player: Dictionary) -> void: _refresh())

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.CULTIVATION)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var shell: Dictionary = PK.make_shell(self, PANEL_SIZE, "修炼", "吐纳 · 精进 · 潜能")
	var body: VBoxContainer = shell["body"] as VBoxContainer
	body.add_theme_constant_override("separation", 12)

	var chips: HBoxContainer = HBoxContainer.new()
	chips.add_theme_constant_override("separation", 8)
	body.add_child(chips)
	_chip_pot = PK.chip("潜能 0", PK.MP, 12)
	chips.add_child(_chip_pot)
	_chip_learned = PK.chip("已学 0 门", PK.GOLD, 12)
	chips.add_child(_chip_learned)
	_chip_faction = PK.chip("", PK.GOLD_SOFT, 12)
	chips.add_child(_chip_faction)
	chips.add_child(PK.spacer(true))

	var columns: HBoxContainer = HBoxContainer.new()
	columns.add_theme_constant_override("separation", 14)
	columns.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(columns)
	columns.add_child(_build_list())
	columns.add_child(_build_detail())

func _build_list() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_2)
	card.custom_minimum_size = Vector2(420, 0)
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)
	box.add_child(PK.section_header("所修武学", "点选查看"))

	skill_list = VBoxContainer.new()
	skill_list.add_theme_constant_override("separation", 6)
	skill_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var scroll: ScrollContainer = PK.scroll()
	scroll.add_child(skill_list)
	box.add_child(scroll)
	return card

func _build_detail() -> Control:
	var card: PanelContainer = PK.card(PK.PAPER_DIM)
	card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var box: VBoxContainer = VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	card.add_child(box)

	var head: HBoxContainer = HBoxContainer.new()
	head.add_theme_constant_override("separation", 12)
	box.add_child(head)

	_detail_glyph = PK.glyph_box("武", PK.GOLD_BRIGHT, 64, 24)
	head.add_child(_detail_glyph)

	var head_text: VBoxContainer = VBoxContainer.new()
	head_text.add_theme_constant_override("separation", 3)
	head_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(head_text)
	_detail_name = PK.label("尚未择艺", 20, PK.GOLD_BRIGHT)
	head_text.add_child(_detail_name)
	_detail_meta = PK.dim_label("左侧挑一门武学，看看还能精进几分", 12)
	head_text.add_child(_detail_meta)

	box.add_child(PK.divider())

	_detail_desc = PK.label("", 13, PK.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(_detail_desc)

	_detail_cost = PK.label("", 13, PK.WARN)
	box.add_child(_detail_cost)

	_empty_detail = PK.empty_state("息", "一身所学，皆是旧功", "去门派、书铺或奇遇里再寻些新招")
	box.add_child(_empty_detail)
	box.add_child(PK.vspacer())

	var actions: HBoxContainer = HBoxContainer.new()
	actions.add_theme_constant_override("separation", 10)
	box.add_child(actions)

	_practice_btn = Button.new()
	_practice_btn.text = "修炼"
	_practice_btn.custom_minimum_size = Vector2(0, 44)
	_practice_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(_practice_btn)
	_practice_btn.pressed.connect(_practice_selected)
	actions.add_child(_practice_btn)

	var meditate_btn: Button = Button.new()
	meditate_btn.text = "打坐调息"
	meditate_btn.custom_minimum_size = Vector2(0, 44)
	meditate_btn.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	UI_ART.apply_button(meditate_btn)
	meditate_btn.pressed.connect(_meditate)
	actions.add_child(meditate_btn)

	var close_btn: Button = Button.new()
	close_btn.text = "收功"
	close_btn.custom_minimum_size = Vector2(110, 44)
	UI_ART.apply_button(close_btn)
	close_btn.pressed.connect(close_panel)
	actions.add_child(close_btn)
	return card

func _refresh() -> void:
	if skill_list == null:
		return
	for child in skill_list.get_children():
		child.queue_free()
	_rows.clear()
	skill_ids.clear()

	_set_chip_text(_chip_pot, "潜能 %d" % int(GameState.player.get("pot", 0)), PK.MP)
	_set_chip_text(_chip_learned, "已学 %d 门" % GameState.learned_skills.size(), PK.GOLD)
	var faction_name: String = GameData.get_faction_name(str(GameState.player.get("faction", "none")))
	_set_chip_text(_chip_faction, "门派 · %s" % faction_name, PK.GOLD_SOFT)

	var ids: Array = GameState.learned_skills.keys()
	ids.sort()
	if ids.is_empty():
		skill_list.add_child(PK.empty_state("卷", "尚未习得任何武学", "投个门派，或遇奇人，才有武学可修"))
		_selected_index = -1
		_show_empty_detail()
		return

	for skill_id in ids:
		skill_ids.append(str(skill_id))
		skill_list.add_child(_make_skill_row(str(skill_id)))

	if _selected_index < 0 or _selected_index >= skill_ids.size():
		_selected_index = 0
	_select_skill(_selected_index)

func _make_skill_row(skill_id: String) -> PanelContainer:
	var level: int = int(GameState.learned_skills.get(skill_id, 0))
	var row: PanelContainer = PanelContainer.new()
	row.custom_minimum_size = Vector2(0, 56)
	row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))
	row.set_meta("skill_id", skill_id)

	var margin: MarginContainer = MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 8)
	margin.add_theme_constant_override("margin_right", 10)
	margin.add_theme_constant_override("margin_top", 3)
	margin.add_theme_constant_override("margin_bottom", 3)
	row.add_child(margin)

	var line: HBoxContainer = HBoxContainer.new()
	line.add_theme_constant_override("separation", 10)
	margin.add_child(line)

	var texture: Texture2D = _load_skill_icon(skill_id)
	if texture != null:
		var frame: PanelContainer = PanelContainer.new()
		frame.custom_minimum_size = Vector2(38, 38)
		frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		frame.add_theme_stylebox_override("panel", PK.slot_style(PK.PAPER_3, PK.GOLD_SOFT, 1))
		var rect: TextureRect = TextureRect.new()
		rect.texture = texture
		rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(rect)
		line.add_child(frame)
	else:
		line.add_child(PK.glyph_box("武", PK.GOLD_SOFT, 38, 16))

	var texts: VBoxContainer = VBoxContainer.new()
	texts.add_theme_constant_override("separation", 2)
	texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	line.add_child(texts)
	texts.add_child(PK.label(GameData.get_skill_name(skill_id), 15, PK.TEXT))
	var sub: Label = PK.label("下次精进需 %d 潜能" % maxi(5, level * 3), 12, PK.TEXT_FAINT)
	sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	sub.clip_text = true
	texts.add_child(sub)

	line.add_child(PK.chip("Lv.%d" % level, PK.MP, 11))

	row.gui_input.connect(func(event: InputEvent) -> void:
		if event is InputEventMouseButton:
			var mb: InputEventMouseButton = event as InputEventMouseButton
			if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
				var idx: int = skill_ids.find(skill_id)
				if idx >= 0:
					_select_skill(idx)
	)
	_rows.append(row)
	return row

func _select_skill(index: int) -> void:
	if index < 0 or index >= skill_ids.size():
		return
	_selected_index = index
	var skill_id: String = skill_ids[index]
	var level: int = int(GameState.learned_skills.get(skill_id, 0))
	var cost: int = maxi(5, level * 3)
	var pot: int = int(GameState.player.get("pot", 0))

	for i in _rows.size():
		var row: PanelContainer = _rows[i]
		if not is_instance_valid(row):
			continue
		if i == index:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.ROW_SELECTED, PK.GOLD))
		else:
			row.add_theme_stylebox_override("panel", PK.row_style(PK.PAPER_3, Color(0, 0, 0, 0)))

	_empty_detail.visible = false
	_detail_name.text = GameData.get_skill_name(skill_id)
	_detail_meta.text = "当前等级 Lv.%d　·　第 %d 重" % [level, level + 1]
	var summary: String = GameData.get_skill_summary(skill_id)
	_detail_desc.text = summary if not summary.is_empty() else "此门武学讲究日积月累，火候到了自见分晓。"
	_detail_cost.text = "下次精进消耗 %d 潜能（现有 %d）" % [cost, pot]
	_detail_cost.add_theme_color_override("font_color", PK.OK if pot >= cost else PK.BAD)
	_practice_btn.disabled = pot < cost


func _show_empty_detail() -> void:
	_empty_detail.visible = true
	_detail_name.text = "尚未择艺"
	_detail_meta.text = "先拜个门派，或买本武学册子"
	_detail_desc.text = ""
	_detail_cost.text = ""
	_practice_btn.disabled = true

func _practice_selected() -> void:
	if _selected_index < 0 or _selected_index >= skill_ids.size():
		EventBus.emit_toast("请先选择一门武学")
		return
	GameState.practice_skill(skill_ids[_selected_index])
	_refresh()

func _meditate() -> void:
	GameState.restore_mp(30)
	GameState.heal_player(12)
	EventBus.emit_toast("打坐调息")
	_refresh()

func _set_chip_text(chip: Control, text_value: String, color: Color) -> void:
	if chip == null:
		return
	for child in chip.get_children():
		if child is Label:
			(child as Label).text = text_value
			(child as Label).add_theme_color_override("font_color", color)

func _cultivation_summary_text() -> String:
	return "潜能 %d  ·  已学 %d 门  ·  门派 %s" % [
		int(GameState.player.get("pot", 0)),
		GameState.learned_skills.size(),
		GameData.get_faction_name(str(GameState.player.get("faction", "none")))
	]

func _load_skill_icon(skill_id: String) -> Texture2D:
	var path: String = GameData.get_skill_icon_path(skill_id)
	if path.is_empty():
		return null
	return GameData.load_texture(path)
