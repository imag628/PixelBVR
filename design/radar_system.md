# PixelBVR 新雷达与 RADAR TEST 调试模式（玩家端 + 导弹数据链 + 多来源 RWR + Classic/Quickstart 正式接入）

日期：2026-12-29起（v0.23 后开发）。**2026-12-31更新：正式 Classic 1v1（Quickstart / Solo 1v1）已默认转正 Debug NEW CLASSIC 的新玩家雷达 + 新 AI 雷达路径；LAN、本地 PvP、RADAR TEST、AI VS AI仍走各自旧路径；旧逻辑可由测试显式回退。**

## 范围

按用户确认的顺序先做玩家端新雷达，先放进调试模式封测，再接入正式单机：

- 新雷达核心、光标/锁定、质量升降级、容忍/GHOST、分级 HUD/小地图、Q/X 按键。
- Classic / Quickstart 正式单机：**玩家侧**挂载新 RadarSystem、玩家导弹绑定/数据链、新 HUD/小地图与触摸雷达键（`MatchController._setup_formal_new_player_radar_runtime()`，见下文）。
- `DEBUG → RADAR TEST`：保留三靶机、玩家新雷达、玩家导弹数据链与多来源 RWR。
- AI VS AI / LAN / 本地 PvP 仍走旧单目标雷达和旧导弹/AI 逻辑（AI 新雷达、网络同步与 P2 N/M 尚未完成）；多来源 RWR 仅在 RADAR TEST 生效，正式单机暂留旧 `RwrHud`。

## 已实现规则

### 等级与锁定质量

- 每个敌方目标独立维护 1/2/3/4 级：
  - 一级＝观测（在搜索锥内）；
  - 二级＝跟踪（质量自动）；
  - 三级＝光标（玩家选择，唯一）；
  - 四级＝锁定（玩家选择，唯一）。
- 覆盖仍使用该机 `Radar.search_range_km` / `search_half_angle_deg`（官方 F-35A 当前 **50 km / ±60°**；代码回退默认 50 km / ±60°，玩家本地可编辑副本保持 40 km）。
- `Δv = |dot(目标速度 km/h, 本机→目标视线单位向量)|`。静止靶机 Δv=0，无法升级；本调试模式的三架靶机按用户确认以 700 km/h 朝玩家初始点直线巡航，提供真实径向速度。
- `x = clamp((d − 1) / (search_range_km − 1), 0, 1)`；`Δv_req_base = 20 + 280 × x³`。
- 机载雷达没有每发品控 q；跟踪质量替代性地受目标 `rcs` 影响（无量纲 0.05–5，默认1）：`Δv_req = Δv_req_base ÷ (目标 rcs × 该目标箔条因子)`，`MARGIN = Δv − Δv_req`。`rcs` 越高越容易升级到跟踪/锁定，越低越难；它不改变 `search_range_km`、半角或一级发现名册。旧 LAN/PvP 雷达没有 Δv 门限，不套用。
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
  - 一级空心圆、二级实心圆、三级向心**空心等边三角**（2026-12-29 用户反馈后调整：圆半径 6px、圆线宽 2px；三角外接圆半径 12px、描边 2.5px，均按参考像素换算成世界单位；保持顶点朝本机，白线可穿过空心中心）；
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
- 该因子供新 `RadarSystem` 的机载雷达质量与新雷达导弹的主动追踪质量使用；新雷达导弹在 `ACTIVE_TRACK` 质量判定时按“导弹位置 → 绑定目标位置”调用 `get_target_chaff_factor`。正式模式的旧导弹（旧 `TargetTracker`）仍保留旧 `get_chaff_factor`（±45°/距离门槛），等正式模式统一切换新雷达时再改。

### 导弹与数据链（2026-12-29 接入，RADAR TEST）

- `MissileManager` 只在 RADAR TEST 通过 `use_new_radar(RadarSystem)` 切换为多目标发射；正式 Classic / Quickstart / AI VS AI / LAN / PvP 仍走旧 `TargetTracker`。
- **发射绑定**：按下 FIRE 时取 `RadarSystem.get_fourth_target()` 作为该导弹的绑定目标，初始 `DATALINK`；每枚导弹独立保存目标、品控 q、数据链状态，不共享“当前锁定”。
- **无四级发射**：目标为空，初始 `STRAIGHT_SEARCH`，沿发射航向直飞；自身主动雷达在 ±15° / 12 km 内从全部存活目标中首次捕获任意一架，绑定它并转入 `ACTIVE_TRACK`。一旦捕获，不再换目标。
- **持续数据链**：导弹的绑定目标只要仍是该载机雷达的存活跟踪目标（≥2 级，含 1 秒出离容忍）就持续接收其估计；覆盖内用实时位置/速度，容忍期用最后实测状态恒速外推。切换当前四级（旧四级降为二级）或移动光标不会切断旧导弹对其仍被跟踪目标的数据链。
- **多弹多目标**：可以锁 R2→发射→改锁 R3→发射；两枚导弹分别绑定 R2/R3 并同时保持各自的数据链。多发可绑定同一目标（按当前四级重复发射），每发的断链/质量独立。
- **断链规则**：绑定目标降到 1 级、离开覆盖超过 1 秒成为 GHOST、或死亡时数据链断开；若目标当时在导弹自身 ±45° / 12 km 内则转 `ACTIVE_TRACK`，否则转 `INERTIAL_SEARCH`（仍可 ±15° 首次搜索）。沿用旧导弹的单向规则：**离开数据链后永不重新接回载机数据链**；即使目标重新被载机跟踪，也只能靠自身主动雷达首次捕获或继续惯导。
- **主动追踪**：进入自身 ±45° / 12 km 后由自身雷达接管并绑定该目标；之后按旧导弹的几何出界 1 秒容忍、质量低 3 秒脱锁和自毁规则，脱锁后进入不可复锁的惯导（`INERTIAL_NO_SEARCH`）。绑定目标死亡也不消失，按最后状态转惯导直至自毁。
- **命中与击毁**：当前近炸仍只对这块导弹的绑定目标判定（`take_hit()`，一击击毁）；RADAR TEST 的克隆敌机继承 `FlightController`，可被击毁。全范围近炸（包括发射者/非绑定飞机）仍留到后续。

### 多来源 RWR（2026-12-29 接入，RADAR TEST）

- 新脚本 `radar_rwr_hud.gd` 替代 RADAR TEST 中隐藏的旧 `RwrHud`（旧 `RwrHud` 仍隐藏且不驱动旧白环音效）。`MatchController` 为三架靶机各挂一个 `RadarSystem` 作为**敌方测试雷达源**（`accept_input=false`、`player_path` 指向对应靶机、只追踪玩家、`auto_lock_when_tracked=true`）：目标连续被跟踪 2 秒成为二级后，测试雷达源自动把它锁成四级（这是 RADAR TEST 的临时测试驱动，后续多敌人 AI 会用真正的选锁逻辑替换；玩家侧 `RadarSystem` 该开关为 false）。
- **每个敌方雷达源独立判定**：只要该敌方雷达当前有玩家的存活、非 GHOST 快照（≥1 级，含 1 秒出离容忍），就为它画一个白环；多个白环同时显示、可互相重叠，不做优先级合并。每个环以玩家为圆心、指向对应敌方雷达的真实世界方位；采用全向显示。**2026-12-29 已删除飞机的 `rwr.enemy_tracking_warning_half_angle_deg` 参数，旧 `RwrHud` 与新多来源 RWR 统一全向**。
- **白环半角 10°**（旧为 20°）；半径、厚度、点距/点大小沿用旧 RWR 的世界参考值（Android 仍整体 ×2）。
- **呼吸/常亮**：普通白环整体透明在 25%–100% 间呼吸，周期 1 秒；若某敌方雷达已把玩家锁为**四级**，对应这个来源的白环**常亮（保持最亮）**，其余仍呼吸。存在呼吸环时推进全局呼吸计时；没有呼吸环时计时清零。全部白环消失后不绘制；回到覆盖重新从一级（呼吸）开始。
- **红色来袭主动雷达导弹告警不变**：沿用旧 `RwrHud` 的楔形几何（内缘 200/外缘 248、2px 横线、间距 5、半角 ±1.25°）、常亮、与白环的叠放顺序（红先画、白后画），仍从 `EnemyMissileManager.get_active_radar_threats()` 取威胁。白环告警音已在 2026-12-31 恢复，见文末。

### 正式模式接入（2026-12-29，Classic / Quickstart 玩家端）

- `MatchController` 在正式 Classic / Quickstart 单机开局挂载玩家新雷达：目标为本局敌机（通常 1 架）；隐藏旧 `LockHud` / `LockBearing`；挂载 `RadarMarksWorld`、`RadarReadoutHud`；分级小地图 `set_graded_radar`；玩家 `MissileManager.use_new_radar`（四级绑定 + 数据链）。`RadarReadoutHud` 在玩家死亡后不再绘制；`DeathMenu` 的根 HUD 与立即隐藏世界标记名单加入 `RadarReadoutHud` / `RadarMarksWorld`。
- Touch Mode ON 时正式 Classic 也显示 FIRE 左侧上下排列的“切 / 锁”（CYCLE / LOCK）按钮（`_radar_buttons_enabled()` 改为存在可接收输入的玩家 `RadarSystem` 即可，不再限定 RADAR TEST）。
- **AI 使用新雷达（2026-12-29）**：`EnemyAI.setup()` 为每个 AI 创建 `AIRadarSystem_<飞机名>`（`accept_input=false`，目标为世界内其它飞机，当前正式对局 1v1 即一个主目标），并调用 `EnemyMissileManager.use_new_radar` / `MissileManager.use_new_radar`。AI 只使用一/二/四级：目标连续跟踪 2 秒为二级后，AI 通过 `RadarSystem.ai_lock_target()` 直接锁四级（无光标）；`_own_lock` 来自 AI 新雷达四级目标，导弹由 AI 传入目标并绑定新雷达数据链。AI 的 `_white_warning` 改为扫描其它 `RadarSystem` 的四级目标是否为自己（全向）；AI 的机炮/防御/发射节奏沿用既有逻辑，旧 `FlightController.radar_locked` 不再驱动 AI 锁定判定。AI VS AI 双方 AI 各自使用自己的新雷达（玩家侧 UI 雷达仍不挂在 AI VS AI，由 AI 自有雷达驱动）。
- **正式单机多来源 RWR**：正式 Classic/Quickstart 隐藏旧 `RwrHud`，新 `RadarRwrHud` 的敌方来源改为敌方 AI 的 AI 雷达（同步呼吸/四级常亮/10° 半角/红弹告警不变）；`EnemyMissileReadout`、`TargetTracker` 仍保留供旧/调试兼容。玩家新雷达四级锁定不再改写旧 `player.radar_locked`。
- **全范围近炸（2026-12-29）**：`missile.gd` 不再只检查绑定目标，每物理帧对本机所在 World 的所有存活飞机（含非绑定飞机、友军与发射者）做线段-近炸半径检测；命中时同帧对所有范围内飞机调用 `take_hit()` 并立即 `_finish(true)`。发射者需先飞出自身近炸半径后才“武装”，避免从载机位置出膛当帧自爆；武装后折返重新进入半径同样会炸毁发射者。旧 `proximity_fuse_enabled=false` 时按直接接触判定。
- **暂未切换**：LAN 与本地 PvP（需网络同步与 P2 N/M 绑定，第 4 点）继续旧雷达；多目标 AI 主体（>1 个敌方目标的逐目标档案/分配/多目标侧飞/格斗与防御归属）仍未实装，当前 AI 新雷达以主目标 1v1 运行。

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
- 敌机没有 AI 控制器、没有敌方导弹/机炮开火。玩家的导弹发射已接入新雷达（`MissileManager.use_new_radar`）；玩家机炮仍走原入口，敌方的导弹/机炮攻防尚未接入。
- 调试视角（`V`）默认索引 0 跟随玩家（左视角），循环：玩家 → 靶机1 → 靶机2 → 靶机3 → 全图 → 玩家；旧 `DebugViewController` 逻辑不变。
- 旧单目标 HUD 隐藏；新雷达 HUD/小地图已挂载；`RadarSystem` 在 `MatchController._setup_radar_test_runtime()` 中挂载。

## 本轮未完成 / 明确保留到后续

- 多目标 AI 主体（>1 敌机：逐目标档案、每目标弹效分配、多目标侧飞/格斗/防御归属仍待；当前 Solo/AI VS AI 的 1v1 AI 新雷达一二四级、锁定、导弹绑定已接入）；
- LAN/PvP 新雷达同步、PvP P2 N/M 绑定；
- 新雷达其它音效（白环告警音已恢复；其余待后续）；
- 大搜索半角布局已确认采用 **A 方案（真实相对方位、全向）**：1–3 级图标始终放在以本机为圆心、半径 160 参考像素的 360° 不可见圆上，`marker_radial` 用 wrap 到 ±π 的真实相对方位；>90° 目标可显示在侧后方，180° 自然成整圈；不压回前向弧、不额外画弧线；范围虚线保持现状（180° 两条边界射线在正后方重合，不做边界圆）；
- 图标尺寸（圆 6px、线 2px；三级空心三角外接圆半径 12px、描边 2.5px；小地图圆/短横等）已按用户反馈微调；三级三角经历 10px 实心 → 18px 空心 → 15px 空心 → 12px 空心的调整，当前为 2026-12-29 最终值。

## 验证

- 新增 `tools/radar_smoke_test.gd`，`RADAR SMOKE` 全部通过：
  - 场景：玩家左位手动、三架靶机无 AI/直线 700 km/h/朝向玩家；调试视角默认玩家、4 机 + 地图共 5 个视图；旧 HUD 隐藏；无正式结算；
  - 质量：0.5 秒仍全为一级；2 秒后全部升二级、同帧自动光标取 R2；Q 顺时针循环；X 锁定/移动光标/替换/主动解锁；模型名只随四级显示；
  - 降级：把 R3 转向垂直于视线 3 秒 → 回一级、光标迁移；
  - 1 秒容忍 → GHOST 最后等级/光标标记、读数回退四级 GHOST + 型号、再入取消 GHOST 回一级、5 秒后消失；
  - 新箔条走廊因子：无云 1.0、观察点在云内任意方向 0.95。
- 新增 `tools/radar_missile_test.gd`，`RADAR_MISSILE RESULT ALL PASS`：
  - 锁定 R2 发射绑定 R2 且 `DATALINK`；改锁 R3 后 R2 仍被跟踪、第一枚导弹保持对 R2 的数据链；第二枚绑定 R3；两弹两目标同时在飞；
  - 掉头 `>1 s` 后绑定目标变 GHOST，两弹分别转入 `INERTIAL_SEARCH`；回到覆盖并重新跟踪后数据链能力恢复，但两弹都不重新进入 `DATALINK`；
  - 无四级发射进入 `STRAIGHT_SEARCH` 且无绑定目标；目标进入自身 ±15° / 12 km 后自主捕获并转 `ACTIVE_TRACK`；
- 真实发射命中：导弹从数据链进入自身 `ACTIVE_TRACK`，通过近炸击毁绑定的 R2，随后从管理器移除。
- 新增 `tools/radar_rwr_test.gd`，`RADAR_RWR RESULT ALL PASS`：
  - RADAR TEST 挂载新 `RadarRwrHud`、旧 `RwrHud` 保持隐藏；白环半角 10°；3 个敌方测试雷达各产生一个独立白环且指向各自真实方位；初期全部呼吸且亮度随时间变化；新 RWR 已恢复旧呼吸峰值告警音并接回 BattleAudio；
  - 玩家转向背向时 3 环仍在（全向）；2 秒跟踪后三架测试雷达各自自动锁四级，对应三环全部常亮且无呼吸调制；
  - 飞出全部敌方雷达覆盖：1 秒容忍内 3 环保留，超过 1 秒全部消失（GHOST 不算发现）；回到覆盖后重新出现 3 个一级呼吸环。
- 新增 `tools/formal_radar_test.gd`，`FORMAL_RADAR RESULT ALL PASS`（Classic 正式单机场景，不是 RADAR TEST）：
  - 自动挂载玩家 `RadarSystem`、新标记/读数、分级小地图与 `MissileManager` 新雷达绑定；旧 `LockHud`/`LockBearing` 隐藏并停止处理；旧 `RwrHud` 与 `TargetTracker` 仍在（物理处理）；敌方 AI 控制器仍挂载；
  - Touch Mode ON 时正式 Classic 出现 `radar_cycle`/`radar_lock` 方块键；触摸 LOCK 可锁定/再解锁；单目标 8 km 场景 2 秒后成为三级光标，Q 不改变唯一目标，X 锁为唯一四级；
  - 发射导弹绑定四级目标并拿到新 `RadarSystem` 数据链；`AI VS AI` 场景不挂新雷达且保留旧 `LockHud`（明确待第 3 点）。
- 真实 OpenGL 渲染预览（中文）：
  - `design/radar_test_debug_page_preview.png`（Debug 页入口，选中 RADAR TEST）
  - `design/radar_test_keys_preview.png`（10 项改键页）
  - `design/radar_test_level1_preview.png`（开局 3 个一级空心圆）
- `design/radar_test_tracked_preview.png`（2 秒后：R2 三级大号空心三角、R1/R3 二级实心圆、读数 35.0 KM 无型号）
  - `design/radar_test_locked_preview.png`（锁定 R2：白线穿过三角、读数含 F-35A）
  - `design/radar_test_cursor_away_preview.png`（光标移到 R3，R2 保持四级：白线仍指 R2，读数仍为 R2 距离+型号，小地图十字无短横；R3 实心圆加短横）
- 预览 `design/radar_missile_datalink_preview.png`（锁定 R2 发射、改锁 R3 发射：两枚导弹同时保持各自 DATALINK，弹药 4/6）。
- RWR 预览 `design/radar_rwr_multi_breathing_preview.png`（初始 3 个敌方雷达各自呼吸白环）与 `design/radar_rwr_mixed_preview.png`（中间 1 个四级常亮环 + 上下 2 个呼吸环）。
- 正式 Classic 预览 `design/formal_radar_classic_preview.png`（玩家新雷达四级锁定、读数与分级小地图；旧锁定 HUD 已隐藏）。
- `tools/missile_fuse_test.gd`：`MISSILE_FUSE RESULT ALL PASS`（绑定目标+非绑定目标同帧击毁、范围外存活、出膛不瞬爆、清空半径后折返可炸毁发射者、正常 `MissileManager` 发射 0.5s 不自杀）。
- `tools/ai_new_radar_test.gd`：`AI_NEW_RADAR RESULT ALL PASS`（AI 自有 `AIRadarSystem_EnemyFighter` 入树、不接受输入、`EnemyMissileManager` 接新雷达、2s 后 AI 四级锁定玩家、进入 MISSILE_ATTACK、AI 导弹 `_tracker`=AI 雷达且 `_target`=玩家、DATALINK、玩家新雷达锁 AI 后 AI 白色告警由新雷达驱动）。
- `tools/radar_large_angle_test.gd`：`RADAR_LARGE RESULT ALL PASS`（180° 搜索半角下正后方目标快照 bearing=±180°，标记使用真实相对方位且在飞机后方，跟踪正常）。
- 端到端菜单流程测试：点击 RADAR TEST → START → 切到 `res://scenes/main.tscn`，挂载 `RadarSystem`、`EnemyFighter3`、`DebugViewController` 成功。
- 既有回归全部通过：`ai_smoke_test.gd`（ALL PASS）、`pvp_shared_world_test.gd`（ALL PASS）、`i18n_smoke_test.gd`（ALL PASS）、Godot import/headless 启动无错误。


### AI 控距脱锁修复（2026-12-29）

- 控距阶段优先于无跟踪目标分支：_own_lock=false 时仍按 info / GHOST / 最后已知位置背向拉开，距离到 pref_high_km - 0.02 才清除；转向中目标出雷达锥脱锁不再直接切回 SEARCH。_engaged_once 在首次四级锁定后保持 MISSILE_ATTACK；回头重新捕获并再次四级锁定。	ools/ai_distance_keep_test.gd 全通过。


### 多目标 AI 第一步（2026-12-29）

- 已完成：AI 雷达全目标快照名册；焦点选择=最近的二级及以上目标，否则最近的一级及以上观测；焦点切换重置单目标战斗状态，曾达二级的目标记住 aircraft_id；每枚己方导弹按自己的 _target 绑定目标评估接近有效性，_effective_missile_count_for(target) 按目标计数；当前目标的发射/控距使用其独立有效弹数（仍沿用 2 枚阈值）。	ools/ai_multi_target_test.gd 全通过。
- 待后续：每目标 1 枚上限；多目标侧飞（最少覆盖扇形、距离最长前缀、5°间隔、平分线≤90°）；多敌格斗同场/每敌一次一枚/最小提前量夹角；防御告警按当时最近已知敌机/GHOST 归属；换锁滞回/刷新/平局；最后消失目标搜索与提示；多目标 IFF/友军。


### 多目标侧飞 + 最多 4 个目标（2026-12-29）

- 常量 SIDE_FLY_TARGET_LIMIT=4：只取 active 非 GHOST、level>=2、距 AI 最近的 4 个目标。compute_side_fly_plan(snapshots, half_angle_deg)：按距离前缀逐个加入求最小覆盖圆弧，加入后 W/2+5° > 搜索半角即停（不跳过较近放不下的目标）；侧飞偏移 min(半角-5°-W/2, 90°)；左右侧沿用 _side_sign 保持。_tick_attack 侧飞用该计划，失败回退单目标。	ools/ai_side_fly_plan_test.gd 全通过。


### 经典模式回滚 & Debug → NEW CLASSIC 实验入口（2026-12-29）

- 默认正式 Classic/Quickstart 恢复旧雷达+旧 AI；新玩家雷达/AI 新雷达/新 RWR/新导弹绑定只在 GameConfig.new_mechanics_classic_mode=true 时启用（Debug 页 NEW CLASSIC 实验模式）。EnemyAI._use_new_ai 控制旧/新分支；classic_rollback_test.gd 验证。


### 每目标 1 枚有效弹（2026-12-29）

- 实验模式 effective_goal=1（旧 Classic 仍 2）：对当前绑定目标有效弹达到 1 即不再补射；达标后在 pref_low 内进入控距，距离足够进入多目标侧飞。	ools/ai_new_radar_test、i_distance_keep_test、i_multi_target_test、i_side_fly_plan_test、i_smoke_test、ormal_radar_test、classic_rollback_test 全通过。


### 多敌格斗与防御归属（2026-12-29）

- 多敌格斗：≤3km 选提前量夹角最小；每敌各1枚格斗弹，重入视距重置额度；额度用完转机炮；丢失视距30s且导弹不紧张退出格斗。防御：告警亮起时最近已知敌机/GHOST 来源，按记忆机型计算该告警逃逸标准；未知→三九。待换锁滞回/搜索提示/IFF。

### 2026-12-31：正式 Classic 1v1 默认转正新雷达/新AI

- `GameConfig.new_mechanics_classic_mode`默认改为true；Quickstart与Solo→1V1→START均保持true。`MatchController`正式挂玩家新`RadarSystem`、`RadarMarksWorld`、`RadarReadoutHud`、`RadarRwrHud`并隐藏旧`LockHud`/`LockBearing`/`RwrHud`；玩家`MissileManager`绑定新雷达；`EnemyFighter`的AI也走新AI自建`AIRadarSystem_EnemyFighter`、多目标与数据链路径。
- `LAN`、本地PvP、`RADAR TEST`、`AI VS AI`显式清false或保持无新机制；`five_v_five_mode`仍走独立5v5控制器（创建时也清false，但5v5单位单独启用新AI/雷达）。默认AI VS AI（含命令行）不会误用新Classic分支：`MatchController._enter_tree`对AI VS AI/RADAR TEST/LAN/PvP通用清false。
- 旧单目标路径保留为`new_mechanics_classic_mode=false`回退，`classic_rollback_test.gd`继续覆盖；新增`tools/classic_new_radar_test.gd`通过Quickstart和Solo两条真实菜单路径验证默认已挂新雷达/新AI、旧锁HUD隐藏、导弹管理器绑定新雷达且无5v5对象。

### 2026-12-31：新多来源 RWR 白环告警音恢复

- `RadarRwrHud` 新增旧信号 `lock_tone_peak`，并用独立于视觉呼吸的告警计时器驱动：任意白环存在（无论呼吸环还是一直常亮的四级环）时，按旧 `RwrHud` 节奏——激活后 0.5s 第一声，之后每 1.0s 一声——发出该信号；所有白环消失立即复位，重新出现重新从 0.5s 开始。全为常亮环时视觉呼吸计时为 0，告警脉冲仍继续。
- `BattleAudio.attach_rwr_audio_source(rwr)` 把新 RWR 接到旧 `_on_lock_tone_peak()`，复用同一 `radar_lock_warning.wav`、双声部池与 `lock_warning_volume_db = -5.915 dB`（不新建或改写音效）。`MatchController._mount_new_radar_visuals()`（RADAR TEST、Classic/Quickstart）与 `SquadBattleController` 的玩家 RWR（5v5）在创建后调用；旧 `RwrHud` 仍连接到原路径，但新雷达模式下旧 RWR 隐藏且 `set_process(false)`，不会重复触发。
- 新增 `tools/rwr_audio_test.gd`（`RWR_AUDIO RESULT ALL PASS`）：新 RWR 信号存在、BattleAudio 已连接、使用旧双声部池与 −5.915 dB；白环存在产生第一声并持续周期性触发；三环全成为四级常亮后仍继续；飞离覆盖全部白环消失后 75 帧内不再有新脉冲。`radar_rwr_test` 的原“新 RWR 未接旧音效”断言改为“已接旧音效”；`classic_new_radar_test`、`five_v_five_test` 增加音频挂接断言。

### 2026-12-31：新多来源 RWR 红色导弹告警音恢复

- `RadarRwrHud.get_active_missile_warnings()` / `has_active_missile_warning()` 成为红色楔形绘制与音频的共同判定：玩家存活、任一敌方导弹管理器（5v5 的多个红色管理器，或 RADAR TEST / Classic 的旧 `EnemyMissileManager`）报告活跃主动雷达威胁且方位非零；无红楔形时不发声。
- `BattleAudio.attach_rwr_audio_source()` 把新 RWR 加入 `_rwr_audio_sources`；`BattleAudio._process()` 每帧询问它们的 `has_active_missile_warning()`。任意一个新的红告警为真时，沿用原有唯一 `_missile_warning_player`（`missile_warning_loop.wav`，−4.172 dB，`LOOP_FORWARD`）；最后一个红威胁消失后立即停止。旧 `EnemyMissileManager` 轮询在未挂新 RWR（LAN、PvP、旧单目标路径）继续作为回退；旧 `RwrHud` 的旧音路未改，新雷达模式下旧 HUD 隐藏且停止处理，所以不会叠放两个循环。
- 新增 `tools/missile_warning_audio_test.gd`（`MISSILE_AUDIO RESULT ALL PASS`）：5v5 中旧 `EnemyMissileManager` 为空、仅两个不同红色管理器各有一个主动雷达威胁时，新 RWR 同时识别两条红告警；唯一旧循环从静音变播放；移除一个后仍播放；移除最后一条后 RWR 清空红告警并立即停止。测试假威胁带 `alive=true`，不影响 AI 传感器。全量回归 39/39 通过。

### 2026-12-31：RCS 跟踪质量 q（简化方案）

- 用户确认不做四次方根探测距离，只让目标 `rcs` 直接影响新多目标雷达的跟踪质量。飞机配置新增顶层无量纲 `rcs`（0.05–5.0，默认1.0；官方 F-35A/Su-35S 均1.0保持现状）。
- `required_dv = required_base / (rcs × 箔条因子)`；搜索距离/半角/一级发现、升降级计时、GHOST 不变。高 RCS 更易升为跟踪/锁定；低 RCS 门限更高更难跟踪。旧 LAN/PvP 雷达无 Δv 门限，不套用。
- `RadarSystem` 的 entry/快照增加 `rcs_quality`；FlightController 从飞机配置加载 rcs 并夹取。ConfigEditor 新增 `rcs`（0.05–5.0）及中英说明。
- 验证：`tools/rcs_tracking_test.gd` → `RCS RESULT ALL PASS`（配置/编辑器/加载、0.5 令基础门槛×2、2.0 令×0.5、检测名册不变、0/100 被夹到0.05/5.0）；全量回归42/42。预览图：`design/rcs_tracking_preview.png`。
