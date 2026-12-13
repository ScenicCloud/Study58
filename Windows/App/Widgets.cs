using System.Windows.Controls.Primitives;
using System.Windows.Input;
using System.Windows.Media.Effects;
using System.Windows.Automation;
namespace Study58;

partial class MainWindow
{
    static Style Theme(string name) => (Style)Application.Current.FindResource(name);
    Brush brand = null!, soft = null!, stroke = null!;
    void Palette()
    {
        var resources = Application.Current.Resources;
        if (resources.MergedDictionaries.Count == 0)
            resources.MergedDictionaries.Add(new ResourceDictionary { Source = new Uri("/Study58;component/StudyTheme.xaml", UriKind.Relative) });
        resources["Surface"] = paper; resources["Ink"] = ink; resources["Hint"] = muted; resources["Accent"] = blue;
        resources["FieldFill"] = wash;
        resources["Line"] = stroke = Paint(dark ? "#414B61" : "#D8E1EE");
        resources["Hover"] = Paint(dark ? "#289EBBFF" : "#173260D9");
        resources["Brand"] = brand = Paint(dark ? "#426ADF" : "#305DDB");
        resources["AccentSoft"] = soft = Paint(dark ? "#273B65" : "#E7EEFF");
        resources["Off"] = Paint(dark ? "#5D667A" : "#ACB9CC");
    }
    Button Btn(string name, Action action, bool primary = false)
    {
        bool danger = name is "删除" or "解散" or "重置联机身份" or "退出班级" or "退出软件" or "移出班级";
        var b = new Button
        {
            Content = name,
            Style = Theme("Action"),
            FontSize = 14,
            FontWeight = primary ? FontWeights.SemiBold : FontWeights.Medium,
            Foreground = danger ? Paint(dark ? "#FFAC9E" : "#B7392F") : primary ? Brushes.White : ink,
            Background = danger ? Paint(dark ? "#482D31" : "#FDEEEA") : primary ? brand : light,
            BorderThickness = new(0),
            Cursor = Cursors.Hand,
            HorizontalContentAlignment = HorizontalAlignment.Center,
            VerticalAlignment = VerticalAlignment.Center,
            Padding = new(14, 7, 14, 7),
            Margin = new(4),
            MinHeight = 36
        };
        b.Click += (_, _) => { try { action(); } catch (Exception ex) { Notice(ex.Message); } };
        return b;
    }
    TextBox Field(string v, double width = 220, string hint = "") => new()
    {
        Style = Theme("Field"),
        Text = v,
        Width = width,
        Foreground = ink,
        CaretBrush = blue,
        Padding = new(10, 6, 10, 6),
        Height = 38,
        Margin = new(4),
        Tag = hint,
        VerticalAlignment = VerticalAlignment.Center
    };
    CheckBox Toggle(string title, bool value, Action<bool> change)
    {
        var ck = new CheckBox { Style = Theme("Switch"), Content = title, Foreground = ink, IsChecked = value, Margin = new(6, 9, 8, 9), VerticalAlignment = VerticalAlignment.Center };
        ck.Click += (_, _) => { try { change(ck.IsChecked == true); Save(); } catch (Exception e) { ck.IsChecked = !(ck.IsChecked == true); Notice(e.Message); } };
        return ck;
    }
    ComboBox Pick(string[] choices, int index, Action<int> changed, double width = 155)
    {
        var cb = new ComboBox { Style = Theme("Selector"), ItemsSource = choices, SelectedIndex = index, Width = width, Margin = new(4), VerticalAlignment = VerticalAlignment.Center };
        cb.SelectionChanged += (_, _) => { if (cb.SelectedIndex >= 0) changed(cb.SelectedIndex); }; return cb;
    }
    ComboBox Teacher(bool hero = false)
    {
        var picker = Pick(Clock.Teachers.Select(x => x + "看自习").ToArray(), s.Teacher, i => { s.Teacher = i; Changed(); }, 164);
        AutomationProperties.SetName(picker, "看自习的老师");
        if (hero) { picker.Background = Paint("#29FFFFFF"); picker.Foreground = Brushes.White; picker.BorderBrush = Paint("#63FFFFFF"); picker.FontWeight = FontWeights.SemiBold; }
        return picker;
    }
    Border Tabs(string[] labels, int active, Action<int> select)
    {
        var group = Columns(labels.Length);
        for (int n = 0; n < labels.Length; n++)
        {
            int i = n; var b = Btn(labels[i], () => select(i));
            b.Margin = new(2); b.MinHeight = 33; b.Padding = new(13, 5, 13, 5); b.Background = i == active ? paper : Brushes.Transparent;
            b.Foreground = i == active ? blue : muted; b.FontWeight = i == active ? FontWeights.SemiBold : FontWeights.Normal;
            if (i == active) b.Effect = new DropShadowEffect { BlurRadius = 5, ShadowDepth = 1, Direction = 270, Opacity = .13 };
            group.Children.Add(b);
        }
        return new Border { Child = group, Padding = new(2), CornerRadius = new(13), Background = light, Margin = new(4), HorizontalAlignment = HorizontalAlignment.Left };
    }
    TextBlock IconText(string glyph, Brush color, double size = 16) => new()
    {
        FontFamily = new FontFamily("Segoe Fluent Icons, Segoe MDL2 Assets"),
        Text = glyph,
        FontSize = size,
        Foreground = color,
        VerticalAlignment = VerticalAlignment.Center
    };
    Button Arrow(bool forward, Action action, string label)
    {
        var b = Btn("", action); b.Content = IconText(forward ? "\uE76C" : "\uE76B", muted, 13);
        b.Width = 32; b.MinHeight = 30; b.Padding = new(2); b.Margin = new(2); b.ToolTip = label;
        AutomationProperties.SetName(b, label);
        return b;
    }
    UIElement TimePicker(int seconds, bool end, out Func<int> getTime)
    {
        var minute = Pick(Enumerable.Range(0, 60).Select(i => i.ToString("00")).ToArray(), seconds / 60 % 60, _ => { }, 67);
        var hour = Pick(Enumerable.Range(0, end ? 25 : 24).Select(i => i.ToString("00")).ToArray(), seconds / 3600, i =>
        {
            minute.IsEnabled = i != 24; if (i == 24) minute.SelectedIndex = 0;
        }, 67);
        minute.IsEnabled = seconds != 86400;
        AutomationProperties.SetName(hour, end ? "结束小时" : "开始小时"); AutomationProperties.SetName(minute, end ? "结束分钟" : "开始分钟");
        getTime = () => hour.SelectedIndex * 3600 + minute.SelectedIndex * 60;
        return Row(hour, Txt(":", 15, true, muted), minute);
    }
    void ShowDay(DateTime day) { if (day <= DateTime.Today) { reportDate = day; Render(); } }
    Button ReportPicker(DateTime date)
    {
        var pop = new Popup { AllowsTransparency = true, StaysOpen = false, Placement = PlacementMode.Bottom, PopupAnimation = PopupAnimation.Fade, HorizontalOffset = -10 };
        var b = Btn("", () => pop.IsOpen = !pop.IsOpen);
        b.Content = Row(IconText("\uE787", blue), Txt(date.ToString("  yyyy 年 M 月 d 日  "), 14, true), IconText("\uE70D", muted, 12));
        b.Padding = new(13, 3, 13, 3); b.Background = paper; b.BorderThickness = new(1); b.BorderBrush = stroke;
        AutomationProperties.SetName(b, "查看日期 " + Clock.Key(date)); pop.PlacementTarget = b;
        var pageHolder = Stack(); var cursor = date;
        var panel = Box(pageHolder, 14);
        void Choose(DateTime day) { pop.IsOpen = false; ShowDay(day); }
        void Update(DateTime d)
        {
            if (d > DateTime.Today) d = DateTime.Today;
            cursor = d; pageHolder.Children.Clear(); pageHolder.Children.Add(Month(d, Choose, Update, true)); if (pop.IsOpen) panel.Focus();
            var today = Btn("今天", () => Choose(DateTime.Today), true);
            pageHolder.Children.Add(Pair(Txt("方向键选日期 · 回车确认", 12, false, muted), today));
        }
        panel.Width = 326; panel.BorderThickness = new(1); panel.BorderBrush = stroke;
        panel.Margin = new(10, 5, 10, 14); panel.Effect = new DropShadowEffect { BlurRadius = 17, ShadowDepth = 4, Direction = 270, Opacity = .19 };
        panel.Focusable = true;
        panel.PreviewKeyDown += (_, e) =>
        {
            e.Handled = true;
            switch (e.Key)
            {
                case Key.Escape: pop.IsOpen = false; b.Focus(); break;
                case Key.Left: if (cursor > DateTime.MinValue) Update(cursor.AddDays(-1)); break;
                case Key.Right: Update(cursor.AddDays(1)); break;
                case Key.Up: if (cursor >= DateTime.MinValue.AddDays(7)) Update(cursor.AddDays(-7)); break;
                case Key.Down: Update(cursor.AddDays(7)); break;
                case Key.PageUp: if (cursor.Year > 1 || cursor.Month > 1) Update(cursor.AddMonths(-1)); break;
                case Key.PageDown: Update(cursor.AddMonths(1)); break;
                case Key.Enter: Choose(cursor); break;
                default: e.Handled = false; break;
            }
        };
        pop.Child = panel; pop.Opened += (_, _) => { Update(date); panel.Focus(); };
        b.Unloaded += (_, _) => pop.IsOpen = false;
        return b;
    }
    StackPanel Month(DateTime date, Action<DateTime> choose, Action<DateTime> move, bool popup = false)
    {
        DateTime first = new(date.Year, date.Month, 1);
        var prev = Arrow(false, () => move(date.AddMonths(-1)), "上个月"); prev.IsEnabled = first > DateTime.MinValue;
        var next = Arrow(true, () => move(date.AddMonths(1) > DateTime.Today ? DateTime.Today : date.AddMonths(1)), "下个月");
        next.IsEnabled = first.AddMonths(1) <= DateTime.Today;
        var month = Stack(Pair(Txt(date.ToString("yyyy 年 M 月"), 16, true), Row(prev, next)));
        var grid = Columns(7);
        foreach (char ch in "一二三四五六日")
        {
            var t = Txt(ch.ToString(), 12, false, muted); t.HorizontalAlignment = HorizontalAlignment.Center; grid.Children.Add(t);
        }
        for (int n = 0; n < ((int)first.DayOfWeek + 6) % 7; n++) grid.Children.Add(new Border());
        for (int n = 0; n < DateTime.DaysInMonth(date.Year, date.Month); n++)
        {
            var day = first.AddDays(n); var item = s.History.GetValueOrDefault(Clock.Key(day));
            bool selected = day == date; bool achieved = item?.Percent >= 80;
            var dayBtn = Btn("", () => choose(day), selected); dayBtn.Padding = new(0); dayBtn.Width = 34; dayBtn.MinHeight = 34;
            dayBtn.Margin = new(1); dayBtn.IsEnabled = day <= DateTime.Today;
            if (!selected) dayBtn.Background = day == DateTime.Today ? soft : Brushes.Transparent;
            var text = Txt(day.Day.ToString(), 13, selected || day == DateTime.Today, selected ? Brushes.White : day == DateTime.Today ? blue : ink);
            text.HorizontalAlignment = HorizontalAlignment.Center; text.Margin = new(0, 0, 0, 3);
            var face = new Grid { Width = 34, Height = 34 }; face.Children.Add(text);
            if (item?.Seconds > 0) face.Children.Add(new System.Windows.Shapes.Ellipse
            {
                Width = 4,
                Height = 4,
                VerticalAlignment = VerticalAlignment.Bottom,
                Margin = new(0, 0, 0, 3),
                Fill = selected ? Brushes.White : achieved ? green : blue
            });
            dayBtn.ToolTip = Clock.Key(day) + (item == null ? "" : "   " + Clock.Duration(item.Seconds) + (achieved ? " · 已达标" : ""));
            AutomationProperties.SetName(dayBtn, (string)dayBtn.ToolTip); dayBtn.Content = face; grid.Children.Add(dayBtn);
        }
        month.Children.Add(grid);
        if (!popup) month.Children.Add(Row(Txt("●  已达标", 12, false, green), Txt("●  有记录", 12, false, blue)));
        return month;
    }
}
