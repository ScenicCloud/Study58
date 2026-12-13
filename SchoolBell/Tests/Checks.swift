import AppKit

@main @MainActor struct Checks {
    static func main() async throws {
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        func at(_ hh: Int, _ mm: Int, _ ss: Int = 0) -> Date {
            monday.addingTimeInterval(Double(hh * 3600 + mm * 60 + ss))
        }
        let store = try Store(path: ":memory:")
        let model = try ClockModel(store: store, date: at(7, 58, 59))
        precondition(model.record.planned == 590 * 60 && model.record.lengths.count == 13)
        precondition(!model.canStart)
        var events = [String]()
        model.signal = { title, _, _ in events.append(title) }
        model.tick(at(7, 59))
        model.tick(at(7, 59, 1))
        precondition(events == ["即将上课"])
        model.tick(at(7, 59, 59))
        model.tick(at(8, 0))
        precondition(model.focus && model.remaining == 2700 && events.last == "第一节课")
        let id = "com.valvesoftware.steam"
        precondition(model.shouldBlock(id) && !model.shouldBlock("com.apple.Safari"))
        for s in 1...2700 { model.tick(at(8, 0, s)) }
        precondition(!model.focus && !model.shouldBlock(id) && model.remaining == 600)
        precondition(model.record.completed == 1 && model.record.total == 2700)
        model.tick(at(8, 55))
        model.warning = BlockAlert(bundle: "test.never.live", name: "Test")
        model.data.blocked["test.never.live"] = "Test"
        model.startWait()
        for s in 1...29 { model.tick(at(8, 55, s)) }
        model.grant()
        precondition(model.pass == nil)
        model.tick(at(8, 55, 30))
        model.grant()
        precondition(model.pass != nil && model.record.passes == 1 && model.shouldBlock(id))
        let resumed = try ClockModel(store: store, date: at(8, 56))
        precondition(resumed.pass != nil && resumed.record.total == 2730)
        for s in 1...300 { model.tick(at(8, 55, 30 + s)) }
        precondition(model.pass == nil && model.record.total == 2730)
        model.setSuspended(true, at: at(9, 0, 31))
        model.tick(at(9, 1))
        model.setSuspended(false, at: at(9, 30))
        model.tick(at(9, 30, 1))
        precondition(model.record.total == 2732)
        let uni = Period(name: "数学", start: 8 * 3600 + 1800, end: 10 * 3600, kind: .course, days: [1])
        model.apply(uni, single: false)
        precondition(model.current.name == "数学" && model.remaining == 1799)
        precondition(model.record.planned == 620 * 60)
        model.skipCurrent()
        precondition(!model.focus && model.current.kind == .leave)
        model.apply(model.current, single: true, remove: true)
        precondition(model.focus && model.current.name == "数学")
        let leave = Period(name: "请假", start: 9 * 3600, end: 10 * 3600, kind: .leave)
        model.apply(leave, single: true)
        precondition(!model.focus && model.record.planned == 560 * 60)
        model.tick(at(21, 54, 59))
        model.tick(at(21, 55))
        precondition(model.record.reported && events.contains("今日学习报告"))
        model.tick(at(23, 59, 59))
        model.tick(at(24, 0))
        precondition(model.record.planned == 590 * 60 && model.record.total == 0)
        model.tick(at(24 * 5 + 8, 0))
        precondition(model.record.planned == 0 && model.canStart)
        model.startPomodoro()
        precondition(model.focus && model.remaining == 1500)
        precondition(model.current.name == "李宁看自习")
        let started = model.session
        model.tick(at(24 * 5 + 8, 0, 1))
        for teacher in StudyTeacher.allCases {
            model.selectTeacher(teacher)
            precondition(model.statusTitle == "\(teacher.rawValue)看自习 24:59")
            precondition(model.session == started && model.remaining == 1499)
        }
        let restored = try ClockModel(store: store, date: at(24 * 5 + 8, 0, 1))
        precondition(restored.current.name == "赵新华看自习" && restored.session == started)
        for s in 2...1800 { model.tick(at(24 * 5 + 8, 0, s)) }
        precondition(!model.focus && model.record.total == 1500 && model.data.pomodoro == nil)
        var history = BellData()
        history.history["2026-12-11"] = DayRecord(planned: 100, tracked: ["id": 80])
        history.history["2026-12-14"] = DayRecord(planned: 100, tracked: ["id": 100])
        precondition(history.streak(monday) == 2)
        let imported = Period(id: "calendar-1", name: "日历课", start: 9 * 3600, end: 11 * 3600, kind: .course)
        let readerModel = try ClockModel(store: Store(path: ":memory:"), date: at(9, 30))
        readerModel.apply(uni, single: false)
        readerModel.replaceCourses([dateKey(monday): [imported]])
        precondition(readerModel.current.name == "日历课" && readerModel.remaining == 5400)
        precondition(readerModel.record.planned == 635 * 60)
        readerModel.flip(imported, single: true)
        precondition(readerModel.current.name == "数学")
        readerModel.apply(imported, single: true, remove: true)
        readerModel.apply(leave, single: true)
        precondition(readerModel.current.kind == .leave)
        readerModel.tick(at(10, 30))
        precondition(readerModel.current.name == "日历课")
        readerModel.replaceCourses([:])
        precondition(readerModel.current.name == "第三节课")
        readerModel.tick(at(24 + 9, 30))
        precondition(readerModel.current.name == "第二节课")
        print("PASS: calendar precedence, daily exceptions, deletion, rollover")
        print(
            "PASS: schedule, transitions, bells, application policy, pass, restart, sleep, overlap, leave, report, midnight, weekends, tomato, streak"
        )
        if let arg = CommandLine.arguments.dropFirst().first, let port = Int(arg) {
            let coach = Coach(port: port)
            let listing = try await coach.list()
            let task = listing.tasks.first!
            try await coach.check(Assignment(id: "test", day: listing.date, task: task))
            let after = try await coach.list()
            precondition(after.tasks.first(where: { $0.id == task.id })?.done == true)
            print("PASS: local coach task listing and completion")
        }
        do {
            _ = try await Coach(port: 0).list()
            preconditionFailure("expected invalid port failure")
        } catch { print("PASS: offline fallback") }
    }
}
