global using System;
global using System.Collections.Generic;
global using System.Diagnostics;
global using System.IO;
global using System.Linq;
global using System.Net.Http;
global using System.Text;
global using System.Text.Json;
global using System.Threading;
global using System.Threading.Tasks;
global using System.Windows;
global using System.Windows.Controls;
global using System.Windows.Media;
global using System.Windows.Media.Imaging;
global using System.Windows.Threading;
global using Microsoft.Win32;
global using Forms = System.Windows.Forms;
global using Button = System.Windows.Controls.Button;
global using Clock = Study58.Clock;
using System.Runtime.InteropServices;
using System.Security.Cryptography;
using Microsoft.Data.Sqlite;

namespace Study58;

static class Program
{
    [STAThread]
    static void Main(string[] args)
    {
        if (args.Length == 2 && args[0] == "--finish-portable" && int.TryParse(args[1], out int parent))
        {
            try { MainWindow.FinishPortable(parent); } catch (Exception e) { MessageBox.Show(e.Message, "58做题家更新"); }
            return;
        }
        using var single = new Mutex(true, @"Local\Study58Desktop", out var first);
        using var signal = new EventWaitHandle(false, EventResetMode.AutoReset, @"Local\Study58Show");
        if (!first) { signal.Set(); return; }
        try
        {
            var app = new Application { ShutdownMode = ShutdownMode.OnExplicitShutdown };
            var window = new MainWindow();
            var listener = ThreadPool.RegisterWaitForSingleObject(signal, (_, _) => window.Dispatcher.InvokeAsync(() => window.Open(0)), null, -1, false);
            if (!args.Contains("--tray")) window.Show();
            app.Run(); listener.Unregister(null);
        }
        catch (Exception e) { MessageBox.Show("58做题家运行遇到问题\n" + e.Message, "58做题家"); }
    }
}
sealed class Store : IDisposable
{
    readonly SqliteConnection db;
    public Store()
    {
        SQLitePCL.raw.SetProvider(new SQLitePCL.SQLite3Provider_winsqlite3());
        string folder = Path.Combine(Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData), "Study58");
        Directory.CreateDirectory(folder);
        db = new(new SqliteConnectionStringBuilder { DataSource = Path.Combine(folder, "clock.sqlite") }.ToString());
        db.Open(); using var cmd = db.CreateCommand(); cmd.CommandText = "CREATE TABLE IF NOT EXISTS kv(k TEXT PRIMARY KEY, v TEXT NOT NULL)"; cmd.ExecuteNonQuery();
    }
    public string? Get(string key) { using var cmd = db.CreateCommand(); cmd.CommandText = "SELECT v FROM kv WHERE k=$k"; cmd.Parameters.AddWithValue("$k", key); return cmd.ExecuteScalar() as string; }
    public void Put(string key, string value) { using var cmd = db.CreateCommand(); cmd.CommandText = "INSERT OR REPLACE INTO kv VALUES($k,$v)"; cmd.Parameters.AddWithValue("$k", key); cmd.Parameters.AddWithValue("$v", value); cmd.ExecuteNonQuery(); }
    public static string Seal(string raw) => Convert.ToBase64String(ProtectedData.Protect(Encoding.UTF8.GetBytes(raw), null, DataProtectionScope.CurrentUser));
    public static string Unseal(string raw) => Encoding.UTF8.GetString(ProtectedData.Unprotect(Convert.FromBase64String(raw), null, DataProtectionScope.CurrentUser));
    public void Dispose() => db.Dispose();
}
partial class MainWindow : Window
{
    static string Asset(string file) => Path.Combine(AppContext.BaseDirectory, "Data", file);
    readonly Store store = new();
    readonly State s;
    readonly Clock clock;
    readonly Forms.NotifyIcon tray = new();
    readonly DispatcherTimer timer = new() { Interval = TimeSpan.FromMilliseconds(500) };
    readonly HashSet<string> suspensions = [];
    DateTime lastSave;
    bool closing;
    string? dismissedAttendance;
    Window? warning, mini;
    string? warningPath;
    IntPtr warningHandle;
    string lastSession = "";
    bool reportClick;
    public MainWindow()
    {
        Title = "58做题家"; Width = 1050; Height = 770; MinWidth = 880; MinHeight = 640; WindowStartupLocation = WindowStartupLocation.CenterScreen;
        FontFamily = new FontFamily("Microsoft YaHei UI, Segoe UI"); FontSize = 14; UseLayoutRounding = true;
        Icon = BitmapFrame.Create(new Uri(Asset("Study58.ico")));
        string? raw = store.Get("state");
        s = raw == null ? State.New(Asset("default-schedule.json")) : JsonSerializer.Deserialize<State>(raw, State.Json) ?? throw new InvalidDataException();
        clock = new(s); clock.Tick(DateTimeOffset.Now);
        if (raw == null) FindDefaults();
        SourceInitialized += (_, _) => ApplyTitleBar(this);
        _ = Task.Run(CleanDownloads);
        ConfigureRoom();
        Layout();
        tray.Icon = new System.Drawing.Icon(Asset("Study58.ico")); tray.Text = Title;
        var menu = new Forms.ContextMenuStrip();
        menu.Items.Add("今日专注", null, (_, _) => Open(0)); menu.Items.Add("线上自习室", null, (_, _) => Open(1)); menu.Items.Add("我的课表", null, (_, _) => Open(2)); menu.Items.Add("偏好设置", null, (_, _) => Open(5)); menu.Items.Add("退出", null, (_, _) => Quit());
        tray.ContextMenuStrip = menu; tray.MouseClick += (_, e) => { if (e.Button == Forms.MouseButtons.Left) Popup(); };
        tray.BalloonTipClicked += (_, _) => Open(reportClick ? 4 : 0); tray.Visible = true;
        Closing += (_, e) => { if (!closing) { e.Cancel = true; Hide(); Save(); } };
        SystemEvents.SessionSwitch += SessionChanged; SystemEvents.PowerModeChanged += PowerChanged;
        SystemEvents.UserPreferenceChanged += (_, e) => Dispatcher.InvokeAsync(() => { if (!closing && dark != IsDark()) Layout(); });
        Activated += (_, _) => { if ((DateTime.UtcNow - lastCalendar).TotalSeconds > 30) _ = SyncCalendar(); };
        Application.Current.SessionEnding += (_, _) => { Save(); closing = true; tray.Dispose(); };
        timer.Tick += (_, _) => Tick(); timer.Start(); Dispatcher.InvokeAsync(() => Tick());
    }
    void SessionChanged(object sender, SessionSwitchEventArgs e)
    {
        if (e.Reason is SessionSwitchReason.SessionLock or SessionSwitchReason.SessionUnlock) Suspend("lock", e.Reason == SessionSwitchReason.SessionLock);
        if (e.Reason is SessionSwitchReason.ConsoleDisconnect or SessionSwitchReason.ConsoleConnect) Suspend("console", e.Reason == SessionSwitchReason.ConsoleDisconnect);
        if (e.Reason is SessionSwitchReason.RemoteDisconnect or SessionSwitchReason.RemoteConnect) Suspend("remote", e.Reason == SessionSwitchReason.RemoteDisconnect);
    }
    void PowerChanged(object sender, PowerModeChangedEventArgs e) { if (e.Mode != PowerModes.StatusChange) Suspend("power", e.Mode == PowerModes.Suspend); }
    void Suspend(string key, bool on) => Dispatcher.InvokeAsync(() =>
    {
        if (closing) return;
        if (on) suspensions.Add(key); else suspensions.Remove(key);
        Tick(true); Save(); if (!on) _ = SyncCalendar();
    });
    void Save()
    {
        try { store.Put("state", JsonSerializer.Serialize(s, State.Json)); lastSave = DateTime.UtcNow; }
        catch { Notice("本地保存失败，请检查磁盘空间。"); }
    }
    void Changed() { Tick(true); Save(); Render(); }
    void Tick(bool reload = false)
    {
        if (closing) return;
        var previous = clock.Current; string oldDay = clock.Day;
        clock.Tick(DateTimeOffset.Now, suspensions.Count > 0, reload);
        bool changed = lastSession != clock.Session;
        if (changed || clock.Away)
        {
            Dismiss();
            if (changed)
            {
                if (oldDay != clock.Day) { reportDate = DateTime.Today; lastCalendar = DateTime.MinValue; }
                if (!clock.Away && lastSession != "" && clock.Sec - clock.Current.Start < 5)
                {
                    if (clock.Current.Focus) Notify(clock.Current.Name, clock.AwaitingSeat
                        ? clock.Current.Range + "  ·  请签到落座" + (clock.Current.Name == "早读" ? "，记得背单词" : "")
                        : "开始专注 · " + clock.Current.Range);
                    else if (previous.Focus) Notify("下课了", clock.Current.Name);
                    else if (clock.Current.Kind != "free") Notify(clock.Current.Name, clock.Current.Name == "跑操" ? "离开屏幕，起来活动一下" : clock.Current.Name == "熄灯" ? "今日专注 " + Clock.Duration(clock.Today.Seconds) : clock.Current.Range);
                }
                lastSession = clock.Session; Save();
                if (page is 0 or 1 or 4) Render();
            }
        }
        if (!clock.Away)
        {
            var next = clock.Line.FirstOrDefault(x => x.Focus && x.Start > clock.Sec);
            if (next != null && next.Start - clock.Sec <= 60 && clock.Today.Notices.Add("pre" + next.Start)) Notify("即将上课", next.Name + " · " + Clock.HM(next.Start));
            var final = clock.Line.LastOrDefault(x => x.Focus);
            if (final != null && clock.Sec >= final.End && clock.Sec - final.End < 60 && clock.Today.Notices.Add("report")) Notify("今日学习报告", "专注 " + Clock.Duration(clock.Today.Seconds) + " · 完成 " + clock.Today.Percent + "%", true);
            CheckFront();
            if (warning == null && clock.Overdue && dismissedAttendance != clock.Session)
                Warn("", IntPtr.Zero, attendance: true);
            if (s.AutomaticUpdates && DateTime.UtcNow >= nextCheck) _ = CheckRelease();
            if ((DateTime.UtcNow - lastCalendar).TotalMinutes >= 5) _ = SyncCalendar();
        }
        string label = (clock.Away || clock.Intercepting ? "已暂停" : clock.AwaitingSeat ? (clock.Overdue ? "迟到 · " : "待签到 · ") + clock.Current.Name : clock.Current.Name) + "  " + Clock.Timer(clock.Left);
        tray.Text = label.Length > 60 ? label[..60] : label;
        foreach (var fn in updates.ToArray()) fn();
        miniTick?.Invoke(); warnTick?.Invoke();
        if ((DateTime.UtcNow - lastSave).TotalSeconds >= 10) Save();
        _ = PulseRoom();
    }
    void Notify(string title, string msg, bool report = false)
    {
        if (s.Bell) { if (clock.Current.Focus) System.Media.SystemSounds.Asterisk.Play(); else System.Media.SystemSounds.Exclamation.Play(); }
        if (s.Alerts) { reportClick = report; tray.ShowBalloonTip(4500, title, msg, Forms.ToolTipIcon.Info); }
    }
    async void Quit()
    {
        if (closing) return; closing = true; downloading?.Cancel(); timer.Stop(); Save(); Dismiss(); mini?.Close(); tray.Visible = false; tray.Dispose();
        if (s.Joined && !s.Paused && room != null) try { await Task.WhenAny(room.Call("presence"), Task.Delay(1200)); } catch { }
        room?.Dispose(); store.Dispose(); Application.Current.Shutdown();
    }
    [DllImport("user32.dll")] static extern IntPtr GetForegroundWindow();
    [DllImport("user32.dll")] static extern uint GetWindowThreadProcessId(IntPtr h, out uint id);
    [DllImport("user32.dll")] static extern bool ShowWindowAsync(IntPtr h, int cmd);
    [DllImport("user32.dll")] static extern bool IsIconic(IntPtr h);
    [DllImport("user32.dll")] static extern bool IsWindow(IntPtr h);
    static bool AllowedTarget(string path)
    {
        var name = Path.GetFileNameWithoutExtension(path).ToLowerInvariant();
        return !new[] { "study58", "explorer", "applicationframehost", "systemsettings", "shellexperiencehost", "searchhost", "taskmgr", "consent", "dwm", "winlogon", "credentialuibroker", "startmenuexperiencehost", "lockapp" }.Contains(name)
          && !path.StartsWith(Environment.GetFolderPath(Environment.SpecialFolder.Windows) + @"\", StringComparison.OrdinalIgnoreCase);
    }
    void FindDefaults()
    {
        foreach (var p in new[] { Environment.GetFolderPath(Environment.SpecialFolder.ProgramFilesX86), Environment.GetFolderPath(Environment.SpecialFolder.ProgramFiles), Environment.GetFolderPath(Environment.SpecialFolder.LocalApplicationData) })
            foreach (var rel in new[] { @"Steam\steam.exe", @"Douyin\Douyin.exe", @"Programs\Douyin\Douyin.exe", @"Epic Games\Launcher\Portal\Binaries\Win64\EpicGamesLauncher.exe" })
            {
                var path = Path.Combine(p, rel); if (File.Exists(path) && !s.Blocked.Contains(path)) s.Blocked.Add(path);
            }
    }
    string? ForegroundPath(IntPtr h)
    {
        try
        {
            GetWindowThreadProcessId(h, out var pid); if (pid == 0 || pid == Environment.ProcessId) return null;
            using var proc = Process.GetProcessById((int)pid); return proc.MainModule?.FileName;
        }
        catch { return null; }
    }
    [DllImport("dwmapi.dll")]
    static extern int DwmSetWindowAttribute(IntPtr window, int attribute, ref int value, int size);
    void ApplyTitleBar(Window w)
    {
        var hwnd = new System.Windows.Interop.WindowInteropHelper(w).Handle;
        if (hwnd == IntPtr.Zero || w.WindowStyle == WindowStyle.None) return;
        int value = dark ? 1 : 0;
        _ = DwmSetWindowAttribute(hwnd, 20, ref value, sizeof(int));
    }

    void CheckFront()
    {
        if (!clock.Current.Focus || s.Blocked.Count == 0) return;
        var h = GetForegroundWindow();
        if (h == IntPtr.Zero) return;
        string? path = ForegroundPath(h);
        if (path == null || !AllowedTarget(path) || !s.Blocked.Contains(path, StringComparer.OrdinalIgnoreCase)
            || string.Equals(s.Pass?.Path, path, StringComparison.OrdinalIgnoreCase)) return;
        ShowWindowAsync(h, 6);
        if (warning != null && string.Equals(warningPath, path, StringComparison.OrdinalIgnoreCase))
        {
            warningHandle = h;
            warning.Activate();
            return;
        }
        string name = Path.GetFileNameWithoutExtension(path);
        var attempts = clock.Today.Attempts;
        attempts[name] = attempts.GetValueOrDefault(name) + 1;
        Save();
        Warn(path, h);
    }

    void Dismiss() => warning?.Close();
    Action? warnTick, miniTick;
}
