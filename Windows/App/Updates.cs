namespace Study58;

partial class MainWindow
{
    static readonly Version Installed = Version.Parse(typeof(MainWindow).Assembly.GetName().Version!.ToString(3));
    static readonly bool Portable = !string.Equals(Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory),
        Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Programs", "Study58"), StringComparison.OrdinalIgnoreCase);
    static string UpdateRoot => Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Study58", "Updates");
    DateTime nextCheck;
    ReleaseFile? available;
    bool checkingRelease, installing;
    CancellationTokenSource? downloading;
    string updateStatus = "更新来自 GitHub 正式发布页";
    Button? updateBadge;
    void UpdateButtons()
    {
        if (closing) return;
        if (updateBadge != null)
        {
            updateBadge.Visibility = available == null ? Visibility.Collapsed : Visibility.Visible;
            updateBadge.Content = "新版 " + available?.Version;
        }
        if (page == 5) Render();
    }

    async Task CheckRelease()
    {
        if (checkingRelease || downloading != null || closing) return;
        checkingRelease = true;
        nextCheck = DateTime.UtcNow.AddHours(24);
        updateStatus = "正在检查更新…";
        UpdateButtons();
        try
        {
            available = await ReleaseFile.Check(Installed, Portable);
            updateStatus = available == null ? $"已是最新版本  ·  {DateTime.Now:MM-dd HH:mm}" : $"发现新版本 {available.Version}  ·  {available.Size / 1048576.0:F1} MB";
        }
        catch (Exception e)
        {
            nextCheck = DateTime.UtcNow.AddHours(1);
            updateStatus = e is InvalidDataException ? e.Message : "检查失败，请稍后重试或查看 GitHub 发布页。";
        }
        finally { checkingRelease = false; UpdateButtons(); }
    }
    void UpdatesCard()
    {
        var actions = Row();
        if (installing) actions.Children.Add(Txt("准备重启…"));
        else if (downloading != null) actions.Children.Add(Btn("取消下载", () => downloading?.Cancel()));
        else if (!checkingRelease)
        {
            if (available != null) actions.Children.Add(Btn("下载并更新", () => _ = InstallRelease(), true));
            actions.Children.Add(Btn("检查更新", () => _ = CheckRelease()));
        }
        actions.Children.Add(Btn("版本说明", () => Process.Start(new ProcessStartInfo(available?.Page ?? ReleaseFile.Repository + "/releases/latest") { UseShellExecute = true })));
        Add(Box(Stack(Txt($"软件更新   ·   {Installed}   /   Windows x64 {(Portable ? "免安装版" : "安装版")}", 17, true),
            Live(() => updateStatus, 14, available == null ? muted : blue),
            Toggle("启动时及每 24 小时自动检查", s.AutomaticUpdates, on => { s.AutomaticUpdates = on; if (on) nextCheck = DateTime.MinValue; }),
            actions)));
    }

    async Task InstallRelease()
    {
        if (available is not { } release || downloading != null || checkingRelease) return;
        if (!Confirm($"下载 {release.Version} 并退出当前版本？学习记录和设置会保留。" + (Portable ? "更新后自动重启。" : "请按安装向导完成升级。"))) return;
        var work = Path.Combine(UpdateRoot, Guid.NewGuid().ToString("N"));
        using var stop = new CancellationTokenSource();
        downloading = stop; updateStatus = "正在下载更新…"; UpdateButtons();
        bool handedOff = false;
        try
        {
            Directory.CreateDirectory(work);
            string package = Path.Combine(work, release.Name);
            await release.Download(package, new Progress<int>(n => { if (downloading == stop) updateStatus = $"正在下载并校验  ·  {n}%"; }), stop.Token);
            stop.Token.ThrowIfCancellationRequested();
            if (closing) return;
            if (Portable)
            {
                string content = Path.Combine(work, "content");
                await Task.Run(() => PortableUpdate.Extract(package, content));
                if (closing) return;
                stop.Token.ThrowIfCancellationRequested();
                var info = FileVersionInfo.GetVersionInfo(Path.Combine(content, "Study58.exe"));
                if (new Version(info.FileMajorPart, info.FileMinorPart, info.FileBuildPart) != release.Version)
                    throw new InvalidDataException("程序版本与发布标签不一致");
                installing = true; updateStatus = "正在启动免安装版更新程序…"; UpdateButtons();
                string token = Path.GetFileName(work);
                using var ready = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\Study58Ready" + token);
                var start = new ProcessStartInfo(Path.Combine(content, "Study58.exe")) { WorkingDirectory = work, UseShellExecute = false };
                start.ArgumentList.Add("--finish-portable");
                start.ArgumentList.Add(Environment.ProcessId.ToString());
                using var helper = Process.Start(start) ?? throw new IOException();
                if (!await Task.Run(() => ready.WaitOne(TimeSpan.FromSeconds(15)))) throw new IOException();
            }
            else
            {
                var info = FileVersionInfo.GetVersionInfo(package);
                if (new Version(info.FileMajorPart, info.FileMinorPart, info.FileBuildPart) != release.Version)
                    throw new InvalidDataException("安装程序版本与发布标签不一致");
                using var setup = Process.Start(new ProcessStartInfo(package, "/STUDY58UPDATE") { UseShellExecute = false, WorkingDirectory = work }) ?? throw new IOException();
            }
            handedOff = true;
            Quit();
        }
        catch (Exception ex)
        {
            updateStatus = ex is InvalidDataException ? ex.Message : stop.IsCancellationRequested ? "已取消下载" : "更新失败，当前版本保留。请重试或从版本说明页下载。";
        }
        finally
        {
            if (!handedOff) try { Directory.Delete(work, true); } catch { }
            installing = false; downloading = null; UpdateButtons();
        }
    }

    // Executed by the verified new portable client before acquiring the normal single-instance lock.
    internal static void FinishPortable(int pid)
    {
        var source = new DirectoryInfo(Path.TrimEndingDirectorySeparator(AppContext.BaseDirectory));
        var work = source.Parent!;
        if (source.Name != "content" || !Guid.TryParseExact(work.Name, "N", out _) ||
            !string.Equals(work.Parent?.FullName, UpdateRoot, StringComparison.OrdinalIgnoreCase)) return;
        using var ready = EventWaitHandle.OpenExisting(@"Local\Study58Ready" + work.Name);
        using var parent = Process.GetProcessById(pid);
        var exe = parent.MainModule!.FileName;
        var target = Path.GetDirectoryName(exe)!;
        if (!string.Equals(Path.GetFileName(exe), "Study58.exe", StringComparison.OrdinalIgnoreCase)
            || !File.Exists(Path.Combine(target, "Study58.dll")) || File.Exists(Path.Combine(target, "Uninstall.exe"))
            || source.FullName.StartsWith(target + Path.DirectorySeparatorChar, StringComparison.OrdinalIgnoreCase)) return;
        ready.Set();
        if (!parent.WaitForExit(30000)) return;
        string backup = Path.Combine(work.FullName, "backup");
        try
        {
            PortableUpdate.Replace(source.FullName, target, backup, () =>
            {
                using var app = Process.Start(new ProcessStartInfo(exe) { WorkingDirectory = target, UseShellExecute = false }) ?? throw new IOException();
            });
            try { Directory.Delete(backup, true); } catch { }
        }
        catch { MessageBox.Show("免安装版更新未完成。请检查写入权限和剩余空间。备份路径为 " + backup, "58做题家"); }
    }

    static void CleanDownloads()
    {
        try
        {
            foreach (var folder in new DirectoryInfo(UpdateRoot).GetDirectories())
                if (Guid.TryParseExact(folder.Name, "N", out _) && folder.LastWriteTimeUtc < DateTime.UtcNow.AddDays(-1)
                   && !folder.Attributes.HasFlag(FileAttributes.ReparsePoint) && !Directory.Exists(Path.Combine(folder.FullName, "backup")))
                    folder.Delete(true);
        }
        catch { }
    }
}
