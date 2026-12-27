# PixelBVR 主菜单设计（逐级讨论记录）

> 状态：**选项结构已定（2026-12-25），一级主菜单首版已实装**；美术、字体、最终标签语言、动画、具体子页面后续再定。
> 讨论原则：逐级确定；先选项结构，美术最后定。

## 一级：主菜单（Main Menu）

按以下顺序/项目列出 5 个选项（名称暂按讨论用英文小写记录，最终显示标签与大小写后面统一）：

1. **quickstart** — 可用；直接进入一局 Classic 1v1（双方机型各自随机、AI难度沿用上次 Classic 1v1 选择）。(2026-12-26 新增)
2. **solo** — 可用；进入单人游戏流程（classic/creative、1v1难度等）。
3. **lan** — **置灰、不可用**；未来局域网联机预留入口，现阶段仅占位显示。
4. **aircrafts** — **置灰、不可用**；未来游戏内创建/修改飞机、导弹配置的预留入口，现阶段仅占位显示。
5. **debug** — **仅在调试模式开启时显示且可用**（2026-12-26 新增）；进入 Debug 专属页（当前含 `AI VS AI` 与 `BACK`）。调试模式关闭时整项隐藏，SETTINGS/EXIT 自动上移。
6. **settings** — **已开放可用**（2026-12-25 实装）；进入设置页，含主音量、窗口/全屏、TOUCH MODE、键位绑定子页。
7. **exit** — 可用；退出游戏（是否加确认框后续定）。

### 已确认的占位规则

- `lan` 与 `aircrafts` 先作为**可见但灰掉**的主菜单选项保留；不可被选中/激活，不进入子页面、不弹出“功能未开放”提示（是否提示后续可再定），也不隐藏。
- 可用项：`quickstart / solo / settings / exit`；调试模式开启时额外有可用的 `debug`。`lan / aircrafts` 始终置灰。`debug` 仅在调试模式开启时出现。
- 当前只确定选项结构；菜单是否支持鼠标/键盘、默认选中哪项、标签最终是英文还是中文、像素美术与布局都不在本轮决定范围。
- 主菜单为独立于局内暂停菜单、阵亡菜单的顶层入口；局内返回主菜单与退出确认等后续结合实际实现再细化。

## 二级：solo（单人游戏）

### 模式层级

solo 下分两大模式类别：

1. **classic** — 当前的全局游戏规则（经典规则）；含两种模式入口：
   - **1v1** — **目前只开放这一项**，可用、可选择。
   - **NvN** — 未来多机/多单位模式，**置灰、不可用**，现阶段仅预留入口。
2. **creative** — 未来设计的创意娱乐模式，**置灰、不可用**，现阶段仅预留。

> 注：这里的“creative 类别”与主菜单的 `aircrafts` 入口不是同一项；`aircrafts` 是未来游戏内创建/修改飞机导弹配置的预留入口，creative 是未来娱乐玩法模式的预留类别。后续若两者功能有交叉再讨论。

### 布局结构（先定结构，美术后续）

- **屏幕左侧**：显示模式选项列表/层级（classic 及其下的 1v1、NvN，以及 creative）。
  - `1v1` 为可用项；`NvN` 与 `creative` 灰掉。
- **屏幕右侧**：选中一个可用模式（当前即 `classic → 1v1`）后，右侧出现：
  - **双方机型选择**（玩家方与 AI 方各一项；具体机型列表/是否允许相同/是否置灰后续定）；
  - **AI 难度选项**（具体展示方式、默认档、参数说明后续定）；
  - **开始按钮**位于**右下方**。
- 当前只确定选项结构与大致分栏位置；页面标题、图标、字体、按键操作、默认选中项、右侧面板具体排布、开始按钮是否需确认、creative/NvN 后续开放条件等仍未定。

## 局内菜单（暂停 / 阵亡）

已确定把局内暂停菜单和阵亡菜单中的 **exit 替换为 main menu**（不再在局内直接提供“退出游戏”入口）：

- **暂停菜单**：继续（Resume）/ 重新开始（Restart）/ **Main Menu**；原 EXIT 去掉。
- **阵亡菜单**：重新开始（Restart）/ **Main Menu**；原 EXIT 去掉。
- 退出整个游戏的操作只在主菜单的 `exit` 项提供。
- 返回主菜单的具体行为（是否二次确认、联机时是否禁用/改为离开房间、从主菜单再进 solo 的状态重置）在后续实现阶段细化；**局内暂停/阵亡菜单的 MAIN MENU 替换已实装（2026-12-25 晚）**：点击后解除暂停并延迟切回 `res://scenes/main_menu.tscn`，不再提供直接退出。
- 实装预览：[pause_menu_preview.png](pause_menu_preview.png)（选中 MAIN MENU）、[death_menu_preview.png](death_menu_preview.png)（选中 MAIN MENU）。

## 实装记录（2026-12-25 第一版）

- 新增 `scenes/main_menu.tscn` / `scripts/main_menu.gd`；`project.godot` 的 `run/main_scene` 已改为 `res://scenes/main_menu.tscn`。启动游戏先进入主菜单，不再直接进入战斗。
- 画面：黑色背景，左上大号像素标题 `PIXELBVR` 与下方小字版本 `v0.2`；左侧纵向排列 `SOLO / LAN / AIRCRAFTS / SETTINGS / EXIT`。
- 可用项：`SOLO`、`SETTINGS`、`EXIT`；置灰不可选：`LAN / AIRCRAFTS`。默认选中 `SOLO`，选中项前有 `>` 标记；支持鼠标点击/悬停以及键盘上/下、W/S、Enter/Space；灰掉项会被键盘导航跳过，点击无效。
- `SOLO` 当前为临时直达：直接载入 `res://scenes/main.tscn` 的正式单人战斗，使用默认 Realistic 难度；待 solo 页面施工后替换为二级页。`EXIT` 当前直接退出游戏（确认框尚未定/未加）。
- 预览截图：[main_menu_preview.png](main_menu_preview.png)。美术占位阶段使用自制 5×5 像素字体；背景图、图标、hover 动效与最终字体均未定。
- 主菜单背景（2026-12-25 加入，密度按用户要求×2）：全屏**灰色点阵**。点大小仍与局内 `WorldFeatures` 在镜头 `zoom=3.3066667` 下的背景尘埃一致——50%灰 `#808080`、点径约 6.613 逻辑像素（2 世界像素×zoom）；间距由330.667减半为约 **165.333 逻辑像素**（0.5km×100×zoom），即局部密度为原来的2倍。每次进入主菜单随机取一个方向（0–360°）和速度（当前 8–22 逻辑像素/秒），点阵以循环平铺方式匀速平移；初始相位也随机。仅点阵，不含局内红色边界斜纹/边框。

> 告警环装饰：2026-12-25 曾尝试白色旋转跟踪扇环 + 随机暗红导弹告警装饰（后整体放大1.3倍并加厚/加宽），用户认为观感不好；已全部移除（场景节点、`scripts/menu_warning_ring.gd` 及文档/绘制记录）。当前主菜单只保留灰色漂移点阵、标题与菜单，不再有任何告警环。

## solo 页实装记录（2026-12-25）

- `SOLO` 主菜单项不再直接进入战斗，改为进入 solo 二级页（同一 `main_menu` 场景内切换页面；背景点阵/标题/版本/返回主菜单保持不变）。
- 左侧模式结构：`CLASSIC` 标题下有 `1V1`（可用、当前选中，带 `>`）与 `NVN`（灰掉）；`CREATIVE` 整项灰掉；左下方 `BACK` 返回主菜单。`NVN`/`CREATIVE` 点击无效。
- 右侧区域：`PLAYER AIRCRAFT` 与 `AI AIRCRAFT` 两个机型选择器，当前都只显示唯一机型 `F-35A`，两侧 `<`/`>` 箭头为禁用灰；`AI DIFFICULTY` 下列出 `ARCADE / REALISTIC / FULLSIM / EXPOWER`，默认选中 `REALISTIC`（带 `>`）；右下方有带边框的 `START` 按钮。
- 交互：鼠标点击右栏难度切换；点击 START 开始战斗；点击 BACK 或按 Esc/Backspace 返回主菜单；在 solo 页按 W/S 或上/下键循环切换难度，Enter/Space 开始战斗。选中难度会写入 `GameConfig.selected_ai_difficulty_index` 并传入正式对局（测试：点击/切换后进入战斗的 EnemyAI 难度正确匹配，例如 FullSim）；CLI `--ai-difficulty` 仍优先。
- 预览截图：[solo_menu_preview.png](solo_menu_preview.png)。当前仍是结构占位阶段：机型列表只有一项、箭头灰掉；hover 只有文字变亮/START 底色变化；字体、颜色、间距与图标美术后续调。

## settings 页实装记录（2026-12-25）

- 主菜单 `SETTINGS` 已启用；进入设置页后只包含以下功能：
  1. **MASTER VOLUME**：横向滑块，可鼠标拖动/点击轨道，或键盘 `←→ / A D` 每次调整5%；右侧显示百分比（`%` 字形已补）。0%时静音Master总线，其它值按线性→dB写入 `AudioServer` Master音量。
  2. **DISPLAY MODE**：`WINDOWED / FULLSCREEN` 切换按钮；鼠标点击、Enter/Space 或左右键切换。使用 `DisplayServer.window_set_mode`；headless测试环境不改窗口。
  3. **KEY BINDINGS**：无边框文字行，与主菜单同样使用左侧白色 `>` 箭头表示选中/焦点；点击或Enter进入独立键位绑定子页。
  4. **BACK**：返回主菜单；Esc/Backspace 同样返回。键盘↑↓/W S在设置项间移动焦点。
- 设置持久化（`scripts/game_settings.gd`，`class_name GameSettings`）：主音量 `[audio] master_volume` 与全屏 `[video] fullscreen` 保存在 `user://settings.cfg`；**键位保存在游戏同目录的 `keybindings.cfg`**（发布版=exe同目录；开发时=项目根目录，`scripts/game_paths.gd` 解析）。`keybindings.cfg` 首次启动自动生成，内容是易读的键名（如 `fire="Space"`、`move_up="W"`），可手动编辑并重启，也会由键位子页修改即时写回。旧版 `user://settings.cfg` 中的 `[bindings]` 在 `keybindings.cfg` 不存在时会自动迁移。启动时由主菜单 `_ready()` 加载、应用音量/显示/键位；游戏脚本直接启动时也会 `ensure_actions()` 补齐战斗动作。改音量拖动中实时生效，松开鼠标保存；键盘每次调整即保存；显示与键位修改即保存。默认移动键现在是单键 W/S/A/D（原 Up/Down/Left/Right 备用方向键不再同时默认绑定，可在键位文件或子页中改键）。
- **键位绑定子页**（`Page.KEYS`）：列出8个战斗操作及当前键，右侧带边框键值框：
  - `THROTTLE UP` 默认 W（原项目还带 Up 方向键）
  - `THROTTLE DOWN` 默认 S（还带 Down）
  - `STEER LEFT` 默认 A（还带 Left）
  - `STEER RIGHT` 默认 D（还带 Right）
  - `FIRE` 默认 SPACE
  - `SWITCH WEAPON` 默认 F
  - `CHAFF` 默认 E
  - `RELOAD` 默认 R
  底部显示固定不可改：`PAUSE ESC FIXED`、`CONFIRM ENTER FIXED`。
- 交互：鼠标点击一行或Enter/Space进入“PRESS A KEY”捕获状态；按任意键绑定，若与其它可重绑操作冲突则交换键位；**Esc/Enter/小键盘Enter永远保留，不可绑定给其它功能**；捕获时按Esc取消（不绑定）、Enter被忽略。↑↓/W S或鼠标移动行焦点；Esc/Backspace/点击BACK返回设置页；未进键位子页不能修改。
- 战斗键位统一走InputMap动作：`move_up/down/left/right`、`fire`、`switch_weapon`、`chaff`、`reload`。CannonManager/MissileManager/ChaffField/WeaponSelection 已从硬编码按键改为对应动作；PauseMenu仍固定Esc、菜单确认/取消仍固定Enter/Esc。
- 预览截图：[settings_menu_preview.png](settings_menu_preview.png)、[keybindings_menu_preview.png](keybindings_menu_preview.png)。
- 测试：键盘调音量到95%（−0.446dB）；拖动轨道到37%；全屏状态切换；FIRE捕获J成功；Esc取消/Enter忽略/直接设置Esc返回false；RELOAD←W时与THROTTLE UP交换成功；最后恢复默认并验证。

### 2026-12-26 新增：TOUCH MODE 开关

- Settings 页在 `DISPLAY MODE` 与 `KEY BINDINGS` 之间新增 **TOUCH MODE** 行：左侧文字，右侧为滑动开关（白底黑字 `ON` 滑块在右 / 深色白字 `OFF` 滑块在左）；焦点在此时左侧显示白色 `>`，与主菜单选中方式一致。
- 鼠标点击开关、键盘 Enter/Space 或左右键切换；设置焦点顺序变为：0 主音量、1 显示模式、2 TOUCH MODE、3 KEY BINDINGS、4 BACK（键盘上下限相应更新）。开关状态保存到 `user://settings.cfg` 的 `[controls] touch_mode`，下次启动沿用。
- 预览：[settings_menu_preview.png](settings_menu_preview.png)（OFF）、[settings_touch_on_preview.png](settings_touch_on_preview.png)（ON）。
- 战斗中的触屏转向行为见 [README.md](../README.md) 文件位置章节；输入在 `scripts/match_controller.gd`，目标航向控制/AI不受影响（仅玩家且 Touch Mode ON 时生效）。
- 触屏悬浮按钮（2026-12-26 后续）：`TouchControls`（`scripts/touch_controls.gd`）在 Touch Mode ON、玩家存活且未暂停时显示：左下上下箭头圆角矩形油门加减；右下大圆形 FIRE，周围圆角矩形 CHAFF / SWITCH / RELOAD；右上两竖条暂停键；多点触控独立跟踪手指索引，转向与按钮可同时按住。预览：[touch_controls_preview.png](touch_controls_preview.png)。
- 触屏透明/指针/按下淡化（2026-12-26 晚）：按钮填充改为低透明度（idle alpha0.08、pressed0.20）且边框/文字可透出背景；按住时该按钮按 `PRESSED_FADE_TARGET=0.38`、`PRESSED_FADE_SPEED=6` 平滑淡化，松开恢复1.0；转向触点显示半径38px白环（无填充），拖动跟随、松手1s线性淡出移除。菜单音效：主菜单 `MenuClickAudio` 使用与暂停/阵亡菜单相同的 `ui_menu_click.ogg`、−5dB；各选项点击/确认/切换时播放，悬停与W/S焦点移动静默。
- QUICKSTART（2026-12-26 晚）：主菜单第一项、默认选中；直接进入 Classic 1v1。双方机型独立从 `GameConfig.get_aircraft_ids()` 随机（当前仅 `f35a_current`）；玩家/AI 选中 ID 分别写入 `GameConfig.selected_player_aircraft_id / selected_ai_aircraft_id`，由 `match_controller._enter_tree()` 应用到双方 `aircraft_id` 与玩家 CannonManager。AI难度读取 `GameSettings.last_classic_1v1_difficulty_index`（`user://settings.cfg` `[gameplay] last_classic_1v1_difficulty`，默认 REALISTIC/1）；Solo 难度切换/开始与 Quickstart 开始均保存；主菜单现为 QUICKSTART/SOLO/LAN/AIRCRAFTS/SETTINGS/EXIT 六项。预览 [main_menu_preview.png](main_menu_preview.png)。
- 调试模式（2026-12-26 晚）：主菜单顶层按 **Ctrl+Shift+D** 切换本次运行的 `GameSettings.debug_mode`（默认 OFF，不落盘、重启必为 OFF，同进程返回主菜单/重开保持）。开启时版本号下方显示橙色 `DEBUG MODE ON`（预览 [main_menu_debug_preview.png](main_menu_debug_preview.png)）；主菜单新增灰掉的 `DEBUG` 项（AIRCRAFTS 与 SETTINGS 之间），专属页面未开放。局内 `AIDebugHud` 与 `EnemyMissileReadout` 仅在 debug_mode ON 时可见/绘制，关闭时均隐藏。
- 修正（2026-12-26 晚）：**DEBUG 选项只在调试模式开启时显示**；调试模式关闭时该项完全不绘制、不可悬停/点击（`_button_rect` 返回屏外），`_visible_item_indices()` 用于显示与导航顺序，SETTINGS/EXIT 自动上移两项；开启时按正常7项显示，DEBUG 仍置灰。普通主菜单预览 `main_menu_preview.png`（六项，无 DEBUG），开启调试预览 `main_menu_debug_preview.png`（七项，DEBUG 灰显 + 橙色 DEBUG MODE ON）。
- AI VS AI / Debug 页（2026-12-26 晚）：调试模式开启时 DEBUG 选项启用（白字），进入 Page.DEBUG：`DEBUG` 标题、`AI VS AI`（默认选中）、`BACK`，支持鼠标/键盘/确认点击音；预览 `debug_page_preview.png`。`AI VS AI` 使用随机可用机型与上次 Classic 1v1 难度进入 `GameConfig.ai_vs_ai_mode=true` 的战斗，双方均为 AI（左侧 PlayerFighter 挂同一 EnemyAI 并注入 player 侧 manager/chaff owner，右侧仍 EnemyFighter）；观战沿用现有相机/HUD（左槽位视角），触屏悬浮按钮/鼠标转向自动隐藏。预览 `ai_vs_ai_preview.png`。正常 Solo/Quickstart 启动会清除该标志。
- AI VS AI 双栏选择（2026-12-26 晚）：Debug 页右侧为 `LEFT AI` / `RIGHT AI` 两栏，每栏各有 `AIRCRAFT` 与 `DIFFICULTY` 的 `< 值 >` 循环选择器；左侧保留 `AI VS AI`（默认焦点0）与 `BACK`（焦点6），右下 `START`（焦点5）。焦点顺序 0..6；鼠标点箭头或值区、键盘 W/S 移动焦点、A/D 调值、Enter/Space 确认并播放点击音；单机型时左右箭头置灰。`_debug_left/right_aircraft_index` 从可用 `GameConfig.get_aircraft_ids()` 循环；左机型→`selected_player_aircraft_id`，右机型→`selected_ai_aircraft_id`；左难度→`GameConfig.selected_player_ai_difficulty_index`（左 AI），右难度→`selected_ai_difficulty_index`（右 EnemyFighter）；`_begin_battle(right, false)` 不写回上次 Classic 1v1 难度。两栏默认均继承上次 Classic 难度和默认机型，页内选择在本局/本次菜单内保留。预览 `debug_page_preview.png`（示意 Left FullSim / Right ExPower）。
