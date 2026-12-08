#!/usr/bin/env python3
"""
游戏逻辑全链路测试脚本
========================

模拟验证核心链路：NPC对话 → 接任务 → 战斗 → 奖励 → 升级 → 章节推进
不需要实际 Godot 运行环境，通过 JSON 数据交叉引用 + 逻辑模拟完成。

测试流程：
1. 数据完整性验证（JSON 引用是否存在/一致）
2. 任务领取流程模拟（NPC ↔ 任务 ↔ 前提条件）
3. 战斗→奖励→升级流程模拟（kill 类型任务）
4. 章节推进条件检查
"""

import json
import os
import sys
from typing import Any, Dict, List, Optional, Set, Tuple

DATA_DIR = os.path.join(os.path.dirname(__file__), "..", "data")


def load_json(filename: str) -> Any:
    path = os.path.join(DATA_DIR, filename)
    with open(path, "r", encoding="utf-8") as f:
        return json.load(f)


REGION_TYPE_PRIORITY = {"sect": 50, "city": 45, "town": 40}


def region_at_tile(pos_x, pos_y, regions: List[Dict]) -> Optional[Dict]:
    """复刻 game_data.gd:1192 get_region_at_tile：按优先级 + 面积选出 NPC 所在区域"""
    best = None
    best_priority = -1
    best_area = 10 ** 9
    for region in regions:
        rect = region.get("rect") or []
        if len(rect) < 4:
            continue
        x, y, w, h = int(rect[0]), int(rect[1]), int(rect[2]), int(rect[3])
        if not (pos_x >= x and pos_y >= y and pos_x < x + w and pos_y < y + h):
            continue
        priority = REGION_TYPE_PRIORITY.get(str(region.get("type", "wild")), 10)
        area = max(1, w * h)
        if priority > best_priority or (priority == best_priority and area < best_area):
            best = region
            best_priority = priority
            best_area = area
    return best


# ═══════════════════════════════════════════════════════════════
#  1. 数据完整性验证
# ═══════════════════════════════════════════════════════════════

class DataIntegrityCheck:
    """验证所有 JSON 引用的完整性和一致性"""

    def __init__(self):
        self.npcs: List[Dict] = load_json("npcs.json")
        self.quests: List[Dict] = load_json("quests.json")
        self.items: List[Dict] = load_json("items.json")
        self.dialogues: Dict = load_json("dialogues.json")
        self.regions: List[Dict] = load_json("regions.json")
        self.story_chapters: List[Dict] = load_json("story_chapters.json")

        # 构建索引
        self.npc_by_name = {n["name"]: n for n in self.npcs}
        self.npc_by_id = {n["id"]: n for n in self.npcs}
        self.quest_by_id = {q["id"]: q for q in self.quests}
        self.item_by_id = {i["id"]: i for i in self.items}
        self.region_by_id = {r["id"]: r for r in self.regions}

        self.errors: List[str] = []
        self.warnings: List[str] = []
        self.passes: List[str] = []

    def ok(self, msg: str):
        self.passes.append(msg)
        print(f"  ✓ {msg}")

    def err(self, msg: str):
        self.errors.append(msg)
        print(f"  ✗ ERROR: {msg}")

    def warn(self, msg: str):
        self.warnings.append(msg)
        print(f"  ⚠ WARNING: {msg}")

    def check_quest_npc_references(self):
        """验证 quests.json 中 giver 对应 npcs.json 中的 NPC"""
        print("\n--- 任务 ↔ NPC 关联检查 ---")
        for q in self.quests:
            qid = q["id"]
            giver = q.get("giver", "")
            if giver and giver not in self.npc_by_name:
                self.err(f"任务 [{qid}] 的 giver 为 '{giver}'，但 NPC 列表中找不到")
            else:
                self.ok(f"任务 [{qid}] → NPC [{giver}]")

    def check_quest_prerequisites(self):
        """验证 quests.json 中 requires_completed 的 quest_id 都存在"""
        print("\n--- 任务前置条件检查 ---")
        for q in self.quests:
            qid = q["id"]
            prereqs = q.get("requires_completed", [])
            for prereq in prereqs:
                if prereq not in self.quest_by_id:
                    self.err(f"任务 [{qid}] 的前置任务 '{prereq}' 不存在")
                else:
                    self.ok(f"任务 [{qid}] → 前置 [{prereq}] ✓")

    def check_quest_reward_items(self):
        """验证奖励物品 ID 都在 items.json 中存在"""
        print("\n--- 任务奖励物品检查 ---")
        for q in self.quests:
            qid = q["id"]
            rewards = q.get("rewards", {})
            items = rewards.get("items", {})
            if not items:
                continue
            for item_id in items:
                if item_id not in self.item_by_id:
                    self.err(f"任务 [{qid}] 奖励物品 '{item_id}' 不存在")
                else:
                    self.ok(f"任务 [{qid}] 奖励物品 [{item_id}] ✓")

    def check_quest_kill_targets(self):
        """验证 kill 类型任务的目标在 npcs.json 中存在"""
        print("\n--- 战斗目标检查 ---")
        for q in self.quests:
            qid = q["id"]
            for obj in q.get("objectives", []):
                if obj["type"] == "kill":
                    target = obj["target"]
                    if target not in self.npc_by_name:
                        self.err(f"任务 [{qid}] kill 目标 '{target}' 不是已知 NPC")
                    elif self.npc_by_name[target].get("npc_type") != "enemy":
                        self.warn(f"任务 [{qid}] kill 目标 '{target}' 不是 enemy 类型（类型={self.npc_by_name[target].get('npc_type')}）")
                    else:
                        self.ok(f"任务 [{qid}] kill 目标 [{target}] (enemy) ✓")

    def check_quest_talk_targets(self):
        """验证 talk 类型任务的目标在 npcs.json 中存在"""
        print("\n--- 对话目标检查 ---")
        for q in self.quests:
            qid = q["id"]
            for obj in q.get("objectives", []):
                if obj["type"] == "talk":
                    target = obj["target"]
                    if target not in self.npc_by_name:
                        self.err(f"任务 [{qid}] talk 目标 '{target}' 不是已知 NPC")
                    else:
                        self.ok(f"任务 [{qid}] talk 目标 [{target}] ✓")

    def check_collect_targets(self):
        """验证 collect 类型任务的目标物品在 items.json 中存在"""
        print("\n--- 收集目标检查 ---")
        for q in self.quests:
            qid = q["id"]
            for obj in q.get("objectives", []):
                if obj["type"] == "collect":
                    target = obj["target"]
                    if target not in self.item_by_id:
                        self.err(f"任务 [{qid}] collect 目标物品 '{target}' 不存在")
                    else:
                        self.ok(f"任务 [{qid}] collect 目标 [{target}] ✓")

    def check_dialogue_npcs(self):
        """验证 dialogues.json 中的 NPC 都在 npcs.json 中有对应"""
        print("\n--- 对话 ↔ NPC 关联检查 ---")
        for npc_name in self.dialogues:
            if npc_name not in self.npc_by_name:
                self.err(f"对话文件中有 NPC '{npc_name}'，但 npcs.json 中不存在")
            else:
                self.ok(f"对话 [{npc_name}] ✓")

    def check_story_chapter_quests(self):
        """验证章节中的 critical_quests 都存在"""
        print("\n--- 章节关键任务检查 ---")
        for ch in self.story_chapters:
            ch_id = ch["id"]
            for qid in ch.get("critical_quests", []):
                if qid not in self.quest_by_id:
                    self.err(f"章节 [{ch_id}] 关键任务 '{qid}' 不存在")
                else:
                    self.ok(f"章节 [{ch_id}] → 关键任务 [{qid}] ✓")

    def check_story_event_quests(self):
        """验证章节事件中引用的任务都存在"""
        print("\n--- 章节事件条件检查 ---")
        for ch in self.story_chapters:
            ch_id = ch["id"]
            for evt in ch.get("events", []):
                trigger = evt.get("trigger", {})
                if trigger.get("kind") == "quest_completed":
                    qid = trigger.get("id", "")
                    if qid not in self.quest_by_id:
                        self.err(f"章节 [{ch_id}] 事件 [{evt.get('id')}] 引用的任务 '{qid}' 不存在")
                    else:
                        self.ok(f"章节 [{ch_id}] 事件 [{evt.get('id')}] → 任务 [{qid}] ✓")

    def check_story_event_enemies(self):
        """验证章节 battle 类型事件中的 enemy 在 npcs.json 中存在"""
        print("\n--- 章节敌人检查 ---")
        for ch in self.story_chapters:
            ch_id = ch["id"]
            for evt in ch.get("events", []):
                if evt.get("type") != "battle":
                    continue
                enemy = evt.get("enemy", {})
                eid = enemy.get("id", "")
                if eid and eid not in self.npc_by_name:
                    self.err(f"章节 [{ch_id}] 事件 [{evt.get('id')}] 敌人 '{eid}' 不存在")
                else:
                    self.ok(f"章节 [{ch_id}] 事件 [{evt.get('id')}] → 敌人 [{eid}] ✓")
                for minion in enemy.get("minions", []):
                    if minion not in self.npc_by_name:
                        self.err(f"章节 [{ch_id}] 事件 [{evt.get('id')}] 小兵 '{minion}' 不存在")
                    else:
                        self.ok(f"章节 [{ch_id}] 事件 [{evt.get('id')}] → 小兵 [{minion}] ✓")

    def check_npc_regions(self):
        """验证 NPC 所在的区域坐标对应 regions.json (使用 rect + center)"""
        print("\n--- NPC 区域位置检查 ---")
        for npc in self.npcs:
            name = npc.get("name", "")
            px, py = npc.get("pos_x", -1), npc.get("pos_y", -1)
            found_region = False
            for region in self.regions:
                # 区域使用 rect: [x, y, w, h]
                rect = region.get("rect", None)
                if rect and len(rect) == 4:
                    rx, ry, rw, rh = rect
                    if rx <= px < rx + rw and ry <= py < ry + rh:
                        found_region = True
                        self.ok(f"NPC [{name}] 在区域 [{region['id']}] ({px},{py}) in rect({rx},{ry},{rw},{rh}) ✓")
                        break
                # 也检查 center 附近的 NPC
                center = region.get("center", None)
                if center and len(center) == 2:
                    cx, cy = center
                    if abs(px - cx) <= 2 and abs(py - cy) <= 2:
                        if not found_region:
                            found_region = True
                            self.ok(f"NPC [{name}] 在区域 [{region['id']}] 中心附近 ({px},{py})~({cx},{cy}) ✓")
                            break
            if not found_region:
                self.warn(f"NPC [{name}] 坐标 ({px},{py}) 不在任何区域 rect/center 中")

    # ── 任务链 / 剧情可达性（本轮新增） ──────────────────
    def check_next_quest_chain(self):
        """next_quest 链：目标必须存在，且目标 requires_completed 必须包含来源（否则接不上）"""
        problems = []
        links = 0
        for quest in self.quests:
            qid = quest["id"]
            nq = str(quest.get("next_quest", ""))
            if not nq:
                continue
            links += 1
            if nq not in self.quest_by_id:
                problems.append(f"[{qid}] next_quest 指向不存在的任务 [{nq}]")
                continue
            req = self.quest_by_id[nq].get("requires_completed") or []
            if qid not in req:
                problems.append(f"[{qid}] 后续任务 [{nq}] 未在 requires_completed 中声明来源 {qid}")
        for quest in self.quests:
            seen: List[str] = []
            cur = quest["id"]
            while cur and cur in self.quest_by_id:
                if cur in seen:
                    problems.append(f"next_quest 链出现环：{' -> '.join(seen + [cur])}")
                    break
                seen.append(cur)
                cur = str(self.quest_by_id[cur].get("next_quest", ""))
        if problems:
            for problem in sorted(set(problems)):
                self.err(problem)
        else:
            self.ok(f"next_quest 任务链自洽（{links} 条接续，无环、前置声明完整）")

    def check_objective_reachability(self):
        """talk / kill 目标必须真实存在，且 NPC 必须落在某个区域内（否则玩家永远碰不到）"""
        prologue_ids = {"q_intro_town", "q_clear_thugs", "q_flower_thief", "q_hero_trial"}
        errors = []
        warnings = []
        for quest in self.quests:
            for objective in quest.get("objectives", []):
                otype = str(objective.get("type", ""))
                if otype not in ("talk", "kill"):
                    continue
                target = str(objective.get("target", ""))
                npc = self.npc_by_name.get(target)
                if npc is None:
                    message = f"[{quest['id']}] 目标 {otype}:{target} 不在 npcs.json"
                    (errors if quest["id"] in prologue_ids else warnings).append(message)
                    continue
                region = region_at_tile(int(npc.get("pos_x", 0)), int(npc.get("pos_y", 0)), self.regions)
                if region is None:
                    message = (f"[{quest['id']}] 目标 {target} 位于 ({npc.get('pos_x')},{npc.get('pos_y')})，"
                               f"不属于任何区域 → 玩家无法抵达")
                    (errors if quest["id"] in prologue_ids else warnings).append(message)
        for message in errors:
            self.err(message)
        for message in warnings:
            self.warn(message)
        if not errors:
            self.ok("序章任务目标全部可抵达（NPC 均落在已定义区域内）")

    def check_story_event_triggers(self):
        """剧情事件：trigger kind/目标必须合法，同章内不得有重复 trigger（重复会让后者永不触发）"""
        problems = []
        warnings = []
        quest_ids = set(self.quest_by_id)
        npc_names = set(self.npc_by_name)
        region_ids = set(self.region_by_id)
        valid_kinds = {"region_enter", "npc_talk", "quest_completed", "flag_set",
                       "item_obtained", "level_reach", "always"}
        all_set_flags: Set[str] = set()
        for chapter in self.story_chapters:
            for event in chapter.get("events", []):
                for flag in event.get("outcomes", {}).get("set_flags", []) or []:
                    all_set_flags.add(str(flag))
        for chapter in self.story_chapters:
            used: Dict[Tuple[str, str], str] = {}
            for event in chapter.get("events", []):
                eid = str(event.get("id", ""))
                trigger = event.get("trigger", {})
                kind = str(trigger.get("kind", ""))
                tid = str(trigger.get("id", ""))
                if kind not in valid_kinds:
                    problems.append(f"[{eid}] 未知 trigger kind={kind}")
                    continue
                if not event.get("dialogue"):
                    problems.append(f"[{eid}] 没有任何台词（空事件会让剧情断链）")
                if kind == "region_enter" and tid not in region_ids:
                    problems.append(f"[{eid}] region_enter 指向不存在的区域 {tid}")
                elif kind == "npc_talk" and tid not in npc_names:
                    problems.append(f"[{eid}] npc_talk 指向不存在的 NPC {tid}")
                elif kind == "quest_completed" and tid not in quest_ids:
                    problems.append(f"[{eid}] quest_completed 指向不存在的任务 {tid}")
                elif kind == "flag_set" and tid not in all_set_flags:
                    problems.append(f"[{eid}] flag_set 依赖的 flag [{tid}] 没有任何事件会设置 → 永不触发")
                if kind in ("region_enter", "npc_talk", "quest_completed"):
                    key = (kind, tid)
                    if key in used:
                        problems.append(f"[{eid}] 与 [{used[key]}] 共用 trigger {kind}:{tid}（同章重复）")
                    used[key] = eid
        for problem in problems:
            self.err(problem)
        for warning in warnings:
            self.warn(warning)
        if not problems:
            total = sum(len(c.get("events", [])) for c in self.story_chapters)
            self.ok(f"剧情事件触发器合法且无同章重复（{total} 个事件）")

    def check_story_flag_chains(self):
        """章节完成条件依赖的 flag 必须有事件负责设置，否则该章永远无法完成"""
        setters: Dict[str, str] = {}
        for chapter in self.story_chapters:
            for event in chapter.get("events", []):
                for flag in event.get("outcomes", {}).get("set_flags", []) or []:
                    setters.setdefault(str(flag), str(event.get("id", "")))
        problems = []
        for chapter in self.story_chapters:
            flags = chapter.get("completion_trigger", {}).get("check_flags", []) or []
            if not flags:
                problems.append(f"章节 [{chapter['id']}] 没有 completion_trigger.check_flags")
            for flag in flags:
                if str(flag) not in setters:
                    problems.append(f"章节 [{chapter['id']}] 的完成条件 flag [{flag}] 没有任何事件会设置")
        if problems:
            for problem in problems:
                self.err(problem)
        else:
            self.ok("各章完成条件 flag 均有事件负责设置")

    def check_chapter_reachability(self):
        """章节等级门槛必须落在「全游戏经验能升到的等级」之内"""
        total_exp = sum(int(q.get("rewards", {}).get("exp", 0)) for q in self.quests)
        # 复刻 game_state.gd:1528 reward_player 的曲线：exp_next 初值 200，升级后 = level*220
        needed = 200
        level = 2
        while needed <= total_exp:
            level += 1
            needed += level * 220
        max_level = level - 1
        problems = []
        for chapter in self.story_chapters:
            min_level = int(chapter.get("prerequisites", {}).get("level", 0))
            if min_level > max_level:
                problems.append(
                    f"章节 [{chapter['id']}] 要求等级 {min_level}，但全游戏任务经验 {total_exp} 只能到 Lv.{max_level}")
        if problems:
            for problem in problems:
                self.err(problem)
        else:
            self.ok(f"章节等级门槛可达（全游戏任务经验 {total_exp} → 最高 Lv.{max_level}）")

    def run(self) -> bool:
        print("=" * 60)
        print("  数据完整性验证")
        print("=" * 60)
        self.check_quest_npc_references()
        self.check_quest_prerequisites()
        self.check_quest_reward_items()
        self.check_quest_kill_targets()
        self.check_quest_talk_targets()
        self.check_collect_targets()
        self.check_dialogue_npcs()
        self.check_story_chapter_quests()
        self.check_story_event_quests()
        self.check_story_event_enemies()
        self.check_npc_regions()
        self.check_next_quest_chain()
        self.check_objective_reachability()
        self.check_story_event_triggers()
        self.check_story_flag_chains()
        self.check_chapter_reachability()

        print("\n" + "=" * 60)
        print(f"  结果: {len(self.passes)} 通过, {len(self.warnings)} 警告, {len(self.errors)} 错误")
        print("=" * 60)
        if self.errors:
            print(f"\n  发现的 {len(self.errors)} 个错误:")
            for e in self.errors:
                print(f"    ✗ {e}")
        return len(self.errors) == 0


# ═══════════════════════════════════════════════════════════════
#  2. 全链路模拟
# ═══════════════════════════════════════════════════════════════

class GamePipelineSimulator:
    """
    模拟完整的游戏逻辑链路：
    对话 → 接任务 → 杀敌 → 奖励 → 升级 → 章节推进
    """

    def __init__(self, quests: List[Dict], npcs: List[Dict], items: List[Dict],
                 chapters: List[Dict], dialogues: Dict):
        self.quest_by_id = {q["id"]: q for q in quests}
        self.npc_by_name = {n["name"]: n for n in npcs}
        self.item_by_id = {i["id"]: i for i in items}
        self.chapters = chapters
        self.dialogues = dialogues

        # 玩家状态
        self.player = {
            "level": 1,
            "exp": 0,
            "hp": 100,
            "max_hp": 100,
            "mp": 50,
            "max_mp": 50,
            "attack": 10,
            "defense": 5,
            "money": 0,
            "daode": 0,
        }

        # 游戏状态
        self.completed_quests: Set[str] = set()
        self.active_quests: Dict[str, Dict] = {}  # quest_id -> {objectives progress}
        self.inventory: Dict[str, int] = {}
        self.game_flags: Set[str] = set()
        self.completed_chapters: Set[str] = set()
        self.triggered_events: Set[str] = set()
        self.ending_triggered = False
        self.current_region = "qinghe"   # 开局在平安镇（GameState._start_new_game）

        self.log: List[str] = []

    def log_step(self, msg: str):
        self.log.append(msg)
        print(f"    📝 {msg}")

    def progress_quest(self, qtype: str, target: str, count: int = 1):
        """模拟 GameState.progress_quest"""
        if qtype == "talk":
            # 与 story_system.on_npc_talk 对齐：谈话会写入 talked_<name> flag
            self.game_flags.add(f"talked_{target}")
        for qid, progress in list(self.active_quests.items()):
            quest = self.quest_by_id[qid]
            changed = False
            for obj in quest.get("objectives", []):
                if obj["type"] == qtype and obj["target"] == target:
                    okey = f"{obj['type']}:{obj['target']}"
                    current = progress["objectives"].get(okey, 0)
                    new_val = min(current + count, obj["count"])
                    if new_val != current:
                        progress["objectives"][okey] = new_val
                        changed = True
            if changed:
                self._check_quest_completion(qid, progress, quest)

    def _check_quest_completion(self, qid: str, progress: Dict, quest: Dict):
        all_done = all(
            progress["objectives"].get(f"{o['type']}:{o['target']}", 0) >= o["count"]
            for o in quest.get("objectives", [])
        )
        if all_done:
            self._complete_quest(qid, quest)

    def _complete_quest(self, qid: str, quest: Dict):
        rewards = quest.get("rewards", {})
        self.completed_quests.add(qid)
        del self.active_quests[qid]

        # 发放奖励
        exp_gain = rewards.get("exp", 0)
        money_gain = rewards.get("money", 0)
        daode_gain = rewards.get("daode", 0)

        self.player["exp"] += exp_gain
        self.player["money"] += money_gain
        self.player["daode"] += daode_gain

        self.log_step(f"任务 [{qid}] 完成! 经验+{exp_gain}, 金钱+{money_gain}, 道德+{daode_gain}")

        # 物品奖励
        for item_id, count in rewards.get("items", {}).items():
            self.inventory[item_id] = self.inventory.get(item_id, 0) + count
            item_name = self.item_by_id.get(item_id, {}).get("name", item_id)
            self.log_step(f"  → 获得物品 [{item_name}] ×{count}")

        # 升级检查
        self._check_level_up()

        # 处理剧情事件（任务完成触发）
        self._process_story_events("quest_completed", qid)

        # 章节推进检查
        self._check_chapter_progress()

        # 触发子任务
        self._trigger_derived_quests(qid)

    def _check_level_up(self):
        """模拟升级逻辑（严格对齐 game_state.gd:1528 reward_player：exp_next 初值 200，升级后 = level*220）"""
        while True:
            exp_needed = self.player.get("exp_next", 200)
            if self.player["exp"] >= exp_needed:
                self.player["exp"] -= exp_needed
                self.player["level"] += 1
                self.player["exp_next"] = self.player["level"] * 220
                self.player["attack"] += 3
                self.player["defense"] += 2
                self.player["max_hp"] += 18
                self.player["max_mp"] += 10
                self.player["hp"] = self.player["max_hp"]
                self.player["mp"] = self.player["max_mp"]
                self.log_step(f"⬆ 升级! 达到 Lv.{self.player['level']} (atk={self.player['attack']}, def={self.player['defense']}, hp={self.player['max_hp']})")
            else:
                break

    # ── 章节 / 剧情事件 / 任务接续 ─────────────────────
    def _chapter_prereq_ok(self, chapter: Dict) -> bool:
        prereqs = chapter.get("prerequisites", {}) or {}
        if int(prereqs.get("level", 0)) > self.player["level"]:
            return False
        for prev in prereqs.get("completed_chapters", []) or []:
            if prev not in self.completed_chapters:
                return False
        required_quest = str(prereqs.get("quest_completed", ""))
        if required_quest and required_quest not in self.completed_quests:
            return False
        for flag in prereqs.get("required_flags", []) or []:
            if flag not in self.game_flags:
                return False
        return True

    def _check_chapter_progress(self):
        """章节完成：只看 completion_trigger.check_flags（与 story_system._check_chapter_completion 一致）"""
        for ch in self.chapters:
            ch_id = ch["id"]
            if ch_id in self.completed_chapters:
                continue
            if not self._chapter_prereq_ok(ch):
                continue
            flags = ch.get("completion_trigger", {}).get("check_flags", []) or []
            if flags and not all(f in self.game_flags for f in flags):
                continue
            self.completed_chapters.add(ch_id)
            self.log_step(f"📖 章节 [{ch_id}: {ch['title']}] 完成!")
            if ch_id == "chapter4":
                # story_system._apply_c4_aftermath 末尾调用 GameState.trigger_ending()
                self.ending_triggered = True
                self.log_step("🎬 终章收束 → trigger_ending()（进入结局分派）")

    def _event_condition_met(self, evt: Dict) -> bool:
        trigger = evt.get("trigger", {}) or {}
        kind = str(trigger.get("kind", ""))
        tid = str(trigger.get("id", ""))
        if kind == "region_enter":
            return tid == self.current_region
        if kind == "npc_talk":
            return f"talked_{tid}" in self.game_flags
        if kind == "quest_completed":
            return tid in self.completed_quests
        if kind == "flag_set":
            return tid in self.game_flags
        if kind == "item_obtained":
            return self.inventory.get(tid, 0) > 0
        if kind == "level_reach":
            return self.player["level"] >= int(trigger.get("value", 1))
        if kind == "always":
            return True
        return False

    def _fire_event(self, chapter: Dict, evt: Dict):
        eid = str(evt.get("id", ""))
        self.triggered_events.add(eid)
        self.game_flags.add(f"story_event_{eid}")
        outcomes = evt.get("outcomes", {}) or {}
        for flag in outcomes.get("set_flags", []) or []:
            self.game_flags.add(str(flag))
        for item_id, count in (outcomes.get("add_items", {}) or {}).items():
            self.inventory[item_id] = self.inventory.get(item_id, 0) + int(count)
        self.log_step(f"📖 剧情事件 [{eid}]「{evt.get('title', '')}」触发"
                      f" -> flag {outcomes.get('set_flags', [])}")
        self._check_chapter_progress()

    def _process_story_events(self, trigger_kind: str, trigger_id: str):
        """一次信号触发**全部**匹配事件（对齐 story_system._dispatch_trigger，旧版只触发第一个）"""
        for ch in self.chapters:
            if not self._chapter_prereq_ok(ch):
                continue
            for evt in ch.get("events", []):
                eid = str(evt.get("id", ""))
                if eid in self.triggered_events:
                    continue
                trigger = evt.get("trigger", {}) or {}
                if str(trigger.get("kind", "")) != trigger_kind:
                    continue
                if trigger_kind not in ("level_reach", "always"):
                    if str(trigger.get("id", "")) != trigger_id:
                        continue
                if not self._event_condition_met(evt):
                    continue
                self._fire_event(ch, evt)
        self._poll_story_events()

    def _poll_story_events(self, max_events: int = 6):
        """对齐 story_system.poll_story_events：补触发 flag_set / level_reach / always 这类无信号事件。
        事件之间存在 flag 链，单轮只能推进一层，因此反复扫描到没有新事件为止。"""
        fired = 0
        progressed = True
        while progressed and fired < max_events:
            progressed = False
            for ch in self.chapters:
                if fired >= max_events:
                    break
                if not self._chapter_prereq_ok(ch):
                    continue
                for evt in ch.get("events", []):
                    if fired >= max_events:
                        break
                    eid = str(evt.get("id", ""))
                    if eid in self.triggered_events:
                        continue
                    if not self._event_condition_met(evt):
                        continue
                    self._fire_event(ch, evt)
                    fired += 1
                    progressed = True
        return fired

    def _trigger_derived_quests(self, completed_qid: str):
        """数据驱动接续：读 quests.json 的 next_quest（对应 story_system._advance_quest_chain）"""
        quest = self.quest_by_id.get(completed_qid, {})
        next_id = str(quest.get("next_quest", ""))
        if not next_id:
            return
        next_quest = self.quest_by_id.get(next_id)
        if next_quest is None:
            self.log_step(f"⚠ next_quest 指向不存在的任务 [{next_id}]")
            return
        if next_id in self.completed_quests or next_id in self.active_quests:
            return
        if not next_quest.get("auto_accept"):
            self.log_step(f"🔗 新线索：【{next_quest['title']}】（需自行接取）")
            return
        if self.accept_quest(next_id):
            self.log_step(f"🔗 数据驱动接续 → 【{next_quest['title']}】")
        else:
            self.log_step(f"🔗 接续【{next_quest['title']}】被条件拦住：{self._block_reason(next_id)}")

    def _block_reason(self, qid: str) -> str:
        """复刻 GameState.get_quest_block_reason"""
        quest = self.quest_by_id.get(qid, {})
        min_level = int(quest.get("min_level", 0) or 0)
        if min_level > self.player["level"]:
            return f"需要等级 {min_level}"
        faction = str(quest.get("required_faction", ""))
        if faction:
            return f"需要加入门派 {faction}"
        for flag in quest.get("requires_flags", []) or []:
            if flag not in self.game_flags:
                return f"缺少前置条件 {flag}"
        for prev in quest.get("requires_completed", []) or []:
            if prev not in self.completed_quests:
                return f"前置任务【{prev}】未完成"
        return ""

    def accept_quest(self, qid: str) -> bool:
        """模拟 GameState.accept_quest（min_level / required_faction / requires_flags / requires_completed）"""
        if qid in self.completed_quests or qid in self.active_quests:
            return False
        quest = self.quest_by_id.get(qid)
        if not quest:
            return False
        if self._block_reason(qid):
            return False

        self.active_quests[qid] = {"objectives": {}}
        self.log_step(f"📋 接受任务 [{qid}: {quest['title']}]")
        for obj in quest.get("objectives", []):
            okey = f"{obj['type']}:{obj['target']}"
            self.active_quests[qid]["objectives"][okey] = 0
            self.log_step(f"     → {obj['label']}: 0/{obj['count']}")
        return True

    def run_pipeline(self):
        print("\n" + "=" * 60)
        print("  序章全链路流程模拟（初入平安镇 → 镇东除恶 → 采花大盗 → 英雄试炼 → 洛阳）")
        print("=" * 60)
        steps_success = 0
        steps_total = 0
        total_steps = 12

        def step(num: int, label: str, ok: bool):
            nonlocal steps_success, steps_total
            steps_total += 1
            if ok:
                steps_success += 1
                print(f"    [{num}/{total_steps}] ✓ {label}")
            else:
                print(f"    [{num}/{total_steps}] ✗ {label}")

        # Step 1: 找村长接「初入平安镇」
        step(1, "对话 NPC [村长] 并接受任务 [初入平安镇]", self.accept_quest("q_intro_town"))

        # Step 2-3: 依次找平阿四、捕快（talk 目标逐个推进）
        self.progress_quest("talk", "平阿四", 1)
        step(2, "与 NPC [平阿四] 交谈推进目标 1/2",
             self.active_quests.get("q_intro_town", {}).get("objectives", {}).get("talk:平阿四", 0) == 1)
        self.progress_quest("talk", "捕快", 1)
        step(3, "向 NPC [捕快] 复命，任务 [初入平安镇] 完成", "q_intro_town" in self.completed_quests)

        # Step 4: 数据驱动接续（next_quest + auto_accept）
        step(4, "按 next_quest 自动接取 [镇东除恶]", "q_clear_thugs" in self.active_quests)

        # Step 5: 击杀流氓头（伊洛河谷，可抵达）
        self.progress_quest("kill", "流氓头", 1)
        step(5, "在伊洛河谷击败 [流氓头] 完成调查目标", "q_clear_thugs" in self.completed_quests)

        # Step 6: 奖励发放
        reward_ok = (self.inventory.get("item_shengji", 0) >= 1 and
                     self.player["money"] >= 160 and
                     self.player["daode"] >= 4)
        step(6, f"任务奖励正确发放（生肌散 / 钱 {self.player['money']} / 道德 {self.player['daode']}）", reward_ok)

        # Step 7: 接采花大盗线（查线索，不打 lvl15）
        step(7, "按 next_quest 自动接取 [追捕采花大盗]", "q_flower_thief" in self.active_quests)

        # Step 8: 三处线索
        self.progress_quest("talk", "王婆", 1)
        self.progress_quest("talk", "小童", 1)
        self.progress_quest("talk", "捕快", 1)
        step(8, "向 [王婆/小童/捕快] 拼齐线索，任务 [追捕采花大盗] 完成",
             "q_flower_thief" in self.completed_quests)

        # Step 9: 英雄试炼接取
        step(9, "按 next_quest 自动接取 [英雄试炼]", "q_hero_trial" in self.active_quests)

        # Step 10: 修炼 + 试招
        self.progress_quest("skill", "kf_basic_bare", 2)
        self.progress_quest("talk", "大侠", 1)
        step(10, "把「基础拳脚」练到 2 层并找大侠试招，任务 [英雄试炼] 完成",
             "q_hero_trial" in self.completed_quests)

        # Step 11: 序章剧情闭环
        prologue_ok = ("story_prologue_done" in self.game_flags and
                       "prologue" in self.completed_chapters)
        step(11, "序章剧情闭环（story_prologue_done 置位 + 序章章节完成）", prologue_ok)

        # Step 12: 序章通向洛阳主线
        step(12, "按 next_quest 自动接取 [洛阳旧火]（min_level 3 已满足）",
             "q_main_luoyang_ashes" in self.active_quests)

        print(f"\n  {'=' * 50}")
        print(f"  序章模拟结果: {steps_success}/{steps_total} 步骤通过")
        print(f"  {'=' * 50}")
        return steps_success == steps_total

    def run_main_story_simulation(self) -> bool:
        print("\n" + "=" * 60)
        print("  主线通关模拟（沿 next_quest 一路走到 trigger_ending）")
        print("=" * 60)
        chain: List[str] = []
        failures: List[str] = []
        cur = "q_main_luoyang_ashes"
        while cur:
            quest = self.quest_by_id.get(cur)
            if quest is None:
                failures.append(f"next_quest 指向不存在的任务 [{cur}]")
                break
            chain.append(cur)
            if cur not in self.active_quests:
                if not self.accept_quest(cur):
                    failures.append(f"主线 [{cur}] 无法接取：{self._block_reason(cur)}")
                    break
            for obj in quest.get("objectives", []):
                self.progress_quest(obj["type"], obj["target"], obj["count"])
            if cur not in self.completed_quests:
                failures.append(f"主线 [{cur}] 目标已全部推进但未完成")
                break
            cur = str(quest.get("next_quest", ""))

        checks = [
            ("array_book", "story_account_book 置位（第二章收束）", "story_account_book" in self.game_flags),
            ("chapter2", "第二章完成", "chapter2" in self.completed_chapters),
            ("final_battle", "story_final_battle_won 置位（终战结束）", "story_final_battle_won" in self.game_flags),
            ("story_complete", "story_complete 置位（片尾收束）", "story_complete" in self.game_flags),
            ("chapter4", "终章完成", "chapter4" in self.completed_chapters),
            ("ending", "trigger_ending() 触发结局分派", self.ending_triggered),
        ]
        index = 0
        passed = 0
        for _key, label, ok in checks:
            index += 1
            if ok:
                passed += 1
                print(f"    [{index}/{len(checks)}] ✓ {label}")
            else:
                print(f"    [{index}/{len(checks)}] ✗ {label}")
                failures.append(label)
        print(f"\n    主线链：{' → '.join(chain)}")
        print(f"    最终等级 Lv.{self.player['level']}，主线模拟 {passed}/{len(checks)} 检查通过")
        for failure in failures:
            print(f"    ✗ {failure}")
        return not failures

    def print_state(self):
        print(f"\n  --- 最终玩家状态 ---")
        print(f"  等级: Lv.{self.player['level']}")
        print(f"  经验: {self.player['exp']}/{self.player.get('exp_next', 200)}")
        print(f"  属性: ATK={self.player['attack']} DEF={self.player['defense']} HP={self.player['max_hp']} MP={self.player['max_mp']}")
        print(f"  金钱: {self.player['money']}  道德: {self.player['daode']}")
        print(f"  背包: {self.inventory}")
        print(f"  已完成任务 ({len(self.completed_quests)}): {sorted(self.completed_quests)}")
        print(f"  激活任务 ({len(self.active_quests)}): {sorted(self.active_quests)}")
        print(f"  已完成章节: {sorted(self.completed_chapters)}")
        print(f"  已触发剧情事件: {len(self.triggered_events)}")
        print(f"  结局触发: {self.ending_triggered}")


# ═══════════════════════════════════════════════════════════════
#  3. 数据差异审计（额外检查：已有 validate 工具不覆盖的内容）
# ═══════════════════════════════════════════════════════════════

def audit_npc_quest_consistency():
    """审计：NPC 的 has_quests 标志与 quests.json 中 giver 的实际分布是否一致"""
    print("\n--- NPC has_quests 标志一致性审计 ---")
    npcs = load_json("npcs.json")
    quests = load_json("quests.json")

    givers: Dict[str, int] = {}
    for q in quests:
        g = q.get("giver", "")
        if g:
            givers[g] = givers.get(g, 0) + 1

    issues = 0
    for npc in npcs:
        name = npc["name"]
        has_quests = bool(npc.get("has_quests", False))
        actually_gives = givers.get(name, 0) > 0
        if has_quests and not actually_gives:
            print(f"  ⚠ NPC [{name}] 标注 has_quests=true 但在 quests.json 中不是任何任务的 giver")
            issues += 1
        elif not has_quests and actually_gives:
            print(f"  ⚠ NPC [{name}] 标注 has_quests=false 但作为 {givers[name]} 个任务的 giver")
            issues += 1

    if issues == 0:
        print("  ✓ 所有 NPC has_quests 标志与任务 giver 分布一致")
    else:
        print(f"  发现 {issues} 个不一致")


def audit_dialogue_npc_existence():
    """审计：所有 NPC 都有对话数据（或至少有 fallback）"""
    print("\n--- NPC 对话数据覆盖审计 ---")
    npcs = load_json("npcs.json")
    dialogues = load_json("dialogues.json")

    missing = []
    for npc in npcs:
        name = npc["name"]
        if name not in dialogues:
            missing.append(name)

    if missing:
        print(f"  以下 {len(missing)} 个 NPC 没有专属对话数据（将使用 fallback）:")
        for name in missing[:10]:
            print(f"    • {name}")
        if len(missing) > 10:
            print(f"    ... 还有 {len(missing) - 10} 个")
    else:
        print("  ✓ 所有 NPC 都有对话数据")


def audit_quest_length():
    """审计：任务链长度和复杂度"""
    print("\n--- 任务链复杂度审计 ---")
    quests = load_json("quests.json")
    quest_by_id = {q["id"]: q for q in quests}

    # 计算依赖深度
    def calc_depth(qid: str, visited: Set[str] = None) -> int:
        if visited is None:
            visited = set()
        if qid in visited:
            return 0  # 循环依赖，不计数
        visited.add(qid)
        q = quest_by_id.get(qid)
        if not q:
            return 0
        prereqs = q.get("requires_completed", [])
        if not prereqs:
            return 1
        return 1 + max(calc_depth(p, visited) for p in prereqs)

    depths = {q["id"]: calc_depth(q["id"]) for q in quests}
    max_depth = max(depths.values())
    print(f"  任务总数: {len(quests)}")
    print(f"  最大依赖深度: {max_depth}")
    print(f"  浅层任务 (深度1): {sum(1 for d in depths.values() if d == 1)}")
    print(f"  中层任务 (深度2): {sum(1 for d in depths.values() if d == 2)}")
    print(f"  深层任务 (深度3+): {sum(1 for d in depths.values() if d >= 3)}")


# ═══════════════════════════════════════════════════════════════
#  Main
# ═══════════════════════════════════════════════════════════════

def main():
    print("=" * 60)
    print("  游戏逻辑全链路验证工具")
    print("  验证范围: 任务→对话→战斗→奖励→升级→章节推进")
    print("=" * 60)

    # 1. 数据完整性
    print("\n╔════════════════════════════════════════════╗")
    print("║  阶段 1: 数据完整性验证                    ║")
    print("╚════════════════════════════════════════════╝")
    check = DataIntegrityCheck()
    data_ok = check.run()

    # 2. 额外审计
    print("\n╔════════════════════════════════════════════╗")
    print("║  阶段 2: 数据一致性审计                    ║")
    print("╚════════════════════════════════════════════╝")
    audit_npc_quest_consistency()
    audit_dialogue_npc_existence()
    audit_quest_length()

    # 3. 全链路模拟
    print("\n╔════════════════════════════════════════════╗")
    print("║  阶段 3: 全链路流程模拟                    ║")
    print("╚════════════════════════════════════════════╝")
    sim = GamePipelineSimulator(
        quests=load_json("quests.json"),
        npcs=load_json("npcs.json"),
        items=load_json("items.json"),
        chapters=load_json("story_chapters.json"),
        dialogues=load_json("dialogues.json"),
    )
    pipeline_ok = sim.run_pipeline()
    story_ok = sim.run_main_story_simulation()
    sim.print_state()

    # 汇总
    print("\n" + "=" * 60)
    print("  最终结果汇总")
    print("=" * 60)
    print(f"  数据完整性: {'✓ PASS' if data_ok else '✗ FAIL'}")
    print(f"  有        效   任   务: {len(check.quest_by_id)}")
    print(f"  有        效   NPC:  {len(check.npc_by_name)}")
    print(f"  有        效   物   品: {len(check.item_by_id)}")
    print(f"  章               节: {len(check.story_chapters)}")
    print(f"  全链路模拟:     {'✓ PASS' if pipeline_ok else '✗ FAIL'}")
    print(f"  主线通关模拟:   {'✓ PASS' if story_ok else '✗ FAIL'}")
    print("=" * 60)

    return 0 if (data_ok and pipeline_ok and story_ok) else 1


if __name__ == "__main__":
    sys.exit(main())
