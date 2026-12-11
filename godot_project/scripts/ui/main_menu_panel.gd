extends Control
## 主菜单面板
class_name MainMenuPanel

const UI_ART := preload("res://scripts/ui/ui_art.gd")

signal new_game_requested()
signal continue_requested()
signal resume_requested()
signal save_requested()

var resume_button: Button
var save_button: Button
var continue_button: Button
var settings_button: Button
var music_button: Button
var save_summary_label: Label
var can_resume_game := false

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_build()

func show_menu(can_resume: bool = false) -> void:
	can_resume_game = can_resume
	_refresh_action_state()
	show()
	GameState.set_mode(GameState.Mode.MENU)

func refresh_menu_state() -> void:
	_refresh_action_state()

func _build() -> void:
	var backdrop := UI_ART.full_rect_texture(UI_ART.MAIN_MENU_BACKDROP)
	add_child(backdrop)

	var global_shade := ColorRect.new()
	global_shade.color = Color(0.018, 0.017, 0.014, 0.22)
	global_shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	global_shade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(global_shade)

	add_child(_build_scrim())

	var panel := PanelContainer.new()
	panel.position = Vector2(74, 40)
	panel.size = Vector2(500, 640)
	panel.add_theme_stylebox_override("panel", UI_ART.panel_texture_style(Vector4(30, 22, 30, 22)))
	add_child(panel)

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 9)
	panel.add_child(box)

	var title := Label.new()
	title.text = "白金英雄坛说"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 44)
	title.add_theme_color_override("font_color", Color(1.0, 0.80, 0.36))
	title.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.90))
	title.add_theme_constant_override("shadow_offset_x", 2)
	title.add_theme_constant_override("shadow_offset_y", 3)
	box.add_child(title)

	# 标题下金线
	var title_line := ColorRect.new()
	title_line.custom_minimum_size = Vector2(240, 2)
	title_line.color = Color(0.82, 0.62, 0.28, 0.60)
	title_line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(title_line)

	var subtitle := Label.new()
	subtitle.text = "一局可继续成长的江湖"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 18)
	subtitle.add_theme_color_override("font_color", Color(0.86, 0.78, 0.60))
	UI_ART.apply_label_shadow(subtitle, 0.70)
	box.add_child(subtitle)

	save_summary_label = Label.new()
	save_summary_label.custom_minimum_size = Vector2(440, 76)
	save_summary_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	save_summary_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	save_summary_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	save_summary_label.add_theme_font_size_override("font_size", 14)
	save_summary_label.add_theme_constant_override("line_spacing", 7)
	save_summary_label.add_theme_color_override("font_color", Color(0.86, 0.82, 0.70))
	UI_ART.apply_label_shadow(save_summary_label, 0.65)
	box.add_child(save_summary_label)

	resume_button = _menu_button("返回江湖")
	resume_button.pressed.connect(func() -> void:
		hide()
		resume_requested.emit()
	)
	box.add_child(resume_button)

	var new_button := _menu_button("新的江湖")
	new_button.pressed.connect(func() -> void:
		hide()
		new_game_requested.emit()
	)
	box.add_child(new_button)

	continue_button = _menu_button("继续江湖")
	continue_button.pressed.connect(func() -> void:
		hide()
		continue_requested.emit()
	)
	box.add_child(continue_button)

	save_button = _menu_button("保存当前")
	save_button.pressed.connect(func() -> void:
		save_requested.emit()
	)
	box.add_child(save_button)

	music_button = _menu_button("音乐：开启")
	music_button.pressed.connect(func() -> void:
		_toggle_music()
	)
	box.add_child(music_button)

	settings_button = _menu_button("音效：开启")
	settings_button.pressed.connect(func() -> void:
		_toggle_sfx()
	)
	box.add_child(settings_button)

	var quit_button := _menu_button("退出")
	quit_button.pressed.connect(func() -> void: get_tree().quit())
	box.add_child(quit_button)

	var tips := Label.new()
	tips.text = "WASD 移动  T 交谈  F 战斗  B 背包  J 任务  K 修炼  M 地图"
	tips.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	tips.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tips.add_theme_font_size_override("font_size", 15)
	tips.add_theme_color_override("font_color", Color(0.70, 0.66, 0.55))
	box.add_child(tips)

## 左侧压暗用渐变蒙版：从左边实色平滑过渡到右侧全透明，
## 避免用硬边 ColorRect 造成画面正中被切成两半的「拼贴感」。
func _build_scrim() -> Control:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var horizontal := Gradient.new()
	horizontal.offsets = PackedFloat32Array([0.0, 0.30, 0.52, 0.78])
	horizontal.colors = PackedColorArray([
		Color(0.016, 0.013, 0.010, 0.96),
		Color(0.016, 0.013, 0.010, 0.90),
		Color(0.016, 0.013, 0.010, 0.46),
		Color(0.016, 0.013, 0.010, 0.0)
	])
	var horizontal_rect := TextureRect.new()
	horizontal_rect.texture = _gradient_texture(horizontal, 512, 8)
	horizontal_rect.stretch_mode = TextureRect.STRETCH_SCALE
	horizontal_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	horizontal_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(horizontal_rect)

	var vertical := Gradient.new()
	vertical.offsets = PackedFloat32Array([0.0, 0.62, 1.0])
	vertical.colors = PackedColorArray([
		Color(0.010, 0.009, 0.008, 0.0),
		Color(0.010, 0.009, 0.008, 0.18),
		Color(0.010, 0.009, 0.008, 0.62)
	])
	var vertical_rect := TextureRect.new()
	vertical_rect.texture = _gradient_texture(vertical, 8, 256)
	vertical_rect.stretch_mode = TextureRect.STRETCH_SCALE
	vertical_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	vertical_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	root.add_child(vertical_rect)
	return root

func _gradient_texture(gradient: Gradient, width: int, height: int) -> GradientTexture2D:
	var texture := GradientTexture2D.new()
	texture.gradient = gradient
	texture.width = width
	texture.height = height
	texture.fill_from = Vector2(0, 0)
	texture.fill_to = Vector2(1, 0) if width >= height else Vector2(0, 1)
	return texture

func _menu_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(320, 40)
	button.add_theme_font_size_override("font_size", 16)
	UI_ART.apply_button(button)
	return button

func _refresh_action_state() -> void:
	if resume_button != null:
		resume_button.visible = can_resume_game
	if save_button != null:
		save_button.visible = can_resume_game
	if continue_button != null:
		continue_button.disabled = not GameState.has_save()
		continue_button.text = "读取存档" if can_resume_game else "继续江湖"
	if settings_button != null:
		settings_button.text = "音效：%s" % ("关闭" if _is_sfx_muted() else "开启")
	if music_button != null:
		music_button.text = "音乐：%s" % ("关闭" if _is_music_muted() else "开启")
	_refresh_save_summary()

## 音乐（BGM + 环境音）与音效（短音频）是两个独立开关。
## 全部走 AudioManager：它负责同步总线静音、停/恢复长音轨，并把选择写进
## settings.cfg —— 直接改 AudioServer 的话重启会被设置文件改回来。
func _audio() -> Node:
	return get_node_or_null("/root/AudioManager")

func _toggle_music() -> void:
	var am := _audio()
	if am != null and am.has_method("toggle_music_muted"):
		am.call("toggle_music_muted")
	_refresh_action_state()
	EventBus.emit_toast("音乐已%s" % ("关闭" if _is_music_muted() else "开启"))

func _toggle_sfx() -> void:
	var am := _audio()
	if am != null and am.has_method("toggle_sfx_muted"):
		am.call("toggle_sfx_muted")
	else:
		var bus := _master_bus_index()
		if bus >= 0:
			AudioServer.set_bus_mute(bus, not AudioServer.is_bus_mute(bus))
	_refresh_action_state()
	EventBus.emit_toast("音效已%s" % ("关闭" if _is_sfx_muted() else "开启"))

func _is_music_muted() -> bool:
	var am := _audio()
	if am != null and am.has_method("is_music_muted"):
		return bool(am.call("is_music_muted"))
	return false

func _is_sfx_muted() -> bool:
	var am := _audio()
	if am != null and am.has_method("is_sfx_muted"):
		return bool(am.call("is_sfx_muted"))
	var bus := _master_bus_index()
	return bus >= 0 and AudioServer.is_bus_mute(bus)

func _master_bus_index() -> int:
	return AudioServer.get_bus_index("Master")

func _refresh_save_summary() -> void:
	if save_summary_label == null:
		return
	if not GameState.has_save():
		save_summary_label.text = "尚无存档\n开局目标 · 在平安镇寻到线索\n打赢第一场除恶战，开启江湖主线"
		return
	var summary := GameState.get_save_summary()
	if summary.is_empty():
		save_summary_label.text = "存档可读取\n摘要暂不可用，继续后将在游戏内恢复状态。"
		return
	save_summary_label.text = "%s  等级%d  %s\n第%d天 %02d:00  %s  ·  %s\n进行中 %d  已完成 %d\n%s" % [
		str(summary.get("player_name", "少侠")),
		int(summary.get("level", 1)),
		str(summary.get("faction", "无门无派")),
		int(summary.get("day", 1)),
		int(summary.get("hour", 8)),
		str(summary.get("weather", "晴朗")),
		str(summary.get("region_name", "未知之地")),
		int(summary.get("active_count", 0)),
		int(summary.get("completed_count", 0)),
		str(summary.get("active_quest", "自由探索江湖"))
	]
