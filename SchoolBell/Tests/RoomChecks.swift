import SwiftUI

// Fixtures never touch real credentials, course data or calendar permissions.
final class TestVault: RoomVault {
    var tokens: RoomTokens?
    func read() throws -> RoomTokens? { tokens }
    func write(_ value: RoomTokens?) throws { tokens = value }
}

@main @MainActor struct RoomChecks {
    static func render(_ model: ClockModel, _ name: String, _ dark: Bool = false) async throws {
        guard let folder = ProcessInfo.processInfo.environment["ROOM_IMAGES"] else { return }
        let root = RootView(model: model).background(Color(nsColor: .windowBackgroundColor)).environment(
            \.locale, Locale(identifier: "zh_CN")
        ).environment(\.colorScheme, dark ? .dark : .light)
        let host = NSHostingView(rootView: root)
        let rect = NSRect(x: 0, y: 0, width: 1050, height: 770)
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: dark ? .darkAqua : .aqua)
        window.contentView = host
        host.frame = rect
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(180))
        host.layoutSubtreeIfNeeded()
        guard let rep = host.bitmapImageRepForCachingDisplay(in: rect) else { throw BellError("无法渲染") }
        host.cacheDisplay(in: rect, to: rep)
        try rep.representation(using: .png, properties: [:])!.write(
            to: URL(fileURLWithPath: folder).appendingPathComponent(name + ".png"))
    }
    static func main() async throws {
        _ = NSApplication.shared
        let monday = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let clock = try ClockModel(store: Store(path: ":memory:"), date: monday)
        func at(_ hour: Int, _ minute: Int) -> Date { monday.addingTimeInterval(Double(hour * 3600 + minute * 60)) }
        clock.tick(at(8, 0))
        precondition(RoomPresence(clock).status == "away")
        precondition(clock.checkIn(clock.session, at: at(8,0)))
        precondition(RoomPresence(clock).status == "studying")
        clock.data.pass = Pass(bundle: "test", expires: at(8, 5), session: clock.session)
        precondition(RoomPresence(clock).status == "away" && RoomPresence(clock).endsAt == nil)
        clock.tick(at(8, 45))
        precondition(RoomPresence(clock).status == "resting" && RoomPresence(clock).endsAt != nil)
        clock.setSuspended(true, at: at(8, 46))
        precondition(RoomPresence(clock).status == "away")
        clock.setSuspended(false, at: at(9, 0))
        clock.tick(at(24, 0))
        precondition(RoomPresence(clock).todayFocusSeconds == 0 && RoomPresence(clock).localDate == "2026-12-15")
        clock.startPomodoro()
        precondition(RoomPresence(clock).status == "studying")
        clock.tick(at(24, 25))
        precondition(RoomPresence(clock).status == "resting")
        print("PASS: class, break, pass, lock, midnight, manual study")
        let cfg = RoomConfig(url: "http://127.0.0.1:58589", key: "test")
        precondition(!cfg.valid)
        let suite = "study58.test." + UUID().uuidString
        let prefs = UserDefaults(suiteName: suite)!
        let other = UserDefaults(suiteName: suite + ".b")!
        defer {
            prefs.removePersistentDomain(forName: suite)
            other.removePersistentDomain(forName: suite + ".b")
        }
        let vault = TestVault()
        let host = RoomController(defaults: prefs, injected: RoomAPI(cfg, vault: vault))
        let guest = RoomController(defaults: other, injected: RoomAPI(cfg, vault: TestVault()))
        let model = try ClockModel(store: Store(path: ":memory:"), classroom: host)
        model.page = .room
        try await render(model, "15-room-entry")
        func step(_ link: RoomController) async {
            link.refresh()
            link.pulse(model, visible: true)
            await link.settle()
            if !link.message.isEmpty { print(link.message) }
            precondition(!link.disconnected)
        }
        await host.perform("rooms", ["name": "五十八中 · 高三一班", "nickname": "林同学"])
        guard let code = host.invite else { throw BellError("创建班级失败 " + host.message) }
        await guest.perform("rooms/join", ["code": code, "nickname": "王小明"])
        precondition(guest.members.count == 2 && guest.invite == nil)
        await step(host)
        await step(guest)
        await step(host)
        precondition(host.members[1].status == RoomPresence(model).status)
        let moment = Date()
        model.tick(moment)
        let start = max(0, model.sec - 1)
        let lesson = Period(id: "calendar-attendance", name: "签到测试课", start: start,
                            end: min(86400, start + 600), kind: .course)
        model.replaceCourses([model.day: [lesson]])
        await step(guest)
        await step(host)
        precondition(host.members[1].status == "away")
        precondition(model.checkIn(model.session, at: moment))
        precondition(model.arrival?.seat == host.members.first?.seat)
        await step(guest)
        await step(host)
        precondition(host.members[1].status == "studying")
        print("PASS: room state transitioned after check-in")
        model.replaceCourses([:])
        model.tick(Date())
        await guest.perform("cheers", ["target": host.myID])
        await step(host)
        precondition(host.applause.contains("王小明"))
        host.applause = ""
        guest.setPaused(true)
        await step(guest)
        await step(host)
        precondition(host.members[1].status == "offline")
        guest.setPaused(false)
        model.setSuspended(true, at: Date())
        await step(guest)
        model.setSuspended(false, at: Date())
        await step(host)
        precondition(host.members[1].status == "away")
        vault.tokens?.expires = .distantPast
        let restarted = RoomController(defaults: prefs, injected: RoomAPI(cfg, vault: vault))
        await step(restarted)
        precondition(restarted.myID == host.myID && restarted.invite == code && restarted.owner)
        print("PASS: Swift HTTP, two independent users, resume, applause, pause, away, restore")

        if ProcessInfo.processInfo.environment["ROOM_IMAGES"] != nil {
            let fixture = [
                ("王小明", "studying", 22, 11320), ("陈一诺", "studying", 44, 18345), ("赵同学", "resting", 7, 7250),
                ("许晨", "away", 0, 5241), ("宋知远", "studying", 18, 9200),
            ]
            for (i, v) in fixture.enumerated() {
                let api = RoomAPI(cfg, vault: TestVault())
                if i > 0 {
                    _ = try await api.request(
                        "rooms/join", "POST", body: JSONEncoder().encode(["code": code, "nickname": v.0]))
                }
                var data: [String: Any] = ["status": v.1, "localDate": model.day, "todayFocusSeconds": v.3]
                if v.2 > 0 {
                    data["endsAt"] = ISO8601DateFormatter().string(
                        from: Date().addingTimeInterval(Double(v.2 * 60 + 15)))
                }
                if i == 0 {
                    await guest.perform("rooms/leave", [:])
                    _ = try await api.request(
                        "rooms/join", "POST", body: JSONEncoder().encode(["code": code, "nickname": v.0]))
                }
                _ = try await api.request("presence", "PUT", body: JSONSerialization.data(withJSONObject: data))
            }
            if model.canStart { model.startPomodoro() }
            await step(host)
            try await render(model, "16-room")
            model.selectTeacher(.liu)
            try await render(model, "17-room-dark", true)
            model.page = .today
            try await render(model, "18-room-today")
        }
        await host.perform("rooms/manage", ["action": "disband"])
        precondition(host.room == nil)
        let unavailable = RoomController(
            defaults: other,
            injected: RoomAPI(RoomConfig(url: "http://127.0.0.1:1", key: "test"), vault: TestVault()))
        await unavailable.perform("rooms", ["nickname": "离线", "name": "离线"])
        precondition(unavailable.disconnected)
        model.tick(model.now.addingTimeInterval(1))
        precondition(model.error.isEmpty)
        print("PASS: disband and unreachable service")
    }
}
