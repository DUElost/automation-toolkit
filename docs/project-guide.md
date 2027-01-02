# Automation Toolkit

> 自动化测试工具集 - 统一管理各类测试工具和小脚本
> 版本：v0.1.0 | 更新时间：2026-10-13
> 本文档是项目全景信息的唯一权威来源；根 `AGENTS.md`（全 Harness 最小启动契约）与
> 根 `CLAUDE.md`（Claude 侧薄壳）只链接本文，不镜像内容。

---

## 变更记录 (Changelog)

| 日期 | 变更内容 |
|------|----------|
| 2027-01-01 | stability_SecondaryDisplay-Monkey-Test：P4-M4 Fastbot 归一化 A/B 可观测性 + ScenarioDevice 定向路径 DSL（Issue #72 评审后 M4）— 新增 `FastbotStats`（记录 fastbotAct calls/returned/handled/fallback/blocked/noAction/unsupported/errors、Operate 动作 click/scroll/back 等、点按资源命中 node/rid/desc/cls/miss 及 Operate aid/target 可见性；summary.json 增加 `fastbot` 对象、摘要输出 `FASTBOT_STATS`）；新增 `scripts/run_ab_d2.sh`（逐轮复位/清 `.fbm` 冷启动/拉取 summary/TSV 与跨 seed 并集、支持 `--fastbot-model-reset=off` 与 `--dry-run`）；`ScenarioJudge`/`ScenarioDevice` 扩展轻量 `tap:`/`longclick:`/`back` 定向路径 DSL（坐标或 text/desc/rid 选择器、前缀可含逗号，不新建 schemas 引擎）并新增 opt-in `scenarios/mly_lx2_paths.json`（2 条壁纸路径）与 `tools/run_tests.sh paths`；两台 MLY-LX2 各 4 seed×500 步×heuristic/fastbot A/B：16 轮 rc=0，heuristic ok=3882/fail=0/empty=118/union 15 元素 9 页面，fastbot ok=3842/fail=15 瞬态/empty=143/union 16 元素 11 页面，calls=3561 handled=1957 fallback=1604（45.0%）click=1643 scroll=1777 back=141 hitRid=109 miss=142，无 crash/ANR/tombstone/display_off；host 639+STP_DRYRUN_OK+STEP_SUMMARY_CLI_OK+AB_DRYRUN_OK / device 655 / e2e 7 / 场景 8/8 / 路径 2/2 通过，dex 151,572 B md5 `a8b5a874…`；PR #76 复核修复 `run_ab_d2.sh` 稀疏 profile 合并/默认模型回退、unions 按 seed 精确读取+去 CR、jget 强制数字，补充 heuristic 默认推荐/fastbot 可选探索定位结论（Java/dex 未改动），见 `evidence/p4_m4_ab_dsl_20270101.md` |
| 2027-01-01 | stability_SecondaryDisplay-Monkey-Test：P4-M3 流式步骤观测 + 离线汇总 + 事故取证（Issue #72 评审后 M3）— 新增 `StepLog`（BufferedWriter 流式 steps.jsonl，20 行批量 flush、`--steps-log`/`--steps-log-sample`/`--steps-log-max-kb` 硬上限 8MB 防爆盘，字段 step/action/ok/pageStableKey/pageId/nodeCount/unique/newElements/emptyReason/mode/target，summary 输出 stepsLogLines/Bytes/Truncated）；新增纯 Java `StepAnalyzer`/`StepSummaryCli` + `scripts/summarize_steps_d2.sh`（按页停留/有效率/动作饱和状态与 head/tail N 步轨迹，支持 coverage.json）；`collect_incident_d2.sh` 拉取 steps.jsonl 并自动生成 step_summary.json/txt，`monkey_d2_stp.sh` 同步拉取；host 583+STP_DRYRUN_OK+STEP_SUMMARY_CLI_OK / device 599 / e2e 7 通过，真机 10 步 steps.jsonl 与 summary/incident 汇总一致，dex 144,740 B md5 `ebc4ce45…`，见 `evidence/p4_m3_steps_observability_20270101.md` |
| 2027-01-01 | stability_SecondaryDisplay-Monkey-Test：P4-M2 按页动作饱和状态机 + 跨轮覆盖账本（Issue #72 评审后 M2）— 新增 `PageActionState`（page×kind×target 的 attempts/effectCount/failCount + unvisited/valid/attempted/saturated；权重 unvisited+8/valid+2/saturated 下限1+epoch100 decay）替代旧 `sTried` 并接入 Actions/Replay/Fastbot/Dialog；新增 `CoverageLedger`（`coverage.json` schema1，500 pages/2000 actions，`--coverage-load` 默认随 replay-load、`--coverage-save` 默认 on，兼容 transitions.txt）；`run_control_d2.sh` 按文件精确清理并分别保留 transitions/coverage，`run_scenarios_d2.sh` 透传、`collect_incident_d2.sh` 收录 coverage.json；host 558+STP_DRYRUN_OK / device 574 / e2e 7 / 场景 8/8 通过，真机跨轮 coverage.json 生成/加载/保留验证通过，dex 133,880 B md5 `2eda2d72…`，见 `evidence/p4_m2_action_ledger_20270101.md` |
| 2027-01-01 | stability_SecondaryDisplay-Monkey-Test：P4-M1 覆盖统计归一化 + Profile 黑名单 + Fastbot 归一化输入（Issue #72 评审后 M1）— 新增 `Normalizer`（保守归一化 Battery N percent/N%/时间/日期/纯数字，语义文本不变），`NodeInfo` 保留原始 text/desc 并新增 normText/normDesc/stableSig/legacySig；`Pages` 统一归一化 `stablePageKey` 并将 `sPg*` `int[256]` 改为 Map；`DeviceProfile` 增加 normalize.rid 与 ignore.tap/ignore.all rid/desc/regex（默认仅 tap-only 屏蔽时间/日期/电量，不拉黑壁纸），`Config`/脚本支持 `--normalize/--blacklist`，summary 增加 rawUniqueNodes/rawPages/ignoredTap/ignoredAll/NORM_STATS；Fastbot `pageActId` 用 stablePageKey、`AiClient` 输入归一化 XML，页面 XML 快照保持 raw；host 512 + STP_DRYRUN_OK / device 528 / e2e 7 + 场景 8/8 通过，真机 normalize on/off 与 Fastbot 6 步冒烟通过，dex 125,924 B md5 `d118a42e…`，见 `evidence/p4_m1_normalization_20270101.md` |
| 2026-12-31 | stability_SecondaryDisplay-Monkey-Test：P525AAN 两台 8 小时统一验证复核修复 — 最新 STP 包装（main fdc6c63）在两台 P525AAN 各运行 480min（33,275/32,982 steps，fail 2/0，empty 1.22%/1.35%，noRoot 主导，unique 24/20 pages 22/14，crashes/anr/tombstone/display_off 0）；复核修正 incident 规则：`camera_launch_cover`+`mode_camera` 页面快照归 `expected`、低失败率(<1%) `injection_fail_transient` 降为 `info`、`platform_info` 不单独升级 verdict；离线重放两份 8h raw 均得 `expected_transition`（包装 exit 0）；记录设备2 SPRD Uniview 107000003 `Camera ISP timeout`（FAULT/DEBUG，3 条 grab_img/isp_timeout，测试后 382s）待平台侧确认；host 447+STP_DRYRUN_OK / device 463 / e2e 7 通过，dex 116,792 B md5 `1087f75c…`，见 `evidence/p3_unified_8h_validation_20261231.md` |
| 2026-12-30 | stability_SecondaryDisplay-Monkey-Test：P3-M3b STP/AIMonkey 包装（Issue #65）— 新增 `scripts/monkey_d2_stp.sh` 与 `stp/aimonkey/{bundle.json,run.sh,README.md}`：映射 STP 参数/环境变量（steps/duration-min/seed/decider/profile/events/events-mode/scenario-ids/throttle/gesture/depth/replay/empty-retry/device/out-dir）到 ControlMonkey 命名参数，自动选设备/推 dex+profile+scenarios/预授权/唤醒/运行/拉取 artifacts（summary/dialogs/transitions/scenario_report/pages）/平台优先 incident，统一 `[StpWrapper]`+`STP_RESULT` 日志、`result.json` 与退出码（0 pass、1 anomaly/fail、2 config、3 device/incident、4 confirmed defect）；`run_scenarios_d2.sh` 增加运行时/手势/深度/replay/empty-retry 透传、预授权与 `CM_AUTO_INCIDENT=0` 去重；host 439 Java checks + `STP_DRYRUN_OK` / device 455 / e2e 7 通过，真机事件并发 12 步、纯引擎 5 步与失败路径 rc=1 验证通过，dex 116,188 B md5 `094fd297…`，见 `evidence/p3_m3b_stp_wrapper_20261230.md` |
| 2026-12-30 | stability_SecondaryDisplay-Monkey-Test：P3-M3a 异常现场采集与平台优先归因（Issue #65）— 新增 `scripts/collect_incident_d2.sh`（探测 MTK AEE/SPRD Uniview 平台，默认只采集窗口内平台事件元数据引用 + ControlMonkey summary/dialogs/pages/transitions/scenario_report/profile/display state/ps/tombstones + 可选 steps log；平台未知或 `--full-syslogs` 才采集 logcat/dumpsys fallback）与纯 Java `IncidentInput/IncidentFinding/IncidentAnalyzer/IncidentPackager/IncidentReport/IncidentCli`；`disposition` 区分 platform/fallback/controlmonkey/candidate/expected，平台已知时 logcat crash/anr/tombstone 降级 0.55–0.60，新增 `platform_crash/anr/native_tombstone/restart/event`，按 `kind|process|timestamp|signature` 去重并输出 `verdict`（confirmed_platform_defect/confirmed_defect/controlmonkey_anomaly/anomaly_candidate/expected_transition/no_issue）；`run_scenarios_d2.sh` 失败自动采集并传 `--since-epoch`；host 439 / device 455 checks + e2e 7 checks 通过（含 PR #69 复核修复：目标 display 行过滤、平台路径根剥离与 JE/NE/KE/SWT/HWT 分类、设备端时钟 epoch、crash 缓冲隔离、summary platform_* 计数、per-device tombstone 基线、mktemp 编译目录与 since_epoch 回读），构造平台优先/fallback fixture 与真机 sprd_uniview 最小包/场景失败/display_off 采集通过，dex 116,188 B md5 `094fd297…`，见 `evidence/p3_m3a_incident_20261230.md` |
| 2026-12-30 | stability_SecondaryDisplay-Monkey-Test：P3-M1 外部事件场景注入器（Issue #65）— 新增 `scenarios/mly_lx2.json`（8 场景：debug_notify/sms/call/music、camera_preview、wallpaper_picker、battery_level_16/low_15，字段 id/inject/observe/cleanup/timeout_ms/hold_ms/expect_recovery/modes；命令 DSL sh/click/sleep/wake/swipeup，谓词 on/wins/nodes/battery/pkg/text/desc/rid/page/loading/log）；新增 `scripts/run_scenarios_d2.sh`（模式 A solo reset→inject→observe→cleanup→恢复 + 模式 B concurrent 与 ControlMonkey 步间隔并发，`[Scenario]` 时间线）与 `tools/run_tests.sh scenario`；新增 `Json/ScenarioObservation/ScenarioJudge/ScenarioCatalog/ScenarioReport/ScenarioDevice/ScenarioConductor`，`Config`/`Engine`/`run_control_d2.sh` 接入 `--scenarios/--scenario-ids/--scenario-interval-steps/--scenario-report`；显式识别 `mode_camera`（nodes=5）过场页 `loading_seen`，不隐藏 fails/empties；模式 A 8/8（new_pages 8、new_elements 21、loading_seen 1、crashes/tombstones/residual 0），模式 B 全量 8/8（steps=85, interval=10：observed/recovered 8、new_pages 8、new_elements 22、loading_seen 1、fails_during 3、empties_during 5、crashes/tombstones/residual 0）；host 369 / device 385 checks + e2e 7 checks 通过，dex 90,612 B md5 `c801750f…`，见 `evidence/p3_m1_scenarios_20261230.md` |
| 2026-12-28 | stability_SecondaryDisplay-Monkey-Test：P3-M2 DeviceProfile + 硬编码收口 + `--wake-only` 淘汰 RearWake（Issue #65）— 新增 `DeviceProfile`（内置 `mly_lx2` + `profiles/mly_lx2.properties`，`--profile=<内置名|文件>`、`--display-id`、`--camera-pkg`）收口 display id/几何/相机与 shell 包名/唤醒 action-component-keycode-flags/睡眠设置/Fastbot 模型与前缀/CANCEL 坐标；`Platform.detectDisplaySize` 经 `Display.getRealMetrics()` 自动探测逻辑尺寸（MLY-LX2 实测 296x240），`Input` 手势/点击/FB 矩形改按 profile 宽高比例且 296x240 下数值范围不变；`--wake-only`（`Looper.prepareMainLooper()`+profile 广播）替代并删除 `RearWake.smali`/`RearWake.dex`，`tools/build_dex.sh` 仅剩 `control|probe|all`；新增 `tools/profile.sh`，`run_control_d2.sh`/`run_monkey_d2.sh`/`tools/run_tests.sh` 全量 profile 化并支持自定义 profile 推送，`toolchain.sh` 增补 `ADB_BIN` 发现；host 308 / device 324 checks + e2e 7 checks 通过，旧/新 dex seed=555 20 步日志 diff=0，dex 57,264 B md5 `9948bfe9…`（含 PR #67 复核修复：run_monkey_d2 md5 重推、空 sleep 保护、DeviceProfile wake.action/cancel 校验、Util.positiveSpan、Display id 数字边界匹配、run_device 透传 display id、拒绝空 CLI 覆盖），见 `evidence/p3_m2_device_profile_20261228.md` |
| 2026-12-28 | Tinno 新增版本前缀 `MLD-NX3-Tigo`，对应 PAANX 项目；PAANX 的三个 Carrier 前缀互相命中、互相回归 |
| 2026-12-28 | Tinno 回归：已解决单在修复版本或之后复现时自动追加备注 |
| 2026-12-28 | Tinno 回归：命中 `needInfo` 历史单时转回 In Progress，再按 Open 单方式更新并备注 |
| 2026-12-28 | Tinno 历史单匹配：比对 Environment 时忽略 `ExpType`，并兼容报错原因新旧格式 |
| 2026-12-28 | Tinno PFDCAA/532：短版本与 DailyBuild 按日期对齐；导出历史单后字段完整且版本可解析时自动补录本地库 |
| 2026-12-28 | stability_SecondaryDisplay-Monkey-Test：P2 阶段 1 精简版 P2（Issue #62 路线 A）— 空窗口 `Empty.classifyEmpty`（off/no_win/no_root）+ `summary.json emptyReasons/emptyRetries/emptyRecovered/emptyRaw` + `EMPTY_STATS rawPct/finalPct`（仅最终 SKIP 时重新分类/累计，恢复步不记 SKIP/步号）；观测 A/B（4×500×2）133 空窗全为 `no_root` 106 / `no_win` 27 / `off` 0 → 默认启用 `waitRoot2()`（`--empty-retry=2`）；`--replay=auto`（heuristic 原触发+动态 10% 比例预算，fastbot 仅 `mode==2`+5% 预算；fastbot 回放 143→19）；`Swipe` 安全状态机（DOWN 失败仅重试 1 次、中段/UP 失败补 `ACTION_CANCEL` 不重试）；`clearPending` 下沉 `tryWake/hardReset` + 真机 hardReset E2E；验证 A/B（auto+retry2）heuristic 1980 ok+20 empty / fail0 / replays117，fastbot 1929 ok+68 empty+3 fail 瞬态 / replays19 / union19；2000 步长跑 heuristic 1958 ok+42 empty / fail0 / unique19 / replays115，fastbot 1928 ok+66 empty+6 fail 瞬态 / unique19 / replays18；host 256 / device 272 checks + e2e 通过，dex 51,524 B md5 `0f1a7d52…`，见 `evidence/p2_stage1_minimal_20261228.md` |
| 2026-12-28 | stability_SecondaryDisplay-Monkey-Test：P2 阶段 0 工程复利底座（Issue #62 路线 A）— `ControlMonkey`/`NodeInfo` 由 4,510 行手写 Smali 迁至 `src/java/` 模块化 Java（入口/配置、A11y 树、调度/回放、弹窗、输入、隐藏 API 反射桥、Fastbot 反射适配、产物），`tools/build_dex.sh` 改用 javac+d8（`tools/toolchain.sh` 自动发现 JDK/d8/android.jar，可环境变量覆盖）；单测入库 `tests/java/controlmonkey/`（宿主 JVM 纯逻辑 215 checks + 设备端 231 checks，`tools/run_tests.sh host|device|all`）；引擎与脚本支持 `--key=value` 命名参数（仅保留原 14 位置参数兼容，`--replay=off|legacy|auto`、`--empty-retry` 阶段 1 预留），脚本内部改用命名参数；旧/新 dex 同 seed 20 步日志逐字节一致（sha256 相同），4×500×2 回归 A/B 无覆盖/稳定性回归（heuristic 1967 ok+33 empty / unique 均值 18.25 / 并集 19，fastbot 1929 ok+69 empty+2 fail 瞬态 / unique 均值 19.0 / 并集 19，rewakes/hardResets 0），PR #63 复核 P2 修复（DeviceSelfTest 临时目录+清理、run_tests device 不覆写 bin dex、Config decider/位置参数/空格值校验、macOS SDK 路径、GitHub Actions host CI），dex 47,552 B md5 `3d04f7ab…`，见 `evidence/p2_stage0_foundation_20261228.md` |
| 2026-12-28 | stability_SecondaryDisplay-Monkey-Test：P1-M3 `replay=0` 消融对照（4×500×2，配对同 seed，其余参数同 PR #60 重测）— heuristic replay=1 vs 0：unique 均值 17.75 vs 15.75（+2.00）、并集 19 vs 16（+3：Dark beach/home_time_image/home_date）、pages 8.25 vs 7.00、空窗口 3.95% vs 3.30%（+0.65pp）；fastbot：unique 16.75 vs 18.25（−1.50，受 seed 27182818 12 vs 19 离群影响）、并集 19/19、pages 8.25 vs 8.75、空窗口 4.70% vs 5.25%（−0.55pp）；两组合计空窗口 4.33% vs 4.28%（基本持平），跨组元素并集均 19，回放收益主要体现在 heuristic，fastbot 回放约占 8% 步数且无稳定增益，见 `evidence/p1_m3_replay_20261227.md` |
| 2026-12-28 | stability_SecondaryDisplay-Monkey-Test：P1-M3 稳定页面键 + 转移图/卡页回放（含 PR #60 复核修复：目标键 `R>`D>`C` 缓存并清洗分隔符、`findNodeByKey` 强制 `isCandidate`、无效目标/失败注入跳过、切页重置同页回放计数、`FB_CLICK/FB_LONG_CLICK/FB_BACK` 纳入转移图、去除 `GESTURE/TAP_RANDOM`、tried 轮转复用与 `BACK` 无焦点暂缓重试、硬复位清 pending、脚本 `REPLAY_LOAD != 0` 口径统一）— `sCurStableKey`（cls\|desc\|rid 哈希去 text）、`sTrans` 转移记录（上限 200）、卡页 `tryReplay` 回放（REPLAY_TAP/LONG/SWIPE/BACK，每页连续 2 次）、`transitions.txt` TSV 持久化与 `replayLoad` 默认关闭开关、`summary replays/transitions`；A/B 重测（4×500×2，2026-12-28）heuristic 1921 ok+79 empty（unique 均值 17.75 / 并集 19，pages 8.25）、fastbot 1904 ok+94 empty+2 fail 瞬态（unique 16.75 / 并集 19，pages 8.25），两组并集 19 元素完全一致且无 `FrameLayout###` 根容器污染（2026-12-27 初版“20 元素”作废），回放 126/156 全部 `ok=1`，dex 31,888 B md5 `aef9bb95…`，见 `evidence/p1_m3_replay_20261227.md` |
| 2026-12-26 | stability_SecondaryDisplay-Monkey-Test：P1-M2 按页调度 + 阈值自适应（含 PR #59 复核修复：sPgEnter/真实新元素判高产、条件互斥、自适应仅 fastbot、sEscapes 口径、弹窗 prevVisitedSize 同步、tighten 下限 1）— 按次访问统计 + CLICK/SCROLL(观测)/ESCAPE 模式、DONE 页缩减预算、`satSteps<=0 && pageBudget<=0` 关闭；最终 A/B（4×500×2）heuristic 1940 ok+60 empty（unique 18.0/pages 7.0），fastbot 1899 ok+99 empty+2 fail 瞬态（unique 17.75/pages 10.0），dex 27,564 B md5 `c0f8bc0a…`，见 `evidence/p1_m2_sched_adapt_20261226.md` |
| 2026-12-26 | stability_SecondaryDisplay-Monkey-Test：PR #58 复核修复 — `a11yClickByTexts` 增加精确文本/描述匹配（防 `Don't allow/不允许` 子串误点）、`popupAct` 点击失败回退 BACK 且第 4 步起强制 BACK 升级、`dialogs.json` step 改用循环步号 `sCurStep`、`getRoot2` 回退首个非空根窗口、`fbClickBlocked` 阈值 <=0 禁用、`detectDialog` 系统弹窗校验 `sFocused`；dex 25,324 B md5 `60d46a7d…`，复测通过 |
| 2026-12-26 | stability_SecondaryDisplay-Monkey-Test：P1-M1（弹窗处理 + 参数化/窗口枚举）— 阈值参数化（clickVisit/clickTried/scrollGatePct/satSteps/pageBudget）、`getRoot2` 多窗口/系统弹窗选择、`detectDialog`（PERM/CONFIRM/SYSTEM_BLOCK/GENERIC）与 `popupAct`（权限默认允许，a11y `ACTION_CLICK` 绕过副屏 Presentation 触摸遮蔽；CONFIRM 探索 2 步后强制取消防循环）、`dialogs.json`；单测/冒烟/权限弹窗与删除确认弹窗端到端通过，见 `evidence/p1_m1_popup_20261226.md` |
| 2026-12-25 | stability_SecondaryDisplay-Monkey-Test：按 PR #54/#55/#56 统一事后复核修复（`norm`/`weight`/`tapNode` 分支与钳制、`findNodeAt` 取最内层、`FB_SCROLL_*` 不记元素覆盖、`fbInit`/`fastbotAct` 异常兜底、`FB_FUZZ` 400ms 间隔、`tryWake` 缓存、`steps<=0` 语义、macOS Bash 3.2 去 `mapfile`）；重建 dex（20,212 B）并重跑多种子与 A/B 刷新基线：并集 19 元素（两组一致），fastbot 页面均值 9.0 vs 启发式 8.0，见 `evidence/p0_hybrid_ab_20261225.md`、`evidence/multiseed_validation_20261225.md` |
| 2026-12-25 | stability_SecondaryDisplay-Monkey-Test：ControlMonkey v3 P0（轻量混合门控、权限预授、每页 XML 快照 + `summary.json`、连续空窗口硬复位、dex md5 重推）；评审修复（门控分支/概率反转、XML 快照判定、REWAKE 计数耦合、writeText/hardReset 健壮性）后 A/B 复测（后续数据被统一复核修复重测替换，见上条） |
| 2026-12-25 | stability_SecondaryDisplay-Monkey-Test：ControlMonkey v3 新增可选 Fastbot 决策层（`decider=fastbot`，复用开源 Fastbot AiClient + libfastbot_native.so；按许可工件仅本地/内部使用，不入库） |
| 2026-12-25 | stability_SecondaryDisplay-Monkey-Test：补充 ControlMonkey v2 多种子长跑验证（4 seed × 500 步，1951 ok / 0 fail，并集 19 元素、9 页面形态），见 `evidence/multiseed_validation_20261225.md` |
| 2026-12-25 | 新增 android-tools/stability_SecondaryDisplay-Monkey-Test：副屏（Display 2）专用 Monkey（补丁版）与控件感知引擎 ControlMonkey v2（只投副屏、控件识别、页面/元素覆盖统计） |
| 2026-12-15 | 沉淀项目 Skill：`.cursor/skills/jira-stability-batch`（稳定性 Jira 两阶段 dry-run/真实提单） |
| 2026-12-15 | Tinno 定级：`Reboot` / `kernel_crash` 等同 `Kernel (KE)`（`>0`→S），并写入定级表显式行 |
| 2026-12-09 | stability_Offline-Flash：强制 OOBE 收尾（finish_oobe.sh / OOBE.sh）、锁改产物目录；新增模块内 skill `mtk-offline-flash` |
| 2026-12-09 | 新增 python-tools/stability_Offline-Flash：同串号 MTK 线下刷机（adb -t），由 ~/stp552-lx2-v143 归化 |
| 2026-11-05 | stability_Start-Log-Scan V2.1.1：解压失败 dbg 的 DeviceId 只取已证明的串号目录，不再把项目目录当作设备号 |
| 2026-11-04 | stability_Start-Log-Scan V2.1.0：去重规则抽为 `modules/dedup/aee_rule.py`；新增成员关系 `*_members.json`（stp.scan_membership 1.0）与 `-match_issues`，供 STP 平台读取问题归并；恢复 `-merge_files_list`；发布按 tag `start-log-scan/vX.Y.Z` |
| 2026-10-21 | 新增 windows-tools/system_mouse_without_borders：基于 PowerToys MWB，修单向剪切板、传速缓冲、文件上限 1GB |
| 2026-10-13 | windows-scheduler 支持 `DailyAt` 多时间点（单任务多触发器）；新增 WSL 定时执行用法与 `wsl -e`/`bash -lc` 调用形态对照 |
| 2026-10-13 | 文档重构：全景内容由根 CLAUDE.md 迁入本文档；根 CLAUDE.md / AGENTS.md 瘦身为薄壳与最小契约 |
| 2026-10-13 | Tinno Jira 工具 labels 修复：建单保留测试专项标签并追加固定标签「稳定性测试」；新增历史单补打脚本 `retro_patch_tinno_labels.py` |
| 2026-06-13 | stability_Jira-Automation 迁移为 Transsion/Tinno/Moto 三套独立工具 |
| 2026-05-26 | 新增 linux-tools/system_Task-Scheduler（systemd taskmgr，对齐 macOS） |
| 2026-03-25 | 新增 stability_Start-Log-Scan、stability_FTPserver-Check、universal_Automation-Create-Task 模块 |
| 2026-02-06 | 新增 Top300 Result Filler、MemoryFusion、Factory-Reset 工具模块 |
| 2026-02-04 19:23:02 | 初始化项目全景文档，完成全仓扫描与模块识别 |

---

## 项目愿景

Automation Toolkit 是为 Tinno Auto 内部测试团队设计的自动化工具集，旨在：

1. **统一管理**：集中管理各类测试工具和脚本，避免分散存储
2. **提高效率**：自动化处理重复性测试数据整理工作
3. **易于扩展**：模块化设计，便于添加新的工具和功能
4. **跨平台支持**：支持 Windows、Linux、macOS

---

## 架构总览

```
automation-toolkit/
├── python-tools/              # Python 工具集
├── macos-tools/
│   └── system_Task-Scheduler/ # launchd taskmgr
├── linux-tools/
│   └── system_Task-Scheduler/ # systemd taskmgr
├── windows-scheduler/         # Windows taskmgr
├── windows-tools/
│   └── system_mouse_without_borders/  # MWB 剪切板/传文件定制
├── shared/
│   └── python-utils/
├── docs/                      # 项目全景文档（本文件）
```

---

## 模块结构图

```mermaid
graph TD
    A["automation-toolkit (根)"] --> B["python-tools"];
    A --> C["shared"];
    A --> D["android-tools (规划)"];
    A --> E["java-platforms (规划)"];
    A --> F["node-scripts (规划)"];

    B --> G["performance_SMT_ResultFiller"];
    B --> H["performance_Top300_ResultFiller"];
    B --> I["system_MemoryFusion"];
    B --> J["universal_Factory-Reset"];
    B --> L["stability_Start-Log-Scan"];
    B --> M["stability_FTPserver-Check"];
    B --> N["universal_Automation-Create-Task"];
    B --> O["stability_Jira-Automation"];

    C --> K["python-utils"];

    O --> O1["Transsion_Jira_Tool_20260323"];
    O --> O2["Tinno_Jira_Tool_20260520"];
    O --> O3["Moto_Jira_Tool_20251201"];

    click G "../python-tools/performance_SMT_ResultFiller/CLAUDE.md" "查看 SMT Result Filler"
    click H "../python-tools/performance_Top300_ResultFiller/CLAUDE.md" "查看 Top300 Result Filler"
    click K "../shared/python-utils/CLAUDE.md" "查看 python-utils"
    click O "../python-tools/stability_Jira-Automation/CLAUDE.md" "查看 Jira 自动化"
```

---

## 模块索引

| 模块路径 | 语言 | 职责描述 | 状态 |
|----------|------|----------|------|
| [python-tools/performance_SMT_ResultFiller](../python-tools/performance_SMT_ResultFiller/CLAUDE.md) | Python | SMT 性能测试结果自动填充 Excel 工具（动效丢帧/滑动丢帧） | 活跃 |
| [python-tools/performance_Top300_ResultFiller](../python-tools/performance_Top300_ResultFiller/CLAUDE.md) | Python | Top300 应用启动时间数据自动填充 Excel 工具 | 活跃 |
| [python-tools/system_MemoryFusion](../python-tools/system_MemoryFusion/) | Python | 内存融合工具 | 活跃 |
| [python-tools/universal_Factory-Reset](../python-tools/universal_Factory-Reset/) | Python | 通用恢复出厂设置工具 | 活跃 |
| [python-tools/stability_Start-Log-Scan](../python-tools/stability_Start-Log-Scan/) | Python | 稳定性测试日志扫描分析工具（AEE/TNE/KE） | 活跃 |
| [python-tools/stability_FTPserver-Check](../python-tools/stability_FTPserver-Check/) | Python | FTP 服务器日志检查与未解析 dbg 报告工具 | 活跃 |
| [python-tools/stability_Memory-Leak-Monitor](../python-tools/stability_Memory-Leak-Monitor/) | Python | Android agent 主机侧内存泄漏监测（system_server/launcher3/systemui/settings，堆占比 85%/95% 分档、崩溃前抓 hprof） | 活跃 |
| [python-tools/stability_Offline-Flash](../python-tools/stability_Offline-Flash/) | Python | 同串号 MTK 线下刷机（`adb -t` + USB 口身份，V5 SP Flash Tool；强制 OOBE 收尾） | 活跃 |
| [python-tools/stability_Offline-Flash/.cursor/skills/mtk-offline-flash](../python-tools/stability_Offline-Flash/.cursor/skills/mtk-offline-flash/) | Skill | 同串号 MTK 线下刷机战役 SOP（金丝雀 → 放量 → OOBE） | 活跃 |
| [python-tools/universal_Automation-Create-Task](../python-tools/universal_Automation-Create-Task/) | Python | ITMS 自动化批量创建测试任务工具 | 活跃 |
| [python-tools/stability_Jira-Automation](../python-tools/stability_Jira-Automation/CLAUDE.md) | Python | 稳定性测试 Jira 批量提单（Transsion / Tinno / Moto 三套工具） | 活跃 |
| [shared/python-utils](../shared/python-utils/CLAUDE.md) | Python | 共享 Python 工具库 | 初始 |
| [macos-tools/system_Task-Scheduler](../macos-tools/system_Task-Scheduler/) | Bash | launchd 定时任务管理器 | 活跃 |
| [linux-tools/system_Task-Scheduler](../linux-tools/system_Task-Scheduler/) | Bash | systemd 用户定时任务管理器 | 活跃 |
| [windows-scheduler](../windows-scheduler/) | PowerShell | Windows 任务计划程序定时管理 | 活跃 |
| [windows-tools/system_mouse_without_borders](../windows-tools/system_mouse_without_borders/) | C# / PowerToys | MWB 定制：单向剪切板修复、传速、1GB 上限 | 活跃 |
| [android-tools/stability_SecondaryDisplay-Monkey-Test](../android-tools/stability_SecondaryDisplay-Monkey-Test/) | Java / Bash / smali | 副屏（Display 2）专用 Monkey、控件感知引擎与外部事件场景注入器：只投副屏、控件树识别、页面/元素覆盖统计、场景报告 | 活跃 |

---

## 运行与开发

### Windows 环境

```powershell
# 进入工具目录
cd python-tools\performance_SMT_ResultFiller
# 或
cd python-tools\performance_Top300_ResultFiller

# 安装依赖
pip install -r requirements.txt

# 运行工具
python main.py
# 或双击 Start.bat
```

### Linux/Mac 环境

```bash
# 进入工具目录
cd python-tools/performance_SMT_ResultFiller
# 或
cd python-tools/performance_Top300_ResultFiller

# 安装依赖
pip install -r requirements.txt

# 运行工具
python main.py
```

### 环境要求

- **Python**: 3.8+
- **依赖管理**: pip (Python), make (Linux/Mac)

---

## 测试策略

| 模块 | 测试框架 | 测试状态 | 备注 |
|------|----------|----------|------|
| performance_SMT_ResultFiller | pytest | 未配置 | CI 中预留测试命令 |
| performance_Top300_ResultFiller | pytest | 未配置 | CI 中预留测试命令 |
| stability_Jira-Automation | pytest | 局部覆盖 | Transsion / Tinno 各自 `test/` 目录；Tinno venv38 无 pytest，用 `-m unittest discover -s test -p "test_*.py"` |
| stability_Memory-Leak-Monitor | pytest | 已配置 | CI 运行 `python-tools/stability_Memory-Leak-Monitor/test/`（阻塞，flake8 关键错误 + pytest） |
| python-utils | - | 无测试 | 空模块，待开发 |

**CI 配置**: `.github/workflows/python-tools.yml`
- Lint: flake8（`performance_*` 非阻塞；`stability_Memory-Leak-Monitor` 阻塞）
- Test: pytest（`performance_*` 非阻塞；`stability_Memory-Leak-Monitor` 阻塞）

---

## 编码规范

### Python 代码规范

- **Style**: 遵循 PEP 8
- **Lint**: flake8
- **文档字符串**: Google 风格
- **编码**: UTF-8
- **日志**: 使用 `logging` 模块，输出到文件和控制台

### 命名约定

- 文件夹名: 小写，下划线分隔 (如 `performance_SMT_ResultFiller` 为历史遗留，新模块应使用 `performance_smt_result_filler`)
- 模块名: 小写，下划线分隔
- 类名: 大驼峰 (PascalCase)
- 函数/变量: 小写，下划线分隔

### 忽略规则

项目忽略以下内容（来自 `.gitignore`）：

- Python: `__cache__/`, `*.pyc`, `*.egg-info/`, `.pytest_cache/`, `*.log`
- Java: `target/`, `*.jar`, `*.war`
- Android: `*.apk`, `*.dex`, `.gradle/`
- Node.js: `node_modules/`, `*.eslintcache`
- IDE: `.idea/`, `.vscode/`, `*.iml`
- 项目特定: `*.xlsx`, `*.xls`, `backup/`, `*.hprof`
- 临时文件: `*.tmp`, `*.bak`, `*.cache`, `.ace-tool/`, `.claude/`

---

## AI 使用指引

### 项目上下文

这是一个**内部测试工具集**，主要用于：

1. 自动化处理 SMT 性能测试数据（动效丢帧/滑动丢帧）
2. 自动化处理 Top300 应用启动时间测试数据
3. 内存融合和恢复出厂设置工具

### 关键业务规则

1. **SMT 动效丢帧处理**：
   - 按文件夹索引顺序匹配 Tcid
   - 读取 `trace_analyse_result.xlsx` 中的 `总丢帧数` 列
   - 填写到目标 Excel 的"动效丢帧" sheet

2. **SMT 滑动丢帧处理**：
   - 按文件夹名称匹配 Purpose 列
   - 读取 `FrameOver33ms`、`FrameOver50ms` 列
   - 填写到目标 Excel 的"滑动连续丢帧" sheet

3. **Top300 启动时间处理**：
   - 读取空载/负载测试报告
   - 保留所有原始数据，只为 AM 且非零行计算非首轮平均值
   - 平均值计算方式：所有值之和 ÷ 10000

4. **stability_Jira-Automation 提单工具**：
   - 三套独立子目录：Transsion、Tinno、Moto，互不共享父级代码
   - 统一两阶段：原始 Excel → 上传模板 → 建单/回归
   - Tinno 建单 labels = 测试专项映射标签 + 固定标签「稳定性测试」（专项不可识别时回退 legacy 默认）
   - Tinno VFFCA 严格版本比较：涉及 Jira `fix_version` 时忽略 LX 板型，仅 `current_version`↔`build_version` 区分 LX2/LX3
   - Tinno 出现版本（`build_version`）优先以本地项目库为准；已有本地版本不覆盖
   - Tinno 导出历史单后，字段完整且版本可解析时可自动补录缺失记录；dry-run 只预演不写库
   - Tinno 仅 PFDCAA/532 将 `P532A-16-MMDDVxxx` 与 DailyBuild 时间戳按日期对齐，同日视为同一版本
   - 详见 [stability_Jira-Automation/CLAUDE.md](../python-tools/stability_Jira-Automation/CLAUDE.md)

### AI 辅助开发建议

1. **添加新工具时**：
   - 在 `python-tools/` 或对应语言目录下创建新子目录
   - 创建独立的 `requirements.txt` 或依赖配置
   - 更新根级 `README.md` 和本文档（`docs/project-guide.md`）
   - 在本文档「模块索引」中注册新模块

2. **修改现有工具时**：
   - 保持模块化结构（config/reader/writer/transfer 分离）
   - 更新对应的 README.md
   - 添加或更新测试

3. **CI/CD 更新**：
   - 修改 `.github/workflows/python-tools.yml` 添加新的 CI 任务

---

## 相关链接

- 仓库: `d:\Tinno_auto\automation-toolkit`
- 版本: v0.1.0
- 许可证: Internal Use - Tinno Auto
- 启动契约: [`../AGENTS.md`](../AGENTS.md)
