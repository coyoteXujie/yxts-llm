extends Control
## 结局面板
class_name EndingPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PANEL_ANIM := preload("res://scripts/ui/panel_anim.gd")

signal ng_plus_requested()

var title_label: Label
var body_label: Label
var body_scroll: ScrollContainer
var decision_label: Label
var decision_scroll: ScrollContainer
var epitaph_label: Label
var ng_plus_button: Button

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()

func show_ending(ending: Dictionary) -> void:
	title_label.text = str(ending.get("title", "江湖尾声"))
	body_label.text = str(ending.get("description", "你的江湖故事暂告一段落。"))
	# 拼接回溯文本：先用 _build_decision_echo() 生成旧版抉择回溯，再附加新版 recap
	var recall := _build_decision_echo()
	var recap: Array = ending.get("recap_lines", [])
	if not recap.is_empty():
		if not recall.is_empty():
			recall += "\n\n"
		recall += "\n".join(recap)
	decision_label.text = recall
	epitaph_label.text = str(ending.get("epitaph", ""))
	if ng_plus_button != null:
		# 旧版调用 GameState.has_ng_plus_snapshot()——该方法不存在，结局面板一弹出就 SCRIPT ERROR，
		# 直接看 flags 里有没有 NG+ 快照即可（save_ng_plus_snapshot 写入的就是 game_flags["ng_plus_snapshot"]）。
		ng_plus_button.visible = GameState.game_flags.has("ng_plus_snapshot")
	PANEL_ANIM.open(self)
	GameState.set_mode(GameState.Mode.ENDING)

func _build_decision_echo() -> String:
	var flags: Dictionary = GameState.game_flags
	var parts: Array[String] = []

	if flags.has("story_epilogue_mercy") and bool(flags["story_epilogue_mercy"]):
		parts.append("你选择了〈清算有度〉——封存旧案，\n只清点首恶和铁证，给被胁迫者留一条回头路。")
	elif flags.has("story_epilogue_reckoning") and bool(flags["story_epilogue_reckoning"]):
		parts.append("你选择了〈追剿残影〉——趁势清剿暗影司残部，\n宁可翻出旧怨，也不让暗处再蛰伏。")

	if flags.has("story_conclave_public") and bool(flags["story_conclave_public"]):
		parts.append("在武林夜议前，你选择公开断令证据，\n换取七派正道信任。")
	elif flags.has("story_conclave_secret") and bool(flags["story_conclave_secret"]):
		parts.append("在武林夜议前，你选择暂压断令，\n沿苏家旧账暗中追查。")
	elif flags.has("story_conclave_betray") and bool(flags["story_conclave_betray"]):
		parts.append("在武林夜议前，你选择倒戈投敌，\n把断令证据卖给了暗影司。")

	var daode := int(GameState.player.get("daode", 0))
	var daode_tier_label := ""
	if daode >= 80:
		daode_tier_label = "正气凛然"
	elif daode >= 50:
		daode_tier_label = "侠义心肠"
	elif daode >= 20:
		daode_tier_label = "行事端正"
	elif daode > -20:
		daode_tier_label = "中立"
	elif daode > -50:
		daode_tier_label = "行事偏激"
	elif daode > -80:
		daode_tier_label = "歹毒狠辣"
	else:
		daode_tier_label = "罪大恶极"
	parts.append("你最终的名望在江湖上被称为：「%s」（%+d）" % [daode_tier_label, daode])

	return "\n\n".join(parts)

func close_panel() -> void:
	PANEL_ANIM.close(self)
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.02, 0.018, 0.014, 0.78)
	add_child(shade)

	var panel := PanelContainer.new()
	# 正文/回溯都改成滚动区后内容变高，面板一并加高（720 高的屏仍留上下边距）
	panel.position = Vector2(252, 36)
	panel.size = Vector2(776, 648)
	panel.add_theme_stylebox_override("panel", UI_ART.panel_texture_style(Vector4(40, 32, 40, 28)))
	add_child(panel)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 12)
	panel.add_child(box)

	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI_ART.apply_title(title_label)
	box.add_child(title_label)

	var divider := ColorRect.new()
	divider.custom_minimum_size = Vector2(680, 1)
	divider.color = Color(0.72, 0.54, 0.24, 0.55)
	box.add_child(divider)

	body_label = Label.new()
	body_label.custom_minimum_size = Vector2(672, 0)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI_ART.apply_body_label(body_label, 18)

	decision_label = Label.new()
	decision_label.custom_minimum_size = Vector2(672, 0)
	decision_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	decision_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	UI_ART.apply_body_label(decision_label, 14)
	decision_label.add_theme_color_override("font_color", Color(0.72, 0.64, 0.52))

	epitaph_label = Label.new()
	epitaph_label.custom_minimum_size = Vector2(672, 0)
	epitaph_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	epitaph_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI_ART.apply_body_label(epitaph_label, 19)
	epitaph_label.add_theme_color_override("font_color", Color(0.86, 0.74, 0.48))

	# 正文/回溯/题跋放进同一个滚动区：两个独立滚动条互相抢高度，
	# 会把回溯最后一行卡在边界上被裁掉半截（300+ 字的结尾最难看的正是这里）。
	var story_box := VBoxContainer.new()
	story_box.add_theme_constant_override("separation", 14)
	story_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	story_box.add_child(body_label)
	story_box.add_child(decision_label)
	story_box.add_child(epitaph_label)

	body_scroll = ScrollContainer.new()
	body_scroll.custom_minimum_size = Vector2(688, 420)
	body_scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body_scroll.add_child(story_box)
	box.add_child(body_scroll)
	decision_scroll = null

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)

	var close_button := Button.new()
	close_button.text = "重归江湖"
	close_button.custom_minimum_size = Vector2(160, 44)
	UI_ART.apply_button(close_button)
	close_button.pressed.connect(close_panel)
	actions.add_child(close_button)

	ng_plus_button = Button.new()
	ng_plus_button.text = "开启新周目"
	ng_plus_button.custom_minimum_size = Vector2(160, 44)
	UI_ART.apply_button(ng_plus_button)
	ng_plus_button.visible = false
	ng_plus_button.pressed.connect(_on_ng_plus_pressed)
	actions.add_child(ng_plus_button)

func _on_ng_plus_pressed() -> void:
	ng_plus_requested.emit()
	PANEL_ANIM.close(self)


