extends Control

# ─────────────────────────────────────────────────────────────
# 战斗角色渲染节点
#   · 真正使用 combat_actor.gdshader（受击闪白 / 低血褪色 / 边缘金边）
#   · 描边、动作叠影、残影都在本节点内绘制
#   · 由 CombatStage 每帧 update_pose() 驱动
# ─────────────────────────────────────────────────────────────

const ACTOR_SHADER := preload("res://shaders/combat_actor.gdshader")
const AFTERIMAGE_BASE_ALPHA := 0.095

var _material: ShaderMaterial
var _texture: Texture2D
var _rect := Rect2()
var _ghost_rect := Rect2()
var _afterimage_rect := Rect2()
var _afterimage_alpha := 0.0
var _afterimage_tint := Color(1.0, 1.0, 1.0, 1.0)
var _tint := Color(1.0, 1.0, 1.0, 1.0)
var _action := 0.0
var _has_afterimage := false
var _has_ghost := false
var _body: Control


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = Vector2.ZERO
	custom_minimum_size = Vector2.ZERO
	_material = ShaderMaterial.new()
	_material.shader = ACTOR_SHADER
	# 材质只挂在「身体」子节点上，父节点负责残影/描边（否则 modulate 会被 shader 覆盖）
	_body = Control.new()
	_body.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_body.size = Vector2.ZERO
	_body.material = _material
	add_child(_body)
	_body.draw.connect(_draw_body)
	_material.set_shader_parameter("rim_glow", 0.32)
	_material.set_shader_parameter("hurt_flash_color", Color(1.0, 0.95, 0.88, 1.0))
	_material.set_shader_parameter("hurt_flash", 0.0)
	_material.set_shader_parameter("low_hp_fade", 0.0)
	_material.set_shader_parameter("action_intensity", 0.0)
	_material.set_shader_parameter("tint_modulate", Color.WHITE)
	_material.set_shader_parameter("pulse_time", 0.0)


func set_texture(texture: Texture2D) -> void:
	_texture = texture
	queue_redraw()


func update_pose(foot: Vector2, target_height: float, pose: Dictionary,
		tint: Color, pulse_value: float) -> void:
	position = foot
	_tint = tint
	_action = float(pose.get("action", 0.0))
	_has_afterimage = float(pose.get("afterimage", 0.0)) > 0.01
	_afterimage_alpha = AFTERIMAGE_BASE_ALPHA * clampf(float(pose.get("afterimage", 0.0)), 0.0, 1.0)
	_afterimage_tint = tint
	if _texture == null:
		_rect = Rect2()
		_has_ghost = false
		_has_afterimage = false
		if _material != null:
			_material.set_shader_parameter("hurt_flash", 0.0)
		queue_redraw()
		if _body != null:
			_body.queue_redraw()
		return
	var texture_size := _texture.get_size()
	var scale_x := maxf(0.24, float(pose.get("scale_x", 1.0)))
	var scale_y := maxf(0.24, float(pose.get("scale_y", 1.0)))
	var lift := float(pose.get("lift", 0.0))
	var collapsed := bool(pose.get("collapsed", false))
	var factor := maxf(24.0, target_height * scale_y) / maxf(1.0, texture_size.y)
	var draw_size := Vector2(texture_size.x * factor * scale_x, texture_size.y * factor)
	var anchor_y := draw_size.y + _action * 5.0 + lift
	if collapsed:
		anchor_y = draw_size.y * 0.54
	var top_left := -Vector2(draw_size.x * 0.5, anchor_y)
	_rect = Rect2(top_left, draw_size)
	_ghost_rect = Rect2(top_left - Vector2(1.5, 1.5), draw_size)
	_has_ghost = _action > 0.01
	if _has_afterimage:
		var ghost_left := top_left + Vector2(float(pose.get("afterimage_x", 0.0)), 0.0)
		_afterimage_rect = Rect2(ghost_left, draw_size)
	if _material != null:
		_material.set_shader_parameter("hurt_flash", clampf(float(pose.get("flash", 0.0)) * 0.34, 0.0, 0.34))
		_material.set_shader_parameter("rim_glow", 0.32 + _action * 0.45)
		_material.set_shader_parameter("low_hp_fade", clampf(float(pose.get("low_hp", 0.0)), 0.0, 1.0))
		_material.set_shader_parameter("action_intensity", _action)
		_material.set_shader_parameter("tint_modulate", tint)
		_material.set_shader_parameter("pulse_time", pulse_value)
	queue_redraw()
	if _body != null:
		_body.queue_redraw()


func _draw() -> void:
	if _texture == null or _rect.size.x <= 0.0:
		return
	# 残影（父节点无材质，modulate 生效）
	if _has_afterimage:
		draw_texture_rect(_texture, _afterimage_rect, false,
			Color(_afterimage_tint.r, _afterimage_tint.g, _afterimage_tint.b, _afterimage_alpha))
	# 墨色描边
	var outline := Rect2(_rect.position - Vector2(3.0, 1.5), _rect.size + Vector2(6.0, 5.0))
	draw_texture_rect(_texture, outline, false, Color(0.0, 0.0, 0.0, 0.46 + _action * 0.08))
	if _has_ghost:
		draw_texture_rect(_texture, _ghost_rect, false,
			Color(_tint.r, _tint.g, _tint.b, 0.10 * _action))


func _draw_body() -> void:
	if _texture == null or _rect.size.x <= 0.0:
		return
	_body.draw_texture_rect(_texture, _rect, false, Color.WHITE)
