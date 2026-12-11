# Wave 2 实施清单（四份架构审计汇总）

> 生成日期：2026-12-10
> 来源：4 份只读缺口审计（修炼 / 经济声望势力 / 结局奇遇关系 / 音频导出性能）
> 用途：Wave 1 合入后，按此清单启动 Wave 2 编码 Agent。每条都满足 docs/20 架构清单。
> 状态：未开始 / 进行中 / 已完成 / 阻塞

---

## 0. 需人类拍板的设计冲突（阻塞项）

| # | 冲突 | 参考 | 建议默认 | 状态 |
|---|---|---|---|---|
| D1 | 币值：`1锭=10两`(docs/01) vs `1金锭=100两`(docs/07) | docs/01, docs/07 | 采用 docs/07：**1金=100两=100,000文**，回改 docs/01 表述 | 阻塞 |
| D2 | 内功命名：代码 8 门(ne_hunyuan/ne_taiji/ne_beiming…) vs docs/06 8 门(混元功/八卦内功/花心诀/红莲诀/那迦诀/太极功/雪山功/北冥神功) | cultivation_system.gd, docs/06 | **以代码现有 id 为准，按门派重贴名**，不新增 id（H4） | 阻塞 |
| D3 | 门派 vs 势力：`data/sects.json` 6 个(天剑宗/青云门/玄冥教/百花谷/金刚寺/天机阁) 与 docs/01 七大门派(八卦门/花间派/红莲教/那迦派/太极门/雪山派/逍遥派) 完全对不上 | sects.json, docs/01 | **保留现有 6 门派作为可加入门派**，另建 `faction_reputation.json` 承载 docs/01 七派+中立势力声望，二者并存不强并 | 阻塞 |

> 这三个决策只影响"怎么实现"，不影响"是否要做"。未拍板前，Wave 2 Agent 先做**不依赖决策**的项（见下方"可先行"）。

---

## 1. Wave 2 顺序（依赖安全，绝不破坏 gate）

### A. 可先行（不依赖 D1/D2/D3）

| # | 任务 | 创建/修改文件 | JSON | 集成 | 风险 |
|---|---|---|---|---|---|
| A1 | **激活修炼系统**（dead code → Node + SystemManager + 存读档） | cultivation_system.gd(改 extends Node + init/start/stop/save/load)、main.gd(注册)、game_state.gd(快照桥接) | — | SystemManager | 低 |
| A2 | **战斗读修炼加成** `get_total_bonuses()` 并入玩家属性 | combat_system.gd、cultivation_system.gd | — | stat 计算 | 中（需平衡测试） |
| A3 | **修炼面板改四页**：内功/轻功/经脉/突破 | cultivation_panel.gd(+子 tab) | — | 读 system | 中 |
| A4 | **每日脉动接入修炼**：天象到期/走火入魔恢复/悟道触发 | game_state.gd(advance/pulse)、combat_system(战后触发) | — | 日 tick | 低 |
| A5 | **随机奇遇引擎**（8 大奇遇+权重） | 新建 random_encounter_system.gd(Node)、event_bus 信号 | 新建 random_encounters.json | 低频 tick → 加权 → 对话 | 低 |
| A6 | **New Game+ 恢复逻辑**（当前只存快照未恢复） | game_state.gd(start_new_game_plus)、ending_panel.gd(按钮) | — | 读快照 | 低 |
| A7 | **任务失败与时限** | quest_system.gd、game_state.gd(quest_status/deadline)、event_bus 信号 | quests.json 增 time_limit/failure_condition(可空) | advance_hours 检查 | 低 |
| A8 | **性能止血**：atmosphere_layer 停每帧重绘 → 脏标记+降频 | atmosphere_layer.gd | — | _process | 中（观感） |
| A9 | **架构债 P0**：4 个 RefCounted 系统转 Node 接入 SystemManager；路径规划迁入 travel_planner | inventory/quest/cultivation/economy/travel_planner、main.gd、game_state.gd | — | SystemManager | 中（逐个 gate） |
| A10 | **战斗→BGM 过渡** + 游戏内音频开关 | combat_system.gd、main_menu/settings、audio_manager.gd | — | AudioManager | 低 |
| A11 | **导出预设修复**（templates + builds + 双击可运行） | export_presets.cfg、.gitignore、构建脚本 | — | Wave 3 | 低-中 |

### B. 依赖人类决策后再做

| # | 任务 | 依赖 | 文件 |
|---|---|---|---|
| B1 | 三币种(文/两/金)+兑换+钱庄 | D1 | currency_system.gd(Node)、currency_config.json、shop/inventory/创角/ending 显示 |
| B2 | 动态供需/季节/事件价格 | D1 | dynamic_market_system.gd、seasonal_market_effects.json、market_events.json |
| B3 | 拍卖行 / 黑市 / 钱庄 | D1 | auction_system.gd、black_market_system.gd、bank_system.gd + 各自 json |
| B4 | 门派/城市声望 7 档 + 名望 + 正邪值规则 | D3 | reputation_system.gd(Node)、faction_reputation.json、shop/dialogue 接入 |
| B5 | 中立势力框架(天机阁/铁血盟/药王谷/龙门客栈) | D3 | neutral_faction_system.gd、neutral_factions.json |
| B6 | 内功/轻功/经脉数据对齐 docs/06（等级上限 9、经脉加成键、开脉成本） | D2 | cultivation_system.gd 常量 |
| B7 | 师徒传承 / 悟道深度 | D2 | cultivation_system.gd、mentorship(NPC) |
| B8 | NPC 八维性格 / 关系网络 / 作息 / 死亡 / 人物弧光 | — (可独立) | npcs.json 扩字段、npc_relation_system.gd、npc_arcs.json、npc_death_events.json |
| B9 | POST_GAME 章节 + 任务不可逆世界后果 | — | story_chapters.json、story_system.gd |

---

## 2. 审计要点备忘（供 Agent 直接引用）

### 修炼
- `cultivation_system.gd` 794 行全是 dead code，未被任何地方实例化。
- 内功/轻功/经脉/突破/走火入魔/悟道逻辑**已写好但零引用**；激活即可用。
- 等级上限应为 9（现 100）；开脉成本应为 `500*(n+1)`；练习成本 `level*200`。
- 无 `skills.json`，技能名在 `GameData` 常量 + `skill_icon_assets.json`。

### 经济/声望/势力
- 单一 `player["money"]`(整数)；无三币种、无拍卖/黑市/钱庄。
- `economy_system.gd` 是 dead code，与 GameState 交易方法重复 → 需合并去重。
- `sect_system.gd`(Node, 已接入) 用 6 个 Godot 专有门派，与 docs/01 七派不符（见 D3）。
- `daode` 无 -100/+100 夹取；仅任务/剧情改，无直接善恶行为入口。
- 天机阁在 `sects.json` 被当作可加入门派，与 docs/01"中立组织"矛盾。

### 结局/奇遇/关系
- 8 结局已定义；NG+ 仅存快照无恢复（→ A6）。
- **随机奇遇引擎零实现**（→ A5）。
- NPC：无 8 维性格、无关系网、无作息、无死亡；只有单串 personality + 单向好感。
- 任务无 FAILED 状态/时限（→ A7）。

### 音频/导出/性能/架构债
- 音频：BGM 4 / SFX 12 / 环境 6（WAV 占位长音轨，体积 17MB）；主菜单有开关，游戏内无。
- 导出：`export_presets.cfg` 存在(3 平台)但无模板、无 `builds/`、`linux/` 引擎目录为空 → 无法双击运行。
- 性能：`atmosphere_layer.gd` **每帧** `queue_redraw()` + 15+ 次绘制（→ A8）。
- 架构债：9 个 RefCounted 系统 dead code(~115KB)；GameState 2757 行；路径规划在 GameState（→ A9）。
- `CaptureTour` 被注册为 autoload（工具脚本，生产环境浪费，建议移除）。

---

## 3. 决策记录

| 时间 | 决策 | 结论 | 依据 |
|---|---|---|---|
| 2026-12-10 | Wave 2 只先做 A 组（不依赖 D1-D3） | 采纳 | 避免阻塞 |
| 2026-12-10 | combat stage 校验必需层由 4 层放宽为仅 backdrop | 采纳（待人类确认） | 运行时 graceful 回退；独立生成 3 层无法对齐反损质量 |
| 2026-12-11 | **D1 币值** | **采纳 docs/07：1金=100两=100,000文**（回改 docs/01 表述） | 人类确认"按建议默认" |
| 2026-12-11 | **D2 内功命名** | **以现有代码 id 为准，按门派重贴名，不新增 id** | 人类确认 |
| 2026-12-11 | **D3 门派/势力** | **保留现有 6 门派为可加入门派；另建 7 派+中立势力声望并存** | 人类确认 |
| 2026-12-11 | Wave1 不提交 | 继续开发，工作区累积 | 人类确认"先不提交，继续开发" |
| — | D1/D2/D3 已定 | 完成 | — |

---

## 5. 进度快照（2026-12-11）

已完成并过全量 gate：
- A1 修炼系统激活（Node+SystemManager+存读档）✅
- A2 战斗读修炼加成 ✅
- A5 随机奇遇引擎（8 奇遇）✅
- A6 NG+ 恢复 ✅
- A7 任务失败/时限（GameState 权威实现）✅
- A8 氛围层降频（UI agent 已做）✅
- B1 NPC 关系网 + 8维性格（54 关系/41 性格/3跳传播）✅
- B4 声望系统基础层（七派/中立/城市，注册+存读档+衰减+任务钩子）✅（商店/对话消费待接）
- B6/B7 修炼数据对齐 docs/06 + 界面五页 ✅（后续可加深师徒/悟道触发）
- B9 POST_GAME + 结局回顾 + NG+ 按钮 ✅

仍待办（未开始/半成品）：
- 声望商店折扣/对话语气 ✅（已接入）
- 三币种兑换+钱庄 ✅；动态市场 ✅（季节/事件）；拍卖/黑市 待做（B3）
- 城市声望随任务/战斗触发；karma 直接善恶行为入口
- NPC 日常作息 / 死亡剧情 / 人物弧光（P2）
- Wave2 经济动态市场（P2）
- 导出：presets 就绪但**缺导出模板**（需下载 ~1GB，离线不可得）→ 记录受阻，替代验证=headless+flow 通过；3 人试玩待做
- 架构债 A9：RefCounted 系统统一接入 SystemManager、GameState 拆解、路径规划迁 travel_planner

## 6. 进度快照（2026-12-11 第二轮）
- M1 ✅：声望消费闭环 + 三币种/钱庄 + 动态市场
- M2 ⚠️：6 个无状态路径助手已迁入 TravelPlanner（零行为变化）；A*/时辰/路费/风险全量迁移待"黄金对比"完成后进行（审计判定为行为变更，须严格验证）
- M3 ⚠️ 受阻：缺导出模板（离线不可得），已记录 + 替代验证(headless/flow PASS)
- M4 大部分：内容扩充 + 地图物理 + NPC生命系统(作息/弧光/死亡, 已逝对话态)；作息站位联动待接

## 7. 本轮收尾状态（2026-12-11）
- 已完成并提交：M1(声望消费/三币种/钱庄/动态市场)、M4 内容与地图物理大幅补全、NPC生命系统(作息/弧光/死亡+已逝对话)、安全路径去重。
- 受限于安全/环境、需人工决策后继续：
  - M2 全量：A*/时辰/路费/风险的逐字迁移（须 scene 型"黄金对比"验等价，且审计标注为行为变更，禁止盲automate）
  - M4 残留：NPC 作息 → local_area_map 站位联动（5791 行，需谨慎改与目视验证）
  - M3：缺导出模板（离线不可得），presets 就绪
- verify：`python3 tools/gate.py` PASS（2 警告：代码审查27/0fatal、退出泄漏）
