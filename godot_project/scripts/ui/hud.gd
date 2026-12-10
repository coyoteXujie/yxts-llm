extends Control
## HUD 抬头显示（状态条与提示）
class_name HudView

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const MINIMAP_SCRIPT := preload("res://scripts/ui/minimap_canvas.gd")

# ── 尺寸 ────────────────────────────────────────────────
const HUD_STATUS_SIZE := Vector2(452.0, 112.0)
const HUD_CONTEXT_SIZE := Vector2(452.0, 141.0)
const HUD_MINIMAP_SIZE := Vector2(268.0, 256.0)
const HUD_MARGIN := 14.0
const CONTEXT_ROW_HEIGHT := 21.0

# ── 配色（水墨 + 金）────────────────────────────────────
const COL_GOLD := Color(0.96, 0.83, 0.55)
const COL_GOLD_DIM := Color(0.78, 0.64, 0.38)
const COL_TEXT := Color(0.94, 0.92, 0.85)
const COL_TEXT_MUTED := Color(0.72, 0.70, 0.64)
const COL_TEXT_FAINT := Color(0.60, 0.58, 0.53)
const COL_AMBER := Color(0.96, 0.74, 0.36)
const COL_JADE := Color(0.62, 0.84, 0.58)
const COL_SKY := Color(0.58, 0.78, 0.96)
const COL_STEEL := Color(0.78, 0.80, 0.86)
const COL_ROSE := Color(0.92, 0.66, 0.60)

const SHOP_SERVICE_NAMES := {
	"inn": "客栈",
	"medicine": "药铺",
	"blacksmith": "铁匠铺",
	"tailor": "布庄",
	"market": "市集",
	"teahouse": "茶肆"
}

var hp_bar: ProgressBar
var mp_bar: ProgressBar
var hp_value_label: Label
var mp_value_label: Label
var name_label: Label
var stats_label: Label
var equipment_label: Label
var quest_label: Label
var quest_hint_label: Label
var map_target_label: Label
var time_label: Label
var region_label: Label
var service_label: Label
var rumor_label: Label
var status_panel: PanelContainer
var context_panel: PanelContainer
var prompt_panel: PanelContainer
var prompt_box: HBoxContainer
var prompt_label: Label
var prompt_chips: Array[PanelContainer] = []
var last_prompt_text := ""
var toast_panel: PanelContainer
var toast_label: Label
var minimap
var minimap_panel: PanelContainer
# 当前所在地图（世界图 / 城镇 / 商铺内景）。小地图靠它决定画「天下舆图」还是「脚下这条街」。
var active_map: Node = null
var active_player: Node2D = null

func set_active_map(map: Node, player: Node2D = null) -> void:
	active_map = map
	active_player = player
	if minimap != null and minimap.has_method("set_active_map"):
		minimap.call("set_active_map", active_map, active_player)
var region_banner_panel: PanelContainer
var region_banner_label: Label
var region_title_panel
var row_goal: HBoxContainer
var row_step: HBoxContainer
var row_place: HBoxContainer
var row_gear: HBoxContainer
var row_rumor: HBoxContainer
var row_mark: HBoxContainer
var toast_timer := 0.0
var region_banner_timer := 0.0
var last_region_id := ""
var current_region: Dictionary = {}

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build_top_panel()
	_build_minimap()
	_build_prompt()
	_build_region_banner()
	_build_region_title()
	_build_toast()
	EventBus.player_changed.connect(_on_player_changed)
	EventBus.inventory_changed.connect(_on_inventory_changed)
	EventBus.quests_changed.connect(_on_quests_changed)
	EventBus.map_target_changed.connect(_on_map_target_changed)
	EventBus.toast_requested.connect(show_toast)
	EventBus.time_changed.connect(_on_time_changed)
	EventBus.region_changed.connect(_on_region_changed)
	EventBus.world_events_changed.connect(_on_world_events_changed)
	_on_player_changed(GameState.player)
	_on_time_changed(GameState.day, GameState.hour, GameState.weather)
	_on_region_changed(GameData.get_region(GameState.current_region_id), GameState.get_region_state(GameState.current_region_id))
	_on_world_events_changed(GameState.get_recent_world_events(1))

func _process(delta: float) -> void:
	# 首帧 delta 可能极大（切场景/载入），钳制一下，避免 toast 和区域横幅瞬间过期
	var step: float = minf(delta, 0.1)
	if toast_timer > 0.0:
		toast_timer -= step
		var fade: float = min(1.0, toast_timer)
		toast_panel.modulate.a = fade
		if toast_timer <= 0.0:
			toast_panel.hide()
	if region_banner_timer > 0.0:
		region_banner_timer -= step
		region_banner_panel.modulate.a = min(1.0, region_banner_timer)
		if region_banner_timer <= 0.0:
					region_banner_panel.hide()

func set_prompt(text: String) -> void:
	if text == last_prompt_text:
		return
	last_prompt_text = text
	prompt_label.text = text
	if prompt_panel == null or prompt_box == null:
		prompt_label.visible = not text.is_empty()
		return
	var segments := _prompt_segments(text)
	_refresh_prompt_chips(segments)
	prompt_panel.visible = not text.is_empty()
	prompt_label.visible = segments.is_empty() and not text.is_empty()

func show_toast(text: String) -> void:
	toast_label.text = text
	toast_panel.modulate.a = 1.0
	toast_panel.show()
	toast_timer = 3.2

# ══════════════════════════════════════════════════════════
# 主状态面板：姓名/时间 + 气血内力条 + 攻防潜能银两
# ══════════════════════════════════════════════════════════
func _build_top_panel() -> void:
	status_panel = PanelContainer.new()
	status_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_panel.anchor_left = 0.0
	status_panel.anchor_top = 0.0
	status_panel.anchor_right = 0.0
	status_panel.anchor_bottom = 0.0
	status_panel.offset_left = HUD_MARGIN
	status_panel.offset_top = HUD_MARGIN
	status_panel.offset_right = HUD_MARGIN + HUD_STATUS_SIZE.x
	status_panel.offset_bottom = HUD_MARGIN + HUD_STATUS_SIZE.y
	status_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.050, 0.045, 0.036, 0.82), Color(0.72, 0.56, 0.28, 0.52), 8, 12))
	add_child(status_panel)

	var box := VBoxContainer.new()
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 5)
	status_panel.add_child(box)

	# 姓名行：姓名（左，18px）+ 时间（右，13px 弱化）
	var header := HBoxContainer.new()
	header.mouse_filter = Control.MOUSE_FILTER_IGNORE
	header.add_theme_constant_override("separation", 10)
	box.add_child(header)

	name_label = Label.new()
	name_label.custom_minimum_size = Vector2(0, 24)
	name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_label.clip_text = true
	name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	name_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(name_label, 18, COL_GOLD, true)
	header.add_child(name_label)

	time_label = Label.new()
	time_label.size_flags_horizontal = Control.SIZE_SHRINK_END
	time_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	time_label.custom_minimum_size = Vector2(0, 24)
	_style_label(time_label, 13, COL_TEXT_MUTED, false)
	header.add_child(time_label)

	hp_bar = _make_stat_bar(Color(0.58, 0.10, 0.08, 0.94), Color(0.92, 0.36, 0.24, 0.96))
	box.add_child(hp_bar)
	hp_value_label = _make_bar_text(hp_bar, "气血")

	mp_bar = _make_stat_bar(Color(0.08, 0.22, 0.50, 0.92), Color(0.34, 0.64, 0.96, 0.96))
	box.add_child(mp_bar)
	mp_value_label = _make_bar_text(mp_bar, "内力")

	stats_label = Label.new()
	stats_label.custom_minimum_size = Vector2(0, 19)
	stats_label.clip_text = true
	stats_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	stats_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(stats_label, 13, COL_TEXT, false)
	box.add_child(stats_label)

	_build_context_panel()

# ══════════════════════════════════════════════════════════
# 上下文面板：标签 + 值 的行式布局（5 行，绝不左右对撞）
# ══════════════════════════════════════════════════════════
func _build_context_panel() -> void:
	context_panel = PanelContainer.new()
	context_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	context_panel.anchor_left = 0.0
	context_panel.anchor_top = 0.0
	context_panel.anchor_right = 0.0
	context_panel.anchor_bottom = 0.0
	context_panel.offset_left = HUD_MARGIN
	context_panel.offset_top = HUD_MARGIN + HUD_STATUS_SIZE.y + 8
	context_panel.offset_right = HUD_MARGIN + HUD_CONTEXT_SIZE.x
	context_panel.offset_bottom = HUD_MARGIN + HUD_STATUS_SIZE.y + 8 + HUD_CONTEXT_SIZE.y
	context_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.045, 0.041, 0.033, 0.74), Color(0.66, 0.51, 0.26, 0.40), 8, 12))
	add_child(context_panel)

	var column := VBoxContainer.new()
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	column.add_theme_constant_override("separation", 4)
	context_panel.add_child(column)

	row_goal = _make_context_row("目标", COL_AMBER)
	quest_label = _row_value(row_goal)
	column.add_child(row_goal)

	row_step = _make_context_row("下一步", COL_JADE)
	quest_hint_label = _row_value(row_step)
	column.add_child(row_step)

	row_mark = _make_context_row("标记", COL_SKY)
	map_target_label = _row_value(row_mark)
	column.add_child(row_mark)
	row_mark.hide()

	row_place = _make_context_row("此地", COL_STEEL)
	region_label = _row_value(row_place)
	column.add_child(row_place)

	row_gear = _make_context_row("装备", COL_GOLD_DIM)
	equipment_label = _row_value(row_gear)
	column.add_child(row_gear)

	row_rumor = _make_context_row("传闻", COL_ROSE)
	rumor_label = _row_value(row_rumor)
	column.add_child(row_rumor)

	# 本地服务不占行位，作为「此地」行的 tooltip 保留信息
	service_label = Label.new()
	service_label.visible = false
	service_label.mouse_filter = Control.MOUSE_FILTER_IGNORE

func _make_context_row(badge_text: String, tint: Color) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.custom_minimum_size = Vector2(0, CONTEXT_ROW_HEIGHT)
	row.add_theme_constant_override("separation", 9)

	var badge := PanelContainer.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	badge.custom_minimum_size = Vector2(46, 18)
	badge.add_theme_stylebox_override("panel", _badge_style(tint))
	row.add_child(badge)

	var badge_label := Label.new()
	badge_label.text = badge_text
	badge_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	badge_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	badge_label.add_theme_font_size_override("font_size", 12)
	badge_label.add_theme_color_override("font_color", tint.lightened(0.22))
	badge.add_child(badge_label)

	var value := Label.new()
	# 关键：clip_text=true 会让最小宽度归零，必须 EXPAND_FILL 才有宽度
	value.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value.custom_minimum_size = Vector2(0, CONTEXT_ROW_HEIGHT)
	value.clip_text = true
	value.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value.autowrap_mode = TextServer.AUTOWRAP_OFF
	value.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value.mouse_filter = Control.MOUSE_FILTER_PASS
	_style_label(value, 14, COL_TEXT, false)
	row.add_child(value)
	return row

func _row_value(row: HBoxContainer) -> Label:
	for child in row.get_children():
		if child is Label:
			return child
	return null

func _set_row(label: Label, text: String, tooltip: String = "") -> void:
	if label == null:
		return
	label.text = text
	label.tooltip_text = tooltip if not tooltip.is_empty() else text

# ── 小地图面板 ───────────────────────────────────────────
func _build_minimap() -> void:
	minimap_panel = PanelContainer.new()
	minimap_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.anchor_left = 1.0
	minimap_panel.anchor_right = 1.0
	minimap_panel.offset_left = -HUD_MARGIN - HUD_MINIMAP_SIZE.x
	minimap_panel.offset_right = -HUD_MARGIN
	minimap_panel.offset_top = HUD_MARGIN
	minimap_panel.offset_bottom = HUD_MARGIN + HUD_MINIMAP_SIZE.y
	minimap_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.048, 0.044, 0.035, 0.80), Color(0.72, 0.56, 0.28, 0.52), 8, 10))
	add_child(minimap_panel)

	minimap = MINIMAP_SCRIPT.new()
	minimap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	minimap_panel.add_child(minimap)
	if minimap.has_method("set_active_map"):
		minimap.call("set_active_map", active_map, active_player)

# ── 底部操作提示条 ───────────────────────────────────────
func _build_prompt() -> void:
	prompt_panel = PanelContainer.new()
	prompt_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_panel.anchor_left = 0.0
	prompt_panel.anchor_right = 1.0
	prompt_panel.anchor_top = 1.0
	prompt_panel.anchor_bottom = 1.0
	prompt_panel.offset_left = HUD_MARGIN
	prompt_panel.offset_right = -HUD_MARGIN
	prompt_panel.offset_top = -70
	prompt_panel.offset_bottom = -16
	prompt_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.042, 0.037, 0.029, 0.78), Color(0.70, 0.54, 0.26, 0.46), 8, 9))
	add_child(prompt_panel)

	prompt_box = HBoxContainer.new()
	prompt_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prompt_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_box.alignment = BoxContainer.ALIGNMENT_BEGIN
	prompt_box.add_theme_constant_override("separation", 8)
	prompt_panel.add_child(prompt_box)

	prompt_label = Label.new()
	prompt_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	prompt_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(prompt_label, 17, COL_GOLD, false)
	prompt_box.add_child(prompt_label)
	prompt_label.hide()
	prompt_panel.hide()

func _build_region_banner() -> void:
	region_banner_panel = PanelContainer.new()
	region_banner_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 横向只占「左面板」与「小地图」之间的空白，避免和它们叠在一起穿模
	region_banner_panel.anchor_left = 0.0
	region_banner_panel.anchor_right = 1.0
	region_banner_panel.offset_left = HUD_MARGIN + HUD_STATUS_SIZE.x + 10
	region_banner_panel.offset_right = -HUD_MARGIN - HUD_MINIMAP_SIZE.x - 10
	region_banner_panel.offset_top = 80
	region_banner_panel.offset_bottom = 126
	region_banner_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.050, 0.044, 0.034, 0.84), Color(0.80, 0.60, 0.28, 0.60), 8, 10))
	add_child(region_banner_panel)

	region_banner_label = Label.new()
	region_banner_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	region_banner_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_style_label(region_banner_label, 16, COL_GOLD, true)
	region_banner_panel.add_child(region_banner_label)
	region_banner_panel.hide()

func _build_region_title() -> void:
	# 水墨风格区域名称浮现效果（覆盖在 HUD 层之上）
	region_title_panel = preload("res://scripts/ui/region_title_panel.gd").new()
	region_title_panel.name = "RegionTitlePanel"
	region_title_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(region_title_panel)
	region_title_panel.hide()

func _build_toast() -> void:
	# 放在底部提示条上方，避免和左上角状态面板、顶部区域横幅互相穿模
	toast_panel = PanelContainer.new()
	toast_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	toast_panel.anchor_left = 0.5
	toast_panel.anchor_right = 0.5
	toast_panel.anchor_top = 1.0
	toast_panel.anchor_bottom = 1.0
	toast_panel.offset_left = -250
	toast_panel.offset_right = 250
	toast_panel.offset_top = -124
	toast_panel.offset_bottom = -84
	toast_panel.add_theme_stylebox_override("panel", _panel_style(Color(0.070, 0.058, 0.038, 0.86), Color(0.86, 0.66, 0.30, 0.68), 8, 10))
	add_child(toast_panel)

	toast_label = Label.new()
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	toast_label.clip_text = true
	toast_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	_style_label(toast_label, 16, COL_GOLD, true)
	toast_panel.add_child(toast_label)
	toast_panel.hide()

# ── 数据刷新 ─────────────────────────────────────────────
func _style_label(label: Label, font_size: int, color: Color, bold_outline: bool) -> void:
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.88))
	label.add_theme_constant_override("outline_size", 4 if bold_outline else 3)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.55))
	label.add_theme_constant_override("shadow_offset_x", 0)
	label.add_theme_constant_override("shadow_offset_y", 1)

func _make_stat_bar(fill_base: Color, fill_edge: Color) -> ProgressBar:
	var bar := ProgressBar.new()
	bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bar.custom_minimum_size = Vector2(0, 17)
	bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bar.show_percentage = false
	bar.add_theme_stylebox_override("background", _bar_background())
	bar.add_theme_stylebox_override("fill", _bar_fill(fill_base, fill_edge))
	return bar

func _make_bar_text(bar: ProgressBar, title: String) -> Label:
	var label := Label.new()
	label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	label.offset_left = 9
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color(0.98, 0.94, 0.86))
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.90))
	label.add_theme_constant_override("outline_size", 3)
	label.text = title
	bar.add_child(label)
	return label

func _on_player_changed(player: Dictionary) -> void:
	var hp := int(player.get("hp", 0))
	var max_hp := int(player.get("max_hp", 1))
	var mp := int(player.get("mp", 0))
	var max_mp := int(player.get("max_mp", 1))
	var player_name: String = str(player.get("name", "少侠"))
	var faction: String = GameData.get_faction_name(str(player.get("faction", "none")))
	name_label.text = "%s  ·  %d 级  ·  %s" % [player_name, int(player.get("level", 1)), faction]
	hp_bar.max_value = max_hp
	hp_bar.value = hp
	hp_value_label.text = "气血  %d / %d" % [hp, max_hp]
	mp_bar.max_value = max_mp
	mp_bar.value = mp
	mp_value_label.text = "内力  %d / %d" % [mp, max_mp]
	stats_label.text = "攻 %d    防 %d    潜能 %d    银两 %d" % [
		int(player.get("attack", 0)),
		int(player.get("defense", 0)),
		int(player.get("pot", 0)),
		int(player.get("money", 0))
	]
	_refresh_equipment_label()
	_refresh_quest_labels()

func _on_inventory_changed(_inventory: Dictionary) -> void:
	_refresh_equipment_label()
	_refresh_service_label()

func _refresh_equipment_label() -> void:
	if equipment_label == null:
		return
	var weapon: String = _equipment_status_part("weapon", "武")
	var armor: String = _equipment_status_part("armor", "防")
	_set_row(equipment_label, "%s  ·  %s" % [weapon, armor])

func _equipment_status_part(slot: String, short_name: String) -> String:
	var item_id: String = str(GameState.equipment.get(slot, ""))
	if item_id.is_empty():
		return "%s 无" % short_name
	var item: Dictionary = GameData.get_item(item_id)
	var durability := int(GameState.get_equipment_durability(item_id))
	var condition: String = str(GameState.get_equipment_condition_label(item_id))
	var repair_cost := int(GameState.get_equipment_repair_cost(item_id))
	var repair_text := "" if repair_cost <= 0 else " · 修 %d 两" % repair_cost
	return "%s %s %d%% · %s%s" % [
		short_name,
		str(item.get("name", item_id)),
		durability,
		condition,
		repair_text
	]

func _on_quests_changed() -> void:
	_refresh_quest_labels()

func _on_map_target_changed(_region_id: String) -> void:
	_refresh_quest_labels()

func _refresh_quest_labels() -> void:
	if quest_label != null:
		var tracker: String = str(GameState.get_active_quest_tracker())
		if tracker.strip_edges().is_empty():
			_set_row(quest_label, "暂无在办任务")
		else:
			_set_row(quest_label, tracker)
	if quest_hint_label != null:
		var hint: String = _strip_label_prefix(str(GameState.get_active_story_quest_hint()))
		if hint.strip_edges().is_empty():
			row_step.hide()
		else:
			row_step.show()
			_set_row(quest_hint_label, hint)
	if map_target_label != null:
		var mark_text: String = _map_target_text()
		var has_mark := not mark_text.is_empty()
		row_mark.visible = has_mark
		# 「标记」行接管「传闻」行位，保证面板始终 5 行不变形
		if row_rumor != null:
			row_rumor.visible = not has_mark
		if has_mark:
			_set_row(map_target_label, mark_text)

func _strip_label_prefix(text: String) -> String:
	# 徽章已经说明语义，去掉「下一步：」这类重复前缀，把宽度留给正文
	for prefix in ["下一步：", "下一步:", "当前目标：", "当前目标:", "所在地：", "可标记：", "江湖传闻："]:
		if text.begins_with(prefix):
			return text.substr(prefix.length()).strip_edges()
	return text.strip_edges()

func _on_time_changed(day: int, hour: float, weather: String) -> void:
	if time_label == null:
		return
	time_label.text = "第 %d 天  %02d:00  %s" % [day, int(hour), weather]

func _on_region_changed(region: Dictionary, state: Dictionary) -> void:
	if region_label == null:
		return
	current_region = region.duplicate(true)
	if region.is_empty():
		_set_row(region_label, "未知之地")
		_refresh_service_label()
		return
	var danger := int(region.get("danger", 0))
	var danger_text: String = _danger_text(danger)
	var exploration := int(state.get("exploration", 0))
	var exploration_title: String = str(GameState.get_exploration_title_for_value(exploration))
	var parts: Array[String] = [
		str(region.get("name", region.get("id", ""))),
		danger_text,
		"探索 %d%%" % exploration
	]
	if not exploration_title.is_empty():
		parts.append(exploration_title)
	_set_row(region_label, " · ".join(parts))
	_refresh_service_label()
	_refresh_quest_labels()
	var region_id: String = str(region.get("id", ""))
	if not region_id.is_empty() and region_id != last_region_id:
		last_region_id = region_id
		_show_region_banner(region, state)

func _map_target_text() -> String:
	var summary: String = str(GameState.get_map_target_summary())
	if summary.strip_edges().is_empty():
		return ""
	return summary

func _refresh_service_label() -> void:
	if service_label == null:
		return
	var shop_ids: Array = GameData.get_region_shop_ids(current_region)
	var service_parts: Array[String] = []
	for shop_id in shop_ids:
		service_parts.append(str(SHOP_SERVICE_NAMES.get(str(shop_id), str(shop_id))))
	var service_text: String = "本地服务：暂无" if service_parts.is_empty() else "本地服务：%s" % " / ".join(service_parts)
	if _has_damaged_equipment() and shop_ids.has("blacksmith"):
		service_text = "%s · 装备需修理（铁匠铺）" % service_text
	service_label.text = service_text
	if region_label != null:
		var place_text: String = region_label.text
		region_label.tooltip_text = "%s\n%s" % [place_text, service_text]

func _has_damaged_equipment() -> bool:
	for item_id in GameState.get_repairable_equipment_item_ids():
		if GameState.equipment.values().has(item_id):
			return true
	return false

func _on_world_events_changed(events: Array) -> void:
	if rumor_label == null:
		return
	if events.is_empty():
		_set_row(rumor_label, "暂无")
		return
	var latest: Dictionary = events[events.size() - 1]
	var title: String = str(latest.get("title", "传闻"))
	var description: String = str(latest.get("description", ""))
	_set_row(rumor_label, title, description if not description.is_empty() else title)

# ── 提示条分段 ───────────────────────────────────────────
func _prompt_segments(text: String) -> Array:
	var segments: Array = []
	var normalized := text.strip_edges()
	if normalized.is_empty():
		return segments
	var tokens := normalized.split(" ", false)
	var current_key := ""
	var current_words := PackedStringArray()
	for raw_token in tokens:
		var token := str(raw_token).strip_edges()
		if token.is_empty():
			continue
		if _is_prompt_key_token(token):
			if not current_key.is_empty() or not current_words.is_empty():
				segments.append({
					"key": current_key,
					"label": " ".join(current_words).strip_edges()
				})
			current_key = token
			current_words = PackedStringArray()
		else:
			current_words.append(token)
	if not current_key.is_empty() or not current_words.is_empty():
		segments.append({
			"key": current_key,
			"label": " ".join(current_words).strip_edges()
		})
	return segments

func _is_prompt_key_token(token: String) -> bool:
	match token:
		"E", "T", "F", "B", "J", "K", "M", "Esc", "F5/F9", "Enter":
			return true
	return false

func _refresh_prompt_chips(segments: Array) -> void:
	if prompt_box == null:
		return
	for chip in prompt_chips:
		if is_instance_valid(chip):
			prompt_box.remove_child(chip)
			chip.queue_free()
	prompt_chips.clear()
	if segments.is_empty():
		return
	for i in range(segments.size()):
		var segment: Dictionary = segments[i]
		var chip := _make_prompt_chip(str(segment.get("key", "")), str(segment.get("label", "")), i == 0)
		prompt_box.add_child(chip)
		prompt_chips.append(chip)

func _make_prompt_chip(key: String, label_text: String, primary: bool) -> PanelContainer:
	var chip := PanelContainer.new()
	chip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	chip.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	chip.custom_minimum_size = Vector2(74.0 + clampf(float(label_text.length()) * 12.0, 24.0, 190.0), 32)
	chip.add_theme_stylebox_override("panel", _prompt_chip_style(primary))

	var row := HBoxContainer.new()
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_theme_constant_override("separation", 7)
	chip.add_child(row)

	var key_badge := PanelContainer.new()
	key_badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	key_badge.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	key_badge.custom_minimum_size = Vector2(maxf(26.0, float(key.length()) * 8.0 + 14.0), 21)
	key_badge.add_theme_stylebox_override("panel", _prompt_key_style(primary))
	row.add_child(key_badge)

	var key_label := Label.new()
	key_label.text = key
	key_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	key_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	key_label.add_theme_font_size_override("font_size", 12)
	key_label.add_theme_color_override("font_color", Color(0.99, 0.90, 0.62))
	key_badge.add_child(key_label)

	var value_label := Label.new()
	value_label.text = label_text
	value_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	value_label.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	value_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	value_label.clip_text = true
	value_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	value_label.add_theme_font_size_override("font_size", 14 if primary else 13)
	value_label.add_theme_color_override("font_color", COL_GOLD if primary else COL_TEXT_MUTED)
	value_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.80))
	value_label.add_theme_constant_override("outline_size", 3)
	row.add_child(value_label)
	return chip

func _show_region_banner(region: Dictionary, state: Dictionary) -> void:
	if region_banner_panel == null or region_banner_label == null:
		return
	region_banner_label.text = "进入 %s   ·   %s   ·   %s   ·   探索 %d%%" % [
		str(region.get("name", region.get("id", ""))),
		_region_type_name(str(region.get("type", "wild"))),
		_danger_text(int(region.get("danger", 0))),
		int(state.get("exploration", 0))
	]
	region_banner_panel.modulate.a = 1.0
	region_banner_panel.show()
	region_banner_timer = 2.6

	# 触发水墨区域名称浮现效果
	if region_title_panel != null:
		var region_name: String = str(region.get("name", region.get("id", "")))
		var region_type: String = _region_type_name(str(region.get("type", "wild")))
		var danger: String = _danger_text(int(region.get("danger", 0)))
		var subtitle := "%s  ·  %s" % [region_type, danger]
		region_title_panel.show_title(region_name, subtitle)

func _region_type_name(region_type: String) -> String:
	match region_type:
		"city":
			return "城池"
		"town":
			return "小镇"
		"sect":
			return "门派"
		_:
			return "野外"

func _danger_text(danger: int) -> String:
	if danger >= 4:
		return "险地"
	if danger >= 3:
		return "危险"
	if danger >= 2:
		return "谨慎"
	return "安全"

# ── 样式 ─────────────────────────────────────────────────
func _badge_style(tint: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(tint.r, tint.g, tint.b, 0.16)
	style.border_color = Color(tint.r, tint.g, tint.b, 0.42)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 4
	style.content_margin_right = 4
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	return style

func _prompt_chip_style(primary: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.075, 0.064, 0.044, 0.90 if primary else 0.72)
	style.border_color = Color(0.80, 0.60, 0.28, 0.66 if primary else 0.34)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_left = 5
	style.corner_radius_bottom_right = 5
	style.content_margin_left = 7
	style.content_margin_right = 9
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	return style

func _prompt_key_style(primary: bool) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.22, 0.15, 0.070, 0.92 if primary else 0.70)
	style.border_color = Color(0.95, 0.72, 0.32, 0.62 if primary else 0.34)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 3
	style.content_margin_right = 3
	style.content_margin_top = 1
	style.content_margin_bottom = 1
	return style

func _panel_style(bg: Color, border: Color, radius: int, margin: int) -> StyleBox:
	# HUD 需要稳定的可读性：深色半不透明底 + 细金边 + 柔和投影
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.set_border_width_all(1)
	style.set_corner_radius_all(radius)
	style.content_margin_left = margin
	style.content_margin_right = margin
	style.content_margin_top = margin - 2
	style.content_margin_bottom = margin - 2
	style.shadow_color = Color(0, 0, 0, 0.38)
	style.shadow_size = 8
	style.shadow_offset = Vector2(0, 2)
	return style

func _bar_background() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.02, 0.018, 0.014, 0.82)
	style.border_color = Color(0.46, 0.37, 0.22, 0.50)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style

func _bar_fill(base: Color, edge: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = base
	style.border_color = edge
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	return style
