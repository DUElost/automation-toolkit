# ControlMonkey P4-M1 验证：覆盖统计归一化 + Profile 黑名单 + Fastbot 归一化输入（2027-01-01）

- 设备：`MLY-LX2`（P525AAN，Android 16 / API 36，root），副屏 Display 2（296x240）
- 依据：Issue #72 评审结论（P4-M1 = R1 + R5 + R7 核心；先修尺子、保留原始文本、移除 `int[256]`、黑名单不误杀壁纸）
- 引擎：`bin/ControlMonkey.dex` 125,924 B，md5 `d118a42e0319fecb9496b864f7727e93`
- 新增/修改：
  - 新增 `src/java/controlmonkey/Normalizer.java`
  - 修改 `NodeInfo/State/DeviceProfile/Config/A11yTree/NodeOps/Pages/Engine/Artifacts/Fastbot/ScenarioDevice`
  - 修改 `profiles/mly_lx2.properties`、`scripts/run_control_d2.sh`、`scripts/run_scenarios_d2.sh`、`tools/run_tests.sh`、README、`docs/project-guide.md`

## 实现要点（对应评审 8 个陷阱）

1. **原始文本不变**：`A11yTree.collectNodes` 不再把 `Util.norm` 写回 `text`；新增 `normText/normDesc/stableSig/legacySig`。弹窗关键词、Scenario 断言、`pages/page-*.xml` 均使用原始 `text/desc`。
2. **保守内置归一化**：`Normalizer` 仅处理 `Battery N percent`、`N%`、`HH:MM(:SS)? AM/PM`、星期+日期、ISO 日期、月份+日期、纯数字；`Delete`/`Cancel`/`Flash is on` 等语义文本不合并。
3. **Profile 显式归并**：`normalize.rid`（逗号分隔 RID）命中时 `normText/normDesc` 归并为 `#dynamic`，原始文本保留。
4. **统一 stablePageKey + 移除 int[256]**：`Pages.beginPage`/`computeStableKey` 共用 `Pages.stablePageKey`（基于归一化 `stableSig`，跳过 `ignore.all`）；`sPg*` 改为 `HashMap<String,Integer>`，`sLastActPageKey/sLogPageKey` 字符串化；`rawPageKey`/`sRawPages`/`sRawVisited` 保留旧口径供 A/B。
5. **Profile 黑名单**：`ignore.tap.rid/desc/regex` 与 `ignore.all.rid/desc/regex`（正则多模式 `;` 分隔，非法正则加载报错）；默认 profile 仅 tap-only 屏蔽 `home_time_image`/`home_date`/`Battery N percent`，**壁纸保持可点击/可长按**；`ignore.tap` 节点保留树/页面签名/XML 但不进入随机候选（`NodeOps.isSelectable`），`ignore.all` 同时从页面键、候选、归一化 Fastbot XML 中排除；原始 XML 保留。`--blacklist=off` 关闭并计入 summary。
6. **Fastbot 归一化**：`Fastbot.pageActId()`/`Util.fastbotActId` 使用 `d2_<stablePageKey>`；`AiClient.getAction` 输入 `A11yTree.buildNormalizedPageXml(root)`（归一化 text/desc、尊重 ignore.all）；页面快照 XML 仍 raw；`--normalize=off` 时用 raw XML/旧式 norm text。
7. **配置/脚本**：`Config` 新增 `--normalize=on|off`、`--blacklist=on|off`；`run_control_d2.sh`/`run_scenarios_d2.sh` 透传；`summary.json`/`NORM_STATS` 输出 `normalize/blacklist/rawUniqueNodes/rawPages/ignoredTap/ignoredAll`。
8. **测试覆盖**：host 新增 `testP4NormalizerBlacklist` 及 DeviceProfile 新键/非法正则测试；覆盖电池/时间/日期/纯数字、语义不误伤、RID 归并、stablePageKey 电池无关、rawKey 保留、tapBlocked/allBlocked 语义、壁纸不拉黑、Fastbot actId 前缀/稳定性。

## 验证结果

### 自动测试

- `./tools/run_tests.sh host`：`HOST_TESTS_OK checks=512` + `STP_DRYRUN_OK` 通过。
- `./tools/run_tests.sh device`：`SELF_TEST_CORE_OK checks=512`、`DEVICE_TESTS_OK checks=528` 通过。
- `./tools/run_tests.sh e2e`：`HARD_RESET_E2E_OK checks=7` 通过。
- `./tools/run_tests.sh scenario`：`[Scenario] SUMMARY mode=A total=8 ok=8 failed=0` 通过（原始 text/desc 的 Scenario 断言无回归）。

### 真机冒烟（MLY-LX2）

- 归一化/黑名单开：`run_control_d2.sh --steps=8 --throttle-ms=200 --seed=20261230 --replay=off --normalize=on --blacklist=on`
  → `NORM_STATS normalize=1 blacklist=1 uniqueNodes=1 pages=2 rawUniqueNodes=1 rawPages=2 ignoredTap=15 ignoredAll=0`；
- 关闭对照：同参数 `--normalize=off --blacklist=off` → `NORM_STATS normalize=0 blacklist=0 uniqueNodes=3 pages=2 rawUniqueNodes=3 rawPages=2 ignoredTap=0 ignoredAll=0`；
- Fastbot：`--decider=fastbot --steps=6 --normalize=on --blacklist=on --replay=off` → `ok=6`、`FB_CLICK/FB_SCROLL_TD` 正常，
  `fastbot native : library load!`、`NORM_STATS normalize=1 blacklist=1 uniqueNodes=4 pages=3`；归一化 actId/XML 输入无异常。

## PR #73 评审复核修复

- **P1-1 Normalizer 日期正则收敛**：显式枚举星期/月份全称与缩写并支持可选点号，修复 `Mark 2`/`Margin 10`/`Decoder 1`/`Separate 5`/`Junior 2`/`Apron 3` 误匹配；
  正例覆盖 `Thu, Dec. 31`、`Thursday, December 31`、`Mar. 3`；host 单测全部补齐。
- **P1-2 Fastbot XML 与黑名单解耦**：新增 `A11yTree.buildFastbotPageXml(root)`，`sNormalizeEnabled` 与 `sBlacklistEnabled` 独立生效，
  `--normalize=off` 保留原始文本（不再走 `Util.norm` 死代码）；`ignore.all` 不再剪掉节点/子树或产生空根 XML，而是以
  `clickable/enabled/scrollable/long-clickable=false` 写入节点，与 `collectNodes` 保留树结构语义一致；`Fastbot` 始终调用该构建器。
- **P1-3 统计副作用与场景一致性**：移除 `A11yTree.collectNodes()` 内全局 `sIgnoredTap/sIgnoredAll` 自增，改为 `Engine` 主循环每步
  `collectNodes` 后显式统计（避免 ScenarioDevice 轮询污染 summary）；`ScenarioDevice.observe()` 的 `pageKey` 统一使用
  `Pages.stablePageKey(nodes)`；`ScenarioDevice.main()` 应用 `cfg.normalize/cfg.blacklist`；`run_scenarios_d2.sh` solo 模式透传
  `--normalize/--blacklist`。
- **P2-4 tapBlocked 全链路**：`Fastbot` `FB_LONG_CLICK` 检查 `node.tapBlocked`；`Replay` 使用 `NodeOps.replayAllowed` 拦截 tapBlocked
  目标；host 单测覆盖。
- **P3-5/6/7**：证据/文档日期统一改为 `2027-01-01`（文件改名为 `p4_m1_normalization_20270101.md`）；移除 Engine 重复
  `Pages.computeStableKey` 调用；`DeviceProfile` 缓存 rid/desc 拆分数组；profile 默认 regex 统一 `(?i)Battery [0-9]+ percent`；
  host 单测补充 >256 页 `beginPage/updatePageStats`、ignore.all 排除 stablePageKey 但保留 rawPageKey、tapBlocked/replayAllowed、
  Normalizer 负例。
- 复核后回归：host `512` + `STP_DRYRUN_OK`、device `528`、e2e `7`、场景 `8/8` 通过；dex `125,924 B` md5 `d118a42e0319fecb9496b864f7727e93`。

## 边界与后续

- 本 PR 为 P4-M1 度量地基；P4-M2（动作饱和状态机 + 跨轮 coverage.json）、P4-M3（steps.jsonl 流式观测 + 事故接入）、P4-M4
  （Fastbot/heuristic 长跑 A/B + R4 按需 ScenarioDevice DSL）按 Issue #72 评审顺序后续实施。
- 默认黑名单仅针对 MLY-LX2 profile 的纯状态展示节点；其他机型/自定义 profile 可按需覆盖或清空 ignore.* 键。
- 原始日志/运行产物仍在 `logs/`（gitignored）或设备 `/data/local/tmp/ControlMonkey`；Fastbot 工件仍仅本地 `FASTBOT_LOCAL_DIR`，未入库。
