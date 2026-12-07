extends RefCounted
## PanelKit — 面板统一视觉工具库（水墨宣纸 + 金线）
##
## 仅被 ui/ 下的功能面板引用。所有颜色、间距、字体层级集中在这里，
## 保证背包/任务/舆图/商店/锻造/图鉴/门派/灵宠/修炼 八个面板视觉一致。

# ── 色板 ────────────────────────────────────────────────
const UI_THEME := preload("res://scripts/ui/ui_theme.gd")

const PAPER := Color(0.075, 0.066, 0.050, 0.975)
const PAPER_2 := Color(0.110, 0.097, 0.073, 0.94)
const PAPER_3 := Color(0.148, 0.128, 0.096, 0.95)
const PAPER_DIM := Color(0.092, 0.083, 0.065, 0.90)

const GOLD := Color(0.824, 0.678, 0.431)
const GOLD_BRIGHT := Color(0.980, 0.860, 0.580)
const GOLD_SOFT := Color(0.560, 0.470, 0.310)
const LINE := Color(0.560, 0.470, 0.310, 0.45)

const TEXT := Color(0.910, 0.870, 0.780)
const TEXT_DIM := Color(0.640, 0.598, 0.510)
const TEXT_FAINT := Color(0.435, 0.405, 0.345)

const OK := Color(0.565, 0.760, 0.475)
const WARN := Color(0.900, 0.700, 0.300)
const BAD := Color(0.880, 0.380, 0.310)
const MP := Color(0.450, 0.640, 0.860)
const STORY := Color(0.960, 0.780, 0.400)
const SIDE := Color(0.520, 0.720, 0.700)
const DAILY := Color(0.720, 0.600, 0.880)

const ROW_HOVER := Color(0.200, 0.172, 0.120, 0.95)
const ROW_SELECTED := Color(0.260, 0.205, 0.115, 0.98)

# ── StyleBox ────────────────────────────────────────────
static func flat(bg: Color, border: Color, radius: int = 8, width: int = 1, margins: Vector4 = Vector4(14, 10, 14, 10)) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = bg
	style.border_color = border
	style.border_width_left = width
	style.border_width_right = width
	style.border_width_top = width
	style.border_width_bottom = width
	style.corner_radius_top_left = radius
	style.corner_radius_top_right = radius
	style.corner_radius_bottom_left = radius
	style.corner_radius_bottom_right = radius
	style.content_margin_left = margins.x
	style.content_margin_top = margins.y
	style.content_margin_right = margins.z
	style.content_margin_bottom = margins.w
	style.anti_aliasing = true
	return style

static func panel_style() -> StyleBoxFlat:
	var style := flat(PAPER, GOLD_SOFT, 12, 2, Vector4(22, 16, 22, 16))
	style.shadow_color = Color(0.0, 0.0, 0.0, 0.55)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 6)
	return style

static func card_style(bg: Color = PAPER_2) -> StyleBoxFlat:
	return flat(bg, Color(0.560, 0.470, 0.310, 0.30), 8, 1, Vector4(12, 9, 12, 9))

static func slot_style(bg: Color = PAPER_2, border: Color = Color(0.560, 0.470, 0.310, 0.55), width: int = 1) -> StyleBoxFlat:
	return flat(bg, border, 6, width, Vector4(4, 4, 4, 4))

static func row_style(bg: Color, accent: Color) -> StyleBoxFlat:
	var style := flat(bg, Color(0.560, 0.470, 0.310, 0.24), 6, 1, Vector4(11, 7, 12, 7))
	style.border_width_left = 4
	style.border_color = Color(accent.r, accent.g, accent.b, 0.85)
	return style

# ── 文本 ────────────────────────────────────────────────
static func label(text_value: String, font_size: int = 15, color: Color = TEXT) -> Label:
	var node := Label.new()
	node.text = text_value
	node.add_theme_font_size_override("font_size", font_size)
	node.add_theme_font_override("font", UI_THEME.body_font())
	node.add_theme_color_override("font_color", color)
	node.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.6))
	node.add_theme_constant_override("shadow_offset_x", 1)
	node.add_theme_constant_override("shadow_offset_y", 1)
	return node

static func dim_label(text_value: String, font_size: int = 13) -> Label:
	return label(text_value, font_size, TEXT_DIM)

static func title_label(text_value: String, font_size: int = 26) -> Label:
	var node := label(text_value, font_size, GOLD_BRIGHT)
	node.add_theme_font_override("font", UI_THEME.title_font())
	return node

static func divider(color: Color = LINE, height: int = 1) -> ColorRect:
	var line := ColorRect.new()
	line.color = color
	line.custom_minimum_size = Vector2(0, height)
	line.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return line

static func spacer(expand_h: bool = true) -> Control:
	var node := Control.new()
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	if expand_h:
		node.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return node

# ── 外壳 ────────────────────────────────────────────────
## 统一面板外壳：居中固定尺寸 + 标题栏 + 正文区
## 返回 {"panel": PanelContainer, "header": HBoxContainer, "body": VBoxContainer}
static func make_shell(parent: Control, size: Vector2, title_text: String, subtitle_text: String = "") -> Dictionary:
	var panel := PanelContainer.new()
	panel.anchor_left = 0.5
	panel.anchor_top = 0.5
	panel.anchor_right = 0.5
	panel.anchor_bottom = 0.5
	panel.offset_left = -size.x * 0.5
	panel.offset_top = -size.y * 0.5
	panel.offset_right = size.x * 0.5
	panel.offset_bottom = size.y * 0.5
	panel.add_theme_stylebox_override("panel", panel_style())
	parent.add_child(panel)

	var outer := VBoxContainer.new()
	outer.add_theme_constant_override("separation", 10)
	panel.add_child(outer)

	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	outer.add_child(header)

	var title := title_label(title_text)
	header.add_child(title)

	if not subtitle_text.is_empty():
		var sub := dim_label(subtitle_text, 14)
		sub.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		header.add_child(sub)

	header.add_child(spacer())
	outer.add_child(divider())

	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	outer.add_child(body)

	return {"panel": panel, "header": header, "body": body, "outer": outer}

## 小胶囊标签（货币 / 状态）
static func chip(text_value: String, color: Color = GOLD, font_size: int = 13) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", flat(Color(color.r * 0.16, color.g * 0.14, color.b * 0.10, 0.9), Color(color.r, color.g, color.b, 0.55), 10, 1, Vector4(10, 3, 10, 3)))
	box.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := label(text_value, font_size, color)
	box.add_child(text)
	return box

# ── 空状态 ──────────────────────────────────────────────
## 水墨风空状态：淡色图形 + 一句提示 + 小字说明
static func empty_state(glyph_text: String, text_value: String, hint: String = "") -> Control:
	var center := CenterContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.size_flags_vertical = Control.SIZE_EXPAND_FILL
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 6)
	center.add_child(box)

	var glyph := label(glyph_text, 46, Color(0.560, 0.470, 0.310, 0.30))
	glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(glyph)

	var main := label(text_value, 16, Color(0.720, 0.660, 0.540, 0.72))
	main.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	box.add_child(main)

	if not hint.is_empty():
		var hint_label := label(hint, 13, Color(0.500, 0.470, 0.400, 0.72))
		hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		box.add_child(hint_label)

	return center

# ── 进度条 ──────────────────────────────────────────────
## 细墨线进度条：底槽 + 填充 + 可选数值文本
static func progress_bar(value: int, max_value: int, color: Color, width: int = 160, height: int = 6) -> Control:
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(width, height)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE

	var track := ColorRect.new()
	track.color = Color(0.30, 0.27, 0.21, 0.55)
	track.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	track.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(track)

	var ratio := 0.0
	if max_value > 0:
		ratio = clampf(float(value) / float(max_value), 0.0, 1.0)
	var fill := ColorRect.new()
	fill.color = color
	fill.anchor_left = 0.0
	fill.anchor_top = 0.0
	fill.anchor_right = 0.0
	fill.anchor_bottom = 1.0
	fill.offset_left = 0.0
	fill.offset_top = 0.0
	fill.offset_right = maxf(1.0, float(width) * ratio)
	fill.offset_bottom = 0.0
	fill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(fill)
	return holder

# ── 语义颜色 ────────────────────────────────────────────
static func quality_color(rarity: String) -> Color:
	match rarity:
		"legendary":
			return Color(0.980, 0.760, 0.320)
		"epic":
			return Color(0.760, 0.520, 0.920)
		"rare":
			return Color(0.420, 0.680, 0.920)
		"uncommon":
			return Color(0.500, 0.800, 0.480)
	return Color(0.580, 0.540, 0.440)

static func quality_name(rarity: String) -> String:
	match rarity:
		"legendary":
			return "传说"
		"epic":
			return "史诗"
		"rare":
			return "稀有"
		"uncommon":
			return "精良"
	return "普通"

static func type_glyph(item_type: String) -> String:
	match item_type:
		"consumable":
			return "丹"
		"weapon":
			return "刃"
		"armor":
			return "甲"
		"accessory":
			return "佩"
		"material":
			return "材"
		"book":
			return "卷"
		"quest":
			return "信"
		"currency":
			return "银"
	return "物"

static func region_glyph(region_type: String) -> String:
	match region_type:
		"city":
			return "城"
		"town":
			return "镇"
		"sect":
			return "派"
	return "野"

## 地貌 id → 中文（数据里 terrain 存的是英文 id）
static func terrain_name(terrain_id: String) -> String:
	const TERRAINS := {
		"bamboo": "竹林", "bath": "汤池", "canal": "运河", "city": "城郭",
		"cliff": "断崖", "daoist_sect": "道观", "desert": "荒漠", "field": "田畴",
		"flower_forest": "花林", "ford": "渡口", "forest": "密林", "fortress": "堡垒",
		"garden": "园林", "gorge": "峡谷", "ice_cave": "冰窟", "lake": "湖泽",
		"lake_palace": "水榭", "marsh": "沼泽", "mound": "土丘", "mountain": "山岭",
		"mystic": "秘境", "oasis": "绿洲", "pass": "关隘", "plain": "平原",
		"plain_city": "城郊", "plateau": "高原", "river": "江河", "river_city": "江城",
		"river_valley": "河谷", "sect": "山门", "shadow_sect": "暗门", "snow_sect": "雪岭",
		"spring": "泉眼", "starter_town": "小镇", "tide": "潮汐", "town": "集镇",
		"valley": "山谷", "volcanic": "火山", "water_city": "水城", "water_town": "水乡",
		"waterway": "水道", "weir": "堰坝"
	}
	return str(TERRAINS.get(terrain_id, ""))

## 区域类型配色（城池金、小镇暗金、门派青绿、荒野苍绿）
static func region_color(region_type: String) -> Color:
	match region_type:
		"city":
			return Color(0.898, 0.741, 0.478)
		"town":
			return Color(0.760, 0.647, 0.435)
		"sect":
			return Color(0.596, 0.760, 0.588)
	return Color(0.512, 0.612, 0.435)

static func danger_color(danger: int) -> Color:
	if danger >= 4:
		return BAD
	if danger >= 3:
		return Color(0.850, 0.560, 0.320)
	if danger >= 2:
		return WARN
	return OK

static func danger_name(danger: int) -> String:
	if danger >= 4:
		return "险地"
	if danger >= 3:
		return "危险"
	if danger >= 2:
		return "谨慎"
	return "安全"

# ── 图像 ────────────────────────────────────────────────
static func icon_texture(path: String) -> Texture2D:
	if path.is_empty():
		return null
	return GameData.load_texture(path)

## 带底色的图标框（无贴图时显示类型字形）
static func glyph_box(glyph_text: String, color: Color, box_size: int = 38, font_size: int = 18) -> PanelContainer:
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(box_size, box_size)
	frame.add_theme_stylebox_override("panel", flat(Color(color.r * 0.18, color.g * 0.16, color.b * 0.13, 0.9), Color(color.r, color.g, color.b, 0.40), 6, 1, Vector4(0, 0, 0, 0)))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var text := label(glyph_text, font_size, color)
	text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	frame.add_child(text)
	return frame

## 物品图标；缺图时退回字形框
static func item_icon_box(item_id: String, item: Dictionary, box_size: int = 42) -> Control:
	var path := GameData.get_item_icon_path(item_id)
	var texture := icon_texture(path)
	if texture == null:
		return glyph_box(str(type_glyph(str(item.get("type", "")))), quality_color(str(item.get("rarity", ""))), box_size)
	var frame := PanelContainer.new()
	frame.custom_minimum_size = Vector2(box_size, box_size)
	frame.add_theme_stylebox_override("panel", flat(PAPER_3, Color(0.560, 0.470, 0.310, 0.35), 6, 1, Vector4(3, 3, 3, 3)))
	frame.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var rect := TextureRect.new()
	rect.texture = texture
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.add_child(rect)
	return frame

## 把面板提到同级节点最上层，避免被压暗层或后来创建的面板盖住（穿模）
static func bring_to_front(control: Control) -> void:
	if control == null:
		return
	_move_to_top(control)
	# 面板管理器的压暗层是「打开动画之后」才挂到同级最后一位的，
	# 必须等到下一帧再提一次，否则压暗层会盖在面板上面（整块面板发灰）。
	if control.is_inside_tree():
		var tree: SceneTree = control.get_tree()
		if tree != null:
			tree.process_frame.connect(func() -> void:
				if is_instance_valid(control):
					_move_to_top(control)
			, CONNECT_ONE_SHOT)

static func _move_to_top(control: Control) -> void:
	var parent: Node = control.get_parent()
	if parent == null:
		return
	parent.move_child(control, parent.get_child_count() - 1)

## 统一的淡入：只动 alpha，不缩放（缩放会把全屏遮罩一起缩，出现穿模）
## 用 SceneTreeTimer 兜底，即使 tween 被面板管理器打断也不会卡在半透明
static func animate_open(control: Control) -> void:
	if control == null:
		return
	control.show()
	control.scale = Vector2.ONE
	control.modulate.a = 0.0
	var tween: Tween = control.create_tween()
	tween.tween_property(control, "modulate:a", 1.0, 0.16).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	var tree: SceneTree = control.get_tree()
	if tree != null:
		tree.create_timer(0.26).timeout.connect(func() -> void:
			if is_instance_valid(control):
				control.modulate.a = 1.0
		)

## 统一的淡出：tween + SceneTreeTimer 双保险，保证一定隐藏并复原 alpha
static func animate_close(control: Control) -> void:
	if control == null:
		return
	control.modulate.a = 1.0
	var tween: Tween = control.create_tween()
	tween.tween_property(control, "modulate:a", 0.0, 0.12)
	var tree: SceneTree = control.get_tree()
	if tree != null:
		tree.create_timer(0.14).timeout.connect(func() -> void:
			if is_instance_valid(control):
				control.hide()
				control.modulate.a = 1.0
				control.scale = Vector2.ONE
		)
	else:
		control.hide()

## 竖向弹簧：把下面的内容顶到底部
static func vspacer() -> Control:
	var node := Control.new()
	node.size_flags_vertical = Control.SIZE_EXPAND_FILL
	node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return node

## 章节小标题（左侧金色短竖线 + 文本）
static func section_header(text_value: String, trailing: String = "") -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var mark := ColorRect.new()
	mark.color = GOLD
	mark.custom_minimum_size = Vector2(3, 16)
	mark.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(mark)
	row.add_child(label(text_value, 15, GOLD))
	row.add_child(spacer())
	if not trailing.is_empty():
		row.add_child(dim_label(trailing, 13))
	return row

# ── 常用控件 ────────────────────────────────────────────
## 分段标签按钮（toggle 模式，配合 ButtonGroup 使用）
static func tab_button(text_value: String, min_size: Vector2 = Vector2(96, 32)) -> Button:
	var button := Button.new()
	button.text = text_value
	button.toggle_mode = true
	button.custom_minimum_size = min_size
	button.add_theme_font_size_override("font_size", 14)
	button.add_theme_font_override("font", UI_THEME.ui_font())
	button.add_theme_stylebox_override("normal", flat(PAPER_2, Color(0.560, 0.470, 0.310, 0.26), 6, 1, Vector4(12, 6, 12, 6)))
	button.add_theme_stylebox_override("hover", flat(PAPER_3, Color(0.560, 0.470, 0.310, 0.55), 6, 1, Vector4(12, 6, 12, 6)))
	button.add_theme_stylebox_override("pressed", flat(Color(0.250, 0.200, 0.118, 0.98), GOLD, 6, 2, Vector4(12, 6, 12, 6)))
	button.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	button.add_theme_color_override("font_color", TEXT_DIM)
	button.add_theme_color_override("font_hover_color", TEXT)
	button.add_theme_color_override("font_pressed_color", GOLD_BRIGHT)
	button.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.5))
	return button

## 竖向滚动容器
static func scroll() -> ScrollContainer:
	var sc := ScrollContainer.new()
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_style_scrollbar(sc)
	return sc

## 给滚动条套一层暗色墨线皮肤（默认主题的亮灰滚动条很出戏）
static func _style_scrollbar(sc: ScrollContainer) -> void:
	var bar: VScrollBar = sc.get_v_scroll_bar()
	bar.custom_minimum_size = Vector2(8, 0)
	var track := flat(Color(0.180, 0.155, 0.115, 0.35), Color(0, 0, 0, 0), 4, 0, Vector4(2, 2, 2, 2))
	bar.add_theme_stylebox_override("scroll", track)
	var grab := flat(Color(0.560, 0.470, 0.310, 0.55), Color(0, 0, 0, 0), 4, 0, Vector4(2, 2, 2, 2))
	bar.add_theme_stylebox_override("grabber", grab)
	bar.add_theme_stylebox_override("grabber_highlight", flat(Color(0.824, 0.678, 0.431, 0.70), Color(0, 0, 0, 0), 4, 0, Vector4(2, 2, 2, 2)))
	bar.add_theme_stylebox_override("grabber_pressed", flat(GOLD_BRIGHT, Color(0, 0, 0, 0), 4, 0, Vector4(2, 2, 2, 2)))

## 卡片容器
static func card(bg: Color = PAPER_2) -> PanelContainer:
	var box := PanelContainer.new()
	box.add_theme_stylebox_override("panel", card_style(bg))
	return box

## 左侧色条卡片（用于列表行 / 任务条目）
static func accent_card(bg: Color, accent: Color) -> PanelContainer:
	var box := PanelContainer.new()
	var style := card_style(bg)
	style.border_width_left = 4
	style.border_color = Color(accent.r, accent.g, accent.b, 0.80)
	box.add_theme_stylebox_override("panel", style)
	return box

## 空状态容器（带尺寸，供直接塞进 VBox）
static func empty_box(glyph_text: String, text_value: String, hint: String = "") -> Control:
	var holder := PK_EMPTY(glyph_text, text_value, hint)
	holder.custom_minimum_size = Vector2(0, 220)
	return holder

static func PK_EMPTY(glyph_text: String, text_value: String, hint: String) -> Control:
	return empty_state(glyph_text, text_value, hint)
