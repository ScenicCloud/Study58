using System.Text.Json;
using System.Text.Json.Serialization;
using Ical.Net.DataTypes;

namespace Study58;

public record Slot
{
    public string Id { get; set; } = Guid.NewGuid().ToString("N");
    public string Name { get; set; } = "";
    public int Start { get; set; }
    public int End { get; set; }
    public string Kind { get; set; } = "study";
    public int[] Days { get; set; } = [1, 2, 3, 4, 5];
    public bool Enabled { get; set; } = true;
    [JsonIgnore] public bool Focus => Kind is "study" or "course" or "tomato";
    [JsonIgnore] public int Priority => Kind == "leave" ? 4 : Id.StartsWith("cal-") ? 3 : Kind == "course" ? 2 : 1;
    [JsonIgnore] public string Range => $"{Clock.HM(Start)} – {Clock.HM(End)}";
}
public record Attendance(string Session, string Title, int Scheduled, int End, int? Arrival, int? Seat)
{
    public static int Deadline(int start, int end) => start + Math.Min(300, Math.Max(1, (end - start) / 2));
    [JsonIgnore] public bool OnTime => Arrival < Deadline(Scheduled, End);
    [JsonIgnore] public string Status => Arrival == null ? "旷课" : OnTime ? "准时" : "迟到";
    [JsonIgnore] public string Time => Arrival is int sec ? $"{Clock.HM(sec)}:{sec % 60:00}" : "";
}
public class Stats
{
    public Dictionary<string, Attendance> Attendance { get; set; } = new();
    public Dictionary<string, int> Spent { get; set; } = new();
    public Dictionary<string, int> Plan { get; set; } = new();
    public Dictionary<string, int> Attempts { get; set; } = new();
    public List<TaskResult> Tasks { get; set; } = [];
    public int Passes { get; set; }
    public HashSet<string> Notices { get; set; } = new();
    [JsonIgnore] public int Seconds => Spent.Values.Sum();
    [JsonIgnore] public int Planned => Plan.Values.Sum();
    [JsonIgnore] public int Complete => Plan.Count(x => Spent.GetValueOrDefault(x.Key) >= x.Value - 2);
    [JsonIgnore] public int Percent => Planned == 0 ? 0 : 100 * Seconds / Planned;
}
public record TaskResult(string Title, bool Done);
public record Assignment(string Id, string Title, string Session);
public record Permit(string Path, string Session, long End);
public enum Appearance { System, Light, Dark }
public class State
{
    public bool AutomaticUpdates { get; set; } = true;
    public Appearance Theme { get; set; }
    public bool UsesDark(bool systemDark) => Theme switch
    {
        Appearance.Dark => true,
        Appearance.Light => false,
        _ => systemDark
    };
    public List<Slot> Slots { get; set; } = [];
    public Dictionary<string, List<Slot>> Overrides { get; set; } = new();
    public Dictionary<string, List<Slot>> Calendar { get; set; } = new();
    public Dictionary<string, Stats> History { get; set; } = new();
    public string Source { get; set; } = "";
    public string LastSync { get; set; } = "";
    public bool CalendarOn { get; set; }
    public List<string> Blocked { get; set; } = [];
    public List<string> Known { get; set; } = [];
    public int Teacher { get; set; }
    public bool Bell { get; set; } = true;
    public bool Alerts { get; set; } = true;
    public Assignment? Task { get; set; }
    public List<Assignment> Pending { get; set; } = [];
    public string ManualDay { get; set; } = "";
    public int Manual { get; set; } = -1;
    public Attendance? PendingAttendance { get; set; }
    public Permit? Pass { get; set; }
    public bool Paused { get; set; }
    public bool PendingHide { get; set; }
    public bool Joined { get; set; }
    public static readonly JsonSerializerOptions Json = new(JsonSerializerDefaults.Web);
    public static State New(string path) => new() { Slots = JsonSerializer.Deserialize<List<Slot>>(File.ReadAllText(path), Json)! };
    public List<Slot> Today(string day)
    {
        if (!Overrides.TryGetValue(day, out var list)) Overrides[day] = list = [];
        return list;
    }
    public List<Slot> Entries(DateTime date, bool overrides = true)
    {
        string d = Clock.Key(date);
        int day = ((int)date.DayOfWeek + 6) % 7 + 1;
        var entries = Slots.Where(s => s.Days.Contains(day)).Concat(CalendarOn ? Calendar.GetValueOrDefault(d) ?? [] : []).ToDictionary(s => s.Id);
        if (overrides && Overrides.TryGetValue(d, out var changes))
            foreach (var s in changes) if (!s.Id.StartsWith("cal-") || entries.ContainsKey(s.Id)) entries[s.Id] = s;
        return entries.Values.OrderBy(s => s.Start).ToList();
    }
    public List<Slot> Timeline(DateTime date)
    {
        var all = Entries(date).Where(s => s.Enabled).OrderByDescending(s => s.Priority).ThenBy(s => s.Start).ThenBy(s => s.Id, StringComparer.Ordinal).ToList();
        var cuts = all.SelectMany(x => new[] { x.Start, x.End }).Append(0).Append(86400).Distinct().Order().ToList();
        var list = new List<Slot>();
        for (int i = 1; i < cuts.Count; i++)
        {
            int a = cuts[i - 1], b = cuts[i];
            var x = all.FirstOrDefault(x => x.Start <= a && x.End >= b) ?? new Slot { Id = "gap-" + a, Name = "自由时间", Kind = "free" };
            if (list.LastOrDefault()?.Id == x.Id) list[^1].End = b;
            else list.Add(x with { Start = a, End = b });
        }
        foreach (var x in list) if (x.Kind == "free" && x.Start > 0 && x.End < 86400 && x.End - x.Start <= 1200) x.Name = "课间休息";
        return list;
    }
}
public class Clock(State data)
{
    public static readonly string[] Teachers = ["李宁", "刘加宝", "姜洪霞", "魏灵霞", "高登营", "赵新华"];
    public static string Key(DateTime v) => v.ToString("yyyy-MM-dd", System.Globalization.CultureInfo.InvariantCulture);
    public static string HM(int s) => $"{s / 3600:00}:{s % 3600 / 60:00}";
    public static string Timer(int n) => ((n = Math.Max(0, n)) >= 3600 ? $"{n / 3600}:" : "") + $"{n % 3600 / 60:00}:{n % 60:00}";
    public static string Duration(int n) => n < 60 ? $"{n} 秒" : n < 3600 ? $"{n / 60} 分" : $"{n / 3600} 时 {n % 3600 / 60} 分";
    public DateTimeOffset Now { get; private set; }
    public int Sec { get; private set; }
    public string Day { get; private set; } = "";
    public Stats Today { get; private set; } = new();
    public List<Slot> Line { get; private set; } = [];
    public Slot Current { get; private set; } = new();
    public string Teacher => Teachers[data.Teacher] + "看自习";
    public int Left => Current.End - Sec;
    public string Session => $"{Day}/{Current.Id}/{Current.Start}";
    public bool Intercepting { get; set; }
    public bool ScheduledClass => Current.Kind is "study" or "course";
    public Attendance? Arrival => Today.Attendance.GetValueOrDefault(Session);
    public bool AwaitingSeat => ScheduledClass && Arrival == null;
    public int Deadline => Attendance.Deadline(Current.Start, Current.End);
    public bool Overdue => AwaitingSeat && Sec >= Deadline;
    void UpdateAttendance()
    {
        // Do not charge an absence for cancelled lessons or a day before first launch.
        if (data.PendingAttendance is { } pending && (pending.Session != Session || !ScheduledClass))
        {
            string key = pending.Session[..10];
            if ((string.CompareOrdinal(key, Day) < 0 || key == Day && Sec >= pending.End)
                && data.History.TryGetValue(key, out var record))
                record.Attendance.TryAdd(pending.Session, pending);
            data.PendingAttendance = null;
        }
        if (AwaitingSeat && (data.PendingAttendance?.Session != Session ||
            data.PendingAttendance.End != Current.End || data.PendingAttendance.Title != Current.Name))
            data.PendingAttendance = new(Session, Current.Name, Current.Start, Current.End, null, null);
    }
    public bool CheckIn(string expected, int? seat = null)
    {
        if (Away || Session != expected || !AwaitingSeat) return false;
        data.PendingAttendance = null;
        return Today.Attendance.TryAdd(Session, new Attendance(Session, Current.Name, Current.Start, Current.End, Sec, seat));
    }
    public bool TrackingPaused => Away || Released || Intercepting;
    public bool Away { get; private set; }
    public bool Released => data.Pass != null && data.Pass.Session == Session && data.Pass.End > Now.ToUnixTimeSeconds();
    public bool CanStart => data.Manual < 0 && Sec + 1800 <= 86400 && !Line.Any(x => x.Focus && x.Start < Sec + 1800 && Sec < x.End);
    public Slot? Next => Current.Kind == "tomato" ? new Slot { Start = Current.End, End = Current.End + 300, Kind = "pause", Name = "课间休息" } : Line.FirstOrDefault(x => x.Start >= Current.End && x.Name != "自由时间");
    public void SetTask(string text)
    {
        string title = text.Trim();
        if (title.Length is < 1 or > 100) throw new ArgumentException("请输入 1 至 100 个字的任务");
        data.Task = new Assignment(Guid.NewGuid().ToString("N"), title, Current.Focus ? Session : "");
    }
    public void FinishTask(Assignment task, bool done)
    {
        if (data.Task == task) data.Task = null;
        else if (!data.Pending.Remove(task)) return;
        string day = task.Session.Split('/')[0];
        var record = data.History.GetValueOrDefault(day) ?? Today;
        record.Tasks.Add(new TaskResult(task.Title, done));
    }
    public void Tick(DateTimeOffset now, bool away = false, bool reload = false)
    {
        var diff = now.ToUnixTimeSeconds() - Now.ToUnixTimeSeconds();
        int previousLeft = Left;
        bool continuous = !Away && !Intercepting && diff > 0 && diff <= 4;
        if (continuous && Current.Focus)
        {
            int skipped = Released ? (int)Math.Min(diff, data.Pass!.End - Now.ToUnixTimeSeconds()) : 0;
            int increment = (int)Math.Min(Left, diff) - skipped;
            if (increment > 0) Today.Spent[Current.Id] = Today.Spent.GetValueOrDefault(Current.Id) + increment;
        }
        Now = now; Away = away; Sec = (int)now.TimeOfDay.TotalSeconds;
        string d = Key(now.DateTime);
        if (d != Day || reload)
        {
            Day = d;
            Line = data.Timeline(now.DateTime);
            if (!data.History.TryGetValue(d, out var rec)) data.History[d] = rec = new();
            Today = rec;
            Today.Plan = Line.Where(x => x.Focus).GroupBy(x => x.Id).ToDictionary(x => x.Key, x => x.Sum(s => s.End - s.Start));
        }
        Current = Line.First(x => x.Start <= Sec && Sec < x.End);
        int t = data.Manual;
        if (Current.Focus || data.ManualDay != d || Sec < t || Sec >= t + 1800) data.Manual = -1;
        if (data.Manual >= 0)
        {
            bool study = Sec < t + 1500;
            Current = new Slot { Kind = study ? "tomato" : "pause", Id = "manual-" + t, Start = study ? t : t + 1500, End = study ? t + 1500 : t + 1800, Name = study ? Teacher : "课间休息" };
        }
        if (continuous && diff > previousLeft && Current.Focus && Sec > Current.Start)
            Today.Spent[Current.Id] = Today.Spent.GetValueOrDefault(Current.Id) + (int)Math.Min(diff - previousLeft, Sec - Current.Start);
        UpdateAttendance();
        if (!Released) data.Pass = null;
        if (data.Task is { } task)
        {
            if (task.Session.Length == 0)
            {
                if (Current.Focus) data.Task = task with { Session = Session };
            }
            else if (task.Session != Session || !Current.Focus)
            {
                data.Pending.Add(task);
                data.Task = null;
            }
        }
    }
    public object Beat()
    {
        bool away = TrackingPaused || AwaitingSeat;
        return new
        {
            status = away ? "away" : Current.Focus ? "studying" : "resting",
            localDate = Day,
            todayFocusSeconds = Today.Seconds,
            endsAt = away || Current.Kind == "leave" || Current.Name == "自由时间" ? null : DateTimeOffset.FromUnixTimeSeconds(Now.ToUnixTimeSeconds() + Left).UtcDateTime.ToString("yyyy-MM-dd'T'HH:mm:ss'Z'")
        };
    }
}
public static class Courses
{
    public static Dictionary<string, List<Slot>> Parse(string source, DateTime day)
    {
        var result = new Dictionary<string, List<Slot>>();
        var cal = Ical.Net.Calendar.Load(source) ?? throw new InvalidDataException();
        var until = day.Date.AddDays(7);
        DateTime Local(CalDateTime dt) => dt.IsFloating ? dt.Value : dt.AsUtc.ToLocalTime();
        foreach (var occurrence in cal.GetOccurrences(new CalDateTime(day.Date.AddDays(-1))).Take(10000))
        {
            var span = occurrence.Period;
            if (occurrence.Source is not Ical.Net.CalendarComponents.CalendarEvent ev || !span.StartTime.HasTime) continue;
            var start = Local(span.StartTime);
            if (start >= until) break;
            if (ev.Status == "CANCELLED" || span.EffectiveEndTime == null) continue;
            var end = Local(span.EffectiveEndTime);
            for (var date = start.Date < day.Date ? day.Date : start.Date; date < until && date < end; date = date.AddDays(1))
            {
                var key = Clock.Key(date);
                if (!result.TryGetValue(key, out var list)) result[key] = list = [];
                string id = "cal-" + ev.Uid + "-" + start.Ticks + "-" + key;
                if (list.Any(s => s.Id == id)) continue;
                list.Add(new Slot
                {
                    Id = id,
                    Name = string.IsNullOrWhiteSpace(ev.Summary) ? "大学课程" : ev.Summary,
                    Kind = "course",
                    Start = (int)Math.Max(0, (start - date).TotalSeconds),
                    End = (int)Math.Min(86400, (end - date).TotalSeconds)
                });
            }
        }
        return result;
    }
}
