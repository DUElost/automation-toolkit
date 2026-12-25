# Automation Toolkit

自动化测试工具集 — 统一管理各类测试工具和小脚本

## 项目结构

```
automation-toolkit/
├── python-tools/                          # Python 工具集
│   ├── performance_SMT_ResultFiller/      # SMT 性能测试结果填充
│   ├── performance_Top300_ResultFiller/   # Top300 应用启动时间数据填充
│   ├── stability_Jira-Automation/        # Jira 自动化
│   ├── stability_Start-Log-Scan/         # 稳定性日志扫描分析
│   ├── stability_PlayStore-Update-Extract/ # Play 商店更新提取
│   ├── stability_FTPserver-Check/        # FTP 服务器日志检查
│   ├── stability_Memory-Leak-Monitor/    # 内存泄漏监测（system_server/launcher3/systemui/settings）
│   ├── stability_Reboot-Sleep-Reset/     # 重启/睡眠/重置稳定性测试
│   ├── stability_Offline-Flash/          # 同串号 MTK 线下刷机（adb -t）
│   ├── system_MemoryFusion/              # 内存融合工具
│   ├── universal_Automation-Create-Task/  # ITMS 批量创建测试任务
│   ├── universal_Auto-Create-TestReport/ # 自动生成测试报告
│   └── universal_Factory-Reset/          # 通用恢复出厂设置
├── macos-tools/                           # macOS 专属工具
│   └── system_Task-Scheduler/            # launchd 定时任务管理器
├── linux-tools/                           # Linux 专属工具
│   └── system_Task-Scheduler/            # systemd 定时任务管理器
├── windows-scheduler/                     # Windows 定时任务管理器
├── windows-tools/                         # Windows 专属工具
│   └── system_mouse_without_borders/      # MWB 剪切板/传文件定制（基于 PowerToys）
├── android-tools/                         # Android 工具集
│   ├── vendor/                            # apktool / jadx / APK 签名工具
│   ├── apps/                              # APK 源码与构建
│   │   ├── OfflineScriptManager/          # MTBF 离线调度器自编译
│   │   └── PowerCycleManager/             # 开关机 APK 构建
│   ├── stability_MTBF-Test/               # MTBF 离线老化执行包
│   ├── stability_PowerCycle-Test/         # 开关机专项执行包
│   ├── stability_Mssv-Test/               # 展锐 A16 MSSV 执行包
│   └── stability_SecondaryDisplay-Monkey-Test/ # 副屏（Display 2）Monkey / 控件感知引擎
├── java-platforms/                        # Java 平台（规划中）
├── node-scripts/                          # Node.js 脚本（规划中）
└── shared/                                # 共享资源
    └── python-utils/                      # 共享 Python 工具库
```

## 工具索引

### Python 工具

| 工具名称 | 说明 |
|---------|------|
| [performance_SMT_ResultFiller](python-tools/performance_SMT_ResultFiller/) | SMT 性能测试结果自动填充 Excel |
| [performance_Top300_ResultFiller](python-tools/performance_Top300_ResultFiller/) | Top300 应用启动时间数据填充 |
| [stability_Jira-Automation](python-tools/stability_Jira-Automation/) | Jira 自动化工具 |
| [stability_Start-Log-Scan](python-tools/stability_Start-Log-Scan/) | 稳定性日志扫描分析 |
| [stability_PlayStore-Update-Extract](python-tools/stability_PlayStore-Update-Extract/) | Google Play 应用更新提取 |
| [stability_FTPserver-Check](python-tools/stability_FTPserver-Check/) | FTP 日志检查 |
| [stability_Memory-Leak-Monitor](python-tools/stability_Memory-Leak-Monitor/) | Android 主机侧内存泄漏监测：按堆占比 85%/95% 分档在崩溃前抓 hprof，四路目标，只观测不施压 |
| [stability_Reboot-Sleep-Reset](python-tools/stability_Reboot-Sleep-Reset/) | 重启/睡眠/重置测试 |
| [stability_Offline-Flash](python-tools/stability_Offline-Flash/) | 同串号 MTK 线下刷机（`adb -t` + USB 口身份，V5 SP Flash Tool；强制 `finish_oobe.sh` 收尾） |
| [mtk-offline-flash skill](python-tools/stability_Offline-Flash/.cursor/skills/mtk-offline-flash/) | 上述线下刷机战役 SOP（金丝雀 → 放量 → OOBE） |
| [system_MemoryFusion](python-tools/system_MemoryFusion/) | 内存融合工具 |
| [universal_Automation-Create-Task](python-tools/universal_Automation-Create-Task/) | ITMS 批量创建测试任务 |
| [universal_Auto-Create-TestReport](python-tools/universal_Auto-Create-TestReport/) | 自动生成测试报告 |
| [universal_Factory-Reset](python-tools/universal_Factory-Reset/) | 通用恢复出厂设置 |

### macOS 工具

| 工具名称 | 说明 |
|---------|------|
| [system_Task-Scheduler](macos-tools/system_Task-Scheduler/) | launchd 定时任务管理器 |

### Linux 工具

| 工具名称 | 说明 |
|---------|------|
| [system_Task-Scheduler](linux-tools/system_Task-Scheduler/) | systemd 用户定时任务管理器 |

### Windows 工具

| 工具名称 | 说明 |
|---------|------|
| [windows-scheduler](windows-scheduler/) | 任务计划程序定时任务管理器 |
| [system_mouse_without_borders](windows-tools/system_mouse_without_borders/) | Mouse Without Borders 定制：修单向剪切板、传速、1GB 上限 |

### Android 工具

| 工具名称 | 说明 |
|---------|------|
| [apps/OfflineScriptManager](android-tools/apps/OfflineScriptManager/) | MTBF 离线老化 OfflineScriptManager APK 自编译 |
| [stability_MTBF-Test](android-tools/stability_MTBF-Test/) | MTBF 离线老化执行包（APK + XML + 一键 deploy/run） |
| [apps/PowerCycleManager](android-tools/apps/PowerCycleManager/) | 开关机测试 APK 构建 |
| [stability_PowerCycle-Test](android-tools/stability_PowerCycle-Test/) | 开关机专项执行包 |
| [stability_Mssv-Test](android-tools/stability_Mssv-Test/) | 展锐 A16 MSSV 执行包（Memory / Sleep Reboot / DFS） |
| [stability_SecondaryDisplay-Monkey-Test](android-tools/stability_SecondaryDisplay-Monkey-Test/) | 副屏（Display 2）专用 Monkey 与控件感知引擎（只投副屏、控件树识别、页面/元素覆盖统计） |

## 快速开始

### macOS 定时任务

```bash
# 添加到 PATH
export PATH="$PATH:/path/to/automation-toolkit/macos-tools/system_Task-Scheduler"

# 安装依赖
brew install terminal-notifier

# 创建任务
taskmgr add mytask
```

### Linux 定时任务

```bash
export PATH="$PATH:/path/to/automation-toolkit/linux-tools/system_Task-Scheduler"

# 可选：桌面通知
sudo apt install libnotify-bin   # Debian/Ubuntu

taskmgr add mytask
taskmgr list
taskmgr start mytask
```

### Windows 定时任务

```powershell
cd D:\Tinno_auto\automation-toolkit

# 交互式创建（与 macOS 相同用法）
taskmgr add mytask
taskmgr list
taskmgr start mytask
```

### Windows Python 工具

```powershell
cd python-tools\performance_SMT_ResultFiller
pip install -r requirements.txt
python main.py
```

### Linux/Mac

```bash
cd python-tools/performance_SMT_ResultFiller
pip install -r requirements.txt
python main.py
```

## 环境要求

- **Python**: 3.8+
- **macOS 工具**: terminal-notifier (`brew install terminal-notifier`)

## 版本

v0.2.0 | 更新时间：2026-05-25

## 许可证

Internal Use - Tinno Auto
