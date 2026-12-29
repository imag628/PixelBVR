# PixelBVR 战斗 Debug 视角循环查看（2026-12-28）

## 目标与开关

- 只在 `GameSettings.debug_mode == true`（主菜单 `Ctrl+Shift+D` 的会话级 Debug 模式）时生效；普通模式没有任何额外相机节点或按键行为。
- **`V` 键单键循环查看视角**，忽略按键自动重复（echo）。不加入正式 Key Bindings / PvP Key Bindings 改键页，也不写入配置。
- 只改变本地相机与一个 Debug 信息叠加层；不改飞机操控、归属、HUD 数据、武器、雷达、AI 或对局状态。相机切换是纯本地行为。
- 每次进入/重开战斗都从正常视角开始；Debug 中途关闭时恢复场景原相机目标与缩放。

## 循环内容

### 单机 / LAN（一个战斗相机）

初始是本机正常视角；每按一次 V 前进一格：

`本机 → 另一位场上飞机（当前 1v1 为敌机）→ 全图 → 本机`

当前模式只列 `PlayerFighter` / `EnemyFighter` 两架；飞机列表写为可扩展的数组，未来更多飞机按传入顺序继续循环。

### 本地分屏 PvP（共享世界的两台相机）

四格循环：

0. 正常分屏：左相机跟随 P1、右相机跟随 P2
1. 左右两台相机都看 P1
2. 左右两台相机都看 P2
3. 左右两台相机都看全图
4. 回到正常分屏

只创建一个控制器（PvpMatch 根节点下），左右两半同步切换；P1 场景内的 MatchController 通过 `pvp_shared_world` meta 跳过单机控制器创建。

### 被查看飞机失效

- 循环时跳过已不在 / 已击毁的飞机视图。
- 正查看的飞机被击毁时**不再自动切走**：保留当前视图编号与镜头，不会在死亡瞬间跳到另一架飞机；只有玩家按 `V` 手动循环时才前进到下一有效视图（跳过已毁飞机，没有可用飞机时进入全图）。2026-12-29 按用户反馈移除原来的自动 `cycle_view()`。

## 镜头实现

- `scripts/camera_inertia.gd` 保留基线 `_base_target` 与 `_base_zoom`，新增仅调试用的：
  - `debug_follow(target)`：临时改为跟随指定飞机，立刻把相机中心吸附到该机并清零相机速度，之后沿用原本的弹簧/阻尼跟随参数。
  - `debug_overview(center, zoom_value)`：固定在指定中心和缩放，不再跟随任何飞机。
  - `restore_default_view()`：恢复原始 `target_path` 目标与场景缩放，重置相机速度。
- 切飞机与切回本机都是一次吸附，不横跨地图飞镜；相机保持 `ignore_rotation=true`，不随飞机旋转。
- 全图视角中心为 `GameUnits.MAP_CENTER`；按当前 `Camera2D` 所在视口的可见区域（`get_viewport().get_visible_rect().size`）适配整张 `GameUnits.MAP_SIZE`（100×100 km）：
  - `zoom = min(viewport.x / map.x, viewport.y / map.y) * (1 - 0.04 * 2)`
  - 四周各留 4% 边距。PvP 左右半屏各自根据自己的战斗视口尺寸计算。

## Debug 信息叠加层

- `scripts/debug_view_overlay.gd` 由控制器在每台相机的视口里创建 CanvasLayer（layer=50）叠加层：
  - 顶部居中显示 `DEBUG VIEW: <当前视角> [V]`；视角标签对单机为 `本机 / 敌机 / 全图`，对 PvP 为 `P1 / P2 / 全图` 等。放顶部居中以避开两侧 HUD（小地图右侧；P2 的小地图在右上方）。
  - 仅全图时绘制所有存活飞机的**固定像素大小**标记（外白圈 + 黑底 + 白心）和文字（`本机`/`敌机` 或 `P1`/`P2`）。因为全图缩放下机体不足一个像素，固定像素标记保证仍能看到位置。
- 叠加层不接收鼠标（`MOUSE_FILTER_IGNORE`），不参与任何战斗逻辑；Debug 关闭时隐藏。
- 在 PvP 的两台战斗相机都看同一目标时，两侧叠加层同步；全图时两侧都标出全部飞机。

## 涉及文件

- `scripts/debug_view_controller.gd`：视角列表、循环/跳过失效、死亡保留当前视图（不自动切走）、V 键处理、信息叠加层管理。
- `scripts/debug_view_overlay.gd`：Debug 标题与全图固定像素飞机标记。
- `scripts/camera_inertia.gd`：调试相机重定位/全图/恢复方法。
- `scripts/match_controller.gd`：单机/LAN 里仅在 Debug 开启且非 PvP 共享世界时创建控制器。
- `scripts/pvp_match.gd`：本地 PvP 根层创建唯一控制器并驱动左右两台相机。

## 验证与预览

- `tools/pvp_shared_world_test.gd` 覆盖：单机 Debug 开/关、`本机→敌机→全图→本机`、吸附目标/全图中心/适配缩放/恢复缩放；PvP 四格循环与恢复分屏；仅一个控制器。
- 真实渲染预览：
  - `design/debug_view_single_aircraft_preview.png`（单机敌机视角）
  - `design/debug_view_single_map_preview.png`（单机全图与标记）
  - `design/pvp_shared_world_split_preview.png`（PvP 正常分屏）
  - `design/pvp_shared_world_debug_map_preview.png`（PvP 两相机同步全图）
- 音效与白环相关规则不属本功能，仍按各自设计记录/后续处理。
