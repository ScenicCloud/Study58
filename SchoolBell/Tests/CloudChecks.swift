import AppKit

// Explicit live test. No access to user credentials, calendar, SQLite files or coursework.
private final class MemoryVault: RoomVault {
    private var state: RoomTokens?
    func read() throws -> RoomTokens? { state }
    func write(_ value: RoomTokens?) throws { state = value }
}

@main @MainActor struct CloudChecks {
    static func main() async {
        do { try await run() } catch {
            print("联机测试未完成 ·", error.localizedDescription)
            exit(1)
        }
    }
    static func run() async throws {
        let cfg = try JSONDecoder().decode(
            RoomConfig.self, from: Data(contentsOf: URL(fileURLWithPath: "RoomConfig.json")))
        guard cfg.valid else { throw BellError("联机配置不正确") }
        var req = URLRequest(url: URL(string: cfg.url + "/auth/v1/settings")!)
        req.setValue(cfg.key, forHTTPHeaderField: "apikey")
        let (data, _) = try await URLSession.shared.data(for: req)
        let settings = try JSONSerialization.jsonObject(with: data) as? [String: Any]
        let external = settings?["external"] as? [String: Any]
        guard external?["anonymous_users"] as? Bool == true else {
            throw BellError("请在项目 Authentication → Sign In / Providers 中开启 Allow anonymous sign-ins 并保存。")
        }
        guard CommandLine.arguments.contains("--live") else {
            print("匿名登录已打开。")
            return
        }
        let host = RoomAPI(cfg, vault: MemoryVault())
        let peer = RoomAPI(cfg, vault: MemoryVault())
        let live = RoomRealtime()
        var count = 0
        func expect(_ ok: Bool, _ message: String) throws { if !ok { throw BellError(message) } }
        func wait(_ event: String, for test: () -> Bool) async throws {
            for _ in 0..<200 {
                if test() { return }
                try await Task.sleep(for: .milliseconds(100))
            }
            throw BellError("实时通道未收到预期事件 · \(event)")
        }
        func post(_ api: RoomAPI, _ path: String, _ args: [String: String]) async throws -> RoomSnapshot? {
            try await api.request(path, "POST", body: JSONEncoder().encode(args))
        }
        guard let a = try await post(host, "rooms", ["name": "58 联调 · 自动清理", "nickname": "联调甲"]),
            let id = a.room?.id, let code = a.inviteCode, let (_, token) = await host.realtimeCredentials()
        else { throw BellError("创建测试室失败") }
        print("PASS: 云端匿名登录、创建房间")
        do {
            live.connect(cfg, room: id, token: token) { count += 1 }
            try await wait("订阅确认") { live.ready }
            let beforeJoin = count
            guard let b = try await post(peer, "rooms/join", ["nickname": "联调乙", "code": code]),
                b.members.count == 2
            else { throw BellError("第二个身份加入失败") }
            try await wait("成员加入") { count > beforeJoin }
            let beforeStudy = count
            let model = try ClockModel(store: Store(path: ":memory:"))
            if model.canStart { model.startPomodoro() }
            let value = RoomPresence(model)
            _ = try await peer.request("sync", "POST", body: JSONEncoder().encode(["beat": value]))
            try await wait("学习状态变化") { count > beforeStudy }
            let view = try await post(host, "sync", [:])
            try expect(view?.members.last?.status == value.status && view?.members.last?.id == b.me, "读取成员失败")
            print("PASS: 邀请码、心跳与跨身份读取")
            // Cross a Phoenix heartbeat before the remaining checks.
            try await Task.sleep(for: .seconds(22))
            try expect(live.ready, "实时连接已中断")
            let before = count
            _ = try await post(peer, "cheers", ["target": a.me])
            try await wait("加油") { count > before }
            let delivered = try await post(host, "sync", [:])
            try expect(delivered?.cheers == [b.me], "加油消息不匹配")
            let beforePause = count
            _ = try await peer.request("presence", "DELETE")
            try await wait("暂停共享") { count > beforePause }
            let after = try await post(host, "sync", [:])
            try expect(after?.members.last?.status == "offline", "暂停共享失败")
            print("PASS: 私有实时通道、加油与暂停共享")
        } catch {
            live.stop()
            _ = try await post(host, "rooms/manage", ["action": "disband"])
            throw error
        }
        live.stop()
        _ = try await post(host, "rooms/manage", ["action": "disband"])
        let empty = try await post(peer, "sync", [:])
        try expect(empty?.room == nil && empty?.members.isEmpty == true, "测试室清理失败")
        print("PASS: 测试室已清理")
    }
}
