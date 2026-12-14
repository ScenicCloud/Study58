using System.Runtime.InteropServices;
using System.Windows.Documents;
using System.Windows.Input;
using System.Windows.Media.Effects;
namespace Study58;

partial class MainWindow
{
    [DllImport("user32.dll")] static extern bool IsWindowVisible(IntPtr h);
    void PreviewWarning()
    {
        if (warning != null) { warning.Activate(); return; }
        Warn("抖音", IntPtr.Zero, true);
    }

    // The backdrop is exported by the Mac client. All text and buttons stay live.
    void Warn(string path, IntPtr handle, bool preview = false, bool attendance = false)
    {
        if (!preview && !attendance && (clock.Away || !clock.Current.Focus || !s.Blocked.Contains(path, StringComparer.OrdinalIgnoreCase))) return;
        mini?.Close();
        Dismiss();
        var session = clock.Session;
        string name = Path.GetFileNameWithoutExtension(path);
        if (name.Equals("Douyin", StringComparison.OrdinalIgnoreCase)) name = "抖音";
        if (!preview && handle != IntPtr.Zero) Open(0);
        var w = warning = Dialog(preview ? "监督面板预览" : attendance ? "签到落座" : "返回学习", 532, 400);
        warningPath = preview || attendance ? null : path;
        warningHandle = handle;
        w.WindowStyle = WindowStyle.None;
        w.AllowsTransparency = true;
        w.Background = Brushes.Transparent;
        w.ShowInTaskbar = false;
        w.Topmost = true;
        w.UseLayoutRounding = true;
        var grid = new Canvas { Width = 492, Height = 360, Clip = new RectangleGeometry(new Rect(0, 0, 492, 360), 16, 16) };
        var shell = new Border
        {
            Width = 492,
            Height = 360,
            CornerRadius = new(16),
            Child = grid,
            Effect = new DropShadowEffect { BlurRadius = 16, Direction = 270, ShadowDepth = 4, Opacity = .29 }
        };
        w.Content = shell;
        void Put(FrameworkElement view, double x, double y)
        {
            Canvas.SetLeft(view, x); Canvas.SetTop(view, y); grid.Children.Add(view);
        }
        TextBlock Line(string value, double size, bool strong, Brush color, double width)
        {
            var t = Txt(value, size, strong, color);
            t.Margin = new(0); t.MaxWidth = width; t.TextWrapping = TextWrapping.NoWrap;
            t.TextTrimming = TextTrimming.CharacterEllipsis;
            return t;
        }
        var photo = new Image { Width = 492, Height = 200, Stretch = Stretch.Fill, IsHitTestVisible = false };
        RenderOptions.SetBitmapScalingMode(photo, BitmapScalingMode.HighQuality);
        Put(photo, 0, 0);
        var teacher = Line("", 14, true, Brushes.White, 160);
        Put(new Border
        {
            Background = Paint("#2BFFFFFF"),
            CornerRadius = new(15),
            Padding = new(12, 0, 12, 0),
            Height = 30,
            Child = Row(IconText("\uEA18", Brushes.White, 15), teacher)
        }, 25, 25);
        var quote = Line("不想学就滚出去", 21, true, Paint("#FFEBC4"), 230);
        quote.FontWeight = FontWeights.Bold;
        Put(quote, 25, 60);
        var timerText = Line("", 49, true, Brushes.White, 250);
        timerText.FontFamily = new FontFamily("Segoe UI Variable Display, Segoe UI");
        timerText.FontWeight = FontWeights.Bold;
        Typography.SetNumeralAlignment(timerText, FontNumeralAlignment.Tabular);
        Put(timerText, 23, 88);
        var caption = Line("", 14, true, Brushes.White, 232);
        Put(caption, 25, 157);
        var title = Line("", 17, true, ink, 415);
        Put(new System.Windows.Shapes.Path
        {
            Data = Geometry.Parse("M5,11 L5,4 C5,2.4 7.3,2.4 7.3,4 L7.3,9 L8,9 L8,2 C8,0.4 10.4,0.4 10.4,2 L10.4,9 L11,9 L11,2.8 C11,1.2 13.4,1.2 13.4,2.8 L13.4,9 L14,9 L14,5 C14,3.5 16.4,3.5 16.4,5 L16.4,13 C16.4,21 7.8,22 4.6,16 L1,10 C0,8.1 2,7.4 3,8.6 Z"),
            Fill = Paint("#FF890A"),
            Width = 17,
            Height = 20,
            Stretch = Stretch.Fill
        }, 25, 226);
        Put(title, 51, 224);
        var message = Line("", 14, false, muted, 444);
        Put(message, 24, 252);
        var white = Brushes.White;
        var charcoal = Paint("#202020");
        var lightButton = Paint("#EDEDED");
        var darkButton = Paint("#373737");
        var started = Stopwatch.StartNew();
        TimeSpan? requested = null;
        bool SameWindow() => warningHandle != IntPtr.Zero && IsWindow(warningHandle)
            && string.Equals(ForegroundPath(warningHandle), path, StringComparison.OrdinalIgnoreCase);
        void Return()
        {
            if (preview) { w.Close(); return; }
            if (SameWindow() && !IsIconic(warningHandle)) ShowWindowAsync(warningHandle, 6);
            Open(0);
            if (warningHandle == IntPtr.Zero || GetForegroundWindow() != warningHandle) w.Close();
            else w.Activate();
        }
        void DeferAttendance()
        {
            dismissedAttendance = session;
            w.Close();
        }
        var back = Btn(attendance ? "签到落座" : "↶  返回学习", () =>
        {
            if (attendance) TakeSeat(session); else Return();
        }, true);
        back.IsDefault = !attendance; back.Background = Paint("#D14D0E");
        var allow = Btn(attendance ? "稍后签到" : "临时放行 · 等待 30 秒", () =>
        {
            if (attendance) { DeferAttendance(); return; }
            if (requested == null) { requested = started.Elapsed; warnTick?.Invoke(); return; }
            if ((started.Elapsed - requested.Value).TotalSeconds < 30) return;
            if (preview) { w.Close(); return; }
            var now = DateTimeOffset.Now;
            if (session != clock.Session || clock.Away || !clock.Current.Focus
                || Clock.Key(now.DateTime) != clock.Day || now.TimeOfDay.TotalSeconds >= clock.Current.End
                || now.TimeOfDay.TotalSeconds < clock.Current.Start || !s.Blocked.Contains(path, StringComparer.OrdinalIgnoreCase))
            { w.Close(); return; }
            var restore = SameWindow() ? warningHandle : IntPtr.Zero;
            long until = Math.Min(now.ToUnixTimeSeconds() + 300, clock.Now.ToUnixTimeSeconds() + clock.Left);
            s.Pass = new(path, session, until);
            clock.Today.Passes++;
            w.Close(); Save(); Render();
            if (restore != IntPtr.Zero) ShowWindowAsync(restore, 9);
        });
        foreach (var b in new[] { back, allow }) { b.Margin = new(0); b.Height = 42; b.Width = 216; b.FontWeight = FontWeights.SemiBold; }
        Put(back, 24, 290); Put(allow, 252, 290);
        w.PreviewKeyDown += (_, e) => { if (e.Key == Key.Escape) { e.Handled = true; if (attendance) DeferAttendance(); else Return(); } };
        w.Closed += (_, _) =>
        {
            if (warning != w) return;
            warning = null; warningHandle = IntPtr.Zero; warningPath = null;
            warnTick = null; clock.Intercepting = false;
        };
        int lastTeacher = -1;
        warnTick = () =>
        {
            if (warning != w) return;
            if (attendance && !clock.Overdue) { w.Close(); return; }
            if (!preview && (!clock.Current.Focus || clock.Away || session != clock.Session)) { w.Close(); return; }
            if (lastTeacher != s.Teacher)
            {
                lastTeacher = s.Teacher;
                string image = s.Teacher is 0 or 1 or 4 ? Clock.Teachers[s.Teacher] : "Landscape";
                photo.Source = Bitmap("Supervision/" + image + ".png");
                teacher.Text = "  " + clock.Teacher;
            }
            grid.Background = dark ? charcoal : white;
            allow.Foreground = title.Foreground = ink;
            allow.Background = dark ? darkButton : lightButton;
            message.Foreground = muted;
            var left = preview ? Math.Max(0, 1938 - (int)started.Elapsed.TotalSeconds) : clock.Left;
            timerText.Text = Clock.Timer(left);
            caption.Text = preview ? "第一节课 · 距下课" : clock.Current.Kind == "tomato" ? "本次自习剩余时间" : clock.Current.Name + " · 距下课";
            if (attendance)
            {
                title.Text = "已迟到 · 尚未签到";
                message.Text = "现在签到记为迟到，下课仍未签到记为旷课。";
                return;
            }
            bool manual = warningHandle == IntPtr.Zero;
            clock.Intercepting = !preview && !manual && IsWindowVisible(warningHandle) && !IsIconic(warningHandle) && SameWindow();
            if (clock.Intercepting) ShowWindowAsync(warningHandle, 6);
            title.Text = name + (preview ? " · 专注期间受限 · 预览" : manual ? " · 申请临时放行" : " · 专注期间受限");
            message.Text = preview ? "预览不会限制应用或记录分心。" : manual ? "放行期间暂停计时，下课后自动解除限制。" :
                clock.Intercepting ? "专注计时已暂停，返回学习后继续。" : "已隐藏应用，今天已专注 " + Clock.Duration(clock.Today.Seconds) + "。";
            if (requested is { } start)
            {
                int n = Math.Max(0, (int)Math.Ceiling(30 - (started.Elapsed - start).TotalSeconds));
                allow.IsEnabled = n == 0;
                allow.Content = n > 0 ? $"请等待 {n} 秒" : left < 300 ? "放行至下课" : "放行 5 分钟";
            }
        };
        warnTick(); w.Show(); w.Activate();
    }
}
