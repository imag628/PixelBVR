# PixelBVR 机制总览（转型设计参考）

日期：**2027-01-01**  
状态：**PixelBVR 暂停开发；本文件整理当前工作区已实现的机制，供新超视距空战项目复用与取舍。**  
基准：以 `official/aircraft.json`、`official/missiles.json` 与当前脚本为准。`config/` 和 `builds/windows/config/` 是玩家可编辑副本，部分旧值不等于官方基准。

当前工作区是在 v0.30 发布后继续开发的未打包状态，包含 RCS 跟踪质量、5v5 界面/难度调整、碰撞播报、Target Destroyed、LAN 客端预测等后续改动。已发布 v0.30 安装包不全部等于本文件。

---

## 1. 世界与基本约定

- 地图 **100 × 100 km**；`100 世界像素 = 1 km`，所以地图为 `10000 × 10000 px`，中心 `(5000, 5000)`。
- 物理更新 60Hz；单位按点质量处理。
- 无地形、无云层遮挡、无飞机间碰撞伤害、无风/天气模型；飞机只有朝向、速度、油门、过载状态与位置。
- 飞机不侧滑：速度矢量永远沿机头方向；位置按 `Vector2.UP.rotated(rotation) * speed_world_px_s * delta` 前进。
- 飞机间及导弹命中统一用点/近炸判定；飞机不是按像素精灵外形命中。
- 一局内无重生。单局同一时间不会更换机型；REMATCH 会重新载入场景。

---

## 2. 飞行动力学

实现：`scripts/flight_controller.gd`，参数来自飞机 JSON 的 `flight` / `loadout`。

### 2.1 控制量

- `throttle_percent`：0–100% 干油门。
- `afterburner`：独立加力档；只有油门已在 100% 且重新按“油门加”才进入；按“油门减”先退回 100% 干油门，再继续下降。
- 油门变化率全局 **100%/秒**。
- `steer`：−1…+1 的转向输入，以 `steer_rate_per_s` 追目标输入：F-35A **2.0/s**，Su-35S **2.4/s**。满舵 −1↔+1 约 F-35A 1s、Su-35S 约0.83s。
- 键盘转向为左/右目标 ±1，松开回 0；触屏为朝触点方向的连续目标，`touch_heading_deadband_deg=0.5°`、满舵误差 `touch_full_turn_error_deg`，由 `TouchControls` 提供。
- AI 通过 `set_ai_control(steer, throttle_target, afterburner_requested)` 注入，和玩家共用同一飞行积分器。

### 2.2 转弯与过载

可用过载：

```text
升力限制 = max_g × clamp(speed / lift_corner_speed, 0, 1)²
深失速再乘 = clamp(speed / deep_stall_speed, 0, 1)^4
可用过载 = min(max_g, 升力限制 × 深失速倍率)
```

- 实际转弯率：

```text
turn_rate = min(low_speed_turn_rate_cap, G_available × g / speed_mps)
current_g = |steer| × turn_rate × speed_mps / g
rotation += steer × turn_rate × delta
```

- `current_g` 随转向输入成比例，不是瞬间满 G；F-35A/Su-35S 的 G 能力分别为 **9G / 11G**，低速转向角速度上限 **30°/s / 38°/s**，升力角点 **606.8 / 450 km/h**。
- 飞机没有独立的滚转/迎角/侧滑；转向输入直接改变机头方向，再以机头方向移动。

### 2.3 速度、推力与阻力

```text
空挂加力参考阻力：W(v)=1（v≤1250km/h），否则 1+wave_drag_coeff×((v/1250)²-1)
拖曳系数 = empty_ab_acceleration_kmh_s / (ab_top² × W(ab_top))
干推加速度(空挂) = 拖曳系数 × dry_top² × W(dry_top) × throttle/100
```

- 加力推力加速度取 `empty_ab_acceleration_kmh_s`；非加力时取上述干推加速度。
- 质量倍率 `1 + full_load_mass_increase × 当前导弹数 / 最大导弹数`；导弹越满，质量、基础阻力和转弯阻力都越高。
- 载重阻力倍率按“满挂加力极速”反推并随导弹数量线性缩放。
- 转弯附加阻力倍率 = `1 + full_turn_extra_drag × (|current_g|/max_g)²`；实际速度积分：

```text
dv/dt = (thrust_acceleration - drag_acceleration) / mass_ratio
drag_acceleration = drag_coeff × speed² × W(speed) × load_drag_factor × turn_drag_factor
```

- 波阻从 **1250 km/h** 开始；F-35A `wave_drag_coeff=0.25`，Su-35S `0.35`。
- 没有单独的最高速度硬夹；`dry_top`、`ab_top`、`full_load_ab_top` 是通过推力/阻力标定的稳态极速。
- 每架最多 1 个“满加力”档；无导弹时会比满挂更轻、更快。

### 2.4 失速与边界

- **深失速**：速度低于 `deep_stall_speed_kmh` 进入；过度失速升力再乘 `(v/deep_stall)^4`；深度失速倒计时 **5 秒**，归零直接击毁。恢复到 `deep_stall_speed + 10 km/h` 连续 **0.3 秒**解除。F-35A 阈值 **280 km/h**，Su-35S **230 km/h**。
- **边界危险带**：地图四边各 **4 km** 内；进入后倒计时 **5 秒**，离开立即重置回5秒；倒计时归零击毁。
- 深失速/边界死亡当前 `destroy_aircraft()` 不给击杀者；5v5 中入 `crashed` 播报队列。
- 深失速有仅视觉的机身抖动（±3°、16Hz）；不改变真实朝向。

### 2.5 血量与伤害

- HP 来自 `defense.hit_points`；只对**机炮命中**累计扣减，整局不回血。F-35A **100**，Su-35S **140**。
- 单发机炮按攻击机 `cannon.damage_per_hit` 扣血：F-35A **15**，Su-35S **25**。所需命中数：

| 目标 | F-35A 机炮15 | Su-35S 机炮25 |
|---|---:|---:|
| F-35A（100血） | 7发 | 4发 |
| Su-35S（140血） | 10发 | 6发 |

- **导弹只要近炸/命中即直接击毁**，不经过 HP 扣减；`take_hit()` 直接 `destroy_aircraft()`。
- 飞机没有姿态损伤/部件损伤/发动机损伤；伤害不影响飞行性能。
- 尾迹：纯白粒子，100%油门密度按 `afterburner_trail_rate`，低油门线性减小，加力 ×1.5；寿命 **2.5–3.2s**、生成半径 **1.5**，从飞机实际 `global_position` 生成。

### 2.6 官方飞机基线

| 项目 | F-35A | Su-35S |
|---|---:|---:|
| 初始速度 / 油门 | 700 km/h / 90% | 700 km/h / 90% |
| 干推极速 / 空挂加力极速 / 满挂加力极速 | 1100 / 1500 / 1400 km/h | 1200 / 1850 / 1700 km/h |
| 空挂加力起点加速度 | 52 km/h/s | 58 km/h/s |
| 最大G / 低速转向角速度 | 9G / 30°/s | 11G / 38°/s |
| 升力角点 / 深失速阈值 | 606.8 / 280 km/h | 450 / 230 km/h |
| 波阻系数 / 满舵附加转弯阻力 | 0.25 / 2.515625 | 0.35 / 5.8 |
| 满挂质量增加 / 最大导弹数 | 10% / 6 | 15% / 10 |
| HP | 100 | 140 |
| RCS质量系数 | 1.0 | 1.0 |

官方 `cannon`：F-35A 5发/秒、3000km/h炮口、60发、连射2s过热、满热冷却3s、装填10s、子弹寿命3.5s、单发15伤害；Su-35S 3发/秒、2900km/h、35发、连射3s、满热冷却3.5s、装填12s、子弹寿命3.3s、单发25伤害。

---

## 3. 雷达机制

### 3.1 两条雷达路径（重要）

当前工程同时存在两套雷达逻辑：

- **新多目标雷达**：`scripts/radar_system.gd` + `scripts/radar.gd`。用于 **Quickstart、Solo 1v1、RADAR TEST、5v5 玩家与 AI**。
- **旧单目标雷达**：`FlightController._update_radar_lock()` + `TargetTracker`，只做单目标搜索锥/1秒容忍/GHOST。用于 **LAN、本地 PvP、AI VS AI** 以及兼容回退路径。旧雷达**不使用 1–4 级、Δv 门限、RCS 或箔条因子**。

两条路径共用 `Radar.is_point_in_search_cone()` 的距离/半角几何。

### 3.2 搜索几何

- 每架飞机自带 `radar.search_range_km` 与 `radar.search_half_angle_deg`。
- 官方：F-35A **50 km / ±60°**，Su-35S **40 km / ±100°**（>90° 覆盖侧后，180° 全向）。
- 距离以世界坐标换算后判断；半角允许 >90°；180° 为全向。
- 搜索半角只决定发现范围；跟踪质量门限的距离曲线终点仍取 `search_range_km`。
- 一级“发现/观测”与距离/半角和目标存活有关；当前 RCS 不改变发现范围。

### 3.3 新雷达的 1–4 级

- 1 级 **OBSERVED**：目标在搜索锥内、非 GHOST。
- 2 级 **TRACKED**：连续满足跟踪质量门槛达到 `track_seconds`。
- 3 级 **CURSOR**：玩家用 Q 在二级目标间选择的唯一光标。
- 4 级 **LOCKED**：玩家用 X 把光标目标锁成唯一四级；新的四级目标会把旧四级降回二级。四级的模型名显示在目标读数上；三级/四级目标被击毁时清光标/锁定。
- AI 只用 1/2/4 级，没有三级；直接在满足条件的二级目标中锁定四级。

### 3.4 跟踪质量门槛

对每个目标：

```text
x = clamp((distance_km - 1) / (radar.search_range_km - 1), 0, 1)
base = required_dv_min_kmh + (required_dv_max_kmh - required_dv_min_kmh) × x³
required_dv = base ÷ (rcs_quality × chaff_factor)
margin = target_radial_delta_v - required_dv
```

- `target_radial_delta_v = |dot(目标速度向量, 本机→目标视线单位向量)|`；横穿不贡献，迎头/尾追都按径向分量计。
- **RCS**：飞机 JSON 顶层 `rcs`（无量纲 `0.05–5.0`，默认1）。它直接作为雷达目标跟踪质量因子 `rcs_quality`：
  - `rcs=1` = 原基准；
  - `rcs=0.5` → 所需 Δv 变2倍；
  - `rcs=2` → 所需 Δv 变0.5倍；
  - 高 RCS 更容易达到 margin≥0，低 RCS 更难。
- RCS 不改变搜索距离、搜索半角或一级发现，只改变升级到跟踪/锁定所需的 Δv 门限。当前官方两机均为 **1.0**，尚未形成差异。旧 LAN/PvP 雷达不套用。
- **箔条因子**（新雷达规则）：云中心方向在“本机→目标”方向 **±7.5°** 内且云盘与作用圆相交才计数（观察者在云内视为全方向覆盖）；一朵满强度云 ×0.95，多朵乘算，下限 **0.75**，4秒生命内线性衰减，半径 0→0.4km，不区分敌我。
- `margin ≥ 0` 连续 `track_seconds` 升到二级；`margin < 0` 连续 `drop_seconds` 则二级降一级，三级/四级清除。
- 官方：F-35A `required_dv_min/max=20/300 km/h`、`track_seconds=2`、`drop_seconds=3`；Su-35S `50/400 km/h`、`track_seconds=3`、`drop_seconds=3`。

### 3.5 离开、GHOST 和重新进入

- 离开搜索锥/失去目标后 **1 秒容忍**：等级保留，但升级/降级计时继续，最后位置/速度用来外推数据链估计。
- 超过1秒：目标进入 GHOST，保留在雷达历史里，雷达和 HUD 按最后状态淡出 **5 秒**。
- 重新进入搜索锥：移除 GHOST，无论是否在1秒容忍内，都从一级重新累计跟踪质量。
- 目标死亡：清除光标/四级；若导弹已绑定该目标，由导弹自己转入惯性/无搜索状态，不会跟随另一个目标重新绑定。

### 3.6 Q/X 与每次发射

- **Q**：循环当前二级目标的光标；无光标时自动选最早成为二级者。
- **X**：光标非四级时锁为新的唯一四级；光标正在当前四级时主动解锁回三级。可换锁；选锁不要求目标已四级，只需三级/二级资格。
- 导弹发射时绑定**当前四级目标**（AI 锁定自己的目标；无四级时为空，进入自主搜索）。换锁不会切断先前导弹的数据链，只要原目标仍处于跟踪（二级以上、非 GHOST）。
- 数据链对某个绑定目标可用条件：该目标仍 `tracked` 且非 GHOST；三级/四级选择只是发射时绑定，不改变已发射导弹的数据链对象。

### 3.7 雷达显示与 RWR

- 小地图的雷达覆盖弧使用 `search_range_km` / `search_half_angle_deg`；搜索范围是实际雷达几何，不因 RCS 改变。
- 新多目标雷达按 1–4 级显示图标、光标三角、四级白线和锁定读数；四级才显示目标机型。
- 旧 RWR（`RwrHud`）：单一 `enemy.radar_locked` 决定白环，白环呼吸/峰值触发旧 `radar_lock_warning.wav`；红色导弹告警来自来袭主动雷达威胁。
- 新 RWR（`RadarRwrHud`）：每个看到玩家的敌方雷达各画一个独立白环；敌方该雷达把玩家锁为四级时该环常亮，否则呼吸；全向；多个环可重叠。红色告警保留旧楔形，来自所有敌方主动雷达导弹；任一白环存在时按旧节奏发 `lock_tone_peak` 音频；红色来袭循环音由 `missile_warning_loop.wav` 驱动，所有告警消失即停止。
- 当前 RWR 的发现/常亮取决于雷达等级/锁定；RCS 只影响达到跟踪/锁定，不缩短一级白环的发现距离。

### 3.8 官方雷达横向基线

| 项目 | F-35A | Su-35S |
|---|---:|---:|
| 搜索距离 / 半角 | 50 km / 60° | 40 km / 100° |
| required_dv min / max | 20 / 300 km/h | 50 / 400 km/h |
| 升二级 / 降一级时间 | 2s / 3s | 3s / 3s |
| RCS质量系数 | 1.0 | 1.0 |

不同距离的基础 Δv 门限（q=1、rcs=1、无箔条）：

| 距离 | F-35A | Su-35S |
|---:|---:|---:|
| 10 km | 21.7 | 54.3 |
| 20 km | 36.3 | 90.5 |
| 30 km | 78.0 | 193.9 |
| 40 km | 161.2 | 400.0 |
| 50 km | 300.0 | 超出搜索距离 |

---

## 4. 机炮、导弹与导引头

### 4.1 机炮

- 子弹初速 = 载机速度向量 + 机头方向 × `cannon.muzzle_speed_kmh`；没有额外重力/空气阻力。
- 子弹每物理帧按线段扫过目标，使用 `GameConfig.CANNON_PROXIMITY_FUSE_KM = 0.12 km` 作为线段到目标的命中半径；多个候选中取最近者；每发子弹最多命中一个目标。
- 子弹寿命来自各机 `cannon.bullet_lifetime_seconds`；子弹以载机速度+炮口初速叠加，不继承载机之后的转向。
- 射速、备弹、连射过热/满热冷却/装填/单发伤害全来自飞机 `cannon`。温度内部归一化到0–60，按射速与连射时长推导每发热量，按满热冷却时长推导散热速度；打空或过热进入装填（`reload_seconds`）；装填期间也继续散热。
- 玩家/AI 机炮的伤害走 `apply_cannon_hit()` 累计 HP；导弹走 `take_hit()`，一击必杀。
- 5v5 机炮对同队目标直接过滤；旧1v1没有 `team_id` 时依靠武器管理器只选敌军，正常也不伤友军。

### 4.2 导弹基本数据

| 项目 | AIM-120D | R-77-1 |
|---|---:|---:|
| 导引头作用距离 | 12 km | 10 km |
| 自主搜索半角 | ±15° | ±20° |
| 主动跟踪/捕获半角 | ±45° | ±60° |
| 品控 q 范围 | 0.8–1.2 | 0.9–1.1 |
| required_dv min / max | 20 / 300 km/h | 80 / 300 km/h |
| 低质量宽限 | 3.0 s | 2.5 s |
| 动力时间 / 加速度 | 6 s / 600 km/h/s | 5 s / 800 km/h/s |
| 阻力系数 / 自毁速度 | 1.8e-5 / 500 km/h | 2.4e-5 / 500 km/h |
| 正常G / 僵直期G / 僵直时长 | 20G / 5G / 4s | 26G / 6G / 2.5s |
| 最大转弯角速度 | 60°/s | 65°/s |
| 升力角点 / 转弯阻力系数 | 674.3 km/h / 3 | 600 km/h / 3 |
| 近炸半径 / 是否启用 | 0.2 km / 是 | 0.2 km / 是 |
| 最大挂载（对应飞机） | 6 | 10 |

- 每枚导弹发射时随机一次 `quality_roll = uniform(q_min, q_max)`，整发固定。
- 导弹特性：没有40秒寿命上限；速度曾超过500且以后降到 ≤500 时自毁（`finished(false)`）。如果从低速载机发射，可先加速超过500，不会刚发射就自毁。
- 发射冷却全局 **1.0 秒**；每次发射消耗载机1枚导弹。

### 4.3 导弹制导状态

枚举：`DATALINK`、`STRAIGHT_SEARCH`、`INERTIAL_SEARCH`、`ACTIVE_TRACK`、`INERTIAL_NO_SEARCH`。

```text
有绑定目标且载机数据链可用 → DATALINK
有绑定目标但数据链不可用 → STRAIGHT_SEARCH
无绑定目标发射 → STRAIGHT_SEARCH
```

- **DATALINK**：跟随载机对该目标的估计。载机足够近让目标进入导引头跟踪几何（距离≤导引头距离、机头±跟踪半角）→ 转 `ACTIVE_TRACK`；数据链丢失且不在跟踪几何 → `INERTIAL_SEARCH`（清空原目标绑定，开始自主搜索）。
- **ACTIVE_TRACK**：导引头在 ±跟踪半角/导引头距离内看目标；每帧刷新锁定质量。`margin<0` 累计超过 `lock_low_quality_grace_seconds` → `INERTIAL_NO_SEARCH`；离开几何开始 1 秒几何容忍，期间用最后位置/速度外推，超过1秒未回来也 → `INERTIAL_NO_SEARCH`。
- **INERTIAL_SEARCH**：无绑定目标，按惯性外推飞行，导引头用 ±搜索半角/导引头距离尝试自主捕获；捕获后转 `ACTIVE_TRACK`，记录 `_autonomous_target`。
- **INERTIAL_NO_SEARCH**：只按最后估计惯性飞行，不再主动捕获。
- 绑定目标死亡：DATALINK/ACTIVE 转惯性无搜索；STRAIGHT/INERTIAL_SEARCH 仍可自主搜索；不因目标死亡立即消失。
- 目标只会在导引头自己几何内被捕获；换载机目标不会改变已发射导弹的绑定。

### 4.4 自主搜索与 IFF 例外

- 正常绑定/雷达/数据链导弹在发射、捕获、近炸各层过滤同队。
- **盲射（无四级目标）** 或途中丢失数据链进入 `INERTIAL_SEARCH` 后，导弹清理绑定，导引头考虑世界中除发射机外所有存活飞机，**不识别敌我**；捕获同队也会继续跟踪，并可被该弹近炸击毁。
- 自主捕获后的同队“唯一目标”在近炸判定中跳过同队保护；其他同队仍受保护。发射机在导弹飞离近炸半径一次之后才可被自己的弹命中；5v5 中由于发射机与导弹同队，仍受友军过滤。
- 正常锁定/数据链导弹、机炮、其他武器不伤友军。当前近炸是全范围（非只绑定目标）判定：每帧对所有合法飞机做扫掠线段-圆检测，一旦命中结束导弹。

### 4.5 导引与飞行

- 每帧先求目标拦截点（提前量）：解 `|r + v_t·t| = v_m·t`，取最早正根；无正解时按纯追踪指向目标；惯性模式保留最后有效拦截点以平滑轨迹。不是简单比例导引，而是带提前量的追瞄。
- 转向：目标方向夹角按最大角速度限幅；最大角速度 min(导弹角速度上限, 可用G×g/速度)。可用G来自升力角点二次曲线，并受僵直阶段（初始 `turn_deadtime_seconds`）G限制。
- 每帧 `rotation` 改向，`speed` 按 `(thrust - drag×turn_factor)` 更新；`turn_factor=1+turn_drag_c·(actual_g/turn_g_normal)²`；位置按机头方向移动（无侧滑）。
- 火箭发动机只在 `power_seconds` 内提供恒加速度；之后纯滑翔并受二次阻力。
- 导弹当前没有尾焰贴图；只有动力段暗红威胁尾迹，约6s（跟机型数据）。

### 4.6 导弹锁定质量 q

在 `ACTIVE_TRACK` 且目标在导引头包络内时刷新：

```text
x = clamp((d_km - 1) / (seeker.range_km - 1), 0, 1)
base = required_dv_min + (required_dv_max - required_dv_min) × x³
effective_quality = quality_roll × chaff_factor
required_dv = base ÷ effective_quality
delta_v = |目标速度 · (导弹→目标单位向量)|
margin = delta_v - required_dv
```

- q 只影响导弹自身的主动跟踪质量门限，**不影响机载雷达的1–4级门槛**；反之，RCS 当前只影响机载雷达的目标跟踪质量，**不影响导弹的 q 或主动导引头门槛**。新项目应考虑是否保留为两个独立因子。
- 箔条对导弹：新多目标雷达模式下使用与机载雷达相同的“导弹→绑定目标方向 ±7.5° 走廊 + 云盘/作用圆相交”因子；旧 LAN/PvP 雷达模式使用旧的“导弹机头 ±跟踪半角、作用圆相交”规则。每朵满强度云 ×0.95、乘算、下限 ×0.75，4秒衰减，云半径0→0.4km，不区分敌我。
- 若 `margin<0` 连续超过宽限：主动跟踪失锁转入无搜索惯性；若之后 `margin≥0` 重置低质量计时。几何离开有独立的1秒容忍。
- 雷达 RCS 因子与导弹 q 不是同一个量：雷达的 `required_dv = base/(rcs×chaff)`，导弹的 `required_dv = base/(quality_roll×chaff)`。当前实现中 RCS 不参与导弹导引头质量门限。

### 4.7 锁定质量横向基线

飞机雷达（官方基准 q=1、无箔条、rcs=1）；不同距离下的所需Δv：

| 距离 | F-35A | Su-35S |
|---:|---:|---:|
| 10 km | 21.7 | 54.3 |
| 20 km | 36.3 | 90.5 |
| 30 km | 78.0 | 193.9 |
| 40 km | 161.2 | 400.0 |
| 50 km | 300.0 | 不可用 |

导弹导引头（q=1、无箔条）：

| 距离 | AIM-120D | R-77-1 |
|---:|---:|---:|
| 5 km | 33.5 | 99.3 |
| 8 km | 92.2 | 183.5 |
| 10 km | 173.4 | 300.0 |
| 12 km | 300.0 | 超出范围 |

品控两端值（看随机波动）：

| 距离 | AIM-120D q0.8 / q1.2 | R-77-1 q0.9 / q1.1 |
|---:|---:|---:|
| 8 km | 115.2 / 76.8 | 203.9 / 166.8 |
| 10 km | 216.7 / 144.5 | 333.3 / 272.7 |

---

## 5. 玩法与规则

### 5.1 模式概览

| 模式 | 平台 | 对手/队伍 | 雷达路径 | 主要规则 |
|---|---|---|---|---|
| Quickstart | PC/Android | Classic 1v1 AI | 新 | 双方官方机型随机；AI难度沿用上次Classic1v1 |
| Solo → 1V1 | PC/Android | Classic 1v1 AI | 新 | 可选官方/自定义机型与四档AI；1v1结算 |
| Solo → 5v5 | PC/Android | 本地 PvE，5蓝对5红 | 新（每单位独立雷达） | 玩家+4 AI 对5 AI，无重生，团队结算 |
| Solo → PVP | PC独占 | 本地分屏双人 | 旧单目标 | P1/P2独立输入与键位；5秒胜负 |
| LAN 1v1 | PC/Android（Android需INTERNET） | 局域网双人 | 旧单目标 | 主机权威；双方官方机型；10秒任务结算 |
| Debug → RADAR TEST | PC/Android | 1玩家对3架直线靶机 | 新 | 无AI、靶机700km/h直线；用来测新雷达/导引 |
| Debug → AI VS AI | PC/Android（隐藏） | 双AI观战 | 旧 | 双方AI与难度可选；不改变Classic难度记忆 |

- Android 首屏隐藏 `AIRCRAFTS` 与本地 PvP；LAN 已开放，Android 导出预设需要 `INTERNET` 权限。Debug 通过连续点版本号5次进入。
- Quickstart/Solo Classic/5v5 的“新雷达”与 LAN/PvP/AI VS AI 的“旧雷达”是当前最大的历史分支差异；新项目建议只保留一套统一雷达。
- 飞机选择页统一为一个通用 `SELECT AIRCRAFT` 页面；LAN 只允许官方机型（协议只交换官方 ID）。

### 5.2 出生与地图规则

- Classic 1v1：玩家在 x=10km、AI在 x=90km；同一随机 y，纵向安全边距8km，双方纵向差≤50km；初始朝地图中心。
- 5v5：蓝x=10km/红x=90km；共用 y 中心32–68km；蓝玩家居中，四僚机/五红机按纵坐标 −24/−12/0/+12/+24 排列；全部朝地图中心。
- 地图边界4km为危险带；出界不立即死，5秒内可返回。
- 没有重生；重新开始会重载场景并重置弹药/HP/箔条/坐标。

### 5.3 结算

- **Classic 1v1 / Quickstart**：敌机死亡后等10s；期间玩家死亡则走旧 SPLASHED 死亡菜单、不显示任务完成；否则显示 `MISSION ACCOMPLISHED`，按钮 REMATCH / MAIN MENU。AI VS AI 不启用这套单机结算。
- **5v5**：一方全部阵亡后等10s → VICTORY / DEFEAT；已阵亡玩家可继续观战，结果锁定后不再被后续伤害改变；按钮 REMATCH / MAIN MENU；REMATCH重新随机阵容/难度/出生；玩家阵亡自动观战存活蓝方，V循环。
- **本地 PVP**：一方飞机死亡后等5s → PLAYER 1 WINS / PLAYER 2 WINS；按钮 REMATCH / CHANGE AIRCRAFT / MAIN MENU；REMATCH保留机型重新随机出生，P1/P2键位保存在独立文件。
- **LAN 1v1**：一方死亡后等10s → 胜方 MISSION ACCOMPLISHED / 败方 SPLASHED；等待期间若胜方也死亡，双方都 SPLASHED；REMATCH由Host选新种子并让双方保留机型重载；无 CHANGE AIRCRAFT；MAIN MENU离开房间。
- 暂停：RESUME / REMATCH / MAIN MENU；死亡菜单用 SPLASHED 或5v5观战提示；结算遮罩打开时 `get_tree().paused=true`，未播完的5v5击杀/坠机队列会冻结在遮罩下。

### 5.4 5v5 特别规则

- 蓝方玩家 +4 AI僚机，红方5AI。玩家自选机型（当前5v5配置页只选玩家机），其余9架官方机型各自随机，允许同队重复；每架 AI 难度独立随机，**仅 FullSim / ExPower，各50%**（当前调整；旧文档/旧 `SquadBattleController.ROLL_WEIGHTS` 的15/35/35/15是历史值）。
- 无队伍共享弹药/血量/雷达；每架独立武器与AI。每架AI独立选最近可跟踪敌机，可能集火；没有队伍指挥/编队/计分板。
- 空中雷达/RWR只列敌军；小地图始终直接显示存活蓝方，白色空心菱形；存活条顶部蓝5红5，每损失一架从外端缩短48px。
- 机炮/正常雷达导弹/普通近炸过滤同队；导弹自主搜索例外见4.4。
- 击杀播报：同一 FIFO 队列，每次只显示一条 **2秒**；有效击杀为 `击杀者机型 → 被击毁机型`（双方各按自己阵营色），无有效击杀者（边界/深失速等）为 `机型 crashed`（机型队伍色，crashed白字，整行居中）；不覆盖、不丢失，按事件顺序；结算暂停时队列冻结。
- 玩家击杀反馈：玩家击毁红方敌机时显示旧 `Target Destroyed`（中文“目标已击毁”）4秒淡出；AI击杀、坠机、蓝方队友死亡不显示；连续玩家击杀只刷新同一个提示。5v5所有单位死亡都触发爆炸音，按统一5km实现距离衰减（5km外静音，2.5km半增益）；机炮命中音同理按命中位置；玩家自行开火/发射/箔条在自机位置所以满音量。
- 5v5 的玩家爆音/导弹告警/白环等由现有 `BattleAudio`/`RadarRwrHud` 提供；老模式仍有各自的旧雷达/旧导弹/旧RWR路径。

---

## 6. AI 与难度

- 4 档：`Arcade` / `Realistic` / `FullSim` / `ExPower`；CI/界面常显示为 ARCADE/REALISTIC/FULLSIM/EXPOWER。当前都是脚本 AI（ExPower 的机器学习未启用）。
- 大状态：SEARCH、MISSILE_ATTACK、MISSILE_DEFENSE、DOGFIGHT。
- 每次大状态切换有难度反应延迟 D；持续动作按修正周期；机炮有难度误差。常量：

| 难度 | 反应延迟 D | 修正周期 | 机炮误差范围 |
|---|---|---|---|
| Arcade | 2.0–3.0s | 1.2–1.5s | 15° |
| Realistic | 1.5–2.0s | 1.0–1.2s | 12° |
| FullSim | 0.8–1.2s | 0.7–1.0s | 10° |
| ExPower | 0.4–0.6s | 0.4–0.6s | 6° |

- 新AI使用自己的1/2/4级雷达与数据链；只从二级里选择锁定四级并发射；无三级光标。旧AI用于LAN/PvP/AI VS AI，走旧单目标雷达。
- 5v5 AI随机难度仅 FullSim/ExPower各50%；其难度不写入 Classic 记忆。
- 4档差异还包括索敌、导弹攻击参数、预选距离、防御与三九/格斗修正等；详细常量见 `scripts/enemy_ai.gd` 与 `tools/` 下各AI测试，不宜从此总览直接抄成新AI唯一实现。

---

## 7. LAN 网络模型（当前）

- LAN 为 **Host 权威** 1v1，协议版本2；双方版本号、LAN协议、官方配置hash需一致。
- Host以 **30Hz** 发送权威快照（两机位置/朝向/状态/导弹/机炮弹药/箔条等）。Client以 **60Hz** 上传输入（steer/throttle/afterburner/fire）；Host在自己的物理帧应用最新输入。
- Client 自己飞机本地预测：使用同一 `FlightController`，每物理帧以当前本地输入 `set_ai_control` 推进飞行；`network_prediction_enabled` 只执行飞行/尾迹，不执行主机权威的生死、边界/深失速倒计时、雷达锁定或诊断快捷键。客户端武器/伤害管理器全停用。
- 校正：首张快照完整应用；后续只同步离散权威字段；预测位置与快照相差 **>24世界像素** 或朝向 **>8°** 时把位置/姿态/速度/油门/加力/G 拉回；Host判死立即 `destroy_aircraft()` 并停止预测。
- 敌方飞机：Client用上一张/当前主体快照做双快照插值（位置 lerp、朝向 `lerp_angle` 最短路、速度/油门/G lerp）；导弹按快照 id 插值；炮弹用速度外推最多80ms；离散状态只在新快照更新。
- 服务器/客端都保持 raw snapshot 最近字段；Client的“输入确认/回滚”尚未实现，当前是阈值校正预测。
- LAN官方机型池限制：`LanNetwork.request_local_aircraft`只接受官方ID，LAN只交换官方机ID；官方数据hash握手。
- Android LAN可用（需APK含INTERNET）；本地PvP仍不支持Android。

---

## 8. 配置、数据与可编辑性

- 飞机/导弹数据存于 JSON；运行读取 `config/`，官方数据从 `official/` 读取。无 `config` 时由内置/默认生成；构建目录副本为本地测试/玩家数据。
- 官方 F-35A/Su-35S 与本地 F-35A 部分值不同（例如本地 F-35A radar 40km/旧机炮参数等）；新项目应选定唯一基准，避免“官方/本地/构建”三套数值漂移。
- 当前顶层飞机字段：`id, display_name, description, visual, flight, loadout, defense, cannon, radar, rcs, countermeasures`。`rcs` 为无量纲新字段。
- 导弹字段：`id, display_name, visual, propulsion, agility, seeker, lock_quality, warhead`；每型导弹独立导引头/品控。
- ConfigEditor 用元数据描述字段（`scripts/config_editor.gd`，中英说明）；当前可编辑雷达字段、RCS、机炮、血量、导弹导引头/品控等。
- 主要验证脚本：`tools/radar_threshold_config_test.gd`、`radar_rwr_test.gd`、`rwr_audio_test.gd`、`missile_quality_test.gd`、`missile_fuse_test.gd`、`radar_missile_test.gd`、`formal_radar_test.gd`、`classic_new_radar_test.gd`、`five_v_five_test.gd`、`lan_prediction_test.gd`、`lan_interpolation_test.gd`、`rcs_tracking_test.gd` 等；当前全量42/42通过（工作区状态）。

---

## 9. 视觉、UI 与资产现状（仅作为旧作边界）

- 现在是黑白像素风：黑底白点阵、白色像素字、简化的飞机剪影；屏幕空间 HUD 叠在世界相机上。尾迹/爆炸/云层/chaff等主要是程序化绘制 + 有限贴图。
- 所有飞机、导弹是像素/高分辨率贴图；图标、光标、目标标记是程序化绘制。旧画风不是技术限制，而是新作需要替换的整体视觉层。
- 网络/匹配/武器/雷达与画面实现高度耦合在 `main_menu.gd`、`match_controller.gd`、`squad_battle_controller.gd`；新项目不要直接整包复制旧 UI 与全局状态切换。
- 旧稿 `design/main_menu_design.md` 已停用；当前设计参考：`design/radar_system.md`、`design/config_design.md`、`design/5v5_design.md`、`design/lan_netcode.md`、`design/combat_design_notes.md`。

---

## 10. 转型复用建议

### 值得复用

- `RadarSystem` 的 1–4 级、Δv 质量曲线、RCS×箔条、容忍/GHOST、光标/四级/数据链接口（先在新项目中统一成唯一雷达，不必带旧 `TargetTracker`）。
- `FlightController` 的油门/转向/过载/升阻/加力/深失速状态机（数值需要按新作重新调）。
- `Missile` 的导引头模式、质量 q、数据链、自主搜索、全范围近炸、IFF例外、速度自毁。
- AI 的反应延迟/修正周期/机炮误差与状态机框架；5v5 队伍/难度生成可参考。
- ConfigEditor、官方/本地 JSON 数据驱动框架、测试脚本的数学验证部分。

### 必须重新设计或拆解

- **两套雷达/两套质量 q 逻辑**：新多目标雷达（RCS→雷达q）与旧单目标雷达（无q）；导弹另有独立 q。新作要统一命名/统一一套。
- `RadarSystem` 与 `Radar`、`FlightController` 共享几何与旧 `TargetTracker`；新作建议只保留“雷达目标等级+质量曲线”一条主链。
- `RCS` 当前只影响新雷达跟踪质量、不影响探测范围也不影响导弹导引头；如果新作想要“隐身缩短发现距离/导引头捕获距离”，需要重新设计，不要误以为现在的 RCS 已经是物理 RCS。
- 血量只对机炮生效、导弹一击必杀；这种“HP/导弹秒杀”的不对称是否符合新作要重新决定。
- 旧网络模型只支持1v1，Host权威+30Hz快照+阈值预测；5v5目前仅本地。新作如果要做5v5联机，需重新设计带宽/同步/预测，不能直接沿用旧 LAN。
- 大量依赖 `GameConfig.` 全局静态开关、`LanNetwork` autoload、`MatchController` 分支；新项目应把战斗规则、模式、网络从菜单/全局状态里抽离。
- 旧UI/像素素材、历史命令（Debug、RADAR TEST、旧回退）不需要带进新作的产品范围。

### 建议的新作最小垂直切片

1. 一套统一的新雷达（单目标或多目标皆可），1套目标质量模型：先明确 RCS 只影响哪种质量，导弹q是否独立。
2. 一架/两架新画风飞机 + 一张新地图 + 一个新HUD。
3. 一次完整 `发现→跟踪→锁定→发射→数据链/自主搜索→规避→击毁`。
4. 一套新的爆炸/拖尾/音效/菜单；先确认画面吸引力，再决定是否迁移5v5/LAN/配置编辑器等系统。

---

## 11. 关键源代码索引

| 主题 | 文件 |
|---|---|
| 飞行/油门/过载/失速/边界 | `scripts/flight_controller.gd` |
| 世界单位/地图 | `scripts/game_units.gd` |
| 新多目标雷达 | `scripts/radar_system.gd`、`scripts/radar.gd` |
| 旧单目标雷达 | `scripts/target_tracker.gd`、`scripts/flight_controller.gd` |
| 导弹/导引头/质量q | `scripts/missile.gd` |
| 导弹发射/数据链接口 | `scripts/missile_manager.gd` |
| 箔条 | `scripts/chaff_field.gd` |
| 机炮/近炸/热量 | `scripts/cannon_manager.gd` |
| 5v5队伍/HUD/结果 | `scripts/squad_battle_controller.gd`、`scripts/squad_hud.gd`、`scripts/pvp_overlay.gd` |
| RWR/告警音 | `scripts/rwr_hud.gd`、`scripts/radar_rwr_hud.gd`、`scripts/battle_audio.gd` |
| 空战反馈/爆炸/提示 | `scripts/battle_feedback.gd`、`scripts/aircraft_destruction_field.gd`、`scripts/destroyed_target_notice.gd` |
| AI | `scripts/enemy_ai.gd`、`scripts/ai_math.gd` |
| LAN | `scripts/lan_network.gd`、`scripts/lan_battle.gd` |
| Android/触屏 | `scripts/touch_controls.gd`、`scripts/android_layout.gd` |
| 数据/配置 | `official/aircraft.json`、`official/missiles.json`、`config/`、`scripts/config_editor.gd` |
| 详细设计 | `design/radar_system.md`、`design/config_design.md`、`design/5v5_design.md`、`design/lan_netcode.md` |
