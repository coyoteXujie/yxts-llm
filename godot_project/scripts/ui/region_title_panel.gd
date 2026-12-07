extends Control
class_name RegionTitlePanel

## 区域名称水墨浮现效果
## 进入新区域时，区域名称压在一条手绘感的墨色笔触上，从中间「洇」出来。
## 目标是商业 demo 的过场质感：墨幕 → 笔触铺开 → 标题浮现 → 停留 → 一起化开。

signal title_finished()

const FADE_IN := 0.50
const HOLD_DURATION := 2.40
const FADE_OUT := 0.55
const TITLE_FONT_SIZE := 54
const SUBTITLE_FONT_SIZE := 19

const PAPER_INK := Color(0.045, 0.038, 0.030)
const BRUSH_INK := Color(0.020, 0.017, 0.013)
const TITLE_INK := Color(0.965, 0.905, 0.742)
const SUBTITLE_INK := Color(0.855, 0.812, 0.678)
const ORNAMENT_INK := Color(0.933, 0.757, 0.353)

var _title_label: Label
var _subtitle_label: Label
var _ornament_label: Label
var _ink_overlay: ColorRect
var _tween: Tween

## 0..1：墨笔触的横向铺开进度，由 `_draw()` 读取
var _stroke_progress := 0.0
## 0..1：整块标题卡的整体不透明度
var _card_alpha := 0.0

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_build()
	hide()

func _build() -> void:
	# 墨色横批由 `_draw()` 自绘（柔边 + 笔触），不再用全屏 ColorRect + ink_splash：
	# ink_splash 在不透明纸色与墨色之间切换，会把整屏压成黑闪，且某些状态下直接不上屏。
	_ink_overlay = null

	# 居中对齐用 CenterContainer，避免手算 offset 在多分辨率下跑偏
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)

	var column := VBoxContainer.new()
	column.alignment = BoxContainer.ALIGNMENT_CENTER
	column.add_theme_constant_override("separation", 10)
	column.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(column)

	_ornament_label = _make_label("◆", 14, ORNAMENT_INK)
	_ornament_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.55))
	column.add_child(_ornament_label)

	_title_label = _make_label("平安镇", TITLE_FONT_SIZE, TITLE_INK)
	_title_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.82))
	_title_label.add_theme_constant_override("shadow_offset_x", 2)
	_title_label.add_theme_constant_override("shadow_offset_y", 3)
	_title_label.add_theme_constant_override("outline_size", 3)
	_title_label.add_theme_color_override("font_outline_color", Color(0.055, 0.045, 0.035, 0.72))
	column.add_child(_title_label)

	_subtitle_label = _make_label("", SUBTITLE_FONT_SIZE, SUBTITLE_INK)
	_subtitle_label.add_theme_color_override("font_shadow_color", Color(0.0, 0.0, 0.0, 0.65))
	_subtitle_label.add_theme_constant_override("shadow_offset_x", 1)
	_subtitle_label.add_theme_constant_override("shadow_offset_y", 2)
	column.add_child(_subtitle_label)

func _make_label(text: String, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.add_theme_font_override("font", UiTheme.title_font())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label

## 柔边墨色横批：3 列 × 4 行顶点色网格，上下与左右都渐隐，不留硬边。
func _draw_ink_band() -> void:
	var band_top := size.y * 0.30
	var band_bottom := size.y * 0.655
	var peak := 0.82 * _card_alpha
	var half_w := size.x * 0.455
	var cx := size.x * 0.5
	# 横向：最外侧透明 → 中段满值；纵向：上下两端透明 → 中段满值
	var col_x: Array[float] = [cx - half_w, cx - half_w * 0.86, cx + half_w * 0.86, cx + half_w]
	var col_a: Array[float] = [0.0, 1.0, 1.0, 0.0]
	var row_y: Array[float] = [band_top, band_top + size.y * 0.055, band_bottom - size.y * 0.065, band_bottom]
	var row_a: Array[float] = [0.0, 1.0, 1.0, 0.0]
	var ink := Color(0.030, 0.026, 0.023)
	for r in range(3):
		for c in range(3):
			var pts := PackedVector2Array([
				Vector2(col_x[c], row_y[r]),
				Vector2(col_x[c + 1], row_y[r]),
				Vector2(col_x[c + 1], row_y[r + 1]),
				Vector2(col_x[c], row_y[r + 1])
			])
			var a00: float = peak * row_a[r] * col_a[c]
			var a10: float = peak * row_a[r] * col_a[c + 1]
			var a11: float = peak * row_a[r + 1] * col_a[c + 1]
			var a01: float = peak * row_a[r + 1] * col_a[c]
			var cols := PackedColorArray([
				Color(ink.r, ink.g, ink.b, a00),
				Color(ink.r, ink.g, ink.b, a10),
				Color(ink.r, ink.g, ink.b, a11),
				Color(ink.r, ink.g, ink.b, a01)
			])
			draw_polygon(pts, cols)

func _draw() -> void:
	# 标题卡自绘：一条手绘感的墨色笔触（中段厚、两端飞白）+ 两道细横线。
	# 笔触的横向铺开由 `_stroke_progress` 控制，做出「一笔扫过」的过场感。
	if _card_alpha <= 0.01 or _stroke_progress <= 0.005:
		return
	_draw_ink_band()
	var center := size * 0.5
	var half_w := size.x * 0.315 * _stroke_progress
	var mid_h := 30.0
	var alpha := _card_alpha
	# 主笔触：上下两条错开的锥形带，模拟毛笔的中锋与侧锋
	for i in range(5):
		var t := float(i) / 4.0
		var y := center.y + (t - 0.5) * mid_h * 1.15
		var band_half := half_w * (1.0 - t * 0.16)
		var band_alpha := alpha * (0.55 - t * 0.075)
		var points := PackedVector2Array([
			Vector2(center.x - band_half, y - mid_h * 0.10),
			Vector2(center.x - band_half * 0.72, y + mid_h * 0.10),
			Vector2(center.x + band_half * 0.70, y + mid_h * 0.12),
			Vector2(center.x + band_half, y - mid_h * 0.08)
		])
		var colors := PackedColorArray([
			Color(BRUSH_INK.r, BRUSH_INK.g, BRUSH_INK.b, band_alpha * 0.35),
			Color(BRUSH_INK.r, BRUSH_INK.g, BRUSH_INK.b, band_alpha),
			Color(BRUSH_INK.r, BRUSH_INK.g, BRUSH_INK.b, band_alpha * 0.92),
			Color(BRUSH_INK.r, BRUSH_INK.g, BRUSH_INK.b, band_alpha * 0.30)
		])
		draw_polygon(points, colors)
	# 笔触边缘的飞白：几条随机的墨点，让笔触不死板
	for i in range(9):
		var seed := float(i)
		var px := center.x + (fposmod(seed * 0.37, 1.0) * 2.0 - 1.0) * half_w
		var py := center.y + (fposmod(seed * 0.71, 1.0) - 0.5) * mid_h * 1.5
		var r := 1.2 + fposmod(seed * 0.53, 1.0) * 2.4
		draw_circle(Vector2(px, py), r, Color(BRUSH_INK.r, BRUSH_INK.g, BRUSH_INK.b, alpha * 0.30))
	# 上下的细横线（题签感），随进度从中心向两侧展开
	var rule_alpha := alpha * 0.42
	draw_line(
		Vector2(center.x - half_w * 0.94, center.y - mid_h * 0.98),
		Vector2(center.x + half_w * 0.94, center.y - mid_h * 0.98),
		Color(ORNAMENT_INK.r, ORNAMENT_INK.g, ORNAMENT_INK.b, rule_alpha),
		1.2
	)
	draw_line(
		Vector2(center.x - half_w * 0.78, center.y + mid_h * 1.12),
		Vector2(center.x + half_w * 0.78, center.y + mid_h * 1.12),
		Color(ORNAMENT_INK.r, ORNAMENT_INK.g, ORNAMENT_INK.b, rule_alpha * 0.72),
		1.0
	)

## 显示区域标题浮现动画
## title: 区域名称
## subtitle: 副标题（区域类型/描述）
func show_title(title: String, subtitle: String = "") -> void:
	_title_label.text = title
	_subtitle_label.text = subtitle
	_subtitle_label.visible = not subtitle.is_empty()

	_title_label.modulate.a = 0.0
	_title_label.scale = Vector2(0.94, 0.94)
	_title_label.pivot_offset = _title_label.size * 0.5
	_ornament_label.modulate.a = 0.0
	_subtitle_label.modulate.a = 0.0
	_stroke_progress = 0.0
	_card_alpha = 0.0
	queue_redraw()

	show()

	if _tween != null and _tween.is_valid():
		_tween.kill()

	_tween = create_tween()
	_tween.set_parallel(true)
	# 墨幕洇开 + 笔触铺开
	_tween.tween_method(_set_stroke_progress, 0.0, 1.0, FADE_IN * 1.15).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
	# 标题浮现（不要弹跳，水墨讲究「稳」）
	_tween.tween_property(_title_label, "modulate:a", 1.0, FADE_IN * 0.85).set_ease(Tween.EASE_OUT).set_delay(0.12)
	_tween.tween_property(_title_label, "scale", Vector2.ONE, FADE_IN * 1.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_SINE).set_delay(0.12)
	_tween.tween_property(_ornament_label, "modulate:a", 1.0, 0.35).set_ease(Tween.EASE_OUT)
	_tween.tween_property(_subtitle_label, "modulate:a", 1.0, 0.45).set_ease(Tween.EASE_OUT).set_delay(0.32)

	# 停留
	_tween.chain().tween_interval(HOLD_DURATION)

	# 一起化开
	_tween.set_parallel(true)
	_tween.tween_property(_title_label, "modulate:a", 0.0, FADE_OUT * 0.8).set_ease(Tween.EASE_IN)
	_tween.tween_property(_title_label, "scale", Vector2(0.985, 0.985), FADE_OUT).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_SINE)
	_tween.tween_property(_subtitle_label, "modulate:a", 0.0, FADE_OUT * 0.6).set_ease(Tween.EASE_IN)
	_tween.tween_property(_ornament_label, "modulate:a", 0.0, FADE_OUT * 0.6).set_ease(Tween.EASE_IN)
	_tween.tween_method(_set_stroke_progress, 1.0, 0.0, FADE_OUT).set_ease(Tween.EASE_IN)

	_tween.chain().tween_callback(func() -> void:
		hide()
		title_finished.emit()
	)

func _set_stroke_progress(value: float) -> void:
	_stroke_progress = value
	_card_alpha = clampf(value * 1.6, 0.0, 1.0)
	queue_redraw()
