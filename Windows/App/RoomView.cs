namespace Study58;

partial class MainWindow
{
    RoomClient? room;
    bool busyRoom, joining, offline;
    DateTime nextBeat, readAt, retry;
    string signature = "", nick = "", roomName = "", invite = "";
    int failures;
    readonly Dictionary<string, DateTime> cooldown = [];
    void ConfigureRoom()
    {
        var cfg = JsonSerializer.Deserialize<Config>(File.ReadAllText(Asset("RoomConfig.json")))!;
        Identity? token = null;
        try { if (store.Get("room") is { Length: > 0 } value) token = JsonSerializer.Deserialize<Identity>(Store.Unseal(value)); } catch { s.Joined = false; }
        room = new(cfg, token, t => store.Put("room", Store.Seal(JsonSerializer.Serialize(t))));
    }
    string RoomSummary()
    {
        if (room?.Current is not { Id: not null } view) return s.Joined ? "正在连接自习室" : "";
        int n = view.Members.Count(m => m.Id != view.Me && m.Mode(room.Now) == "studying");
        return view.Name + "  ·  " + (offline ? "连接中断" : $"{n} 位同学正在学习");
    }
    void ShowRoom(Snapshot? result)
    {
        if (result == null) return;
        if (result.Cheers.Length > 0) Notice("👏  " + string.Join("、", result.Members.Where(m => result.Cheers.Contains(m.Id)).Select(m => m.Nick)) + " 为你加油！");
        if (s.Joined != (result.Id != null))
        {
            s.Joined = result.Id != null; s.Paused = false; s.PendingHide = false; signature = ""; Save();
            if (page == 0) Render();
        }
        if (page == 1) Render();
    }
    async Task PulseRoom()
    {
        if (!s.Joined || busyRoom || room == null || closing) return;
        var now = DateTime.UtcNow;
        if (now < retry) return;
        string sig = clock.Session + "|" + clock.Current.Kind + "|" + clock.Current.End + "|" + (clock.TrackingPaused || clock.AwaitingSeat);
        bool send = !s.Paused && room.Current?.Id != null && (sig != signature || now >= nextBeat);
        double age = (now - readAt).TotalSeconds;
        if (!s.PendingHide && !send && age < (room.Live || page != 1 || !IsVisible ? 30 : 5) && (!room.Dirty || age < .8)) return;
        busyRoom = true;
        try
        {
            if (s.PendingHide)
            {
                try { await room.Call("presence"); } catch (InvalidOperationException e) when (e.Message == "已离开自习室") { }
                s.PendingHide = false; Save();
            }
            room.Dirty = false;
            var result = await room.Call("sync", send && !s.Paused ? new { beat = clock.Beat() } : new { });
            if (closing) return;
            if (send) { signature = sig; nextBeat = now.AddSeconds(15); }
            readAt = now; failures = 0; offline = false; ShowRoom(result);
        }
        catch (Exception e)
        {
            retry = DateTime.UtcNow.AddSeconds(Math.Min(60, Math.Pow(2, Math.Min(++failures, 6))));
            offline = true; if (page == 1) { Render(); if (failures == 1) Notice(e is InvalidOperationException ? e.Message : "已断开，将自动重连"); }
        }
        finally { busyRoom = false; }
    }
    async Task Act(string path, object payload, string? cheer = null)
    {
        if (room == null) return;
        if (busyRoom) { Notice("正在同步，请稍后再试"); return; }
        busyRoom = true;
        try
        {
            var result = await room.Call(path, payload);
            if (closing) return;
            offline = false; failures = 0; retry = DateTime.MinValue;
            if (cheer != null) { cooldown[cheer] = DateTime.UtcNow.AddMinutes(1); Notice("已送出加油"); Render(); }
            if (path is "rooms" or "rooms/join") { invite = ""; roomName = ""; }
            ShowRoom(result);
        }
        catch (Exception e)
        {
            if (e.Message.StartsWith("已经加入过")) { s.Joined = true; Save(); }
            Notice(e is InvalidOperationException ? e.Message : "无法连接自习室，请检查网络。");
        }
        finally { busyRoom = false; }
    }
    void Manage(string op, string prompt, string? target = null)
    {
        if (Confirm(prompt)) _ = Act("rooms/manage", new { action = op, target });
    }
    void Rename()
    {
        var w = Dialog("修改班名", 390, 175); var field = Field(room!.Current!.Name, 290);
        w.Content = Box(Stack(field, Btn("保存", () => { w.Close(); _ = Act("rooms/manage", new { action = "rename", name = field.Text.Trim() }); }, true)));
        w.ShowDialog();
    }
    void ResetIdentity()
    {
        if (busyRoom || !Confirm("重设本机身份后，原座位和房主权限将无法找回。确定继续？")) return;
        room?.Dispose(); store.Put("room", ""); s.Joined = s.Paused = s.PendingHide = false; ConfigureRoom(); Save(); Render();
    }
    void RoomView()
    {
        if (room == null) return;
        if (room.Current is not { Id: not null } v)
        {
            Add(Hero(Stack(Teacher(true), Txt("和同学一起，坐下来学习。", 22, true, Brushes.White), Txt("各自按课表计时，随时看看谁也在自习。", 14, false, Brushes.White)), false, 165));
            if (s.Joined)
            {
                Add(Box(Row(Txt(offline ? "连接中断，正在重试" : "正在找回座位…"), Btn("立即重试", () => { retry = DateTime.MinValue; readAt = DateTime.MinValue; }), Btn("重设身份", ResetIdentity)))); return;
            }
            var n = Field(nick, 220, "同学们看到的名字"); var text = Field(joining ? invite : roomName, 220, joining ? "输入 8 位邀请码" : "例如 高三一班");
            n.TextChanged += (_, _) => nick = n.Text; text.TextChanged += (_, _) => { if (joining) invite = text.Text; else roomName = text.Text; };
            var agree = Toggle("我同意向本班共享昵称、学习状态、剩余时间和今日专注时长。", false, _ => { });
            var submit = Btn(joining ? "加入自习室" : "创建自习室", () =>
            {
                if (agree.IsChecked != true) { Notice("请先确认共享范围"); return; }
                if (string.IsNullOrWhiteSpace(n.Text) || string.IsNullOrWhiteSpace(text.Text)) { Notice("请填好昵称和班名或邀请码"); return; }
                if (joining) _ = Act("rooms/join", new { nickname = n.Text.Trim(), code = text.Text.Trim().ToUpperInvariant() });
                else _ = Act("rooms", new { nickname = n.Text.Trim(), name = text.Text.Trim() });
            }, true);
            Add(Box(Stack(Tabs(["创建自习室", "加入自习室"], joining ? 1 : 0, i => { joining = i == 1; Render(); }),
             Row(Stack(Txt("我的昵称"), n), Stack(Txt(joining ? "八位邀请码" : "班级名称"), text)), agree,
             Txt("不上传课名、任务或应用记录。身份绑定本机，换设备需重新加入。", 13, false, muted), Row(submit)), 22));
            Add(Box(Txt("Study58   ·   已内置联机配置", 13, false, green)));
            return;
        }
        var tools = Row();
        if (room.Owner)
        {
            if (room.Invite is string code) tools.Children.Add(Btn("复制邀请码 · " + code, () => { Clipboard.SetText(code); Notice("邀请码已复制"); }, true));
            tools.Children.Add(Btn("改名", Rename)); tools.Children.Add(Btn(room.Invite == null ? "生成邀请码" : "重置邀请码", () => Manage("rotate", "原邀请码将失效，继续吗？")));
            tools.Children.Add(Btn("解散", () => Manage("disband", "确定解散班级并移除所有座位吗？")));
        }
        else tools.Children.Add(Btn("退出班级", () => { if (Confirm("确定退出自习室？")) _ = Act("rooms/leave", new { }); }));
        Add(Pair(Txt(v.Name + "   " + v.Members.Length + " / 50", 18, true), tools));
        Add(Pair(Live(() => offline ? "连接中断，正在重试" : s.Paused ? "● 已暂停共享" : room.Live ? "● 实时连接 · 正在共享" : "● 定时同步 · 正在共享", 13, green),
          Btn(s.Paused ? "恢复共享" : "暂停共享", () => { s.Paused = !s.Paused; if (s.Paused) s.PendingHide = true; retry = DateTime.MinValue; signature = ""; Save(); Render(); _ = PulseRoom(); })));
        AttendanceCard();
        int Count(string mode) => v.Members.Count(m => m.Mode(room.Now) == mode);
        Add(Hero(Stack(Teacher(true), Live(() => $"{v.Members.Length - Count("offline")} 人在线     {Count("studying")} 人学习     {Count("resting")} 人休息     {Count("away")} 人暂离", 16, Brushes.White, true)), false, 142));
        var seats = new System.Windows.Controls.Primitives.UniformGrid { Columns = 3 };
        for (int i = 1; i <= v.Members.Max(x => x.Seat); i++)
        {
            var m = v.Members.FirstOrDefault(p => p.Seat == i);
            if (m == null) { seats.Children.Add(Box(Txt(i + " 号空座", 14, false, muted))); continue; }
            bool mine = m.Id == v.Me;
            string Mode() => mine && s.Paused ? "offline" : m.Mode(room.Now);
            var title = Txt(m.Nick + (mine ? "（我）" : ""), 16, true);
            var top = Stack(title, Txt($"{m.Seat:00} 号座位" + (m.Id == v.Owner ? " · 房主" : ""), 12, false, muted));
            if (room.Owner && !mine)
            {
                var manage = Btn("···", () =>
                {
                    var w = Dialog("座位管理", 350, 230); w.Owner = this; w.WindowStartupLocation = WindowStartupLocation.CenterOwner; w.SizeToContent = SizeToContent.Height;
                    var transfer = Btn("转让房主", () => { w.Close(); Manage("transfer", "将房主转给 " + m.Nick + "？", m.Id); });
                    var kick = Btn("移出班级", () => { w.Close(); Manage("remove", "移除 " + m.Nick + " 并重置邀请码？", m.Id); });
                    var cancel = Btn("取消", w.Close); cancel.IsCancel = true;
                    w.Content = Box(Stack(Txt(m.Nick, 17, true), transfer, kick, cancel)); w.ShowDialog();
                }); manage.ToolTip = "管理座位";
                top = Stack(Pair(top, manage));
            }
            var mode = Txt("", 14, true); var total = Txt("", 13, false, muted);
            var clap = Btn("加油", () => _ = Act("cheers", new { target = m.Id }, m.Id));
            void Refresh()
            {
                string kind = Mode(); mode.Foreground = kind switch { "studying" => blue, "resting" => green, "away" => Brushes.DarkOrange, _ => muted };
                mode.Text = kind switch { "studying" => "● 学习中", "resting" => "● 休息中", "away" => "● 暂离", _ => "○ 离线" };
                total.Text = kind == "offline" ? "今日 —" : "今日 " + Clock.Duration(m.Total ?? 0);
                clap.Visibility = mine || kind == "offline" ? Visibility.Collapsed : Visibility.Visible;
                clap.IsEnabled = !s.Paused && !offline && cooldown.GetValueOrDefault(m.Id) < DateTime.UtcNow;
            }
            Refresh(); updates.Add(Refresh);
            var card = Box(Stack(top, Pair(mode, Live(() => Mode() is "studying" or "resting" && m.End is { } end ? Clock.Timer((int)Math.Ceiling((end - room.Now).TotalSeconds)) : "—", 20, ink, true)), Pair(total, clap)), 12);
            if (mine) { card.BorderBrush = blue; card.BorderThickness = new(1.5); }
            seats.Children.Add(card);
        }
        Add(seats);
    }
}
