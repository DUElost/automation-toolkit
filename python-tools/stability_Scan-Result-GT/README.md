# stability_Scan-Result-GT

第二阶段：问题包**汇总与去重**（第一阶段问题包 → 去重前/去重后两份 .xls，对齐 MTK 工具），
交付后续 jira 自动化提交流水线。

## 与 LogInsight 的关系

本模块**不是** LogInsight 桌面工具的替代品，而是稳定性测试流水线的第二阶段：

```
第一阶段（Monkey-Log-Scan-GT&SPRD）采集问题包
        ↓
本工具汇总、字段提取、去重
        ↓
MTK 格式 Excel → 第三阶段 Jira 自动化
```

| 维度 | LogInsight / ABPS | 本工具 |
|------|-------------------|--------|
| 规则来源 | `ABPS/_internal/config/config.xml` | `modules/caused_by_rules.py`（默认与 ABPS 对齐）+ `config.json` 可覆盖 |
| 产物 | ABPS HTML 分析报告、故障树 | **MTK 格式 Excel**（`Result_*_MonkeyAEE_SPRD_*.xls`，表名 `aeeexp`） |
| 粒度 | 可多报告、交互分析 | 每问题包一行；去重前/后各一份 |
| extraTag | ABPS 写入 ANR 子类型等 | **恒空**；ANR 子类型、SWT half 等写入 **Detail** 附录 |

字段提取（`CausedBy` / `Detail` / ExpClass 映射）与 ABPS 规则**已对齐**；差异为产品边界，详见
[`docs/abps_collect_migration.md`](docs/abps_collect_migration.md)。

## 用法

```bash
# 模式一：扫描第一阶段问题包目录（输出至 -d 目录）
python scan_result.py -d <第一阶段保存根目录> [--threshold 0.9]

# 模式二：合并跨主机 *_org.xls 清单为去重终表（不改动输入文件）
python scan_result.py -merge_files_list <org_xls清单文件> [-o <输出目录>] [--threshold 0.9]
```

| 参数 | 说明 |
|---|---|
| `-d`, `--dir` | 第一阶段保存根目录（含 `{version}/{device}/{type}_{ts}/`）；产物 .xls 生成在此 |
| `-merge_files_list`, `--merge-files-list` | UTF-8 清单文件路径（一行一个 `*_org.xls` 路径，忽略空行），跨主机合并去重为 `Result_MergeFiles.xls` |
| `-o`, `--output-dir` | 仅用于 `-merge_files_list`：显式指定输出目录（默认当前工作目录下 `merge_result/{时间戳}/`） |
| `--threshold` | 去重相似度阈值（默认 0.9，覆盖 config；NE 类用栈顶帧指纹（pc+库+符号）硬匹配，不受阈值影响） |

## 输出

- `-d` 模式（生成在 `-d` 目录下）：
  - `Result_None_None_MonkeyAEE_SPRD_{时间戳}.xls`：去重后（每组代表一行，Count=组内条数）
  - `Result_None_None_MonkeyAEE_SPRD_{时间戳}_org.xls`：去重前（每问题一行，Count=1）
- `-merge_files_list` 模式（生成在 `-o` 或 `merge_result/{时间戳}/` 下）：
  - `Result_MergeFiles.xls`：跨主机合并去重终表（不改动或删除输入 `*_org.xls`）

15 列（MTK 格式，表名 aeeexp）：`Id / Path / Version / ExpTime / ExpClass / ExpType / CurProcess / Package / Detail / CausedBy / extraTag / Count / Activity / DeviceCount / Rom_Ram`

## 字段提取

| 字段 | 来源 |
|---|---|
| ExpType | 问题包名类型段（`system-app-crash` → `system_app_crash`） |
| ExpClass | 类型映射（`config.json expclass_map`）；Assert/WCN/SR 的 CurProcess/Package 填类型名；Jank 填真实包名 |
| Version | 优先设备级 `rom_ram.json` 的 `internal_build_version`（`ro.internal.build.version`）；缺省回退目录名（`ro.build.display.id`） |
| Package | detail `Process:` / anr_trace `Cmd line:` / unievent_info proc·appname / summary，路径型统一 `/` |
| Detail | MTK 识别报告模板：Device_id / 解析库版本 / 手机版本（同 Version）/ 异常包名（含应用版本）/ 异常进程 / pid / Backtrace（根因行+栈帧）+ 类型附加现场段 |
| CausedBy | NE：backtrace 首帧（pc + 库名 + 符号名）；JE：`<Caused by:/异常行> [| at=<栈顶帧>]`；**ANR：`<规范化 Subject/Reason> [| activity=<pkg/.Activity>] [| root=<Task根Activity>] [| main=<main栈顶帧>]`（InputDispatch/Broadcast 等去掉动态 token/坐标/flag；half ANR 无明确原因时优先 activity/root 生命周期字段，缺省回退 main 栈顶帧 / Subject）**；SWT：`Blocked in ... [| at=<栈顶帧>]`；**Jank：`<event_name> [| id=<event_id>] [| component=<pkg/.Activity>] [| root=<Task根Activity>]`**；**KE：`<Kernel panic 原因行/NativeHang/killed by signal（附 SIG 符号名）> [| at=<内核栈顶帧>]`**；SR/无根因：MTK 兜底（随机串） |
| Rom_Ram | 设备级 `rom_ram.json`（第一阶段采集，SN 对应）优先，聚合包 SYS_* 提取兜底 |
| DeviceCount | 去重组内不同设备数（跨设备归并） |

## 去重规则

- 前置：ExpClass + ExpType + Package 相同（缺省 ExpType 视为空子类型，不与带具体 ExpType 的行交叉归并）
- **NE**：CausedBy 提取栈顶帧指纹（pc + 库 basename + 符号名）；同帧才合并，同 pc 不同库/符号不误并，符号偏移差异归并
- 其他类型：difflib `SequenceMatcher` 比较 CausedBy（**比较前清洗：去数字/0x 地址/@ 符号**，对齐 MTK
  `get_str_similar(format_str)`——阻塞秒数/行号等动态值不干扰归并）
- 空 CausedBy：同秒视为同一事件（uniview + dropbox 双写）
- SWT 无阻塞详情（仅 Searching 行/压力统计）：CausedBy 走 MTK 兜底（随机串，各自保留不误并）
- **Jank / focus timeout**：`Package`=unievent `appname` 包名，`CausedBy` 输出可读且可直接比较的
  稳定复合串 `<event_name> | id=<event_id> | component=<pkg/.Activity> | root=<Task根Activity>`
  （缺省段省略；无身份时回退 `Jank | <component|package>`）。`root` 从事件包已有
  `DUMPSYS_ACTIVITY` 提取（如 SubSettings 所在 Task 的根 Activity），不含 task id 等易变字段；
  同包同 CausedBy 跨次/跨设备归并，不再对 Jank 写随机兜底串
- **JE 栈顶帧**：CausedBy 输出 `<异常行或 Caused by:> [| at=<首个 at 栈顶帧>]`；带 `| at=` 时
  去重指纹按清洗后的异常行+栈顶帧精确匹配（行号等数字清洗后等价；异常行比较忽略可选
  `Caused by:` 前缀，RULE_VERSION=3），避免同异常 message 不同栈顶被相似度误并
- **KE 栈顶帧**：`CausedBy` 取 `Kernel panic` 具体原因行（优先于泛化 panic 头）/`Native hang monitor trigger`/`killed by signal <N> (SIG...)`；附 cause 后首个内核栈顶帧（去绝对地址的 `Call trace`/`PC is at` 符号帧），带 `| at=` 时按清洗后原因行+栈顶帧精确匹配；`killed by signal` 的数字附符号名，避免去数字后信号号丢失误并
- **SWT 栈顶帧**：CausedBy 优先取 `Blocked in` 阻塞详情并附阻塞线程首个 Java/native 栈顶帧
  （`| at=...`），泛化 `WATCHDOG KILLING` 头行无阻塞详情时不再抢先返回；带 `| at=` 时
  去重指纹按清洗后的阻塞详情+栈顶帧精确匹配，秒数等数字差异不干扰、异帧拆组
- **ANR / half dump 生命周期字段**：`activity`/`root` 从事件包内 `DUMPSYS_ACTIVITY` 提取；
  half ANR 事件包只有 `anr_trace.txt` 时，回退同设备同时间戳配对 Jank 包的 `DUMPSYS_ACTIVITY`。
  half ANR 命中生命周期字段时 `CausedBy` 输出 `activity=<pkg/.Activity> [| root=<Task根Activity>]`
  （不再拼所有组共用的 main 栈顶帧，避免公共后缀稀释相似度），字段归一化且不含 task id；
  根即顶层时省略 `root`。ANR 原因兜底同时读取 `SYS_ANDROID_LOG` 与 `SYS_ANDROID_LOG_L`
  （展锐展开 dump 目录的 Android 日志）
- 组内保留 ExpTime 最早的代表条目，`Count` = 组内条数；`DeviceCount` = 组内设备数
- **跨设备归并**：同根因问题跨设备合并为 1 条（DeviceCount>1），Rom_Ram 组内多配置以 `/` 拼接
  （如 `64GB+4GB/128GB+4GB`）

## 测试

```bash
python -m pytest test/ -v
```

pytest 覆盖 classify / collect / dedup / export / caused_by_rules / ylog_enrich（含 Jank focus timeout 归并）。

## 验证状态（真机 Z2581/MyOS16，2026-08 验收）

- 单设备 + 多设备（两版本）+ 多版本验证通过；跨设备归并 DeviceCount=2 实测确认
- Detail 全统一 Device_id 模板（37 行无残留）；CausedBy 空 0；Rom_Ram `/` 0
- 手动触发数据集（JE/NE/FATAL.NE/SWT/ANR/Reboot）报表核对通过

## 目录结构

```
scan_result.py            # 主入口（-d / -merge_files_list）
config.json               # ExpClass 映射 / 去重阈值 / 输出配置（15 列 / 文件名模板）
modules/collect.py        # 问题包扫描 + 字段提取（MTK Detail 模板 / pid / Rom_Ram）
modules/classify.py       # ExpClass 映射
modules/dedup.py          # 栈顶帧/异常帧指纹 + 清洗 SequenceMatcher 去重
modules/merge.py          # 跨主机 *_org.xls 合并与去重
modules/export.py         # xlwt .xls 导出（MTK 样式/列宽）
modules/caused_by_rules.py # CausedBy/Detail 规则（默认对齐 ABPS config.xml）
test/                     # pytest
docs/abps_collect_migration.md  # ABPS → collect 规则对照与结项状态
docs/superpowers/         # spec 与实施计划
```
