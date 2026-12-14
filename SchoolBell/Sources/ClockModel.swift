import AppKit
import ServiceManagement
import SwiftUI

enum Page: String, CaseIterable {
    case today = "今日专注"
    case room = "线上自习室"
    case schedule = "我的课表"
    case apps = "应用限制"
    case report = "学习报告"
    case settings = "偏好设置"
    var icon: String {
        switch self {
        case .today: return "timer"
        case .room: return "person.3.fill"
        case .schedule: return "calendar"
        case .apps: return "shield.lefthalf.filled"
        case .report: return "chart.bar.fill"
        case .settings: return "gearshape"
        }
    }
}

struct BlockAlert {
    let bundle: String
    let name: String
    var waitingUntil: Date?
    enum Phase { case requested, verifying, hidden, shielding }
    var phase: Phase = .requested
    var paused: Bool { phase == .verifying || phase == .shielding }
}

struct EditRequest: Identifiable {
    let id = UUID()
    var period: Period
    var single: Bool
    var existing: Bool
    var date: Date
}

@MainActor final class ClockModel: ObservableObject {
    let updates = SoftwareUpdates()
    let classroom:RoomController
    let calendarSync = CourseSync()
    @Published var data: BellData
    @Published var now: Date
    @Published var page: Page = .today
    @Published var edit: EditRequest?
    @Published var warning: BlockAlert?
    @Published var tasks: [StudyTask] = []
    @Published var syncMessage = ""
    @Published var working = false
    @Published var error = ""
    @Published var suspended = false
    @Published var noticeStatus = ""
    @Published var loginStatus = SMAppService.mainApp.status
    private(set) var timeline: [Period] = []
    private(set) var current: Period
    private var lastSaved: Date
    private var lastRequest = Date.distantPast
    private var modified = false
    private let store: Store
    var signal: (String, String, Bool) -> Void = { _, _, _ in }
    var showMain: (Page) -> Void = { _ in }
    var showBlock: () -> Void = {}
    var resumeStudy: () -> Void = {}
    var dismissBlock: () -> Void = {}
    var updateNotice: () -> Void = {}

    var day: String { dateKey(now) }
    var sec: Int { secondsToday(now) }
    var remaining: Int { current.end - sec }
    var record: DayRecord { data.history[day] ?? DayRecord() }
    var session: String { "\(day)/\(current.id)/\(current.start)" }
    var focus: Bool { current.kind.focus }
    var teacher: StudyTeacher { data.teacher ?? .li }

    func selectTeacher(_ value: StudyTeacher) {
        guard teacher != value else { return }
        data.teacher = value
        if current.kind == .tomato { current.name = value.title }
        save()
    }
    var pass: Pass? { data.pass.flatMap { $0.active(now, session) ? $0 : nil } }
    var next: Period? {
        if current.kind == .tomato { return data.pomodoro?.period(at: current.end, day: day, teacher: teacher) }
        return timeline.first { $0.start >= current.end && ($0.kind != .free || $0.name == "课间休息") }
    }
    var canStart: Bool {
        !focus && data.pomodoro == nil && sec + 1800 <= 86400
            && !timeline.contains { $0.kind.focus && $0.start < sec + 1800 && $0.end > sec }
    }
    var scheduledClass: Bool { current.kind == .study || current.kind == .course }
    var arrival: Attendance? { record.attendance?[session] }
    var awaitingSeat: Bool { scheduledClass && arrival == nil }

    var deadline: Int { Attendance.deadline(current.start, current.end) }
    var overdue: Bool { awaitingSeat && sec >= deadline }
    @Published private var dismissedAttendance: String?
    var showAttendanceWarning: Bool {
        overdue && !suspended && warning == nil && dismissedAttendance != session
    }
    func dismissAttendance(_ expected: String) {
        if expected == session { dismissedAttendance = session }
    }

    // Only sessions observed by this client count. Carry an open roll across restart.
    private func updateAttendance() {
        if let pending = data.pendingAttendance, pending.id != session || !scheduledClass {
            let key = String(pending.id.prefix(10))
            if key < day || (key == day && sec >= pending.end) {
                var entries = data.history[key]?.attendance ?? [:]
                if entries[pending.id] == nil { entries[pending.id] = pending }
                data.history[key, default: DayRecord()].attendance = entries
            }
            data.pendingAttendance = nil
            modified = true
        }
        if awaitingSeat && (data.pendingAttendance?.id != session || data.pendingAttendance?.end != current.end
                            || data.pendingAttendance?.title != current.name) {
            data.pendingAttendance = Attendance(id: session, title: current.name, scheduled: current.start,
                                                end: current.end, arrival: nil, seat: nil)
            modified = true
        }
    }

    @discardableResult
    func checkIn(_ expected: String, at date: Date = Date()) -> Bool {
        guard !suspended else { return false }
        tick(date)
        guard expected == session, awaitingSeat else { return false }
        let seat = classroom.members.first(where: { $0.id == classroom.myID })?.seat
        var entries = record.attendance ?? [:]
        entries[session] = Attendance(id: session, title: current.name, scheduled: current.start, end: current.end, arrival: sec, seat: seat)
        data.pendingAttendance = nil
        data.history[day, default: DayRecord()].attendance = entries
        modified = true
        save()
        return true
    }

    var trackingPaused: Bool { suspended || pass != nil || warning?.paused == true }
    var statusTitle: String {
        if warning?.paused == true { return "拦截中 · 暂停计时" }
        if suspended { return "已暂停" }
        if awaitingSeat { return (overdue ? "迟到 · " : "待签到 · ") + current.name + " " + countdown(remaining) }
        if current.name == "自由时间" { return next.map { "\($0.name) \(clockText($0.start))" } ?? "自由时间" }
        return "\(current.name) \(countdown(remaining))"
    }

    init(store: Store, date: Date = Date(), classroom:RoomController?=nil) throws {
        self.classroom = classroom ?? RoomController()
        self.store = store
        var state = try store.read() ?? BellData()
        if state.history.isEmpty {
            for app in installedApps() where app.game { state.blocked[app.id] = app.name }
        }
        data = state
        now = date
        lastSaved = date
        current = Period(name: "", start: 0, end: 86400, kind: .free)
        rebuild()
        tick(date, reset: true)
    }

    private func rebuild() {
        timeline = data.schedule.timeline(now)
        var entry = record
        entry.plan(timeline)
        data.history[day] = entry
        data.schedule.exceptions = data.schedule.exceptions.filter { $0.key >= day }
        modified = true
    }

    func replaceCourses(_ days: [String: [Period]]) {
        guard (data.schedule.calendarDays ?? [:]) != days else { return }
        data.schedule.calendarDays = days
        rebuild()
        tick(now, reset: true)
        save()
    }

    func save() {
        do {
            try store.save(data)
            lastSaved = now
            modified = false
            if error.hasPrefix("保存失败") { error = "" }
        } catch { self.error = "保存失败 · \(error.localizedDescription)" }
    }

    func apply(_ p: Period, single: Bool, remove: Bool = false) {
        if !remove, let message = data.schedule.validation(p, date: now, single: single) {
            error = message
            return
        }
        data.schedule.save(p, date: now, single: single, remove: remove)
        rebuild()
        tick(now, reset: true)
        save()
    }

    func flip(_ p: Period, single: Bool) {
        var item = p
        item.enabled.toggle()
        apply(item, single: single)
    }

    func skipCurrent() {
        guard focus, current.kind != .tomato else { return }
        // Cover the active segment, including any self-study underneath a university course.
        let skipped = Period(name: "已跳过 · " + current.name, start: current.start, end: current.end, kind: .leave)
        apply(skipped, single: true)
    }

    func startPomodoro() {
        guard canStart else { return }
        data.pomodoro = Pomodoro(start: sec, day: day)
        tick(now)
        save()
    }

    func stopPomodoro() {
        data.pomodoro = nil
        tick(now)
        save()
    }

    func setSuspended(_ value: Bool, at date: Date) {
        guard value != suspended else { return }
        if value {
            tick(date)
            suspended = true
            cancelWarning()
            save()
        } else {
            suspended = false
            tick(date, reset: true)
        }
    }

    func tick(_ date: Date, reset: Bool = false) {
        let previous = current
        let oldKey = session
        let oldDay = day
        let interval = Int(floor(date.timeIntervalSince1970)) - Int(floor(now.timeIntervalSince1970))
        let continuous = !reset && !suspended && (0...4).contains(interval)
        let blocked = warning?.paused == true
        if continuous && !blocked && previous.kind.focus && interval > 0 {
            let skipped = min(interval, max(0, Int(ceil(pass?.expires.timeIntervalSince(now) ?? 0))))
            let elapsed = min(interval, previous.end - sec) - skipped
            if elapsed > 0 {
                data.history[oldDay, default: DayRecord()].tracked[previous.id, default: 0] += elapsed
                modified = true
            }
        }
        now = date
        if oldDay != day {
            tasks = []
            edit = nil
            rebuild()
        }
        let t = sec
        let regular = timeline.first { $0.start <= t && t < $0.end } ?? timeline.last!
        let manual = data.pomodoro?.period(at: t, day: day, teacher: teacher)
        if data.pomodoro != nil && (manual == nil || regular.kind.focus) {
            data.pomodoro = nil
            modified = true
        }
        current = data.pomodoro == nil ? regular : manual!
        updateAttendance()
        let switched = session != oldKey
        if switched || warning.map({ !shouldBlock($0.bundle) }) == true { cancelWarning() }
        if switched {
            if continuous && !blocked && interval > 0 && focus && t > current.start {
                data.history[day, default: DayRecord()].tracked[current.id, default: 0] += min(
                    interval, t - current.start)
            }
            if continuous {
                if current.kind != .free {
                    var detail = current.range
                    if current.name == "早读" { detail = "开始背单词 · " + detail }
                    if current.name == "跑操" { detail = "离开电脑，起来活动一下" }
                    if current.name == "熄灯" { detail = "今日专注 \(duration(record.total))，准备休息" }
                    if awaitingSeat { detail += "  ·  请签到落座" }
                    signal(current.name, detail, true)
                } else if previous.kind.focus || previous.kind == .pause {
                    signal(previous.kind == .pause ? "自习休息结束" : "下课了", current.name, true)
                }
            }
        }
        if data.pass != nil && pass == nil {
            data.pass = nil
            modified = true
        }
        if let linked = data.task, linked.id != session {
            if !data.pending.contains(where: { $0.task.id == linked.task.id && $0.day == linked.day }) {
                data.pending.append(linked)
            }
            data.task = nil
            if !suspended && data.linked { showMain(.today) }
            modified = true
        }
        if !suspended {
            if let p = timeline.first(where: { $0.kind.focus && (1...60).contains($0.start - t) }) {
                let key = day + String(p.start)
                if data.lastReminder != key {
                    data.lastReminder = key
                    signal("即将上课", "\(clockText(p.start))  \(p.name)", false)
                    modified = true
                }
            }
            if let last = timeline.last(where: { $0.kind.focus }), t >= last.end && !record.reported {
                data.history[day, default: DayRecord()].reported = true
                signal("今日学习报告", "已专注 \(duration(record.total)) · 完成 \(record.percent)%", false)
                modified = true
            }
            if data.linked && (switched || date.timeIntervalSince(lastRequest) > 120) { refreshTasks() }
        }
        if switched || oldDay != day || (modified && (reset || date.timeIntervalSince(lastSaved) >= 10)) { save() }
    }

    func shouldBlock(_ id: String) -> Bool {
        focus && !suspended && data.blocked[id] != nil && pass?.bundle != id && id != Bundle.main.bundleIdentifier
    }

    // One attempt per alert, even if the application refuses multiple hide requests.
    func beginInterception(_ id: String) {
        guard shouldBlock(id), let name = data.blocked[id] else { return }
        if warning?.bundle == id {
            setPhase(.verifying)
            return
        }
        cancelWarning()
        data.history[day, default: DayRecord()].attempts[name, default: 0] += 1
        warning = BlockAlert(bundle: id, name: name, phase: .verifying)
        save()
    }

    func setPhase(_ phase: BlockAlert.Phase) {
        if warning?.phase != phase { warning?.phase = phase }
    }

    func cancelWarning() {
        guard warning != nil else { return }
        warning = nil
        dismissBlock()
    }

    func startWait() {
        guard warning?.waitingUntil == nil else { return }
        warning?.waitingUntil = now.addingTimeInterval(30)
    }

    func requestPass(_ id: String) {
        guard shouldBlock(id), let name = data.blocked[id] else { return }
        if warning?.bundle != id {
            cancelWarning()
            data.history[day, default: DayRecord()].attempts[name, default: 0] += 1
            warning = BlockAlert(bundle: id, name: name)
            save()
        }
        startWait()
        showBlock()
    }

    func grant() {
        guard let alert = warning, let until = alert.waitingUntil, now >= until, shouldBlock(alert.bundle) else {
            return
        }
        data.pass = Pass(bundle: alert.bundle, expires: now.addingTimeInterval(300), session: session)
        data.history[day, default: DayRecord()].passes += 1
        save()
        cancelWarning()
        if let app = NSRunningApplication.runningApplications(withBundleIdentifier: alert.bundle).first {
            app.unhide()
            app.activate()
        }
    }

    func refreshTasks() {
        guard data.linked, !working else { return }
        working = true
        lastRequest = now
        let client = Coach(port: data.port)
        let requestDay = day
        if !syncMessage.hasPrefix("已打卡") { syncMessage = "正在连接…" }
        Task {
            defer { working = false }
            do {
                let listing = try await client.list()
                guard data.linked, listing.date == day, client.port == data.port, requestDay == day else { return }
                tasks = listing.tasks.filter { !$0.done }
                syncMessage = tasks.isEmpty ? "今天没有待办任务" : "已连接 · \(tasks.count) 项待办"
            } catch { syncMessage = "暂未连接，请启动「晋升之路」" }
        }
    }

    func finish(_ item: Assignment, done: Bool) {
        if !done {
            data.pending.removeAll { $0.id == item.id }
            save()
            return
        }
        guard !working, data.linked else { return }
        working = true
        let client = Coach(port: data.port)
        Task {
            do {
                var updated = item
                if updated.day != day {
                    let list = try await client.list()
                    guard list.date == day, list.tasks.contains(where: { $0.id == item.task.id }) else {
                        throw BellError("任务已变更，请在「晋升之路」核对")
                    }
                    updated.day = list.date
                }
                try await client.check(updated)
                data.pending.removeAll { $0.id == item.id }
                tasks.removeAll { $0.id == item.task.id }
                syncMessage = "已打卡，经验由「晋升之路」结算"
                save()
            } catch { self.error = "打卡未同步，记录已保留。\(error.localizedDescription)" }
            working = false
        }
    }
}

struct AppChoice: Identifiable {
    let id: String
    let name: String
    var game = false
}

func installedApps() -> [AppChoice] {
    let roots = [
        URL(fileURLWithPath: "/Applications"),
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications"),
    ]
    var items: [String: AppChoice] = [:]
    for root in roots {
        let files = (try? FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil)) ?? []
        for file in files where file.pathExtension == "app" {
            guard let bundle = Bundle(url: file), let id = bundle.bundleIdentifier,
                id != Bundle.main.bundleIdentifier
            else { continue }
            let category = bundle.object(forInfoDictionaryKey: "LSApplicationCategoryType") as? String ?? ""
            let game = category.contains("games") || id == "TuringComplete"
            items[id] = AppChoice(id: id, name: file.deletingPathExtension().lastPathComponent, game: game)
        }
    }
    return Array(items.values)
}
