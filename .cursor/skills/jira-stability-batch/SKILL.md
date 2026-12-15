---
name: jira-stability-batch
description: >-
  Run stability Jira two-stage batch filing for all three vendors — Transsion,
  Tinno, and Moto (edart/EKLAMUC): Result_*.xls → upload template → dry-run →
  real create/regression. Also covers Tinno/Transsion pure regression-verify
  close (no Excel): MTBF/MonkeyAEE PASS remark + multi-version CLOSE. Use when
  the user asks for Jira 提单, dry-run, 真实建单/真实执行, 第一/二阶段,
  MonkeyAEE/开关机/Reboot/MTBF Result Excel, 无复现关单, 回归PASS,
  Transsion/Tinno/Moto/edart/EKLAMUC Jira batch, or regression PASS.
---

# Stability Jira 两阶段提单（Transsion / Tinno / Moto）

三套工具**全部覆盖**，流程同构、目录独立、互不 import。按源表选对工具目录后执行。

## 权威文档（勿双源镜像）

| 内容 | 入口 |
|------|------|
| 三套总览 | `python-tools/stability_Jira-Automation/CLAUDE.md` |
| Transsion 细则 | `.../Transsion_Jira_Tool_20260323/readme.txt` |
| Tinno 细则 | `.../Tinno_Jira_Tool_20260520/readme.txt` |
| Moto 细则 | `.../Moto_Jira_Tool_20251201/readme.txt` + `Motorola_edart_JIRA_使用说明.md` |
| 契约 | 根 `AGENTS.md` |

命令与认证见 [platforms.md](platforms.md)（三套并列）。

## 硬规则

1. **三套互不混用**：只改/只跑对应子目录；禁止跨目录 import。
2. **写操作必先 dry-run**：真实建单、labels 补打、回归写备注前先 `--dry-run`；真实执行前**再重跑一次** dry-run。
3. **不泄露凭据**：不打印 Cookie / P12 / `.env.local` / Token / 日志密码；只确认是否已配置。
4. **用户未明确说真实执行时，只做 dry-run**。

## 平台选择（必须先判定）

用 `Version` / 路径 / 用户明示，对照各工具 `config/affect_project_mapping.json`（Moto 以项目/文档约定为准）：

| 线索 | 工具目录 |
|------|----------|
| `X6728` / `X6851` / `X6852` / `X1103` / `X1102D` 等 | `Transsion_Jira_Tool_20260323` |
| `P532AA` / `MLD-NX*` / `MLD-LX*` / `V552AA` / `VFFCA` / `PFDCAA` 等 | `Tinno_Jira_Tool_20260520` |
| Moto / edart / `EKLAMUC` / 用户指定 Moto | `Moto_Jira_Tool_20251201` |

不确定：读 mapping / 文档 key 后问用户。禁止猜错平台后硬跑。

Monkey 专项：Transsion/Tinno 若 mapping 有 `monkey_project` 且专项为 Monkey，`Project` 走 monkey 库。

## 专项推断（无 `TestCase` 列时）

| 线索 | Transsion / Tinno | Moto |
|------|-------------------|------|
| `MonkeyAEE` / Monkey | `Monkey专项`（或 `0`） | 默认 `Monkey`（脚本默认值） |
| `PowerCycle` / 开关机 | `开关机专项`（或 `3`） | 按用户/表约定 |
| `Reboot` | 对应专项名 | `--set-test-case Reboot` 常见 |
| `MTBF` | `MTBF专项` | 按用户/表约定 |
| 有 `TestCase` 列 | 优先用列值 | 优先用列值 |

## 纯回归验证关单（无 Result Excel）

用户说「确认无复现 / 备注并关单 / 用 MTBF（或某专项）回归 PASS」且**不给新 Result 表**时：走 `--regression-project` 模式（与 Excel 模式互斥），不要硬套一阶段生成模板。

```
- [ ] 1. 确认平台 + 项目 Key + 专项（如 MTBF专项）+ history-reporter
- [ ] 2. 选 ≥2 个晚于 fix/build 的 current-version（同板前缀，如 NX2）
- [ ] 3. 版本 A：dry-run → 期望 REGRESSION_PASS_PROGRESS（无命中复现）
- [ ] 4. 用户已授权真实执行 → 版本 A 真实执行（写 PASS 备注、pass_count+1）
- [ ] 5. 版本 B：重跑 dry-run → 期望 REGRESSION_PASS_CLOSE
- [ ] 6. 版本 B 真实执行关单 → 汇报 verified_versions / 本地状态
```

要点：
- Tinno 默认 `required_regression_pass_versions=2`：首版只有 `*_PROGRESS`，**不能**指望单版本直接 CLOSE。
- dry-run 不累计 PASS；真实执行才写备注/计数/关单。
- 若 dry-run 是 `REGRESSION_PASS_SKIP`（版本早于 fix、已验证过、前缀不匹配等）：换版本或查 reason，禁止强关。
- 同根因兄弟单若已在 Excel 批次里 CLOSE，不代表本单已计数；本单仍按专项过滤独立走 PASS。

## 标准流程（三套共用）

```
- [ ] 1. 确认平台（Transsion | Tinno | Moto）+ 专项
- [ ] 2. 检查源表：列名、行数、Version、TestCase
- [ ] 3. 第一阶段：生成 JIRA_Upload_List_*.xlsx
- [ ] 4. 核对模板：行数、Project、跳过原因
- [ ] 5. 第二阶段：--dry-run
- [ ] 6. 汇报决策统计 / 校验结果
- [ ] 7. 用户明确真实执行 → 重跑 dry-run → 真实执行
- [ ] 8. 汇报 issue key 与结果文件路径
```

### 第一阶段要点

| 平台 | 关键约束 |
|------|----------|
| Transsion | 必须且只能 `--assignee-auto` 或 `--assignee-manual` |
| Tinno | 定级未命中默认硬中断 exit 2；`--allow-severity-skips` 需用户同意。`Reboot`/`kernel_crash`≡`Kernel (KE)`→S |
| Moto | 脚本名 `test_excel_to_jira_upload_list_moto.py`；`--set-test-case` 默认 `Monkey` |

### 第二阶段 / 真实执行要点

| 平台 | dry-run | 真实执行常见附加 |
|------|---------|------------------|
| Transsion | `--dry-run`（含回归预演） | `--add-comments` |
| Tinno | `--dry-run`（含回归/ANR_HOLD 预演） | 默认追加 PS 评论（`--no-add-comments` 关闭） |
| Moto | `--dry-run`（校验不建单） | `--add-comments`；Token 必填 |

## 决策含义

| action | 平台 | 含义 |
|--------|------|------|
| `CREATE_NEW` | 共有概念 | 新建 |
| `OPEN_LIKE_UPDATE` | Transsion / Tinno | 命中未关闭历史单 → 更新 |
| `REGRESSION_PASS_PROGRESS` | Transsion / Tinno | 未复现，记一版 PASS（未达关单阈值） |
| `REGRESSION_PASS_CLOSE` | Transsion / Tinno | 未复现且达标 → PASS 备注并关单 |
| `REGRESSION_PASS_SKIP` | Transsion / Tinno | 版本/已验证等原因跳过，不写备注 |
| `ANR_HOLD` | Tinno | ANR 未达本地阈值 → 不建单 |
| 字段/版本校验失败 | Moto 等 | dry-run 暴露；未知版本可能回退 `n/a` |

dry-run **不改** Jira，不累计 PASS/ANR 留存。

## 输出给用户

平台名 + 项目库 → 阶段行数 → 决策/校验统计 → issue keys → 结果路径。  
不粘贴凭据或完整 Description。
