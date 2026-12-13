import CryptoKit
import EventKit
import SwiftUI

struct CourseSource: Identifiable {
    let id: String
    let name: String
}

struct CalendarSnapshot {
    var sources: [CourseSource] = []
    var selected: String?
    var days: [String: [Period]] = [:]
}

actor CourseReader {
    private let store = EKEventStore()

    func read(date: Date, selected: String?, prompt: Bool) async throws -> CalendarSnapshot? {
        if prompt && EKEventStore.authorizationStatus(for: .event) == .notDetermined {
            _ = try await store.requestFullAccessToEvents()
        }
        guard EKEventStore.authorizationStatus(for: .event) == .fullAccess else { return nil }
        let calendars = store.calendars(for: .event).filter { $0.type != .birthday }
        let sources = calendars.map { calendar in
            let repeated = calendars.filter { $0.title == calendar.title }.count > 1
            return CourseSource(
                id: calendar.calendarIdentifier,
                name: repeated ? "\(calendar.title) · \(calendar.source.title)" : calendar.title)
        }
        var result = CalendarSnapshot(sources: sources)
        let source: EKCalendar?
        if let selected {
            source = calendars.first { $0.calendarIdentifier == selected }
        } else {
            source =
                calendars.first { $0.title == "BIT101 课表" }
                ?? calendars.first { $0.title.contains("课表") || $0.title.contains("课程表") }
        }
        guard let source else { return result }
        result.selected = source.calendarIdentifier
        let calendar = Calendar.current
        let start = calendar.startOfDay(for: date)
        let end = calendar.date(byAdding: .day, value: 7, to: start)!
        let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [source])
        let events = store.events(matching: predicate)
        for i in 0..<7 {
            let day = calendar.date(byAdding: .day, value: i, to: start)!
            let tomorrow = calendar.date(byAdding: .day, value: 1, to: day)!
            var items: [String: Period] = [:]
            for event in events {
                guard !event.isAllDay, event.status != .canceled,
                    !((event.attendees ?? []).contains { $0.isCurrentUser && $0.participantStatus == .declined }),
                    let a = event.startDate, let b = event.endDate, a < tomorrow, b > day
                else { continue }
                let from = a <= day ? 0 : secondsToday(a)
                let to = b >= tomorrow ? 86400 : secondsToday(b)
                guard to > from else { continue }
                let title = event.title?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let occurrence = event.hasRecurrenceRules ? (event.occurrenceDate ?? a).timeIntervalSince1970 : 0
                let key =
                    "\(source.calendarIdentifier)/\(event.calendarItemIdentifier)/\(occurrence)/\(dateKey(day))"
                let id = "calendar-" + Data(SHA256.hash(data: Data(key.utf8))).base64EncodedString()
                items[id] = Period(
                    id: id, name: title.isEmpty ? "大学课程" : title, start: from, end: to, kind: .course,
                    days: [weekday(day)])
            }
            if !items.isEmpty {
                result.days[dateKey(day)] = items.values.sorted {
                    $0.start == $1.start ? $0.id < $1.id : $0.start < $1.start
                }
            }
        }
        return result
    }
}

@MainActor final class CourseSync: ObservableObject {
    private let reader = CourseReader()
    private var request: Task<Void, Never>?
    private var lastDay = ""
    private var lastRefresh = Date.distantPast
    @Published var sources = [CourseSource]()
    @Published var status = "正在读取课表…"
    @Published var needsPermission = false

    func check(_ model: ClockModel) {
        guard !model.suspended, model.data.calendarEnabled != false else { return }
        if model.day != lastDay || model.now.timeIntervalSince(lastRefresh) >= 300 {
            refresh(model)
        }
    }

    func refresh(_ model: ClockModel, prompt: Bool = false, debounce: Bool = false) {
        request?.cancel()
        lastRefresh = model.now
        lastDay = model.day
        guard model.data.calendarEnabled != false else {
            model.replaceCourses([:])
            status = "已关闭自动同步"
            return
        }
        let date = model.now
        let selected = model.data.courseCalendarID
        request = Task { [weak model] in
            if debounce { try? await Task.sleep(for: .milliseconds(400)) }
            guard !Task.isCancelled else { return }
            do {
                let snapshot = try await reader.read(date: date, selected: selected, prompt: prompt)
                guard !Task.isCancelled, let model, model.day == dateKey(date) else { return }
                needsPermission = snapshot == nil
                sources = snapshot?.sources ?? []
                guard let snapshot else {
                    status = "请允许「58做题家」完全访问日历，才能读取课程。"
                    model.replaceCourses([:])
                    return
                }
                guard let id = snapshot.selected else {
                    status = "请选择存放大学课程的日历。"
                    model.replaceCourses([:])
                    return
                }
                if model.data.courseCalendarID != id {
                    model.data.courseCalendarID = id
                    model.save()
                }
                model.replaceCourses(snapshot.days)
                let count = snapshot.days.values.reduce(0) { $0 + $1.count }
                status = "已同步 · 今天 \(snapshot.days[model.day]?.count ?? 0) 节，含今天的七天内共 \(count) 节"
            } catch {
                guard !Task.isCancelled else { return }
                status = "日历同步失败 · \(error.localizedDescription)"
                needsPermission = EKEventStore.authorizationStatus(for: .event) != .fullAccess
                if needsPermission { model?.replaceCourses([:]) }
            }
        }
    }
}

struct CoursePanel: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var sync: CourseSync
    @State private var expanded = true

    var body: some View {
        VStack(alignment: .leading, spacing: 13) {
            HStack {
                Toggle(
                    "自动读取 Apple 日历",
                    isOn: Binding(
                        get: { model.data.calendarEnabled != false },
                        set: { enabled in
                            model.data.calendarEnabled = enabled
                            model.save()
                            sync.refresh(model, prompt: enabled)
                        })
                ).toggleStyle(.switch).font(.headline)
                Spacer()
                if model.data.calendarEnabled != false {
                    Button("立即同步") { sync.refresh(model, prompt: true) }
                }
            }
            if model.data.calendarEnabled != false {
                if !sync.sources.isEmpty {
                    Picker(
                        "课程日历",
                        selection: Binding(
                            get: { sync.sources.first { $0.id == model.data.courseCalendarID }?.id ?? "" },
                            set: { id in
                                guard !id.isEmpty else { return }
                                model.data.courseCalendarID = id
                                model.replaceCourses([:])
                                model.save()
                                sync.refresh(model)
                            })
                    ) {
                        Text("选择日历").tag("")
                        ForEach(sync.sources) { source in Text(source.name).tag(source.id) }
                    }.frame(maxWidth: 390)
                }
                HStack {
                    Text(sync.status).foregroundStyle(.secondary)
                    if sync.needsPermission {
                        Button("打开日历权限设置") {
                            NSWorkspace.shared.open(
                                URL(
                                    string:
                                        "x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars"
                                )!)
                        }
                    }
                }
                if let days = model.data.schedule.calendarDays, !days.isEmpty {
                    DisclosureGroup("未来七天的日历课程", isExpanded: $expanded) {
                        ForEach(days.keys.sorted(), id: \.self) { date in
                            ForEach(days[date] ?? []) { p in
                                HStack {
                                    Text(date == model.day ? "今天" : String(date.suffix(5))).frame(
                                        width: 56, alignment: .leading)
                                    Text(p.range).monospacedDigit().foregroundStyle(.secondary)
                                    Text(p.name).lineLimit(2)
                                    Spacer()
                                }.padding(.vertical, 4)
                            }
                        }
                    }
                }
            }
        }.card(16)
    }
}
