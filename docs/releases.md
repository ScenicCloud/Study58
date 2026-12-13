# 如何发布可在应用内安装的新版本

从 v2.4.0 开始，客户端默认在启动时及运行期间每 24 小时查询一次 [最新正式版](https://github.com/ScenicCloud/Study58/releases/latest)。如检查失败，自动检查开启时一小时后再试。用户也可以在「偏好设置 → 软件更新」中手动检查或关闭自动检查。检查仅访问公开的 GitHub Release，不需要 GitHub 账号或个人令牌。

## 发布步骤

以发布 v2.5.0 为例。在 Apple Silicon Mac 的干净仓库副本中准备 Xcode 命令行工具、Python 3、.NET 10 SDK、NSIS 3 和 GitHub CLI。请先退出构建目录中的旧应用。

1. 在 `SchoolBell/Info.plist` 中将 `CFBundleShortVersionString` 改为 `2.5.0`，递增 `CFBundleVersion`。将 `Windows/App/Study58.csproj` 中的 `Version` 也改为 `2.5.0`。
2. 在仓库根目录执行以下命令。Windows 安装程序的版本信息和文件名会从项目文件读取。

```sh
./SchoolBell/build.command
dotnet run --project Windows/Tests -c Release
python3 Windows/package.py
python3 scripts/prepare_release.py
```

3. 检查两个平台的安装、重启、版本号和记录保留情况，提交源码，并把对应提交推到 GitHub。使用三段数字标签，例如 `v2.5.0`。在 GitHub Releases 新建草稿，选中对应提交，上传 `dist/v2.5.0` 内的四个文件并填写说明。

| 附件 | 用途 |
| --- | --- |
| Study58-2.5.0-macOS-arm64.zip | Apple Silicon Mac |
| Study58-2.5.0-Windows-x64-Setup.exe | Windows 安装版 |
| Study58-2.5.0-Windows-x64-Portable.zip | Windows 免安装版 |
| SHA256SUMS.txt | 供手动下载时核对 |

4. 确认上传完整后发布为 **Latest** 正式版，勿勾选预发布。也可以在仓库中使用 GitHub CLI 创建草稿，审核后发布。

```sh
gh release create v2.5.0 --target "$(git rev-parse HEAD)" --draft --title '58做题家 2.5.0' --generate-notes dist/v2.5.0/*
gh release edit v2.5.0 --draft=false --latest
```

5. 用上一版客户端手动检查，确认各自匹配的更新包和安装流程。请勿覆盖同一标签的历史附件。修复问题时递增版本号重新发布。

## 更新规则

客户端按数字逐段比较版本号，跳过相同或更低版本、草稿和预发布。只推送源码或创建标签不会产生可安装的更新。客户端仅下载固定仓库中与系统和安装方式匹配的附件，不使用 GitHub 自动生成的源码压缩包。缺少附件时可在软件中打开发布页。

用户确认后下载。客户端对照 GitHub API 返回的附件大小和 SHA-256 摘要，检查包内版本。缺少摘要或校验不一致时停止安装。该校验依赖 GitHub 账号和仓库的可信性，未提供独立的开发者身份认证，请保护发布权限。

- Mac 额外检查应用标识和本地签名，替换成功后重新打开。只读目录或权限不足时请手动安装。
- Windows 安装版打开安装向导。免安装版等待旧进程退出再替换文件，写入失败时尝试恢复。请把免安装版放在单独的可写文件夹内。
- v2.3.0 及更早版本需要先手动安装一次带更新器的版本。

## 更新器回归测试

```sh
# 使用 zsh，在仓库根目录执行
src=(SchoolBell/Sources/*.swift)
xcrun swiftc -parse-as-library ${src:#SchoolBell/Sources/Application.swift} SchoolBell/Tests/UpdateChecks.swift -o /tmp/Study58UpdateChecks
/tmp/Study58UpdateChecks --live --archive dist/v2.5.0/Study58-2.5.0-macOS-arm64.zip 2.5.0
dotnet run --project Windows/Tests -c Release -- --check-release
```

这些检查会下载 GitHub 当前正式版，验证文件及临时目录中的替换逻辑，不会安装到用户目录。
