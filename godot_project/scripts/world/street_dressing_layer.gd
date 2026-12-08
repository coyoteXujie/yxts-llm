extends Node2D
## 街面陈设层 (Street dressing)
##
## 原生舞台场景（预渲染贴图三层）只画到"街面"为止，屏幕下方会留下
## 一大块没有细节的平灰地面，画面重心被吊在上半部。
## 这一层专门补街面细节：石板错缝、水洼反光、街边杂物、近景压深。
##
## 只画程序化低透明度内容，不参与逻辑，不影响碰撞与寻路。
## 由 local_area_map.gd 创建并 setup()，z_index 放在舞台贴图之上、人物之下。

const TILE_HINT := 48.0

var world_size := Vector2(2784.0, 1920.0)
var palette: Dictionary = {}
var region_id := ""

## 街面上沿所在比例（世界坐标 0~1）
const GROUND_TOP_RATIO := 0.505


func setup(size: Vector2, region_palette: Dictionary, id: String) -> void:
	world_size = size
	palette = region_palette
	region_id = id
	queue_redraw()


func _ready() -> void:
	if palette.is_empty():
		palette = {
			"floor": Color(0.20, 0.18, 0.15),
			"accent": Color(0.72, 0.58, 0.34),
		}


func _draw() -> void:
	if world_size.x <= 0.0 or world_size.y <= 0.0:
		return
	var floor_color: Color = palette.get("floor", Color(0.20, 0.18, 0.15))
	var accent: Color = palette.get("accent", Color(0.72, 0.58, 0.34))
	var top_y := world_size.y * GROUND_TOP_RATIO
	var bottom_y := world_size.y
	var tile_hint := world_size.y / 40.0

	_draw_stone_seams(top_y, bottom_y, floor_color, tile_hint)
	_draw_puddles(top_y, bottom_y, floor_color, tile_hint)
	_draw_props(top_y, bottom_y, floor_color, accent, tile_hint)
	_draw_near_fade(bottom_y, tile_hint)


## 石板错缝：横缝越靠下越稀，竖缝向灭点收拢，避免出现"满屏横线"的观感。
func _draw_stone_seams(top_y: float, bottom_y: float, floor_color: Color, tile_hint: float) -> void:
	var seam := floor_color.darkened(0.45)
	var rows := 10
	for row in range(rows):
		var t := float(row) / float(rows - 1)
		var y := lerpf(top_y, bottom_y - tile_hint * 0.4, pow(t, 1.4))
		var inset := lerpf(world_size.x * 0.06, world_size.x * -0.08, t)
		draw_line(
			Vector2(inset, y),
			Vector2(world_size.x - inset, y),
			Color(seam.r, seam.g, seam.b, 0.09 + t * 0.10),
			1.0 + t * 2.2
		)
	for row in range(rows - 1):
		var t0 := float(row) / float(rows - 1)
		var t1 := float(row + 1) / float(rows - 1)
		var y0 := lerpf(top_y, bottom_y - tile_hint * 0.4, pow(t0, 1.4))
		var y1 := lerpf(top_y, bottom_y - tile_hint * 0.4, pow(t1, 1.4))
		var cols := 7 + row
		for col in range(cols + 1):
			var u := float(col) / float(cols)
			if row % 2 == 1:
				u += 0.5 / float(cols)
				if u > 1.0:
					continue
			var width0 := world_size.x * (1.0 - lerpf(0.12, -0.16, t0))
			var width1 := world_size.x * (1.0 - lerpf(0.12, -0.16, t1))
			var x0 := lerpf(world_size.x * 0.06, world_size.x * -0.08, t0) + u * width0
			var x1 := lerpf(world_size.x * 0.06, world_size.x * -0.08, t1) + u * width1
			draw_line(
				Vector2(x0, y0),
				Vector2(x1, y1),
				Color(seam.r, seam.g, seam.b, 0.06 + t0 * 0.06),
				0.9 + t0 * 1.4
			)


## 水洼：低透明度椭圆 + 一道高光，让平灰地面有一点反射层次。
func _draw_puddles(top_y: float, bottom_y: float, floor_color: Color, tile_hint: float) -> void:
	for i in range(6):
		var seed := _seed_of(i * 37 + 11, 4211)
		var u := 0.10 + float(seed % 1000) / 999.0 * 0.80
		var v := 0.30 + float((seed / 7) % 1000) / 999.0 * 0.66
		var center := Vector2(world_size.x * u, lerpf(top_y, bottom_y, v))
		var radius := Vector2(tile_hint * (1.6 + v * 2.4), tile_hint * (0.22 + v * 0.26))
		_draw_ellipse(center, radius, Color(floor_color.lightened(0.30).r, floor_color.lightened(0.30).g, floor_color.lightened(0.30).b, 0.09 + v * 0.07))
		draw_line(
			center + Vector2(-radius.x * 0.50, -radius.y * 0.30),
			center + Vector2(radius.x * 0.22, -radius.y * 0.52),
			Color(0.94, 0.92, 0.84, 0.12),
			1.4
		)


## 街边杂物：木箱 / 酒坛 / 竹筐，靠两侧摆，中间留给人物走位。
func _draw_props(top_y: float, bottom_y: float, floor_color: Color, accent: Color, tile_hint: float) -> void:
	# spot.y 是「地面带内的比例」：0 靠近屋檐，1 贴着画面底边。
	# 之前取 0.58~0.97，箱子全落到镜头外面去了，看起来像什么都没加。
	var spots: Array[Vector2] = [
		Vector2(0.075, 0.10), Vector2(0.16, 0.26), Vector2(0.048, 0.40),
		Vector2(0.925, 0.12), Vector2(0.855, 0.28), Vector2(0.952, 0.42),
		Vector2(0.26, 0.44), Vector2(0.74, 0.45),
	]
	for idx in range(spots.size()):
		var spot: Vector2 = spots[idx]
		var base := Vector2(world_size.x * spot.x, lerpf(top_y, bottom_y, spot.y))
		var unit := tile_hint * (0.7 + spot.y * 1.1)
		match idx % 3:
			0:
				_draw_crate(base, unit, floor_color, accent)
			1:
				_draw_jar(base, unit, floor_color, accent)
			_:
				_draw_basket(base, unit, floor_color, accent)


func _draw_crate(base: Vector2, unit: float, floor_color: Color, accent: Color) -> void:
	var w := unit * 0.95
	var h := unit * 0.66
	_draw_ellipse(base + Vector2(0.0, unit * 0.02), Vector2(w * 0.66, unit * 0.14), Color(0.0, 0.0, 0.0, 0.30))
	draw_rect(Rect2(base + Vector2(-w * 0.5, -h), Vector2(w, h)), Color(floor_color.darkened(0.30).r, floor_color.darkened(0.30).g, floor_color.darkened(0.30).b, 0.94), true)
	draw_rect(Rect2(base + Vector2(-w * 0.5, -h), Vector2(w, h)), Color(accent.r, accent.g, accent.b, 0.28), false, 1.4)
	draw_line(base + Vector2(-w * 0.5, -h * 0.58), base + Vector2(w * 0.5, -h * 0.58), Color(floor_color.darkened(0.52).r, floor_color.darkened(0.52).g, floor_color.darkened(0.52).b, 0.85), 1.6)
	draw_line(base + Vector2(-w * 0.5, -h * 0.96), base + Vector2(w * 0.5, -h * 0.18), Color(floor_color.darkened(0.52).r, floor_color.darkened(0.52).g, floor_color.darkened(0.52).b, 0.55), 1.1)


func _draw_jar(base: Vector2, unit: float, floor_color: Color, accent: Color) -> void:
	var w := unit * 0.50
	var h := unit * 0.70
	_draw_ellipse(base + Vector2(0.0, unit * 0.01), Vector2(w * 0.68, unit * 0.12), Color(0.0, 0.0, 0.0, 0.28))
	_draw_ellipse(base + Vector2(0.0, -h * 0.44), Vector2(w * 0.52, h * 0.48), Color(floor_color.darkened(0.26).r, floor_color.darkened(0.26).g, floor_color.darkened(0.26).b, 0.96))
	_draw_ellipse(base + Vector2(0.0, -h * 0.90), Vector2(w * 0.30, h * 0.12), Color(floor_color.darkened(0.46).r, floor_color.darkened(0.46).g, floor_color.darkened(0.46).b, 0.92))
	draw_line(base + Vector2(-w * 0.48, -h * 0.58), base + Vector2(w * 0.48, -h * 0.58), Color(accent.r, accent.g, accent.b, 0.24), 1.3)


func _draw_basket(base: Vector2, unit: float, floor_color: Color, accent: Color) -> void:
	var w := unit * 0.56
	var h := unit * 0.40
	_draw_ellipse(base + Vector2(0.0, unit * 0.01), Vector2(w * 0.64, unit * 0.10), Color(0.0, 0.0, 0.0, 0.26))
	_draw_ellipse(base + Vector2(0.0, -h * 0.52), Vector2(w * 0.52, h * 0.52), Color(floor_color.darkened(0.16).r, floor_color.darkened(0.16).g, floor_color.darkened(0.16).b, 0.94))
	_draw_ellipse(base + Vector2(0.0, -h * 0.88), Vector2(w * 0.46, h * 0.16), Color(floor_color.darkened(0.40).r, floor_color.darkened(0.40).g, floor_color.darkened(0.40).b, 0.92))
	for i in range(3):
		var y := -h * (0.34 + float(i) * 0.22)
		draw_line(base + Vector2(-w * 0.44, y), base + Vector2(w * 0.44, y), Color(accent.r, accent.g, accent.b, 0.20), 1.1)


## 近景压深：越靠近镜头越暗，把视线压回人物身上。
func _draw_near_fade(bottom_y: float, tile_hint: float) -> void:
	var band_h := tile_hint * 3.4
	var top := bottom_y - band_h
	draw_polygon(
		PackedVector2Array([
			Vector2(0.0, top),
			Vector2(world_size.x, top),
			Vector2(world_size.x, bottom_y),
			Vector2(0.0, bottom_y),
		]),
		PackedColorArray([
			Color(0.0, 0.0, 0.0, 0.0),
			Color(0.0, 0.0, 0.0, 0.0),
			Color(0.0, 0.0, 0.0, 0.30),
			Color(0.0, 0.0, 0.0, 0.30),
		])
	)


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var points := PackedVector2Array()
	var colors := PackedColorArray()
	for i in range(28):
		var angle := TAU * float(i) / 28.0
		points.append(center + Vector2(cos(angle) * radius.x, sin(angle) * radius.y))
		colors.append(color)
	draw_polygon(points, colors)


func _seed_of(ix: int, salt: int) -> int:
	var value := (ix * 374761393 + salt) ^ 668265263
	value = (value ^ (value >> 13)) * 1274126177
	value = value ^ (value >> 16)
	return value & 0x7fffffff
