# 58做题家 · Windows 2.4.0

### [Windows 11 x64 · 推荐下载 Setup.exe 安装版](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-Windows-x64-Setup.exe)

**第一次安装，点上面的链接就够了。** 下载的文件叫 `Study58-2.4.0-Windows-x64-Setup.exe`。不用解压，也不用另外下载 Portable.zip、Source code 或 .NET。

[Mac 用户点这里下载](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-macOS-arm64.zip) · 适用于 Apple Silicon 芯片、macOS 14 及以上。解压后将「58做题家」拖入「应用程序」。

### Windows 安装步骤

1. 如果已经运行旧版，先在任务栏右下角右击校徽，选择「退出」。第一次安装可跳过这一步。
2. 打开「下载」文件夹，双击刚下载的 **Setup.exe** 文件。如果直接出现安装向导，按提示安装即可。
3. 安装完成后，从桌面或开始菜单打开「58做题家」。

#### 如果出现「Windows 已保护你的电脑」

**第一步**　点击左上方带下划线的 **「更多信息」**，查看应用名称和发行者。

<img src="https://raw.githubusercontent.com/ScenicCloud/Study58/main/docs/smartscreen-more.png" width="500" alt="第一步，在提示文字下方点击更多信息">

**第二步**　核对「应用」一栏是否为 `Study58-2.4.0-Windows-x64-Setup.exe`。本版没有代码签名，图中显示「发行者未知」。请确认文件来自 [ScenicCloud/Study58 的正式发布页](https://github.com/ScenicCloud/Study58/releases/tag/v2.4.0)，并核对[文件校验值](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/SHA256SUMS.txt)。

**确认来源可信、校验一致并愿意继续时**，点击右下方的 **「仍要运行」** 进入安装向导。来源不明、校验不一致或有疑问时，选择「不运行」。如果没有「仍要运行」按钮，请保留系统防护设置，学校或单位电脑可联系管理员。

<img src="https://raw.githubusercontent.com/ScenicCloud/Study58/main/docs/smartscreen-details.png" width="500" alt="第二步，核对应用名称，右下方有仍要运行和不运行两个选项">

<details>
<summary>怎样核对安装包的 SHA-256？</summary>

在安装包所在文件夹的空白处右击，选择「在终端中打开」。在 PowerShell 中运行下面这行命令，它只计算文件校验值。

```powershell
Get-FileHash -Algorithm SHA256 -LiteralPath ".\Study58-2.4.0-Windows-x64-Setup.exe" | Select-Object -ExpandProperty Hash
```

把结果和上方校验文件中 **Setup.exe** 那一行的 64 位字符逐位对照，大小写可以忽略。文件名相同不能证明文件内容一致。

[微软对 SmartScreen 的说明](https://learn.microsoft.com/zh-cn/windows/security/operating-system-security/virus-and-threat-protection/microsoft-defender-smartscreen/)

</details>

<details>
<summary>其他选择 · 仅在明确需要免安装版时展开</summary>

[Windows x64 免安装版 Portable.zip](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-Windows-x64-Portable.zip) 适合希望自己管理程序文件夹的用户。完整解压后，打开 Study58 文件夹，双击 Study58.exe。若误下了这个压缩包，可以直接改用页面上方的 Setup.exe，无需两种都装。

</details>

## 使用说明

- 「偏好设置 → 软件更新」支持自动检查、手动检查和下载更新。安装版自动启动安装向导，免安装版在原目录替换和重启。
- 「偏好设置 → 外观」可在跟随系统、浅色、深色中选择，并预览监督面板。预览不会增加分心次数或放行应用。
- 「今日专注」左上角可切换看自习的老师。空闲时可开启 25 分钟学习、5 分钟休息。
- 「我的课表 → 大学课程」可保存一个 HTTPS 或 WebCal 日历订阅，也可选择本机 ICS 文件。按课程优先级自动排课。初次使用需提供日历来源。
- 「学习报告」点击日期可翻月，使用方向键移动，回车确认，Esc 关闭。蓝点表示有记录，绿点表示已达标。
- 「线上自习室」可创建班级或通过 8 位邀请码加入。双方使用同一 Study58 服务，Mac 和 Windows 可互联。每台设备的匿名身份独立，换设备需要重新加入。
- 「应用限制」按可执行文件路径识别并尝试最小化前台窗口。预设应用未被识别时可手动选择。高权限程序、部分全屏程序可能无法最小化。应用不会终止进程。
- 「今日专注 → 本节任务」可自行设置、编辑和清除任务。空闲时可提前安排下一次学习任务。下课后确认完成情况，结果保存在本机学习报告里，任务内容不会上传。
- 关窗后在托盘继续运行。卸载保留 %LOCALAPPDATA%\Study58 下的数据。联机凭证和日历来源使用 Windows 当前用户的数据保护功能保存。

## 构建与测试

使用 .NET 10 SDK、Python 3 和 NSIS 3 Unicode。将 dotnet、python3 和 makensis 放入 PATH。在本目录运行以下命令。

```sh
dotnet run --project Tests -c Release
python3 package.py
```

打包脚本在上级目录生成安装程序与免安装 ZIP。Windows 上也可用 py -3 package.py。默认测试离线运行。手动追加 -- --live 会连接已配置的云项目，创建两个匿名用户和临时自习室，结束时尝试解散自习室。

监督面板由 App/Supervision.cs 绘制，使用 Mac 端导出的 Data/Supervision 背景图。界面主题位于 App/StudyTheme.xaml，日期、时间、选项和按钮组件位于 App/Widgets.cs。Core 为计时、课程解析和联机逻辑。Data 包含校徽、人像、默认作息及联机客户端公开配置。v2.3.0 已由项目维护者在 Windows 真机上实测。本构建未签名。
