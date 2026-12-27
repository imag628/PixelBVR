# 联机官方配置与单机自定义分轨设计

状态：2026-12-27 与用户讨论确认。**底座已实装**：独立 `official/` 只读官方数据源、GameConfig 官方/本地查询 API、Aircrafts OFFICIAL/CUSTOM 标识、CONFIG 官方只读与 COPY AS CUSTOM；LAN 网络层尚未实装。

## 1. 总原则

采用 **“单机自由、联机官方”** 双轨规则：

- 单机模式保留完整的 Aircrafts / CONFIG 配置编辑与实验空间，官方、自定义条目都可自由使用。
- 在线模式只允许我们提供的官方机型与导弹，用于保证联机平衡。
- 非官方配置是正常的自定义玩法，不是作弊；它只是不能进入官方联机规则。

## 2. 单机

- 飞机、导弹配置完全自由，玩家可以修改数值、试验极端或娱乐配置。
- 通过 Aircrafts / CONFIG 修改并 Apply 的内容属于本地单机配置，不影响联机数值。
- 建议允许复制官方机体作为自定义起点，避免玩家为了玩自定义而直接改坏官方条目。

## 3. 官方机体与导弹

- 每条飞机、每型导弹区分：**官方** / **自定义**。
- **官方飞机应定义为一个完整预设**，而不是只给飞机条目加标签：
  - 固定机体参数；
  - 固定允许挂载的导弹；
  - 固定导弹数量与相关挂载限制。
- 联机平衡针对完整组合，不允许把官方机体与不受控的本地修改混用。
- 联机中飞机及其所选导弹都必须来自官方联机允许的搭配表。
- 玩家在本地修改官方条目，不应改变在线对局实际使用的数值；在线规则使用统一、固定版本的官方配置。

## 4. 在线模式分层

### 官方对战

- 排位、普通随机匹配、公开房间只允许官方机型与导弹。
- 双方在相同版本、相同官方数值下对战。

### 自定义房间 / 好友房

- 默认仍使用官方规则。
- 房主可显式开启“允许自定义配置”。
- 参与者应能清楚看到该房间为非标准规则。
- 自定义规则的对局不计入官方排行或官方统计。
- 第一版可以先不开放自定义房间，只保留单机自定义；后续再增加。

## 5. 体验与平衡细节

- 联机选择界面只显示官方可用条目；自定义条目应提前标明不可用于官方联机，而不是提交后报错。
- CONFIG 页应清楚提示当前条目是官方还是自定义；想修改官方条目时，引导“复制为自定义后再改”。
- 联机使用跟随游戏版本的官方配置，避免不同玩家本地文件不同造成数值偏差。
- 官方池本身仍需平衡；把非官方挡在外面只能排除外部改参数，不能自动保证官方机型之间公平。
- 单机、自定义房间成绩与官方排行、官方统计分开。
- 将来若加入纯外观个性化（涂装、贴花等），可与影响战斗数值的配置分开，允许联机使用外观定制。

## 6. 尚未决定

- 自定义房间是否第一版就开放。
- 官方机型是否有解锁/进度体系。
- 官方列表的扩展与审核流程（例如将优秀自定义设计收录为官方）。
- 纯外观个性化是否及何时进入联机。

## 7. 已实装底座（2026-12-27）

- `official/aircraft.json`、`official/missiles.json`：独立于本地 `config/` 的打包只读官方快照；导出预设 `include_filter` 同时打包 `config/*.json,official/*.json`。
- `GameConfig`：新增 `get_official_aircraft_ids()`、`get_official_missile_ids()`、`get_official_aircraft(id)`、`get_official_missile(id)`、`is_official_aircraft(id)`、`is_official_missile(id)`。官方判定要求 ID 存在于 official 且本地战斗数值与官方一致；`description` / `display_name` / `visual` 等纯描述/外观字段差异不改变判定。任何战斗数值差异使本地条目成为 CUSTOM；官方查询始终返回打包快照，不受本地影响。
- Aircrafts 页：页内分 CUSTOM / OFFICIAL 两页，默认进入 CUSTOM（只列本地非官方条目）；右下按钮（CUSTOM 页 `SHOW OFFICIAL >`，OFFICIAL 页 `< SHOW CUSTOM`；Tab 亦可）切换。OFFICIAL 页总是列出内置只读官方快照（不受本地修改影响），CUSTOM 页列出本地非官方条目；中下方显示当前页（字号已放大到 pixel_scale 4.0）。条目不再显示 OFFICIAL/CUSTOM 徽标；鼠标悬停到飞机/导弹框会自动选中该框并切换到其所在列。只有当前焦点列中被选中的一个框右端显示按钮：CUSTOM 页 `DELETE` / `COPY`（DELETE 首次点击变 `CONFIRM`，再次点击才删除本地自定义条目），OFFICIAL 页只有 `COPY`；按钮高亮绑定具体 list/index/action，不会高亮其他条目的同名按钮。
- CONFIG 页：官方条目副标题含 OFFICIAL，所有字段只读（点击不会进入 LineEdit），状态显示 `OFFICIAL PRESET - READ ONLY`，右下按钮为 `COPY AS CUSTOM`；已移除 CONFIG 页的 C 快捷键复制。自定义条目保持原 APPLY 流程。
- 复制：`ConfigEditor.copy_official_as_custom(list, source_id)` 以 official 快照为源，仅追加新自定义条目到外部本地 `config/`，保留原有条目和描述；新 ID 为 `<源ID>_custom`（自动避让本地与官方 ID，重名递增 `_custom_2`），显示名追加 ` CUSTOM`；重载失败恢复原文件。官方副本生成后自动切回 CUSTOM 页、选中新条目并进入其 CONFIG 页编辑。
- 自定义条目的 `COPY` 通过 `ConfigEditor.copy_custom_as_custom(list, source_id)` 创建 `<ID>_copy`（重名递增 `_copy_2`，显示名追加 ` COPY`）；`ConfigEditor.delete_custom_entry(list, id)` 只允许删除本地自定义条目，官方 ID/默认必需项拒绝删除，失败时恢复原文件。行内按钮仅在当前选中条目上显示，选中可由鼠标悬停或键盘上下选择触发。
- 测试（临时配置副本）：官方/自定义判定、只读拦截、`C` 键与按钮复制、ID 去重、复制出的条目编辑并 APPLY、官方值保持不变、仅描述修改仍算官方、战斗数值修改变为自定义；分页默认 CUSTOM、按钮与 Tab 切换、页内过滤、官方页 canonical 查看、复制后回到 CUSTOM 并选中新条目、本地官方数值改成自定义后仅进 CUSTOM 页而官方页仍保持原值；临时 UI 预览 `design/aircrafts_custom_preview.png`、`design/aircrafts_official_preview.png`、`design/config_official_preview.png`。真实项目用户配置与 `builds/windows/config` 均未改写。
