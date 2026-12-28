# PixelBVR 本地分屏 PvP：单战斗世界 + 多镜头（2026-12-28）

## 从镜像架构改为一份世界

旧本地 PvP 左右各实例化一份 `main.tscn`：左世界权威模拟两机，右世界只是 P2 只读镜像，通过 `pvp_local_link.gd` + `pvp_battle_bridge.gd` 每物理帧传快照/输入。那有两份世界状态、两套模拟/对象和镜像桥。

新结构只有**一份真实战斗世界**：左视图包含完整 `main.tscn`（P1 = `PlayerFighter`，P2 = `EnemyFighter` + Enemy 武器管理器；P1 手控、P2 由本地输入直接驱动）。右视图只保留 P2 的相机、屏幕 HUD 和世界空间 HUD 绘制，不含第二架飞机、第二套雷达/导弹/机炮模拟，也不再需要快照或镜像输入桥。

本地分屏仍会进行两次相机渲染（分屏显示本身需要），但两次渲染来自同一个 `World2D`/同一份模拟；**没有第二份模拟世界**。LAN/联网模式仍按原来的本地世界 + 网络同步；本次未改 LAN。

## 场景结构

- `scenes/pvp_main.tscn` 的左右外视口仍是两个输出区域。
- 左视图 `Left/Viewport`：完整 `main.tscn`（共享战斗世界宿主）。
- 右视图 `Right/Viewport`：`main.tscn` 的 P2 HUD 外壳（根脚本置空、不作为独立战斗）。
  - 它的内部 `BattleView/BattleViewport` 与左侧内部 `BattleView/BattleViewport` 共享 `world_2d`；右侧相机成为同一世界的第二台相机。
  - 右壳 World 只保留 P2 的 `Camera2D`、`RadarRangeIndicator`、`RwrHud`、`CannonReticleHud`、`LockBearing`。
  - 右壳删除重复的世界模拟节点，以及 `BattleAudio`、`FlightWindAudio`、`UiAudio`、`HitchMonitor`、`AIDebugHud`、`PauseMenu`、`DeathMenu`、`BattleFeedback`。共享世界的左世界仍负责爆炸/世界反馈/P1 的 BattleAudio。
- 共享世界里新增：
  - `P2TargetTracker`（`target_tracker.gd`，player=P2、enemy=P1），供 P2 的锁定/小地图 HUD。
  - `P2WeaponSelection`（`weapon_selection.gd`，`accept_input=false`），P2 当前导弹/机炮选择；P1 的 `WeaponSelection` 保持 P1 专用。两者初始均为导弹。

## 右壳 HUD 重定向

右侧实例化时先把其所有脚本导出的 `NodePath` 从右世界映射到左世界的对应角色：

| 右壳原角色路径 | 指向共享世界的节点 |
|---|---|
| PlayerFighter | 左世界 EnemyFighter（P2） |
| EnemyFighter | 左世界 PlayerFighter（P1） |
| MissileManager | EnemyMissileManager（P2 的弹） |
| EnemyMissileManager | MissileManager（P1 的弹，作为 P2 的来袭） |
| CannonManager | EnemyCannonManager（P2 的炮） |
| EnemyCannonManager | CannonManager（P1 的炮） |
| TargetTracker | P2TargetTracker |
| WeaponSelection | P2WeaponSelection |
| ChaffField | 共享 ChaffField |

映射后的 NodePath 使用共享世界节点的绝对路径。右侧屏幕 HUD（Minimap、FlightReadout、LockHud、GLoadReadout、StallWarning、BoundaryWarningHud、DestroyedTargetNotice、WeaponSwitchNotice、UiShake、TouchControls、BattleFrame）保持在右输出壳中，各自读数读共享 P2/P1。`FlightReadout` 新增 `chaff_owner`（默认 `player`，P2 壳设 `ai`），因此 P2 看到自己的箔条数。

## 世界 HUD 的视口隔离

Godot 4.8 的 2D `Camera2D` 没有逐相机 cull_mask，不能把两台相机各自限制到不同世界 HUD 图层。实际实现使用：

- P1 世界 HUD（原始左世界节点）设置 `visibility_layer = 2`。
- P2 世界 HUD（右壳保留的四个节点）设置 `visibility_layer = 4`。
- 公共世界对象仍在默认层 1。
- 左内部战斗视口 `canvas_cull_mask = 1 | 2 = 3`。
- 右内部战斗视口 `canvas_cull_mask = 1 | 4 = 5`。

所以左右相机都渲染同一公共世界，但 P1 只看到自己的世界 HUD，P2 只看到自己的世界 HUD；屏幕 HUD 由各自外层视口独立绘制。

## 相机与视野

- 左/右各有一台 `CameraInertia`，默认分别跟随共享 P1、共享 P2，缩放保持原场景值约 3.3067，北向上不旋转。右侧相机目标重定向到共享 P2。
- Debug 模式下由 `DebugViewController` 同步切换：正常分屏 → 两相机看 P1 → 两相机看 P2 → 两相机看全图 → 正常分屏；详见 `design/debug_view.md`。
- HUD 布局沿用本地 PvP 的紧凑版：两边小地图 400×400、读数字号 5、P1 左上/P2 右上外侧；暂停层仍只有共享的一个，Esc 同样由 PvpMatch 处理。

## P2 本地输入（PvpP2Input）

- 新脚本 `scripts/pvp_p2_input.gd` 每个物理帧在 P2 更新前（priority=-100）直接向共享 `EnemyFighter` 调 `set_ai_control(steer, throttle_target, afterburner)`。
- P2 键位来自 `PvpConfig.bindings_for(1)`，默认 I/K/J/L、U 火、O 切换、P 箔条、H 装填；P2 的按键检测与旧本地 PvP 一致。
- 油门上下、加油门双按加力逻辑沿用旧 P2 输入；触屏的 P2 油门/FIRE 使用右壳 TouchControls 的实例本地标志（`local_throttle_up/down`、`local_fire_held`）；触屏转向通过共享 P2 的触摸航向字段计算。
- P2 触屏按钮在 `network_input_mode` 下发射 `network_action`，由 PvpP2Input 直接处理：
  - switch_weapon → `P2WeaponSelection.toggle_weapon()`，同步 P2 导弹/机炮模式；
  - chaff → `ChaffField.try_deploy_ai()`（P2 的 `ai` owner）；
  - reload → `EnemyCannonManager.request_manual_reload()`。
- P2 的导弹由 `EnemyMissileManager.try_fire_ai()` 发射，机炮由 `EnemyCannonManager.set_ai_fire_requested()` 请求；全部在同一世界模拟。
- TouchControls 新增 `player_override` 供右壳把活动判定/触屏转向指向共享 P2；右壳 P2 的 `EnemyFighter.ai_controlled=true`，但外部 P2 输入控制器仍可驱动它，右触屏活动检查在 `player_override` 存在时跳过 ai_controlled 拦截。
- `WeaponSelection` 新增 `accept_input` 导出，P2 选择器设 false，避免 P1 的 `switch_weapon` 同时切换 P2；P2 切换只由 PvpP2Input 触发。

## HUD 读数据接口补齐

共享后某些角色管理器互换了“玩家/敌方”身份，因此补了只读兼容接口：

- `EnemyCannonManager.get_cannon_state()`：与 `CannonManager` 同形状（ammo/max_ammo/heat/heat_capacity/reload_remaining/reloading/selected/bullet_count），供 P2 FlightReadout 用。
- `MissileManager.get_active_radar_threats()`：供 P2 RWR 从 P1 的普通导弹管理器读取来袭主动雷达弹。
- `MissileManager` 增加 `get_debug_status()`、`get_debug_lock_metrics()` 等只读调试兼容查询，供 P2 的 Debug 导弹读数。
- `EnemyMissileManager` 追加 `missile_fired` 兼容信号（并保留原 `enemy_missile_fired`），供 P2 UiShake 等监听发射；P2 的 UiShake 也由 PvpMatch 接线收到 P2 被机炮命中/击毁，以及 P1 被击毁时显示 P2 侧 `TARGET DESTROYED`。

## 反馈、暂停、结算与重赛

- P1 的 `BattleFeedback` 仍在左世界，负责共享世界的爆炸、P2 被击毁时左侧的 `TARGET DESTROYED`、P1 挨炮的震动等。
- PvpMatch 在 P1/P2 destroyed 时隐藏对应视口自己的四个世界标记，并补右侧失去的 UI 反馈（P1 被击毁 → 右壳 shake + `DestroyedTargetNotice.show_notice()`；P2 被击毁 → 右壳 shake；P2 cannon_hit_taken → 右壳 shake）。
- 胜负仍由共享世界的 P1/P2 alive 判定；5 秒后 PvpOverlay 结果层；REMATCH/CHANGE AIRCRAFT/MAIN MENU 的 deferred 防重入逻辑保持；重赛重载 `pvp_main.tscn` 重新创建一份共享世界与 P2 壳。
- 本地 PvP 专用镜像代码 `scripts/pvp_battle_bridge.gd` / `scripts/pvp_local_link.gd` 已不再使用并从仓库移除；LAN 的网络协议/`lan_battle.gd`/`lan_network.gd`/LAN 代理不受影响。

## 验证

- `tools/pvp_shared_world_test.gd` headless：`PVP_SHARED RESULT ALL PASS`，覆盖本地 PvP 只有一份 PlayerFighter/EnemyFighter 模拟、右视口共享左战斗 `World2D`、无 PvpBattleBridge、P2 自有的 tracker/WeaponSelection/瞄准路径、HUD 层级与 `canvas_cull_mask`、P2 触屏切弹/箔条/油门/发射、P2 箔条读数、Debug 四格循环与恢复分屏、单机 Debug 视角和全图缩放。
- `tools/ai_smoke_test.gd`：`AI_SMOKE RESULT ALL PASS`，确认 1v1 AI 无回退。
- 真实 OpenGL 渲染（NVIDIA）预览：
  - `design/pvp_shared_world_split_preview.png`（正常分屏，Debug 关闭）
  - `design/pvp_shared_world_debug_map_preview.png`（PvP 双方同步全图 + 固定像素 P1/P2 标记）
- 本轮未改 `project.godot` 版本、`updates.txt`、`release/`，也未重新导出 exe；本次是开发提交，发布流程仍按用户后续指令。
