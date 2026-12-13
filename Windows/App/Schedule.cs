namespace Study58;

partial class MainWindow
{
    int tab;
    DateTime lastCalendar;
    string calendarStatus = "";
    bool syncing;
    FileSystemWatcher? watcher;
    CancellationTokenSource? delay;
    static readonly HttpClient Web = new(new HttpClientHandler { UseCookies = false }) { Timeout = TimeSpan.FromSeconds(18), MaxResponseContentBufferSize = 5 * 1024 * 1024 };
    void Watch(string source)
    {
        watcher?.Dispose(); watcher = null;
        if (!File.Exists(source)) return;
        watcher = new(Path.GetDirectoryName(source)!, Path.GetFileName(source));
        watcher.Changed += FileUpdated; watcher.Created += FileUpdated; watcher.Renamed += FileUpdated; watcher.EnableRaisingEvents = true;
    }
    void FileUpdated(object sender, FileSystemEventArgs e) => Dispatcher.InvokeAsync(async () =>
    {
        delay?.Cancel(); delay = new();
        try { await Task.Delay(400, delay.Token); await SyncCalendar(); } catch (OperationCanceledException) { }
    });
    async Task SyncCalendar()
    {
        if (syncing || closing) return;
        lastCalendar = DateTime.UtcNow;
        if (!s.CalendarOn || s.Source == "") return;
        syncing = true; string source = s.Source;
        try
        {
            var uri = Store.Unseal(source); string raw;
            if (uri.StartsWith("https://", StringComparison.OrdinalIgnoreCase)) raw = await Web.GetStringAsync(uri);
            else
            {
                if (watcher == null) Watch(uri);
                if (new FileInfo(uri).Length > 5242880) throw new InvalidDataException();
                raw = await File.ReadAllTextAsync(uri);
            }
            if (!raw.Contains("BEGIN:VCALENDAR", StringComparison.OrdinalIgnoreCase)) throw new InvalidDataException();
            var today = DateTime.Today;
            var items = await Task.Run(() => Courses.Parse(raw, today));
            if (closing || !s.CalendarOn || s.Source != source || today != DateTime.Today) return;
            s.Calendar = items; s.LastSync = DateTime.Now.ToString("MM-dd HH:mm"); calendarStatus = ""; Tick(true); Save();
        }
        catch { calendarStatus = "同步失败，保留上次缓存。请检查订阅或文件。"; }
        finally { syncing = false; if (!closing && page == 2 && tab == 2) Render(); if (source != s.Source && !closing) _ = SyncCalendar(); }
    }
    void SetSource(string path)
    {
        if (path.StartsWith("webcal://", StringComparison.OrdinalIgnoreCase)) path = "https://" + path[9..];
        if (!File.Exists(path) && (!Uri.TryCreate(path, UriKind.Absolute, out var uri) || uri.Scheme != "https")) { Notice("请输入 HTTPS 或 WebCal 订阅地址"); return; }
        s.Source = Store.Seal(path); s.CalendarOn = true; s.Calendar.Clear(); s.LastSync = ""; calendarStatus = "";
        watcher?.Dispose(); watcher = null; Changed(); _ = SyncCalendar();
    }
    void Schedule()
    {
        var tabs = Tabs(["仅今天", "作息模板", "大学课程"], tab, i => { tab = i; Render(); });
        Add(Pair(tabs, Row(Btn("＋ 新增", () => Edit(null)), Btn("临时请假", () => Edit(null, true)))));
        bool today = tab == 0;
        if (today)
        {
            Add(Box(Pair(Txt("今日计划   " + Clock.Duration(clock.Today.Planned) + "   ·   修改仅今天生效", 14, true),
             Btn("撤销今日修改", () => { if (Confirm("撤销全部今日调整和请假？")) { s.Overrides.Remove(clock.Day); Changed(); } })), 10));
            var lines = Stack();
            foreach (var x in clock.Line) lines.Children.Add(Txt(x.Range + "     " + x.Name, 13, false, muted));
            lines.Visibility = Visibility.Collapsed;
            var expand = Btn("查看实际执行顺序   ﹀", () => { });
            expand.Click += (_, _) => { bool show = lines.Visibility == Visibility.Collapsed; lines.Visibility = show ? Visibility.Visible : Visibility.Collapsed; expand.Content = show ? "收起执行顺序   ︿" : "查看实际执行顺序   ﹀"; };
            expand.HorizontalAlignment = HorizontalAlignment.Left; Add(Stack(expand, lines));
        }
        if (tab == 2)
        {
            var url = Field("", 308, "粘贴 HTTPS 或 WebCal 日历订阅地址"); url.ToolTip = "粘贴 HTTPS 或 WebCal 课表订阅链接";
            var card = Stack(Row(Toggle("自动同步课程日历", s.CalendarOn, b => { s.CalendarOn = b; Changed(); if (b) _ = SyncCalendar(); }),
               Btn("选择 ICS 文件", () => { var d = new OpenFileDialog { Filter = "日历文件|*.ics" }; if (d.ShowDialog() == true) SetSource(d.FileName); }),
               Btn("立即同步", () => _ = SyncCalendar())),
             Row(url, Btn("保存订阅地址", () => SetSource(url.Text.Trim()))),
             Txt(s.Source == "" ? "可添加一个 HTTPS / WebCal 订阅或本机 .ics 文件。" : $"上次同步  {s.LastSync}   ·   每 5 分钟刷新   {calendarStatus}", 13, false, muted));
            if (s.CalendarOn) foreach (var pair in s.Calendar.OrderBy(x => x.Key).Where(x => string.CompareOrdinal(x.Key, clock.Day) >= 0))
                foreach (var x in pair.Value) card.Children.Add(Txt(pair.Key + "    " + x.Range + "    " + x.Name, 13, false, blue));
            Add(Box(card)); Add(Txt("手动添加的每周课程", 17, true));
        }
        var entries = today ? s.Entries(DateTime.Today) : s.Slots.Where(x => tab == 2 ? x.Kind == "course" : x.Kind != "course").OrderBy(x => x.Start).ToList();
        foreach (var x in entries)
        {
            var label = Txt(x.Range + "     " + x.Name, 14, true, !x.Enabled ? muted : x.Focus ? blue : green);
            var modify = Row(Toggle("启用", x.Enabled, b => SaveSlot(x with { Enabled = b }, today)), Btn("编辑", () => Edit(x)));
            if (!x.Id.StartsWith("school-") && !x.Id.StartsWith("cal-") && (!today || !s.Slots.Any(y => y.Id == x.Id)))
                modify.Children.Add(Btn("删除", () => { if (Confirm("删除 " + x.Name + "？")) { (today ? s.Today(clock.Day) : s.Slots).RemoveAll(y => y.Id == x.Id); Changed(); } }));
            string hint = x.Id.StartsWith("cal-") ? "同步课程" : x.Kind switch { "course" => "大学课程", "study" => "学习", "leave" => "请假", "rest" => "休息", _ => "课间" };
            if (!today) hint += "    周" + string.Join("、", x.Days.Select(d => "一二三四五六日"[d - 1]));
            Add(Box(Pair(Stack(label, Txt(hint, 12, false, muted)), modify), 8));
        }
    }
    bool SaveSlot(Slot item, bool today, Action<string>? error = null)
    {
        var rows = today ? s.Entries(DateTime.Today) : s.Slots;
        if (item.Enabled && item.Kind != "leave" && !item.Id.StartsWith("cal-") && rows.Any(x => x.Enabled && x.Id != item.Id && x.Priority == item.Priority && x.End > item.Start && x.Start < item.End && (today || x.Days.Intersect(item.Days).Any())))
        {
            if (error != null) error("此时间已有同类安排，请调整起止时间。");
            else { Notice("此时间已有同类安排，请调整起止时间。"); Render(); }
            return false;
        }
        var list = today ? s.Today(clock.Day) : s.Slots;
        list.RemoveAll(x => x.Id == item.Id); list.Add(item); Changed(); return true;
    }
    void Edit(Slot? slot, bool leave = false)
    {
        bool today = tab == 0 || leave;
        int a = Math.Min(82800, clock.Sec / 60 * 60);
        var x = slot ?? new Slot { Name = leave ? "临时请假" : "", Start = a, End = a + 2700, Kind = leave ? "leave" : tab == 2 ? "course" : "study" };
        var w = Dialog(today ? "调整今天" : "每周安排", 506, 520);
        var name = Field(x.Name, 392, "填写课程或学习任务名称");
        var from = TimePicker(x.Start, false, out var startTime);
        var to = TimePicker(x.End, true, out var endTime);
        string[] kinds = ["study", "rest", "course", "leave"];
        var type = Pick(["学习", "休息", "大学课程", "请假"], Array.IndexOf(kinds, x.Kind), _ => { });
        type.IsEnabled = slot == null && tab != 2 && !leave;
        var days = Enumerable.Range(1, 7).Select(n => Toggle("一二三四五六日"[n - 1].ToString(), x.Days.Contains(n), _ => { })).ToArray();
        foreach (var day in days) { day.Style = Theme("Weekday"); day.Margin = new(4); }
        var active = Toggle("启用此时段", x.Enabled, _ => { });
        var feedback = Txt("", 13, true, Paint(dark ? "#FFB795" : "#B34214")); feedback.Visibility = Visibility.Collapsed;
        void Error(string text) { feedback.Text = text; feedback.Visibility = Visibility.Visible; }
        var save = Btn("保存", () =>
        {
            int begin = startTime(), finish = endTime();
            var selected = Enumerable.Range(1, 7).Where(i => days[i - 1].IsChecked == true).ToArray();
            if (string.IsNullOrWhiteSpace(name.Text)) { Error("请填写名称。"); name.Focus(); return; }
            if (begin < 0 || finish <= begin) { Error("结束时间需要晚于开始时间。"); return; }
            if (!today && selected.Length == 0) { Error("请至少选择一周中的一天。"); return; }
            var changed = x with { Name = name.Text.Trim(), Start = begin, End = finish, Kind = kinds[type.SelectedIndex], Days = selected, Enabled = active.IsChecked == true };
            if (SaveSlot(changed, today, Error)) w.Close();
        }, true);
        var cancel = Btn("取消", w.Close); cancel.IsCancel = true; save.IsDefault = true;
        w.Content = Box(Stack(Txt("名称", 13, true, muted), name,
         Row(Stack(Txt("开始时间", 13, true, muted), from), new Border { Width = 35 }, Stack(Txt("结束时间", 13, true, muted), to)),
         Txt("时段类型", 13, true, muted), Row(type, active),
         today ? Txt("今天有效，次日恢复原课表。", 13, false, muted) : Stack(Txt("每周重复", 13, true, muted), Row(days)),
         feedback, new Border { Height = 14 }, Pair(new Border(), Row(cancel, save))), 22);
        w.Owner = this; w.WindowStartupLocation = WindowStartupLocation.CenterOwner; w.SizeToContent = SizeToContent.Height;
        w.ShowDialog();
    }
}
