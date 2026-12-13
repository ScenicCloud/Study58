# 58做题家

按青岛五十八中的作息安排自习。课表决定何时专注、何时休息，大学课程优先。也可以约同学加入同一间线上自习室，在 Mac 和 Windows 上互相查看学习状态。

## 下载 2.4.0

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

升级前先通过菜单栏或系统托盘退出旧版。Mac 版采用本地临时签名，未经 Apple 公证。Windows v2.3.0 已由项目维护者在 Windows 真机上实测，安装包未签名。系统可能提示无法验证开发者，请核对下载来源和校验值。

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
