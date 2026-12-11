extends Control
## 天下舆图面板
class_name WorldMapPanel

const MAP_CANVAS_SCRIPT := preload("res://scripts/ui/map_canvas_pro.gd")
const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PK := preload("res://scripts/ui/panel_kit.gd")

const REGION_FILTERS := [
	{"id": "all", "label": "全部", "tooltip": "显示所有已记录区域"},
	{"id": "settlement", "label": "城镇", "tooltip": "只显示城池和小镇"},
	{"id": "sect", "label": "门派", "tooltip": "只显示门派驻地"},
	{"id": "wild", "label": "野外", "tooltip": "只显示山林、水路和险地"},
	{"id": "interest", "label": "线索", "tooltip": "只显示任务、目的地或关键人物相关区域"}
]

signal focus_region_requested(region_id: String)
signal fast_travel_requested(region_id: String)
signal clear_target_requested()

var map_canvas
var focus_button: Button
var travel_button: Button
var clear_target_button: Button
var filter_buttons: Dictionary = {}
var region_ids: Array[String] = []
var selected_region_id := ""
var active_region_filter := "all"

var _region_list_box: VBoxContainer
var _region_rows: Dictionary = {}
var _target_label: Label
var _detail_name: Label
var _detail_meta: HBoxContainer
var _detail_desc: Label
var _detail_lines: Label
var _explore_bar_host: HBoxContainer
var _scene_texture: TextureRect
var _scene_caption: Label

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	EventBus.region_changed.connect(func(_region: Dictionary, _state: Dictionary) -> void: _refresh())
	EventBus.map_target_changed.connect(func(_region_id: String) -> void: _refresh())

func show_panel() -> void:
	PK.bring_to_front(self)
	_refresh()
	show()
	GameState.set_mode(GameState.Mode.MAP)

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

# ════════════════════════════════════════════════════════
# 构建
# ════════════════════════════════════════════════════════
func _build() -> void:
	var shell := PK.make_shell(self, Vector2(1240, 690), "江湖舆图", "山川形势 · 驿路风险")
	var body: VBoxContainer = shell["body"]

	var middle := HBoxContainer.new()
	middle.add_theme_constant_override("separation", 14)
	middle.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(middle)

	# ── 左列 ───────────────────────────────────────────
	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(322, 0)
	left.add_theme_constant_override("separation", 8)
	middle.add_child(left)

	var target_card := PK.accent_card(PK.PAPER_2, PK.GOLD)
	left.add_child(target_card)
	var target_box := VBoxContainer.new()
	target_box.add_theme_constant_override("separation", 3)
	target_card.add_child(target_box)
	target_box.add_child(PK.label("驿路目标", 12, PK.GOLD))
	_target_label = PK.label("尚未标记目的地", 14, PK.TEXT)
	_target_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	target_box.add_child(_target_label)

	var filter_flow := HFlowContainer.new()
	filter_flow.add_theme_constant_override("h_separation", 5)
	filter_flow.add_theme_constant_override("v_separation", 5)
	left.add_child(filter_flow)
	var group := ButtonGroup.new()
	for filter_data in REGION_FILTERS:
		var filter_id := str(filter_data.get("id", "all"))
		var button := PK.tab_button(str(filter_data.get("label", filter_id)), Vector2(52, 28))
		button.button_group = group
		button.tooltip_text = str(filter_data.get("tooltip", ""))
		button.add_theme_font_size_override("font_size", 13)
		button.pressed.connect(_set_region_filter.bind(filter_id))
		filter_buttons[filter_id] = button
		filter_flow.add_child(button)

	var scroll := PK.scroll()
	left.add_child(scroll)
	_region_list_box = VBoxContainer.new()
	_region_list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_region_list_box.add_theme_constant_override("separation", 5)
	scroll.add_child(_region_list_box)

	# ── 右列 ───────────────────────────────────────────
	var right := VBoxContainer.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.add_theme_constant_override("separation", 10)
	middle.add_child(right)

	var map_frame := PanelContainer.new()
	map_frame.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_frame.add_theme_stylebox_override("panel", PK.flat(Color(0.048, 0.042, 0.030, 0.95), PK.GOLD_SOFT, 8, 1, Vector4(4, 4, 4, 4)))
	right.add_child(map_frame)

	map_canvas = MAP_CANVAS_SCRIPT.new()
	map_canvas.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	map_canvas.size_flags_vertical = Control.SIZE_EXPAND_FILL
	map_canvas.custom_minimum_size = Vector2(660, 380)
	map_canvas.region_clicked.connect(_select_region_by_id)
	map_frame.add_child(map_canvas)

	# 详情卡
	var detail_card := PK.card(PK.PAPER_2)
	right.add_child(detail_card)
	var detail_row := HBoxContainer.new()
	detail_row.add_theme_constant_override("separation", 12)
	detail_card.add_child(detail_row)

	var scene_frame := PanelContainer.new()
	scene_frame.custom_minimum_size = Vector2(186, 118)
	scene_frame.add_theme_stylebox_override("panel", PK.flat(Color(0.06, 0.052, 0.038, 0.95), Color(0.560, 0.470, 0.310, 0.35), 6, 1, Vector4(3, 3, 3, 3)))
	detail_row.add_child(scene_frame)
	var scene_box := VBoxContainer.new()
	scene_box.add_theme_constant_override("separation", 3)
	scene_frame.add_child(scene_box)
	_scene_texture = TextureRect.new()
	_scene_texture.custom_minimum_size = Vector2(178, 84)
	_scene_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_scene_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	scene_box.add_child(_scene_texture)
	_scene_caption = PK.label("区域景象", 11, PK.TEXT_FAINT)
	_scene_caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scene_box.add_child(_scene_caption)

	var detail_box := VBoxContainer.new()
	detail_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	detail_box.add_theme_constant_override("separation", 5)
	detail_row.add_child(detail_box)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 8)
	detail_box.add_child(name_row)
	_detail_name = PK.label("选择区域", 18, PK.GOLD_BRIGHT)
	name_row.add_child(_detail_name)
	_detail_meta = HBoxContainer.new()
	_detail_meta.add_theme_constant_override("separation", 6)
	name_row.add_child(_detail_meta)
	name_row.add_child(PK.spacer())
	_explore_bar_host = HBoxContainer.new()
	_explore_bar_host.add_theme_constant_override("separation", 6)
	name_row.add_child(_explore_bar_host)

	_detail_desc = PK.label("在舆图上点选一处山川，或在左侧挑选区域。", 13, PK.TEXT_DIM)
	_detail_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_detail_desc)

	_detail_lines = PK.label("", 12, PK.TEXT_FAINT)
	_detail_lines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	detail_box.add_child(_detail_lines)

	# 底部按钮
	var actions := HBoxContainer.new()
	actions.add_theme_constant_override("separation", 8)
	body.add_child(actions)
	actions.add_child(PK.spacer())

	focus_button = Button.new()
	focus_button.text = "标记目的地"
	focus_button.custom_minimum_size = Vector2(136, 36)
	focus_button.pressed.connect(_request_focus_region)
	UI_ART.apply_button(focus_button)
	actions.add_child(focus_button)

	travel_button = Button.new()
	travel_button.text = "快速前往"
	travel_button.custom_minimum_size = Vector2(136, 36)
	travel_button.pressed.connect(_request_fast_travel)
	UI_ART.apply_button(travel_button)
	actions.add_child(travel_button)

	clear_target_button = Button.new()
	clear_target_button.text = "清除目的地"
	clear_target_button.custom_minimum_size = Vector2(136, 36)
	clear_target_button.pressed.connect(_request_clear_target)
	UI_ART.apply_button(clear_target_button)
	actions.add_child(clear_target_button)

	var close_button := Button.new()
	close_button.text = "收起舆图"
	close_button.custom_minimum_size = Vector2(124, 36)
	close_button.pressed.connect(close_panel)
	UI_ART.apply_button(close_button)
	actions.add_child(close_button)

# ════════════════════════════════════════════════════════
# 刷新
# ════════════════════════════════════════════════════════
func _refresh() -> void:
	if _region_list_box == null:
		return
	_refresh_target_label()
	_update_filter_buttons()

	var selected_id := selected_region_id
	if selected_id.is_empty() and not GameState.map_target_region_id.is_empty():
		selected_id = GameState.map_target_region_id
	if selected_id.is_empty() and map_canvas != null:
		selected_id = str(map_canvas.selected_region_id)
	if selected_id.is_empty():
		selected_id = GameState.current_region_id

	for c in _region_list_box.get_children():
		_region_list_box.remove_child(c)
		c.queue_free()
	region_ids.clear()
	_region_rows.clear()

	for region in GameData.get_regions():
		var region_id := str(region.get("id", ""))
		if not _region_matches_filter(region_id, region):
			continue
		region_ids.append(region_id)
		var row := _make_region_row(region_id, region)
		_region_list_box.add_child(row)
		_region_rows[region_id] = row

	if region_ids.is_empty():
		selected_region_id = ""
		_detail_name.text = "无符合筛选的区域"
		_detail_desc.text = "换一个筛选项试试。"
		_detail_lines.text = ""
		_clear_meta_chips()
		_clear_explore_bar()
		_set_scene_background("", "区域景象")
		_set_route_plan({})
		_update_action_buttons("")
		return
	if selected_id.is_empty() or not region_ids.has(selected_id):
		selected_id = region_ids[0]
	_select_region_by_id(selected_id)
	if map_canvas != null:
		map_canvas.queue_redraw()

func _make_region_row(region_id: String, region: Dictionary) -> PanelContainer:
	var discovered := GameState.is_region_discovered(region_id)
	var region_type := str(region.get("type", "wild"))
	var accent: Color = PK.region_color(region_type)
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(0, 52)
	card.mouse_filter = Control.MOUSE_FILTER_STOP
	var selected := region_id == selected_region_id
	var style: StyleBoxFlat
	if selected:
		style = PK.flat(PK.ROW_SELECTED, PK.GOLD, 5, 2, Vector4(8, 5, 8, 5))
	elif discovered:
		style = PK.flat(PK.PAPER_2, Color(accent.r, accent.g, accent.b, 0.40), 5, 1, Vector4(8, 5, 8, 5))
	else:
		style = PK.flat(Color(0.086, 0.078, 0.060, 0.90), Color(0.520, 0.450, 0.320, 0.16), 5, 1, Vector4(8, 5, 8, 5))
	card.add_theme_stylebox_override("panel", style)
	card.gui_input.connect(func(ev: InputEvent) -> void:
		if ev is InputEventMouseButton and ev.pressed and ev.button_index == MOUSE_BUTTON_LEFT:
			_select_region_by_id(region_id)
	)
	card.mouse_entered.connect(func() -> void:
		if region_id != selected_region_id:
			card.add_theme_stylebox_override("panel", PK.flat(PK.ROW_HOVER, Color(accent.r, accent.g, accent.b, 0.72), 5, 1, Vector4(8, 5, 8, 5)))
			if map_canvas != null:
				map_canvas.set_hover_region(region_id)
	)
	card.mouse_exited.connect(func() -> void:
		if region_id != selected_region_id:
			if discovered:
				card.add_theme_stylebox_override("panel", PK.flat(PK.PAPER_2, Color(accent.r, accent.g, accent.b, 0.40), 5, 1, Vector4(8, 5, 8, 5)))
			else:
				card.add_theme_stylebox_override("panel", PK.flat(Color(0.086, 0.078, 0.060, 0.90), Color(0.520, 0.450, 0.320, 0.16), 5, 1, Vector4(8, 5, 8, 5)))
		if map_canvas != null:
			map_canvas.set_hover_region("")
	)

	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	card.add_child(row)

	var glyph_color := accent if discovered else PK.TEXT_FAINT
	row.add_child(PK.glyph_box(PK.region_glyph(region_type) if discovered else "?", glyph_color, 26, 12))

	var text_box := VBoxContainer.new()
	text_box.add_theme_constant_override("separation", 0)
	text_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	text_box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(text_box)

	var name_text := str(region.get("name", region_id)) if discovered else "未名之地"
	text_box.add_child(PK.label(name_text, 14, PK.TEXT if discovered else PK.TEXT_FAINT))

	var sub_text := "%s · 尚未踏足" % _type_name(region_type)
	if discovered:
		sub_text = "%s · %s" % [_type_name(region_type), _danger_name(int(region.get("danger", 1)))]
	text_box.add_child(PK.label(sub_text, 11, PK.TEXT_DIM if discovered else PK.TEXT_FAINT))

	# 右侧：危险点 + 探索度 / 目的地标记
	var tail := VBoxContainer.new()
	tail.add_theme_constant_override("separation", 1)
	tail.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(tail)

	if region_id == GameState.map_target_region_id:
		tail.add_child(PK.label("目的地", 11, PK.GOLD))
	elif region_id == str(GameState.current_region_id):
		tail.add_child(PK.label("此处", 11, PK.OK))
	elif discovered and _region_has_interest(region_id):
		tail.add_child(PK.label("线索", 11, PK.DAILY))
	else:
		tail.add_child(PK.label(" ", 11, PK.TEXT_FAINT))

	if discovered:
		var percent := PK.label("%d%%" % GameState.get_region_exploration(region_id), 11, PK.TEXT_DIM)
		percent.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		tail.add_child(percent)
	return card

func _refresh_target_label() -> void:
	if _target_label == null:
		return
	var summary := GameState.get_map_target_summary()
	_target_label.text = "尚未标记目的地" if summary.is_empty() else summary

func _clear_meta_chips() -> void:
	for c in _detail_meta.get_children():
		_detail_meta.remove_child(c)
		c.queue_free()

func _clear_explore_bar() -> void:
	for c in _explore_bar_host.get_children():
		_explore_bar_host.remove_child(c)
		c.queue_free()

func _select_region_by_id(region_id: String) -> void:
	selected_region_id = region_id
	# 更新选中行样式
	for raw_id in _region_rows.keys():
		var row_id := str(raw_id)
		var card: PanelContainer = _region_rows[row_id]
		if card == null or not is_instance_valid(card):
			continue
		var region := GameData.get_region(row_id)
		var region_type := str(region.get("type", "wild"))
		var accent: Color = PK.region_color(region_type)
		var discovered := GameState.is_region_discovered(row_id)
		if row_id == region_id:
			card.add_theme_stylebox_override("panel", PK.flat(PK.ROW_SELECTED, PK.GOLD, 5, 2, Vector4(8, 5, 8, 5)))
		elif discovered:
			card.add_theme_stylebox_override("panel", PK.flat(PK.PAPER_2, Color(accent.r, accent.g, accent.b, 0.40), 5, 1, Vector4(8, 5, 8, 5)))
		else:
			card.add_theme_stylebox_override("panel", PK.flat(Color(0.086, 0.078, 0.060, 0.90), Color(0.520, 0.450, 0.320, 0.16), 5, 1, Vector4(8, 5, 8, 5)))

	if region_id.is_empty():
		_detail_name.text = "尚未发现区域"
		_detail_desc.text = "继续探索，山川会一点点显形。"
		_detail_lines.text = ""
		_clear_meta_chips()
		_clear_explore_bar()
		_set_scene_background("", "区域景象")
		_set_route_plan({})
		_update_action_buttons("")
		return
	var region := GameData.get_region(region_id)
	if region.is_empty():
		return
	if map_canvas != null:
		map_canvas.set_selected_region(region_id)
	_clear_meta_chips()
	_clear_explore_bar()

	var discovered := GameState.is_region_discovered(region_id)
	if not discovered:
		_detail_name.text = "未名之地"
		_detail_meta.add_child(PK.chip("未探索", PK.TEXT_FAINT, 11))
		_detail_desc.text = "云雾未开。继续行走江湖，此处的地名、地貌与危险才会显现。"
		_detail_lines.text = ""
		_set_scene_background("", "尚未发现")
		_set_route_plan({})
		_update_action_buttons(region_id)
		return

	var danger := int(region.get("danger", 0))
	var region_type := str(region.get("type", "wild"))
	var state := GameState.get_region_state(region_id)
	var exploration := int(state.get("exploration", 0))
	var exploration_title := GameState.get_exploration_title_for_value(exploration)

	_detail_name.text = str(region.get("name", region_id))
	_detail_meta.add_child(PK.chip(_type_name(region_type), PK.region_color(region_type), 11))
	_detail_meta.add_child(PK.chip(_danger_name(danger), PK.danger_color(danger), 11))
	if region_id == str(GameState.current_region_id):
		_detail_meta.add_child(PK.chip("你在此处", PK.OK, 11))
	if region_id == GameState.map_target_region_id:
		_detail_meta.add_child(PK.chip("目的地", PK.GOLD, 11))
	var terrain_name := PK.terrain_name(str(region.get("terrain", "")))
	if not terrain_name.is_empty() and terrain_name != _type_name(region_type):
		_detail_meta.add_child(PK.chip(terrain_name, PK.TEXT_DIM, 11))

	_explore_bar_host.add_child(PK.label("探索 %d%% · %s" % [exploration, exploration_title], 11, PK.TEXT_DIM))
	_explore_bar_host.add_child(PK.progress_bar(exploration, 100, PK.GOLD, 82, 5))

	_detail_desc.text = str(region.get("description", ""))
	_detail_lines.text = _region_detail_lines(region_id)
	_set_scene_background(region_id, str(region.get("name", region_id)))
	_set_route_plan(GameState.build_region_travel_plan(region_id))
	_update_action_buttons(region_id)

func _set_region_filter(filter_id: String) -> void:
	if not _is_valid_filter(filter_id):
		filter_id = "all"
	active_region_filter = filter_id
	selected_region_id = ""
	_refresh()

func _is_valid_filter(filter_id: String) -> bool:
	for filter_data in REGION_FILTERS:
		if str(filter_data.get("id", "")) == filter_id:
			return true
	return false

func _update_filter_buttons() -> void:
	for filter_id in filter_buttons.keys():
		var button := filter_buttons[filter_id] as Button
		if button == null:
			continue
		button.button_pressed = str(filter_id) == active_region_filter

func _region_matches_filter(region_id: String, region: Dictionary) -> bool:
	match active_region_filter:
		"settlement":
			return ["city", "town"].has(str(region.get("type", "wild")))
		"sect":
			return str(region.get("type", "wild")) == "sect"
		"wild":
			return not ["city", "town", "sect"].has(str(region.get("type", "wild")))
		"interest":
			return _region_has_interest(region_id)
	return true

func _region_has_interest(region_id: String) -> bool:
	if region_id.is_empty():
		return false
	if region_id == GameState.map_target_region_id:
		return true
	for entry in GameState.get_active_quest_target_entries():
		if str((entry as Dictionary).get("region_id", "")) == region_id:
			return true
	for npc in GameData.get_npcs():
		if not bool(npc.get("has_quests", false)) and not bool(npc.get("is_master", false)):
			continue
		var tile := Vector2i(int(npc.get("pos_x", -1)), int(npc.get("pos_y", -1)))
		var npc_region := GameData.get_region_at_tile(tile)
		if str(npc_region.get("id", "")) == region_id:
			return true
	return false

func _region_detail_lines(region_id: String) -> String:
	var npc_names: Array[String] = []
	var quest_names: Array[String] = []
	for npc in GameData.get_npcs():
		var tile := Vector2i(int(npc.get("pos_x", -1)), int(npc.get("pos_y", -1)))
		var region := GameData.get_region_at_tile(tile)
		if str(region.get("id", "")) != region_id:
			continue
		if bool(npc.get("has_quests", false)) or bool(npc.get("is_master", false)):
			npc_names.append(str(npc.get("name", "")))
	for quest in GameData.get_available_quests():
		var quest_id := str(quest.get("id", ""))
		if GameState.completed_quests.has(quest_id):
			continue
		var giver := GameData.get_npc_by_name(str(quest.get("giver", "")))
		if giver.is_empty():
			continue
		var giver_region := GameData.get_region_at_tile(Vector2i(int(giver.get("pos_x", -1)), int(giver.get("pos_y", -1))))
		if str(giver_region.get("id", "")) == region_id:
			quest_names.append(str(quest.get("title", quest_id)))
	var lines: Array[String] = []
	if not npc_names.is_empty():
		lines.append("要人：%s" % "、".join(npc_names.slice(0, 6)))
	if not quest_names.is_empty():
		lines.append("线索：%s" % "、".join(quest_names.slice(0, 4)))
	var travel_line := _fast_travel_line(region_id)
	if not travel_line.is_empty():
		lines.append(travel_line)
	return "\n".join(lines)

func _water_crossing_reason(region_id: String) -> String:
	if region_id.is_empty():
		return ""
	var source_id := str(GameState.current_region_id)
	if source_id.is_empty() or source_id == region_id:
		return ""
	var direct := TravelPlanner.connection_passability(source_id, region_id)
	if not bool(direct.get("passable", true)):
		return str(direct.get("blocked_reason", TravelPlanner.BLOCKED_WATER_MESSAGE))
	var route := TravelPlanner.find_region_route(source_id, region_id, GameState.current_tile)
	return TravelPlanner.route_blocked_water_reason(route)

func _fast_travel_line(region_id: String) -> String:
	var plan := GameState.build_region_travel_plan(region_id)
	var reason := str(plan.get("blocked_reason", ""))
	if reason.is_empty():
		reason = _water_crossing_reason(region_id)
	var route_summary := str(plan.get("route_summary", ""))
	var risk_label := str(plan.get("risk_label", ""))
	var fare := int(plan.get("fare", 0))
	var familiarity_note := str(plan.get("familiarity_note", ""))
	var note_suffix := " %s" % familiarity_note if not familiarity_note.is_empty() else ""
	if reason.is_empty():
		return "驿路：可前往，约 %.1f 时辰，%d 两，%s。路线：%s。%s" % [
			float(plan.get("hours", 0.0)),
			fare,
			risk_label,
			route_summary,
			note_suffix
		]
	if not route_summary.is_empty() and GameState.is_region_discovered(region_id):
		return "驿路：%s。路线：%s，约%d两，%s。%s" % [reason, route_summary, fare, risk_label, note_suffix]
	return "驿路：%s。" % reason

func _update_action_buttons(region_id: String) -> void:
	if focus_button == null or travel_button == null or clear_target_button == null:
		return
	var region := GameData.get_region(region_id)
	var discovered := not region.is_empty() and GameState.is_region_discovered(region_id)
	var is_current_target := not region_id.is_empty() and region_id == GameState.map_target_region_id
	focus_button.text = "已标记目的地" if is_current_target else "标记目的地"
	focus_button.disabled = not discovered or is_current_target
	if is_current_target:
		focus_button.tooltip_text = "该区域已是当前地图目的地"
	else:
		focus_button.tooltip_text = "在大地图上标记该区域" if discovered else "尚未发现区域"
	clear_target_button.disabled = GameState.map_target_region_id.is_empty()
	if clear_target_button.disabled:
		clear_target_button.tooltip_text = "当前没有地图目的地"
	else:
		clear_target_button.tooltip_text = "清除当前地图目的地"
	var plan := GameState.build_region_travel_plan(region_id)
	var reason := str(plan.get("blocked_reason", ""))
	if reason.is_empty():
		reason = _water_crossing_reason(region_id)
	travel_button.disabled = not reason.is_empty()
	if reason.is_empty():
		var familiarity_note := str(plan.get("familiarity_note", ""))
		travel_button.tooltip_text = "约 %.1f 时辰；%d 两；%s；%s" % [
			float(plan.get("hours", 0.0)),
			int(plan.get("fare", 0)),
			str(plan.get("risk_label", "")),
			str(plan.get("route_summary", ""))
		]
		if not familiarity_note.is_empty():
			travel_button.tooltip_text = "%s；%s" % [travel_button.tooltip_text, familiarity_note]
	else:
		travel_button.tooltip_text = reason

func _request_focus_region() -> void:
	if selected_region_id.is_empty() or not GameState.is_region_discovered(selected_region_id):
		EventBus.emit_toast("尚未发现该区域")
		return
	focus_region_requested.emit(selected_region_id)

func _request_clear_target() -> void:
	if GameState.map_target_region_id.is_empty():
		EventBus.emit_toast("当前没有地图目的地")
		_refresh()
		return
	clear_target_requested.emit()

func _request_fast_travel() -> void:
	if selected_region_id.is_empty():
		return
	var reason := GameState.get_fast_travel_block_reason(selected_region_id)
	if reason.is_empty():
		reason = _water_crossing_reason(selected_region_id)
	if not reason.is_empty():
		EventBus.emit_toast(reason)
		return
	fast_travel_requested.emit(selected_region_id)

func _set_route_plan(plan: Dictionary) -> void:
	if map_canvas != null and map_canvas.has_method("set_route_plan"):
		map_canvas.set_route_plan(plan)

func _type_name(region_type: String) -> String:
	match region_type:
		"city":
			return "城池"
		"town":
			return "小镇"
		"sect":
			return "门派"
		_:
			return "野外"

func _danger_name(danger: int) -> String:
	if danger >= 4:
		return "险地"
	if danger >= 3:
		return "危险"
	if danger >= 2:
		return "谨慎"
	return "安全"

func _set_scene_background(region_id: String, caption: String) -> void:
	if _scene_caption != null:
		_scene_caption.text = caption
	if _scene_texture == null:
		return
	if region_id.is_empty():
		_scene_texture.texture = null
		return
	var path := GameData.get_scene_background_path(region_id)
	if path.is_empty():
		_scene_texture.texture = null
		return
	_scene_texture.texture = GameData.load_texture(path)
