extends Control
class_name OpeningNarrativePanel

## 开场叙事面板 — 12段+打字机效果+章节标记视觉效果
##
## 结构：
##   [章节标头] → 序章·青冥初雪 / 白银之兴 / 白金之乱 / 暗影司 / 铁剑传人
##   [叙事段落] → 12段推进
##   [打字机逐字] → 35ms/字
##   [视觉反馈] → 章节标记出现时背景闪烁

const UI_ART := preload("res://scripts/ui/ui_art.gd")
const PANEL_ANIM := preload("res://scripts/ui/panel_anim.gd")

signal narrative_finished()

var body_label: Label
var continue_button: Button
var progress_label: Label
var chapter_label: Label
var subtitle_label: Label
var current_index := 0
var paragraphs: Array[Dictionary] = []
var _backdrop: TextureRect
var _vignette: ColorRect
var _title_label: Label
var _panel_container: PanelContainer
var _chapter_separator: HSeparator
var _chapter_glow: ColorRect
var _ink_wash: ColorRect
var _ink_wash_mat: ShaderMaterial
var _bottom_prompt: Label
var _start_prompt: Label
var _prompt_tween: Tween

# 打字机状态
var _typing_index := 0
var _full_text := ""
var _typing_timer: Timer
var _is_typing := false

# 进入叙事前的模式，读完要还原（不能一律钉在 MENU）
var _mode_before: int = -1
# 战斗/对话中触发的章节过渡先挂起，等回到探索再演，否则会把战斗打断
var _pending_transition: Dictionary = {}

# 章节过渡与开场共用同一个 panel / 同一个 paragraphs 变量。
# 旧版过渡直接覆盖 paragraphs，若玩家还没读完开场（例如开场期间练功升级触发章节推进），
# 开场就会永久丢失、进度条还会显示「5/16 混着过渡正文」。这里在过渡前做快照，读完再rehydrate。
var _transition_active := false
var _saved_paragraphs: Array[Dictionary] = []
var _saved_index := 0
var _saved_is_opening := false

# 22ms 每字：35ms 时一屏 200 字要等 7 秒，玩家会以为卡住而狂点（狂点只显示全文，不翻页）。
const TYPING_INTERVAL := 0.022

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	if not EventBus.mode_changed.is_connected(_on_mode_changed):
		EventBus.mode_changed.connect(_on_mode_changed)
	_build()
	_setup_typing_timer()

func _on_mode_changed(next_mode: int) -> void:
	if _pending_transition.is_empty():
		return
	if next_mode != int(GameState.Mode.EXPLORE):
		return
	var pending := _pending_transition
	_pending_transition = {}
	_do_chapter_transition(str(pending.get("title", "")), str(pending.get("narrative", "")), str(pending.get("subtitle", "")))

## 叙事期间的模式处理：记下原模式，只在非战斗/对话时才切到 MENU。
## 旧版无条件 set_mode(MENU)，导致升级触发的章节过渡会把正在进行的战斗强制中断。
func _enter_story_mode() -> void:
	_mode_before = int(GameState.mode)
	if _mode_before == int(GameState.Mode.COMBAT) or _mode_before == int(GameState.Mode.DIALOGUE):
		return
	GameState.set_mode(GameState.Mode.MENU)

func _exit_story_mode() -> void:
	var restore := _mode_before
	_mode_before = -1
	if restore < 0:
		return
	if int(GameState.mode) != int(GameState.Mode.MENU):
		return
	GameState.set_mode(restore as GameState.Mode)

func _setup_typing_timer() -> void:
	_typing_timer = Timer.new()
	_typing_timer.wait_time = TYPING_INTERVAL
	_typing_timer.one_shot = false
	_typing_timer.timeout.connect(_on_typing_tick)
	add_child(_typing_timer)

func _on_typing_tick() -> void:
	if _typing_index >= _full_text.length():
		_typing_timer.stop()
		_is_typing = false
		body_label.text = _full_text
		continue_button.disabled = false
		return
	# 逐字追加 + 打字机音效（每2字播一次，避免太密）
	_typing_index += 1
	body_label.text = _full_text.left(_typing_index)
	if _typing_index % 2 == 0:
		AudioManager.play_sfx("typewriter")

func show_panel(player_name: String) -> void:
	if _title_label == null:
		_build()
		_setup_typing_timer()
	_transition_active = false
	_saved_paragraphs = []
	_saved_index = 0
	_saved_is_opening = false
	paragraphs = _build_paragraphs(player_name)
	current_index = 0
	_show_current_paragraph()
	PANEL_ANIM.fade_in(self)
	_cinematic_reveal()
	_enter_story_mode()
	# 在 headless/测试模式下叙事立即结束
	if DisplayServer.get_name() == "headless":
		_exit_story_mode()
		narrative_finished.emit()

## 章节过渡叙事：story_system_node._show_chapter_transition 会调用这里。
## 旧版没有这个函数，章节推进只弹一条 toast，data/story_chapters.json 里每章写的
## opening_narrative 因此从未真正演出过——玩家感觉「剧情跳章」的根因之一。
func show_chapter_transition(title: String, narrative: String, subtitle: String = "") -> void:
	# 战斗/对话中不要插播章节叙事：既会打断战斗，也会把 mode 打乱。
	if int(GameState.mode) == int(GameState.Mode.COMBAT) or int(GameState.mode) == int(GameState.Mode.DIALOGUE):
		_pending_transition = {"title": title, "narrative": narrative, "subtitle": subtitle}
		return
	_do_chapter_transition(title, narrative, subtitle)

func _do_chapter_transition(title: String, narrative: String, subtitle: String = "") -> void:
	if _title_label == null:
		_build()
		_setup_typing_timer()
	# 先给「开场是否还在演」拍快照：过渡演完要原样接回去。
	# 若当前本身就是过渡（连续推进两章），不覆盖已有快照。
	if not _transition_active and not paragraphs.is_empty() and visible:
		_saved_paragraphs = paragraphs.duplicate(true)
		_saved_index = current_index
		_saved_is_opening = true
	elif not _transition_active:
		_saved_paragraphs = []
		_saved_index = 0
		_saved_is_opening = false
	_transition_active = true
	var built: Array[Dictionary] = []
	built.append({
		"type": "chapter_marker",
		# 过渡页的副标题从 story_chapters.json 的章节 subtitle 取，不再写死「江湖又翻过一页」。
		"text": title if not title.is_empty() else "新的一章",
		"subtitle": subtitle if not subtitle.is_empty() else "江湖又翻过一页"
	})
	var lines := narrative.split("\n", false)
	var chunk := ""
	for line in lines:
		var trimmed := str(line).strip_edges()
		if trimmed.is_empty():
			continue
		# 逐句拼但保留换行：旧版把所有句子首尾相连成一条 140 字的长串，
		# 而 WordSmart 换行只在词边界断行，中文没有空格 → 整段被当成一个「超长单词」，
		# 会横向顶出面板边框（实测字符一直画到屏幕右缘）。
		chunk += (trimmed + "\n")
		# 每屏 140 字：正文框 800 宽 × 20 号字约 40 字/行、可放 8 行，
		# 旧版 90 字一屏会把一段完整的章节开场切成七八屏，读起来像卡带。
		if chunk.length() >= 140:
			built.append({"type": "narrative", "text": chunk.strip_edges()})
			chunk = ""
	if not chunk.strip_edges().is_empty():
		built.append({"type": "narrative", "text": chunk.strip_edges()})
	paragraphs = built
	current_index = 0
	_show_current_paragraph()
	PANEL_ANIM.fade_in(self)
	_cinematic_reveal()
	_enter_story_mode()
	if DisplayServer.get_name() == "headless":
		_exit_story_mode()
		narrative_finished.emit()


func _build_paragraphs(player_name: String) -> Array[Dictionary]:
	# 10 屏：4 张章节卡 + 6 段正文。
	# 旧版 4 卡 + 12 段 = 16 屏，进游戏要连点 16 次，第一分钟全在点「继续」。
	# 这里只压屏数、不删信息：师门告别（铁剑/半枚玉佩/「江湖不是山中」）、
	# 白金之乱与暗影司的来龙去脉、平安镇眼前三件可执行的事，全部保留。
	return [
		# ====== 章节卡 1/4 ======
		{
			"type": "chapter_marker",
			"text": "序章 · 初入江湖",
			"subtitle": "青冥山 · 下山之日"
		},
		# 1. 下山（原「青冥山上」+「下山之日」）
		{
			"type": "narrative",
			"text": "你自幼随师父「青云老人」隐居青冥山，晨雾里扎马，暮色里练剑。师父从不提你的身世，只偶尔轻声叹息。\n下山那日，山门前银杏正黄。他从匣中取出一柄旧铁剑：「剑是旧的，刃还在。」\n又从怀中摸出半枚玉佩塞进你掌心：「这是你襁褓中所系。想弄清来处，就去洛阳。」\n你低头看那玉佩——花纹残缺，像是某种标记的一半。"
		},
		# 2. 叮嘱与旧伤（原「师父的叮嘱」+「师父的背影」）
		{
			"type": "narrative",
			"text": "「另一半在何处？」你问。\n师父没有回答，转身走向山门，风掀起他灰白的衣角——你看见他肩头一道很深的旧剑伤。\n那伤口的形状，你后来才知道是朝廷禁军的制式长剑留下的。\n「江湖不是山中，人心比拳脚更难防。行侠仗义，先从眼前人起。」\n他背过身去扫地，像是把二十年一起扫进了落叶里。"
		},
		# ====== 章节卡 2/4 ======
		{
			"type": "chapter_marker",
			"text": "白银之兴",
			"subtitle": "二十年前 · 江湖黄金时代"
		},
		# 3. 白银时代与白金世家（原 5+6）
		{
			"type": "narrative",
			"text": "二十年前的江湖，是另一番气象：七派和睦，武林盟坐镇洛阳，更有白金世家富可敌国。\n他们不擅武功，却掌着一门失传的冶炼术——所铸兵器锋锐无匹，人称「白金之利，可断金石」。\n家主白鹤年豪爽好施，七派有求必应；每座城都有他家商铺，每条商路都有他家耳目。\n可树大招风：那卷冶炼秘谱，引来了朝堂与暗处的觊觎。白银时代的落日，正是从白金家的烽火开始。"
		},
		# ====== 章节卡 3/4 ======
		{
			"type": "chapter_marker",
			"text": "白金之乱",
			"subtitle": "十年前 · 血流成河"
		},
		# 4. 灾变与暗影司（原 7+8）
		{
			"type": "narrative",
			"text": "一夜之间，白金家满门遇袭。洛阳城东的白金山庄烧了三日，七派援军赶到时已无活口，秘谱不知所踪。\n有人说凶手是朝廷鹰犬，有人说是魔教劫掠，也有人说——七派中出了内鬼。江湖的信任，在那场大火里烧成了灰。\n乱后七派猜忌日深，夜市提早收摊。而灰烬中浮出一个名字：「暗影司」——不收徒、不建山门、不争虚名，只在暗处收买线人、窃取情报、布置棋子。等你回过神来，网已撒遍中原。"
		},
		# ====== 章节卡 4/4 ======
		{
			"type": "chapter_marker",
			"text": "铁剑传人",
			"subtitle": "现在 · 平安镇"
		},
		# 5. 平安镇与三件心事（原 9+10）
		{
			"type": "narrative",
			"text": "「白金之乱」已过去十年。你在山上练剑的时间，足够让一代人忘记旧伤，也足够让暗处的人把棋子摆好。\n眼下平安镇不太平：流氓占了镇东河谷，采花大盗在墙上留了记号，镇上人却只当巧合。师父说，行侠仗义先从眼前人起。\n你肩上有三件事：一、以手中铁剑立名；二、查清那半枚玉佩指向洛阳何处；三、若把白金之乱、暗影司与师父肩上的剑伤一并追问——这江湖欠你的答案，不止一个。"
		},
		# 6. 推门（原 11+12，收束到「开始冒险」）
		{
			"type": "narrative",
			"text": "你推开平安镇客栈的木门。\n青石板路被夕阳照得发亮，街角有人说话，茶摊上坐着三三两两的行人，远处铁匠铺叮当作响——和青冥山的风声完全不同。这里没有山雾，只有人间烟火。\n新的江湖，从这里开始。洛阳的火、断令的花纹、师父的旧伤、暗影司的真面目，都藏在这条长路深处。\n持剑者，莫回头。"
		}
	]

func _show_current_paragraph() -> void:
	if current_index >= paragraphs.size():
		return
	var entry := paragraphs[current_index]
	var entry_type := str(entry.get("type", "narrative"))
	var text := str(entry.get("text", ""))
	var subtitle := str(entry.get("subtitle", ""))
	
	var is_marker := entry_type == "chapter_marker"
	
	_title_label.visible = is_marker
	chapter_label.visible = is_marker
	subtitle_label.visible = is_marker
	body_label.visible = not is_marker
	progress_label.visible = not is_marker
	_chapter_separator.visible = is_marker
	_chapter_glow.visible = is_marker
	
	# 章节卡只放标题，用 460 高的大框会留下一大片空黑，看着像没做完的调试框。
	# 正文段按字数估行数定高：两行的短段落也用 460 高的框，中间一大片空白，
	# 读起来像「框没画完」而不是「留白」。
	if _panel_container != null:
		var half_h := 152.0
		if not is_marker:
			var lines := maxi(1, int(ceil(float(text.length()) / 26.0)))
			half_h = clampf(96.0 + float(lines) * 40.0, 138.0, 230.0)
		_panel_container.offset_top = -half_h
		_panel_container.offset_bottom = half_h

	if is_marker:
		_title_label.text = text
		subtitle_label.text = subtitle
		_chapter_glow.modulate.a = 0.3
		# 章节标记出现时，闪烁背景
		if _chapter_glow.has_meta("glow_tween"):
			var old_tween: Tween = _chapter_glow.get_meta("glow_tween")
			old_tween.kill()
		var tween := create_tween()
		tween.set_parallel(false)
		tween.tween_property(_chapter_glow, "modulate:a", 0.6, 1.2).set_ease(Tween.EASE_IN_OUT)
		tween.tween_property(_chapter_glow, "modulate:a", 0.15, 1.0).set_ease(Tween.EASE_OUT)
		_chapter_glow.set_meta("glow_tween", tween)
		continue_button.disabled = false
	else:
		# 打字机模式
		_full_text = text
		_typing_index = 0
		_is_typing = true
		body_label.text = ""
		continue_button.disabled = true
		_typing_timer.start()
	
	progress_label.text = "%d / %d" % [current_index + 1, paragraphs.size()]
	continue_button.text = "开始冒险" if current_index == paragraphs.size() - 1 else "继续"
	_update_prompts(is_marker, current_index == paragraphs.size() - 1)
	
	# 段落切换淡入
	if body_label.modulate.a > 0:
		body_label.modulate.a = 0.0
		_title_label.modulate.a = 0.0
		chapter_label.modulate.a = 0.0
		subtitle_label.modulate.a = 0.0
	var fade_tween := create_tween()
	fade_tween.set_parallel(true)
	fade_tween.tween_property(body_label, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)
	fade_tween.tween_property(_title_label, "modulate:a", 1.0, 0.40).set_ease(Tween.EASE_OUT)
	fade_tween.tween_property(chapter_label, "modulate:a", 1.0, 0.40).set_ease(Tween.EASE_OUT)
	fade_tween.tween_property(subtitle_label, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)

func _update_prompts(is_marker: bool, is_last: bool) -> void:
	if _bottom_prompt == null or _start_prompt == null:
		return
	# 章节卡不显示继续提示（本身就是视觉停顿）；正文段才显示。
	var show_bottom := not is_marker and not is_last
	var show_start := not is_marker and is_last
	_bottom_prompt.visible = show_bottom
	_start_prompt.visible = show_start
	if _prompt_tween != null and _prompt_tween.is_valid():
		_prompt_tween.kill()
	_prompt_tween = create_tween()
	if show_bottom:
		_bottom_prompt.modulate.a = 0.0
		_prompt_tween.tween_property(_bottom_prompt, "modulate:a", 1.0, 0.5)
		# 缓慢呼吸闪烁，提示「还可以继续」，不刺眼。
		_prompt_tween.tween_property(_bottom_prompt, "modulate:a", 0.45, 1.0)
		_prompt_tween.tween_property(_bottom_prompt, "modulate:a", 1.0, 1.0)
		_prompt_tween.set_loops()
	elif show_start:
		_start_prompt.modulate.a = 0.0
		_prompt_tween.tween_property(_start_prompt, "modulate:a", 1.0, 0.6).set_ease(Tween.EASE_OUT)
		_prompt_tween.tween_property(_start_prompt, "modulate:a", 0.55, 1.2)
		_prompt_tween.tween_property(_start_prompt, "modulate:a", 1.0, 1.2)
		_prompt_tween.set_loops()

func _cinematic_reveal() -> void:
	# 序章电影感：水墨暗角从 0 缓缓浮现 + 底部提示就位。
	if _ink_wash != null:
		_ink_wash.modulate.a = 0.0
		var t := create_tween()
		t.tween_property(_ink_wash, "modulate:a", 1.0, 1.1).set_ease(Tween.EASE_OUT)

func _on_continue() -> void:
	# 如果正在打字，点击后立刻显示全文
	if _is_typing:
		_typing_timer.stop()
		_is_typing = false
		body_label.text = _full_text
		continue_button.disabled = false
		return
	
	current_index += 1
	if current_index >= paragraphs.size():
		if _transition_active and _saved_is_opening and not _saved_paragraphs.is_empty():
			# 过渡演完，把被打断的开场接回去（不是回到第 1 页，是回到被打断的那一页）
			_transition_active = false
			_saved_is_opening = false
			paragraphs = _saved_paragraphs
			_saved_paragraphs = []
			current_index = clampi(_saved_index, 0, maxi(paragraphs.size() - 1, 0))
			_show_current_paragraph()
			return
		_transition_active = false
		PANEL_ANIM.fade_out(self)
		await get_tree().create_timer(0.25).timeout
		_exit_story_mode()
		narrative_finished.emit()
	else:
		_show_current_paragraph()

func _build() -> void:
	# 背景
	_backdrop = TextureRect.new()
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.texture = UI_ART.load_texture(UI_ART.MAIN_MENU_BACKDROP)
	# 主菜单背景右半是亮雾，直接铺满全屏会顶出一个刺眼的亮块；
	# 压低到 14% 只当"远处的山岚"，画面主体交给下面的压暗层与题签面板。
	# 底图别压得太狠：原来只有 14% 不透明度，而上面还盖了一层近乎不透明的
	# dim（z_index=10），结果整个序章是「纯黑屏 + 一张卡片」——玩家看到的第一屏
	# 就是黑屏，第一印象直接崩。这里让水墨底图露出来，dim 只压到 0.78。
	_backdrop.modulate = Color(1.0, 1.0, 1.0, 1.0)
	_backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_backdrop.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_backdrop)
	
	# 全屏压暗：主菜单背景右侧是大片浅色云雾，压暗后正文才读得出来
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	# 序章弹出时上一屏（主菜单/舆图）还没完全退场，0.70 会把明亮云雾透成灰白，
	# 让题签看起来像"贴在一块半透明玻璃上"。压到 0.90 让序章自己成为一个独立画面。
	dim.color = Color(0.035, 0.035, 0.045, 0.30)
	# 面板里叠加层顺序很难靠 add_child 顺序保证（渐变/辉光会盖出一个亮块），
	# 用显式 z_index 把「底 -> 压暗 -> 辉光 -> 渐变 -> 题签」固定下来。
	dim.z_index = 10

	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)

	# 水墨暗角：径向渐变把四角压成柔和的墨色（不是硬边），营造「宣纸晕染」的电影感。
	# 用径向 GradientTexture2D，成本一次性，无逐帧开销。
	_ink_wash = ColorRect.new()
	_ink_wash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink_wash.color = Color(1.0, 1.0, 1.0, 1.0)
	_ink_wash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_wash.modulate = Color(1.0, 1.0, 1.0, 0.0)
	_ink_wash.z_index = 11
	var wash_gradient := Gradient.new()
	wash_gradient.offsets = PackedFloat32Array([0.0, 0.42, 0.72, 1.0])
	wash_gradient.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.02, 0.015, 0.02, 0.18),
		Color(0.02, 0.015, 0.02, 0.46),
		Color(0.01, 0.008, 0.012, 0.78),
	])
	var wash_tex := GradientTexture2D.new()
	wash_tex.gradient = wash_gradient
	wash_tex.fill = GradientTexture2D.FILL_RADIAL
	wash_tex.fill_from = Vector2(0.5, 0.5)
	wash_tex.fill_to = Vector2(1.0, 1.0)
	wash_tex.width = 512
	wash_tex.height = 512
	var wash_rect := TextureRect.new()
	wash_rect.texture = wash_tex
	wash_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	wash_rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	wash_rect.stretch_mode = TextureRect.STRETCH_SCALE
	wash_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ink_wash.add_child(wash_rect)
	add_child(_ink_wash)

	# 章节标记全屏辉光
	_chapter_glow = ColorRect.new()
	_chapter_glow.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_chapter_glow.color = Color(0.95, 0.70, 0.30, 0.0)
	_chapter_glow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_chapter_glow.visible = false
	_chapter_glow.z_index = 12
	add_child(_chapter_glow)
	
	# 顶部暗化渐变
	var top_fade := TextureRect.new()
	top_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	top_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# fill=1 是「径向」，铺满全屏会变成一块中间亮、四周暗的灰斑（看着像脏屏幕）。
	# 这里要的是上下方向的线性渐隐，必须显式给 fill_from/fill_to。
	var gradient_tex := GradientTexture2D.new()
	gradient_tex.fill = GradientTexture2D.FILL_LINEAR
	gradient_tex.fill_from = Vector2(0.5, 0.0)
	gradient_tex.fill_to = Vector2(0.5, 1.0)
	gradient_tex.width = 8
	gradient_tex.height = 128
	var g_top := Gradient.new()
	g_top.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g_top.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.72),
		Color(0.0, 0.0, 0.0, 0.35),
		Color(0.0, 0.0, 0.0, 0.0),
	])
	gradient_tex.gradient = g_top
	top_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	top_fade.stretch_mode = TextureRect.STRETCH_SCALE
	top_fade.texture = gradient_tex
	top_fade.z_index = 13
	add_child(top_fade)
	
	# 底部暗化渐变
	var bottom_fade := TextureRect.new()
	bottom_fade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	bottom_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var gradient_bottom := GradientTexture2D.new()
	gradient_bottom.fill = GradientTexture2D.FILL_LINEAR
	gradient_bottom.fill_from = Vector2(0.5, 0.0)
	gradient_bottom.fill_to = Vector2(0.5, 1.0)
	gradient_bottom.width = 8
	gradient_bottom.height = 128
	var g_bottom := Gradient.new()
	g_bottom.offsets = PackedFloat32Array([0.0, 0.6, 1.0])
	g_bottom.colors = PackedColorArray([
		Color(0.0, 0.0, 0.0, 0.0),
		Color(0.0, 0.0, 0.0, 0.35),
		Color(0.0, 0.0, 0.0, 0.72),
	])
	gradient_bottom.gradient = g_bottom
	bottom_fade.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bottom_fade.stretch_mode = TextureRect.STRETCH_SCALE
	bottom_fade.texture = gradient_bottom
	bottom_fade.z_index = 13
	add_child(bottom_fade)

	# 中间文字面板
	_panel_container = PanelContainer.new()
	_panel_container.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_panel_container.z_index = 20
	_panel_container.custom_minimum_size = Vector2(920, 0)
	_panel_container.offset_left = -460
	_panel_container.offset_right = 460
	_panel_container.offset_top = -230
	_panel_container.offset_bottom = 230
	_panel_container.grow_horizontal = Control.GROW_DIRECTION_BOTH
	_panel_container.grow_vertical = Control.GROW_DIRECTION_BOTH
	_panel_container.add_theme_stylebox_override("panel", _panel_style())
	add_child(_panel_container)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 10)
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	_panel_container.add_child(box)

	# 章节标记文字（居中大标题）
	_title_label = Label.new()
	_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_title_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_title_label.add_theme_font_size_override("font_size", 36)
	_title_label.add_theme_color_override("font_color", Color(0.98, 0.82, 0.44))
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_title_label.add_theme_constant_override("shadow_offset_x", 2)
	_title_label.add_theme_constant_override("shadow_offset_y", 2)
	_title_label.custom_minimum_size = Vector2(800, 60)
	_title_label.visible = false
	box.add_child(_title_label)

	# 章节子标题
	subtitle_label = Label.new()
	subtitle_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	subtitle_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	subtitle_label.add_theme_font_size_override("font_size", 18)
	subtitle_label.add_theme_color_override("font_color", Color(0.80, 0.70, 0.55))
	subtitle_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	subtitle_label.custom_minimum_size = Vector2(800, 40)
	subtitle_label.visible = false
	box.add_child(subtitle_label)

	# 章节分割线
	_chapter_separator = HSeparator.new()
	_chapter_separator.custom_minimum_size = Vector2(300, 2)
	_chapter_separator.add_theme_color_override("color", Color(0.80, 0.65, 0.35, 0.5))
	_chapter_separator.visible = false
	box.add_child(_chapter_separator)

	# 章节小标签 "CHAPTER"
	chapter_label = Label.new()
	chapter_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	chapter_label.add_theme_font_size_override("font_size", 12)
	chapter_label.add_theme_color_override("font_color", Color(0.60, 0.55, 0.45))
	chapter_label.custom_minimum_size = Vector2(800, 20)
	chapter_label.text = "— 章 节 —"
	chapter_label.visible = false
	box.add_child(chapter_label)

	# 正文
	body_label = Label.new()
	body_label.custom_minimum_size = Vector2(800, 200)
	# 中文没有空格，WordSmart 遇到超长串不换行会横向溢出面板；中文按字断行更稳。
	body_label.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	body_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	UI_ART.apply_body_label(body_label, 20)
	body_label.visible = false
	box.add_child(body_label)

	# 进度
	progress_label = Label.new()
	progress_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	progress_label.add_theme_font_size_override("font_size", 13)
	progress_label.add_theme_color_override("font_color", Color(0.65, 0.60, 0.50))
	progress_label.visible = false
	box.add_child(progress_label)

	# 按钮
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)

	continue_button = Button.new()
	continue_button.custom_minimum_size = Vector2(200, 46)
	continue_button.add_theme_font_size_override("font_size", 17)
	UI_ART.apply_button(continue_button)
	continue_button.pressed.connect(_on_continue)
	actions.add_child(continue_button)

	# 底部「点击任意处继续」提示：打字机叙事时淡入，读完闪烁。电影感的「请继续」而不是「按钮」。
	_bottom_prompt = Label.new()
	_bottom_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bottom_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_bottom_prompt.add_theme_font_size_override("font_size", 13)
	_bottom_prompt.add_theme_color_override("font_color", Color(0.72, 0.70, 0.60, 0.55))
	_bottom_prompt.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.70))
	_bottom_prompt.add_theme_constant_override("shadow_offset_x", 1)
	_bottom_prompt.add_theme_constant_override("shadow_offset_y", 1)
	_bottom_prompt.text = "— 点击画面继续 —"
	_bottom_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_bottom_prompt.offset_left = -160
	_bottom_prompt.offset_right = 160
	_bottom_prompt.offset_top = 280
	_bottom_prompt.offset_bottom = 300
	_bottom_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bottom_prompt.z_index = 22
	_bottom_prompt.modulate.a = 0.0
	add_child(_bottom_prompt)

	# 「开始冒险」大提示：最后一段出现，替代继续提示，更大、更醒目。
	_start_prompt = Label.new()
	_start_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_start_prompt.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_start_prompt.add_theme_font_size_override("font_size", 20)
	_start_prompt.add_theme_color_override("font_color", Color(0.96, 0.78, 0.38, 0.85))
	_start_prompt.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.85))
	_start_prompt.add_theme_constant_override("shadow_offset_x", 1)
	_start_prompt.add_theme_constant_override("shadow_offset_y", 2)
	_start_prompt.text = "— 开  始 —"
	_start_prompt.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	_start_prompt.offset_left = -160
	_start_prompt.offset_right = 160
	_start_prompt.offset_top = 278
	_start_prompt.offset_bottom = 302
	_start_prompt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_start_prompt.z_index = 22
	_start_prompt.modulate.a = 0.0
	add_child(_start_prompt)

	# 构建完先藏起来：面板由 PanelManager 打开时才显示。
	# （不藏的话开局主菜单背后会露出一张空白的叙事卡。）
	hide()

func _panel_style() -> StyleBox:
	return UI_ART.panel_texture_style(Vector4(40, 28, 40, 28))

func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		_on_continue()
		return
	# 鼠标点画面任意处也能翻页：旧版只有底部「继续」按钮响应，
	# 玩家读完整屏会先点正文区、以为没反应，再去找按钮——10 屏就被这一下一下拖长了。
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_on_continue()
			get_viewport().set_input_as_handled()
