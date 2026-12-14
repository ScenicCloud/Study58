import Foundation

func dateKey(_ date: Date) -> String {
    let parts = Calendar.current.dateComponents([.year, .month, .day], from: date)
    return String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)
}

func weekday(_ date: Date) -> Int {
    (Calendar.current.component(.weekday, from: date) + 5) % 7 + 1
}

let weekdays = ["一", "二", "三", "四", "五", "六", "日"]

func secondsToday(_ date: Date) -> Int {
    let parts = Calendar.current.dateComponents([.hour, .minute, .second], from: date)
    return parts.hour! * 3600 + parts.minute! * 60 + parts.second!
}

func clockText(_ second: Int) -> String {
    String(format: "%02d:%02d", second / 3600, second / 60 % 60)
}

func countdown(_ seconds: Int) -> String {
    let n = max(0, seconds)
    return n >= 3600
        ? String(format: "%d:%02d:%02d", n / 3600, n / 60 % 60, n % 60)
        : String(format: "%02d:%02d", n / 60, n % 60)
}

func duration(_ seconds: Int) -> String {
    if seconds < 60 { return "\(seconds) 秒" }
    if seconds < 3600 { return "\(seconds / 60) 分" }
    return "\(seconds / 3600) 时 \(seconds / 60 % 60) 分"
}

enum Kind: String, Codable {
    case study, course, rest, leave, tomato, pause, free

    var focus: Bool { self == .study || self == .course || self == .tomato }
    var symbol: String {
        switch self {
        case .course: return "graduationcap.fill"
        case .study: return "book.fill"
        case .tomato: return "timer"
        case .leave: return "calendar.badge.minus"
        default: return "cup.and.saucer.fill"
        }
    }
}

struct Period: Identifiable, Codable, Equatable {
    var id = UUID().uuidString
    var name: String
    var start: Int
    var end: Int
    var kind: Kind
    var days = Set(1...5)
    var enabled = true
    var range: String { clockText(start) + " – " + clockText(end) }
    var length: Int { end - start }
    var fromCalendar: Bool { id.hasPrefix("calendar-") }

    func overlaps(_ other: Period) -> Bool { start < other.end && other.start < end }

    static let standard: [Period] = {
        func row(_ name: String, _ a: Int, _ b: Int, _ kind: Kind = .study) -> Period {
            func time(_ hhmm: Int) -> Int { (hhmm / 100 * 60 + hhmm % 100) * 60 }
            return Period(id: "school-\(a)", name: name, start: time(a), end: time(b), kind: kind)
        }
        return [
            row("起床", 600, 601, .rest), row("早自习", 650, 710), row("早读", 710, 750),
            row("第一节课", 800, 845), row("第二节课", 855, 940), row("跑操", 940, 1005, .rest),
            row("第三节课", 1010, 1055), row("第四节课", 1105, 1150), row("午饭", 1150, 1225, .rest),
            row("午休", 1230, 1330, .rest), row("第五节课", 1350, 1435), row("第六节课", 1445, 1530),
            row("第七节课", 1540, 1625), row("大课间", 1625, 1650, .rest), row("第八节课", 1655, 1740),
            row("晚饭", 1740, 1810, .rest), row("班会", 1810, 1820, .rest), row("新闻", 1820, 1840, .rest),
            row("晚自习一", 1840, 1945), row("晚自习二", 2000, 2050), row("晚自习三", 2100, 2155),
            row("熄灯", 2230, 2231, .rest),
        ]
    }()
}

struct Schedule: Codable {
    var standard = Period.standard
    var courses: [Period] = []
    var exceptions: [String: [Period]] = [:]
    var calendarDays: [String: [Period]]?

    func today(_ date: Date) -> [Period] {
        let key = dateKey(date)
        let imported = calendarDays?[key] ?? []
        let changes = (exceptions[key] ?? []).filter { change in
            !change.fromCalendar || imported.contains { $0.id == change.id }
        }
        let changed = Set(changes.map(\.id))
        let recurring = (standard + courses).filter { $0.days.contains(weekday(date)) && !changed.contains($0.id) }
        let all = recurring + changes + imported.filter { !changed.contains($0.id) }
        return all.sorted { $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start }
    }

    func validation(_ item: Period, date: Date, single: Bool) -> String? {
        if item.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { return "请填写名称" }
        if item.start >= item.end || item.end > 86400 || item.start < 0 { return "结束时间须晚于开始时间" }
        if !single && item.days.isEmpty { return "请选择重复日期" }
        if !item.enabled { return nil }
        let all = single ? today(date) : standard + courses
        let peer = all.first {
            $0.id != item.id && !$0.fromCalendar && !item.fromCalendar && $0.enabled && $0.overlaps(item)
                && (single || !$0.days.isDisjoint(with: item.days))
                && $0.kind != .leave && item.kind != .leave && ($0.kind == .course) == (item.kind == .course)
        }
        if let peer { return "与「\(peer.name)」时间重叠，请调整" }
        return nil
    }

    mutating func save(_ item: Period, date: Date, single: Bool, remove: Bool = false) {
        func update(_ list: inout [Period]) {
            list.removeAll { $0.id == item.id }
            if !remove { list.append(item) }
            list.sort { $0.start < $1.start }
        }
        if single {
            update(&exceptions[dateKey(date), default: []])
        } else if item.kind == .course {
            update(&courses)
        } else {
            update(&standard)
        }
    }

    // Split only at real boundaries. A university class can cover several school periods.
    func timeline(_ date: Date) -> [Period] {
        let entries = today(date).filter(\.enabled)
        let points = Set(entries.flatMap { [$0.start, $0.end] } + [0, 86400]).sorted()
        func priority(_ p: Period) -> Int {
            if p.kind == .leave { return 4 }
            if p.fromCalendar { return 3 }
            return p.kind == .course ? 2 : 1
        }
        var result = [Period]()
        for (a, b) in zip(points, points.dropFirst()) {
            let active = entries.filter { $0.start <= a && a < $0.end }
            var item =
                active.max { priority($0) < priority($1) }
                ?? Period(id: "gap-\(a)", name: "自由时间", start: a, end: b, kind: .free)
            if result.last?.id == item.id {
                result[result.count - 1].end = b
            } else {
                item.start = a
                item.end = b
                result.append(item)
            }
        }
        for i in result.indices where result[i].kind == .free && i > 0 && i + 1 < result.count {
            if result[i].length <= 20 * 60 { result[i].name = "课间休息" }
        }
        return result
    }
}

enum StudyTeacher: String, Codable, CaseIterable {
    case li = "李宁"
    case liu = "刘加宝"
    case jiang = "姜洪霞"
    case wei = "魏灵霞"
    case gao = "高登营"
    case zhao = "赵新华"

    var title: String { rawValue + "看自习" }
}

struct Pomodoro: Codable {
    var start: Int
    var day: String
    func period(at t: Int, day key: String, teacher: StudyTeacher) -> Period? {
        guard key == day, t >= start, t < start + 1800 else { return nil }
        let focus = t < start + 1500
        return Period(
            id: "manual-\(start)-\(focus)", name: focus ? teacher.title : "课间休息",
            start: focus ? start : start + 1500, end: start + (focus ? 1500 : 1800),
            kind: focus ? .tomato : .pause)
    }
}

struct Attendance: Codable, Identifiable {
    let id: String
    let title: String
    let scheduled: Int
    let end: Int
    let arrival: Int?
    let seat: Int?
    static func deadline(_ start: Int, _ end: Int) -> Int {
        start + min(300, max(1, (end - start) / 2))
    }
    var onTime: Bool { arrival.map { $0 < Self.deadline(scheduled, end) } ?? false }
    var status: String { arrival == nil ? "旷课" : onTime ? "准时" : "迟到" }
    var time: String {
        guard let arrival else { return "" }
        return clockText(arrival) + String(format: ":%02d", arrival % 60)
    }
}

struct DayRecord: Codable {
    // Absent from databases created before 2.5.
    var attendance: [String: Attendance]?
    var planned = 0
    var lengths: [String: Int] = [:]
    var tracked: [String: Int] = [:]
    var attempts: [String: Int] = [:]
    var passes = 0
    var reported = false
    var total: Int { tracked.values.reduce(0, +) }
    var interruptions: Int { attempts.values.reduce(0, +) }
    var percent: Int { planned == 0 ? 0 : total * 100 / planned }
    var achieved: Bool { planned > 0 && percent >= 80 }
    var completed: Int {
        lengths.filter { tracked[$0.key, default: 0] >= $0.value - 2 }.count
    }

    mutating func plan(_ periods: [Period]) {
        lengths = [:]
        for p in periods where p.kind.focus { lengths[p.id, default: 0] += p.length }
        planned = lengths.values.reduce(0, +)
    }
}

struct Pass: Codable {
    var bundle: String
    var expires: Date
    var session: String
    func active(_ date: Date, _ key: String) -> Bool { session == key && date < expires }
}

struct StudyTask: Codable, Identifiable, Equatable {
    let id: String
    let title: String
    let done: Bool
}

struct Assignment: Codable, Identifiable {
    var id: String
    var day: String
    var task: StudyTask
}

struct BellData: Codable {
    var pendingAttendance: Attendance?
    var teacher: StudyTeacher?
    var calendarEnabled: Bool?
    var courseCalendarID: String?
    var schedule = Schedule()
    var history: [String: DayRecord] = [:]
    var blocked: [String: String] = [
        "com.valvesoftware.steam": "Steam", "com.bytedance.douyin.desktop": "抖音",
    ]
    var pomodoro: Pomodoro?
    var pass: Pass?
    var task: Assignment?
    var pending: [Assignment] = []
    var sound = true
    var notifications = true
    var linked = false
    var port = 8765
    var lastReminder = ""

    func streak(_ date: Date) -> Int {
        var cursor = date
        var result = 0
        let calendar = Calendar.current
        let oldest = history.keys.min() ?? dateKey(date)
        while dateKey(cursor) >= oldest {
            let key = dateKey(cursor)
            if let record = history[key], record.achieved {
                result += 1
            } else if key != dateKey(date) {
                if let record = history[key] {
                    if record.planned > 0 { break }
                } else if schedule.timeline(cursor).contains(where: { $0.kind.focus }) {
                    break
                }
            }
            guard let previous = calendar.date(byAdding: .day, value: -1, to: cursor) else { break }
            cursor = previous
        }
        return result
    }
}
