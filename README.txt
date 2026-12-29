PixelBVR v0.23
================

作者：imag
邮箱：chen_czy_mc@163.com

一个像素风、俯视视角的远距离 1v1 空战小游戏。

运行
----
- 64 位 Windows。
- 解压后直接运行 PixelBVR.exe，无需安装。
- 首次启动会在 exe 同目录自动生成 config 文件夹与 keybindings.cfg；使用相应模式时还会生成独立键位文件。

默认操作（Classic 1v1 / Quickstart）
-----------------------------------
- W / S：油门加 / 减
- A / D：转向
- 空格：开火
- F：切换导弹 / 机炮
- E：箔条
- R：装填
- Esc：暂停

键位可在 Settings → Key Bindings 中修改，也可以直接编辑 exe 同目录的 keybindings.cfg 后重启游戏。
Esc 与 Enter 是固定保留键，不能绑定给战斗操作。默认移动键为 W / S / A / D。

界面语言
--------
- 支持简体中文与 English，默认跟随系统语言；Settings → LANGUAGE / 语言 可切换。
- 菜单、HUD、触控按钮、任务结算、配置编辑器与错误提示均会随语言切换；部分新增词条仍在持续补齐。

当前内容
--------
- QUICKSTART：主菜单第一项，直接进入 Classic 1v1；双方机型各自从可用机型随机，
  AI 难度沿用上一次 Classic 1v1 的选择（默认 Realistic，记录在用户设置文件）。
- Solo → Classic 1v1：单人空战，玩家和 AI 的机型可分别从官方/自定义双栏列表选择，可面对四档敌机 AI。
- AI 难度：Arcade / Realistic / FullSim / ExPower。
- Solo → Classic → PVP：PC 独占本地双人分屏对战；设置页可选择 P1/P2 各自的官方/自定义机型。
- Settings：主音量滑块、窗口 / 全屏切换、TOUCH MODE 触屏转向开关、键位绑定子页。
- Aircrafts：CUSTOM / OFFICIAL 两页；可复制官方或自定义预设并编辑字段、删除自定义条目，官方条目只读。
- LAN 1v1：HOST / JOIN 局域网直连；官方配置校验、双方名称、官方飞机选择、完整主机权威空战、10 秒任务结算与双方 REMATCH。
- Debug（主菜单 Ctrl+Shift+D 开启调试模式后可见）：可使用 AI VS AI 双 AI 观战与各自的机型/难度选择，或进入 RADAR TEST 新雷达玩家端测试。安卓/安卓预览可在主菜单 3.5 秒内连点版本号 5 次，开启调试模式并直接进入 Debug 页（重启后恢复隐藏）。
- RADAR TEST 已接入玩家导弹与数据链：锁定四级后发射的导弹绑定该目标并持续接收数据链；支持多弹多目标；无四级时直飞并由自身主动雷达自主搜索；绑定目标失去跟踪 / 成为 GHOST 后断链，且不再重新接回。靶机无 AI，因此 Debug 页在选择 RADAR TEST 时不显示难度选项。
- Debug 查看视角时若被观察的飞机死亡，镜头保持当前视角，不再自动切到另一架；按 V 手动循环视角（跳过已毁飞机）。
- 战斗区为全屏，小地图和状态读数悬浮显示；PC 与安卓共用基础战斗 UI/触屏布局。
- 飞机不再使用尾焰贴图；尾迹为纯白粒子，随油门线性变化，加力时密度为 100% 油门的 1.5 倍；
  尾迹寿命 2.5–3.2 秒，生成半径 1.5，从飞机实际位置生成。
- 每局随机出生：Classic 1v1 玩家在左起 10km 竖线、AI 在右侧对称竖线随机出生；
  双方纵向间距不超过 50km，出生时朝向地图中心。PVP 与 LAN 也沿用该随机方式。
- PC 端告警环保持原始大小（参考屏幕半径 200px）；Android 端红/白告警环放大一倍（400px）。

单机 Classic 1v1 结算
---------------------
- 敌机死亡后等待 10 秒。
- 等待期间玩家死亡：进入 SPLASHED 死亡菜单，不显示任务结算。
- 10 秒结束且玩家存活：全屏任务结算，中央分两行显示 MISSION / ACCOMPLISHED。
- 任务结算按钮：REMATCH / MAIN MENU。
- AI VS AI 调试观战不启用该任务结算；PvP 使用自己的胜负结算。

本地双人 PVP（PC 独占）
----------------------
- 入口：Solo → Classic → PVP；Android 版隐藏该入口。
- 左右分屏：左半 P1 视角、右半 P2 视角；两个相机各自跟随本侧飞机且始终世界北向上。
- 两侧共享同一战斗状态与伤害结果；P1 在左视图权威模拟中，P2 在右视图为只读镜像。
- HUD：P1 小地图/状态栏靠左外侧，P2 靠右外侧；小地图 400×400，状态栏在下方。
- PVP 触屏为紧凑布局（缩放 0.85）：两侧各一套同朝向的油门 / 机炮等操作按钮，
  仅左半屏右上角有一个暂停按钮；Esc 也可打开共享暂停层。
- 键盘默认：
  P1：W/S 油门、A/D 转向、Space 开火、F 切换、E 箔条、R 装填。
  P2：I/K 油门、J/L 转向、U 开火、O 切换、P 箔条、H 装填。
- PVP 键位独立于单机键位，保存在 keybindings_pvp.cfg。PVP 设置页的
  PVP KEY BINDINGS 可可视化设置；重复键与 Esc/Enter 会被拒绝，也可 RESET DEFAULTS。
- 任一方飞机被击毁后等待 5 秒，显示 PLAYER 1 WINS / PLAYER 2 WINS；
  按钮：REMATCH / CHANGE AIRCRAFT / MAIN MENU。REMATCH 沿用同机型并重新随机出生。
- 暂停菜单：RESUME / REMATCH / MAIN MENU。

LAN 1v1
--------
- 进入 LAN 页先填写 YOUR NAME（最多 16 个字符，去除首尾空白；空名回退 HOST / CLIENT）。
- HOST A LOBBY 创建房间，JOIN LOBBY 填入主机 IP 与端口；连接需双方版本、LAN 协议与官方数据一致。
- 连接后的准备页显示双方名字：HOST 名字随大厅同步，Client 上报名字后由 Host 广播；
  本地玩家名字带 (YOU)，下面显示 HOST/CLIENT 角色。
- 大厅可选官方飞机、READY；双方 READY 后 Host 点击 START 开始。
- 完整 1v1 空战：Host 权威运行双方飞行、导弹、机炮、箔条、装填、命中、伤害和死亡；
  Client 上传飞行/武器输入并渲染 Host 快照。LAN 协议版本 2。
- 一方死亡后：胜方等待 10 秒再进入 MISSION ACCOMPLISHED 任务结算；败方进入 SPLASHED。
  若胜方在等待期间也死亡（双方都阵亡），则双方均显示 SPLASHED，不显示任务完成。
- LAN 结算/暂停/死亡菜单的 REMATCH：Host 或 Client 任一方点击都会请求 Host 开始新局；
  Host 选择新随机种子，双方保留机型并一起重载新战斗场景。LAN 中没有 CHANGE AIRCRAFT。
- MAIN MENU 会离开 LAN 房间；暂停菜单：RESUME / REMATCH / MAIN MENU。

暂停 / 死亡菜单
---------------
- 暂停菜单：RESUME / REMATCH / MAIN MENU。
- 阵亡菜单：SPLASHED，按钮 REMATCH / MAIN MENU；退出游戏请从主菜单的 EXIT 进行。
- 原各菜单中的 RESTART 已全部改名为 REMATCH。

触屏转向（Windows 触屏设备 / 安卓）
----------------------------------
- PC 端普通用户 Touch Mode 默认关闭；可在 Settings → TOUCH MODE 打开，开关状态会保存。
- Android 默认开启 Touch Mode。Android 版隐藏 Aircrafts / LAN / PVP 入口。
- 进入 Classic 1v1 后，战斗区为整个屏幕；点击/触摸以触点相对飞机位置的方向作为目标航向。
- 按住并拖动可连续更新目标；松手后保留最后的目标航向，飞机会继续转向并对准。
- 转向触点会显示一个白色圆圈指针（内部透明）：按住/拖动时跟随手指，松手后 1 秒线性淡出并消失；点按悬浮按钮不会产生该指针。
- 触点距飞机中心约 24px 内视为无方向死区；小地图/飞行读数等 HUD 直接悬浮在战斗区上，不拦截转向；触控悬浮按钮区域优先响应按钮。
- 键盘左右转向键可覆盖并清除当前触屏目标，切回键盘控制。
- 开启后鼠标按下/拖动也可用于桌面测试；其他操作可用触屏悬浮按钮，也仍可用键位。

触屏悬浮按钮（Touch Mode ON 时显示）
------------------------------------
- 屏幕左下：放大的上/下箭头圆角按钮（↑ 油门加 / ↓ 油门减），按住持续调节油门。
- 油门右侧竖排三个圆角按钮：CHAFF（箔条，上）、WEAPON（选择武器，中）、RELOAD（装填，下）。
- 屏幕右下：放大的圆形 FIRE（发射）。
  FIRE 按住时：机炮持续射击 / 导弹按冷却连续发射；CHAFF、SWITCH、RELOAD 点按一次触发。
- FIRE 正上方额外提供一个 CHAFF 圆角按钮（靠近右手拇指）。
- 屏幕右上：暂停按钮（两条竖线图标），点按打开暂停菜单。
- 支持多点触控：一根手指可在战斗区转向，同时其他手指可按住油门、FIRE 或点按其它按钮；每根手指独立跟踪。
- 悬浮按钮和圆圈指针都是透明的：黑色区域不遮挡后面的点阵、飞机、导弹等；按住按钮时整体平滑淡化到约 38% 不透明度，松开后恢复。
- 取消 Touch Mode、暂停或玩家阵亡时，悬浮按钮隐藏并清除按住状态；暂停恢复后重新显示（需重新按住按钮）。
- PVP 中双方各有一套同朝向按钮、各自半屏内独立响应，只有左半屏有暂停按钮；PVP 使用较紧凑按钮尺寸。
- RADAR TEST 与正式 Classic/Quickstart 单机的触屏雷达按钮（Touch Mode ON 时显示）：在 FIRE 左侧上下排列两个近正方形按钮，中文“切 / 锁”（英文 CYCLE / LOCK），分别对应雷达光标循环与锁定；PC 与安卓共用该布局。普通 PC 默认关闭 Touch Mode，安卓默认开启；Touch Mode 关闭时整块触屏界面隐藏。

菜单音效
--------
- 主菜单各可用选项、Solo 难度/START/BACK、Settings 的音量与开关切换、Back、Key Bindings 选项与 Back，
  在点击或 Enter/Space 确认/切换时播放与暂停菜单相同的菜单点击音效（ui_menu_click，−5dB）。
- 纯悬停/W-S 焦点移动保持静默；灰掉不可用项不发声；暂停菜单与阵亡菜单原本已有同一音效。

暂未开放
--------
- Classic NvN、Creative 模式
- ExPower 的机器学习尚未启用（当前为脚本 AI）
- Android 的 PVP / LAN（PC 独占）
- 正式 Classic / Quickstart 默认恢复旧版单目标雷达 + 旧 AI（旧 LockHud/RwrHud/TargetTracker、旧导弹跟踪）。新机制玩家雷达/AI 新雷达/多源 RWR 仅在调试页 Debug → NEW CLASSIC（新机制经典 1v1）中测试启用；RADAR TEST 仍为玩家新雷达 + 三靶机测试。NEW CLASSIC 沿用经典 1v1 的随机出生、玩家左/敌方 AI 右、机型与右侧 AI 难度选择及结算，但不默认启用，待测试无误后再决定作为正式模式。LAN / PVP 仍使用旧雷达逻辑；多目标 AI 主体、联机同步与 PvP P2 N/M、新雷达音效仍在后续。

手动修改飞机 / 导弹配置
------------------------
- 编辑 exe 同目录 config/aircraft.json：飞机飞行性能、导弹挂载数量、机炮、雷达、RWR、箔条等。
- 编辑 exe 同目录 config/missiles.json：导弹动力、机动、导引头、质量品控、战斗部等。
- 也可以在游戏内 Aircrafts 页选择 CUSTOM 条目编辑；官方条目不可直接改，需 COPY AS CUSTOM。
- 修改前请备份；保存为 UTF-8 的合法 JSON，然后完全退出并重启游戏。
- 不要修改 schema_version 或默认条目 id（f35a_current / aim_120d）。
- 如果 JSON 写坏：游戏会回退到内置默认配置，在 config/config_errors.txt 写明原因，
  并在主菜单底部显示红色 CONFIG ERROR。
- 字段中文说明可在游戏内 Aircrafts → CONFIG 页查看；完整字段说明/示例见项目仓库的 config/README.txt（发布包不再附带该说明文件）。
- 飞机配置已移除 visual.exhaust_sprite；visual.afterburner_trail_rate 表示 100% 油门时的尾迹密度，加力时为 1.5 倍；尾迹寿命（2.5–3.2 秒）与生成半径为全局参数。

键位文件
--------
- keybindings.cfg：Single Classic 1v1 / Quickstart / LAN 使用的键位；可在 Settings → Key Bindings 中修改，保存立即写回。
- keybindings_pvp.cfg：本地 PVP 的独立 P1/P2 键位；可在 Solo → Classic → PVP → PVP KEY BINDINGS 中可视化设置，
  也可直接编辑后重启游戏；首次进入 PVP 时自动生成。
- 手动改动后请重启游戏生效；Esc / Enter 为系统保留键，不能绑定给其他操作。

发布包内文件（干净发布包）
------------------------
PixelBVR.exe              游戏程序（单文件，已内嵌资源）
README.txt                本说明
updates.txt               更新日志（新版本在最前）
LICENSE                   项目 MIT 许可证
licenses/Godot-LICENSE.txt   Godot Engine 许可声明

首次启动/使用模式时自动生成（不属于发布包）
------------------------------------------
keybindings.cfg           单机/LAN 键位绑定（可编辑）
keybindings_pvp.cfg       PVP 独立键位（进入 PVP 或设置 PVP 键位时生成）
config/aircraft.json      飞机配置默认副本（可编辑）
config/missiles.json      导弹配置默认副本（可编辑）
config/config_errors.txt  仅配置错误时生成
user://settings.cfg       主音量/全屏/触屏模式等用户偏好（位于系统用户目录）

发布包不包含玩家偏好或自定义配置；上述文件由游戏首次运行时自行生成，
不会覆盖 exe 同目录已有的键位文件或 config/*.json。

更新日志见 updates.txt。
