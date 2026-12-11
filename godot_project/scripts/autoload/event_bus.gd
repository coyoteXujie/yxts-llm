extends Node
## 全局事件总线（系统/UI 间解耦信号）

signal mode_changed(mode: int)
signal player_changed(player: Dictionary)
signal inventory_changed(inventory: Dictionary)
signal quests_changed()
signal quest_completed(summary: Dictionary)
signal world_events_changed(events: Array)
signal time_changed(day: int, hour: float, weather: String)
signal region_changed(region: Dictionary, state: Dictionary)
signal map_target_changed(region_id: String)
signal game_loaded(snapshot: Dictionary)
signal game_ending(epilogue: String)
signal toast_requested(text: String)
signal dialogue_requested(npc: Dictionary)
signal combat_requested(enemy: Dictionary)
signal shop_requested(npc: Dictionary)
signal postfx_settings_changed(params: Dictionary)
signal sect_changed(sect_id: String, sect_name: String)
signal sect_contribution_changed(contribution: int)
signal achievement_unlocked(achievement_id: String, achievement_name: String)
signal pet_added(pet_id: String)
signal pet_removed(pet_id: String)
signal pet_roster_changed()
signal lighting_region_changed(region: Dictionary)
signal lighting_sect_aura_changed(has_aura: bool, aura_color: Color)
signal ending_triggered(ending: Dictionary)
# 章节战斗事件（story_chapters.json 里 type=battle）触发时由 StorySystem 发出，main 负责真正开战
signal story_battle_requested(event_id: String)

# ── Wave 2 预置信号（协调者统一维护，编码 Agent 只发不增）────────────
signal encounter_triggered(encounter: Dictionary)
signal quest_failed(quest_id: String, reason: String)
signal npc_died(npc_name: String)
signal cultivation_changed()
signal cultivation_omen_changed(omen: Dictionary)
signal ng_plus_started()
signal faction_reputation_changed(faction_id: String, value: int)
signal karma_changed(value: int)
signal market_shock(item_id: String, factor: float)

func emit_toast(text: String) -> void:
	toast_requested.emit(text)

func emit_quest_completed(summary: Dictionary) -> void:
	quest_completed.emit(summary)

func emit_dialogue_requested(npc: Dictionary) -> void:
	dialogue_requested.emit(npc)

func emit_combat_requested(enemy: Dictionary) -> void:
	combat_requested.emit(enemy)

func emit_shop_requested(npc: Dictionary) -> void:
	shop_requested.emit(npc)
