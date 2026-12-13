using System.Net.Http.Json;
using System.Net.WebSockets;
using System.Text.Json;
using System.Text.RegularExpressions;
namespace Study58;

public record Config(string url, string key);
public record Identity(string Access, string Refresh, DateTimeOffset Expires, string? Code = null, string? Room = null);
public record Person(string Id, string Nick, int Seat, string Status, DateTimeOffset? End, int? Total, DateTimeOffset? Seen)
{
    public string Mode(DateTimeOffset now) => Seen == null || now - Seen >= TimeSpan.FromSeconds(45) ? "offline" : End <= now ? "away" : Status;
}
public record Snapshot(string Me, string? Id, string Name, string? Owner, Person[] Members, string[] Cheers, DateTimeOffset Time)
{
    public static Snapshot Parse(JsonElement j)
    {
        var room = j.GetProperty("room");
        string? Get(string k) => room.ValueKind == JsonValueKind.Null ? null : room.GetProperty(k).GetString();
        var people = j.GetProperty("members").EnumerateArray().Select(x =>
        {
            bool arr = x.ValueKind == JsonValueKind.Array;
            JsonElement V(int n, string k) => arr ? x[n] : x.GetProperty(k);
            DateTimeOffset? Date(JsonElement el) => el.ValueKind == JsonValueKind.Null ? null : arr ? DateTimeOffset.FromUnixTimeSeconds(el.GetInt64()) : el.GetDateTimeOffset();
            return new Person(V(0, "id").GetString()!, V(1, "nickname").GetString()!, V(2, "seat").GetInt32(), V(3, "status").GetString()!, Date(V(4, "endsAt")), V(5, "todayFocusSeconds").Deserialize<int?>(), Date(V(6, "seenAt")));
        }).ToArray();
        return new(j.GetProperty("me").GetString()!, Get("id"), Get("name") ?? "", Get("ownerId"), people, j.GetProperty("cheers").Deserialize<string[]>()!, j.GetProperty("serverTime").GetDateTimeOffset());
    }
}
public class RoomClient : IDisposable
{
    readonly HttpClient http = new(new HttpClientHandler { AllowAutoRedirect = false, UseCookies = false }) { Timeout = TimeSpan.FromSeconds(12) };
    readonly SemaphoreSlim gate = new(1, 1);
    readonly Config cfg;
    readonly Action<Identity> save;
    Identity? user;
    public string? Invite => user?.Code;
    public Snapshot? Current { get; private set; }
    public bool Owner => Current?.Id != null && Current.Me == Current.Owner;
    public TimeSpan Offset { get; private set; }
    public DateTimeOffset Now => DateTimeOffset.UtcNow + Offset;
    public volatile bool Dirty, Live;
    CancellationTokenSource? stop;
    string? channel;
    public RoomClient(Config config, Identity? identity, Action<Identity> persist)
    {
        if (!Regex.IsMatch(config.url, @"^https://[a-z0-9-]+\.supabase\.co\z") || !config.key.StartsWith("sb_publishable_")) throw new Exception("联机配置无效");
        cfg = config; user = identity; save = persist;
    }
    static string Explain(string? e) => e switch
    {
        "invalid_name" => "昵称限 1–16 字，班名限 1–24 字",
        "invalid_code" => "邀请码无效或已重置",
        "already_joined" => "已经加入过班级，请刷新",
        "full" => "自习室已满",
        "transfer_first" => "请先转让房主",
        "forbidden" => "只有房主可以操作",
        "slow_down" => "请稍后再试",
        "invalid_target" => "同学已离开",
        "not_member" => "已离开自习室",
        "refresh_token_not_found" => "登录已过期，请重置身份",
        "anonymous_provider_disabled" => "匿名登录未开启",
        _ => "服务暂时不可用，请重试"
    };
    async Task<JsonElement> Send(string url, HttpMethod method, object? data, bool auth, bool retry = true)
    {
        using var req = new HttpRequestMessage(method, cfg.url + url);
        req.Headers.Add("apikey", cfg.key);
        if (auth) req.Headers.Authorization = new("Bearer", user!.Access);
        if (data != null) req.Content = JsonContent.Create(data, options: new JsonSerializerOptions());
        using var res = await http.SendAsync(req);
        if ((int)res.StatusCode == 401 && retry && auth) { await Login(true, false); return await Send(url, method, data, true, false); }
        var json = await res.Content.ReadFromJsonAsync<JsonElement>();
        if (!res.IsSuccessStatusCode)
        {
            string? e = json.TryGetProperty("error_code", out var c) ? c.GetString() : json.TryGetProperty("error", out var p) ? p.GetString() : null;
            throw new InvalidOperationException(Explain(e));
        }
        return json;
    }
    async Task Login(bool force, bool signup)
    {
        if (user == null && !signup) throw new InvalidOperationException("本机身份不可用，请重置身份后加入");
        if (!force && user?.Expires > DateTimeOffset.UtcNow.AddSeconds(90)) return;
        var j = await Send("/auth/v1/" + (user == null ? "signup" : "token?grant_type=refresh_token"), HttpMethod.Post, user == null ? new { } : new { refresh_token = user.Refresh }, false);
        user = new(j.GetProperty("access_token").GetString()!, j.GetProperty("refresh_token").GetString()!, DateTimeOffset.UtcNow.AddSeconds(j.GetProperty("expires_in").GetInt32()), user?.Code, user?.Room); save(user);
    }
    public async Task<Snapshot?> Call(string path, object? data = null)
    {
        await gate.WaitAsync();
        try
        {
            await Login(false, path is "rooms" or "rooms/join");
            var j = await Send(path == "sync" ? "/rest/v1/rpc/study58_sync" : "/functions/v1/study-room/v1/" + path, path == "presence" ? HttpMethod.Delete : HttpMethod.Post, data, true);
            if (path == "cheers" || path == "presence") return null;
            var s = Snapshot.Parse(j); Current = s; Offset = s.Time - DateTimeOffset.UtcNow;
            string? code = Owner ? (j.TryGetProperty("inviteCode", out var inv) ? inv.GetString() : s.Id == user!.Room ? user.Code : null) : null;
            if (user!.Room != s.Id || user.Code != code) { user = user with { Room = s.Id, Code = code }; save(user); }
            Connect(s.Id, user.Access);
            return s;
        }
        finally { gate.Release(); }
    }
    void Connect(string? room, string token)
    {
        string? id = room == null ? null : room + token;
        if (channel == id) return;
        stop?.Cancel(); channel = id; Live = false;
        if (room == null) return;
        stop = new(); var ct = stop.Token;
        _ = Task.Run(async () =>
        {
            while (!ct.IsCancellationRequested)
            {
                try
                {
                    using var ws = new ClientWebSocket();
                    using var timeout = CancellationTokenSource.CreateLinkedTokenSource(ct);
                    timeout.CancelAfter(TimeSpan.FromSeconds(40));
                    await ws.ConnectAsync(new Uri("wss://" + new Uri(cfg.url).Host + "/realtime/v1/websocket?apikey=" + cfg.key + "&vsn=1.0.0"), timeout.Token);
                    var topic = "realtime:study58:" + room;
                    Task Write(object x) => ws.SendAsync(new ArraySegment<byte>(JsonSerializer.SerializeToUtf8Bytes(x)), WebSocketMessageType.Text, true, timeout.Token);
                    await Write(new { topic, @event = "phx_join", @ref = "1", join_ref = "1", payload = new { access_token = token, config = new { @private = true, broadcast = new { ack = false, self = false }, presence = new { key = "", enabled = false }, postgres_changes = Array.Empty<string>() } } });
                    async Task Ping()
                    {
                        try { int n = 1; while (!timeout.IsCancellationRequested) { await Task.Delay(20000, timeout.Token); await Write(new { topic = "phoenix", @event = "heartbeat", payload = new { }, @ref = (++n).ToString() }); } }
                        catch { try { timeout.Cancel(); } catch { } }
                    }
                    var ping = Ping();
                    try
                    {
                        var buf = new byte[65536];
                        while (!timeout.IsCancellationRequested)
                        {
                            var result = await ws.ReceiveAsync(new ArraySegment<byte>(buf), timeout.Token);
                            if (result.MessageType != WebSocketMessageType.Text || !result.EndOfMessage) break;
                            var r = JsonSerializer.Deserialize<JsonElement>(buf.AsSpan(0, result.Count));
                            var e = r.GetProperty("event").GetString();
                            if (e is "phx_error" or "phx_close") break;
                            if (e == "phx_reply")
                            {
                                if (r.GetProperty("payload").GetProperty("status").GetString() != "ok") break;
                                timeout.CancelAfter(TimeSpan.FromSeconds(40));
                                if (r.GetProperty("topic").GetString() == topic && !ct.IsCancellationRequested) { Live = true; Dirty = true; }
                            }
                            if (e == "broadcast" && r.GetProperty("topic").GetString() == topic) Dirty = true;
                        }
                    }
                    finally { timeout.Cancel(); await ping; }
                }
                catch { }
                if (ct.IsCancellationRequested) break;
                Live = false;
                try { await Task.Delay(15000, ct); } catch { break; }
            }
        });
    }
    public void Dispose() { stop?.Cancel(); http.Dispose(); }
}
