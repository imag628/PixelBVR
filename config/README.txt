PixelBVR 手动修改 JSON 配置说明
================================

可以在主菜单进入 AIRCRAFTS 页面，点击列表中的飞机或导弹进入 CONFIG 页修改参数；
也可以直接编辑本文件夹里的两个 JSON 来调整飞机与导弹。

游戏内 CONFIG 编辑
------------------
- 在 Aircrafts 页点击条目（或按 Enter）进入 CONFIG-<名称> 页面；每项左侧显示 JSON 参数名与中文说明，右侧框内显示当前值。
- 点击右侧数值框修改；布尔项点击即可在 true / false 之间切换；Enter 确认当前输入到草稿。
- 修改后必须点击右下角 APPLY 才会写入本文件夹的 JSON 并立即生效；直接 BACK、Esc 退出会丢弃未 Apply 的修改。
- id 为只读字段，不能在 CONFIG 页修改；数值超出允许范围或格式错误会标红并拒绝 APPLY。
- 以下手动编辑 JSON 的说明仍然适用；手动改完文件后仍需完全退出并重新启动游戏才会生效。

官方 / 自定义配置
------------------
- 游戏内置 `official/aircraft.json` 与 `official/missiles.json` 是只读的官方预设，供官方联机/LAN规则使用；本地 `config/` 用于单机自由编辑。
- Aircrafts 页面分成两页：进入时默认显示 CUSTOM（只列本地非官方条目），右下按钮（或 Tab 键）可切换到 OFFICIAL（只列内置官方条目）并切回；中下方显示当前页。条目不再显示 OFFICIAL/CUSTOM 徽标。
- 鼠标悬停在飞机/导弹框上会自动选中该框并让它成为当前焦点框；**只有当前焦点列中被选中的一个框**右端显示按钮：CUSTOM 页为 DELETE / COPY，OFFICIAL 页只有 COPY（鼠标悬停高亮也只作用于当前被指向的那个具体按钮）。DELETE 第一次点击会变成 CONFIRM，再点一次才真正删除自定义条目；COPY 会创建新自定义副本并进入编辑。
- 官方条目进入 CONFIG 后全部字段只读，右下按钮为 COPY AS CUSTOM；点击后复制为新的自定义条目并进入编辑（CONFIG 页没有 C 快捷键）。复制成功后自动回到 CUSTOM 页并选中新条目。
- 复制出的 ID 自动加 `_custom` 后缀（重名时递增 `_custom_2` 等），显示名自动追加 CUSTOM，写入本地 `config/`，原官方条目不受影响。
- 自定义条目可正常编辑数值并点击 APPLY 保存。修改官方条目的战斗数值后，该本地条目会显示为 CUSTOM；仅修改 description / display_name / visual 不影响战斗数值判定，仍显示为官方。
- 之后的 LAN / 官方联机只读取内置 official 数据，不会读取或信任本地自定义修改。

文件位置
--------
- config/aircraft.json  ：飞机飞行性能、导弹携带数量、机炮、雷达、RWR、箔条
- config/missiles.json  ：导弹动力、机动、导引头、质量品控、战斗部
- 这两个文件与 PixelBVR.exe 放在游戏同目录的 config 文件夹中。
  （首次启动如果文件不存在，游戏会自动生成默认文件。）
- 手动修改保存后，请完全退出并重新启动游戏才会生效；通过 CONFIG 页 APPLY 则立即生效。

编辑规则（请先备份）
--------------------
1. 请保持标准 JSON 格式：双引号、逗号、方括号/花括号配对，文件保存为 UTF-8。
   可以使用记事本、VS Code 等文本编辑器；不要用会改变 JSON 结构的工具另存为 Word/PDF。
2. 不要修改/删除以下必需项，否则该文件会被判为无效并回退内置默认值：
   - 顶层 "schema_version": 1
   - aircraft.json 的 "aircraft" 数组及 "id": "f35a_current"
   - missiles.json 的 "missiles" 数组及 "id": "aim_120d"
3. 当前 Classic 1v1 里玩家和 AI 都使用 f35a_current 的数值，所以修改它会同时影响双方。
   两架飞机的导弹由 f35a_current 的 loadout.missile_id 指定，默认是 "aim_120d"。
4. 可以新增额外条目或新的 id（保留上面必需项），也可以把 loadout.missile_id 指向 missiles.json 中新增的
   导弹 id；但当前机型下拉只有 F-35A，菜单还不能直接选择新增的飞机型号。
5. 如果 JSON 写坏、缺少文件或缺少必需 id，游戏会：
   - 使用 exe 内置的默认配置继续启动；
   - 在本文件夹生成 config_errors.txt，写明哪一项出错；
   - 主菜单底部显示红色 CONFIG ERROR 提示。
   按 config_errors.txt 修正后重启游戏，错误文件会自动消失。

常用字段与单位
--------------
单位默认：速度/加速度 km/h、km/h/s；距离 km；角度 deg；时间 s；过载 g。

aircraft.json
- display_name / description：显示名称与描述（当前主菜单机型标签暂固定显示 F-35A）。
- flight.ab_top_speed_kmh：加力极速（km/h）；flight.dry_top_speed_kmh：干推极速。
- flight.empty_ab_acceleration_kmh_s：空挂加力加速度（km/h/s）。
- flight.max_g：最大过载；flight.lift_corner_speed_kmh：升力拐点速度。
- loadout.max_missile_count：每局携带导弹数量。
- loadout.missile_id：使用 missiles.json 中哪个导弹 id。
- loadout.full_load_mass_increase：满挂载质量增加系数（内部乘数）。
- loadout.full_load_ab_top_speed_kmh：满挂载后的加力极速。
- cannon.max_ammo：机炮备弹；cannon.fire_rate_per_second：射速（发/秒）。
- cannon.burst_duration_seconds / full_cool_seconds / reload_seconds：连射时长/冷却/装填时间。
- cannon.muzzle_speed_kmh：炮口速度；cannon.bullet_lifetime_seconds：子弹寿命；cannon.damage_per_hit：机炮单发伤害。
- defense.hit_points：机体血量（官方F-35A=100）；开局/重生回满，被机炮命中时按攻击方的 damage_per_hit 累计扣减，归零立即击毁，整局不自动回血。
- rcs：目标 RCS 质量系数（无量纲，默认1.0，范围0.05–5.0）。只影响新多目标雷达的跟踪质量：`required_dv = 基础门限/(rcs×箔条因子)`；越高越容易跟踪/锁定，越低越难。不改变搜索距离/半角或一级发现范围；旧LAN/PvP雷达不使用该Δv门限。
- radar.search_range_km / radar.search_half_angle_deg / radar.required_dv_min_kmh / radar.required_dv_max_kmh / radar.track_seconds / radar.drop_seconds：雷达搜索距离、半角、跟踪质量门限上下限（km/h，距离曲线起点固定1km、终点=search_range_km、幂次固定3）与升二级/低质量降一级的连续时长（秒）。
- countermeasures.chaff_charges：每轮箔条发数；chaff_replenish_seconds：自动补充间隔（秒，0 可关闭补充）。

missiles.json
- propulsion.power_seconds：发动机工作时间；boost_acceleration_kmh_s：推进加速度。
- propulsion.drag_coeff：阻力系数；self_destruct_speed_kmh：自毁速度阈值。
- agility.turn_g_normal / turn_g_deadtime：正常/末段可用过载（g）。
- agility.turn_deadtime_seconds：进入末段前的有效时间；turn_rate_cap_deg_s：转向速率上限。
- agility.lift_corner_speed_kmh：升力拐点速度；turn_drag_c：诱导阻力系数。
- seeker.range_km：导引头作用距离；search_half_angle_deg / track_half_angle_deg：搜索/跟踪半角。
- lock_quality.quality_roll_min / quality_roll_max：发射时每发随机品控 q 的范围（当前 0.8–1.2）；q 线性缩放门限（q 越低，所需 Δv 越高）。旧的 C 能力值字段已删除。
- lock_quality.required_dv_min_kmh / required_dv_max_kmh：主动追踪在近端（1km）和远端（seeker.range_km）的**直接实际门限上下限**（km/h），以 q=1、无箔条为基准；门限曲线 = 下限 + (上限-下限)×x³，再除以（q×箔条因子）。每型导弹分别配置，不是全局固定值。
- warhead.fuse_radius_km：近炸引信半径；warhead.proximity_fuse_enabled：是否启用近炸引信。

示例：把雷达搜索距离从 40km 改成 45km
--------------------------------------
在 aircraft.json 的 f35a_current → radar 里修改：
  "search_range_km": 45.0,

示例：把导弹导引头作用距离从 12km 改成 15km
--------------------------------------------
在 missiles.json 的 aim_120d → seeker 里修改：
  "range_km": 15.0,

更多字段含义可参考游戏内设计文档（面向开发者）；上面列出的是最常改的字段。

附：键位文件 keybindings.cfg（位于游戏根目录，不在 config 文件夹内）
--------------------------------------------------------------------
首次启动时会自动在 PixelBVR.exe 同目录生成 keybindings.cfg，可用记事本直接修改。
示例：
  [bindings]
  move_up="W"
  fire="Space"
  chaff="E"

可改的 8 个操作：move_up、move_down、move_left、move_right、fire、switch_weapon、chaff、reload。
键名使用 Godot 按键名（例如 W、Space、Up、Shift、F1、Kp Enter）。
Esc、Enter、小键盘 Enter 为固定保留键，不能绑定给战斗操作；手动写成这些键会被拒绝并回退默认值。
修改后重启游戏生效；也可以在 Settings → Key Bindings 子页修改，保存会立即写入这个文件。
