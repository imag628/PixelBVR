# PixelBVR 新雷达（第一版：玩家端）与 RADAR TEST 调试模式

日期：2026-12-29（v0.22 后开发，未发版、未提交）

## 范围

按用户确认的顺序先做玩家端新雷达，并**先只放进调试模式封测**：

- 新雷达核心、光标/锁定、质量升降级、容忍/GHOST、分级 HUD/小地图、Q/X 按键。
- 只在 `DEBUG → RADAR TEST` 场景挂载。
- 正式 Solo / Quickstart / AI VS AI / LAN / 本地 PvP 仍走旧单目标雷达和旧导弹/AI 逻辑，避免没有多目标发射、AI、RWR、网络同步前破坏现有模式。

## 已实现规则

### 等级与锁定质量

- 每个敌方目标独立维护 1/2/3/4 级：
  - 一级＝观测（在搜索锥内）；
  - 二级＝跟踪（质量自动）；
  - 三级＝光标（玩家选择，唯一）；
  - 四级＝锁定（玩家选择，唯一）。
- 覆盖仍使用该机 `Radar.search_range_km` / `search_half_angle_deg`（默认 40 km / ±60°）。
- `Δv = |dot(目标速度 km/h, 本机→目标视线单位向量)|`。静止靶机 Δv=0，无法升级；本调试模式的三架靶机按用户确认以 700 km/h 朝玩家初始点直线巡航，提供真实径向速度。
- `x = clamp((d − 1) / (search_range_km − 1), 0, 1)`；`Δv_req_base = 20 + 280 × x³`。
- 机载雷达没有每发品控 q；`Δv_req = Δv_req_base ÷ 该目标箔条因子`，`MARGIN = Δv − Δv_req`。
- `MARGIN ≥ 0` 连续 2 秒升二级；`MARGIN < 0` 连续 3 秒时二级降回一级，三级/四级直接清除并回一级。
- 离开覆盖后 1 秒容忍：容忍内目标仍是有效目标（按原等级显示），升级/降级计时继续；超过 1 秒变 GHOST。
- 重新进入覆盖（无论是否在 1 秒容忍内）从一级重新累计；如果该目标还有正在淡出的 GHOST，再入时立即移除它的 GHOST。

### 光标与锁定（Q/X）

- Q 在全部二级目标（含当前四级目标）之间按方位顺时针循环；三级光标始终存在一个候选（只要还有二级及以上目标）。
- 无光标时自动选择：优先当前一轮最早成为二级的目标；同一物理帧同时升级时，从机头 0° 起顺时针遇到的第一个。
- 当前光标目标失效（降级/离开/GHOST/击毁）时，从它失效前的最后方位顺时针选下一个；没有候选时允许暂时为空。
- X：
  - 光标不是四级：把它锁为新的唯一四级；旧四级自动降回二级；
  - 光标正停在当前四级上：主动解锁，光标留在该目标，变回三级（若仍是二级资格）。
- 光标移动到别的二级目标不会清除原四级。

### GHOST

- 离开雷达范围超过 1 秒后产生 GHOST，记录进入 GHOST 前的最后有效等级（光标/锁定状态一并记录）。
- GHOST 在最后已知位置保留 5 秒线性淡出；GHOST 不算四级/光标有效目标。
- 质量脱锁、击毁、主动解锁、替换锁定不产生 GHOST；目标击毁/消失时不保留 GHOST。
- 只有最后等级为四级的 GHOST 才显示机型名。

### HUD / 小地图 / 读数

- `radar_marks_world.gd`（世界空间，参考镜头 3.306666667）：
  - 一至三级图标在固定半径（160 参考 px、等半径、不可见弧线）上按相对机头的**真实方位**摆放；搜索半角只定义雷达覆盖扇区，不用于夹取图标方位。进入 1 秒容忍或变成 GHOST 后，图标仍按目标/记忆位置的真实相对方位摆放，离开扇区后持续指向 GHOST 方位，不会卡在扇区虚线的一端；
  - 一级空心圆、二级实心圆、三级向心实心三角（初始尺寸：圆半径 6px、圆线宽 2px、三角外接圆半径 10px，均按参考像素换算成世界单位）；
  - 四级用原有长度/线宽的白线（180 参考 px / 4px）；
  - 光标在四级上时白线穿过三角；
  - 多个图标允许直接重叠；低等级先画、高等级后画、白线最后画；
  - GHOST 用其最后等级符号 + 快照 alpha 绘制。
- `radar_readout_hud.gd`（屏幕空间）：
  - 有四级（或其 GHOST）优先显示四级距离；否则显示当前三级距离；都没有则隐藏；
  - 只有四级（或最后为四级的 GHOST）显示机型名；一级/二级/三级均不显示型号。
- `minimap.gd` 新增分级分支：
  - 一级：白色空心圆（中心线半径 4.5×marker_scale，线宽 2×marker_scale）；
  - 二级：白色实心圆（外半径 5.5×marker_scale）；
  - 四级：原十字符号；
  - 三级在基础符号上下各加一条固定短横：中心 y 固定 ±9×marker_scale、半长 6×marker_scale、线宽 2×marker_scale；圆与十字共用同一位置，不跳动；
  - GHOST 用 alpha 淡出，仍按最后等级/光标状态绘制。
- 旧 `LockHud`、`LockBearing`、`RwrHud` 在 RADAR TEST 中隐藏；旧 `RadarRangeIndicator` 两条范围虚线保留。

### 新雷达箔条因子

- `ChaffField.get_target_chaff_factor(observer_position, target_position)`：
  - 以“观察点指向该目标”的方向为中轴，统计云盘与该方向 ±7.5° 走廊相交的所有云；
  - 不设距离门槛；云盘边缘擦入也算（按云盘对观察点的角半径 `asin(radius/distance)` 展开判定）；
  - 观察点在云盘内时视为覆盖所有方向；
  - 单云满强度 ×0.95，多朵乘算，下限 ×0.75，4 秒寿命内按现有云强度和半径衰减；不分敌我。
- 该因子目前只供新 `RadarSystem` 的机载雷达质量使用；旧导弹的 `get_chaff_factor`（±45°/距离门槛）**本轮未改**，等导弹/数据链阶段统一切换。

### 按键

- `GameSettings.ACTIONS` 新增 `radar_cycle`（默认 Q，label `CYCLE TARGET`）与 `radar_lock`（默认 X，label `LOCK TARGET`），可在 Settings → Key Bindings 改键。
- 改键页 10 行按更紧凑的行距排布（`KEYS_LIST_START_Y=492`、`KEYS_ROW_HEIGHT=66`），BACK 仍在原位置且不重叠。
- PvP P2 的 N/M 绑定、LAN/本地 PvP 同步本轮未接（新雷达尚未进入 PvP）。

## 雷达调试模式（DEBUG → RADAR TEST）

### 入口与操作

- 调试模式开启后在 Debug 页显示两项：`AI VS AI` 与 `RADAR TEST`（下方有 `PLAYER LEFT · 3 CRUISE TARGETS`、`NEW RADAR · Q CYCLE / X LOCK` 说明）。
- 选中 `RADAR TEST` 后，右侧面板标题变为 `PLAYER` 和 `TARGETS x3`：
  - 左栏机型＝玩家机型（人类操控）；
  - 右栏机型＝三架靶机统一机型；
  - 难度栏在测试中不参与靶机行为（靶机无 AI）；`START` 启动。
- Debug 页焦点顺序：`AI VS AI`(0) → `RADAR TEST`(1) → 左机型(2) → 左难度(3) → 右机型(4) → 右难度(5) → `START`(6) → `BACK`(7)。鼠标点击两模式行会选中对应模式；`START` 启动当前选中的模式。
- `RADAR TEST` 不产生 MISSION ACCOMPLISHED 结算；暂停/返回等仍沿用原菜单。

### 场景布置（用户确认）

- 玩家：`(20, 50) km`，朝右（+x），普通手动飞行；起始速度 700 km/h、油门 90%。
- 三架无 AI 靶机（基础 `EnemyFighter` + 克隆的 `EnemyFighter2` / `EnemyFighter3`）：
  - 靶机 1：`(50, 32) km`
  - 靶机 2：`(56, 50) km`
  - 靶机 3：`(46, 68) km`
  - 出生时都朝向玩家初始点，直线固定巡航 700 km/h、油门 90%、无 AI/无操控输入。
  - 通过 `FlightController.straight_cruise_speed_kmh` 测试钩子保持直线 700 km/h；不执行边界死亡/失速/输入，但仍更新位置、尾迹、雷达状态。
- 敌机没有 AI 控制器、没有敌方导弹/机炮开火。玩家攻防/武器管理仍走原 1v1 入口（未接入新雷达发射）。
- 调试视角（`V`）默认索引 0 跟随玩家（左视角），循环：玩家 → 靶机1 → 靶机2 → 靶机3 → 全图 → 玩家；旧 `DebugViewController` 逻辑不变。
- 旧单目标 HUD 隐藏；新雷达 HUD/小地图已挂载；`RadarSystem` 在 `MatchController._setup_radar_test_runtime()` 中挂载。

## 本轮未完成 / 明确保留到后续

- 导弹发射绑定当前四级、每枚导弹按目标绑定与持续数据链、多弹多目标、数据链断链重连规则；
- 全范围近炸（所有飞机包括发射者）与任何飞机可被击毁；
- 多来源 RWR（每敌雷达发现即一个呼吸环、我方被锁四级常亮、白环半角缩为 10°）；当前 RADAR TEST 隐藏旧 `RwrHud`，新 RWR 尚未实装；
- AI 使用新雷达的一/二/四级（多目标 AI 主体未实装）；
- LAN/PvP 新雷达同步、PvP P2 N/M 绑定；
- 新雷达音效；
- 大搜索半角 >90°/180° 时弧图标布局（设计记录中仍待确认）；本版默认 ±60° 使用正常；弧位置使用 wrap 到 ±π 的真实相对方位，不再夹到 ±half_angle（2026-12-29 修正 GHOST 卡虚线边界问题）；
- 图标尺寸（圆 6px、线 2px、三角 10px，小地图圆/短横等）沿用设计记录中的初定值，待预览后可按用户要求微调。

## 验证

- 新增 `tools/radar_smoke_test.gd`，`RADAR SMOKE` 全部通过：
  - 场景：玩家左位手动、三架靶机无 AI/直线 700 km/h/朝向玩家；调试视角默认玩家、4 机 + 地图共 5 个视图；旧 HUD 隐藏；无正式结算；
  - 质量：0.5 秒仍全为一级；2 秒后全部升二级、同帧自动光标取 R2；Q 顺时针循环；X 锁定/移动光标/替换/主动解锁；模型名只随四级显示；
  - 降级：把 R3 转向垂直于视线 3 秒 → 回一级、光标迁移；
  - 1 秒容忍 → GHOST 最后等级/光标标记、读数回退四级 GHOST + 型号、再入取消 GHOST 回一级、5 秒后消失；
  - 新箔条走廊因子：无云 1.0、观察点在云内任意方向 0.95。
- 真实 OpenGL 渲染预览（中文）：
  - `design/radar_test_debug_page_preview.png`（Debug 页入口，选中 RADAR TEST）
  - `design/radar_test_keys_preview.png`（10 项改键页）
  - `design/radar_test_level1_preview.png`（开局 3 个一级空心圆）
  - `design/radar_test_tracked_preview.png`（2 秒后：R2 三级三角、R1/R3 二级实心圆、读数 35.0 KM 无型号）
  - `design/radar_test_locked_preview.png`（锁定 R2：白线穿过三角、读数含 F-35A）
  - `design/radar_test_cursor_away_preview.png`（光标移到 R3，R2 保持四级：白线仍指 R2，读数仍为 R2 距离+型号，小地图十字无短横；R3 实心圆加短横）
- 端到端菜单流程测试：点击 RADAR TEST → START → 切到 `res://scenes/main.tscn`，挂载 `RadarSystem`、`EnemyFighter3`、`DebugViewController` 成功。
- 既有回归全部通过：`ai_smoke_test.gd`（ALL PASS）、`pvp_shared_world_test.gd`（ALL PASS）、`i18n_smoke_test.gd`（ALL PASS）、Godot import/headless 启动无错误。
