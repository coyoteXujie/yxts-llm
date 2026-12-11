extends Control
## 战斗面板（战斗 UI 与结果展示）
class_name CombatPanel

const COMBAT_STAGE_SCRIPT := preload("res://scripts/ui/combat_stage.gd")
const UI_ART := preload("res://scripts/ui/ui_art.gd")
const INK_BURST_SHADER := preload("res://shaders/ink_burst.gdshader")
const STAGE_BACKDROP_SHADER := preload("res://shaders/combat_stage_backdrop.gdshader")
const HP_BAR_SCRIPT := preload("res://scripts/ui/combat_hp_bar.gd")
const LOG_VIEW_SCRIPT := preload("res://scripts/ui/combat_log_view.gd")

const IMMERSIVE_STAGE_ENABLED := true
const COMBAT_STAGE_MARGIN := 0.0
const COMBAT_TOP_HUD_HEIGHT := 124.0
const COMBAT_BOTTOM_HUD_HEIGHT := 156.0
const COMBAT_ACTION_COLUMNS := 4
const COMBAT_ACTION_BUTTON_SIZE := Vector2(132, 44)
const STATUS_ORDER := ["bleed", "poison", "burn", "stun", "frozen", "slow", "weaken", "vulnerable", "guard"]
const STATUS_CHIP_META := {
	"bleed": {"label": "流血", "short": "血", "color": Color(0.92, 0.18, 0.20)},
	"poison": {"label": "中毒", "short": "毒", "color": Color(0.40, 0.78, 0.26)},
	"burn": {"label": "灼烧", "short": "炎", "color": Color(1.00, 0.43, 0.18)},
	"stun": {"label": "眩晕", "short": "晕", "color": Color(0.56, 0.72, 1.00)},
	"frozen": {"label": "冰封", "short": "冰", "color": Color(0.18, 0.58, 0.92)},
	"slow": {"label": "迟缓", "short": "缓", "color": Color(0.35, 0.80, 0.88)},
	"weaken": {"label": "虚弱", "short": "弱", "color": Color(0.73, 0.48, 0.88)},
	"vulnerable": {"label": "破绽", "short": "破", "color": Color(1.00, 0.76, 0.30)},
	"guard": {"label": "守势", "short": "守", "color": Color(0.92, 0.78, 0.42)}
}

var combat_system
var stage
var title_label: Label
var enemy_portrait: TextureRect
var enemy_bar
var player_bar
var enemy_status_box: HBoxContainer
var player_status_box: HBoxContainer
var status_label: Label
var action_grid: GridContainer
var effect_label: Label
var result_panel: Control
var result_title_label: Label
var result_body_label: Label
var result_rewards_label: Label
var result_next_label: Label
var last_snapshot: Dictionary = {}
var last_effect_event_id := 0
var effect_timer := 0.0
var _ink_burst_overlay: ColorRect
var _ink_burst_tween: Tween
var _backdrop: ColorRect
var _backdrop_material: ShaderMaterial
var _log_view: Control
var _report_button: Button
var _round_label: Label
var _intent_label: Label
var _pace_label: Label
var _exchange_count := 0
var _last_log_size := 0
var _result_rows_box: VBoxContainer
var _result_seal_panel: Panel
var _result_seal_label: Label
var _result_reveal_tween: Tween
var _title_sub_label: Label
var _enemy_name_label: Label
var _entry_tween: Tween
var _entry_progress := 1.0
var _entry_active := false
var _saved_postfx_intensity := -1.0
var result_close_button: Button

# 平滑血量条
var _enemy_hp_smooth := 0.0
var _player_hp_smooth := 0.0
var _hp_tween: Tween

# 胜利/失败粒子
var _victory_particles: Array[Dictionary] = []
var _defeat_overlay: ColorRect
var _victory_active := false
var _defeat_active := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	hide()
	_build()
	set_process(true)

func _process(delta: float) -> void:
	if _entry_active:
		_entry_progress = minf(1.0, _entry_progress + delta * 1.35)
		var eased := _entry_progress * _entry_progress * (3.0 - 2.0 * _entry_progress)
		if _backdrop_material != null:
			_backdrop_material.set_shader_parameter("progress", eased)
		if stage != null:
			stage.modulate.a = clampf((_entry_progress - 0.10) / 0.45, 0.0, 1.0)
			# 推镜：轻微收紧再落定，配合双方入位
			stage.set_entry_zoom(0.958 + 0.042 * eased)
		if _entry_progress >= 1.0:
			_entry_active = false

	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter("time", Time.get_ticks_msec() / 1000.0)
		if size.y > 1.0:
			_backdrop_material.set_shader_parameter("aspect", size.x / size.y)
	if effect_label == null or not effect_label.visible:
		pass
	else:
		effect_timer -= delta
		if effect_timer <= 0.0:
			effect_label.hide()
			return
		effect_label.modulate.a = clampf(effect_timer / 0.9, 0.0, 1.0)
		effect_label.position.y -= delta * 22.0
	
	# 更新胜利粒子
	_update_victory_particles(delta)
	
	# 更新失败血色滤镜
	_update_defeat_effects(delta)

func set_combat_system(system: Node) -> void:
	combat_system = system
	combat_system.combat_started.connect(_on_combat_started)
	combat_system.combat_changed.connect(_on_combat_changed)
	combat_system.combat_finished.connect(_on_combat_finished)

func _build() -> void:
	_build_backdrop()

	stage = COMBAT_STAGE_SCRIPT.new()
	stage.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stage.offset_left = COMBAT_STAGE_MARGIN
	stage.offset_top = COMBAT_STAGE_MARGIN
	stage.offset_right = -COMBAT_STAGE_MARGIN
	stage.offset_bottom = -COMBAT_STAGE_MARGIN
	add_child(stage)
	stage.panel_backdrop = true

	_build_top_hud()
	_build_bottom_hud()

	effect_label = Label.new()
	effect_label.hide()
	effect_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	effect_label.add_theme_font_size_override("font_size", 24)
	effect_label.add_theme_color_override("font_color", Color(1.0, 0.86, 0.52))
	effect_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.01, 0.86))
	effect_label.add_theme_constant_override("shadow_offset_x", 2)
	effect_label.add_theme_constant_override("shadow_offset_y", 2)
	effect_label.custom_minimum_size = Vector2(340, 44)
	add_child(effect_label)

	# 墨爆裂叠加层
	_ink_burst_overlay = ColorRect.new()
	_ink_burst_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_ink_burst_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var burst_mat := ShaderMaterial.new()
	burst_mat.shader = INK_BURST_SHADER
	burst_mat.set_shader_parameter("intensity", 0.0)
	_ink_burst_overlay.material = burst_mat
	_ink_burst_overlay.color = Color.BLACK
	add_child(_ink_burst_overlay)

	_build_result_panel()

func _build_backdrop() -> void:
	_backdrop = ColorRect.new()
	_backdrop.name = "CombatStageBackdrop"
	_backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_backdrop.color = Color.WHITE
	_backdrop_material = ShaderMaterial.new()
	_backdrop_material.shader = STAGE_BACKDROP_SHADER
	_backdrop_material.set_shader_parameter("progress", 0.0)
	_backdrop_material.set_shader_parameter("time", 0.0)
	_backdrop_material.set_shader_parameter("aspect", 1.777)
	_backdrop.material = _backdrop_material
	add_child(_backdrop)

func _build_top_hud() -> void:
	var top_panel := PanelContainer.new()
	top_panel.anchor_left = 0.0
	top_panel.anchor_top = 0.0
	top_panel.anchor_right = 1.0
	top_panel.anchor_bottom = 0.0
	top_panel.offset_left = 26.0
	top_panel.offset_top = 16.0
	top_panel.offset_right = -26.0
	top_panel.offset_bottom = 16.0 + COMBAT_TOP_HUD_HEIGHT
	top_panel.add_theme_stylebox_override("panel", _hud_frame_style(true))
	add_child(top_panel)
	_add_hud_gradient(top_panel, Color(0.105, 0.078, 0.056, 0.90), Color(0.030, 0.022, 0.017, 0.58), true)
	_add_top_hud_soft_edge()

	var top_row := HBoxContainer.new()
	top_row.add_theme_constant_override("separation", 16)
	top_panel.add_child(top_row)

	var portrait_frame := PanelContainer.new()
	portrait_frame.custom_minimum_size = Vector2(86, 86)
	portrait_frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	portrait_frame.add_theme_stylebox_override("panel", _portrait_style())
	top_row.add_child(portrait_frame)

	enemy_portrait = TextureRect.new()
	enemy_portrait.custom_minimum_size = Vector2(72, 72)
	enemy_portrait.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	enemy_portrait.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	portrait_frame.add_child(enemy_portrait)

	var enemy_row := HBoxContainer.new()
	enemy_row.add_theme_constant_override("separation", 16)
	enemy_row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top_row.add_child(enemy_row)

	var enemy_info := VBoxContainer.new()
	enemy_info.custom_minimum_size = Vector2(540, 86)
	enemy_info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	enemy_info.add_theme_constant_override("separation", 5)
	enemy_row.add_child(enemy_info)

	var name_row := HBoxContainer.new()
	name_row.add_theme_constant_override("separation", 10)
	enemy_info.add_child(name_row)

	title_label = Label.new()
	title_label.add_theme_font_size_override("font_size", 27)
	title_label.add_theme_color_override("font_color", Color(0.98, 0.80, 0.52))
	UI_ART.apply_label_shadow(title_label)
	name_row.add_child(title_label)

	_title_sub_label = Label.new()
	_title_sub_label.add_theme_font_size_override("font_size", 13)
	_title_sub_label.add_theme_color_override("font_color", Color(0.80, 0.72, 0.58, 0.85))
	_title_sub_label.size_flags_vertical = Control.SIZE_SHRINK_END
	name_row.add_child(_title_sub_label)

	var spacer := Control.new()
	spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_row.add_child(spacer)

	enemy_bar = HP_BAR_SCRIPT.new()
	enemy_bar.custom_minimum_size = Vector2(420, 22)
	enemy_bar.call("configure", Color(0.80, 0.22, 0.15, 1.0), 22.0)
	enemy_info.add_child(enemy_bar)

	enemy_status_box = HBoxContainer.new()
	enemy_status_box.add_theme_constant_override("separation", 6)
	enemy_status_box.custom_minimum_size = Vector2(420, 22)
	enemy_info.add_child(enemy_status_box)

	status_label = Label.new()
	status_label.add_theme_font_size_override("font_size", 13)
	status_label.add_theme_color_override("font_color", Color(0.78, 0.72, 0.60, 0.82))
	status_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	enemy_info.add_child(status_label)

	var divider := ColorRect.new()
	divider.color = Color(0.86, 0.66, 0.36, 0.22)
	divider.custom_minimum_size = Vector2(1, 78)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	top_row.add_child(divider)

	var player_box := VBoxContainer.new()
	player_box.custom_minimum_size = Vector2(252, 86)
	player_box.add_theme_constant_override("separation", 6)
	top_row.add_child(player_box)

	var player_title_row := HBoxContainer.new()
	player_title_row.add_theme_constant_override("separation", 8)
	player_box.add_child(player_title_row)

	var player_title := Label.new()
	player_title.text = "我方"
	player_title.add_theme_font_size_override("font_size", 15)
	player_title.add_theme_color_override("font_color", Color(0.92, 0.84, 0.66))
	player_title_row.add_child(player_title)

	var player_name := Label.new()
	player_name.text = str(GameState.player.get("name", "你"))
	player_name.add_theme_font_size_override("font_size", 14)
	player_name.add_theme_color_override("font_color", Color(0.82, 0.90, 0.76, 0.9))
	player_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	player_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	player_title_row.add_child(player_name)

	player_bar = HP_BAR_SCRIPT.new()
	player_bar.custom_minimum_size = Vector2(252, 20)
	player_bar.call("configure", Color(0.42, 0.74, 0.50, 1.0), 20.0)
	player_box.add_child(player_bar)

	player_status_box = HBoxContainer.new()
	player_status_box.alignment = BoxContainer.ALIGNMENT_END
	player_status_box.add_theme_constant_override("separation", 6)
	player_status_box.custom_minimum_size = Vector2(252, 22)
	player_box.add_child(player_status_box)

func _build_bottom_hud() -> void:
	var bottom_panel := PanelContainer.new()
	bottom_panel.anchor_left = 0.0
	bottom_panel.anchor_top = 1.0
	bottom_panel.anchor_right = 1.0
	bottom_panel.anchor_bottom = 1.0
	bottom_panel.offset_left = 26.0
	bottom_panel.offset_top = -COMBAT_BOTTOM_HUD_HEIGHT - 22.0
	bottom_panel.offset_right = -26.0
	bottom_panel.offset_bottom = -22.0
	bottom_panel.add_theme_stylebox_override("panel", _hud_frame_style())
	add_child(bottom_panel)
	_add_hud_gradient(bottom_panel, Color(0.085, 0.062, 0.045, 0.86), Color(0.026, 0.019, 0.014, 0.62), false)

	var bottom_row := HBoxContainer.new()
	bottom_row.add_theme_constant_override("separation", 16)
	bottom_panel.add_child(bottom_row)

	# ── 左：滚动战况 ──
	var log_box := VBoxContainer.new()
	log_box.custom_minimum_size = Vector2(460, 124)
	log_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_box.add_theme_constant_override("separation", 3)
	bottom_row.add_child(log_box)

	var log_header := HBoxContainer.new()
	log_header.add_theme_constant_override("separation", 12)
	log_box.add_child(log_header)

	var log_title := Label.new()
	log_title.text = "战况"
	log_title.add_theme_font_size_override("font_size", 17)
	log_title.add_theme_color_override("font_color", Color(0.96, 0.76, 0.44))
	UI_ART.apply_label_shadow(log_title)
	log_header.add_child(log_title)

	_round_label = Label.new()
	_round_label.text = "交锋 · 第一手"
	_round_label.add_theme_font_override("font", UiTheme.body_font())
	_round_label.add_theme_font_size_override("font_size", 12)
	_round_label.add_theme_color_override("font_color", Color(0.82, 0.70, 0.48, 0.82))
	_round_label.size_flags_vertical = Control.SIZE_SHRINK_END
	log_header.add_child(_round_label)

	var log_spacer := Control.new()
	log_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	log_header.add_child(log_spacer)

	_report_button = Button.new()
	_report_button.text = "战报"
	_report_button.custom_minimum_size = Vector2(84, 26)
	_report_button.add_theme_font_size_override("font_size", 13)
	UI_ART.apply_button(_report_button)
	_report_button.pressed.connect(_on_report_pressed)
	log_header.add_child(_report_button)

	_log_view = LOG_VIEW_SCRIPT.new()
	_log_view.custom_minimum_size = Vector2(440, 96)
	_log_view.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_log_view.size_flags_vertical = Control.SIZE_EXPAND_FILL
	log_box.add_child(_log_view)

	var divider := ColorRect.new()
	divider.color = Color(0.86, 0.66, 0.36, 0.20)
	divider.custom_minimum_size = Vector2(1, 118)
	divider.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bottom_row.add_child(divider)

	# ── 中：敌势 / 节奏提示 ──
	var intent_box := VBoxContainer.new()
	intent_box.custom_minimum_size = Vector2(236, 118)
	intent_box.add_theme_constant_override("separation", 5)
	bottom_row.add_child(intent_box)

	var intent_head := HBoxContainer.new()
	intent_head.add_theme_constant_override("separation", 8)
	intent_box.add_child(intent_head)

	var intent_title := Label.new()
	intent_title.text = "敌势 · 察机"
	intent_title.add_theme_font_override("font", UiTheme.title_font())
	intent_title.custom_minimum_size = Vector2(120, 0)
	intent_title.add_theme_font_size_override("font_size", 13)
	intent_title.add_theme_color_override("font_color", Color(0.92, 0.72, 0.46))
	UI_ART.apply_label_shadow(intent_title)
	intent_head.add_child(intent_title)

	var intent_spacer := Control.new()
	intent_spacer.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	intent_head.add_child(intent_spacer)

	var intent_tag := Label.new()
	intent_tag.text = "先手在我"
	intent_tag.custom_minimum_size = Vector2(56, 0)
	intent_tag.add_theme_font_override("font", UiTheme.body_font())
	intent_tag.add_theme_font_size_override("font_size", 11)
	intent_tag.add_theme_color_override("font_color", Color(0.76, 0.64, 0.44, 0.66))
	intent_head.add_child(intent_tag)

	_intent_label = Label.new()
	_intent_label.custom_minimum_size = Vector2(236, 54)
	_intent_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_intent_label.add_theme_font_override("font", UiTheme.body_font())
	_intent_label.add_theme_font_size_override("font_size", 14)
	_intent_label.add_theme_color_override("font_color", Color(0.95, 0.86, 0.68))
	_intent_label.add_theme_color_override("font_shadow_color", Color(0.02, 0.015, 0.01, 0.72))
	_intent_label.add_theme_constant_override("shadow_offset_x", 1)
	_intent_label.add_theme_constant_override("shadow_offset_y", 1)
	_intent_label.text = "守中带攻，反击在即 —— 先发制人。"
	intent_box.add_child(_intent_label)

	_pace_label = Label.new()
	_pace_label.custom_minimum_size = Vector2(236, 30)
	_pace_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_pace_label.add_theme_font_override("font", UiTheme.body_font())
	_pace_label.add_theme_font_size_override("font_size", 12)
	_pace_label.add_theme_color_override("font_color", Color(0.74, 0.68, 0.54, 0.80))
	_pace_label.text = "气机尚足 —— 可试重手。"
	intent_box.add_child(_pace_label)

	# ── 右：招式 2x2 ──
	var action_col := VBoxContainer.new()
	action_col.custom_minimum_size = Vector2(272, 118)
	action_col.add_theme_constant_override("separation", 6)
	bottom_row.add_child(action_col)

	action_grid = GridContainer.new()
	action_grid.columns = 2
	action_grid.custom_minimum_size = Vector2(272, 96)
	action_grid.add_theme_constant_override("h_separation", 8)
	action_grid.add_theme_constant_override("v_separation", 8)
	action_col.add_child(action_grid)

	var action_hint := Label.new()
	action_hint.text = "轻击续势 · 重手破防 · 调息养气"
	action_hint.add_theme_font_size_override("font_size", 11)
	action_hint.add_theme_color_override("font_color", Color(0.76, 0.66, 0.48, 0.60))
	action_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	action_col.add_child(action_hint)

func _add_top_hud_soft_edge() -> void:
	# 顶部 HUD 下缘的柔化压影：让 HUD 和画面之间不再是一条硬边
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0.035, 0.026, 0.019, 0.62))
	gradient.set_color(1, Color(0.035, 0.026, 0.019, 0.0))
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 8
	texture.height = 64
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	var strip := TextureRect.new()
	strip.texture = texture
	strip.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	strip.stretch_mode = TextureRect.STRETCH_SCALE
	strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	strip.anchor_left = 0.0
	strip.anchor_top = 0.0
	strip.anchor_right = 1.0
	strip.anchor_bottom = 0.0
	strip.offset_left = 18.0
	strip.offset_top = 16.0 + COMBAT_TOP_HUD_HEIGHT - 4.0
	strip.offset_right = -18.0
	strip.offset_bottom = 16.0 + COMBAT_TOP_HUD_HEIGHT + 30.0
	add_child(strip)
	move_child(strip, 1)

func _on_report_pressed() -> void:
	if _log_view == null:
		return
	var expanded: bool = _log_view.call("toggle_expanded")
	_report_button.text = "收起" if expanded else "战报"

func _hud_frame_style(soft_bottom: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0, 0, 0, 0)
	style.border_color = Color(0.86, 0.66, 0.36, 0.42)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 0 if soft_bottom else 1
	style.corner_radius_top_left = 4
	style.corner_radius_top_right = 4
	style.corner_radius_bottom_left = 4
	style.corner_radius_bottom_right = 4
	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10
	return style

func _add_hud_gradient(container: Control, top_color: Color, bottom_color: Color, horizontal: bool) -> void:
	var gradient := Gradient.new()
	gradient.set_color(0, top_color)
	gradient.set_color(1, bottom_color)
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = 128
	texture.height = 128
	texture.fill_from = Vector2(0.0, 0.0)
	texture.fill_to = Vector2(0.0, 1.0)
	if not horizontal:
		texture.fill_from = Vector2(0.0, 1.0)
		texture.fill_to = Vector2(0.0, 0.0)
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	container.add_child(rect)
	container.move_child(rect, 0)

func _on_combat_started(enemy: Dictionary) -> void:
	title_label.text = str(enemy.get("name", "敌人"))
	var region_name := str(GameData.get_region(GameState.current_region_id).get("name", ""))
	if region_name.is_empty():
		region_name = "江湖"
	_title_sub_label.text = "· %s" % region_name
	enemy_bar.max_value = maxi(1, int(enemy.get("max_hp", 1)))
	enemy_bar.value = float(maxi(0, int(enemy.get("hp", 1))))
	player_bar.max_value = maxi(1, int(GameState.player.get("max_hp", 1)))
	player_bar.value = float(maxi(0, int(GameState.player.get("hp", 1))))
	if _log_view != null:
		_log_view.call("clear_lines")
	if _report_button != null:
		_report_button.text = "战报"
	last_snapshot = {}
	last_effect_event_id = 0
	if effect_label != null:
		effect_label.hide()
	if result_panel != null:
		result_panel.hide()
	if stage != null:
		stage.setup(enemy)
	_set_enemy_portrait(enemy)
	_refresh_status_chips({})
	_refresh_actions()
	
	# 重置平滑血量
	_enemy_hp_smooth = float(enemy.get("hp", 0))
	_player_hp_smooth = float(GameState.player.get("hp", 0))
	
	# 清理胜利/失败效果
	_clear_victory_effects()
	_clear_defeat_effects()

	_exchange_count = 0
	_last_log_size = 0
	if _round_label != null:
		_round_label.text = "交锋 · 第一手"
	show()
	_play_entry_animation()

func _set_combat_postfx(active: bool) -> void:
	var postfx: Node = get_node_or_null("/root/PostFXManager")
	if postfx == null or not postfx.has_method("get_shader_material"):
		return
	var mat: ShaderMaterial = postfx.get_shader_material()
	if mat == null:
		return
	if active:
		if _saved_postfx_intensity < 0.0:
			var cur: Variant = mat.get_shader_parameter("intensity")
			_saved_postfx_intensity = float(cur) if cur != null else 0.85
		# 战斗时降低全局水墨后处理强度，避免把舞台压成黑褐
		postfx.set_shader_param("intensity", 0.34)
		postfx.set_shader_param("vignette_strength", 0.30)
		postfx.set_shader_param("ink_bleed", 1.8)
		postfx.set_shader_param("film_grain", 0.022)
	elif _saved_postfx_intensity >= 0.0:
		postfx.set_shader_param("intensity", _saved_postfx_intensity)
		postfx.set_shader_param("vignette_strength", 0.55)
		postfx.set_shader_param("ink_bleed", 3.0)
		postfx.set_shader_param("film_grain", 0.035)
		_saved_postfx_intensity = -1.0

func _play_entry_animation() -> void:
	_set_combat_postfx(true)
	_entry_progress = 0.0
	_entry_active = true
	if _backdrop_material != null:
		_backdrop_material.set_shader_parameter("progress", 0.0)
	if stage != null:
		stage.modulate.a = 0.0

func _on_combat_changed(snapshot: Dictionary) -> void:
	last_snapshot = snapshot
	var enemy: Dictionary = snapshot.get("enemy", {})
	enemy_bar.max_value = max(1, int(enemy.get("max_hp", 1)))
	# 平滑血量变化
	var target_enemy_hp := float(max(0, int(enemy.get("hp", 0))))
	var target_player_hp := float(max(0, int(GameState.player.get("hp", 0))))
	_enemy_hp_smooth = enemy_bar.value
	_player_hp_smooth = player_bar.value if player_bar != null else target_player_hp
	if _hp_tween != null and _hp_tween.is_valid():
		_hp_tween.kill()
	# 时序对齐：血条在「刀光命中」之后再延迟 120ms 才动，避免数值先跳、刀光后到
	var hp_delay := _hit_aligned_delay()
	_hp_tween = create_tween()
	_hp_tween.set_parallel(true)
	_hp_tween.tween_method(func(v): enemy_bar.value = v, _enemy_hp_smooth, target_enemy_hp, 0.25).set_delay(hp_delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	if player_bar != null:
		player_bar.max_value = max(1, int(GameState.player.get("max_hp", 1)))
		_hp_tween.tween_method(func(v): player_bar.value = v, _player_hp_smooth, target_player_hp, 0.25).set_delay(hp_delay).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE)
	var enemy_status := str(snapshot.get("enemy_status_text", "无"))
	var player_status := str(snapshot.get("player_status_text", "无"))
	var status_parts: Array[String] = []
	if enemy_status != "无":
		status_parts.append("敌 · %s" % enemy_status)
	if player_status != "无":
		status_parts.append("我 · %s" % player_status)
	status_label.text = "    ".join(status_parts)
	_refresh_status_chips(snapshot)
	var lines: Array = snapshot.get("log", [])
	if lines.size() > _last_log_size:
		_exchange_count += 1
		_last_log_size = lines.size()
		if _round_label != null:
			_round_label.text = "交锋 · 第%s手" % _numeral(_exchange_count)
	if _log_view != null:
		_log_view.call("set_lines", lines)
	if _intent_label != null:
		_intent_label.text = _enemy_intent_text(enemy, snapshot)
	if _pace_label != null:
		_pace_label.text = _pace_text(snapshot)
	if stage != null:
		stage.update_snapshot(snapshot)
	_play_latest_event(snapshot)
	_refresh_actions()

func _on_combat_finished(result: Dictionary) -> void:
	var victory := bool(result.get("victory", false))
	var escaped := bool(result.get("escaped", false))
	
	if victory:
		EventBus.emit_toast("战斗胜利")
		AudioManager.play_sfx("skill_unlock")
		# 触发胜利金色粒子特效
		_start_victory_effect()
	elif escaped:
		EventBus.emit_toast("已脱离战斗")
	else:
		EventBus.emit_toast("战败，回客栈休养")
		# 触发失败血色滤镜
		_start_defeat_effect()
	_show_result_panel(result)

func close_result_panel() -> void:
	if result_panel != null:
		result_panel.hide()
	if stage != null:
		stage.clear()
	_set_combat_postfx(false)
	hide()
	GameState.set_mode(GameState.Mode.EXPLORE)

func _input(event: InputEvent) -> void:
	if result_panel == null or not result_panel.visible:
		return
	if event.is_action_pressed("ui_accept") or (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		close_result_panel()
		get_viewport().set_input_as_handled()

func is_result_visible() -> bool:
	return result_panel != null and result_panel.visible

func _build_result_panel() -> void:
	result_panel = Control.new()
	result_panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	result_panel.mouse_filter = Control.MOUSE_FILTER_STOP
	result_panel.hide()
	add_child(result_panel)

	var shade := ColorRect.new()
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	shade.color = Color(0.012, 0.009, 0.007, 0.62)
	shade.mouse_filter = Control.MOUSE_FILTER_STOP
	result_panel.add_child(shade)

	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER)
	panel.offset_left = -244.0
	panel.offset_top = -232.0
	panel.offset_right = 244.0
	panel.offset_bottom = 232.0
	# 结算面板：近实心墨纸底 + 双线金框（外粗内细），印章压在正中气口
	var result_style := StyleBoxFlat.new()
	result_style.bg_color = Color(0.058, 0.044, 0.032, 0.965)
	result_style.border_color = Color(0.66, 0.49, 0.26, 0.92)
	result_style.set_border_width_all(2)
	result_style.set_corner_radius_all(5)
	result_style.content_margin_left = 30.0
	result_style.content_margin_right = 30.0
	result_style.content_margin_top = 20.0
	result_style.content_margin_bottom = 22.0
	result_style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	result_style.shadow_size = 26
	panel.add_theme_stylebox_override("panel", result_style)
	result_panel.add_child(panel)

	# 内侧细金线：让边框有「双线」的工笔感
	var inner_line := Panel.new()
	inner_line.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	inner_line.offset_left = 7.0
	inner_line.offset_top = 7.0
	inner_line.offset_right = -7.0
	inner_line.offset_bottom = -7.0
	var inner_style := StyleBoxFlat.new()
	inner_style.bg_color = Color(0.0, 0.0, 0.0, 0.0)
	inner_style.border_color = Color(0.55, 0.41, 0.22, 0.42)
	inner_style.set_border_width_all(1)
	inner_style.set_corner_radius_all(3)
	inner_line.add_theme_stylebox_override("panel", inner_style)
	inner_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	panel.add_child(inner_line)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 8)
	panel.add_child(box)

	# 印章：方形朱印，略斜，压住标题上方，先声夺人
	var seal_row := CenterContainer.new()
	seal_row.custom_minimum_size = Vector2(0, 138)
	box.add_child(seal_row)

	_result_seal_panel = Panel.new()
	_result_seal_panel.custom_minimum_size = Vector2(126, 126)
	_result_seal_panel.rotation = -0.058
	_result_seal_panel.pivot_offset = Vector2(63, 63)
	_result_seal_panel.add_theme_stylebox_override("panel", _seal_style(Color(0.92, 0.36, 0.26, 0.86)))
	seal_row.add_child(_result_seal_panel)

	_result_seal_label = Label.new()
	_result_seal_label.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_result_seal_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result_seal_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_result_seal_label.add_theme_font_override("font", UiTheme.title_font())
	_result_seal_label.add_theme_font_size_override("font_size", 88)
	_result_seal_label.add_theme_color_override("font_color", Color(0.96, 0.44, 0.32, 0.94))
	_result_seal_label.add_theme_color_override("font_shadow_color", Color(0.10, 0.02, 0.01, 0.60))
	_result_seal_label.add_theme_constant_override("shadow_offset_x", 2)
	_result_seal_label.add_theme_constant_override("shadow_offset_y", 3)
	_result_seal_panel.add_child(_result_seal_label)

	result_title_label = Label.new()
	result_title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI_ART.apply_title(result_title_label)
	box.add_child(result_title_label)

	result_body_label = Label.new()
	result_body_label.custom_minimum_size = Vector2(404, 48)
	result_body_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_body_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI_ART.apply_body_label(result_body_label, 15)
	box.add_child(result_body_label)

	_result_rows_box = VBoxContainer.new()
	_result_rows_box.custom_minimum_size = Vector2(404, 76)
	_result_rows_box.add_theme_constant_override("separation", 5)
	box.add_child(_result_rows_box)

	result_next_label = Label.new()
	result_next_label.custom_minimum_size = Vector2(404, 30)
	result_next_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	result_next_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	UI_ART.apply_body_label(result_next_label, 13)
	result_next_label.add_theme_color_override("font_color", Color(0.84, 0.75, 0.56))
	box.add_child(result_next_label)

	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_child(actions)

	var close_button := Button.new()
	close_button.text = "继续"
	close_button.custom_minimum_size = Vector2(160, 46)
	close_button.focus_mode = Control.FOCUS_NONE
	UI_ART.apply_button(close_button)
	close_button.pressed.connect(close_result_panel)
	actions.add_child(close_button)
	result_close_button = close_button

func _seal_style(border: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.36, 0.10, 0.07, 0.16)
	style.border_color = border
	style.set_border_width_all(3)
	style.set_corner_radius_all(5)
	style.content_margin_left = 0
	style.content_margin_right = 0
	style.content_margin_top = 0
	style.content_margin_bottom = 0
	return style

func _show_result_panel(result: Dictionary) -> void:
	if result_panel == null:
		hide()
		GameState.set_mode(GameState.Mode.EXPLORE)
		return
	var enemy: Dictionary = result.get("enemy", {})
	var enemy_name := str(enemy.get("name", "敌人"))
	var victory := bool(result.get("victory", false))
	var escaped := bool(result.get("escaped", false))
	var seal_char := "败"
	var seal_color := Color(0.62, 0.36, 0.32)
	var title_text := "一败涂地"
	var body_text := ""
	if victory:
		seal_char = "胜"
		seal_color = Color(0.94, 0.40, 0.28)
		title_text = "尘埃落定"
		body_text = "斩落 %s，衣衫未沾尘。\n气血 %d/%d · 内力 %d/%d" % [
			enemy_name,
			int(result.get("player_hp", 0)),
			int(result.get("player_max_hp", 1)),
			int(result.get("player_mp", 0)),
			int(result.get("player_max_mp", 1))
		]
	elif escaped:
		seal_char = "退"
		seal_color = Color(0.88, 0.68, 0.34)
		title_text = "全身而退"
		body_text = "你从 %s 手下抽身，局势暂且缓了下来。" % enemy_name
	else:
		body_text = "你被送回客栈休养。\n气血 %d/%d · 内力 %d/%d" % [
			int(result.get("player_hp", 0)),
			int(result.get("player_max_hp", 1)),
			int(result.get("player_mp", 0)),
			int(result.get("player_max_mp", 1))
		]
	if _result_seal_label != null:
		_result_seal_label.text = seal_char
		_result_seal_label.add_theme_color_override("font_color", Color(seal_color.r, seal_color.g * 0.92, seal_color.b * 0.90, 0.94))
	if _result_seal_panel != null:
		_result_seal_panel.add_theme_stylebox_override("panel", _seal_style(Color(seal_color.r, seal_color.g, seal_color.b, 0.86)))
	result_title_label.text = title_text
	result_body_label.text = body_text
	result_next_label.text = _result_next_text(result)
	result_panel.show()
	result_panel.modulate.a = 0.0
	if _result_seal_panel != null:
		_result_seal_panel.scale = Vector2(1.34, 1.34)
		if _result_reveal_tween != null and _result_reveal_tween.is_valid():
			_result_reveal_tween.kill()
		_result_reveal_tween = create_tween()
		_result_reveal_tween.set_parallel(true)
		_result_reveal_tween.tween_property(result_panel, "modulate:a", 1.0, 0.18)
		_result_reveal_tween.tween_property(_result_seal_panel, "scale", Vector2.ONE, 0.34).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_reveal_result_rows(_result_reward_rows(result))
	if result_close_button != null:
		result_close_button.grab_focus()
	# 结算面板是模态浮层，模式回到 EXPLORE，避免继续吃战斗输入
	GameState.set_mode(GameState.Mode.EXPLORE)

func _result_reward_rows(result: Dictionary) -> Array[String]:
	var rows: Array[String] = []
	for line in _result_reward_text(result).split("\n", false):
		var trimmed := line.strip_edges()
		if not trimmed.is_empty():
			rows.append(trimmed)
	return rows

func _reveal_result_rows(rows: Array[String]) -> void:
	if _result_rows_box == null:
		return
	for child in _result_rows_box.get_children():
		child.queue_free()
	for i in range(rows.size()):
		var row := Label.new()
		row.text = rows[i]
		row.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		row.add_theme_font_override("font", UiTheme.body_font())
		row.add_theme_font_size_override("font_size", 16)
		row.add_theme_color_override("font_color", Color(0.82, 0.93, 0.66))
		UI_ART.apply_label_shadow(row, 0.55)
		row.modulate.a = 0.0
		row.pivot_offset = Vector2(202, 10)
		row.scale = Vector2(0.96, 0.96)
		_result_rows_box.add_child(row)
		var tw := create_tween()
		tw.tween_interval(0.20 + 0.11 * float(i))
		tw.set_parallel(true)
		tw.tween_property(row, "modulate:a", 1.0, 0.26)
		tw.tween_property(row, "scale", Vector2.ONE, 0.32).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

func _result_reward_text(result: Dictionary) -> String:
	if bool(result.get("victory", false)):
		var parts: Array[String] = []
		var exp_reward := int(result.get("exp_reward", 0))
		var money_delta := int(result.get("money_delta", result.get("money_reward", 0)))
		var pot_delta := int(result.get("pot_delta", 0))
		if exp_reward > 0:
			parts.append("阅历 +%d" % exp_reward)
		if pot_delta > 0:
			parts.append("潜能 +%d" % pot_delta)
		if money_delta > 0:
			parts.append("银两 +%d" % money_delta)
		var loot: Array = result.get("loot", [])
		if not loot.is_empty():
			parts.append("掉落：%s" % "、".join(loot))
		var level_before := int(result.get("level_before", 1))
		var level_after := int(result.get("level_after", level_before))
		if level_after > level_before:
			parts.append("等级 %d -> %d" % [level_before, level_after])
		var quests: Array = result.get("completed_quests", [])
		if not quests.is_empty():
			parts.append("完成任务：%s" % "、".join(quests))
		var wear_text := str(result.get("equipment_wear_text", ""))
		if not wear_text.is_empty():
			parts.append(wear_text)
		if parts.is_empty():
			return "已扫清阻碍。"
		return "\n".join(parts)
	if bool(result.get("escaped", false)):
		return "未结算战利。"
	return "客栈休养 4 时辰，气血与内力已恢复。"

func _result_next_text(result: Dictionary) -> String:
	var tracker := str(result.get("quest_tracker", ""))
	if tracker.is_empty():
		tracker = "下一步：自由探索江湖"
	return tracker

func _numeral(value: int) -> String:
	var digits := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九"]
	if value <= 0:
		return "一"
	if value < 10:
		return digits[value]
	if value < 20:
		return "十" + (digits[value - 10] if value % 10 != 0 else "")
	var tens := value / 10
	var ones := value % 10
	return digits[tens] + "十" + (digits[ones] if ones != 0 else "")

func _enemy_intent_text(enemy: Dictionary, snapshot: Dictionary = {}) -> String:
	var style := str(enemy.get("combat_style", ""))
	var hp := int(enemy.get("hp", 1))
	var max_hp := maxi(1, int(enemy.get("max_hp", 1)))
	var mp := int(enemy.get("mp", 0))
	# 优先使用战斗系统给出的实际行动预告（更贴近真实出招）
	var planned := str(snapshot.get("enemy_intent", ""))
	if not planned.is_empty():
		return planned
	if hp * 100 / max_hp <= 28 and mp >= 12:
		return "气息紊乱，欲吞药回气 —— 趁虚而入。"
	match style:
		"assassin":
			return "身法飘忽，暗影连刺将至 —— 守势为上。"
		"beast":
			return "兽性躁动，或将猛扑撕咬 —— 侧身闪避。"
		"brute", "bandit_boss":
			return "蛮力蓄势，重劈随时落下 —— 稳住下盘。"
		"boss":
			return "气机深沉，连环杀招未出 —— 留一手内力。"
		_:
			return "守中带攻，反击在即 —— 先发制人。"

func _pace_text(snapshot: Dictionary) -> String:
	var hp := int(GameState.player.get("hp", 1))
	var max_hp := maxi(1, int(GameState.player.get("max_hp", 1)))
	var cooldowns: Dictionary = snapshot.get("cooldowns", {})
	var any_cooling := false
	for key in cooldowns.keys():
		if int(cooldowns[key]) > 0:
			any_cooling = true
			break
	if hp * 100 / max_hp <= 35:
		return "气血见底 —— 可调息，或搏一线。"
	if any_cooling:
		return "招式未冷 —— 以普通攻击续势。"
	return "气机尚足 —— 可试重手。"

func _panel_style(_alpha: float = 0.94) -> StyleBox:
	return UI_ART.panel_texture_style(Vector4(16, 14, 16, 14))

func _portrait_style() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.08, 0.052, 0.040, 0.86)
	style.border_color = Color(0.86, 0.50, 0.25, 0.66)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 7
	style.content_margin_right = 7
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	return style

func _set_enemy_portrait(enemy: Dictionary) -> void:
	if enemy_portrait == null:
		return
	# 头像和立绘用同一张图裁头（GameData.get_npc_portrait_texture），
	# 不再取 portraits/portrait_*.png 那套扁平卡通脸。
	enemy_portrait.texture = GameData.get_npc_portrait_texture(str(enemy.get("name", "")))

func _refresh_actions() -> void:
	if action_grid == null:
		return
	for child in action_grid.get_children():
		action_grid.remove_child(child)
		child.queue_free()
	_add_action_button("普通攻击", "normal", "kf_basic_bare")
	var learned := _learned_attack_skills()
	for skill_id in learned.slice(0, 3):
		_add_action_button(GameData.get_skill_name(skill_id), skill_id, skill_id)
	_add_action_button("调息", "force", "kf_basic_force")
	_add_flee_button()

func _learned_attack_skills() -> Array[String]:
	var result: Array[String] = []
	for skill_id in GameState.learned_skills.keys():
		var id := str(skill_id)
		if GameData.is_attack_skill(id):
			result.append(id)
	result.sort_custom(func(a: String, b: String) -> bool:
		return int(GameState.learned_skills.get(a, 0)) > int(GameState.learned_skills.get(b, 0))
	)
	return result

func _add_action_button(label: String, action_id: String, icon_skill_id: String) -> void:
	var button := Button.new()
	var cooldown := _cooldown_for_action(action_id)
	var mp_cost := 0
	if combat_system != null and combat_system.has_method("skill_mp_cost"):
		mp_cost = combat_system.skill_mp_cost(action_id)
	var can_cast := true
	if combat_system != null and combat_system.has_method("can_cast_skill"):
		can_cast = combat_system.can_cast_skill(action_id)
	if cooldown > 0:
		button.text = "%s CD%d" % [label, cooldown]
		button.disabled = true
	elif mp_cost > 0 and not can_cast:
		button.text = "%s 内%d" % [label, mp_cost]
		button.disabled = true
	elif mp_cost > 0:
		button.text = "%s 内%d" % [label, mp_cost]
	else:
		button.text = label
	button.custom_minimum_size = COMBAT_ACTION_BUTTON_SIZE
	button.clip_text = true
	button.add_theme_font_size_override("font_size", 15)
	UI_ART.apply_button(button)
	var icon_path := GameData.get_skill_icon_path(icon_skill_id)
	if not icon_path.is_empty():
		button.icon = GameData.load_texture(icon_path)
		button.expand_icon = true
	button.pressed.connect(func() -> void:
		if combat_system != null:
			combat_system.player_attack(action_id)
	)
	action_grid.add_child(button)

func _cooldown_for_action(action_id: String) -> int:
	var cooldowns: Dictionary = last_snapshot.get("cooldowns", {})
	if action_id == "force":
		return int(cooldowns.get("force", 0))
	return int(cooldowns.get(action_id, 0))

func _add_flee_button() -> void:
	var button := Button.new()
	button.text = "脱身"
	button.custom_minimum_size = COMBAT_ACTION_BUTTON_SIZE
	button.add_theme_font_size_override("font_size", 15)
	UI_ART.apply_button(button)
	var icon_path := GameData.get_skill_icon_path("kf_basic_dodge")
	if not icon_path.is_empty():
		button.icon = GameData.load_texture(icon_path)
		button.expand_icon = true
	button.pressed.connect(func() -> void:
		if combat_system != null:
			combat_system.flee()
	)
	action_grid.add_child(button)

func _refresh_status_chips(snapshot: Dictionary) -> void:
	if enemy_status_box == null or player_status_box == null:
		return
	_populate_status_box(enemy_status_box, snapshot.get("enemy_statuses", {}), false)
	_populate_status_box(player_status_box, snapshot.get("player_statuses", {}), true)

func _populate_status_box(box: HBoxContainer, statuses_value, align_right: bool) -> void:
	for child in box.get_children():
		box.remove_child(child)
		child.queue_free()
	var statuses: Dictionary = statuses_value if statuses_value is Dictionary else {}
	var added := 0
	for status_id in STATUS_ORDER:
		if not statuses.has(status_id):
			continue
		_add_status_chip(box, status_id, statuses.get(status_id, {}))
		added += 1
	for raw_status_id in statuses.keys():
		var status_id := str(raw_status_id)
		if STATUS_ORDER.has(status_id):
			continue
		_add_status_chip(box, status_id, statuses.get(raw_status_id, {}))
		added += 1
	if added == 0:
		_add_empty_status_chip(box, align_right)

func _add_status_chip(box: HBoxContainer, status_id: String, status_value) -> void:
	var status: Dictionary = status_value if status_value is Dictionary else {}
	var meta: Dictionary = STATUS_CHIP_META.get(status_id, {})
	var label := str(meta.get("label", status_id))
	var short := str(meta.get("short", label.substr(0, 1)))
	var turns: int = maxi(1, int(status.get("turns", 1)))
	var power := int(status.get("power", 0))
	var color: Color = meta.get("color", Color(0.78, 0.76, 0.68))
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(58, 25)
	chip.tooltip_text = _status_tooltip(label, status_id, turns, power)
	chip.add_theme_stylebox_override("panel", _status_chip_style(color))
	box.add_child(chip)

	var text := Label.new()
	text.text = "%s %d" % [short, turns]
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 13)
	text.add_theme_color_override("font_color", Color(0.98, 0.92, 0.78))
	UI_ART.apply_label_shadow(text, 0.62)
	chip.add_child(text)

func _add_empty_status_chip(box: HBoxContainer, align_right: bool) -> void:
	var chip := PanelContainer.new()
	chip.custom_minimum_size = Vector2(70 if align_right else 82, 25)
	chip.tooltip_text = "当前没有持续状态"
	chip.add_theme_stylebox_override("panel", _status_chip_style(Color(0.54, 0.50, 0.42), true))
	box.add_child(chip)

	var text := Label.new()
	text.text = "无状态"
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	text.add_theme_font_size_override("font_size", 13)
	text.add_theme_color_override("font_color", Color(0.66, 0.63, 0.55))
	UI_ART.apply_label_shadow(text, 0.40)
	chip.add_child(text)

func _status_tooltip(label: String, status_id: String, turns: int, power: int) -> String:
	if ["bleed", "poison", "burn"].has(status_id) and power > 0:
		return "%s：剩余 %d 回合，每回合 %d 点气血损失" % [label, turns, power]
	if status_id == "guard":
		return "%s：剩余 %d 回合，降低下一次承受伤害" % [label, turns]
	if status_id == "vulnerable":
		return "%s：剩余 %d 回合，下一次受击更重" % [label, turns]
	if status_id == "weaken":
		return "%s：剩余 %d 回合，出招伤害降低" % [label, turns]
	if status_id == "slow":
		return "%s：剩余 %d 回合，命中和脱身受影响" % [label, turns]
	if status_id == "frozen":
		return "%s：剩余 %d 回合，跳过行动" % [label, turns]
	return "%s：剩余 %d 回合" % [label, turns]

func _status_chip_style(color: Color, muted: bool = false) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	var alpha := 0.20 if muted else 0.30
	style.bg_color = Color(color.r * 0.34, color.g * 0.26, color.b * 0.22, alpha + 0.18)
	style.border_color = Color(color.r, color.g, color.b, 0.36 if muted else 0.72)
	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.corner_radius_top_left = 6
	style.corner_radius_top_right = 6
	style.corner_radius_bottom_left = 6
	style.corner_radius_bottom_right = 6
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 3
	style.content_margin_bottom = 3
	return style

func _play_latest_event(snapshot: Dictionary) -> void:
	if effect_label == null:
		return
	var events: Array = snapshot.get("events", [])
	if events.is_empty():
		return
	var latest: Dictionary = events[events.size() - 1]
	var event_id := int(latest.get("id", 0))
	if event_id <= last_effect_event_id:
		return
	last_effect_event_id = event_id
	var kind := str(latest.get("kind", ""))
	var target := str(latest.get("target", "enemy"))
	var label := str(latest.get("label", ""))
	var source := str(latest.get("source", ""))
	if label.is_empty():
		label = _effect_label_for_kind(kind)
	effect_label.text = "%s  %s" % [source, label] if not source.is_empty() else label
	effect_label.add_theme_color_override("font_color", _effect_color(kind, target))
	effect_label.position = _effect_position(target)
	effect_label.modulate.a = 1.0
	effect_timer = 0.9
	effect_label.show()

	# 打击视觉特效
	var mat := _ink_burst_overlay.material as ShaderMaterial
	if mat != null:
		if kind == "damage":
			# 墨爆裂（延迟 hitstop 时长，确保刀光/受击姿态先到位）
			var ink_delay := 0.075
			var is_player_hit := target == "player"
			mat.set_shader_parameter("intensity", 0.0)  # 重置
			if _ink_burst_tween != null:
				_ink_burst_tween.kill()
			_ink_burst_tween = create_tween()
			_ink_burst_tween.tween_interval(ink_delay)
			_ink_burst_tween.tween_callback(func():
				mat.set_shader_parameter("intensity", 1.0)
				mat.set_shader_parameter("burst_color", Color(0.78, 0.05, 0.04, 0.7) if is_player_hit else Color(0.03, 0.02, 0.01, 0.6)))
			_ink_burst_tween.tween_method(func(v): mat.set_shader_parameter("intensity", v), 1.0, 0.0, 0.6).set_ease(Tween.EASE_OUT)
			# 屏幕震动（同样延迟 hitstop 时长）
			_screen_shake(4.0 if is_player_hit else 2.5, 0.18, ink_delay)
		elif kind == "miss":
			mat.set_shader_parameter("intensity", 0.0)

func _effect_label_for_kind(kind: String) -> String:
	match kind:
		"miss":
			return "未中"
		"heal":
			return "回气"
		"mp":
			return "内力"
		"guard":
			return "守势"
		"phase":
			return "气势陡变"
		"stun":
			return "眩晕"
		_:
			return "命中"

func _effect_color(kind: String, target: String) -> Color:
	match kind:
		"damage":
			return Color(1.0, 0.35, 0.22) if target == "player" else Color(1.0, 0.78, 0.34)
		"miss":
			return Color(0.74, 0.76, 0.80)
		"heal":
			return Color(0.42, 0.95, 0.56)
		"mp":
			return Color(0.42, 0.70, 1.0)
		"guard":
			return Color(0.95, 0.78, 0.42)
		"phase":
			return Color(0.92, 0.45, 1.0)
		"stun":
			return Color(0.64, 0.82, 1.0)
		_:
			return Color(0.92, 0.86, 0.70)

func _effect_position(target: String) -> Vector2:
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(1280, 720)
	if target == "player":
		return Vector2(viewport_size.x * 0.22, viewport_size.y * 0.46)
	return Vector2(viewport_size.x * 0.62, viewport_size.y * 0.42)

func _screen_shake(amount: float, duration: float, delay: float = 0.0) -> void:
	var orig := position
	var shake_tween := create_tween()
	if delay > 0.0:
		shake_tween.tween_interval(delay)
	shake_tween.tween_method(func(v: Vector2): position = v, orig, orig + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amount, duration * 0.15).set_ease(Tween.EASE_IN)
	shake_tween.tween_method(func(v: Vector2): position = v, orig, orig + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amount * 0.5, duration * 0.15).set_ease(Tween.EASE_IN)
	shake_tween.tween_method(func(v: Vector2): position = v, orig, orig + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * amount * 0.3, duration * 0.15).set_ease(Tween.EASE_IN)
	shake_tween.tween_property(self, "position", orig, duration * 0.55).set_ease(Tween.EASE_OUT)
	shake_tween.tween_callback(func(): position = orig)

# ── 胜利金色粒子特效 ──

func _start_victory_effect() -> void:
	_victory_active = true
	_victory_particles.clear()
	# 创建金色粒子：从屏幕中央散开
	var viewport_size := get_viewport_rect().size
	if viewport_size.x <= 0.0 or viewport_size.y <= 0.0:
		viewport_size = Vector2(1280, 720)
	for i in range(30):
		var angle := randf_range(0.0, TAU)
		var dist := randf_range(30.0, 400.0)
		_victory_particles.append({
			"pos": viewport_size * 0.5,
			"target": viewport_size * 0.5 + Vector2(cos(angle), sin(angle)) * dist,
			"size": randf_range(3.0, 8.0),
			"color": Color(1.0, 0.82, 0.28, 1.0) if i % 2 == 0 else Color(1.0, 0.92, 0.52, 0.8),
			"life": 1.5 + randf_range(0.0, 0.8),
			"max_life": 2.0,
			"elapsed": 0.0,
		})

func _update_victory_particles(delta: float) -> void:
	if not _victory_active or _victory_particles.is_empty():
		return
	var all_dead := true
	for p in _victory_particles:
		p["elapsed"] = float(p["elapsed"]) + delta
		if float(p["elapsed"]) >= float(p["life"]):
			continue
		all_dead = false
		# 粒子会随时间停止并淡出
		var t: float = float(p["elapsed"]) / float(p["life"])
		var pos: Vector2 = p.get("pos", Vector2.ZERO)
		var target: Vector2 = p.get("target", pos)
		p["pos"] = pos.lerp(target, minf(1.0, t * 0.03))
	if all_dead:
		_victory_active = false
		_victory_particles.clear()
	queue_redraw()

func _draw() -> void:
	if _victory_active:
		_draw_victory_particles()

func _draw_victory_particles() -> void:
	var time_scale := 0.0
	if _victory_particles.size() > 0:
		var first: Dictionary = _victory_particles[0]
		time_scale = float(first.get("elapsed", 0.0))
	for p in _victory_particles:
		var elapsed := float(p.get("elapsed", 0.0))
		var life := float(p.get("life", 1.0))
		if elapsed >= life:
			continue
		var t: float = elapsed / life
		var pos: Vector2 = p.get("pos", Vector2.ZERO)
		var size := float(p.get("size", 4.0))
		var color: Color = p.get("color", Color(1.0, 0.85, 0.3))
		color.a = clampf(1.0 - t, 0.0, 1.0)
		# 金色粒子闪烁
		var glow := sin(elapsed * 8.0 + float(_victory_particles.find(p)) * 1.3) * 0.3 + 0.7
		color.a *= glow
		draw_circle(pos, size * (1.0 - t * 0.5), color)
		# 光晕
		var halo := color
		halo.a = color.a * 0.25
		draw_circle(pos, size * 2.5 * (1.0 + t * 0.3), halo)

func _clear_victory_effects() -> void:
	_victory_active = false
	_victory_particles.clear()

# ── 失败血色滤镜 ──

func _start_defeat_effect() -> void:
	_defeat_active = true
	# 创建血色覆盖层
	if _defeat_overlay == null or not is_instance_valid(_defeat_overlay):
		_defeat_overlay = ColorRect.new()
		_defeat_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_defeat_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_defeat_overlay.color = Color(0.6, 0.02, 0.02, 0.0)
		_defeat_overlay.show_behind_parent = true
		add_child(_defeat_overlay)
	else:
		_defeat_overlay.show()
	# 血色淡入 + 画面变暗
	var tween := create_tween()
	tween.tween_property(_defeat_overlay, "color", Color(0.4, 0.01, 0.01, 0.35), 0.8).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
	tween.parallel().tween_property(_defeat_overlay, "self_modulate:a", 0.8, 0.8).set_ease(Tween.EASE_IN)

func _update_defeat_effects(delta: float) -> void:
	if not _defeat_active:
		return

func _clear_defeat_effects() -> void:
	_defeat_active = false
	if _defeat_overlay != null and is_instance_valid(_defeat_overlay):
		_defeat_overlay.hide()
		_defeat_overlay.color = Color(0.6, 0.02, 0.02, 0.0)

func _unhandled_input(event: InputEvent) -> void:
	if not visible or result_panel == null or not result_panel.visible:
		return
	if event.is_action_pressed("ui_accept") or event.is_action_pressed("ui_cancel"):
		close_result_panel()
		get_viewport().set_input_as_handled()


# ── 时序对齐辅助 ──────────────────────────────────
## HP 条延迟 0.12s 才开始动画，与 CombatStage 命中时刻对齐
func _hit_aligned_delay() -> float:
	return 0.12
