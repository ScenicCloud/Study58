using System.Windows.Controls.Primitives;
using System.Windows.Shapes;
using Path = System.IO.Path;
namespace Study58;

partial class MainWindow
{
    static readonly string[] Pages = ["今日专注", "线上自习室", "我的课表", "应用限制", "学习报告", "偏好设置"];
    static readonly string[] Symbols = ["\uE916", "\uE716", "\uE787", "\uEA18", "\uE9D2", "\uE713"];
    Brush paper = null!, ink = null!, muted = null!, wash = null!, blue = null!, green = null!, light = null!;
    bool dark;
    bool IsDark() => s.UsesDark(Registry.GetValue(@"HKEY_CURRENT_USER\Software\Microsoft\Windows\CurrentVersion\Themes\Personalize", "AppsUseLightTheme", 1) is int n && n == 0);
    static SolidColorBrush Paint(string hex) => new((Color)ColorConverter.ConvertFromString(hex));
    StackPanel body = null!, side = null!;
    TextBlock headerDay = null!, heading = null!, notice = null!, status = null!;
    ScrollViewer scroller = null!;
    int page;
    readonly List<Action> updates = [];
    readonly Dictionary<string, BitmapImage> images = new();
    BitmapImage Bitmap(string name)
    {
        if (!images.TryGetValue(name, out var b)) { images[name] = b = new BitmapImage(new Uri(Asset(name))); b.Freeze(); }
        return b;
    }
    TextBlock Txt(string t, double size = 14, bool bold = false, Brush? color = null) => new() { Text = t, FontSize = size, FontWeight = bold ? FontWeights.SemiBold : FontWeights.Normal, Foreground = color ?? ink, Margin = new(4, 5, 4, 5), TextWrapping = TextWrapping.Wrap, VerticalAlignment = VerticalAlignment.Center };
    TextBlock Live(Func<string> get, double size = 14, Brush? color = null, bool bold = false)
    {
        var label = Txt(get(), size, bold, color); updates.Add(() => label.Text = get()); return label;
    }
    static StackPanel Stack(params UIElement[] items) { var p = new StackPanel(); foreach (var el in items) p.Children.Add(el); return p; }
    static WrapPanel Row(params UIElement[] items) { var p = new WrapPanel(); foreach (var el in items) p.Children.Add(el); return p; }
    static DockPanel Pair(UIElement left, UIElement right)
    {
        var p = new DockPanel(); DockPanel.SetDock(right, Dock.Right); p.Children.Add(right); p.Children.Add(left); return p;
    }
    static UniformGrid Columns(int count, params UIElement[] items) { var g = new UniformGrid { Columns = count }; foreach (var el in items) g.Children.Add(el); return g; }
    Border Box(UIElement el, double padding = 16, Brush? bg = null) => new() { Background = bg ?? paper, Padding = new(padding), CornerRadius = new(16), Margin = new(4, 5, 4, 8), Child = el };
    Window Dialog(string title, double width, double height)
    {
        var dialog = new Window { Title = title, Width = width, Height = height, ResizeMode = ResizeMode.NoResize, Background = wash, Icon = Icon, WindowStartupLocation = WindowStartupLocation.CenterScreen, FontFamily = FontFamily, FontSize = 14 };
        dialog.SourceInitialized += (_, _) => ApplyTitleBar(dialog);
        return dialog;
    }
    void Layout()
    {
        dark = IsDark(); paper = Paint(dark ? "#22252C" : "#FFFFFF"); ink = Paint(dark ? "#F4F6FB" : "#182439");
        muted = Paint(dark ? "#B3BFCE" : "#647186"); light = Paint(dark ? "#303A4C" : "#EBF0F9");
        wash = Background = Paint(dark ? "#171A20" : "#F3F6FB"); blue = Paint(dark ? "#91B5FF" : "#2653C7"); green = Paint(dark ? "#67DDB3" : "#067D68");
        Palette();
        ApplyTitleBar(this);
        mini?.Close();
        warnTick?.Invoke();
        var root = new DockPanel();
        var rail = new DockPanel { Width = 185, Background = paper }; DockPanel.SetDock(rail, Dock.Left);
        var brand = Row(new Image { Source = Bitmap("Study58.png"), Width = 42, Height = 42, Margin = new(3) }, Txt("58做题家", 18, true));
        brand.Margin = new(11, 22, 2, 25); DockPanel.SetDock(brand, Dock.Top); rail.Children.Add(brand);
        status = Txt("", 13, true, green);
        updateBadge = Btn("新版 " + available?.Version, () => Open(5), true);
        updateBadge.Visibility = available == null ? Visibility.Collapsed : Visibility.Visible;
        var foot = Stack(updateBadge, status, Txt("关闭窗口后驻留托盘", 12, false, muted)); foot.Margin = new(14, 12, 6, 16); DockPanel.SetDock(foot, Dock.Bottom); rail.Children.Add(foot);
        rail.Children.Add(side = Stack()); side.Margin = new(10, 0, 10, 0); root.Children.Add(rail);
        var main = new DockPanel { Margin = new(20, 14, 20, 16) };
        heading = Txt("", 25, true); notice = Txt("", 14, true, green); notice.Visibility = Visibility.Collapsed;
        var head = Stack(Pair(heading, headerDay = Txt(DateTime.Now.ToString("M 月 d 日  dddd", new System.Globalization.CultureInfo("zh-CN")), 14, false, muted)), notice);
        head.Margin = new(5, 4, 6, 10); DockPanel.SetDock(head, Dock.Top); main.Children.Add(head);
        scroller = new() { Content = body = Stack(), VerticalScrollBarVisibility = ScrollBarVisibility.Auto, HorizontalScrollBarVisibility = ScrollBarVisibility.Disabled };
        main.Children.Add(scroller); root.Children.Add(main); Content = root; Render();
    }
    int noticeId;
    async void Notice(string text)
    {
        int id = ++noticeId; notice.Text = text; notice.Visibility = Visibility.Visible;
        await Task.Delay(6500); if (id == noticeId) notice.Visibility = Visibility.Collapsed;
    }
    public void Open(int index)
    {
        mini?.Close(); page = index; Render(); scroller.ScrollToTop(); if (!IsVisible) Show(); if (WindowState == WindowState.Minimized) WindowState = WindowState.Normal; Activate();
    }
    void Render()
    {
        if (closing) return;
        side.Children.Clear(); body.Children.Clear(); updates.Clear(); heading.Text = Pages[page];
        for (int i = 0; i < Pages.Length; i++)
        {
            int j = i; var b = Btn("", () => Open(j)); b.Height = 44;
            b.Content = Row(IconText(Symbols[i], i == page ? blue : muted, 17), Txt("  " + Pages[i], 14, i == page, i == page ? blue : ink));
            b.Padding = new(15, 3, 5, 3); b.HorizontalContentAlignment = HorizontalAlignment.Left;
            System.Windows.Automation.AutomationProperties.SetName(b, Pages[i]); b.Background = i == page ? soft : Brushes.Transparent; b.Foreground = i == page ? blue : ink; b.FontWeight = i == page ? FontWeights.Bold : FontWeights.Normal;
            side.Children.Add(b);
        }
        updates.Add(() => { headerDay.Text = DateTime.Now.ToString("M 月 d 日  dddd", System.Globalization.CultureInfo.GetCultureInfo("zh-CN")); status.Foreground = clock.TrackingPaused ? Brushes.DarkOrange : green; status.Text = clock.Away || clock.Intercepting ? "●  计时已暂停" : clock.Released ? "●  临时放行中" : clock.AwaitingSeat ? "●  待签到" : "●  监督运行中"; });
        switch (page) { case 0: Home(); break; case 1: RoomView(); break; case 2: Schedule(); break; case 3: Apps(); break; case 4: Report(); break; case 5: Settings(); break; }
    }
    void Add(UIElement el) => body.Children.Add(el);
    Border Hero(StackPanel left, bool focus, double height)
    {
        var grid = new Grid { Height = height, ClipToBounds = true };
        var grad = new LinearGradientBrush((Color)ColorConverter.ConvertFromString(focus ? "#152F73" : "#074449"), (Color)ColorConverter.ConvertFromString(focus ? "#396AAF" : "#197F72"), 0);
        string? photo = s.Teacher switch { 0 => "李宁.jpg", 1 => "刘加宝.png", 4 => "高登营.jpeg", _ => null };
        if (photo != null)
        {
            var img = new Image { Source = Bitmap("Portraits/" + photo), Stretch = Stretch.Fill, HorizontalAlignment = HorizontalAlignment.Left, VerticalAlignment = VerticalAlignment.Top, Opacity = .96 };
            var mask = new LinearGradientBrush { StartPoint = new(0, 0), EndPoint = new(1, 0) };
            mask.GradientStops.Add(new(Colors.Transparent, s.Teacher == 4 ? .195 : 0)); mask.GradientStops.Add(new(Colors.Black, s.Teacher switch { 0 => .14, 1 => .35, _ => .28 })); mask.GradientStops.Add(new(Colors.Black, .84)); mask.GradientStops.Add(new(Colors.Transparent, 1)); img.OpacityMask = mask;
            double h = height * (s.Teacher switch { 0 => 2.24, 1 => 1.77, _ => 1.61 }), w = h * img.Source.Width / img.Source.Height;
            img.Width = w; img.Height = h;
            if (s.Teacher == 4) { var path = Geometry.Parse(File.ReadAllText(Asset("gao-mask.path"))).Clone(); path.Transform = new ScaleTransform(w / 1800, h / 1200); img.Clip = path; }
            int teacher = s.Teacher;
            grid.SizeChanged += (_, _) =>
            {
                double x = teacher switch { 0 => .28, 1 => .493, _ => .36 }, y = teacher switch { 0 => .134, 1 => .112, _ => .28 };
                img.RenderTransform = new TranslateTransform(Math.Max(grid.ActualWidth * (teacher == 0 ? .68 : .745) - w * x, grid.ActualWidth - w * .96), .09 * height - h * y);
            };
            var canvas = new Canvas { ClipToBounds = true }; canvas.Children.Add(img); grid.Children.Add(canvas);
        }
        else
        {
            grid.Children.Add(new Ellipse { Width = 82, Height = 82, Fill = Paint("#FFF0C7"), HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Top, Margin = new(0, 27, 88, 0) });
            foreach (var item in new[] { ("M0,110 L130,20 210,70 290,5 400,85 400,130 0,130Z", .19), ("M0,120 L160,48 215,72 340,13 400,36 400,130 0,130Z", .30) })
                grid.Children.Add(new System.Windows.Shapes.Path { Data = Geometry.Parse(item.Item1), Height = height * .53, Width = 440, Stretch = Stretch.Fill, Fill = Brushes.White, Opacity = item.Item2, HorizontalAlignment = HorizontalAlignment.Right, VerticalAlignment = VerticalAlignment.Bottom });
        }
        left.Margin = new(23, 8, 8, 8); left.VerticalAlignment = VerticalAlignment.Center; left.Width = 412; left.HorizontalAlignment = HorizontalAlignment.Left;
        grid.Children.Add(left); grid.SizeChanged += (_, _) => grid.Clip = new RectangleGeometry(new Rect(0, 0, grid.ActualWidth, height), 17, 17);
        return Box(grid, 0, grad);
    }
    void Manual()
    {
        if (s.Manual >= 0) s.Manual = -1;
        else if (clock.CanStart) { s.Manual = clock.Sec; s.ManualDay = clock.Day; }
        else { Notice("未来 30 分钟已有学习安排"); return; }
        Changed();
    }
    void EndPass() { s.Pass = null; Changed(); }
    string NextText() => clock.Next is { } next ? "接下来   " + Clock.HM(next.Start) + "   " + next.Name : "今日课程已结束";
    string Remaining() => clock.Current.Name == "自由时间" ? Clock.HM(clock.Sec) : Clock.Timer(clock.Left);
    Border Stat(string title, Func<string> value) => Box(Stack(Txt(title, 13, false, muted), Live(value, 19, blue, true)), 12);
    int? SeatNumber()
    {
        var snapshot = room?.Current;
        return snapshot?.Members.FirstOrDefault(person => person.Id == snapshot.Me)?.Seat;
    }
    void TakeSeat(string session)
    {
        // Refresh the clock before accepting a click at the lesson boundary.
        clock.Tick(DateTimeOffset.Now, suspensions.Count > 0);
        if (!clock.CheckIn(session, SeatNumber())) { Tick(); return; }
        Save(); Render(); Tick();
    }
    void AttendanceCard()
    {
        if (!clock.ScheduledClass) return;
        string session = clock.Session;
        var accent = clock.AwaitingSeat ? blue : green;
        var badge = new Border
        {
            Background = paper,
            CornerRadius = new(20),
            Width = 40,
            Height = 40,
            Margin = new(3, 0, 10, 0),
            Child = IconText(clock.AwaitingSeat ? "\uE823" : "\uE73E", accent, 19),
            HorizontalAlignment = HorizontalAlignment.Left
        };
        badge.Child.SetValue(FrameworkElement.HorizontalAlignmentProperty, HorizontalAlignment.Center);
        string label = (SeatNumber() is int n ? $"{n} 号座 · " : "") + clock.Current.Name;
        var copy = Stack(Txt(label, 15, true),
            Live(() => clock.Arrival is { } item ? item.Time + " · " + item.Status :
                clock.Overdue ? "已迟到，下课前未签到将记为旷课。" : "签到剩余 " + Clock.Timer(clock.Deadline - clock.Sec), 13, accent, false));
        var container = new DockPanel();
        container.Children.Add(badge);
        UIElement action = clock.AwaitingSeat ? Btn("签到落座", () => TakeSeat(session), true) : Txt("✓  已落座", 14, true, green);
        container.Children.Add(Pair(copy, action));
        Add(Box(container, 11, clock.AwaitingSeat ? soft : light));
    }
    void Home()
    {
        var actions = Row();
        if (s.Manual >= 0 || !clock.Current.Focus) actions.Children.Add(Btn(s.Manual >= 0 ? "结束自习" : "▶  开始自习 · 25 分钟", Manual));
        else actions.Children.Add(Btn("跳过本节", () =>
        {
            if (Confirm("今天跳过 " + clock.Current.Name + "？")) { s.Today(clock.Day).Add(new Slot { Name = "已跳过 · " + clock.Current.Name, Kind = "leave", Start = clock.Current.Start, End = clock.Current.End }); Changed(); }
        }));
        if (clock.Released) actions.Children.Add(Btn("结束放行", EndPass));
        else if (clock.Current.Focus && s.Blocked.Count > 0) actions.Children.Add(Btn("临时放行", PickPass));
        foreach (Button button in actions.Children)
        {
            bool main = button == actions.Children[0]; button.Background = main ? Brushes.White : Paint("#29FFFFFF");
            button.Foreground = main ? Paint("#183961") : Brushes.White; button.FontWeight = FontWeights.SemiBold;
        }
        var bar = new ProgressBar { Height = 5, Width = 275, Margin = new(5), Maximum = 1, HorizontalAlignment = HorizontalAlignment.Left, Foreground = Brushes.White, Background = Paint("#6688A9"), BorderThickness = new(0) };
        updates.Add(() => bar.Value = 1 - clock.Left / (double)(clock.Current.End - clock.Current.Start));
        var current = Txt(clock.Current.Kind == "tomato" ? "" : clock.Current.Name, 15, true, Brushes.White);
        current.TextWrapping = TextWrapping.NoWrap; current.TextTrimming = TextTrimming.CharacterEllipsis; current.MaxWidth = 223; current.ToolTip = clock.Current.Name;
        var title = Row(Teacher(true), current);
        Add(Hero(Stack(title, Live(Remaining, 54, Brushes.White, true), bar, Live(NextText, 14, Brushes.White), actions), clock.Current.Focus, 250));
        AttendanceCard();
        if (room?.Current?.Id != null) Add(Box(Pair(Live(() => RoomSummary(), 14, green, true), Btn("进入自习室", () => Open(1))), 8));
        if (s.Pending.Count > 0)
        {
            var p = s.Pending[0];
            Add(Box(Pair(Txt("上节任务完成了吗？  " + p.Title), Row(
                Btn("未完成", () => { clock.FinishTask(p, false); Changed(); }),
                Btn("已完成", () => { clock.FinishTask(p, true); Changed(); }, true)))));
        }
        Add(Columns(4, Stat("今日专注", () => Clock.Duration(clock.Today.Seconds)), Stat("计划时长", () => Clock.Duration(clock.Today.Planned)), Stat("完整上课", () => clock.Today.Complete + " 节"), Stat("分心次数", () => clock.Today.Attempts.Values.Sum() + " 次")));
        var plan = Stack(Pair(Txt("学习安排", 16, true), Btn("调整课表", () => Open(2))));
        foreach (var x in clock.Line.Where(x => x.Focus && x.End > clock.Sec).Take(4)) plan.Children.Add(Pair(Txt("●  " + x.Name, 14, false, x.Kind == "course" ? Brushes.MediumPurple : blue), Txt(x.Range, 13, false, muted)));
        if (plan.Children.Count == 1) plan.Children.Add(Txt("今日没有后续课程", 14, false, muted));
        var tasks = Stack(Pair(Txt("本节任务", 16, true), Btn(s.Task == null ? "＋ 设置任务" : "编辑", EditTask, s.Task == null)));
        if (s.Task is { } task)
        {
            tasks.Children.Add(Txt(task.Title, 16, true, blue));
            if (task.Session.Length == 0) tasks.Children.Add(Txt("下次开始学习时自动使用", 13, false, muted));
            var actionsForTask = Row();
            if (task.Session.Length > 0)
                actionsForTask.Children.Add(Btn("标记完成", () => { clock.FinishTask(task, true); Changed(); Notice("任务已保存到学习报告"); }, true));
            actionsForTask.Children.Add(Btn("清除", () => { if (Confirm("清除这项任务？") && s.Task == task) { s.Task = null; Changed(); } }));
            tasks.Children.Add(actionsForTask);
        }
        else tasks.Children.Add(Txt(clock.Current.Focus ? "写下这节课想完成的事，下课时提醒你复盘。" : "可提前写好下一节课或自习的任务。", 13, false, muted));
        tasks.Children.Add(Btn("专注时限制 " + s.Blocked.Count + " 个应用  ›", () => Open(3)));
        Add(Columns(2, Box(plan), Box(tasks)));
    }
    void EditTask()
    {
        var previous = s.Task;
        var w = Dialog("本节任务", 446, 240);
        w.Owner = this; w.WindowStartupLocation = WindowStartupLocation.CenterOwner; w.SizeToContent = SizeToContent.Height;
        var field = Field(previous?.Title ?? "", 364, "例如  做完高数第五章练习题");
        field.MaxLength = 100;
        var feedback = Txt("任务只保存在这台电脑上。", 13, false, muted);
        var save = Btn("保存", () =>
        {
            if (previous != null && previous.Id != s.Task?.Id) { feedback.Text = "节次已改变，请关闭后重新编辑。"; return; }
            if (string.IsNullOrWhiteSpace(field.Text)) { feedback.Text = "请填写任务内容。"; field.Focus(); return; }
            clock.SetTask(field.Text); w.Close(); Changed();
        }, true);
        save.IsDefault = true;
        var cancel = Btn("取消", w.Close); cancel.IsCancel = true;
        w.Content = Box(Stack(Txt("这次学习想完成什么？", 17, true), field, feedback, Pair(new Border(), Row(cancel, save))), 20);
        w.Loaded += (_, _) => { field.Focus(); field.SelectAll(); };
        w.ShowDialog();
    }
    void Popup()
    {
        if (mini != null) { mini.Close(); return; }
        var w = mini = Dialog(Title, 348, 460); w.WindowStyle = WindowStyle.None; w.ShowInTaskbar = false; w.Topmost = true; w.SizeToContent = SizeToContent.Height;
        var t = Txt("", 16, true); var count = Txt("", 38, true, blue); var info = Txt(""); var online = Txt("", 13, false, green);
        var bar = new ProgressBar { Maximum = 1, Height = 5, Foreground = blue, Margin = new(4) };
        string shownSession = clock.Session;
        var checkIn = Btn("签到落座", () => TakeSeat(shownSession), true);
        var start = Btn("", Manual, true); var pass = Btn("", () => { if (clock.Released) EndPass(); else PickPass(); });
        miniTick = () =>
        {
            t.Text = clock.Current.Name; count.Text = Remaining(); info.Text = NextText() + "\n今日 " + Clock.Duration(clock.Today.Seconds) + "　分心 " + clock.Today.Attempts.Values.Sum() + " 次\n" + (s.Task?.Title ?? "");
            bar.Value = 1 - clock.Left / (double)(clock.Current.End - clock.Current.Start);
            shownSession = clock.Session;
            checkIn.Visibility = clock.ScheduledClass ? Visibility.Visible : Visibility.Collapsed;
            checkIn.Content = clock.Arrival is { } item ? "✓  已落座  " + item.Time : "签到落座";
            checkIn.IsEnabled = clock.AwaitingSeat && !clock.Away;
            online.Text = RoomSummary(); start.Content = s.Manual >= 0 ? "结束自习" : "开始自习"; start.IsEnabled = s.Manual >= 0 || clock.CanStart;
            pass.Content = clock.Released ? "结束放行" : "临时放行"; pass.IsEnabled = clock.Current.Focus && s.Blocked.Count > 0;
        };
        miniTick(); w.Content = Box(Stack(Teacher(), t, count, bar, checkIn, info, online, Row(start, pass), Row(Btn("主页", () => Open(0)), Btn("自习室", () => Open(1)), Btn("课表", () => Open(2)), Btn("退出", Quit))));
        w.WindowStartupLocation = WindowStartupLocation.Manual;
        w.Closed += (_, _) => { mini = null; miniTick = null; };
        w.Loaded += (_, _) =>
        {
            var scale = VisualTreeHelper.GetDpi(w); var m = Forms.Cursor.Position; var r = Forms.Screen.FromPoint(m).WorkingArea;
            w.Left = Math.Max(r.Left / scale.DpiScaleX, Math.Min((m.X - 155) / scale.DpiScaleX, r.Right / scale.DpiScaleX - w.ActualWidth));
            w.Top = Math.Max(r.Top / scale.DpiScaleY, r.Bottom / scale.DpiScaleY - w.ActualHeight - 8);
        };
        w.Deactivated += (_, _) => { if (w.IsVisible) w.Close(); }; w.Show(); w.Activate();
    }
    bool Confirm(string q)
    {
        var w = Dialog(Title, 405, 220); w.Owner = this; w.WindowStartupLocation = WindowStartupLocation.CenterOwner; w.SizeToContent = SizeToContent.Height;
        var cancel = Btn("取消", () => w.DialogResult = false); cancel.IsCancel = true;
        var yes = Btn("确认", () => w.DialogResult = true, true);
        w.Content = Box(Stack(Txt("确认操作", 18, true), Txt(q, 14, false, muted), new Border { Height = 14 }, Pair(new Border(), Row(cancel, yes))), 20);
        w.Loaded += (_, _) => cancel.Focus();
        return w.ShowDialog() == true;
    }
}
