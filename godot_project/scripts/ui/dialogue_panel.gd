extends Control
## 对话面板（NPC 对话与剧情交互）
class_name DialoguePanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")

var npc_data: Dictionary = {}
var title_label: Label
var body_label: Label
var meta_label: Label
var action_hint_label: Label
var next_step_label: Label
var relation_label: Label
var reputation_label: Label
var favor_bar: ProgressBar
var memory_label: Label
var rumor_label: Label
var portrait_texture: TextureRect
var history_rich_label: RichTextLabel
var story_choice_box: HBoxContainer
var talk_button: Button
var teach_button: Button
var quest_button: Button
var story_button: Button
var shop_button: Button
var forge_button: Button
var join_button: Button
var rest_button: Button
var close_button: Button
var talk_index := 0

# 叙事对话染色
var _is_story_dialogue := false
var _story_glow: ColorRect
var _auto_dialogue_timer: Timer
var _auto_dialogue_enabled := false
var _last_line: String = ""
var _last_speaker: String = ""

# 打字机效果
var _typewriter_timer: Timer
var _typewriter_target_text: String = ""
var _typewriter_index := 0
var _typewriter_active := false
var _typewriter_speed := 30.0  # 字符/秒

# 对话历史
var _history_lines: Array[Dictionary] = []

const NARRATIVE_BG_COLOR := Color(0.15, 0.08, 0.05, 0.85)
const NARRATIVE_BORDER_COLOR := Color(0.85, 0.60, 0.30, 0.5)
const STANDARD_BG_COLOR := Color(0.12, 0.10, 0.08, 0.80)

const FRIEND_COLOR := Color(0.58, 0.96, 0.74)
const NEUTRAL_COLOR := Color(0.98, 0.82, 0.45)
const HOSTILE_COLOR := Color(0.96, 0.38, 0.32)
const FRIEND_TONE_EMOJI := "（语气友好）"
const NEUTRAL_TONE_EMOJI := ""
const HOSTILE_TONE_EMOJI := "（语气冷淡）"

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	# 剧情引擎自举：StorySystemNode 在旧版本里没有任何实例化点，
	# 导致 region_enter / npc_talk / quest_completed 剧情、章节推进、结局全都不运行。
	# 对话面板在主场景启动时一定被创建，用它做幂等自举。
	var story_node_script: Variant = load("res://scripts/systems/story_system_node.gd")
	if story_node_script != null and get_tree() != null and story_node_script.has_method("ensure_instance"):
		story_node_script.call("ensure_instance", get_tree())
	_build()
	_build_story_glow()
	_build_auto_dialogue_timer()
	_build_typewriter_timer()
	if not LLMDirector.npc_line_ready.is_connected(_on_director_line_ready):
		LLMDirector.npc_line_ready.connect(_on_director_line_ready)

func show_npc(data: Dictionary) -> void:
	npc_data = data
	talk_index = 0
	var npc_display_name := str(npc_data.get("name", "NPC"))
	_last_speaker = npc_display_name
	# 生死状态：已逝 NPC 只留追思，不再推进好感/任务/交易
	var life_sys = SystemManager.get_system("npc_life")
	if life_sys != null and life_sys.has_method("is_npc_dead") and life_sys.is_npc_dead(npc_display_name):
		_history_lines.clear()
		_refresh_history_ui()
		title_label.text = "%s  ·  追思" % npc_display_name
		_clear_story_choice_buttons()
		_display_text("斯人已逝，唯余风声。故人旧事，且记在心里吧。", npc_display_name)
		show()
		return
	_history_lines.clear()
	_refresh_history_ui()
	var faction := GameData.get_faction_name(str(npc_data.get("faction", "none")))
	title_label.text = "%s  ·  %s" % [npc_display_name, faction]
	GameState.record_npc_interaction(npc_data, "talk")
	_update_meta()
	_set_portrait()
	_refresh_action_buttons()
	_clear_story_choice_buttons()
	_refresh_next_step()
	_set_next_line()
	show()

func close_panel() -> void:
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _build() -> void:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.05
	panel.anchor_top = 1.0
	panel.anchor_right = 0.95
	panel.anchor_bottom = 1.0
	panel.offset_left = 0
	panel.offset_top = -462
	panel.offset_right = 0
	panel.offset_bottom = -20
	panel.add_theme_stylebox_override("panel", _panel_style())
	add_child(panel)

	var root := HBoxContainer.new()
	root.add_theme_constant_override("separation", 14)
	panel.add_child(root)

	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(210, 250)
	portrait_frame.clip_contents = true
	portrait_frame.add_theme_stylebox_override("panel", _portrait_style())
	root.add_child(portrait_frame)

	portrait_texture = TextureRect.new()
	portrait_texture.custom_minimum_size = Vector2(198, 238)
	portrait_texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	portrait_texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	portrait_frame.add_child(portrait_texture)

	var box := VBoxContainer.new()
	box.custom_minimum_size = Vector2(586, 0)
	box.add_theme_constant_override("separation", 8)
	root.add_child(box)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 24)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.45))
	UI_ART.apply_label_shadow(title_label)
	box.add_child(title_label)

	meta_label = Label.new()
	meta_label.custom_minimum_size = Vector2(560, 34)
	UI_ART.apply_body_label(meta_label, 15)
	meta_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	box.add_child(meta_label)

	history_rich_label = RichTextLabel.new()
	history_rich_label.custom_minimum_size = Vector2(560, 50)
	history_rich_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	history_rich_label.bbcode_enabled = true
	history_rich_label.add_theme_font_size_override("normal_font_size", 13)
	history_rich_label.add_theme_color_override("default_color", Color(0.78, 0.74, 0.62))
	history_rich_label.scroll_active = true
	history_rich_label.scroll_following = true
	history_rich_label.fit_content = false
	box.add_child(history_rich_label)

	body_label = Label.new()
	body_label.custom_minimum_size = Vector2(560, 90)
	body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI_ART.apply_body_label(body_label, 20)
	box.add_child(body_label)

	# 「接下来做什么」——对话里必须始终有个明确的路标，否则玩家只剩空转
	next_step_label = Label.new()
	next_step_label.custom_minimum_size = Vector2(560, 40)
	next_step_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	UI_ART.apply_body_label(next_step_label, 15)
	next_step_label.add_theme_color_override("font_color", Color(0.86, 0.78, 0.52))
	box.add_child(next_step_label)

	story_choice_box = HBoxContainer.new()
	story_choice_box.add_theme_constant_override("separation", 8)
	story_choice_box.hide()
	box.add_child(story_choice_box)

	action_hint_label = Label.new()
	action_hint_label.custom_minimum_size = Vector2(560, 22)
	action_hint_label.clip_text = true
	action_hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	action_hint_label.add_theme_font_size_override("font_size", 14)
	action_hint_label.add_theme_color_override("font_color", Color(0.82, 0.76, 0.62))
	UI_ART.apply_label_shadow(action_hint_label, 0.55)
	box.add_child(action_hint_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_END
	actions.add_theme_constant_override("separation", 8)
	box.add_child(actions)

	talk_button = Button.new()
	talk_button.text = "闲谈"
	UI_ART.apply_button(talk_button)
	talk_button.pressed.connect(_talk)
	actions.add_child(talk_button)

	teach_button = Button.new()
	teach_button.text = "请教"
	UI_ART.apply_button(teach_button)
	teach_button.pressed.connect(_teach)
	actions.add_child(teach_button)

	quest_button = Button.new()
	quest_button.text = "任务"
	UI_ART.apply_button(quest_button)
	quest_button.pressed.connect(_quest)
	actions.add_child(quest_button)

	story_button = Button.new()
	story_button.text = "抉择"
	UI_ART.apply_button(story_button)
	story_button.pressed.connect(_story_choice)
	actions.add_child(story_button)

	shop_button = Button.new()
	shop_button.text = "交易"
	UI_ART.apply_button(shop_button)
	shop_button.pressed.connect(_shop)
	actions.add_child(shop_button)

	forge_button = Button.new()
	forge_button.text = "锻造"
	UI_ART.apply_button(forge_button)
	forge_button.pressed.connect(_open_forge)
	actions.add_child(forge_button)

	join_button = Button.new()
	join_button.text = "拜师"
	UI_ART.apply_button(join_button)
	join_button.pressed.connect(_join_faction)
	actions.add_child(join_button)

	rest_button = Button.new()
	rest_button.text = "住店"
	UI_ART.apply_button(rest_button)
	rest_button.pressed.connect(_rest)
	actions.add_child(rest_button)

	close_button = Button.new()
	close_button.text = "离开"
	UI_ART.apply_button(close_button)
	close_button.pressed.connect(close_panel)
	actions.add_child(close_button)

	var side_box := VBoxContainer.new()
	side_box.custom_minimum_size = Vector2(234, 250)
	side_box.add_theme_constant_override("separation", 9)
	root.add_child(side_box)

	var relation_title := Label.new()
	relation_title.text = "关系"
	relation_title.add_theme_font_size_override("font_size", 16)
	relation_title.add_theme_color_override("font_color", Color(0.96, 0.78, 0.40))
	UI_ART.apply_label_shadow(relation_title, 0.55)
	side_box.add_child(relation_title)

	relation_label = Label.new()
	relation_label.custom_minimum_size = Vector2(224, 24)
	relation_label.add_theme_font_size_override("font_size", 15)
	relation_label.add_theme_color_override("font_color", Color(0.88, 0.84, 0.72))
	relation_label.clip_text = true
	side_box.add_child(relation_label)

	favor_bar = ProgressBar.new()
	favor_bar.custom_minimum_size = Vector2(224, 14)
	favor_bar.min_value = 0
	favor_bar.max_value = 100
	favor_bar.show_percentage = false
	side_box.add_child(favor_bar)

	reputation_label = Label.new()
	reputation_label.custom_minimum_size = Vector2(224, 22)
	reputation_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	reputation_label.add_theme_font_size_override("font_size", 13)
	reputation_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.67))
	reputation_label.hide()
	side_box.add_child(reputation_label)

	var memory_title := Label.new()
	memory_title.text = "近期记忆"
	memory_title.add_theme_font_size_override("font_size", 16)
	memory_title.add_theme_color_override("font_color", Color(0.96, 0.78, 0.40))
	UI_ART.apply_label_shadow(memory_title, 0.55)
	side_box.add_child(memory_title)

	memory_label = Label.new()
	memory_label.custom_minimum_size = Vector2(224, 76)
	memory_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	memory_label.add_theme_font_size_override("font_size", 13)
	memory_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.67))
	side_box.add_child(memory_label)

	var rumor_title := Label.new()
	rumor_title.text = "江湖风声"
	rumor_title.add_theme_font_size_override("font_size", 16)
	rumor_title.add_theme_color_override("font_color", Color(0.96, 0.78, 0.40))
	UI_ART.apply_label_shadow(rumor_title, 0.55)
	side_box.add_child(rumor_title)

	rumor_label = Label.new()
	rumor_label.custom_minimum_size = Vector2(224, 52)
	rumor_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	rumor_label.add_theme_font_size_override("font_size", 13)
	rumor_label.add_theme_color_override("font_color", Color(0.78, 0.76, 0.67))
	side_box.add_child(rumor_label)

func _talk() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	GameState.record_npc_interaction(npc_data, "talk")
	_update_meta()
	_set_next_line()

## 对话里的「下一步」路标：告诉玩家此刻该去做什么、这个 NPC 有什么用
func _refresh_next_step() -> void:
	if next_step_label == null:
		return
	var npc_name := str(npc_data.get("name", ""))
	var lines: Array[String] = []
	var involvement := _npc_objective_involvement()
	if bool(involvement.get("is_target", false)):
		lines.append("▶ 眼前就是线索：%s——%s" % [str(involvement.get("quest_title", "")), str(involvement.get("action", ""))])
	var acceptable: Array[String] = []
	for quest in GameData.get_quests_for_npc(npc_name):
		if typeof(quest) != TYPE_DICTIONARY:
			continue
		var qid := str(quest.get("id", ""))
		if qid.is_empty():
			continue
		if bool(GameState.can_accept_quest(qid)):
			acceptable.append("【%s】" % str(quest.get("title", qid)))
	if not acceptable.is_empty():
		var shown: Array[String] = acceptable
		if shown.size() > 2:
			shown = shown.slice(0, 2)
		lines.append("▶ 可接：%s 点「任务」接下" % "、".join(shown))
	if not bool(involvement.get("is_target", false)):
		var story_hint := GameState.get_active_story_quest_hint()
		if not story_hint.is_empty():
			lines.append("▶ %s" % story_hint)
	var story: Variant = _story_system()
	if story != null and story.has_method("get_finale_attention_line"):
		var finale_line := str(story.get_finale_attention_line())
		if not finale_line.is_empty() and not _get_merged_story_choices(npc_name).is_empty():
			lines.append("▶ 此刻可做抉择：%s（点「抉择」）" % finale_line)
	if lines.is_empty():
		lines.append("▶ 下一步：找村长或捕快问清镇上的事，再按 J 看任务日志。")
	next_step_label.text = "\n".join(lines)

## 这个 NPC 是不是当前任务的未完成目标
func _npc_objective_involvement() -> Dictionary:
	var npc_name := str(npc_data.get("name", ""))
	var result := {"is_target": false, "quest_title": "", "action": ""}
	if npc_name.is_empty():
		return result
	for quest_id in GameState.active_quests.keys():
		var quest: Dictionary = GameData.get_quest(str(quest_id))
		if quest.is_empty():
			continue
		var progress: Dictionary = (GameState.active_quests[quest_id] as Dictionary).get("progress", {})
		for objective in quest.get("objectives", []):
			if typeof(objective) != TYPE_DICTIONARY:
				continue
			if str(objective.get("target", "")) != npc_name:
				continue
			var key := "%s:%s" % [str(objective.get("type", "")), npc_name]
			if int(progress.get(key, 0)) >= int(objective.get("count", 1)):
				continue
			result["is_target"] = true
			result["quest_title"] = str(quest.get("title", quest_id))
			result["action"] = str(objective.get("label", ""))
			return result
	return result


func _set_next_line() -> void:
	_clear_story_choice_buttons()
	var npc_name := str(npc_data.get("name", ""))
	var story_lines: Array = []
	var ss_node := GameState.story_system_node_ref
	if ss_node != null and ss_node.has_method("get_story_system"):
		var ss: Variant = ss_node.get_story_system()
		if ss != null and ss.has_method("get_contextual_dialogue_lines"):
			story_lines = ss.get_contextual_dialogue_lines(npc_name)
	if story_lines.is_empty():
		story_lines = GameData.get_dialogue_lines(npc_name)
	var daode_line := ""
	var choice_ack := ""
	if ss_node != null and ss_node.has_method("get_story_system"):
		var ss: Variant = ss_node.get_story_system()
		if ss != null:
			if ss.has_method("get_daode_reactive_line"):
				daode_line = ss.get_daode_reactive_line(npc_data)
			if ss.has_method("get_story_choice_acknowledgment"):
				choice_ack = ss.get_story_choice_acknowledgment(npc_name)
	var director_line := _sanitize_director_line(LLMDirector.generate_npc_line(npc_data, talk_index), npc_name)
	LLMDirector.request_live_npc_line(npc_data)
	if story_lines.is_empty():
		var fallback := director_line if not director_line.is_empty() else "江湖路远，少侠保重。"
		_display_text(fallback, npc_name)
		talk_index += 1
		return
	var line := str(story_lines[talk_index % story_lines.size()])
	if not daode_line.is_empty() and talk_index > 0:
		line = "%s（%s）" % [line, daode_line]
	if not choice_ack.is_empty():
		line = "%s\n%s" % [line, choice_ack]
	if not director_line.is_empty():
		line = "%s\n%s" % [director_line, line]
	if talk_index == 0:
		var memory_line := _opening_memory_line()
		if not memory_line.is_empty():
			line = "%s\n%s" % [memory_line, line]
	_display_text(line, npc_name)
	talk_index += 1


## 显示文本：先记录历史，再启动打字机
func _display_text(text: String, speaker: String) -> void:
	var colored := _color_text_by_affinity(text, speaker)
	_last_speaker = speaker
	_last_line = text
	var clean := colored.replace("\n", "").replace("（", "").replace("）", "")
	if not clean.strip_edges().is_empty():
		_history_lines.append({"speaker": speaker, "text": text, "color": _favor_color(GameState.get_npc_favor(speaker))})
	_refresh_history_ui()
	_start_typewriter(colored)


## 打字机效果：逐字显示
func _start_typewriter(full_text: String) -> void:
	if _typewriter_timer == null:
		body_label.text = full_text
		return
	_typewriter_active = true
	_typewriter_target_text = full_text
	_typewriter_index = 0
	body_label.text = ""
	var delay := 1.0 / maxf(_typewriter_speed, 1.0)
	_typewriter_timer.wait_time = delay
	_typewriter_timer.start()

func _build_typewriter_timer() -> void:
	_typewriter_timer = Timer.new()
	_typewriter_timer.one_shot = false
	_typewriter_timer.timeout.connect(_on_typewriter_tick)
	add_child(_typewriter_timer)

func _on_typewriter_tick() -> void:
	if _typewriter_index >= _typewriter_target_text.length():
		_typewriter_timer.stop()
		_typewriter_active = false
		return
	var remaining := _typewriter_target_text.length() - _typewriter_index
	var chars_this_tick := maxi(1, int(ceilf(remaining / 4.0)))
	_typewriter_index += chars_this_tick
	_typewriter_index = mini(_typewriter_index, _typewriter_target_text.length())
	body_label.text = _typewriter_target_text.substr(0, _typewriter_index)
	if _typewriter_index >= _typewriter_target_text.length():
		_typewriter_timer.stop()
		_typewriter_active = false


## 文本框完整显示（跳过打字机）
func _skip_typewriter() -> void:
	if not _typewriter_active:
		return
	_typewriter_timer.stop()
	_typewriter_active = false
	body_label.text = _typewriter_target_text
	_typewriter_index = _typewriter_target_text.length()


## 立即显示一条系统/动作反馈（同时记入对话历史）
func _say(text: String) -> void:
	_skip_typewriter()
	_last_line = text
	_history_lines.append({
		"speaker": _last_speaker,
		"text": text,
		"color": _favor_color(GameState.get_npc_favor(_last_speaker))
	})
	_refresh_history_ui()
	body_label.text = _fit_body_text(text)


## 刷新对话历史 RichTextLabel
func _refresh_history_ui() -> void:
	if history_rich_label == null:
		return
	var bb := "[color=#c4b89a]—— 对话历史 ——[/color]\n"
	var start := maxi(0, _history_lines.size() - 6)
	for i in range(start, _history_lines.size()):
		var entry: Dictionary = _history_lines[i]
		var s := str(entry.get("speaker", ""))
		var t := str(entry.get("text", ""))
		var c: Color = entry.get("color", Color(0.78, 0.74, 0.62))
		var hex := "#%s" % c.to_html(false)
		var display := t.replace("\n", " ").strip_edges()
		if display.length() > 60:
			display = display.substr(0, 60) + "…"
		bb += "[color=%s]%s：[/color]%s\n" % [hex, s, display]
	history_rich_label.text = bb


## 好感度染色文本
func _color_text_by_affinity(text: String, speaker: String) -> String:
	var favor := GameState.get_npc_favor(speaker)
	if favor >= 50:
		return "（语气热忱）%s" % text
	if favor <= -20:
		return text
	return text


func _on_director_line_ready(npc_name: String, line: String) -> void:
	if not visible or body_label == null:
		return
	if npc_name != str(npc_data.get("name", "")) or line.strip_edges().is_empty():
		return
	var cleaned := _sanitize_director_line(line.strip_edges(), npc_name)
	if cleaned.is_empty():
		return
	if cleaned == _last_line:
		return
	_display_text(cleaned, npc_name)


## 正文有固定高度（面板 372px 内要挤下标题/近况/正文/下一步/按钮），
## 一句长「风声」就可能把按钮挤出屏幕。这里按「可视行」做预算：每行约 28 字，
## 总共最多 4 行，超出的台词软截断，保证任何文本都不会撑破版面。
const BODY_CHARS_PER_VISUAL_LINE := 28
const BODY_MAX_VISUAL_LINES := 4

func _fit_body_text(raw: String) -> String:
	if raw.is_empty():
		return raw
	var logical: Array[String] = []
	for raw_line in raw.split("\n"):
		var text := raw_line.strip_edges()
		if not text.is_empty():
			logical.append(text)
	if logical.is_empty():
		return raw.substr(0, BODY_CHARS_PER_VISUAL_LINE - 1) + "…"
	# 从最后一行往前装：NPC 自己说的话永远优先保住，「风声/心绪」这类点缀先让位。
	var budget := BODY_MAX_VISUAL_LINES
	var kept: Array[String] = []
	for i in range(logical.size() - 1, -1, -1):
		var text := logical[i]
		var need := int(ceil(float(text.length()) / float(BODY_CHARS_PER_VISUAL_LINE)))
		if need > budget:
			var room := budget * BODY_CHARS_PER_VISUAL_LINE - 1
			if room <= 4:
				break
			text = text.substr(0, room) + "…"
			need = budget
		kept.push_front(text)
		budget -= need
		if budget <= 0:
			break
	if kept.is_empty():
		return raw.substr(0, BODY_CHARS_PER_VISUAL_LINE - 1) + "…"
	return "\n".join(kept)


## LLMDirector 的【风声】是拿世界事件拼出来的街谈：
## 「平安镇天色尚明，有人从洛阳城带来消息：初踏江湖，青冥山的轮廓在身后渐渐淡成一笔淡墨。」
## 前半是天气、后半是旁白散文（世界事件的 description），两个信息源挤在一句里，玩家读到的像故障文本。
## 这里把【风声】整行换成传闻表里的一条（StorySystem.get_rumor_hint，≤24 字、带地区），
## 【心绪】/【旧识】这类由 LLMDirector 按 NPC 手写的行保持不动。
const RUMOR_LINE_MAX := 24

func _sanitize_director_line(raw: String, npc_name: String) -> String:
	if raw.is_empty():
		return raw
	var kept: Array[String] = []
	var hint := ""
	var ss_node := GameState.story_system_node_ref
	if ss_node != null and ss_node.has_method("get_story_system"):
		var ss: Variant = ss_node.get_story_system()
		if ss != null and ss.has_method("get_rumor_hint"):
			hint = str(ss.get_rumor_hint("%s:%d:%s" % [npc_name, talk_index, GameState.current_region_id]))
	for raw_line in raw.split("\n"):
		var text := raw_line.strip_edges()
		if text.is_empty():
			continue
		if text.begins_with("【风声】"):
			if hint.is_empty():
				continue
			kept.append("【风声】%s" % hint.left(RUMOR_LINE_MAX))
			continue
		# 兜底：没带前缀但仍是「A，有人从B带来消息：C。」这种拼接句，直接丢
		if text.contains("带来消息：") and text.length() > RUMOR_LINE_MAX:
			continue
		kept.append(text)
	return "\n".join(kept)

func _update_meta() -> void:
	if meta_label == null:
		return
	var npc_name := str(npc_data.get("name", ""))
	var memory := GameState.get_npc_memory(npc_name)
	var parts: Array[String] = []
	var description := str(npc_data.get("description", ""))
	if not description.is_empty():
		parts.append(description)
	var personality := str(npc_data.get("personality", ""))
	if not personality.is_empty():
		parts.append("性格：%s" % personality)
	meta_label.text = "  |  ".join(parts)
	_update_relation_sidebar(npc_name, memory)

func _refresh_action_buttons() -> void:
	var available_actions: Array[String] = ["闲谈"]
	_set_button_state(talk_button, true, "换一句闲谈或听对方提起江湖风声")

	var teach_skills: Array = npc_data.get("teach_skills", [])
	var can_teach := not teach_skills.is_empty()
	_set_button_state(teach_button, can_teach, "可请教武学" if can_teach else "此人暂无可教武学")
	if can_teach:
		available_actions.append("请教")

	var quest_state := _quest_action_state()
	var quest_enabled := bool(quest_state.get("enabled", false))
	_set_button_state(quest_button, quest_enabled, str(quest_state.get("tooltip", "")))
	if quest_enabled:
		available_actions.append("任务")

	var story_choices := _get_merged_story_choices(str(npc_data.get("name", "")))
	var has_story_choice := not story_choices.is_empty()
	_set_button_state(story_button, has_story_choice, "可做剧情抉择" if has_story_choice else "暂无剧情抉择")
	if has_story_choice:
		available_actions.append("抉择")

	var sell_items: Array = npc_data.get("sell_items", [])
	var can_trade := not sell_items.is_empty()
	_set_button_state(shop_button, can_trade, "打开交易和修理服务" if can_trade else "此人不做买卖")
	if can_trade:
		available_actions.append("交易")

	var npc_name := str(npc_data.get("name", ""))
	var can_forge := can_trade and (npc_name.contains("铁匠") or str(npc_data.get("npc_type", "")) == "blacksmith")
	_set_button_state(forge_button, can_forge, "打开锻造面板" if can_forge else "此处不能锻造")
	if can_forge:
		available_actions.append("锻造")

	var join_state := _join_action_state()
	var join_enabled := bool(join_state.get("enabled", false))
	_set_button_state(join_button, join_enabled, str(join_state.get("tooltip", "")))
	if join_enabled:
		available_actions.append("拜师")

	var can_rest := _can_rest_here()
	_set_button_state(rest_button, can_rest, "住店休息并恢复状态" if can_rest else "这里不能住店")
	if can_rest:
		available_actions.append("住店")
	_set_button_state(close_button, true, "离开对话")

	if action_hint_label != null:
		action_hint_label.text = "可互动：%s" % " / ".join(available_actions)

func _set_button_state(button: Button, enabled: bool, tooltip: String) -> void:
	if button == null:
		return
	button.disabled = not enabled
	button.tooltip_text = tooltip

func _quest_action_state() -> Dictionary:
	var quests := GameData.get_quests_for_npc(str(npc_data.get("name", "")))
	if quests.is_empty():
		return {"enabled": false, "tooltip": "暂无可接任务"}
	var blocked_lines: Array[String] = []
	var completed_count := 0
	for quest in quests:
		var quest_data: Dictionary = quest
		var quest_id := str(quest_data.get("id", ""))
		if GameState.completed_quests.has(quest_id):
			completed_count += 1
			continue
		if GameState.active_quests.has(quest_id):
			return {"enabled": true, "tooltip": "任务进行中"}
		var block_reason := GameState.get_quest_block_reason(quest_id)
		if block_reason.is_empty():
			return {"enabled": true, "tooltip": "可接任务：%s" % str(quest_data.get("title", quest_id))}
		blocked_lines.append(block_reason)
	if completed_count >= quests.size():
		return {"enabled": false, "tooltip": "此人的委托已完成"}
	if not blocked_lines.is_empty():
		return {"enabled": true, "tooltip": "有任务线索，但条件未满足：%s" % str(blocked_lines[0])}
	return {"enabled": false, "tooltip": "暂无可推进任务"}

func _join_action_state() -> Dictionary:
	var faction_id := GameData.normalize_faction_id(str(npc_data.get("faction", "none")))
	if faction_id == "none" or not GameData.is_master_like_npc(npc_data):
		return {"enabled": false, "tooltip": "此人不是可拜师的门派掌门"}
	var player_faction := GameData.normalize_faction_id(str(GameState.player.get("faction", "none")))
	if player_faction != "none" and player_faction != faction_id:
		return {"enabled": false, "tooltip": "你已有门派，不能改拜%s" % GameData.get_faction_name(faction_id)}
	return {"enabled": true, "tooltip": "拜入%s并学习入门武学" % GameData.get_faction_name(faction_id)}

func _can_rest_here() -> bool:
	return str(npc_data.get("name", "")) == "平阿四" or bool(npc_data.get("can_rest", false))

func _update_relation_sidebar(npc_name: String, memory: Dictionary) -> void:
	if relation_label == null:
		return
	var relation := GameState.get_npc_relation_label(npc_name)
	var favor := int(memory.get("favor", 0))
	relation_label.text = "%s  %s" % [relation, _favor_tone(favor)]
	relation_label.add_theme_color_override("font_color", _favor_color(favor))
	favor_bar.value = clampi(favor + 50, 0, 100)
	_apply_favor_bar_style(favor)
	var memories: Array = memory.get("memories", [])
	var memory_lines: Array[String] = []
	var start: int = max(0, memories.size() - 3)
	for index in range(start, memories.size()):
		memory_lines.append(str(memories[index]))
	_add_reputation_line()
	if memory_lines.is_empty():
		memory_label.text = "尚无特别记忆。"
	else:
		memory_label.text = "\n".join(memory_lines)
	rumor_label.text = _short_rumor_text()

## 声望系统在场且该势力/地区有声望时，补一行「你在某势力：称号（声望 N）」，语气随阶层变化；缺失则隐藏。
func _add_reputation_line() -> void:
	if reputation_label == null:
		return
	if SystemManager == null:
		reputation_label.hide()
		return
	var rep: Node = SystemManager.get_system("reputation")
	if rep == null or not rep.has_method("has_faction"):
		reputation_label.hide()
		return
	var faction_id := _dialogue_reputation_faction_id(rep)
	if faction_id.is_empty() or not bool(rep.call("has_faction", faction_id)):
		reputation_label.hide()
		return
	var value := int(rep.call("get_value", faction_id))
	var tier := str(rep.call("get_tier", faction_id))
	var faction_name := str(rep.call("get_faction_name", faction_id))
	reputation_label.text = "你在%s：%s（声望 %d）%s" % [faction_name, tier, value, _reputation_tone_suffix(value)]
	reputation_label.add_theme_color_override("font_color", _reputation_tone_color(value))
	reputation_label.show()

## 对话声望归属：优先 NPC 门派，其次玩家门派，最后当前地区。
func _dialogue_reputation_faction_id(rep: Node) -> String:
	var direct := str(npc_data.get("faction", ""))
	if not direct.is_empty() and direct != "none":
		if bool(rep.call("has_faction", direct)):
			return direct
		var normalized := GameData.normalize_faction_id(direct)
		if bool(rep.call("has_faction", normalized)):
			return normalized
	var player_faction := str(GameState.player.get("faction", "none"))
	if not player_faction.is_empty() and player_faction != "none" and bool(rep.call("has_faction", player_faction)):
		return player_faction
	var region_id := str(GameState.current_region_id)
	if region_id.is_empty():
		return ""
	if bool(rep.call("has_faction", region_id)):
		return region_id
	var suffixes := ["_sect", "_valley", "_inn", "_pavilion"]
	for suffix in suffixes:
		if region_id.ends_with(suffix):
			var base := region_id.substr(0, region_id.length() - suffix.length())
			if bool(rep.call("has_faction", base)):
				return base
	return ""

func _reputation_tone_suffix(value: int) -> String:
	if value <= 0:
		return "（语气颇为冷淡）"
	if value < 1500:
		return "（语气不冷不热）"
	return "（言语间透着几分热络）"

func _reputation_tone_color(value: int) -> Color:
	return HOSTILE_COLOR if value <= 0 else (NEUTRAL_COLOR if value < 1500 else FRIEND_COLOR)

func _favor_tone(favor: int) -> String:
	if favor >= 90:
		return "生死之交，愿意托底"
	if favor >= 70:
		return "引为知己，言无不尽"
	if favor >= 50:
		return "称兄道弟，语气熟络"
	if favor >= 30:
		return "渐渐信你，愿意多说"
	if favor >= 10:
		return "略有信任，不再设防"
	if favor >= 0:
		return "正在观望，话留三分"
	if favor >= -30:
		return "心存芥蒂，语气生硬"
	return "视你若仇，冷眼相向"

func _favor_color(favor: int) -> Color:
	if favor >= 50:
		return FRIEND_COLOR
	if favor >= 0:
		return NEUTRAL_COLOR
	return HOSTILE_COLOR

func _apply_favor_bar_style(favor: int) -> void:
	if favor_bar == null:
		return
	var fill := StyleBoxFlat.new()
	fill.bg_color = _favor_color(favor)
	fill.corner_radius_top_left = 4
	fill.corner_radius_top_right = 4
	fill.corner_radius_bottom_left = 4
	fill.corner_radius_bottom_right = 4
	favor_bar.add_theme_stylebox_override("fill", fill)

func _short_rumor_text() -> String:
	var events := GameState.get_recent_world_events(2)
	if events.is_empty():
		return "暂无新的江湖传闻。"
	var lines: Array[String] = []
	for event in events:
		var entry: Dictionary = event
		var title := str(entry.get("title", "传闻"))
		var region := str(entry.get("region_name", ""))
		if region.is_empty():
			lines.append(title)
		else:
			lines.append("%s：%s" % [region, title])
	return "\n".join(lines)

func _opening_memory_line() -> String:
	var npc_name := str(npc_data.get("name", ""))
	var memory := GameState.get_npc_memory(npc_name)
	var talk_count := int(memory.get("talk_count", 0))
	var relation := GameState.get_npc_relation_label(npc_name)
	if talk_count <= 1:
		return "【初识】对方还在观察你的来意。"
	if relation == "挚友" or relation == "知己":
		return "【%s】%s 对你已少了几分戒心。" % [relation, npc_name]
	if relation == "好友" or relation == "朋友":
		return "【%s】%s 认得你，语气比从前熟络。" % [relation, npc_name]
	if relation == "疏远" or relation == "敌视":
		return "【%s】%s 看你的眼神并不友善。" % [relation, npc_name]
	return "【%s】%s 记得你来过。" % [relation, npc_name]

func _set_portrait() -> void:
	if portrait_texture == null:
		return
	var portrait_tex := GameData.get_npc_portrait_texture(str(npc_data.get("name", "")))
	if portrait_tex == null:
		portrait_texture.texture = null
		return
	portrait_texture.texture = portrait_tex

func _teach() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	var skills: Array = npc_data.get("teach_skills", [])
	if skills.is_empty():
		_say("%s 摇了摇头：我没有可教你的武学。" % str(npc_data.get("name", "对方")))
		return
	var skill_id := str(skills[0])
	var level := GameState.learn_skill(skill_id, 1)
	GameState.record_npc_interaction(npc_data, "teach")
	_update_meta()
	_say("%s 指点了你一番，%s 提升到 %d 级。" % [
		str(npc_data.get("name", "对方")),
		GameData.get_skill_name(skill_id),
		level
	])
	EventBus.emit_toast("学会/提升：%s" % GameData.get_skill_name(skill_id))

func _quest() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	var quests := GameData.get_quests_for_npc(str(npc_data.get("name", "")))
	if quests.is_empty():
		_say("%s 暂时没有事情托付给你。" % str(npc_data.get("name", "对方")))
		return
	var blocked_lines: Array[String] = []
	for quest in quests:
		var quest_id := str(quest.get("id", ""))
		if GameState.completed_quests.has(quest_id):
			continue
		if GameState.active_quests.has(quest_id):
			_say(GameState.get_quest_brief_text(quest_id, "任务进行中"))
			return
		var block_reason := GameState.get_quest_block_reason(quest_id)
		if not block_reason.is_empty():
			blocked_lines.append("【%s】%s" % [str(quest.get("title", quest_id)), block_reason])
			continue
		GameState.accept_quest(quest_id)
		GameState.record_npc_interaction(npc_data, "quest_accept")
		_update_meta()
		_refresh_action_buttons()
		_refresh_next_step()
		_say(GameState.get_quest_brief_text(quest_id, "接下任务"))
		return
	if not blocked_lines.is_empty():
		_say("%s 沉吟片刻：眼下还不到时候。\n%s" % [
			str(npc_data.get("name", "对方")),
			"\n".join(blocked_lines.slice(0, 3))
		])
		return
	var completed_titles: Array[String] = []
	for quest in quests:
		var quest_id := str(quest.get("id", ""))
		if GameState.completed_quests.has(quest_id):
			completed_titles.append(str(quest.get("title", quest_id)))
	var completed_text := "、".join(completed_titles) if not completed_titles.is_empty() else "这些委托"
	_say("%s 点点头：%s已经办妥。\n%s" % [
		str(npc_data.get("name", "对方")),
		completed_text,
		GameState.get_active_story_quest_hint()
	])

func _story_choice() -> void:
	_skip_typewriter()
	var choices := _get_merged_story_choices(str(npc_data.get("name", "")))
	if choices.is_empty():
		_clear_story_choice_buttons()
		_say("%s 低声道：眼下还没有必须落子的抉择。" % str(npc_data.get("name", "对方")))
		return
	_clear_story_choice_buttons()
	var lines: Array[String] = ["这一步会改变后续江湖风声。"]
	for choice in choices:
		var choice_data: Dictionary = choice
		var choice_id := str(choice_data.get("id", ""))
		var button := Button.new()
		button.text = str(choice_data.get("title", "抉择"))
		button.tooltip_text = str(choice_data.get("description", ""))
		UI_ART.apply_button(button)
		button.pressed.connect(func() -> void:
			_choose_story_choice(choice_id)
		)
		story_choice_box.add_child(button)
		lines.append("【%s】%s" % [str(choice_data.get("title", "")), str(choice_data.get("description", ""))])
	story_choice_box.show()
	_say("\n".join(lines))

func _choose_story_choice(choice_id: String) -> void:
	if choice_id.is_empty():
		return
	var accepted := GameState.choose_story_branch(choice_id)
	var story: Variant = _story_system()
	if story != null and not accepted:
		# 「投效朝廷 / 赶尽杀绝 / 倒戈投敌」只在 StorySystem 里定义
		accepted = bool(story.choose_story_branch(choice_id))
	elif story != null and accepted:
		# GameState 版本只写 flag，不接尾声任务 —— 由 StorySystem 补上这半环
		story.apply_choice_followup(choice_id)
	_skip_typewriter()
	_clear_story_choice_buttons()
	_update_meta()
	_refresh_action_buttons()
	_refresh_next_step()
	if accepted:
		_say("你做出了抉择。\n%s" % GameState.get_world_event_summary(1))
	else:
		_say("这一步已经无从更改。")


## 合并两处剧情抉择定义，按 id 去重（GameState 优先，它是玩家面板的主表）
func _get_merged_story_choices(npc_name: String) -> Array:
	var merged: Array = []
	var seen := {}
	for choice in GameState.get_available_story_choices(npc_name):
		var cid := str((choice as Dictionary).get("id", ""))
		if seen.has(cid):
			continue
		seen[cid] = true
		merged.append(choice)
	var story: Variant = _story_system()
	if story != null:
		for choice in story.get_available_story_choices(npc_name):
			var cid := str((choice as Dictionary).get("id", ""))
			if seen.has(cid):
				continue
			seen[cid] = true
			merged.append(choice)
	return merged


## StorySystem 是 RefCounted（不是 Node），这里不能标 Node 返回类型，否则 return 时会类型报错
func _story_system():
	if GameState == null:
		return null
	var node: Variant = GameState.get("story_system_node_ref")
	if node == null or not node.has_method("get_story_system"):
		return null
	return node.get_story_system()

func _shop() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	var sell_items: Array = npc_data.get("sell_items", [])
	if sell_items.is_empty():
		_say("%s 不做买卖。" % str(npc_data.get("name", "对方")))
		return
	GameState.record_npc_interaction(npc_data, "trade")
	hide()
	EventBus.emit_shop_requested(npc_data)

func _open_forge() -> void:
	_clear_story_choice_buttons()
	hide()
	EventBus.emit_toast("你走到铁砧前，准备开炉锻造")
	if Engine.get_main_loop() != null and Engine.get_main_loop().root.has_node("/root/Main/ForgePanel"):
		Engine.get_main_loop().root.get_node("/root/Main/ForgePanel").show_panel()
	else:
		# Fallback: try to find ForgePanel anywhere in the scene tree
		var main: Node = Engine.get_main_loop().root.get_node("/root/Main") if Engine.get_main_loop() != null else null
		if main != null and main.has_node("ForgePanel"):
			main.get_node("ForgePanel").show_panel()
		else:
			EventBus.emit_toast("锻造面板未加载")

func _join_faction() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	var faction_id := GameData.normalize_faction_id(str(npc_data.get("faction", "none")))
	if faction_id == "none" or not GameData.is_master_like_npc(npc_data):
		_say("%s 不是可拜师的门派掌门。" % str(npc_data.get("name", "对方")))
		return
	if GameState.join_faction(faction_id):
		GameState.record_npc_interaction(npc_data, "join")
		_update_meta()
		_refresh_action_buttons()
		_say("你拜入%s门下。" % GameData.get_faction_name(faction_id))
	else:
		_say("拜师未成。")

func _rest() -> void:
	_clear_story_choice_buttons()
	_skip_typewriter()
	if not _can_rest_here():
		_say("这里不能住店休息。")
		return
	if GameState.rest(12):
		GameState.record_npc_interaction(npc_data, "rest")
		_update_meta()
		_refresh_action_buttons()
		_say("你在客栈歇下，醒来时精神恢复。")
	else:
		_say("银两不足，住不了店。")

func _clear_story_choice_buttons() -> void:
	if story_choice_box == null:
		return
	for child in story_choice_box.get_children():
		child.queue_free()
	story_choice_box.hide()


func _panel_style() -> StyleBox:
	return UI_ART.panel_texture_style(Vector4(18, 14, 18, 14))

func _portrait_style() -> StyleBox:
	return UI_ART.panel_texture_style(Vector4(6, 6, 6, 6))

# ============================================================
# 叙事对话染色系统
# ============================================================

func _build_story_glow() -> void:
	# 全屏叙事晕染色
	_story_glow = ColorRect.new()
	_story_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_story_glow.color = Color(0.0, 0.0, 0.0, 0.0)
	_story_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_story_glow.visible = false
	add_child(_story_glow)
	move_child(_story_glow, 0)

## 设置叙事对话模式（重要剧情对话启用）
func set_story_mode(enabled: bool, title: String = "") -> void:
	_is_story_dialogue = enabled
	if enabled:
		if title.is_empty():
			title = "重要剧情"
		EventBus.emit_toast("【%s】" % title)
		# 全屏染色
		_story_glow.visible = true
		var tween := create_tween()
		tween.tween_property(_story_glow, "color", Color(0.85, 0.60, 0.30, 0.12), 0.6).set_ease(Tween.EASE_OUT)
		# 面板边框染色
		var panel_node: PanelContainer = _get_panel_node()
		if panel_node != null:
			var border_style := StyleBoxFlat.new()
			border_style.bg_color = NARRATIVE_BG_COLOR
			border_style.border_color = NARRATIVE_BORDER_COLOR
			border_style.border_width_left = 2
			border_style.border_width_right = 2
			border_style.border_width_top = 2
			border_style.border_width_bottom = 2
			border_style.corner_radius_top_left = 8
			border_style.corner_radius_top_right = 8
			border_style.corner_radius_bottom_left = 8
			border_style.corner_radius_bottom_right = 8
			panel_node.add_theme_stylebox_override("panel", border_style)
	else:
		# 恢复标准样式
		_story_glow.visible = false
		_story_glow.color = Color(0.0, 0.0, 0.0, 0.0)
		var panel_node: PanelContainer = _get_panel_node()
		if panel_node != null:
			panel_node.add_theme_stylebox_override("panel", _panel_style())

## 根据剧情状态自动切换叙事模式
func _update_story_mode_for_npc(npc_name: String) -> void:
	var ss: Variant = null
	if Engine.has_singleton("GameState"):
		ss = Engine.get_singleton("GameState").get("story_system")
	if ss == null:
		ss = load("res://scripts/systems/story_system.gd").new(GameState)
	if ss == null:
		return
	var dialogue: Variant = ss.get_branch_dialogue(npc_name) if ss.has_method("get_branch_dialogue") else {}
	var is_story: bool = bool(dialogue.get("is_story", false))
	if is_story:
		set_story_mode(true, "剧情对话 - %s" % npc_name)
	else:
		set_story_mode(false)

func _get_panel_node() -> PanelContainer:
	# 从子节点中查找第一个 PanelContainer
	for child in get_children():
		if child is PanelContainer:
			return child
	return null

# ============================================================
# 自动对话模式
# ============================================================

func _build_auto_dialogue_timer() -> void:
	_auto_dialogue_timer = Timer.new()
	_auto_dialogue_timer.wait_time = 2.5  # 默认2.5秒后自动继续
	_auto_dialogue_timer.one_shot = true
	_auto_dialogue_timer.timeout.connect(_on_auto_dialogue_tick)
	add_child(_auto_dialogue_timer)

## 设置自动对话模式（NPC自动说话）
func set_auto_dialogue(enabled: bool) -> void:
	_auto_dialogue_enabled = enabled
	if not enabled:
		_auto_dialogue_timer.stop()

func _on_auto_dialogue_tick() -> void:
	if not _auto_dialogue_enabled or not visible:
		return
	# 自动推进到下一句
	if talk_index > 0:
		_talk()

## 显示带自动推进的对话序列
func show_auto_sequence(lines: Array[String], npc: Dictionary) -> void:
	_auto_dialogue_enabled = true
	show_npc(npc)
	# 用自动推进模式逐句显示
	_set_auto_sequence_lines(lines)

var _auto_sequence_lines: Array[String] = []
var _auto_sequence_index := 0

func _set_auto_sequence_lines(lines: Array[String]) -> void:
	_auto_sequence_lines = lines
	_auto_sequence_index = 0
	_show_next_auto_line()

func _show_next_auto_line() -> void:
	if _auto_sequence_index >= _auto_sequence_lines.size():
		_auto_dialogue_enabled = false
		return
	_say(_auto_sequence_lines[_auto_sequence_index])
	_auto_sequence_index += 1
	# 启动自动推进计时器
	_auto_dialogue_timer.wait_time = max(1.0, min(4.0, body_label.text.length() * 0.04))
	_auto_dialogue_timer.start()
