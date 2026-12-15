# 平台命令与认证（Transsion / Tinno / Moto）

工作根：`python-tools/stability_Jira-Automation/`。  
权威细则：各目录 `readme.txt`（Moto 另见 `Motorola_edart_JIRA_使用说明.md`）。

三套**同等支持**；选对目录后只使用该套脚本与配置。

---

## 1. Transsion — `Transsion_Jira_Tool_20260323`

| 项 | 值 |
|----|-----|
| 认证 | `tools/.env` 或 `JIRA_USERNAME` / `JIRA_PASSWORD`（勿打印） |
| Python | 本地 Python；`pip install -r requirements.txt` |
| 一阶段 | `generate_transsion_jira_upload_list.py` |
| 二阶段 | `create_transsion_jira_batch_from_excel.py` |
| 测试 | `python -m pytest test\ -q` |

```powershell
cd python-tools/stability_Jira-Automation/Transsion_Jira_Tool_20260323

python generate_transsion_jira_upload_list.py `
  --add-main-excel "D:\path\Result_xxx.xls" `
  --set-test-case "Monkey专项" `
  --assignee-manual

python create_transsion_jira_batch_from_excel.py `
  --add-excel-file ".\result\JIRA_Upload_List_Transsion_xxx.xlsx" `
  --dry-run

python create_transsion_jira_batch_from_excel.py `
  --add-excel-file ".\result\JIRA_Upload_List_Transsion_xxx.xlsx" `
  --add-comments
```

要点：
- `--assignee-auto` 与 `--assignee-manual` 必须且只能选一个。
- Monkey 专项走 `monkey_project`（如 X6728 → `X6728O5AEE`）。
- 无建版本权限时可能模糊匹配 Versions，并写版本备注。
- 支持回归验证模式（`--regression-project` 等，与 Excel 模式互斥）。

---

## 2. Tinno — `Tinno_Jira_Tool_20260520`

| 项 | 值 |
|----|-----|
| 认证 | `.env.local`（P12 + 账号/Cookie）；脚本自动 `load_local_env`（勿打印） |
| Python | **必须** `.\venv38\Scripts\python.exe` |
| 一阶段 | `generate_tinno_jira_upload_list.py` |
| 二阶段 | `create_tinno_jira_batch_from_excel.py` |
| 测试 | `.\venv38\Scripts\python.exe -m unittest discover -s test -p "test_*.py"`（勿用 pytest） |

```powershell
cd python-tools/stability_Jira-Automation/Tinno_Jira_Tool_20260520

.\venv38\Scripts\python.exe generate_tinno_jira_upload_list.py `
  --add-main-excel "D:\path\Result_xxx.xls" `
  --set-test-case "开关机专项"

# 定级未命中且用户同意跳过：追加 --allow-severity-skips

.\venv38\Scripts\python.exe create_tinno_jira_batch_from_excel.py `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx" `
  --dry-run

.\venv38\Scripts\python.exe create_tinno_jira_batch_from_excel.py `
  --add-excel-file ".\result\JIRA_Upload_List_Tinno_xxx.xlsx"

# 纯回归验证（无 Excel；与 --add-excel-file 互斥）
.\venv38\Scripts\python.exe create_tinno_jira_batch_from_excel.py `
  --regression-project "PFDFAA" `
  --current-version "MLD-NX2-16-261204V142" `
  --regression-specialty "MTBF专项" `
  --history-reporter "dai.lv" `
  --dry-run

.\venv38\Scripts\python.exe create_tinno_jira_batch_from_excel.py `
  --regression-project "PFDFAA" `
  --current-version "MLD-NX2-16-261208V150" `
  --regression-specialty "MTBF专项" `
  --history-reporter "dai.lv"
```

要点：
- 定级硬中断：未命中默认 exit 2、不写模板。
- 别名：`JE`↔`Java (JE)`，`NE`↔`Native (NE)`，`Assert`↔JE，`Reboot`/`kernel_crash`↔`Kernel (KE)`（`>0`→S）。
- 真实执行默认追加 PS 评论；`--no-add-comments` 关闭。
- `ANR_HOLD`：dry-run 只预演；真实才写/清本地留存。
- 回归验证：默认需 **2** 个不同 `current-version` 才 `REGRESSION_PASS_CLOSE`；首版多为 `*_PROGRESS`。
- 新项目初始化：`init_tinno_project.py`（可先 `--workspace` 试跑）。

---

## 3. Moto — `Moto_Jira_Tool_20251201`

| 项 | 值 |
|----|-----|
| 认证 | `--set-jira-token`（Personal Access Token，必填；勿打印） |
| Jira | Motorola edart，常见项目 `EKLAMUC` |
| Python | 本地 Python；`pip install -r requirements.txt` |
| 一阶段 | `test_excel_to_jira_upload_list_moto.py` |
| 二阶段 | `test_excel_to_jira_motorola_edart_batch_create.py` |
| 辅助 | `generate_motorola_excel_template.py`、`jira_motorola_edart_batch_update.py`（更新支持 `--dry-run`） |

```powershell
cd python-tools/stability_Jira-Automation/Moto_Jira_Tool_20251201

python test_excel_to_jira_upload_list_moto.py `
  --add-main-excel "D:\path\Result_xxx.xls" `
  --set-test-case Reboot

python test_excel_to_jira_motorola_edart_batch_create.py `
  --add-excel-file ".\JIRA_Upload_List_Moto_xxx.xlsx" `
  --set-jira-token "<TOKEN>" `
  --dry-run

python test_excel_to_jira_motorola_edart_batch_create.py `
  --add-excel-file ".\JIRA_Upload_List_Moto_xxx.xlsx" `
  --set-jira-token "<TOKEN>" `
  --add-comments
```

要点：
- 一阶段也可用 `-add-main-excel`（单破折号别名）。
- `--set-test-case` 默认 `Monkey`；Reboot 等需显式传入。
- dry-run：只校验字段/组件/版本，不创建；未知版本告警并可能回退 `n/a`。
- Severity 会规范化（Block/1 等 → 合法选项，默认回退 Major）。
- 打包 exe 名见 `readme.txt`（`generate_moto_jira_upload_list.exe` / `create_moto_jira_batch_from_excel.exe`）；仓库内开发用上述 `.py`。

---

## 结果文件（三套）

| 产物 | 典型路径 |
|------|----------|
| 上传模板 | `result/JIRA_Upload_List_Transsion_*.xlsx` / `*_Tinno_*` / `JIRA_Upload_List_Moto_*` |
| 批次结果 JSON | `result/*_jira_batch_create_result_*.json`（Moto 以脚本输出为准） |
| 摘要 Excel | `result/*_jira_batch_create_summary_*.xlsx` |
| Tinno 审计 | `result/tinno_jira_batch_create_audit_*.json` |
| Tinno 定级跳过 | `result/tinno_upload_severity_skipped_*.json` |
