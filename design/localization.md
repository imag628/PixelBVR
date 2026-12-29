# PixelBVR 中英双语界面（2026-12-28，v0.22 后开发）

## 目标与已确认规则

- 提供 **简体中文** 与 **English** 两套完整 UI 文案；设置页可随时切换并立即生效，无需重开游戏。
- **首次运行跟随系统语言**：`OS.get_locale_language()` 为中文（`zh*`）→ 简体中文，其余 → English。用户一旦在 Settings 选择语言，即写入 `settings.cfg` 的 `[ui] language`，后续启动以保存值为准。
- 中文模式下 HUD、触控按钮也翻译；Debug 页面/读数、Config 字段说明与校验消息、官方说明全部纳入。
- 不翻译：飞机/导弹型号（F-35A、AIM-120D 等）、内部 ID、键帽名（Space/Esc/W 等）、单位符号、玩家自定义内容。玩家自填名称/说明保持原文；如果自填文本恰好等于某个内置词条，绘制时仍可能被统一取词（这是数据与 UI 共用字符串的已知边界）。

## 结构

- **`scripts/localization.gd`**（autoload `Loc`，注册在 `project.godot` 的 `[autoload]` 中、位于 `UiFont` 之前）：
  - 加载 `res://localization/ui.json`，包含 `zh_CN` 与 `en` 两个字典。
  - 采用“原文即键”的方式：`zh_CN` 字典把英文原文映射为中文；`en` 字典把代码中的中文原文（Config 字段说明、官方描述、Debug 视角标签）映射为英文。`Loc.t(source, args)` 用于模板 key；`Loc.tr_display(text)` 用于绘制时单条取词。
  - `set_language("zh_CN" | "en")` 立即切换并更新 `TranslationServer` locale、发出 `language_changed` 信号；`system_language()` 读取 OS locale。
  - 动态模板：`^PLAYER (\d+) WINS$`、LAN 主机/连接/地址文字、PvP 按键占用提示、Config 校验 path+message、`RANGE`、`MUST BE >=` 等在 `_translate_dynamic_zh()` 中按规则翻译；英文模式一般原文即英语，无需动态规则。
- **`scripts/ui_font.gd`** 在 `text_width()`、`draw_top_left()`、`draw_centered()` 中统一调用 `Loc.tr_display()`。因此现有自绘菜单/HUD 的标签自动按语言绘制，**测量与居中宽度也使用翻译后的文本**，中文变宽时不会按英文宽度排版。
- 例外直接绘制的脚本显式取词：
  - `enemy_ai_debug_hud.gd`：中文用 20px 字号/24px 行距，英文保持 12px/15px；各行标签/状态用 `Loc.t`，布尔值用 `是/否`（英文 YES/NO）。
  - `boundary_warning_hud.gd` 的 `draw_string` 显式使用 `Loc.tr_display` 文本。
  - `enemy_missile_readout.gd` 增加中文行距（10×pixel_scale）并翻译标题/状态/余量标签。
  - `flight_readout.gd`：SPD/THR/MSL/GUN/CHF 等模板全部走 `Loc.t`；中文行距改为 `9×pixel_scale`（英文保持 `8×pixel_scale`），解决中文 Fusion 字形上下相碰的问题。AB→加力。
  - `stall_warning.gd`：`STALL : Ns` → `失速 : Ns`。
  - `pvp_overlay.gd`：`PLAYER n WINS` 动态标题走 `Loc.t`；MISSION/ACCOMPLISHED、PAUSED、按钮标签由 `UiFont` 自动翻译。
  - `debug_view_controller.gd` / `debug_view_overlay.gd`：视角标签 `本机/敌机/全图` 在英文模式译为 `OWN AIRCRAFT / TARGET / WHOLE MAP`；标题 `DEBUG VIEW: ... [V]` 中文为 `调试视角: ... [V]`。
  - `main_menu.gd`：动态拼接的 `SELECT %s AIRCRAFT`、`PAGE / ...`、`CONFIG-...`、LAN `(YOU)` 名称后缀等改为 `Loc.t` 调用；`YOUR NAME` LineEdit placeholder 显式设置并在切换语言时更新。

## 语言设置

- `GameSettings` 新增 `static var ui_language: String`（`"zh_CN"` / `"en"`）。`load_settings()` 中：
  - 默认 `Loc.system_language()`；
  - 旧 `settings.cfg` 无 `[ui] language` 时使用系统默认，不写坏其它旧字段；
  - 有合法 `[ui] language` 时按其设置 `Loc.set_language`；
  - `save_settings()` 写入 `[ui] language`；`set_ui_language()` 更新内存、切换 Loc 并保存。
- Settings 页新增 **LANGUAGE / 语言** 行（位于 Key Bindings 下方、Back 上方；Back 移到 y≈1310）：
  - `SETTINGS_LANGUAGE_BUTTON = Rect2(1000, 1134, 480, 68)`；
  - 按钮显示 `简体中文` 或 `English`；
  - 焦点顺序变为 0 主音量 → 1 显示模式 → 2 触控模式 → 3 按键绑定 → 4 语言 → 5 返回；↑↓/鼠标悬停选中，←/→/Enter/点击切换；切换后立即重绘当前页并保存；
  - 键盘 Back 和 `SETTINGS_BACK_RECT` 同步移到 y=1290/1310，旧鼠标命中不残留。

## 词表内容

- `localization/ui.json` 的 `zh_CN`（当前 240+ 条）覆盖：主菜单、Solo、Settings、Key Bindings、Debug、Aircrafts/Config、LAN、PVP 设置/按键、战斗 HUD、暂停/死亡/结算、触控按钮、Debug 视角/诊断、Config/PVP/LAN 验证与错误、难度/状态名等。
- `en`（60+ 条）覆盖：`ConfigEditor` 的 57 条飞机/导弹字段中文说明、官方 F-35A/AIM-120D 描述、Debug 视角中文标签。官方描述不改 `official/*.json` 结构，只通过词表覆盖；自定义条目原文保留。
- 中文模式术语示例：QUICKSTART→快速开始、SOLO→单人、LAN→局域网、AIRCRAFTS→飞机、DEBUG→调试、SETTINGS→设置、EXIT→退出；SPD/THR/MSL/GUN/CHF→速度/油门/导弹/机炮/箔条；FIRE/CHAFF/SWITCH/RELOAD→开火/箔条/切换/装填；REMATCH→再来一局、MISSION ACCOMPLISHED→任务完成。
- 技术缩写/品牌保留：PIXELBVR、PVP、1V1、AI、UDP/ENET、IPv4、型号名、内部参数名（如 `flight.max_g`）。中英文单位符号（KM/H、G、% 等）保持。

## 验证

- 新增 `tools/i18n_smoke_test.gd`：`I18N RESULT ALL PASS`。覆盖系统语言默认、切换即时生效、中英文静态/动态词条、HUD 模板、PVP 冲突/Config 校验/LAN 动态状态、官方描述与 Config 字段英文说明、UiFont 译文宽度。
- `tools/ai_smoke_test.gd`：`AI_SMOKE RESULT ALL PASS`。
- `tools/pvp_shared_world_test.gd`：`PVP_SHARED RESULT ALL PASS`。
- 真实 OpenGL 渲染截图（2560×1440）核对：
  - `design/i18n_main_zh_preview.png` / `design/i18n_main_en_preview.png`
  - `design/i18n_settings_zh_preview.png` / `design/i18n_settings_en_preview.png`（语言行与焦点）
  - `design/i18n_hud_zh_preview.png`（中文 HUD 行距修复；EN 由回归覆盖）
  - `design/i18n_config_en_preview.png`（英文 Config 字段说明与官方描述）
  - `design/i18n_debug_zh_preview.png`（Debug 页）
  - `design/i18n_pvp_zh_preview.png`（中文本地 PvP 分屏）
  - `design/i18n_keybindings_zh_preview.png`（改键页下方灰色提示已删除）
  - `design/i18n_debug_hud_zh_preview.png`（中文 Debug 敌方导弹读数已下移，不再压住状态栏）

## 后续微调

- 改键页（普通 Key Bindings）底部的灰色小字 `PAUSE  ESC FIXED   CONFIRM  ENTER FIXED` 已删除。
- `enemy_missile_readout.gd` 在中文模式把敌方导弹调试块从 y=884 下移到 y=920，避开加高后的中文状态栏；英文保持 y=884，PvP 的小号读数同样不受影响。语言运行时切换时位置也会随 `Loc.is_zh()` 自动更新。

## 已知/后续

- 本轮未改 `README.txt`、`updates.txt`、`release/`；未重新导出 exe；版本号仍 v0.22。
