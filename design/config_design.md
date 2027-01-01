# 飞机 / 导弹数据配置设计（已实装）

> 更新时间：2026-12-29
> 状态：**已实装（2026-12-21）**。正式运行文件为 `config/aircraft.json` 与 `config/missiles.json`（严格 JSON，无注释）；加载器为 `scripts/game_config.gd`。本文件中的 JSONC 示例只用于中文审阅，数值与运行文件一致。

## 0. 配置原则

- 每个条目有稳定唯一的 `id`；`schema_version` 用于结构迁移。
- 字段名带单位后缀（`_km`、`_kmh`、`_s`、`_deg`），单位统一。
- **全局定值不放入飞机 / 导弹 JSON**；需要不同型号可调的数值才放在对应 JSON。
- 飞机参数按机体区分，机炮参数属于机体，不另设“机炮型号”。
- 所有机体判定始终是**质点**；不再有机体命中半径字段。命中依靠导弹 / 机炮近炸。
- 示例中的 `//` 是给人看的中文注释（JSONC 预览）；实际 Godot JSON 文件需去掉注释或用独立说明字段。
- 这里的主动雷达导弹是当前唯一标准导弹；后续其他导弹沿用同一结构填不同值。

## 1. 全局定值（不进入 JSON）

| 全局规则 | 定值 / 规则 | 状态 |
|---|---|---:|
| 油门变化率 | **100 %/s** | 已实装于 GameConfig 全局常量，不进入飞机 JSON |
| 机体命中判定 | 始终质点（无 hit radius） | 已实装；导弹近炸范围在导弹 JSON，机炮近炸范围为下项全局值 |
| 机炮近炸范围 | **沿用原来的 12 世界像素 = 0.12 km** | 全局固定，不在任何飞机/导弹 JSON |
| 边界死亡倒计时 | **5 秒** | 全局固定，不进入飞机 JSON |
| 深度失速倒计时 | **5 秒** | 低于该机 `deep_stall_speed_kmh` 触发；全局常量，不在 JSON |
| 深度失速升力衰减 | 全局四次幂 × 升力曲线：`deep_factor=(v/deep_stall_speed)^4`（临界以上为1） | 全局幂次，临界速度在飞机 JSON |
| 深度失速恢复判定 | 超过临界速度 **+10km/h** 且保持 **0.3秒** | 全局定值；恢复时倒计时清零 |
| 深度失速视觉震颤 | 正弦、±3°、16Hz，仅旋转 `Visual` 子节点 | 全局定值；不影响物理、雷达、相机或碰撞 |
| 载机雷达锁定容忍时间 | **1 秒** | 全局固定 |
| 导引头几何出界容忍 | **1 秒** | 全局定值，不放入导弹 JSON |
| 小地图 GHOST 淡出 | **5 秒**；锁定 HUD 的 GHOST 线另有 2 秒全局计时 | 全局固定 |
| 导弹发射冷却 | **1.0 秒** | 全局固定，不放入导弹 JSON |
| 箔条释放冷却 | **0.5 秒** | 全局固定，不放入飞机 JSON |
| 导弹飞行终止 | 已移除 40 秒自毁；只保留：曾 >500km/h 后降到 ≤500km/h 时自毁（500 是导弹 JSON 字段） | 已实装 |
| 子弹生成点 | 均在飞机质点处生成；无枪口偏移参数 | 统一规则 |
| 箔条云行为 | 寿命4秒、半径0→0.4km、单朵×0.95、叠加下限×0.75、只影响ACTIVE_TRACK、机头前±45°/12km等 | 全局/ChaffField规则，不进入机体 JSON |
| 出生状态（油门/速度/加力/导弹数/机炮弹药） | 不进入飞机或导弹 JSON；由未来不同游戏模式/对局配置决定 | 设计决定 |
| 锁定门限端点语义 | `required_dv_min_kmh/max_kmh` 直接是 q=1、无箔条时的实际门限上下限；不再有 C 能力值或全局能力倍率 | 属于导弹 JSON；具体公式见3.2 |
| 锁定曲线形状 | 起点 **1km**、幂次固定 **3**；终点直接采用该导弹的导引头最大搜索距离 `seeker.range_km` | 全局规则，JSON 不填起终点/幂次 |
| 品控范围 / 低质量宽限 | 每型导弹各自在 `lock_quality` 中填写 | 属于导弹 JSON |
| 发射规则 | 发射初速度继承载机、何时发射/是否盲射等均为全局规则 | 不属于导弹 JSON |
| 导弹类型 | 只会做主动雷达制导导弹 | 不设 `guidance_type` 字段 |
| 单发命中结果 | 导弹/机炮当前均按既有一击必杀与隐藏5发规则；不设伤害值表 | 现有规则 |

机炮近炸范围取旧值 `CannonManager.enemy_hit_radius_world_px = 12` 世界像素（GameUnits 100 px/km，即 0.12km）；以后作为全局常量实现，不再从 `CannonManager` 导出。

## 2. 飞机 JSON 定稿结构（示例即当前 F-35A 原型）

```jsonc
{
  "schema_version": 1,
  "aircraft": [
    {
      "id": "f35a_current",
      "display_name": "F-35A",
      "description": "当前版本玩家使用的单发隐身战斗机原型",
      "visual": {
        "aircraft_sprite": "res://assets/sprites/player_f35.png",
        "exhaust_sprite": "res://assets/sprites/player_f35_exhaust.png",
        "afterburner_trail_rate": 15.0
      },
      "flight": {
        "empty_ab_acceleration_kmh_s": 52.0,
        "dry_top_speed_kmh": 1100.0,
        "ab_top_speed_kmh": 1500.0,
        "wave_drag_coeff": 0.25,
        "max_g": 9.0,
        "lift_corner_speed_kmh": 606.8,
        "low_speed_turn_rate_cap_deg_s": 30.0,
        "full_turn_extra_drag": 2.515625,
        "deep_stall_speed_kmh": 280.0,
        "steer_rate_per_s": 2.0
      },
      "loadout": {
        "max_missile_count": 6,
        "missile_id": "aim_120d",
        "full_load_mass_increase": 0.10,
        "full_load_ab_top_speed_kmh": 1400.0
      },
      "defense": {
        "hit_points": 100
      },
      "cannon": {
        "fire_rate_per_second": 5.0,
        "max_ammo": 60,
        "burst_duration_seconds": 2.0,
        "full_cool_seconds": 3.0,
        "reload_seconds": 10.0,
        "muzzle_speed_kmh": 3000.0,
        "bullet_lifetime_seconds": 3.5,
        "damage_per_hit": 15.0
      },
      "rcs": 1.0,
      "radar": {
        "search_range_km": 50.0,
        "search_half_angle_deg": 60.0,
        "required_dv_min_kmh": 20.0,
        "required_dv_max_kmh": 300.0,
        "track_seconds": 2.0,
        "drop_seconds": 3.0
      },
      "countermeasures": {
        "chaff_charges": 20,
        "chaff_replenish_seconds": 6.0
      }
    }
  ]
}
```

### 2.1 飞机字段说明

- `visual.*`：外观路径与尾迹密度，纯表现。
- `flight.*`：飞行包线、过载、操舵响应；不含全局油门变化率。`wave_drag_coeff`（官方F-35A=0.25，本地/构建副本=0）是每机唯一波阻字段；临界速度固定为全局常量`GameConfig.SUPERSONIC_DRAG_START_KMH=1250`，不在飞机JSON中。超音速波阻倍率 `W(v)=1+C×max(0,(v/1250)²−1)`；`v≤1250`时W=1，系数0关闭。总阻力在基础`k×v²`上乘W；`k=A_AB/(V_AB²×W(V_AB))`、干推加速度`A_dry=k×V_dry²×W(V_dry)`、满挂阻力倍率`V_AB²×W(V_AB)/(V_full²×W(V_full))`，使干推/空挂加力/满挂加力标称极速仍是实际可达到值。`lift_corner_speed_kmh` 是升力达到结构 `max_g` 的角点速度：低于它时可用过载按 `(v / lift_corner_speed_kmh)²` 下降（当前 9G、角点606.8km/h ⇒ 280km/h 约1.92G/13.8°/s、400km/h约3.91G/19.8°/s、606.8km/h 9G/30°/s）；高于角点后恢复结构 `max_g` 与30°/s转弯率上限的控制。`deep_stall_speed_kmh` 是该机的深度失速临界速度（当前280km/h）：低于它进入深度失速并开始全局5秒倒计时，可用过载再乘四次幂衰减。
- `loadout.*`：挂载上限、该机唯一所配导弹 ID（`missile_id`，无可用列表/默认值两项）、满挂增重和满挂加力极速。`missile_id` 同时供玩家与敌机导弹管理器读取。`display_name` 作为锁定 HUD 的目标型号名称（当前 F-35A）。
- `defense.*`：`hit_points`为机体血量（当前官方F-35A=100）；开局/重生回满，被机炮命中时按攻击机`cannon.damage_per_hit`累计扣减，降到0立即击毁。整局不自动回血，不再有旧的`cannon_reset_seconds`；不含边界倒计时、hitbox。机炮伤害不衰减、不溢出保留到尸体、不区分部位。
- `cannon.*`：机炮参数属于机体；温度只保留两个直观时间：
  - `damage_per_hit`：单发伤害（当前官方F-35A=15）；`apply_cannon_hit(damage)`按攻击方数值扣血，100血目标需ceil(100/15)=7发；设计中的Su-35S为140血/25伤害。
  - `burst_duration_seconds`：从 0 热开始**连续开火到过热的承受时长**（秒）。等价算法：每发升温 = 1 /（承受时长 × 射速）；连续开火满该时长即过热。
  - `full_cool_seconds`：从**满热自然冷却到 0**的时间（秒）。等价算法：每秒散热 = 1 / 满热冷却时长。
- 当前官方 F-35A 数据（2026-12-30）：`fire_rate_per_second=5` 发/秒、`muzzle_speed_kmh=3000` km/h、`max_ammo=60` 发、`bullet_lifetime_seconds=3.5` 秒；配合 `burst_duration_seconds=2`、`full_cool_seconds=3`，内部 `heat_capacity=60` 下 `heat_per_shot=60/(2×5)=6`、`cooling_per_second=20`（连发 **2.0 秒 / 10 发**过热，满热冷却 **3.0 秒**）；装填 10 秒不变。玩家本地 `config/aircraft.json` 中的旧数值属于可编辑副本，不随官方预设改动。
  - `reload_seconds=10` 仍是过热/打空后的自动装填时间，不属于温度简化两项；装填期间继续按满热冷却速度散热。
- `radar.*`：机载雷达搜索距离、半角、多目标跟踪质量门限端点与升降级时长；容忍、GHOST 不在飞机 JSON。`search_half_angle_deg` 可配置范围为 **1～180°**（超过90°允许，180°即全向）；`Radar.apply_config()` 夹在1～180，超出上限200会被夹为180。雷达边界虚线、小地图扇区都实时读取该值；小地图大角度用显式折线沿扫描方向绘制到180°。`search_range_km` 只改真实雷达距离/小地图半径，不改变屏幕空间两条固定160px虚线的长度。`required_dv_min_kmh` / `required_dv_max_kmh`（当前官方 F-35A 为 **20 / 300 km/h**）是该机雷达跟踪质量距离曲线的直接门限端点（q=1、无箔条）；起点距离仍固定 1 km、终点取该机 `search_range_km`、幂次固定 3：`x=clamp((d−1)/(search_range_km−1),0,1)`，`curve=min+(max−min)×x³`，实际门限再除以（箔条因子×目标 rcs 质量系数；机载雷达无导弹品控 q，rcs 是新多目标雷达的目标跟踪质量因子，默认1，范围0.05–5，不影响搜索距离/半角/一级发现）。`Radar.apply_config()` 会加载并夹到 min≥0、max≥min；缺省时沿用 20/300。`track_seconds`（当前官方 **2 秒**）＝ margin≥0 连续满足多久从一级升二级；`drop_seconds`（当前官方 **3 秒**）＝ margin<0 连续低质量多久从跟踪降回一级（并清光标/锁定）；加载时夹 ≥0.001 秒，缺省 2/3。出界 1 秒容忍、GHOST 5 秒仍为全局规则。
- `rcs`：目标 RCS 质量系数（无量纲，默认1.0，配置范围0.05–5.0；当前官方F-35A与Su-35S都为1.0，因此当前平衡不变）。这是新多目标雷达的目标跟踪质量因子，不是本机雷达作用距离：`Δv_req = Δv_req_base ÷ (rcs × 箔条因子)`；高RCS更易升到跟踪/锁定，低RCS更难。不改变`search_range_km`、搜索半角或一级发现。旧LAN/PvP雷达不使用Δv门限，不套用。
- `countermeasures.chaff_charges`：本机箔条最大携带量（当前官方F-35A=18；本地/构建副本仍为20）；`countermeasures.chaff_replenish_seconds`：自动补充间隔（官方F-35A=7.0秒；本地/构建副本仍为6.0秒；每满一个间隔自动+1发，不超过最大携带量；填 **0 表示不自动补充**，用完即尽）。释放冷却0.5秒与箔条云行为仍是全局规则，不写入。
- 已从上一版飞机结构删除：`throttle_rate_percent_s`、`hit_radius_km`、`boundary_limit_seconds`、`heat_capacity`、`heat_per_shot`、`cooling_per_second`、`muzzle_offset_world_px`、`lock_tolerance_seconds`、`ghost_fade_seconds`、`chaff_cooldown_seconds`、`spawn_defaults`；以及 2026-12-29 删除的整个 `rwr` 块 / `rwr.enemy_tracking_warning_half_angle_deg`（白色告警响应半角）。旧 `RwrHud` 与 `EnemyAI` 的白环/告警改为全向，不再读取此飞机参数。

## 3. 导弹 JSON 定稿结构（当前标准主动雷达导弹）

```jsonc
{
  "schema_version": 1,
  "missiles": [
    {
      "id": "aim_120d",
      "display_name": "AIM-120D",
      "description": "老美常用的120D，不是区啊",
      "visual": {
        "boost_sprite": "res://assets/sprites/aim_120d_boost.png",
        "glide_sprite": "res://assets/sprites/aim_120d_glide.png",
        "world_scale": 0.09,
        "tail_offset_px": 58.0,
        "trail_rate": 25.0
      },
      "propulsion": {
        "power_seconds": 6.0,
        "boost_acceleration_kmh_s": 600.0,
        "drag_coeff": 1.8e-5,
        "self_destruct_speed_kmh": 500.0
      },
      "agility": {
        "turn_g_normal": 20.0,
        "turn_g_deadtime": 5.0,
        "turn_deadtime_seconds": 4.0,
        "turn_rate_cap_deg_s": 60.0,
        "lift_corner_speed_kmh": 674.3,
        "turn_drag_c": 3.0
      },
      "seeker": {
        "range_km": 12.0,
        "search_half_angle_deg": 15.0,
        "track_half_angle_deg": 45.0
      },
      "lock_quality": {
        "quality_roll_min": 0.8,
        "quality_roll_max": 1.2,
        "required_dv_min_kmh": 20.0,
        "required_dv_max_kmh": 300.0,
        "low_quality_grace_seconds": 3.0
      },
      "warhead": {
        "fuse_radius_km": 0.2,
        "proximity_fuse_enabled": true
      }
    }
  ]
}
```

### 3.1 导弹字段说明（本轮确认后）

- `visual.*`：助推/滑翔贴图、`world_scale`（所有导弹统一100×132 4倍画布后的默认**0.09**，为旧1x导弹世界占地的60%；旧默认0.6已退役）、`tail_offset_px`（默认**58**，纹理像素，尾迹发射锚点；旧默认12已退役）与`trail_rate`，纯表现。AIM-120D和R-77-1的visual都显式填0.09/58，以便以后逐弹微调。
- `propulsion.*`：6 秒动力段、加速度、二次阻力系数、速度自毁阈值；没有 lifetime/40 秒字段。
- `agility.*`：前 4 秒 5G 僵直、之后 20G、60°/s 硬上限、转弯额外阻力系数。`lift_corner_speed_kmh`（当前674.3）是导弹升力达到正常20G的角点速度：低于它时可用过载为 `20G×(v/lift_corner_speed_kmh)²`，实际最大转弯率随速度下降；高于它后按20G结构过载与60°/s上限约束。导弹没有失速/深度失速与倒计时，速度≤500km/h时仍直接自毁。该模型下的实例转弯率：500km/h约11.0G/44.5°/s、600km/h约15.8G/53.4°/s、674.3km/h 20G/60°/s、1000km/h约40.5°/s、1500km/h约27.0°/s；前4秒5G僵直期仍取 min(5G, 升力限制)。
- `seeker.range_km`：主动雷达距离 **12km**，同时也是锁定质量距离曲线的终点；搜索半角 15°、已捕获/数据链交接半角 45°。
- `lock_quality.quality_roll_min/max`：**每型导弹各自填**，发射时在该区间内随机品控 q；当前 0.8–1.2。
- `lock_quality.required_dv_min_kmh`：距离曲线起点（全局固定 **1km**）的**直接实际门限下限**，当前 20km/h；基准条件 q=1、无箔条时实际门限就是该值，每型导弹可不同。
- `lock_quality.required_dv_max_kmh`：距离曲线终点（**即该导弹的 `seeker.range_km`**，当前 12km）的**直接实际门限上限**，当前 300km/h；基准条件 q=1、无箔条时实际门限就是 300，每型导弹可不同。
- `lock_quality.low_quality_grace_seconds`：**每型导弹各自填**，低于门限连续保持多少秒才永久脱锁；当前 3 秒。
- `warhead.fuse_radius_km`：导弹近炸范围属于导弹 JSON，当前 0.2km；`proximity_fuse_enabled` 可按型号开关。
- **已从导弹 JSON 移除的全局/固定项**：
  - `guidance_type`：不做主动弹以外的导弹，类型字段整个删除。
  - `seeker.geometric_tolerance_seconds`：导引头出界容忍为全局定值（当前 1 秒）。
  - `required_dv_start_km`：起点全局固定 1km。
  - `required_dv_end_km`：终点直接取 `seeker.range_km`，不单独填。
  - `required_dv_curve_power`：幂次固定为 3。
  - `lock_quality.capability`：旧的型号锁定能力值 C 已完全移除；不再有 capability 字段或 100 参考值缩放，只保留每发品控 q 与箔条因子。
  - 发射冷却 1.0 秒、箔条释放冷却 0.5 秒、发射初速度继承载机、何时发射/是否盲射等：全部是全局规则，不进入导弹 JSON。
  - 40 秒自毁已删除：没有 lifetime 字段，只有 `self_destruct_speed_kmh`。

### 3.2 锁质量曲线的全局/JSON 分工

- 全局固定：起点距离 1km、幂次 3；终点 = `seeker.range_km`；出界几何容忍 1 秒。**没有全局能力倍率**（原1.21已移除，其效果已并入直接实际门限端点）。
- 导弹 JSON：`quality_roll_min/max`、`required_dv_min_kmh`、`required_dv_max_kmh`、`low_quality_grace_seconds`。
- 计算：`x=clamp((d−1)/(seeker.range_km−1),0,1)`；`curve=q=1/无箔条基准实际门限=required_dv_min_kmh+(required_dv_max_kmh−required_dv_min_kmh)×x³`；实际门限=`curve/(q×chaff_factor)`。q=1、无箔条时实际门限直接等于配置插值（1km=20、12km=300）；q=0.8/1.0/1.2 在12km分别使上限变为 375/300/250km/h。

## 4. 实装说明（2026-12-21）

- 运行文件：`config/aircraft.json`（`aircraft` 数组）、`config/missiles.json`（`missiles` 数组）；顶层 `schema_version=1`；导出预设的 `include_filter` 已加入 `config/*.json`，确保导出的构建带配置。
- `scripts/game_config.gd`（`GameConfig`）：启动/首次访问时加载并校验两个文件；按 `id` 查询，重复 id、缺失文件、非数组、schema 不匹配会 `push_error`。所有全局规则和默认 ID 都是此脚本的常量。
- 飞机配置应用：
  - `FlightController._apply_aircraft_config()` 加载 `flight`、`loadout`、`defense`、`visual.afterburner_trail_rate` 及机体贴图/尾焰贴图、机载雷达；`aircraft_id` 默认为 `f35a_current`。
  - `Radar.apply_config()` 只加载 `radar.search_range_km` 与 `radar.search_half_angle_deg`。
  - `CannonManager._apply_aircraft_config()` 加载 `cannon`；`burst_duration_seconds` / `full_cool_seconds` 换算为内部热量刻度：`heat_per_shot = 60 / (burst_duration_seconds × fire_rate_per_second)`，`cooling_per_second = 60 / full_cool_seconds`；保持原 HUD 的 `heat_capacity=60` 内部刻度。子弹生成位置直接取飞机质点（无枪口偏移）；机炮命中用全局 `CannonManager`/`GameConfig.CANNON_PROXIMITY_FUSE_KM=0.12km` 对质点目标做近炸，不再导出机体命中半径。
  - `EnemyFighter` 同样按 `aircraft_id` 加载 `defense` 耐久与 `radar` 距离/半角（固定模拟敌机仍不加载飞行动力学）。
- `ChaffField` 按玩家/敌机各自的 `countermeasures.chaff_charges` 初始化剩余量/上限，并读取 `chaff_replenish_seconds` 初始化每架飞机的补充间隔；释放冷却统一为 `GameConfig.CHAFF_RELEASE_COOLDOWN_SECONDS=0.5`。自动补充计时在每次物理帧推进：每个间隔到点尝试+1，满仓时也走表但数量不溢出；释放动作不重置补充计时（固定节拍，不因刚释放而重新等6秒）；暂停时冻结，飞机死亡后停止，RESTART重新从满仓和0计时开始。填0时计时器不运行、剩余量只减不增。
- 导弹配置应用：
- `MissileManager` 与 `EnemyMissileManager` 按对应飞机的 `loadout.missile_id` 取唯一所配导弹配置，发射前调用 `Missile.apply_config()` 并传入配置中的 `trail_rate`；`Missile.setup()` 使用配置后的品控上下限、自毁速度等实例值。
  - `Missile.apply_config()` 加载 `visual`、`propulsion`、`agility`、`seeker`、`lock_quality`、`warhead` 全部 JSON 字段。锁定质量曲线起点 1km、幂次 3 是 `GameConfig` 常量；曲线终点直接取该导弹的 `seeker.range_km`；1 秒几何出界容忍是全局 `GameConfig.SEEKER_GEOMETRIC_TOLERANCE_SECONDS`；不再有 C 能力值或全局能力倍率，只有品控 q 与箔条因子缩放门限。
  - 保留了现有 6 秒动力段、4 秒 5G 僵直、20G/60°/s、12km 导引头、无 40 秒寿命上限、速度 500km/h 自毁（阈值在导弹 JSON）、近炸半径在导弹 JSON（当前0.2km）。
- 与旧版相比的可见行为差异只有：①油门变化率由 50%/s 改为全局 100%/s；②子弹生成点从机头前 8 像素改为飞机质点；③机炮命中判定明确为全局近炸半径 0.12km（与旧 12px 半径等效）；④机炮温度改由 `burst_duration_seconds`/`full_cool_seconds` 两个时长定义（当前换算回旧行为等价 2s/3s）；其余现行数值、雷达角度/距离、导弹与箔条规则均保持不变。

## 5. 升力限制与过载阻力（2026-12-21追加，已实装）

- 飞机 JSON 的 `flight` 使用 `lift_corner_speed_kmh`（当前606.8）与 `deep_stall_speed_kmh`（当前280）。**旧的 `stall_speed_kmh`/`stall_full_loss_speed_kmh` 与 `stall_authority()` 已删除，不再叠加线性失速权限。**
- 正常升力：`G_lift(v)=min(max_g, max_g×clamp(v/lift_corner,0,1)²)`；`_available_g_limit(v)=G_lift(v)`（v≥deep_stall_speed）。
- 深度失速（v<deep_stall_speed）：`deep_factor=(v/deep_stall_speed_kmh)^4`，`G_allow(v)=G_lift(v)×deep_factor`；`_update_heading()` 使用 `min(30°/s, G_allow(v)×g/v)` 再乘舵量。当前全舵示例：280km/h 1.916G/13.84°/s、270 1.541G/11.54°/s、260 1.228G/9.56°/s、250 0.971G/7.86°/s、220 0.451G/4.15°/s、200 0.255G/2.57°/s、150 0.045G/0.61°/s。
- 深度失速状态由 `FlightController` 共享，玩家与所有使用该飞控的未来 AI 飞机通用：`deep_stalled`、`deep_stall_time_remaining`、`is_deep_stalled()`、`get_deep_stall_time_remaining()`。进入条件 `speed<deep_stall_speed_kmh`；倒计时初值 **5秒**（GameConfig.DEEP_STALL_TIME_LIMIT_SECONDS），每次物理帧递减；倒计时归零调用现有 `destroy_aircraft()`，同帧只死亡一次。
- 恢复判定：速度≥`deep_stall_speed_kmh+10km/h` 并连续保持 **0.3秒** 才退出深度失速；中途掉回则0.3秒计时清零（仍处于失速）；退出时倒计时恢复5秒。处于临界速度以上、但未达到+10并保持0.3秒时仍算深度失速，警告和倒计时继续，但升力因子在该速度上为1（按升力曲线）。
- 警告文字：`StallWarning` 读取 `deep_stalled`/`deep_stall_time_remaining`，显示 `STALL : 5s`…`STALL : 1s`（整数秒向上取整，新增0–9、冒号、小写s字模）；按完整字符串宽度在战斗区水平中心重新居中，仍在 G-load 警告上方一行（中心上移48px）。现有±2px、35ms文本抖动保留。
- 视觉震颤：只旋转 `PlayerFighter/Visual` 子节点，视角/物理根节点/雷达/相机/质点碰撞不变；深度失速期间 `rotation=deg_to_rad(3°)×sin(TAU×16Hz×t)`（正弦、±3°、16Hz）；恢复后以18°/s平滑回0；死亡时清零。旧 `UiShake` 引用 `stall_speed_kmh` 已改为读取 `deep_stalled`，因此 HUD 组在原失速期间仍会震动。
- `_update_speed()` 的诱导阻力仍跟随实际过载：`turn_drag_multiplier=1+full_turn_extra_drag×(current_g/max_g)²`；深失速时实际G很低，拖拽项也相应变小；深失速的惩罚由升力衰减、警报与5秒死亡倒计时承担。
- 测试：270km/h进入失速，remaining≈4.983；285km/h仍滞留失速（低于290恢复线）；290km/h持续0.3秒后退出、remaining回到5；250km/h不恢复时5.017秒死亡、`destroyed`恰好一次；视觉旋转在±3°正弦范围内且根部rotation不变。
