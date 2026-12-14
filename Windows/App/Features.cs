using Microsoft.Win32;
namespace Study58;

partial class MainWindow
{
    void PickPass()
    {
        var w = Dialog("临时放行", 390, 335);
        var list = Stack(Txt("选择应用，等待 30 秒后确认", 16, true));
        foreach (var path in s.Blocked) list.Children.Add(Btn(Path.GetFileNameWithoutExtension(path), () => { w.Close(); Warn(path, IntPtr.Zero); }));
        w.Content = new ScrollViewer { Content = Box(list) }; w.ShowDialog();
    }
    bool scanned;
    string filter = "";
    void Apps()
    {
        var query = Field(filter, 220, "应用名称或路径"); query.ToolTip = "搜索应用名称或路径";
        var list = Stack();
        Add(Box(Stack(Txt("上课和看自习时，自动最小化勾选的应用。", 16, true), Txt("放行前需等待 30 秒，每次最多 5 分钟。下课自动解除限制。", 13, false, muted),
         Row(Txt("搜索"), query, Btn("＋ 选择应用", () =>
         {
             var d = new OpenFileDialog { Filter = "Windows 应用|*.exe" };
             if (d.ShowDialog() != true) return;
             if (!AllowedTarget(d.FileName)) { Notice("系统程序和本应用不能加入限制名单。"); return; }
             if (!s.Known.Contains(d.FileName, StringComparer.OrdinalIgnoreCase)) s.Known.Add(d.FileName);
             if (!s.Blocked.Contains(d.FileName, StringComparer.OrdinalIgnoreCase)) s.Blocked.Add(d.FileName);
             filter = ""; Changed();
         }, true), Btn("重新扫描", () => { scanned = false; Render(); })))));
        Add(list);
        void Results()
        {
            list.Children.Clear();
            foreach (var path in s.Blocked.Concat(s.Known).Distinct(StringComparer.OrdinalIgnoreCase).Where(p => p.Contains(filter, StringComparison.OrdinalIgnoreCase)))
            {
                bool blocked = s.Blocked.Contains(path, StringComparer.OrdinalIgnoreCase);
                var ck = Toggle("限制", blocked, b =>
                {
                    s.Blocked.RemoveAll(a => string.Equals(a, path, StringComparison.OrdinalIgnoreCase)); if (b) s.Blocked.Add(path);
                    if (!s.Known.Contains(path)) s.Known.Add(path);
                    if (!b && s.Pass?.Path == path) s.Pass = null;
                    if (!b && warningPath == path) Dismiss();
                });
                var name = Stack(Txt(Path.GetFileNameWithoutExtension(path), 15, true), Txt(path, 11, false, muted));
                var row = new DockPanel();
                try
                {
                    using var icon = System.Drawing.Icon.ExtractAssociatedIcon(path);
                    if (icon != null) { var image = new Image { Width = 30, Height = 30, Margin = new(6), Source = System.Windows.Interop.Imaging.CreateBitmapSourceFromHIcon(icon.Handle, Int32Rect.Empty, BitmapSizeOptions.FromEmptyOptions()) }; image.Source.Freeze(); row.Children.Add(image); }
                }
                catch { }
                row.Children.Add(Pair(name, ck)); list.Children.Add(Box(row, 8));
            }
            if (list.Children.Count == 0) list.Children.Add(Txt("还没有匹配项，请选择 .exe 文件添加。", 14, false, muted));
        }
        query.TextChanged += (_, _) => { filter = query.Text; Results(); }; Results();
        if (!scanned) { scanned = true; _ = ScanApps(); }
    }
    async Task ScanApps()
    {
        try
        {
            var paths = await Task.Run(() =>
            {
                var found = new HashSet<string>(StringComparer.OrdinalIgnoreCase);
                var type = Type.GetTypeFromProgID("WScript.Shell");
                if (type == null) return found;
                dynamic shell = Activator.CreateInstance(type)!;
                foreach (var root in new[] { Environment.SpecialFolder.Programs, Environment.SpecialFolder.CommonPrograms })
                {
                    foreach (var file in Directory.EnumerateFiles(Environment.GetFolderPath(root), "*.lnk", new EnumerationOptions { RecurseSubdirectories = true, IgnoreInaccessible = true }))
                    {
                        try
                        {
                            string path = shell.CreateShortcut(file).TargetPath;
                            if (path.EndsWith(".exe", StringComparison.OrdinalIgnoreCase) && AllowedTarget(path) && File.Exists(path) && !Path.GetFileName(path).StartsWith("unins", StringComparison.OrdinalIgnoreCase)) found.Add(path);
                        }
                        catch { }
                    }
                }
                return found;
            });
            if (closing) return;
            s.Known = s.Known.Concat(paths).Distinct(StringComparer.OrdinalIgnoreCase).OrderBy(Path.GetFileName).ToList(); Save(); if (page == 3) Render();
        }
        catch { Notice("未能读取开始菜单，可手动添加程序。"); }
    }
    DateTime reportDate = DateTime.Today;
    void Report()
    {
        var date = reportDate; var rec = s.History.GetValueOrDefault(Clock.Key(date)) ?? new Stats();
        var picker = ReportPicker(date);
        int streak = 0;
        foreach (var pair in s.History.Where(p => p.Value.Planned > 0 && string.CompareOrdinal(p.Key, Clock.Key(date)) <= 0).OrderByDescending(p => p.Key))
        {
            if (pair.Value.Percent >= 80) streak++; else if (pair.Key != clock.Day) break;
        }
        Add(Pair(Row(picker, Btn("今天", () => { reportDate = DateTime.Today; Render(); })), Txt("连续达标 " + streak + " 天    ·    目标 80%", 14, true, green)));
        Add(Columns(4, Stat("实际专注", () => Clock.Duration(rec.Seconds)), Stat("计划学习", () => Clock.Duration(rec.Planned)), Stat("完成率", () => rec.Planned == 0 ? "—" : rec.Percent + "%"), Stat("完整上课", () => rec.Complete + " 节")));
        var trend = Stack(Txt("最近七天  ·  专注分钟", 16, true)); var bars = Columns(7);
        var week = Enumerable.Range(-6, 7).Select(n => date.AddDays(n)).ToArray();
        int Value(DateTime d) => s.History.GetValueOrDefault(Clock.Key(d))?.Seconds ?? 0;
        double max = week.Max(d => Math.Max(1, Value(d)));
        foreach (var d in week)
        {
            var h = Value(d) / max * 84; var band = new Grid { Height = 86 };
            band.Children.Add(new Border { Height = Math.Max(2, h), Width = 32, Background = d == date ? blue : green, CornerRadius = new(5), VerticalAlignment = VerticalAlignment.Bottom });
            var num = Txt((Value(d) / 60).ToString(), 13, true); num.HorizontalAlignment = HorizontalAlignment.Center;
            var label = Txt(d.ToString("M/d"), 12, false, muted); label.HorizontalAlignment = HorizontalAlignment.Center;
            bars.Children.Add(Stack(num, band, label));
        }
        trend.Children.Add(bars); Add(Box(trend));
        var month = Month(date, ShowDay, ShowDay);
        var attempts = Stack(Txt("分心排行", 16, true), Txt($"尝试 {rec.Attempts.Values.Sum()} 次   ·   临时放行 {rec.Passes} 次", 14, false, muted));
        foreach (var a in rec.Attempts.OrderByDescending(x => x.Value)) attempts.Children.Add(Pair(Txt(a.Key), Txt(a.Value + " 次", 14, true, Brushes.DarkOrange)));
        Add(Columns(2, Box(month), Box(attempts)));
        if (rec.Attendance.Count > 0)
        {
            var arrivals = Stack(Txt($"课堂签到  ·  {rec.Attendance.Count} 节", 16, true, green));
            foreach (var item in rec.Attendance.Values.OrderBy(x => x.Scheduled))
            {
                string seat = item.Seat is int n ? $"{n} 号座    " : "";
                arrivals.Children.Add(Pair(Txt(Clock.HM(item.Scheduled) + "    " + item.Title),
                    Txt(seat + item.Time + "  " + item.Status, 14, true, item.Arrival == null ? Brushes.IndianRed : item.OnTime ? green : Brushes.DarkOrange)));
            }
            Add(Box(arrivals));
        }
        if (rec.Tasks.Count > 0)
        {
            var log = Stack(Txt("学习任务", 16, true));
            foreach (var entry in rec.Tasks)
                log.Children.Add(Pair(Txt(entry.Title), Txt(entry.Done ? "已完成" : "未完成", 13, true, entry.Done ? green : muted)));
            Add(Box(log));
        }
    }
    void Settings()
    {
        UpdatesCard();
        string link = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.Startup), "58做题家.lnk");
        var modes = Tabs(["跟随系统", "浅色", "深色"], (int)s.Theme, i =>
        {
            if ((int)s.Theme == i) return;
            s.Theme = (Appearance)i;
            Layout();
            Save();
        });
        Add(Box(Stack(Txt("外观", 17, true), Pair(modes, Btn("预览监督面板", PreviewWarning)),
            Txt("当前使用" + (dark ? "深色" : "浅色") + "外观，选择会自动保存在本机。", 13, false, muted))));
        Add(Box(Stack(Txt("启动与提醒", 17, true),
         Toggle("登录 Windows 时在托盘启动", File.Exists(link), on =>
         {
             if (on) { dynamic shell = Activator.CreateInstance(Type.GetTypeFromProgID("WScript.Shell")!)!; dynamic shortcut = shell.CreateShortcut(link); shortcut.TargetPath = Environment.ProcessPath!; shortcut.Arguments = "--tray"; shortcut.WorkingDirectory = AppContext.BaseDirectory; shortcut.Save(); }
             else File.Delete(link);
             if (File.Exists(link) != on) throw new IOException("请检查启动文件夹。");
         }),
         Toggle("上课铃和下课铃", s.Bell, b => s.Bell = b), Toggle("显示桌面通知", s.Alerts, b => s.Alerts = b),
         Row(Btn("测试提醒", () => Notify("58做题家", "准备好下一节课了吗？")), Btn("系统通知设置", () => Process.Start(new ProcessStartInfo("ms-settings:notifications") { UseShellExecute = true }))))));
        Add(Box(Stack(Txt("58做题家", 16, true), Txt("关闭窗口后继续在通知区域运行。选择退出即停止计时和应用限制。", 13, false, muted),
          Row(Btn("线上自习室", () => Open(1)), Btn("重置联机身份", ResetIdentity), Btn("退出软件", Quit, true)))));
    }
}
