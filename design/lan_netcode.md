# LAN 1v1 客端平滑与飞行预测（2026-12-31）

## 原问题

`scripts/lan_battle.gd` 原先只有 30Hz 快照，Client 每个物理帧都把同一个快照坐标直接写入飞机、导弹和炮弹。主机本地模拟是 60Hz，而客端的受控飞机/敌机位置每 33ms 跳一次，没有缓冲与插值；这会让客端看起来卡顿，即使网络 RTT 很低。Client 输入原先也是 30Hz。

## 当前实现（快照插值）

- **主机权威不变**：Host 仍以 `SNAPSHOT_INTERVAL = 1/30 s` 构建并发送完整快照；伤害、命中、武器、导弹与结算仍全部由 Host 决定。Client 的武器/伤害模拟仍保持关闭，不产生独立伤害。
- **Client 双快照插值**：`LanBattle` 保存上一帧与当前快照；收到新快照时旧当前变 previous、新快照变 current，`_client_snapshot_age` 清零。在每个 60Hz 物理帧用 `alpha = age / (1/30)` 混合，飞机位置 lerp、朝向 `lerp_angle`（跨 ±π 走最短路）、速度/油门/G 读数为 lerp；离散字段（alive/state/radar_locked/missile_count 等）立即采用当前快照。飞机死亡时直接采用当前快照，不插值。
- **导弹代理插值**：按快照里的 `id` 配对 previous/current 导弹，对位置与朝向 lerp；新出现的导弹从当前位置开始，上一快照中已消失的导弹不延续。代理仍驱动 RWR/导弹告警的现有逻辑。
- **炮弹外推**：`LanClientEffects` 在 30Hz 新快照之间用 `position + velocity * age` 预测炮口/曳光线头，`get_ticks_msec()` 上限外推 `0.08 s`；新快照会重置基准并把预测对齐回权威位置。仅视觉，不参与命中判定。
- **输入 60Hz**：`INPUT_INTERVAL = 1/60 s`，Client 的 steer/throttle/afterburner/fire 以更细的采样发给 Host；Host 仍在自己的物理帧应用最新输入。
- **离散状态按新快照更新**：Client 武器/机炮弹药/热量、箔条云与剩余数只在新快照到达时应用一次，减少每帧重复解析大型字段的开销。

## 客户端飞行预测

- **本地预测自己的飞机**：Client 的 `PlayerFighter` 继续使用 `FlightController` 的同一套飞行物理运行。`LanBattle` 每物理帧在 PlayerFighter 之前把当前 `_client_steer_intent()` / `_client_throttle_target` / `_client_afterburner` 通过 `set_ai_control()` 注入，并设 `network_prediction_enabled=true`、`ai_controlled=true`。因此本地按键立即推动飞机，不再等待 Host 快照开始移动；Host 的对应远端飞机用同样的 AI 控制接口消费 Client 输入，两条路径的飞行模型一致。
- **预测不取得权威权**：`network_prediction_enabled` 时 `FlightController` 只执行油门/转向/航向/速度/位置与本地尾迹，跳过深度失速倒计时、边界伤害、雷达锁定更新和 debug 装弹快捷键；这些生死/状态仍由 Host 快照决定。Client 的所有武器/机炮/箔条管理器继续停用，导弹伤害不会在本地结算；玩家被 Host 判死时快照调用 `destroy_aircraft()` 并停止预测。
- **快照校正**：每张新快照仍会同步 Client 的离散权威字段（state、radar_locked、target_in_cone、missile_count、max_missile_count、deep_stalled、deep_stall_time_remaining、in_boundary_zone、boundary_time_remaining）。第一张快照完整应用位置/姿态/速度。之后只在预测位置与 Host 快照相差 **>24 世界像素** 或朝向相差 **>8°** 时，把位置/姿态/速度/油门/加力/current_g 完整拉回当前 Host 状态；普通 RTT 下 Host 状态自然比本地预测旧，不会每张快照把预测拉回。阈值偏差用于吸收丢输入或意外分歧。
- **敌方与抛射物仍插值**：Client 不预测敌方飞机；`host` 飞机继续用双快照插值，导弹代理按 id 插值，炮弹曳光按速度外推最多 80ms。客户端的 RWR/被导弹告警仍使用权威快照与代理。
- **输入发送**：Client 仍 60Hz 发送输入包；如底层处于 `OfflineMultiplayerPeer`（测试/无连接）则跳过 RPC 发送，避免误报。LAN 协议版本和网络载荷结构未改（仅快照中的 Client 飞机不再由 Client 端直接回写显示）。

## 验证与边界

- `tools/lan_interpolation_test.gd` → `LAN_INTERP RESULT ALL PASS`：60Hz 输入间隔、飞机位置/朝向/速度/油门/G 中点插值、discrete 字段取当前、±π 最短路、死亡直接当前、导弹按 id 配对、新导弹当前帧、过期导弹剔除、炮弹 50ms 外推与 80ms 上限。
- `tools/lan_prediction_test.gd` → `LAN_PREDICT RESULT ALL PASS`：真实无网 Client 场景挂载 `LanBattle`；冻结 Host 快照时按住 `move_right`，Client 预测机立即转向并继续前进（旧实现会一直不动）；把 Host 位置改到相差 4000px 后 Client 数帧内回到权威位置；Host 快照把 `alive=false` 后 Client 立即停止预测。该场景同时通过 `LAN_INTERP`。
- 预测输入响应实测图：`design/lan_client_prediction_preview.png`（冻结 Host 快照，按住 `move_right` 10 个物理帧：旧客端始终 0°，新客端从第 1 帧开始转向，10 帧累计约 0.79°；该小角度只用于证明本地输入已生效，绝对大小受当前 steer 斜率与飞机速度影响）。
- 无网假 Client 场景送入相差 1000px 的玩家/敌方快照：旧双快照插值实测 `player_x=[1000,1500,2000]`、`enemy_x=[9000,8500,8000]`，不再单帧瞬移。
- 边界：这是**阈值校正的飞行预测**，不是完整输入确认/回放系统；没有输入序列 ack、服务端历史回放或位置回滚。Host 权威状态与本地预测的自然延迟差由阈值容忍，明显分歧才回退。敌方飞机、导弹与抛射物仍保持插值/外推，不预测敌方飞行。若后续要对高 RTT 或高丢包优化，可再引入带序号的输入确认与回放。
- 不改 LAN 协议版本、机型池、旧雷达/旧导弹分支与公开 release 包。
