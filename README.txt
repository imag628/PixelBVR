PixelBVR v0.13
===============

作者：imag
邮箱：chen_czy_mc@163.com

一个像素风、俯视视角的远距离 1v1 空战小游戏。

运行
----
- 64 位 Windows。
- 解压后直接运行 PixelBVR.exe，无需安装。
- 首次启动会在 exe 同目录自动生成 config 文件夹与 keybindings.cfg。

默认操作
--------
- W / S：油门加 / 减
- A / D：转向
- 空格：开火
- F：切换导弹 / 机炮
- E：箔条
- R：装填
- Esc：暂停

键位可在 Settings → Key Bindings 中修改，也可以直接编辑 exe 同目录的 keybindings.cfg 后重启游戏。
Esc 与 Enter 是固定保留键，不能绑定给战斗操作。
默认移动键为 W / S / A / D。

当前内容
--------
- QUICKSTART：主菜单第一项，直接进入 Classic 1v1；双方机型各自从可用机型随机，
  AI 难度沿用上一次 Classic 1v1 的选择（默认 Realistic，记录在用户设置文件）。
- Solo → Classic 1v1：单人空战，玩家和 AI 的机型可分别从官方/自定义双栏列表选择，可面对四档敌机 AI。
- AI 难度：Arcade / Realistic / FullSim / ExPower。
- Settings：主音量滑块、窗口 / 全屏切换、TOUCH MODE 触屏转向开关、键位绑定子页。
- Aircrafts：CUSTOM / OFFICIAL 两页；可复制官方或自定义预设并编辑字段、删除自定义条目，官方条目只读。
- LAN（第一阶段）：支持 HOST / JOIN 直连，校验游戏版本与官方配置哈希，并在大厅选择官方飞机、同步 READY 状态；完整联机对战同步尚未开放。
- Debug（主菜单 Ctrl+Shift+D 开启调试模式后可见）：可使用 AI VS AI 双 AI 观战与各自的机型/难度选择。
- 战斗区为全屏，小地图和状态读数悬浮显示；PC 与安卓共用放大后的战斗 UI/触屏按钮布局。
- 飞机不再使用尾焰贴图；尾迹为纯白粒子，随油门线性变化，加力时密度为 100% 油门的 1.5 倍。
- 每局随机出生：玩家在左起 10km 竖线、AI 在右侧对称竖线随机出生；
  双方纵向间距不超过 50km，出生时朝向地图中心。
- 暂停菜单：RESUME / RESTART / MAIN MENU。
- 阵亡菜单：RESTART / MAIN MENU；退出游戏请从主菜单的 EXIT 进行。

触屏转向（Windows 触屏设备）
----------------------------
- 在 Settings → TOUCH MODE 打开开关（ON）；开关状态会保存，下次启动沿用。
- 进入 Classic 1v1 后，战斗区为整个屏幕；点击/触摸以触点相对飞机位置的方向作为目标航向。
- 按住并拖动可连续更新目标；松手后保留最后的目标航向，飞机会继续转向并对准。
- 转向触点会显示一个白色圆圈指针（内部透明）：按住/拖动时跟随手指，松手后 1 秒线性淡出并消失；点按悬浮按钮不会产生该指针。
- 触点距飞机中心约 24px 内视为无方向死区；小地图/飞行读数等 HUD 直接悬浮在战斗区上，不拦截转向；触控悬浮按钮区域优先响应按钮。
- 键盘左右转向键可覆盖并清除当前触屏目标，切回键盘控制。
- 开启后鼠标按下/拖动也可用于桌面测试；其他操作可用触屏悬浮按钮，也仍可用键位。

触屏悬浮按钮（Touch Mode ON 时显示）
------------------------------------
- 屏幕左下：放大的上/下箭头圆角按钮（↑ 油门加 / ↓ 油门减），按住持续调节油门。
- 油门右侧竖排三个放大的圆角按钮：CHAFF（箔条，上）、SWITCH（切换武器，中）、RELOAD（装填，下）。
- 屏幕右下：放大的圆形 FIRE（发射）。
  FIRE 按住时：机炮持续射击 / 导弹按冷却连续发射；CHAFF、SWITCH、RELOAD 点按一次触发。
- FIRE 正上方额外提供一个 CHAFF 圆角按钮（靠近右手拇指）。
- 屏幕右上：放大的暂停按钮（两条竖线图标），点按打开暂停菜单。
- 支持多点触控：一根手指可在战斗区转向，同时其他手指可按住油门、FIRE 或点按其它按钮；每根手指独立跟踪。
- 悬浮按钮和圆圈指针都是透明的：黑色区域不遮挡后面的点阵、飞机、导弹等；按住按钮时整体平滑淡化到约 38% 不透明度，松开后恢复。
- 取消 Touch Mode、暂停或玩家阵亡时，悬浮按钮隐藏并清除按住状态；暂停恢复后重新显示（需重新按住按钮）。
- 悬浮按钮只在触屏模式显示，不遮挡原键盘操作；鼠标仍可在战斗区模拟转向（测试用），但鼠标不代替触摸按钮。

菜单音效
--------
- 主菜单各可用选项、Solo 难度/START/BACK、Settings 的音量与开关切换、Back、Key Bindings 选项与 Back，
  在点击或 Enter/Space 确认/切换时播放与暂停菜单相同的菜单点击音效（ui_menu_click，−5dB）。
- 纯悬停/W-S 焦点移动保持静默；灰掉不可用项不发声；暂停菜单与阵亡菜单原本已有同一音效。

暂未开放
--------
- LAN 完整联机对战（当前只有直连、官方配置校验与大厅 READY 流程）
- Classic NvN、Creative 模式
- ExPower 的机器学习尚未启用（当前为脚本 AI）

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
- 飞机配置已移除 `visual.exhaust_sprite`；`visual.afterburner_trail_rate` 表示 100% 油门时的尾迹密度，加力时为 1.5 倍；尾迹寿命（2.5–3.2 秒）与生成半径为全局参数。

键位文件 keybindings.cfg
------------------------
- 位于 exe 同目录，可用记事本直接编辑（例如 fire="Space"）。
- 也可以在 Settings → Key Bindings 中修改，保存会立即写回该文件。
- 手动改动后请重启游戏生效；Esc / Enter 保留，不能绑定给其他操作。

发布包内文件（干净发布包）
------------------------
PixelBVR.exe              游戏程序（单文件，已内嵌资源）
README.txt                本说明
updates.txt               更新日志（新版本在最前）
LICENSE                   项目 MIT 许可证
licenses/Godot-LICENSE.txt   Godot Engine 许可声明

首次启动自动生成（不属于发布包）
------------------------------
keybindings.cfg           键位绑定（可编辑）
config/aircraft.json      飞机配置默认副本（可编辑）
config/missiles.json      导弹配置默认副本（可编辑）
config/config_errors.txt  仅配置错误时生成
user://settings.cfg       主音量/全屏/触屏模式等用户偏好（位于系统用户目录）

发布包不包含玩家偏好或自定义配置；上述文件由游戏首次运行时自行生成，
不会覆盖 exe 同目录已有的 keybindings.cfg 或 config/*.json。

更新日志见 updates.txt，例如 v0.11 相对 v0.1 的改动。
