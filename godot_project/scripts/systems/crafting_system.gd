extends RefCounted
## 锻造系统：管理配方、材料消耗与装备生成

## 配方数据路径 — 可通过外部赋值替换，方便测试
var _recipes_path := "res://data/crafting_recipes.json"

var _recipes: Array = []

func _init(path_override: String = "") -> void:
	if not path_override.is_empty():
		_recipes_path = path_override
	_load_recipes()

func _load_recipes() -> void:
	var file: FileAccess = FileAccess.open(_recipes_path, FileAccess.READ)
	if file == null:
		push_error("锻造配方文件加载失败: %s" % _recipes_path)
		return
	var text: String = file.get_as_text()
	var json: JSON = JSON.new()
	if json.parse(text) != OK:
		push_error("锻造配方解析失败: %s" % json.get_error_message())
		return
	if typeof(json.data) != TYPE_ARRAY:
		push_error("锻造配方数据格式错误，期望 Array")
		return
	_recipes = json.data

## 获取所有配方
func get_recipes() -> Array[Dictionary]:
	return _recipes.duplicate(true)

## 获取指定配方
func get_recipe(recipe_id: String) -> Dictionary:
	for r in _recipes:
		if r.get("id", "") == recipe_id:
			return r.duplicate(true)
	return {}

## 检查玩家是否能锻造此配方
func can_craft(recipe_id: String) -> Dictionary:
	var recipe: Variant = get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "配方不存在"}

	var player_data := GameState.player
	if player_data == null or typeof(player_data) != TYPE_DICTIONARY:
		return {"ok": false, "reason": "玩家数据不可用"}
	var forge_level: int = int(player_data.get("forge_level", 0))
	var skill_req: int = int(recipe.get("skill_req", 0))
	if forge_level < skill_req:
		return {"ok": false, "reason": "锻造等级不足（需要 %d）" % skill_req}

	var materials: Dictionary = recipe.get("materials", {})
	for mat_id in materials.keys():
		var need: int = int(materials[mat_id])
		var have: int = int(GameState.inventory.get(mat_id, 0))
		if have < need:
			var item: Dictionary = GameData.get_item(mat_id)
			return {"ok": false, "reason": "材料不足：缺少 %s x%d" % [item.get("name", mat_id), need - have]}

	return {"ok": true, "reason": ""}

## 品质分级标签（与背包/商店配色一致的稀有度名称）
func get_quality_label(rarity: String) -> String:
	match rarity:
		"legendary": return "✨ 传说"
		"epic":      return "⭐ 史诗"
		"rare":      return "🌟 稀有"
		"uncommon":  return "◆ 精良"
		_:           return "· 普通"

## 锻造可获得的火候经验：配方等级越高，经验越多
func _craft_exp_for(recipe: Dictionary) -> int:
	var skill_req: int = int(recipe.get("skill_req", 0))
	return clampi(2 + int(float(skill_req) / 5.0), 2, 20)

## 执行锻造
func craft(recipe_id: String) -> Dictionary:
	var recipe: Variant = get_recipe(recipe_id)
	if recipe.is_empty():
		return {"ok": false, "reason": "配方不存在"}

	var check: Variant = can_craft(recipe_id)
	if not check.get("ok", false):
		return check

	var result_id: String = str(recipe.get("result_id", ""))
	var result_count: int = int(recipe.get("result_count", 1))
	if result_id.is_empty():
		return {"ok": false, "reason": "产物配置错误"}

	# 先扣材料（全部校验在 can_craft 中已完成，此处逐项扣除）
	var materials: Dictionary = recipe.get("materials", {})
	for mat_id in materials.keys():
		var need: int = int(materials[mat_id])
		if not GameState.remove_item(mat_id, need):
			return {"ok": false, "reason": "材料不足"}

	GameState.add_item(result_id, result_count)

	# 提升锻造火候（锻造等级），上限 100
	var player_data: Variant = GameState.player
	var exp_gain: int = _craft_exp_for(recipe)
	var exp_before: int = int(player_data.get("forge_level", 0)) if typeof(player_data) == TYPE_DICTIONARY else 0
	var exp_after: int = clampi(exp_before + exp_gain, 0, 100)
	var leveled_up: bool = exp_after > exp_before
	if typeof(player_data) == TYPE_DICTIONARY:
		player_data["forge_level"] = exp_after
		EventBus.player_changed.emit(player_data)

	var item: Dictionary = GameData.get_item(result_id)
	var item_name: String = str(item.get("name", result_id))
	var rarity: String = str(item.get("rarity", "common"))
	var quality_label: String = get_quality_label(rarity)

	return {
		"ok": true,
		"item_id": result_id,
		"item_name": item_name,
		"item_count": result_count,
		"quality": quality_label,
		"rarity": rarity,
		"exp_gain": exp_gain,
		"exp_total": exp_after,
		"leveled_up": leveled_up
	}