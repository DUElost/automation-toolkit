Tinno_Jira_Tool_20260520 使用说明
================================

1、当前定位

本目录基于 `Transsion_Jira_Tool_20260323` 的两阶段结构迁移而来，用于维护
Tinno 独立 Jira 工具，不与 Transsion 工具混用。

当前版本的实际状态：

- 第一阶段已可用
  - 支持原始问题清单生成 Tinno Jira 上传模板
  - 支持从源表 `TestCase` 行识别不同测试专项
  - 支持多专项混合生成上传模板
  - 支持 Tinno 标题、描述、Environment、PS、日志地址展示
- 第二阶段“新建问题单”已可用
  - 支持 P12 + Cookie 认证
  - 支持真实 Tinno 建单
  - 支持建单成功后同步写入本地项目缓存库
  - 支持 PS 备注追加
- 第二阶段“自动回归验证”逻辑已接通
  - 支持历史单导出、匹配、决策、PASS/FAIL 备注、关单预演
  - 支持 full dry-run 审计输出，预演所有涉及到的决策
  - 支持严格版本项目按配置执行 `build_version / fix_version / current_version` 比较
    （详见下文「VFFCA 严格版本比较规则」）
- duplicate 跟随关闭已启用（与 Transsion 对齐）
  - 已关闭主单（resolution 非 Duplicate）可带动重复子单一同关单
  - 配置项 `enable_duplicate_followups=true`

当前仍待真实验证的点：

- `VFFCA` 已解决单的真实端到端回归验证尚未完成
  - 当前已完成单测、本地 dry-run 和 `VCAME --test-mode` 验证
  - 但尚未完成一轮真实 `VFFCA` resolved/fixVersions/build_version 验证


2、目录结构

- `generate_tinno_jira_upload_list.py`
  第一阶段：原始结果 Excel -> Tinno Jira 上传模板
- `create_tinno_jira_batch_from_excel.py`
  第二阶段：上传模板 -> Tinno Jira 建单 / dry-run / 回归验证
- `tinno_upload_template_common.py`
  第一阶段公共逻辑
- `tinno_batch_jira_common.py`
  第二阶段公共建单逻辑
- `tinno_regression_*.py`
  Tinno 回归匹配、决策、报告、缓存逻辑
- `jira_p12_client.py`
  Tinno P12 认证客户端
- `jira_issue_template.py`
  Tinno 已确认的标题、描述、Environment、PS 模板逻辑


3、核心配置

- `config/tinno_jira_defaults.json`
  Tinno 默认服务地址、项目、认证字段、P12 配置、第一阶段默认值
- `config/regression_rules.json`
  回归导出字段、状态规则、严格版本项目、审计输出、缓存目录
  当前关键项：
  - `enable_duplicate_followups=true`
  - `write_audit_report=true`
  - `strict_version_project_keys=["VFFCA"]`
  - `sprd_version_project_keys=["PFDCAA"]`（532/SPRD 专用校验与比较分支；其余项目走默认规则）
    532 每天只有一个构建：`P532A-16-1221V231` 与 `P532AA_EVT_..._202612210001` 按日期对齐，同日视为同一版本。
- `config/regression_comment_config.json`
  结构化 PASS / FAIL 备注模板配置
  - `common`
  - `pass_template`
  - `fail_template`
- `config/comment_templates.json`
  兼容保留的备注模板配置资产，当前 Tinno 第二阶段主回归备注已改由
  `regression_comment_config.json` 驱动
- `config/包名与模块&经办人对应表_tinno.xls`
  包名到模块 / 经办人映射
- `config/问题等级定级表.xls`
  严重度/优先级规则
- `config/affect_project_mapping.json`
  第一阶段项目前缀解析与项目映射
- `config/summary_product_mapping.json`
  版本前缀到标题产品名的映射
- `config/module_assignee_mapping.json`
  按 Jira 项目保存的模块经办人，由项目初始化从 Jira 组件写入
- `config/稳定性专项汇总.xlsx`
  第一阶段专项识别配置


4、常用命令

运行环境（`venv38/` 不再随仓库分发，clone 后本地搭建一次）：

```powershell
python -m venv venv38
.\venv38\Scripts\python.exe -m pip install -r requirements.txt
```

- 下方所有命令中的 `python` 均建议写成 `.\venv38\Scripts\python.exe`
- 全量测试（venv38 未装 pytest）：`.\venv38\Scripts\python.exe -X utf8 -m unittest discover -s test -p "test_*.py"`

新增项目：初始化客户项目、Jira 关键字，并从 Jira 拉取模块经办人

```powershell
python ".\init_tinno_project.py"
```

也可直接传入关键信息，跳过交互：

```powershell
python ".\init_tinno_project.py" `
  --customer-project "PFDFAA" `
  --jira-key "PFDFAA"
```

多个版本前缀指向同一个 Jira 项目时用逗号分隔，例如 `--customer-project "MLD-LX2,V552AA"`。
认证沿用第二阶段的 Cookie 与 P12。包名仍用 `包名与模块&经办人对应表_tinno.xls` 匹配模块；
模块能对上 Jira 组件时，经办人改用组件页上的 Lead。
建单时若该经办人无法分配，改为改派同一项目 System Stability 的负责人，组件保持原模块。

试运行写到独立工作区，不修改 `config/` 下的正式文件：

```powershell
python ".\init_tinno_project.py" `
  --workspace ".\result\project_init_workspace" `
  --customer-project "MLD-NX2" `
  --jira-key "PFDFAA" `
  --summary-product "P535AA"
```

`MLD-NX2`、`MLD-NX3` 是 Monkey 版本前缀，标题产品名是 `P535AA`，Jira 关键字是 `PFDFAA`。
`MLD-NX3Carrier`、`MLD-NX3-Claro`、`MLD-NX3-Tigo` 单独对应 `PAANX`（`P535AA-NX3-Carrier`），标题产品名仍是 `P535AA`。
已登记的前缀按最长匹配，`MLD-NX3` 不会覆盖 `MLD-NX3Carrier` / `MLD-NX3-Claro` / `MLD-NX3-Tigo`。
未登记的版本仍按板型段（如 `LX2`、`NX2`）取前缀。

工作区里会生成 `config/affect_project_mapping.json`、`config/summary_product_mapping.json`
和 `config/module_assignee_mapping.json`。确认结果后再去掉 `--workspace` 写入正式配置。

第一阶段：生成 Tinno 上传模板

```powershell
python ".\generate_tinno_jira_upload_list.py" --add-main-excel ".\resource\Result_xxx.xls"
```

第一阶段：测试模式

```powershell
python ".\generate_tinno_jira_upload_list.py" --test-mode
```

第二阶段：只新建问题单，不做回归决策

```powershell
python ".\create_tinno_jira_batch_from_excel.py" `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx" `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>" `
  --create-only
```

第二阶段：真实建单并把 `PS` 列追加为评论

```powershell
python ".\create_tinno_jira_batch_from_excel.py" `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx" `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>" `
  --add-comments
```

第二阶段：全功能真实 dry-run

```powershell
python ".\create_tinno_jira_batch_from_excel.py" `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx" `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>" `
  --dry-run
```

临时豁免回归 PASS 的版本前缀隔离（仍按构建日期比较；不影响 OPEN_LIKE 命中）：

```powershell
python ".\create_tinno_jira_batch_from_excel.py" `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx" `
  --dry-run `
  --ignore-version-prefix-for-regression
```


备注说明：

- `--add-comments`
  - 真实建单默认追加评论；只有明确加上 `--no-add-comments` 时才不追加
  - 仅在真实执行时生效
  - 新建问题单成功后，会把 Excel 中 `PS` 列追加为评论
- Issue Nature（新建问题时）
  - 默认填写 `New issues`（`config/tinno_jira_defaults.json` → `default_issue_nature`）
  - 字段 ID：`customfield_10400`（multicheckboxes，按数组载荷提交）；上传模板可带 `Issue Nature` 列覆盖默认值
  - 仅随新建/重建写入；`OPEN_LIKE_UPDATE` 更新路径不改该字段
- Previous Version Status（新建问题时）
  - 默认填写 `No previous version`（`config/tinno_jira_defaults.json` → `default_previous_version_status`）
  - 字段 ID：`customfield_10123`；上传模板可带 `Previous Version Status` 列覆盖默认值
- labels 字段（新建问题时）
  - labels = 该行测试专项标签 + 型号标签 + 固定标签 `稳定性测试`，重复值自动去重
  - 出现版本前缀 `MLD-NX2`、`MLD-NX3`、`MLD-NX3Carrier`、`MLD-NX3-Claro`、`MLD-NX3-Tigo` 追加 `NX2`、`NX3`、`NX3Carrier`、`NX3Claro`、`NX3Tigo`；`MLD-LX1`、`MLD-LX2`、`MLD-LX3`、`ELA-LX2`、`ELA-LX3` 追加 `LX1`、`LX2`、`LX3`。`MLD-NX3` 不会覆盖 `MLD-NX3Carrier` / `MLD-NX3-Claro` / `MLD-NX3-Tigo`。标题产品名 `V552AA`、`V551A` 不加型号标签
  - 专项标签按上传模板 `Test Case` 列经 `test_case_label_mapping` 解析（如 `MTBF专项`→`MTBF`、`Monkey专项`→`MonkeyAEE`）；无 `Test Case` 列时回退取 Summary 版本号后的专项 token；仍解析不到才使用配置 `labels` 的静态值
  - 固定标签可在配置 `fixed_labels` 中调整（默认 `["稳定性测试"]`）
  - 修复历史问题：此前 labels 始终取配置 `labels` 静态值，所有单均为 `MonkeyAEE`，未跟随对应专项
  - 仅影响新建；命中历史单更新时不改 labels
- 问题等级
  - 按 `config/问题等级定级表.xls` 匹配；报错类型同时对照异常类型、异常子类和包名
  - `JE` 与 `Java (JE)`、`NE` 与 `Native (NE)` 在异常类型/子类上等价（Unisoc 短名兼容）；`Fatal JE` 仍只走 Fatal 规则
  - `Assert` 跟随 `Java (JE)`：定级表含 Assert 行（`>=3`→A，`<3`→B），且与 `JE`/`Java (JE)` 别名等价
  - `Reboot` / `kernel_crash` 跟随 `Kernel (KE)`：定级表含 `Reboot`、`kernel_crash` 行（`>0`→S），且与 `KE`/`Kernel (KE)` 别名等价
  - 多条规则同时命中时，用更长的报错类型
  - 有定级表但一条都对不上时：默认硬中断——不生成上传模板，WARNING 列出明细，
    写入 `result/tinno_upload_severity_skipped_*.json`，退出码 2；加
    `--allow-severity-skips` 才继续生成模板并返回 0（跳过明细仍落盘）
  - `Jank` 定级规则与 `ANR` 相同（`>=10`→A，`<10`→B）
- 历史单备注
  - 当命中历史单且决策需要评论时，脚本会追加结构化 FAIL 备注
  - 当回归 PASS 判定成立时，脚本会追加结构化 PASS 备注
- `--dry-run`
  - 只做字段组装、历史匹配、决策预演和审计输出
  - 不会真实创建 Jira，不会真实追加任何评论或备注
- 跟随关单 reporter 限制
  - 仅关闭 reporter 属于脚本指定范围的重复子单（Excel 模式：当前登录用户 / `default_reporter`；回归模式：`--history-reporter`）
  - 别人的单即使被链成 Duplicate，也只跳过、不关单
- 项目与版本映射校验
  - 复用 `config/affect_project_mapping.json`：版本前缀对应的 `jira_project` 必须与当前项目 Key 一致
  - 例如 `--regression-project PAANX` 配 `MLD-NX3-...`（映射到 PFDFAA）会直接报错退出
  - 未登记前缀不拦截；`--test-mode` 跳过该校验
- ANR 本地留存（仅 Tinno）
  - 配置见 `config/regression_rules.json` → `anr_hold`（默认 `min_submit_count=6`，即累计 >5 才建单）
  - 仅拦截未命中 Jira 历史、将走 `CREATE_NEW` 的 ANR；已命中历史单仍走原决策
  - 同类判定复用现有 `is_strong_match`；历史累计只看本地项目库 `anr_hold_records`
  - 未达阈值：`ANR_HOLD` 写入本地留存，不建单；达阈值：用最新一次字段建单，`Total Number` 写累计次数，评论附历史出现，并清除对应留存
  - `--dry-run` 会预演 `ANR_HOLD`/`CREATE_NEW`，但不写入/清除留存

第二阶段：指定项目做回归验证

```powershell
python ".\create_tinno_jira_batch_from_excel.py" `
  --regression-project "VFFCA" `
  --current-version "MLD-LX2-16-260523V6" `
  --regression-specialty "MonkeyAEE" `
  --history-reporter "dai.lv" `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>"
```

第二阶段：测试模式

```powershell
python ".\create_tinno_jira_batch_from_excel.py" --test-mode --create-only --dry-run
python ".\create_tinno_jira_batch_from_excel.py" --test-mode --regression-project VCAME
```

补打历史单 labels（一次性 retro 脚本）

历史缺陷修复前建的单，labels 全部是 MonkeyAEE；可用以下脚本给已建单批量补打
“专项标签 + 稳定性测试”，并默认把恰好等于旧静态默认值的 labels 修正为 Summary
中的真实专项（仅当 labels 恰好是旧默认值时才替换，人工加过的其它标签一律保留）：

```powershell
# 预览（只读，不提交）
python ".\retro_patch_tinno_labels.py" `
  --project VCAME `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>" `
  --dry-run

# 真实执行
python ".\retro_patch_tinno_labels.py" `
  --project VCAME `
  --jira-cookie-jsessionid "<JSESSIONID>" `
  --jira-cookie-xsrf-token "<XSRF_TOKEN>"
```

- `--issue-key VCAME-123`（可重复）只处理指定单；`--jql` 可完全自定义范围
- `--project` 可重复（如 `--project PFDFAA --project PAANX`）；`--reporter` / `--status` /
  `--bug-severity S` / `--specialty-token MTBF` 用于缩小 JQL 范围
- 默认只处理 Summary 含 `[自动化]` 的单，`--include-non-auto` 可放开
- `--append-label 封板必解`：仅追加指定标签，不改专项/固定标签逻辑；可重复传参
- `--no-cleanup-legacy` 改为纯追加（保留旧的 MonkeyAEE，只补专项与稳定性测试）
- 已是目标 labels 的单自动跳过（NO_CHANGE），可重复执行；明细写 `result/retro_patch_tinno_labels_audit_*.json`
- 已知限制：Tinno Jira 的 Closed 状态编辑屏幕不含 labels 字段，真实更新会返回 400；
  可用 `--exclude-status Closed` 跳过，或请管理员放开屏幕后重跑

给 Open 状态的 S 等级单追加「封板必解」（示例，先 dry-run）：

```powershell
python ".\retro_patch_tinno_labels.py" `
  --project PFDFAA --project PAANX `
  --status Open `
  --bug-severity S `
  --include-non-auto `
  --append-label 封板必解 `
  --dry-run
```

从评论补写 Duplicate 主单链接（孤儿重复单）

resolution 已是 Duplicate/重复*，但 issuelinks / `customfield_14207` 都没有主单时，按评论里的
**显式主单句式**自动补链，而不是把分析里随口提到的单号当主单：

- 命中才自动写：`跟随主单…` / `主单是…` / `跟随 https://…/browse/KEY` / `重复问题：KEY` /
  `同KEY`（如「同PFDFAA-1776单子」） / `同步跟踪KEY …进展`
- 不自动写：仅「与 KEY 同类」这类普通提及（如 1779 评论里的 1780）

```powershell
# 预览（默认不写 Jira）
python ".\retro_patch_tinno_duplicate_links.py" --filter-id 20261

# 真实写入（仅显式主单句式唯一命中）
python ".\retro_patch_tinno_duplicate_links.py" --filter-id 20261 --apply
```

- `--issue-key` 可指定单号；`--jql` 可自定义范围
- 审计输出：`result/retro_patch_tinno_duplicate_links_audit_*.json`


5、输出物说明

- `result/JIRA_Upload_List_Tinno_*.xlsx`
  第一阶段生成的 Tinno 上传模板
- `result/tinno_jira_batch_create_result_*.json`
  第二阶段逐条处理结果
- `result/tinno_jira_batch_create_summary_*.xlsx`
  第二阶段 Excel 摘要
- `result/tinno_jira_batch_create_audit_*.json`
  第二阶段 full dry-run / 回归预演审计输出
  - 统计总数、状态数、动作数、原因数
  - 明细行保存所有预演决策结果
- `result/retro_patch_tinno_labels_audit_*.json`
  retro 补打 labels 的执行审计（old/new labels、动作、状态统计）
- `result/tinno_regression_cache/<Project>.db`
  Tinno 本地项目缓存库
  - 历史单同步快照
  - 建单成功记录
  - `build_version`（出现版本权威来源）
  - 回归 PASS 次数与已验证版本


6、第二阶段当前能力边界

- 已支持
  - 新问题创建
  - build_version 随建单成功记录落库
  - 出现版本优先以本地项目库 `jira_issues_main.build_version` 为准；已有本地版本不会被覆盖
  - 导出历史单后，若本地缺少出现版本，且 Summary/Environment/ExpClass/CausedBy 完整、版本可解析，则自动补录
  - `--dry-run` 只预演补录并用于本次匹配，不写本地库；真实执行才落库
  - 字段不完整或版本无法解析时，仍直接报错退出
  - 历史单导出并回填到本地项目缓存库
  - 混合专项上传时，历史单匹配按专项隔离，避免不同专项之间串命中
  - 历史单匹配比对 Environment 时忽略 `ExpType` 行，仍要求包名、`ExpClass`、进程一致
  - 报错原因新旧格式混比时，去掉新格式的 ` | at=`、` | id=`、` | component=`、` | root=` 后缀再比较；两边都是新格式时保留后缀
  - 命中 `needInfo` 状态的历史单时执行 `NEED_INFO_TO_IN_PROGRESS`：先转到 In Progress，再按 Open 单方式更新字段并备注；找不到该流转时记为失败
  - 已解决单在修复版本或之后再次命中时执行 `RESOLVED_FIXED_RECURRENCE_COMMENT`：只追加复现备注，不改状态
  - `resolution=重复问题` 时按 `当前提单版本 > 历史建单版本` 判断
    - 较新版本仍复现：只追加备注，不重建
    - 非较新版本：跳过，不重建
  - OPEN / WONT_FIX / RESOLVED_FIXED_WAIT_NEW_VERSION / REGRESSION_PASS 等主决策预演
  - PASS / FAIL 结构化备注生成
  - 新建问题单后默认追加 `PS` 评论，可用 `--no-add-comments` 关闭
  - 严格版本项目按配置比较版本（见下）
  - duplicate 跟随关闭：主单关单后关闭其重复子单（resolution=Duplicate 的主单不触发）
    - 跨项目重复子单允许跟随关单；不把主单 Fix Version 写入对方项目（避免版本不存在导致流转失败）
- 尚待真实项目补证
  - `VFFCA` 已解决单真实回归验证
  - Tinno 各项目 fixVersions / 关单流转的项目化差异

6.1、同项目内的版本前缀隔离

版本前缀在 `init_tinno_project.py` 写入 `affect_project_mapping.json`。
Jira 项目本身已经隔开 535 / 552 / 551，提交、命中历史单和回归只再区分该项目里登记过的型号前缀。

- `MLD-NX2`、`MLD-NX3` 同属 PFDFAA，彼此不命中、不回归；`MLD-NX3Carrier`、`MLD-NX3-Claro`、`MLD-NX3-Tigo` 单独在 PAANX，三者视为同一型号，互相命中、互相回归
- `MLD-LX2`、`MLD-LX3` 同属 VFFCA，彼此不命中、不回归
- `ELA-LX2`、`ELA-LX3` 同属 VFFBA，标题产品名是 `V551A`，版本串仍保留 `ELA-LX2`、`ELA-LX3`
- 同一前缀内仍按构建日期和 V 号比较新旧
- 仅 PFDCAA/532：`P532A` 与 `P532AA` 视为同一型号；版本只比较解析出的日期，同日视为同一版本
- `fix_version` 与 `build_version` 的日期比较不看前缀，因为修复版本可能由开发手填

`strict_version_project_keys` 仍只给 VFFCA 追加“当前版本不能早于建单版本、修复版本必须晚于建单版本”的日期链。型号隔离对所有项目生效，不再单独解析 LX 数字。

duplicate 跟随关闭补充规则：
- 主单 resolution 为 Duplicate / 重复问题 时不触发
- 重复子单已是关闭状态或 resolution 为 Done/完成 时跳过
- 重复链接关键字含：duplicate、重复、重于 等


7、当前建议

1. 第一阶段继续以真实 `VFFCA` Monkey 数据生成上传模板，作为统一入口。
2. 第二阶段建单完成后，优先使用真实 `VFFCA` 已解决单跑一轮 full dry-run 审计。
3. 审计结果确认无误后，再做真实 PASS / FAIL 备注与关单验证。
4. duplicate 跟随关闭已默认开启；若某项目 Jira 工作流不支持，可在
   `regression_rules.json` 将 `enable_duplicate_followups` 设为 `false`。
