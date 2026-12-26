# PixelBVR — v0.12

**版本标注：第三个面向用户的发布版（QUICKSTART、触屏操作/悬浮按钮与指针、菜单点击音效，并隐藏局内调试信息显示）**

- 版本号：**v0.12**
- 快照日期：**2026-12-26**（Asia/Shanghai）
- 作者：**imag**；邮箱：**chen_czy_mc@163.com**
- 面向用户的更新日志：`updates.txt`（只在用户明确说“作为新版本打包”时在**最前面**加入新版本条目，当前顺序 v0.11 → v0.1）
- 参考构建：`builds/windows/PixelBVR.exe`，导出时间 2026-12-26 16:59:33（v0.12），SHA-256 `543E2DFF879A3F5703AFF9AC87C12DA2DF82E5264A9E69068169E92772843457`
- 发布包：`release/PixelBVR_v0.12_windows_x64.zip`（38,235,464 bytes），SHA-256 `8B343E2F725F774FD86A571410D42D5C8729CE303F26CE22BD000F1B45A2BA83`；内含 `PixelBVR.exe / README.txt / updates.txt / keybindings.cfg / config/{aircraft.json,missiles.json,README.txt} / licenses/Godot-LICENSE.txt`，已解压运行校验通过；`release/SHA256SUMS.txt` 记录 v0.12 与 v0.11 的 ZIP 校验值。旧 `release/PixelBVR_v0.11_windows_x64.zip`（38,214,986 bytes，SHA-256 `20DBAE8B8191013B4B5FDA1F4357327693B89D891185A3A180367F9B73019801`）仍保留。
- 前序快照：`backups/PixelBVR_v0.1_pre_ai_implementation_2026-12-25.zip`（开始实装 AI 前的当前版本，ZIP SHA-256 `772BD397B881B4503CF66C6F20D242CBAE11FF6238756F9EC44DC080CBF72B83`）
- 更早基线：`backups/PixelBVR_v0.0_pre_ai_2026-12-20.zip`（保持不动）

> 备份文件名中的 `v0.1` / `v0.0` 是开发期快照编号，与面向用户的 v0.1 发布号无关；用户版本号从当前构建起重新计为 v0.1，后续按用户打包指令递增。

## 此版本的状态

- **敌机 AI 已实装**：`EnemyFighter` 改为继承与玩家相同的 `FlightController`，由 `EnemyAI` 输出转向/油门/加力意图；飞行动力学、升力限制、深度失速、边界和油门变化率与玩家共用同一套代码。
- 已实装四档脚本参数：**Arcade、Realistic、FullSim、ExPower**（ExPower 目前用脚本参数，机器学习延后）。
- 已实装：D 作为大状态切换去抖；索敌/作弊提示；偏好距离计算；导弹进攻、补射、控距、侧对站位；机炮提前量/误差/修正/热量门控；3km 格斗终局；三九、反向逃逸、`D_escape/T_safe` 预计算、箔条轮次；安保最高优先（边界预警返内、深失速改直加速）；敌机自动机炮和正式开局满挂载。
- 默认难度为 **Realistic**；可用用户参数 `-- --ai-difficulty=Arcade|Realistic|FullSim|ExPower` 与 `-- --ai-seed=整数` 覆盖（种子0为随机）。
- 调试 HUD：左侧栏底部显示 AI 难度/状态、待切换与 D 倒计时、告警数、导弹/有效数、枪法误差/咬住、热量门控、偏好距离与预计算逃逸参考。
- 主菜单已实装：主菜单（solo/lan/aircrafts/settings/exit，lan/aircrafts 置灰）、solo 页（classic 1v1 可选/NvN 置灰、creative 置灰、双方机型 F-35A、四档 AI 难度、START）、settings 页（主音量滑块、窗口/全屏、键位绑定子页、设置持久化；Esc/Enter 保留不可重绑）。
- 当前 1v1 出生（`scripts/match_controller.gd`）：每局在玩家 x=10km 竖线和对称的 AI x=90km 竖线上随机取 y（8–92km安全范围），双方纵向间距≤50km；出生朝向地图中心；每次进入战斗/重开重掷。原固定 `(8,92)/(92,8)` 出生不再作为正式出生。
- 用户可编辑配置（v0.11 起）：`config/aircraft.json`、`config/missiles.json` 实际读取游戏目录（发布版 exe 同目录，开发版项目根目录）的 `config/`；首次启动自动从内嵌默认值生成外部副本，编辑后重启生效；无效/缺必需 id 的外部件回退内嵌默认值并写 `config/config_errors.txt`，主菜单底部显示红色错误提示；用户说明见 `config/README.txt`。`scripts/game_paths.gd` 解析游戏目录，`scripts/game_config.gd` 负责加载/校验/回退。
- 键位文件：`keybindings.cfg` 放在游戏同目录，首次启动自动生成，内容为可读键名（`fire="Space"` 等）；UI 改键即时写回，可手动改并重启；旧 `user://settings.cfg` 的 `[bindings]` 会在新文件不存在时迁移；主音量/全屏仍在 `user://settings.cfg`。Esc / Enter / 小键盘Enter 保留，不可绑定。默认移动键为单键 W/S/A/D（原方向键备用不再默认同时生效）。
- START 闪退修复（v0.11）：原因是在 START 的鼠标/键盘处理中同步调用 `change_scene_to_file()` 释放主菜单后仍调用 `get_viewport().set_input_as_handled()`，导出版在原生层访问冲突（0xC0000005）。修复为 `_start_battle()` 加 `_battle_start_pending` 防重入，并用 `call_deferred("_finish_battle_start")` 延迟到输入处理结束后再切场景；鼠标点击先标记输入已处理。已在导出版复现（旧行为退出码 0xC0000005）并对修复后用相同鼠标点击路径的测试 exe 验证存活超过12秒、正常进入战斗；最终构建日志无错误，AI 冒烟全通过。临时命令行复现入口已移除。
- 局内菜单（v0.11）：暂停菜单 `RESUME / RESTART / MAIN MENU`，阵亡菜单 `RESTART / MAIN MENU`；原 EXIT 去掉，退出游戏只在主菜单。MAIN MENU 会解除暂停并延迟切回 `res://scenes/main_menu.tscn`。新增暂停/阵亡菜单预览图 `design/pause_menu_preview.png`、`design/death_menu_preview.png`；headless测试确认两种菜单点击 MAIN MENU 后当前场景为 MainMenu 且 paused=false，无脚本错误。
- 触屏模式（2026-12-26，尚未计入 updates.txt、尚未打新版本发布包）：Settings 新增 `TOUCH MODE` 滑动开关（ON/OFF，保存在 `user://settings.cfg` 的 `[controls] touch_mode`）；战斗区触摸/点击以“触点相对战斗区中心的方向”作为世界目标航向，按住拖动持续更新、松手保留目标；中心24px死区、战斗区外忽略、鼠标按下/拖动可作桌面等价输入，键盘左右键可覆盖并清除触屏目标。`match_controller.gd`处理输入，`flight_controller.gd`新增触摸目标航向控制（满舵误差16°、死区0.5°）；AI与触屏关闭时行为不变。预览 `design/settings_menu_preview.png`（OFF）、`design/settings_touch_on_preview.png`（ON）。测试：点击/拖动/松手/死区/区外/鼠标模拟/键盘覆盖/设置持久化均通过；从北向东90°约5秒收敛至0.49°并稳定。注意：`release/` 内仍是此前已发布的 v0.11 包，未包含本项改动。
- 触屏悬浮按钮（2026-12-26，尚未发版）：新 `scripts/touch_controls.gd`（主场景 `TouchControls`，HUD 之上、暂停/阵亡菜单之下）与 `scripts/touch_input_state.gd`。Touch Mode ON 且玩家存活/未暂停时显示：左下上下箭头圆角矩形油门加减（按住持续）；右下大圆形 FIRE（按住=机炮持续/导弹按冷却）；FIRE 周围圆角矩形 CHAFF / SWITCH / RELOAD（点按一次）；右上两竖条暂停键（打开 PauseMenu）。支持多点触控：每根手指索引独立映射按钮，转向手指独立；一指转向同时另一指按 FIRE/油门或其它按钮；重复手指按同一按钮不重复触发单发按钮，全部松开才释放按住。暂停/阵亡/关闭 Touch Mode 自动隐藏并重置按住状态。已测试多指转向+FIRE+油门同时、重复触指释放、箔条/切武器/装填/暂停按钮、鼠标点击落在按钮不误触发转向、OFF 时隐藏；AI 冒烟全通过，导出版无界面启动日志无错误。预览 `design/touch_controls_preview.png`。注意：`release/` 仍是旧 v0.11 包，未包含触屏改动。
- 触屏观感 + 菜单音效（2026-12-26 晚，尚未发版）：TouchControls 透明化：待机填充 alpha0.08、按下0.20，边框/文字半透明，可透出背景点阵/飞机/导弹；按住按钮整体平滑淡化到0.38（约0.13s），松开以6/s速度恢复；转向触点新增白色圆环指针（半径38、线宽4、无填充），拖动跟随，松开1秒线性淡出移除，按钮触摸不出现指针。`main_menu.gd` 新增 `MenuClickAudio`（`ui_menu_click.ogg` −5dB，与暂停/阵亡菜单相同音源/音量），主菜单可用选项、Solo 难度/1V1/START/BACK、Settings 滑块按下/键盘步进/Display 与 Touch Mode 切换/Key Bindings 入口/Back、Key Bindings 行/开始捕获/成功绑定/Back 均在确认或切换时播放；悬停和纯 W/S 焦点移动、灰掉项保持静默。START/EXIT 延迟约0.12秒让点击音播完。测试：指针创建/拖动跟随/1s淡出、按钮按下淡化/松开恢复、多指转向+FIRE+油门、重复触指、箔条/切武器/装填/暂停、鼠标按钮区防误触、OFF隐藏、主菜单点击音播放均通过；AI 冒烟全通过，导出版启动日志无错误；预览 `design/touch_controls_preview.png`。
- QUICKSTART（2026-12-26 晚，尚未发版、尚未计入 updates.txt）：主菜单第一项（SOLO 前，默认选中）点击/Enter 直接进入 Classic 1v1。双方飞机独立从 `GameConfig.get_aircraft_ids()` 随机选择（当前仅 `f35a_current`，所以目前双方 F-35A；以后 JSON 增加机型即进入随机池）；`GameConfig.selected_player_aircraft_id / selected_ai_aircraft_id` 经 `match_controller._enter_tree()` 应用到玩家/AI `aircraft_id` 和玩家 CannonManager。新增 `GameSettings.last_classic_1v1_difficulty_index`（`user://settings.cfg` 的 `[gameplay] last_classic_1v1_difficulty`，默认 1=Realistic）；Solo 难度鼠标点击/W-S切换及每次 Classic 1v1 开始都保存；Quickstart 读取上次难度。Solo START 仍重置双方为默认 f35a_current。主菜单现为 QUICKSTART / SOLO / LAN(灰) / AIRCRAFTS(灰) / SETTINGS / EXIT。测试：Quickstart 使用保存的 ExPower 难度直接进战斗、Solo 选 FullSim 后记录并下次加载、额外 JSON 机型 `test_aircraft` 选中后应用到玩家/AI/CannonManager、Quickstart 在双机型配置下从可用ID选取并传入战斗节点（14项通过）；AI 冒烟全通过，导出版启动日志无错误。预览 `design/main_menu_preview.png`。
- 调试模式（2026-12-26 晚，尚未发版、尚未计入 updates.txt）：新增 session-only `GameSettings.debug_mode`（默认 false，不写入 settings.cfg；每次全新进程重置 false，同一次运行内跨菜单/重开保持）。主菜单顶层按 **Ctrl+Shift+D** 切换开关，播放菜单点击音；开启时版本号下方显示橙色 `DEBUG MODE ON`（预览 `design/main_menu_debug_preview.png`）。主菜单在 AIRCRAFTS 与 SETTINGS 之间新增 `DEBUG` 选项，目前 `enabled=false` 置灰，专属页面未开放；主菜单现共7项 QUICKSTART/SOLO/LAN(灰)/AIRCRAFTS(灰)/DEBUG(灰)/SETTINGS/EXIT（`design/main_menu_preview.png` 已更新）。局内 `AIDebugHud` 与 `EnemyMissileReadout` 只在 debug_mode ON 时可见并绘制，OFF 时实际 `visible=false` 且 `_draw` 直接返回。测试12项通过：默认关闭、单按D/Ctrl+D无效、Ctrl+Shift+D切换开/关、不写设置、模拟重启重置为OFF、debug关时两调试读数隐藏、开时显示、再关隐藏；AI 冒烟全通过，导出版启动日志无错误。
- 调试选项可见性修正（2026-12-26 晚）：**DEBUG 选项只在调试模式开启时显示**。关闭时整项隐藏且不可命中（`_button_rect` 屏外），主菜单为 QUICKSTART/SOLO/LAN(灰)/AIRCRAFTS(灰)/SETTINGS/EXIT 六项，SETTINGS/EXIT 自动上移（`design/main_menu_preview.png` 已更新为无 DEBUG 的正常主菜单）；开启时显示第7项 DEBUG（仍灰显，专属页面未开放，`design/main_menu_debug_preview.png`）。`_visible_item_indices()` 统一控制绘制/悬停/点击/键盘导航的显示顺序。已验证 OFF→ON→OFF 时列表与按钮矩形正确切换，DEBUG 关闭时 rect 在屏外，AI 冒烟全通过，导出版启动日志无错误。
- 尚未完成：ExPower 的机器学习训练/接入；LAN/aircrafts 及 settings 以外的菜单预留项；详尽手工试玩调参。
- 备份：v0.1 是开始实装 AI 前的冻结快照；v0.2 及后续以本版本文件/构建为准。
