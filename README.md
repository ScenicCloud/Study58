# 58做题家

按青岛五十八中的作息安排自习。课表决定何时专注、何时休息，大学课程优先。也可以约同学加入同一间线上自习室，在 Mac 和 Windows 上互相查看学习状态。

## 下载 2.4.0

| 设备 | 下载 | 安装方法 |
| --- | --- | --- |
| Mac · Apple Silicon · macOS 14 及以上 | [macOS 压缩包](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-macOS-arm64.zip) | 解压，将「58做题家」拖入「应用程序」 |
| Windows 11 · x64 | [Windows 安装程序](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-Windows-x64-Setup.exe) | 运行安装向导，已包含 .NET 运行库 |
| Windows 11 · x64 | [Windows 免安装版](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/Study58-2.4.0-Windows-x64-Portable.zip) | 完整解压后运行 Study58 文件夹内的 Study58.exe |

[版本说明与所有文件](https://github.com/ScenicCloud/Study58/releases/latest) · [SHA-256 校验值](https://github.com/ScenicCloud/Study58/releases/download/v2.4.0/SHA256SUMS.txt)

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
