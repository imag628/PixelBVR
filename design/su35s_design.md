# Su-35S 官方机型设计（2026-12-30）

状态：**已加入官方机型池并可实际出战，专属 188×188 高清贴图已接入**（`assets/sprites/player_su35s.png`）。`R-77-1` 与 `AIM-120D` 的专属 100×132（4倍）高清 boost/glide 贴图均已接入，旧的25×33导弹贴图已删除。

## 定位

重型双发、超机动制空机。强调低速指向、瞬时转弯、加速与载弹量，代价是持续机动耗能快、雷达搜索距离较短、超音速波阻与转弯阻力高。官方配套武器为 R-77-1。

## 飞机参数（official/aircraft.json → su35s）

| 模块 | 参数 |
|---|---|
| 名称 | `id=su35s`，`display_name=Su-35S`，说明“双发重型超机动制空机” |
| 外观 | 专属 `res://assets/sprites/player_su35s.png`（188×188，1-bit 纯白/透明）；尾迹密度15 |
| 动力 | 空挂加力加速度58 km/h/s；干推极速1200；空挂加力极速1850；`wave_drag_coeff=0.35` |
| 机动 | `max_g=11`、升力角点450、低速转向上限38°/s、`full_turn_extra_drag=5.8`、深失速230、操纵速率2.4 |
| 挂载 | 10发、`missile_id=r77_1`、满挂增重15%、满挂加力极速1700 |
| 耐久 | 140血；机炮单发伤害25；不自动回血 |
| 机炮 | 3发/秒、35发、连射3秒过热（9发）、满热冷却3.5秒、装填12秒、炮口2900 km/h、弹寿命3.3秒 |
| 雷达 | 搜索40km、半角100°、质量门限50/400 km/h、升二级3秒、降级3秒 |
| 箔条 | 20发、每6秒补1发 |

波阻临界速度为全局1250 km/h。按当前参数，空挂加力600→1000约7.99秒、600→1500约21.38秒；空挂满加力满舵持续速度约844 km/h；满挂加力（含15%增重、阻力倍率约1.293）600→1000约9.64秒、1000→1300约9.30秒。

## R-77-1（official/missiles.json → r77_1）

| 模块 | 参数 |
|---|---|
| 名称 | `display_name=R-77-1`，短程高机动主动雷达空空导弹 |
| 外观 | 专属 `r77_1_boost.png` / `r77_1_glide.png`（100×132，4倍画布）；`world_scale=0.09`（初版0.15→半尺寸0.075→回调放大20%；当前为旧导弹世界占地的60%）、`tail_offset_px=58`、`trail_rate=25` |
| 动力 | 工作5秒、加力加速度800 km/h/s、阻力系数2.4×10⁻⁵、自毁500 km/h |
| 机动 | 常态26G、僵直期6G/2.5秒、角速度上限65°/s、升力角点600 km/h、转弯阻力3.0 |
| 导引头 | 10km、自主搜索半角20°、跟踪半角60° |
| 锁定质量 | 品控q 0.9–1.1、所需Δv门限80–300 km/h、低质量宽限2.5秒 |
| 战斗部 | 近炸半径0.2km、启用近炸 |

700 km/h初速、240Hz直线到500 km/h自毁：熄火速度约3881 km/h、最大直线射程约27.11 km；AIM-120D同条件约3651 km/h、34.51 km。

## R-77-1 专属4倍高清精灵（2026-12-31）

- 参考：`design/reference/candidates/r77_1/r77_1_longitudinal_views_white.jpg` 第3张的上方亮色侧视（机头朝右，左侧侧视组）。脚本：`tools/art/build_r77_1_hd.py`。
- 做法：按亮度和蓝白差从网格背景中提取上方侧视轮廓，旋转90°使机头朝上，以弹体轴线左右镜像对称，再缩到16×96可见弹体；放到100×132（旧25×33的4倍）画布中央，纯白/透明、无渐变。保留参考中的细长锥形鼻、圆柱弹体、中段弹翼和尾部格栅翼横条；侧视里格栅尾只呈极细横条，按4倍像素密度加粗到4px保证可读。
- 两态：`r77_1_glide.png` 纯白轮廓（660白像素）；`r77_1_boost.png` 同弹体+尾部16px高暗红(#8B0000)渐变尾焰（+82红像素），延续AIM-120D两态约定。两者bbox分别(42,19)-(57,113)/(42,19)-(57,129)，画布100×132，轴心居中。
- 兼容：`missile.gd`的`visual.world_scale`可选（统一后默认0.09）；R-77-1初版用0.15与旧导弹同世界占地，按用户“导弹太大、缩小一半”反馈改为0.075，之后再按“回调一点，比现在放大20%”改为**0.09**，当前画布/可见尺寸为已退役1x导弹的60%（半尺寸的1.2倍）。`visual.tail_offset_px`可选（统一后默认58），使尾迹锚点随缩放从尾焰位置发出。官方、本地、构建条目同步；AIM-120D也已按同规范制作，旧1x图已删除。
- 验证：`tools/r77_1_hd_sprite_test.gd` → `R77_1_HD RESULT ALL PASS`（100×132、RGBA8纯白+红焰、660/82像素、对称、bbox、缩放、tail offset、两态一致、AIM改用新图/新默认）。实机：`design/r77_1_hd_ingame_preview.png`、`r77_1_hd_ingame_crop.png`；素材预览：`design/r77_1_hd_draft_preview.png`。

## AIM-120D 专属4倍高清精灵（2026-12-31）

- 参考：用户另一会话最终渲染 `aim_120d_side_silhouette_rot45.png`，已复制到项目 `design/reference/aim120d_rot45_silhouette.png`。来源是战雷客户端 `content/base/res/aces.grp` 的 `us_aim_120d_missile` 模型，绕纵轴滚转45°后由 Blender 正交渲染成2000×400纯黑底/纯白影；原游戏文件未修改。
- 脚本：`tools/art/build_aim120d_hd.py`。提取白色剪影（去掉黑底）、裁到1836×224、逆时针旋转90°使机头朝上、逐行填补网格接缝造成的细孔、按224px整宽左右镜像，再按真实比例缩到 **12×96** 可见弹体放入100×132画布（细长体，区别于R-77-1较宽弹体+格栅翼）。
- 两态：`aim_120d_glide.png` 纯白轮廓（480白像素，bbox(44,19)-(55,113)）；`aim_120d_boost.png` 同弹体+同款16px暗红#8B0000尾焰（+82红像素，到y129）。无灰度、无内部装饰。
- 统一显示与清理：AIM-120D `world_scale=0.09`、`tail_offset_px=58`、`trail_rate=25`；`missile.gd`及`lan_missile_proxy.gd`默认贴图改为新AIM 4x图，默认缩放/尾锚点改为0.09/58；官方、本地、构建均改新路径。旧 `assets/sprites/missile_boost.png`、`missile_glide.png`及`.import`已删除，全项目不再有25×33导弹资源。
- 验证：`tools/aim120d_hd_sprite_test.gd` → `AIM120D_HD RESULT ALL PASS`（100×132、RGBA8、纯白/红焰、480/82像素、对称、bbox、配置0.09/58、默认贴图与缩放、旧文件已删）。预览：`design/aim120d_hd_draft_preview.png`、`aim_120d_glide_preview.png`、`aim_120d_boost_preview.png`；实机：`design/aim120d_hd_ingame_preview.png`、`aim120d_hd_ingame_crop.png`。

## Su-35S 专属高清精灵（2026-12-30）

- 来源：`design/reference/candidates/su35s/su35_top_orthographic_wireframe_1080x1080.jpg`（通用 Su-35 俯视半线框渲染，参考图带翼下导弹）。生成脚本：`tools/art/build_su35s_hd.py`。
- 取左侧实心半幅镜像成完整对称平面形，再以拟合的干净前缘替换机翼前缘行，去掉导弹、挂架与翼尖导轨；参考高度缩到172px、宽118px，严格沿画布中轴x=93.5左右镜像（翻转后像素差0）；bbox同F-35A在(35,8)-(152,179)、整图188×188，因此共用飞机 1/4 世界缩放。
- 手绘细节：长水滴座舱（y28..62）、尾部两条平行纵向黑线（左侧x=80..81、右侧x=106..107，均宽2px、y=132..156竖直；较外移版各向内收2px）；中段机身保持干净，无黑色竖缝。喷口黑色镂空已按用户反馈去掉，尾部保留自然轮廓缝隙、双发外形与尾椎。可见像素6448，只有不透明纯白与全透明两种状态。
- 官方 Su-35S `visual.aircraft_sprite` 已改为 `res://assets/sprites/player_su35s.png`，不再借用 F-35A 占位图。

## 接入与兼容

- 官方飞机别名在`GameConfig.register_runtime_aircraft_alias(..., official_source=true)`中标记；`get_missile_id_for_aircraft()`为官方别名延迟注册官方导弹运行时别名，`get_missile()`优先读取该别名，确保官方Su-35S用官方R-77-1、官方F-35A用官方AIM-120D调校，不被本地旧导弹数值污染。
- 本地与构建导弹配置增量加入`r77_1`条目，仅作为自定义引用/回退，不改变既有`aim_120d`数值；本地飞机配置不新增Su-35S。
- Quickstart改为从`get_official_aircraft_ids()`随机双方机型并设置official标记（当前F-35A与Su-35S均有概率被选中）。
- 官方F-35A箔条改为18发/7秒；本地与构建副本仍为20/6。

## 验证

- `tools/official_pool_test.gd` → `OFFICIAL_POOL RESULT ALL PASS`：两机两弹参数、专属贴图路径、F-35A箔条、官方别名解析、本地/官方隔离、Quickstart官方随机池、描述英译。
- `tools/su35s_hd_sprite_test.gd` → `SU35S_HD RESULT ALL PASS`：188×188、RGBA8纯白/透明、6448实像素、左右翻转0像素差、bbox、1/4世界缩放、与F-35A贴图不同、官方路径正确。
- `tools/r77_1_hd_sprite_test.gd` → `R77_1_HD RESULT ALL PASS`：见上方R-77-1高清精灵说明。
- `tools/su35s_runtime_test.gd` → `SU35S_RUNTIME RESULT ALL PASS`：真实战斗场景双方官方Su-35S加载11G/58/1850/140HP/25伤害/35发/20箔条/40km 100°雷达，并成功发射携带R-77-1参数的导弹、消耗1发。
- `tools/hp_damage_test.gd` 使用实际官方Su-35S 140/25与F-35A 100/15。

## 后续导弹统一规范

1. 所有导弹统一100×132（4倍）画布，并使用当前R-77-1/AIM-120D的显示标准：`world_scale=0.09`、`tail_offset_px=58`、`trail_rate=25`。新增导弹也照此，不再制作或保留25×33的1x图。
2. `missile_boost.png`/`missile_glide.png`旧1x资源、旧默认0.6/12已退役并删除；`missile.gd`与LAN代理默认均指向新`aim_120d_boost.png`/`aim_120d_glide.png`。
