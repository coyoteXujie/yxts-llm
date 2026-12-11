extends Node
## 战斗系统（回合结算与数值）
class_name CombatSystem

signal combat_started(enemy: Dictionary)
signal combat_changed(snapshot: Dictionary)
signal combat_finished(result: Dictionary)

const STATUS_LABELS := {
	"bleed": "流血",
	"poison": "中毒",
	"burn": "灼烧",
	"stun": "眩晕",
	"slow": "迟缓",
	"weaken": "虚弱",
	"vulnerable": "破绽",
	"guard": "守势",
	"frozen": "冰封"
}
const WEAPON_DURABILITY_LOSS_PER_ATTACK := 1
const ARMOR_DURABILITY_LOSS_PER_HIT := 1
const ARMOR_HEAVY_HIT_DAMAGE := 18
const ARMOR_HEAVY_HIT_EXTRA_LOSS := 1

# ── 武学属性 / 克制关系（2026-12-10 深化）────────────────
# 招式属性：剑气 / 刀法 / 拳掌 / 毒 / 火 / 冰 / 暗影 / 常（无属性）
const ELEMENT_LABELS := {
	"sword": "剑气",
	"blade": "刀法",
	"palm": "拳掌",
	"poison": "毒",
	"fire": "火",
	"ice": "冰",
	"shadow": "暗影",
	"neutral": "常"
}
# 克制闭环：剑气→拳掌→刀法→剑气；火→冰→毒→拳掌；暗影→剑气
const ELEMENT_COUNTERS := {
	"sword": "palm",
	"palm": "blade",
	"blade": "sword",
	"fire": "ice",
	"ice": "poison",
	"poison": "palm",
	"shadow": "sword"
}
const COUNTER_MULT := 1.22
const RESIST_MULT := 0.85
# 破绽下的重击额外倍率（普通命中为 1.25，重击撕裂破绽更强）
const VULNERABLE_HEAVY_MULT := 1.40
const VULNERABLE_BASE_MULT := 1.25
# 每招属性：改由招式 id 决定，便于克制计算，不改动既有数值字段
const SKILL_ELEMENTS := {
	"kf_basic_bare": "palm",
	"kf_basic_sword": "sword",
	"kf_basic_blade": "blade",
	"kf_basic_club": "blade",
	"kf_bagua_blade": "blade",
	"kf_bagua_palm": "palm",
	"kf_bazhen": "palm",
	"kf_huafei": "palm",
	"kf_huatuan": "palm",
	"kf_liu": "palm",
	"kf_taiji_sword": "sword",
	"kf_taiji_fist": "palm",
	"kf_xuanxu": "blade",
	"kf_xueshang": "ice",
	"kf_xueshan_sword": "ice",
	"kf_xueying": "blade",
	"kf_pifeng": "blade",
	"kf_taizu": "palm",
	"kf_tongji": "palm",
	"kf_renshu": "poison",
	"kf_wufa": "palm",
	"kf_yidao": "blade",
	"kf_liuyang": "fire",
	"kf_tianjian": "sword",
	"kf_qingyun": "sword",
	"kf_xuanming": "poison",
	"kf_baihua": "poison",
	"kf_jingang": "palm",
	"kf_tianji": "palm"
}
# 兵器 id 关键字 → 防御方属性（用于敌方来招克制判定）
const WEAPON_ELEMENT_KEYWORDS := {
	"sword": "sword",
	"jian": "sword",
	"blade": "blade",
	"dao": "blade",
	"club": "blade",
	"staff": "blade",
	"fist": "palm",
	"glove": "palm",
	"dagger": "shadow",
	"spear": "blade"
}

const SKILL_PROFILES := {
	"kf_basic_bare": {"mp": 4, "bonus": 6, "variance": 7, "accuracy": 0.90, "crit": 0.05, "status": "vulnerable", "status_chance": 0.16, "status_turns": 1},
	"kf_basic_sword": {"mp": 5, "bonus": 9, "variance": 8, "accuracy": 0.88, "crit": 0.12},
	"kf_basic_blade": {"mp": 6, "bonus": 11, "variance": 10, "accuracy": 0.84, "crit": 0.08, "cooldown": 2, "status": "bleed", "status_chance": 0.22, "status_power": 5, "status_turns": 3},
	"kf_basic_club": {"mp": 5, "bonus": 8, "variance": 9, "accuracy": 0.84, "crit": 0.04, "status": "stun", "status_chance": 0.12, "status_turns": 1},
	"kf_bagua_blade": {"mp": 10, "bonus": 18, "variance": 12, "accuracy": 0.85, "crit": 0.10, "cooldown": 2, "armor_pierce": 0.20, "status": "bleed", "status_chance": 0.30, "status_power": 8, "status_turns": 3},
	"kf_bagua_palm": {"mp": 9, "bonus": 15, "variance": 8, "accuracy": 0.91, "crit": 0.08, "status": "vulnerable", "status_chance": 0.34, "status_turns": 2},
	"kf_bazhen": {"mp": 12, "bonus": 13, "variance": 6, "accuracy": 0.88, "crit": 0.05, "cooldown": 2, "status": "weaken", "status_chance": 0.38, "status_turns": 2},
	"kf_huafei": {"mp": 9, "bonus": 15, "variance": 9, "accuracy": 0.93, "crit": 0.16, "status": "bleed", "status_chance": 0.24, "status_power": 6, "status_turns": 3},
	"kf_huatuan": {"mp": 13, "bonus": 9, "variance": 6, "accuracy": 0.90, "crit": 0.10, "hits": 2, "cooldown": 2, "status": "slow", "status_chance": 0.22, "status_turns": 2},
	"kf_liu": {"mp": 8, "bonus": 13, "variance": 6, "accuracy": 0.95, "crit": 0.10},
	"kf_taiji_sword": {"mp": 11, "bonus": 16, "variance": 7, "accuracy": 0.90, "crit": 0.09, "armor_pierce": 0.18, "status": "vulnerable", "status_chance": 0.28, "status_turns": 2},
	"kf_taiji_fist": {"mp": 10, "bonus": 14, "variance": 5, "accuracy": 0.92, "crit": 0.05, "self_status": "guard", "self_status_turns": 1, "status": "weaken", "status_chance": 0.26, "status_turns": 2},
	"kf_xuanxu": {"mp": 12, "bonus": 18, "variance": 12, "accuracy": 0.84, "crit": 0.14, "cooldown": 2, "status": "bleed", "status_chance": 0.26, "status_power": 7, "status_turns": 3},
	"kf_xueshang": {"mp": 11, "bonus": 15, "variance": 8, "accuracy": 0.88, "crit": 0.08, "status": "slow", "status_chance": 0.38, "status_turns": 2},
	"kf_xueshan_sword": {"mp": 12, "bonus": 20, "variance": 13, "accuracy": 0.85, "crit": 0.16, "cooldown": 2, "status": "bleed", "status_chance": 0.22, "status_power": 8, "status_turns": 3},
	"kf_xueying": {"mp": 12, "bonus": 10, "variance": 8, "accuracy": 0.91, "crit": 0.14, "hits": 2, "status": "bleed", "status_chance": 0.24, "status_power": 6, "status_turns": 3},
	"kf_pifeng": {"mp": 10, "bonus": 18, "variance": 12, "accuracy": 0.84, "crit": 0.11, "cooldown": 2, "status": "bleed", "status_chance": 0.24, "status_power": 7, "status_turns": 3},
	"kf_taizu": {"mp": 8, "bonus": 14, "variance": 8, "accuracy": 0.90, "crit": 0.08, "status": "stun", "status_chance": 0.14, "status_turns": 1},
	"kf_tongji": {"mp": 14, "bonus": 10, "variance": 7, "accuracy": 0.87, "crit": 0.09, "hits": 2, "cooldown": 2, "status": "weaken", "status_chance": 0.30, "status_turns": 2},
	"kf_renshu": {"mp": 10, "bonus": 13, "variance": 9, "accuracy": 0.93, "crit": 0.18, "status": "poison", "status_chance": 0.30, "status_power": 7, "status_turns": 3},
	"kf_wufa": {"mp": 9, "bonus": 12, "variance": 7, "accuracy": 0.95, "crit": 0.10, "status": "slow", "status_chance": 0.36, "status_turns": 2},
	"kf_yidao": {"mp": 16, "bonus": 27, "variance": 16, "accuracy": 0.80, "crit": 0.22, "cooldown": 3, "armor_pierce": 0.30, "status": "bleed", "status_chance": 0.36, "status_power": 10, "status_turns": 3},
	"kf_liuyang": {"mp": 15, "bonus": 23, "variance": 10, "accuracy": 0.88, "crit": 0.12, "cooldown": 2, "status": "burn", "status_chance": 0.34, "status_power": 9, "status_turns": 3},
	"kf_tianjian": {"mp": 14, "bonus": 24, "variance": 10, "accuracy": 0.90, "crit": 0.18, "cooldown": 2, "armor_pierce": 0.15, "status": "vulnerable", "status_chance": 0.24, "status_turns": 2},
	"kf_qingyun": {"mp": 12, "bonus": 18, "variance": 8, "accuracy": 0.92, "crit": 0.14, "status": "slow", "status_chance": 0.28, "status_turns": 2},
	"kf_xuanming": {"mp": 15, "bonus": 22, "variance": 12, "accuracy": 0.86, "crit": 0.15, "cooldown": 2, "status": "poison", "status_chance": 0.36, "status_power": 10, "status_turns": 3, "armor_pierce": 0.10},
	"kf_baihua": {"mp": 13, "bonus": 17, "variance": 9, "accuracy": 0.93, "crit": 0.16, "hits": 2, "status": "poison", "status_chance": 0.20, "status_power": 5, "status_turns": 2},
	"kf_jingang": {"mp": 16, "bonus": 26, "variance": 10, "accuracy": 0.84, "crit": 0.12, "cooldown": 2, "status": "stun", "status_chance": 0.18, "status_turns": 1, "self_status": "guard", "self_status_turns": 1},
	"kf_tianji": {"mp": 14, "bonus": 20, "variance": 8, "accuracy": 0.91, "crit": 0.20, "cooldown": 1, "status": "weaken", "status_chance": 0.30, "status_turns": 2}
}

func _skill_element(skill_id: String) -> String:
	if skill_id == "normal":
		return "neutral"
	return str(SKILL_ELEMENTS.get(skill_id, "neutral"))

func _element_mult(attacker_element: String, target_style: String) -> float:
	if attacker_element == "neutral":
		return 1.0
	var counter: String = str(ELEMENT_COUNTERS.get(attacker_element, ""))
	if counter.is_empty():
		return 1.0
	if counter == target_style:
		return COUNTER_MULT
	if _is_reverse_counter(attacker_element, target_style):
		return RESIST_MULT
	return 1.0

func _is_reverse_counter(attacker_element: String, target_style: String) -> bool:
	for key in ELEMENT_COUNTERS.keys():
		if ELEMENT_COUNTERS[key] == attacker_element and key == target_style:
			return true
	return false

func _infer_target_element(target_name: String) -> String:
	var target_lower := target_name.to_lower()
	for keyword in WEAPON_ELEMENT_KEYWORDS.keys():
		if target_lower.contains(keyword):
			return WEAPON_ELEMENT_KEYWORDS[keyword]
	return "neutral"

func _status_interact_damage(base_damage: int, skill_id: String, profile: Dictionary, attacker_side: String) -> int:
	var dmg := base_damage
	var target_statuses := enemy_statuses if attacker_side == "player" else player_statuses
	var attacker_statuses := player_statuses if attacker_side == "player" else enemy_statuses
	if target_statuses.has("vulnerable"):
		var profile_crit := float(profile.get("crit", 0.0))
		if profile_crit >= 0.10 or profile.get("status", "") == "stun":
			dmg = ceili(float(dmg) * VULNERABLE_HEAVY_MULT)
			_append_log("破绽被重击撕裂，伤害大增！" if attacker_side == "player" else "你的破绽被重创！")
		else:
			dmg = ceili(float(dmg) * VULNERABLE_BASE_MULT)
		target_statuses.erase("vulnerable")
	if target_statuses.has("guard"):
		dmg = ceili(float(dmg) * 0.55)
		target_statuses.erase("guard")
	if attacker_statuses.has("weaken"):
		dmg = ceili(float(dmg) * 0.75)
		_decrement_status(attacker_statuses, "weaken")
	if attacker_statuses.has("slow") and int(profile.get("hits", 1)) > 1:
		dmg = ceili(float(dmg) * 0.80)
	return max(1, dmg)

var enemy: Dictionary = {}
var log_lines: Array[String] = []
var combat_events: Array[Dictionary] = []
var player_statuses: Dictionary = {}
var enemy_statuses: Dictionary = {}
var player_cooldowns: Dictionary = {}
var enemy_flags: Dictionary = {}
var equipment_wear: Dictionary = {}
var event_index := 0
var turn_count := 1
var active := false

func start(enemy_data: Dictionary) -> void:
	enemy = enemy_data.duplicate(true)
	enemy["hp"] = int(enemy.get("hp", enemy.get("max_hp", 50)))
	enemy["max_hp"] = max(1, int(enemy.get("max_hp", enemy.get("hp", 50))))
	enemy["mp"] = int(enemy.get("mp", enemy.get("max_mp", 0)))
	enemy["max_mp"] = int(enemy.get("max_mp", enemy.get("mp", 0)))
	log_lines = ["%s 拦住了去路。" % str(enemy.get("name", "敌人"))]
	combat_events.clear()
	player_statuses.clear()
	enemy_statuses.clear()
	player_cooldowns.clear()
	enemy_flags.clear()
	equipment_wear.clear()
	event_index = 0
	turn_count = 1
	active = true
	GameState.set_mode(GameState.Mode.COMBAT)
	combat_started.emit(enemy)
	combat_changed.emit(snapshot())

func player_attack(skill_id: String = "normal") -> void:
	if not active:
		return
	if skill_id == "force":
		_player_focus()
		return
	if not _process_turn_start("player"):
		if active:
			_enemy_turn()
		return

	var normalized_skill_id := _normalize_skill_id(skill_id)
	var level := 0
	if normalized_skill_id != "normal":
		if not GameData.is_attack_skill(normalized_skill_id):
			_append_log("%s 暂不能作为战斗招式。" % GameData.get_skill_name(normalized_skill_id))
			combat_changed.emit(snapshot())
			return
		level = int(GameState.learned_skills.get(normalized_skill_id, 0))
		if level <= 0:
			_append_log("你还没有掌握%s。" % GameData.get_skill_name(normalized_skill_id))
			combat_changed.emit(snapshot())
			return
		var cooldown := int(player_cooldowns.get(normalized_skill_id, 0))
		if cooldown > 0:
			_append_log("%s 还需要 %d 回合调匀气息。" % [GameData.get_skill_name(normalized_skill_id), cooldown])
			combat_changed.emit(snapshot())
			return

	var profile := _skill_profile(normalized_skill_id, level)
	var mp_cost := int(profile.get("mp", 0))
	if mp_cost > 0 and not GameState.spend_mp(mp_cost):
		_append_log("内力不足，招式使不出来。")
		combat_changed.emit(snapshot())
		return

	var skill_name := str(profile.get("name", "普通攻击"))
	var hits: int = maxi(1, int(profile.get("hits", 1)))
	_wear_equipment_slot("weapon", WEAPON_DURABILITY_LOSS_PER_ATTACK * hits)
	var hit_chance := _player_hit_chance(profile, level)
	if randf() > hit_chance:
		_append_log("你使出%s，被%s避开。" % [skill_name, str(enemy.get("name", "敌人"))])
		_record_event("enemy", "miss", 0, "未中", skill_name)
		AudioManager.play_sfx("combat_miss")
		_set_cooldown(normalized_skill_id, int(profile.get("cooldown", 0)))
		_tick_cooldowns()
		_enemy_turn()
		return

	var total_damage := 0
	var crit_count := 0
	for _hit_index in range(hits):
		var damage := _player_hit_damage(profile, level, normalized_skill_id)
		if randf() < _player_crit_chance(profile, level):
			damage = int(ceil(float(damage) * 1.55))
			crit_count += 1
			_append_log("会心一击！")
		total_damage += damage
	enemy["hp"] = max(0, int(enemy.get("hp", 0)) - total_damage)
	var level_text := " Lv.%d" % level if level > 0 else ""
	var crit_text := "，会心 %d 次" % crit_count if crit_count > 0 else ""
	var hit_text := "，连击 %d 段" % hits if hits > 1 else ""
	var element := _skill_element(normalized_skill_id)
	var target_element := _enemy_element_from_style(str(enemy.get("combat_style", _infer_enemy_style())))
	var rel_mult := _element_mult(element, target_element)
	var elem_text := "，%s克%s" % [ELEMENT_LABELS.get(element, element), ELEMENT_LABELS.get(target_element, target_element)] if rel_mult > 1.0 else ("，%s被%s所制" % [ELEMENT_LABELS.get(element, element), ELEMENT_LABELS.get(target_element, target_element)] if rel_mult < 1.0 else "")
	_append_log("你使出%s%s%s，造成 %d 点伤害%s%s。" % [skill_name, level_text, hit_text, total_damage, crit_text, elem_text])
	_record_event("enemy", "damage", total_damage, "-%d" % total_damage, skill_name, {
		"crit": crit_count > 0,
		"hits": hits,
		"element": ELEMENT_LABELS.get(element, element),
		"counter": rel_mult > 1.0,
		"resist": rel_mult < 1.0
	})
	AudioManager.play_sfx("combat_hit")
	if crit_count > 0:
		AudioManager.play_sfx("skill_unlock")
	_apply_profile_status(profile, level, enemy_statuses, str(enemy.get("name", "敌人")), element)
	_apply_profile_self_status(profile)
	_set_cooldown(normalized_skill_id, int(profile.get("cooldown", 0)))

	if int(enemy.get("hp", 0)) <= 0:
		_finish(true)
		return

	_tick_cooldowns()
	_enemy_turn()

func flee() -> void:
	if not active:
		return
	var dodge_level := int(GameState.learned_skills.get("kf_basic_dodge", 1))
	var chance := clampf(0.52 + float(dodge_level) * 0.01 + float(GameState.player.get("dexterity", 15)) * 0.006, 0.45, 0.86)
	if player_statuses.has("slow"):
		chance -= 0.18
	if randf() < chance:
		_append_log("你抽身后撤，脱离了战斗。")
		_finish(false, true)
	else:
		_append_log("你试图脱身，但被对方缠住。")
		_enemy_turn()

func snapshot() -> Dictionary:
	return {
		"enemy": enemy,
		"log": log_lines.duplicate(),
		"events": combat_events.duplicate(true),
		"active": active,
		"player_statuses": player_statuses.duplicate(true),
		"enemy_statuses": enemy_statuses.duplicate(true),
		"player_status_text": _status_text(player_statuses),
		"enemy_status_text": _status_text(enemy_statuses),
		"cooldowns": player_cooldowns.duplicate(),
		"equipment_wear": equipment_wear.duplicate(true),
		"enemy_intent": str(enemy_flags.get("intent", "")),
		"enemy_style": _infer_enemy_style()
	}

## 面板用：查询招式内力消耗（与结算逻辑一致）
func skill_mp_cost(skill_id: String) -> int:
	if skill_id == "normal" or skill_id == "force":
		return 0
	var level := int(GameState.learned_skills.get(skill_id, 0))
	var profile := _skill_profile(_normalize_skill_id(skill_id), level)
	return int(profile.get("mp", 0))

## 面板用：判断该招式当前是否可出（冷却与内力）
func can_cast_skill(skill_id: String) -> bool:
	var normalized := _normalize_skill_id(skill_id)
	if int(player_cooldowns.get(normalized, 0)) > 0:
		return false
	var cost := skill_mp_cost(normalized)
	if cost <= 0:
		return true
	return int(GameState.player.get("mp", 0)) >= cost

func _player_focus() -> void:
	if int(player_cooldowns.get("force", 0)) > 0:
		_append_log("调息还需要 %d 回合。" % int(player_cooldowns.get("force", 0)))
		combat_changed.emit(snapshot())
		return
	if not _process_turn_start("player"):
		if active:
			_enemy_turn()
		return
	if GameState.player == null:
		return
	var hp_gain := GameState.heal_player(10 + int(GameState.learned_skills.get("kf_basic_force", 1)) * 3)
	var mp_gain := GameState.restore_mp(14 + int(GameState.learned_skills.get("kf_basic_force", 1)) * 4)
	_add_status(player_statuses, "guard", 1, 0)
	_append_log("你调匀内息，恢复气血 %d、内力 %d，并摆出守势。" % [hp_gain, mp_gain])
	_record_event("player", "heal", hp_gain, "气血 +%d" % hp_gain)
	_record_event("player", "mp", mp_gain, "内力 +%d" % mp_gain)
	player_cooldowns["force"] = 2
	_tick_cooldowns()
	_enemy_turn()

func _enemy_turn() -> void:
	if not active:
		return
	if not _process_turn_start("enemy"):
		if active:
			turn_count += 1
			combat_changed.emit(snapshot())
		return
	_maybe_enter_boss_phase()
	if not active:
		return
	var action := _choose_enemy_action()
	enemy_flags["intent"] = str(action.get("intent", ""))
	match str(action.get("kind", "attack")):
		"heal":
			_enemy_heal(action)
		"guard":
			_enemy_guard(action)
		_:
			_enemy_attack(action)
	if not active:
		return
	# 灵宠技能支援
	_pet_skill_support()
	if not active:
		return
	turn_count += 1
	combat_changed.emit(snapshot())

func _choose_enemy_action() -> Dictionary:
	var style := str(enemy.get("combat_style", ""))
	if style.is_empty():
		style = _infer_enemy_style()
	var level := int(enemy.get("level", 1))
	var hp_ratio := float(enemy.get("hp", 1)) / float(max(1, int(enemy.get("max_hp", 1))))
	var player_guard := player_statuses.has("guard")
	var player_poisoned := player_statuses.has("poison")
	var player_vulnerable := player_statuses.has("vulnerable")
	# 危机保命：低血且尚有内力，先回气（Boss 进入二阶段后不再怯战）
	if hp_ratio <= 0.25 and int(enemy.get("mp", 0)) >= 12 and not bool(enemy_flags.get("healed", false)) and not bool(enemy_flags.get("phase_two", false)):
		return {"kind": "heal", "name": "吞药回气", "mp": 12, "amount": 24 + level * 4, "intent": "气息紊乱，正要吞药回气 —— 趁虚而入。"}
	# 低血绝望杀招：每种风格各有一手，破釜沉舟
	if hp_ratio <= 0.30 and not bool(enemy_flags.get("desperate", false)) and turn_count >= 2:
		enemy_flags["desperate"] = true
		var desperate := _desperate_action(style, level, player_guard)
		if not desperate.is_empty():
			return desperate
	match style:
		"assassin":
			return _assassin_action(level, player_poisoned, player_guard)
		"beast":
			return _beast_action(level, hp_ratio)
		"brute", "bandit_boss":
			return _brute_action(level, player_guard)
		"boss":
			return _boss_action(level, player_guard, player_vulnerable)
		_:
			return _brawler_action(level, player_guard)

func _assassin_action(level: int, player_poisoned: bool, player_guard: bool) -> Dictionary:
	if player_guard:
		return {"kind": "attack", "name": "破守锥心", "bonus": 5 + level, "accuracy": 0.88, "crit": 0.18, "armor_pierce": 0.35, "element": "shadow", "status": "bleed", "status_chance": 0.30, "status_power": 6 + int(level * 0.2), "status_turns": 3, "intent": "看破你的守势，暗劲直取破绽 —— 不可硬接。"}
	if not player_poisoned and turn_count % 2 == 0:
		return {"kind": "attack", "name": "淬毒暗刺", "bonus": 4 + level, "hits": 2, "accuracy": 0.92, "crit": 0.14, "element": "poison", "status": "poison", "status_chance": 0.55, "status_power": 6 + int(level * 0.25), "status_turns": 3, "intent": "刃上淬毒，双刺将至 —— 屏息防毒。"}
	return {"kind": "attack", "name": "暗影连刺", "bonus": 5 + level, "hits": 2, "accuracy": 0.90, "element": "shadow", "status": "poison", "status_chance": 0.28, "status_power": 6 + int(level * 0.25), "status_turns": 3, "intent": "身法飘忽，暗影连刺将至 —— 守势为上。"}

func _beast_action(level: int, hp_ratio: float) -> Dictionary:
	if hp_ratio <= 0.5:
		return {"kind": "attack", "name": "狂暴撕咬", "bonus": 6 + int(level * 0.8), "hits": 2, "accuracy": 0.82, "crit": 0.16, "element": "poison", "status": "bleed", "status_chance": 0.34, "status_power": 6 + int(level * 0.25), "status_turns": 3, "intent": "兽性彻底躁动，接连撕咬 —— 侧身卸力。"}
	return {"kind": "attack", "name": "猛扑撕咬", "bonus": 4 + int(level * 0.7), "accuracy": 0.84, "element": "poison", "status": "bleed", "status_chance": 0.24, "status_power": 5 + int(level * 0.2), "status_turns": 3, "intent": "兽性躁动，或将猛扑撕咬 —— 侧身闪避。"}

func _brute_action(level: int, player_guard: bool) -> Dictionary:
	if player_guard:
		return {"kind": "attack", "name": "裂甲重劈", "bonus": 8 + level, "accuracy": 0.80, "crit": 0.18, "armor_pierce": 0.30, "element": "blade", "status": "stun", "status_chance": 0.20, "status_turns": 1, "intent": "蛮力破防，重劈直落 —— 下盘稳住。"}
	if turn_count % 3 == 0:
		return {"kind": "attack", "name": "重劈", "bonus": 8 + level, "accuracy": 0.78, "crit": 0.16, "element": "blade", "status": "stun", "status_chance": 0.14, "status_turns": 1, "intent": "蛮力蓄势，重劈随时落下 —— 稳住下盘。"}
	return {"kind": "attack", "name": "蛮横挥击", "bonus": 4 + int(level * 0.5), "accuracy": 0.84, "element": "blade", "intent": "横行霸道，正抡兵器横扫 —— 伺机反击。"}

func _boss_action(level: int, player_guard: bool, player_vulnerable: bool) -> Dictionary:
	if turn_count % 4 == 0:
		return {"kind": "guard", "name": "凝神蓄势", "intent": "气机内敛，凝神蓄势 —— 下一招必是雷霆。"}
	if player_guard:
		return {"kind": "attack", "name": "破罡掌", "bonus": 10 + level, "accuracy": 0.86, "crit": 0.16, "armor_pierce": 0.32, "element": "fire", "status": "burn", "status_chance": 0.30, "status_power": 8 + int(level * 0.2), "status_turns": 3, "intent": "掌风透罡，专破守势 —— 弃守抢攻。"}
	if player_vulnerable:
		return {"kind": "attack", "name": "追命连杀", "bonus": 12 + level, "hits": 2, "accuracy": 0.90, "crit": 0.20, "element": "fire", "status": "burn", "status_chance": 0.28, "status_power": 9 + int(level * 0.2), "status_turns": 3, "intent": "逮住破绽，追命连杀接踵而至 —— 先稳住。"}
	return {"kind": "attack", "name": "连环杀招", "bonus": 8 + level, "hits": 2 if turn_count % 3 == 0 else 1, "accuracy": 0.86, "crit": 0.14, "element": "fire", "status": "burn", "status_chance": 0.22, "status_power": 7 + int(level * 0.2), "status_turns": 3, "intent": "气机深沉，连环杀招未出 —— 留一手内力。"}

func _brawler_action(level: int, player_guard: bool) -> Dictionary:
	if player_guard and turn_count % 2 == 0:
		return {"kind": "attack", "name": "拨云手", "bonus": 4 + int(level * 0.5), "accuracy": 0.88, "armor_pierce": 0.18, "element": "palm", "status": "vulnerable", "status_chance": 0.34, "status_turns": 2, "intent": "拨云见日，欲卸你的守势 —— 谨防破绽。"}
	if player_statuses.has("weaken") or player_statuses.has("slow"):
		return {"kind": "attack", "name": "趁势连击", "bonus": 3 + int(level * 0.4), "hits": 2, "accuracy": 0.88, "element": "palm", "intent": "趁你气力未复，连击压上 —— 稳住阵脚。"}
	return {"kind": "attack", "name": "反击", "bonus": 2 + int(level * 0.35), "accuracy": 0.86, "element": "palm", "intent": "守中带攻，反击在即 —— 先发制人。"}

func _desperate_action(style: String, level: int, player_guard: bool) -> Dictionary:
	match style:
		"brute", "bandit_boss":
			return {"kind": "attack", "name": "玉石俱焚", "bonus": 16 + level, "accuracy": 0.74, "crit": 0.24, "element": "blade", "self_status": "vulnerable", "self_status_turns": 2, "intent": "困兽犹斗，要拼命了 —— 避开锋芒再反击。"}
		"assassin":
			return {"kind": "attack", "name": "舍身刺", "bonus": 14 + level, "accuracy": 0.86, "crit": 0.30, "armor_pierce": 0.25, "element": "shadow", "self_status": "vulnerable", "self_status_turns": 2, "intent": "杀意毕露，舍身一刺 —— 这是虚张声势的破绽。"}
		"beast":
			return {"kind": "attack", "name": "困兽之斗", "bonus": 10 + int(level * 0.9), "hits": 2, "accuracy": 0.80, "crit": 0.18, "element": "poison", "status": "bleed", "status_chance": 0.40, "status_power": 7 + int(level * 0.25), "status_turns": 3, "self_status": "weaken", "self_status_turns": 2, "intent": "困兽发狂，不要命地乱咬 —— 稳住别贪刀。"}
		"boss":
			return {"kind": "attack", "name": "焚天一击", "bonus": 18 + level, "accuracy": 0.84, "crit": 0.28, "element": "fire", "status": "burn", "status_chance": 0.60, "status_power": 10 + int(level * 0.25), "status_turns": 3, "self_status": "vulnerable", "self_status_turns": 2, "intent": "氣血将尽，焚天一击搏命 —— 撑过这一招就赢。"}
		_:
			return {"kind": "attack", "name": "搏命一击", "bonus": 10 + int(level * 0.7), "accuracy": 0.82, "crit": 0.22, "element": "palm", "self_status": "vulnerable", "self_status_turns": 2, "intent": "孤注一掷，搏命一击 —— 守过即破。"}

func _enemy_attack(action: Dictionary) -> void:
	var hits: int = maxi(1, int(action.get("hits", 1)))
	var total_damage := 0
	var any_hit := false
	var landed_hits := 0
	var action_name := str(action.get("name", "反击"))
	var crit_count := 0
	for _index in range(hits):
		if randf() > _enemy_hit_chance(action):
			continue
		any_hit = true
		landed_hits += 1
		var damage := _enemy_hit_damage(action)
		if randf() < float(action.get("crit", 0.05)):
			damage = int(ceil(float(damage) * 1.45))
			crit_count += 1
		total_damage += damage
	if not any_hit:
		_append_log("%s使出%s，被你避开。" % [str(enemy.get("name", "敌人")), action_name])
		_record_event("player", "miss", 0, "未中", action_name)
		AudioManager.play_sfx("combat_miss")
		return
	var actual := GameState.damage_player(total_damage)
	if actual > 0:
		var armor_loss := ARMOR_DURABILITY_LOSS_PER_HIT * maxi(1, landed_hits)
		if actual >= ARMOR_HEAVY_HIT_DAMAGE:
			armor_loss += ARMOR_HEAVY_HIT_EXTRA_LOSS
		_wear_equipment_slot("armor", armor_loss)
	var elem_key := str(action.get("element", ""))
	if elem_key.is_empty():
		elem_key = _enemy_element_from_style(str(enemy.get("combat_style", _infer_enemy_style())))
	var elem_label := str(ELEMENT_LABELS.get(elem_key, ""))
	var crit_text := "，会心 %d 次" % crit_count if crit_count > 0 else ""
	_append_log("%s使出%s，造成 %d 点伤害%s。" % [str(enemy.get("name", "敌人")), action_name, actual, crit_text])
	_record_event("player", "damage", actual, "-%d" % actual, action_name, {
		"crit": crit_count > 0,
		"hits": hits,
		"element": elem_label,
		"counter": false,
		"resist": false
	})
	AudioManager.play_sfx("combat_hit")
	_apply_enemy_status(action)
	# 敌人自伤状态（如玉石俱焚的 self_status）
	var self_status_id := str(action.get("self_status", ""))
	if not self_status_id.is_empty():
		var self_turns := int(action.get("self_status_turns", 1))
		_add_status(enemy_statuses, self_status_id, maxi(1, self_turns), 0)
		_append_log("%s%s，自露破绽。" % [str(enemy.get("name", "敌人")), _status_label(self_status_id)])

	if int(GameState.player.get("hp", 0)) <= 0:
		_finish(false)

func _enemy_heal(action: Dictionary) -> void:
	var cost := int(action.get("mp", 0))
	enemy["mp"] = max(0, int(enemy.get("mp", 0)) - cost)
	var max_hp := int(enemy.get("max_hp", 1))
	var amount: int = mini(int(action.get("amount", 20)), max_hp - int(enemy.get("hp", 0)))
	enemy["hp"] = int(enemy.get("hp", 0)) + max(0, amount)
	enemy_flags["healed"] = true
	_append_log("%s%s，恢复 %d 点气血。" % [str(enemy.get("name", "敌人")), str(action.get("name", "回气")), amount])
	_record_event("enemy", "heal", amount, "+%d" % amount, str(action.get("name", "回气")))

func _enemy_guard(action: Dictionary) -> void:
	_add_status(enemy_statuses, "guard", 1, 0)
	_append_log("%s%s，下一回合防守更严。" % [str(enemy.get("name", "敌人")), str(action.get("name", "守势"))])
	_record_event("enemy", "guard", 0, "守势", str(action.get("name", "守势")))

func _maybe_enter_boss_phase() -> void:
	var style := str(enemy.get("combat_style", ""))
	var max_hp := int(enemy.get("max_hp", 1))
	var hp_ratio := float(enemy.get("hp", 1)) / float(max(1, max_hp))
	var is_boss := style == "boss" or max_hp >= 500 or bool(enemy.get("has_quests", false))
	if not is_boss or bool(enemy_flags.get("phase_two", false)) or hp_ratio > 0.50:
		return
	enemy_flags["phase_two"] = true
	enemy["attack"] = int(enemy.get("attack", enemy.get("damage", 8))) + max(4, int(enemy.get("level", 1) * 0.35))
	_add_status(enemy_statuses, "guard", 1, 0)
	_append_log("%s气势陡变，攻势更急。" % str(enemy.get("name", "敌人")))
	_record_event("enemy", "phase", 0, "二阶段", str(enemy.get("name", "敌人")))

func _process_turn_start(actor: String) -> bool:
	var statuses: Dictionary = player_statuses if actor == "player" else enemy_statuses
	var target_name := "你" if actor == "player" else str(enemy.get("name", "敌人"))
	for status_id in ["bleed", "poison", "burn"]:
		if not statuses.has(status_id):
			continue
		var status: Dictionary = statuses.get(status_id, {})
		var damage: int = maxi(1, int(status.get("power", 4)))
		# 中毒与虚弱联动：中毒目标本身虚弱时，毒性发作更烈
		if status_id == "poison" and statuses.has("weaken"):
			damage = ceili(float(damage) * 1.30)
			_append_log("%s因体内虚弱，%s更加严重！" % [target_name, _status_label(status_id)])
		# 燃烧对冰封目标额外加成
		if status_id == "burn" and statuses.has("frozen"):
			damage = ceili(float(damage) * 1.45)
			statuses.erase("frozen")
			_append_log("%s身上的冰封被灼烧化开，冰火迸击！" % target_name)
		if actor == "player":
			damage = GameState.damage_player(damage)
			_record_event("player", "damage", damage, "-%d" % damage, _status_label(status_id))
		else:
			enemy["hp"] = max(0, int(enemy.get("hp", 0)) - damage)
			_record_event("enemy", "damage", damage, "-%d" % damage, _status_label(status_id))
		_append_log("%s受%s影响，损失 %d 点气血。" % [target_name, _status_label(status_id), damage])
		_decrement_status(statuses, status_id)
		if actor == "player" and int(GameState.player.get("hp", 0)) <= 0:
			_finish(false)
			return false
		if actor == "enemy" and int(enemy.get("hp", 0)) <= 0:
			_finish(true)
			return false
	if statuses.has("frozen"):
		# 冰封：跳过行动并解除
		statuses.erase("frozen")
		_append_log("%s被冰封冻结，动弹不得！" % target_name)
		_record_event(actor, "stun", 0, "冰封", "")
		return false
	if statuses.has("stun"):
		statuses.erase("stun")
		_append_log("%s被眩晕牵制，错过行动。" % target_name)
		_record_event(actor, "stun", 0, "眩晕", "")
		return false
	return true

func _player_hit_damage(profile: Dictionary, level: int, skill_id: String) -> int:
	var player := GameState.player
	if player == null or typeof(player) != TYPE_DICTIONARY:
		return 1
	var base_attack := int(player.get("attack", 12))
	var pet_bonus: int = _get_pet_attack_bonus()
	var total_attack: int = base_attack + pet_bonus + int(_cultivation_bonus().get("attack", 0))
	var defense := int(enemy.get("defense", 0))
	var pierce := clampf(float(profile.get("armor_pierce", 0.0)), 0.0, 0.8)
	var effective_defense := int(float(defense) * (1.0 - pierce))
	var variance: int = int(profile.get("variance", 7)) + mini(12, int(level / 5))
	var bonus := int(profile.get("bonus", 0)) + int(float(level) * float(profile.get("level_scale", 0.45)))
	var damage := int(max(1, total_attack + bonus + randi_range(0, max(1, variance)) - int(float(effective_defense) * 0.45)))
	# 元素克制加成
	var element := _skill_element(skill_id)
	if element != "neutral":
		var target_style := str(enemy.get("combat_style", _infer_enemy_style()))
		var target_element := _enemy_element_from_style(target_style)
		var em := _element_mult(element, target_element)
		damage = ceili(float(damage) * em)
	damage = _status_interact_damage(damage, skill_id, profile, "player")
	return damage

func _enemy_hit_damage(action: Dictionary) -> int:
	var player_defense := int(GameState.player.get("defense", 6)) if GameState.player != null and typeof(GameState.player) == TYPE_DICTIONARY else 6
	var pet_def_bonus: int = _get_pet_defense_bonus()
	var total_defense: int = player_defense + pet_def_bonus + int(_cultivation_bonus().get("defense", 0))
	var enemy_attack := int(enemy.get("attack", enemy.get("damage", 5)))
	var bonus := int(action.get("bonus", 0))
	var pierce := clampf(float(action.get("armor_pierce", 0.0)), 0.0, 0.8)
	var effective_defense := float(total_defense) * (1.0 - pierce)
	var damage := int(max(1, enemy_attack + bonus + randi_range(0, 6) - int(effective_defense * 0.42)))
	# 敌方来招属性克制（对玩家防御属性）
	var attacker_element := str(action.get("element", _enemy_element_from_style(str(enemy.get("combat_style", "")))))
	if attacker_element == "" or attacker_element == "neutral" or attacker_element == "common":
		attacker_element = _enemy_element_from_style(_infer_enemy_style())
	var player_element := _player_defense_element()
	var em := _element_mult(attacker_element, player_element)
	if not is_equal_approx(em, 1.0):
		damage = ceili(float(damage) * em)
	damage = _status_interact_damage(damage, "", action, "enemy")
	return max(1, damage)

func _player_defense_element() -> String:
	var weapon_id := str(GameState.equipment.get("weapon", ""))
	if weapon_id.is_empty():
		return "palm"
	return _infer_target_element(weapon_id)

func _player_hit_chance(profile: Dictionary, level: int) -> float:
	var chance := float(profile.get("accuracy", 0.88))
	chance += float(GameState.player.get("dexterity", 15)) * 0.004
	chance += min(0.12, float(level) * 0.0025)
	chance -= float(enemy.get("level", 1)) * 0.003
	if player_statuses.has("slow"):
		chance -= 0.12
		_decrement_status(player_statuses, "slow")
	return clampf(chance, 0.55, 0.97)

func _enemy_hit_chance(action: Dictionary) -> float:
	var chance := float(action.get("accuracy", 0.86))
	chance += float(enemy.get("level", 1)) * 0.002
	chance -= float(GameState.player.get("dexterity", 15)) * 0.003
	if enemy_statuses.has("slow"):
		chance -= 0.14
		_decrement_status(enemy_statuses, "slow")
	return clampf(chance, 0.48, 0.94)

func _player_crit_chance(profile: Dictionary, level: int) -> float:
	return clampf(float(profile.get("crit", 0.05)) + min(0.18, float(level) * 0.003), 0.02, 0.35)

func _wear_equipment_slot(slot: String, amount: int) -> void:
	if amount <= 0:
		return
	var item_id := str(GameState.equipment.get(slot, ""))
	if item_id.is_empty():
		return
	var before := GameState.get_equipment_durability(item_id)
	if before <= 0:
		return
	var after: int = maxi(0, before - amount)
	var actual_loss := before - after
	if actual_loss <= 0:
		return
	GameState.set_equipment_durability(item_id, after)
	equipment_wear[item_id] = int(equipment_wear.get(item_id, 0)) + actual_loss
	if after == 0:
		var item := GameData.get_item(item_id)
		_append_log("%s已经严重损坏，需要尽快找铁匠修理。" % str(item.get("name", item_id)))

func _apply_profile_status(profile: Dictionary, level: int, target_statuses: Dictionary, target_name: String, element: String = "neutral") -> void:
	var status_id := str(profile.get("status", ""))
	if not status_id.is_empty():
		var chance: float = float(profile.get("status_chance", 0.0)) + minf(0.14, float(level) * 0.002)
		if randf() <= chance:
			var turns: int = maxi(1, int(profile.get("status_turns", 2)))
			var power := int(profile.get("status_power", 4 + int(level * 0.18)))
			_add_status(target_statuses, status_id, turns, power)
			_append_log("%s陷入%s。" % [target_name, _status_label(status_id)])
	# 冰系招式有几率冻结；火系招式有几率点燃
	if element == "ice" and not target_statuses.has("frozen") and randf() < 0.34:
		_add_status(target_statuses, "frozen", 1, 0)
		_append_log("%s被寒气冰封，下一手将无法行动！" % target_name)
	elif element == "fire" and not target_statuses.has("burn") and randf() < 0.34:
		_add_status(target_statuses, "burn", 2, 6 + int(level * 0.2))
		_append_log("%s被烈焰点燃！" % target_name)

func _apply_profile_self_status(profile: Dictionary) -> void:
	var status_id := str(profile.get("self_status", ""))
	if status_id.is_empty():
		return
	_add_status(player_statuses, status_id, max(1, int(profile.get("self_status_turns", 1))), int(profile.get("self_status_power", 0)))
	_append_log("你进入%s。" % _status_label(status_id))

func _apply_enemy_status(action: Dictionary) -> void:
	var status_id := str(action.get("status", ""))
	if status_id.is_empty():
		return
	if randf() > float(action.get("status_chance", 0.0)):
		return
	_add_status(player_statuses, status_id, max(1, int(action.get("status_turns", 2))), int(action.get("status_power", 4)))
	_append_log("你陷入%s。" % _status_label(status_id))

func _skill_profile(skill_id: String, level: int) -> Dictionary:
	if skill_id == "normal":
		return {"name": "普通攻击", "mp": 0, "bonus": 0, "variance": 6, "accuracy": 0.88, "crit": 0.04}
	var profile: Dictionary = SKILL_PROFILES.get(skill_id, {}).duplicate(true)
	if profile.is_empty():
		profile = {"mp": 5 + min(18, int(level / 8)), "bonus": 8 + int(level * 0.45), "variance": 8, "accuracy": 0.88, "crit": 0.08}
	profile["name"] = GameData.get_skill_name(skill_id)
	return profile

func _normalize_skill_id(skill_id: String) -> String:
	if skill_id == "bare":
		return "kf_basic_bare"
	return skill_id

func _enemy_element_from_style(style: String) -> String:
	match style:
		"assassin":
			return "shadow"
		"beast":
			return "poison"
		"brute", "bandit_boss":
			return "blade"
		"boss":
			return "fire"
		_:
			return "palm"

func _infer_enemy_style() -> String:
	var name := str(enemy.get("name", ""))
	var personality := str(enemy.get("personality", ""))
	if name.contains("豹") or personality.contains("野兽"):
		return "beast"
	if name.contains("黑衣") or name.contains("采花") or personality.contains("阴"):
		return "assassin"
	if name.contains("头") or name.contains("大盗") or personality.contains("残暴"):
		return "brute"
	if int(enemy.get("max_hp", 0)) >= 500:
		return "boss"
	return "brawler"

func _add_status(statuses: Dictionary, status_id: String, turns: int, power: int) -> void:
	# 冰火相克：挂火消冰封，挂冰封熄火
	if status_id == "burn" and statuses.has("frozen"):
		statuses.erase("frozen")
	elif status_id == "frozen" and statuses.has("burn"):
		statuses.erase("burn")
	var current: Dictionary = statuses.get(status_id, {})
	current["turns"] = max(int(current.get("turns", 0)), turns)
	current["power"] = max(int(current.get("power", 0)), power)
	statuses[status_id] = current

func _decrement_status(statuses: Dictionary, status_id: String) -> void:
	if not statuses.has(status_id):
		return
	var current: Dictionary = statuses.get(status_id, {})
	current["turns"] = int(current.get("turns", 1)) - 1
	if int(current.get("turns", 0)) <= 0:
		statuses.erase(status_id)
	else:
		statuses[status_id] = current

func _status_text(statuses: Dictionary) -> String:
	var parts: Array[String] = []
	for status_id in statuses.keys():
		var status: Dictionary = statuses[status_id]
		parts.append("%s%d" % [_status_label(str(status_id)), int(status.get("turns", 1))])
	if parts.is_empty():
		return "无"
	return " / ".join(parts)

func _status_label(status_id: String) -> String:
	return str(STATUS_LABELS.get(status_id, status_id))

func _set_cooldown(skill_id: String, cooldown: int) -> void:
	if skill_id == "normal" or cooldown <= 0:
		return
	player_cooldowns[skill_id] = max(int(player_cooldowns.get(skill_id, 0)), cooldown)

func _tick_cooldowns() -> void:
	var expired: Array[String] = []
	for skill_id in player_cooldowns.keys():
		player_cooldowns[skill_id] = int(player_cooldowns[skill_id]) - 1
		if int(player_cooldowns[skill_id]) <= 0:
			expired.append(str(skill_id))
	for skill_id in expired:
		player_cooldowns.erase(skill_id)

func _finish(victory: bool, escaped: bool = false) -> void:
	var player_before := GameState.player.duplicate(true) if GameState.player != null else {}
	var completed_before: Array = GameState.completed_quests.duplicate()
	var exp_reward := 0
	var money_reward := 0
	var loot_parts: Array[String] = []
	var result := {
		"victory": victory,
		"escaped": escaped,
		"enemy": enemy,
		"equipment_wear": equipment_wear.duplicate(true)
	}
	if victory:
		exp_reward = int(enemy.get("exp_reward", 10))
		money_reward = int(enemy.get("money", 0))
		GameState.reward_player(exp_reward, money_reward)
		GameState.progress_quest("kill", str(enemy.get("name", "")), 1)
		# 成就跟踪 — 击杀计数
		_notify_achievement("kill", 1)
		var style := str(enemy.get("combat_style", ""))
		var max_hp := int(enemy.get("max_hp", 0))
		if max_hp >= 500 or style == "boss":
			_notify_achievement("kill_boss", 1)
		if max_hp >= 200 or style in ["beast", "assassin"]:
			_notify_achievement("kill_elite", 1)
		# 指定Boss击杀
		var enemy_name := str(enemy.get("name", ""))
		if enemy_name == "蛇王":
			var ach := get_node_or_null("/root/AchievementSystem")
			if ach != null and ach.has_method("try_conditional_unlock"):
				ach.try_conditional_unlock("ach_defeat_snake", 1)
		if enemy_name == "烈火":
			var ach := get_node_or_null("/root/AchievementSystem")
			if ach != null and ach.has_method("try_conditional_unlock"):
				ach.try_conditional_unlock("ach_defeat_blaze", 1)
		loot_parts = GameState.grant_enemy_loot(enemy)
		var loot_text := ""
		if not loot_parts.is_empty():
			loot_text = "，掉落：%s" % "、".join(loot_parts)
		_append_log("战斗胜利，获得经验 %d、银两 %d%s。" % [exp_reward, money_reward, loot_text])
	elif escaped:
		pass
	else:
		_append_log("你败下阵来，被送回客栈休养。")
		GameState.heal_player(int(GameState.player.get("max_hp", 120)))
		GameState.restore_mp(int(GameState.player.get("max_mp", 60)))
		GameState.advance_hours(4.0)
	var wear_summary := _equipment_wear_summary()
	if not wear_summary.is_empty():
		_append_log(wear_summary)

	active = false
	player_statuses.clear()
	enemy_statuses.clear()
	player_cooldowns.clear()
	result["exp_reward"] = exp_reward
	result["money_reward"] = money_reward
	result["money_delta"] = int(GameState.player.get("money", 0)) - int(player_before.get("money", 0))
	result["pot_delta"] = int(GameState.player.get("pot", 0)) - int(player_before.get("pot", 0))
	result["level_before"] = int(player_before.get("level", 1))
	result["level_after"] = int(GameState.player.get("level", 1))
	result["player_hp"] = int(GameState.player.get("hp", 0))
	result["player_max_hp"] = int(GameState.player.get("max_hp", 1))
	result["player_mp"] = int(GameState.player.get("mp", 0))
	result["player_max_mp"] = int(GameState.player.get("max_mp", 1))
	result["loot"] = loot_parts.duplicate()
	result["completed_quests"] = _completed_quest_titles_since(completed_before)
	result["quest_tracker"] = GameState.get_active_story_quest_hint()
	result["equipment_wear_text"] = wear_summary
	GameState.set_mode(GameState.Mode.EXPLORE)
	combat_changed.emit(snapshot())
	combat_finished.emit(result)

func _completed_quest_titles_since(completed_before: Array) -> Array[String]:
	var titles: Array[String] = []
	for quest_id in GameState.completed_quests:
		if completed_before.has(quest_id):
			continue
		var quest := GameData.get_quest(str(quest_id))
		titles.append(str(quest.get("title", quest_id)))
	return titles

func _append_log(text: String) -> void:
	log_lines.append(text)
	while log_lines.size() > 7:
		log_lines.pop_front()

func _equipment_wear_summary() -> String:
	if equipment_wear.is_empty():
		return ""
	var parts: Array[String] = []
	for raw_item_id in equipment_wear.keys():
		var item_id := str(raw_item_id)
		var loss := int(equipment_wear.get(raw_item_id, 0))
		if loss <= 0:
			continue
		var item := GameData.get_item(item_id)
		var repair_cost := GameState.get_equipment_repair_cost(item_id)
		var repair_text := "" if repair_cost <= 0 else "，修%d两" % repair_cost
		parts.append("%s -%d（%d/%d%s）" % [
			str(item.get("name", item_id)),
			loss,
			GameState.get_equipment_durability(item_id),
			GameState.EQUIPMENT_DURABILITY_MAX,
			repair_text
		])
	if parts.is_empty():
		return ""
	return "装备磨损：%s。" % "，".join(parts)

func _record_event(target: String, kind: String, amount: int, label: String, source: String = "", extra: Dictionary = {}) -> void:
	event_index += 1
	var entry := {
		"id": event_index,
		"target": target,
		"kind": kind,
		"amount": amount,
		"label": label,
		"source": source
	}
	for key in extra.keys():
		entry[key] = extra[key]
	combat_events.append(entry)
	while combat_events.size() > 10:
		combat_events.pop_front()

func _get_pet_attack_bonus() -> int:
	var ps := get_node_or_null("/root/PetSystem")
	if ps == null or not ps.has_method("get_battle_bonus"):
		return 0
	var bonus: Dictionary = ps.get_battle_bonus()
	return int(bonus.get("attack_bonus", 0))

func _get_pet_defense_bonus() -> int:
	var ps := get_node_or_null("/root/PetSystem")
	if ps == null or not ps.has_method("get_battle_bonus"):
		return 0
	var bonus: Dictionary = ps.get_battle_bonus()
	return int(bonus.get("defense_bonus", 0))

func _cultivation_bonus() -> Dictionary:
	var sys = SystemManager.get_system("cultivation")
	if sys != null and sys.has_method("get_total_bonuses"):
		return sys.get_total_bonuses()
	return {}

func _pet_skill_support() -> void:
	var ps := get_node_or_null("/root/PetSystem")
	if ps == null or not ps.has_method("get_battle_skill_action"):
		return
	var action: Dictionary = ps.get_battle_skill_action(turn_count)
	if not bool(action.get("active", false)):
		return
	var pet_name := str(action.get("pet_name", "灵宠"))
	var skill_name := str(action.get("skill_name", "技能"))
	var power := int(action.get("power", 8))
	var skill_type := str(action.get("skill_type", "attack"))
	
	match skill_type:
		"attack":
			var damage := power + randi_range(0, 4)
			enemy["hp"] = max(0, int(enemy.get("hp", 0)) - damage)
			_append_log("%s使出【%s】，造成 %d 点伤害！" % [pet_name, skill_name, damage])
			_record_event("enemy", "damage", damage, "-%d" % damage, skill_name)
			if int(enemy.get("hp", 0)) <= 0:
				_finish(true)
		"heal":
			var heal := power + randi_range(2, 6)
			var actual := GameState.heal_player(heal)
			_append_log("%s使出【%s】，恢复 %d 点气血。" % [pet_name, skill_name, actual])
			_record_event("player", "heal", actual, "+%d" % actual, skill_name)
		"buff":
			_add_status(player_statuses, "guard", 1, 0)
			_append_log("%s使出【%s】，为你附加防御状态。" % [pet_name, skill_name])
		"debuff":
			_add_status(enemy_statuses, "weaken", 2, 0)
			_append_log("%s使出【%s】，削弱了敌方。" % [pet_name, skill_name])
		"defense":
			_add_status(player_statuses, "guard", 1, power)
			_append_log("%s使出【%s】，为你抵挡伤害。" % [pet_name, skill_name])
		"passive":
			_append_log("%s的【%s】发挥了作用。" % [pet_name, skill_name])

func _notify_achievement(event_type: String, value: int) -> void:
	var ach := get_node_or_null("/root/AchievementSystem")
	if ach != null and ach.has_method("notify_event"):
		ach.notify_event(event_type, value)
