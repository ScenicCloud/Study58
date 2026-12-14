# 58做题家

按青岛五十八中的作息安排自习。课表决定何时专注、何时休息，大学课程优先。也可以约同学加入同一间线上自习室，在 Mac 和 Windows 上互相查看学习状态。

## 下载 2.5.0

**Windows 11 x64 · [下载安装程序（推荐）](https://github.com/ScenicCloud/Study58/releases/download/v2.5.0/Study58-2.5.0-Windows-x64-Setup.exe)**

运行 `Study58-2.5.0-Windows-x64-Setup.exe`，按向导完成安装。安装包已包含 .NET 运行库。

**macOS 14 及以上 · [下载 Apple Silicon 版](https://github.com/ScenicCloud/Study58/releases/download/v2.5.0/Study58-2.5.0-macOS-arm64.zip)**

解压后将「58做题家」拖入「应用程序」文件夹。

<details>
<summary>Windows 免安装版（ZIP）</summary>

[下载 Portable.zip](https://github.com/ScenicCloud/Study58/releases/download/v2.5.0/Study58-2.5.0-Windows-x64-Portable.zip)。完整解压后运行 `Study58/Study58.exe`。

</details>

<details>
<summary>Windows SmartScreen 提示与文件校验（图示）</summary>

下图以 v2.4.0 为例。Windows 安装包尚未签名。若出现「Windows 已保护你的电脑」，选择「更多信息」可查看文件名和发行者。

| SmartScreen 提示 | 应用与发行者信息 |
| --- | --- |
| ![更多信息](https://raw.githubusercontent.com/ScenicCloud/Study58/main/docs/smartscreen-more.png) | ![应用名称和发行者](https://raw.githubusercontent.com/ScenicCloud/Study58/main/docs/smartscreen-details.png) |

请确认安装包来自[项目发布页](https://github.com/ScenicCloud/Study58/releases/tag/v2.5.0)，并将以下 PowerShell 命令的输出与 [SHA256SUMS.txt](https://github.com/ScenicCloud/Study58/releases/download/v2.5.0/SHA256SUMS.txt) 中对应的校验值比对。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath ".\Study58-2.5.0-Windows-x64-Setup.exe" | Select-Object -ExpandProperty Hash
```

确认来源可信且校验一致后，可选择「仍要运行」继续安装。来源不明或校验不符时请选择「不运行」。

</details>

手动升级前请从菜单栏或系统托盘退出旧版。Mac 版采用临时签名，未经 Apple 公证。Windows v2.3.0 已由项目维护者在真机上实测。

## 上课签到

课表自习和大学课程开始后，在「今日专注」点击「签到落座」。也可通过线上自习室、Mac 菜单栏或 Windows 托盘面板签到。专注计时和应用限制按原课表执行，不受签到影响。

| 签到时间 | 考勤结果 |
| --- | --- |
| 上课未满 5 分钟 | 准时 |
| 上课满 5 分钟至下课前 | 迟到，未签到时弹出老师监督面板，可直接签到 |
| 下课仍未签到 | 旷课 |

不足 10 分钟的课段以中点为迟到线。请假、跳过的课段和手动开启的自习不计考勤。仅记录应用运行时进入过的课段，重启后保留本节签到状态。

「学习报告」按日期列出考勤结果、签到时间及签到时可用的座位号。离线也可签到。开启联机共享后，签到前显示「暂离」，落座后正常显示学习状态。考勤明细仅保存在本机。

<img src="docs/attendance.png" width="492" alt="迟到提醒，可选择签到落座或稍后签到">

## 软件更新

**v2.3.0 及更早版本需手动安装一次新版。** 从 v2.4.0 起，启动时和每 24 小时自动检查 GitHub 正式发布版。在「偏好设置 → 软件更新」里可以手动检查、关闭自动检查、查看版本说明或确认更新。未确认时不会下载、安装或重启。

下载后会核对文件大小、SHA-256 和版本。Mac 和 Windows 免安装版可替换后重启，Windows 安装版按向导完成升级。v2.4.0 的 Windows 更新逻辑已进行跨平台测试，尚未单独验证 Windows 真机升级流程。

[维护者发布指南](docs/releases.md)

## 开始学习

1. 打开「我的课表」。默认工作日执行，周末自由安排。Mac 可授权读取系统日历，Windows 可导入 ICS 文件或订阅课程日历。
2. 在「应用限制」选择需要限制的应用。专注时会尝试隐藏或最小化它们。临时放行需等待 30 秒后确认，只对一个应用生效，最长 5 分钟，下课自动结束。
3. 在「今日专注」选择看自习的老师。空闲时可开启 25 分钟自习与 5 分钟休息。Windows 支持自定本节任务，在「偏好设置」可选择浅色、深色或跟随系统。
4. 在「线上自习室」创建班级，把 8 位邀请码私下交给同学。其他同学选择「加入自习室」，输入昵称和邀请码即可。请勿在公开 Issue 中发布邀请码。

### 监督面板

<img src="docs/supervision.png" width="492" alt="Mac 版监督面板示例，含老师人像、下课倒计时、返回学习与临时放行按钮">

面板含措辞较强的警示语。应用限制属于自律提醒，用户可随时退出，某些全屏或高权限窗口可能无法拦截。

## 数据和联机

课表、专注记录和任务保存在本机。线上自习室为可选功能，加入后同学可看到昵称、学习状态、剩余时间和今日专注时长。课程标题、任务内容和应用拦截记录不会发给同学。可暂停共享。匿名身份保存在本机，换设备需重新加入。联机服务不可用时仍可使用本地计时。

## 源码和构建

- [Mac 客户端](SchoolBell) 使用 SwiftUI 和 AppKit。在 Apple Silicon Mac 上安装 Xcode 命令行工具和 Python 3，在仓库根目录执行 `./SchoolBell/build.command`。产物为根目录下的「58做题家.app」。执行 `./SchoolBell/Tests/验证应用拦截.command` 可用独立测试窗口验证拦截行为。
- [Windows 客户端](Windows/README.md) 使用 WPF 和 .NET 10。执行 `dotnet run --project Windows/Tests -c Release` 运行离线测试，执行 `python3 Windows/package.py` 生成安装程序和免安装包。打包需要 NSIS 3。
- 两个客户端的 RoomConfig.json 包含联机服务地址和 Supabase 客户端发布密钥。请勿将管理密钥、个人令牌或数据库密码写入客户端。仓库只包含客户端。

本项目为个人学习工具，与学校无官方隶属关系。校徽和照片仅用于界面展示，素材及肖像相关权利归各自权利人。
