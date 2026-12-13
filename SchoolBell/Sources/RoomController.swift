import Combine
import Foundation

@MainActor final class RoomController: ObservableObject {
    @Published private(set) var config: RoomConfig?
    @Published private(set) var snapshot: RoomSnapshot?
    @Published private(set) var paused: Bool
    @Published private(set) var invite: String?
    @Published private(set) var working = false
    @Published private(set) var disconnected = false
    @Published private(set) var invalidIdentity = false
    @Published private(set) var restoring: Bool
    @Published var message = ""
    @Published var applause = ""
    @Published private(set) var cooldown: [String: Date] = [:]

    var room: StudyRoom? { snapshot?.room }
    var owner: Bool { room != nil && room?.ownerId == snapshot?.me }
    var members: [RoomMember] { snapshot?.members ?? [] }
    var myID: String { snapshot?.me ?? "" }
    var serverNow: Date { Date().addingTimeInterval(offset) }
    var studying: Int { members.filter { $0.id != myID && $0.state(serverNow) == "studying" }.count }
    private var offset: TimeInterval = 0
    private var api: RoomAPI?
    private let defaults: UserDefaults
    private var background: Task<Void, Never>?
    private let live = RoomRealtime()
    private var dirty = false
    var receivingPush: Bool { live.ready }
    private var sent: RoomPresence?
    private var reportedAt = Date.distantPast
    private var fetchedAt = Date.distantPast
    private var retry = Date.distantPast
    private var backoff = 2.0
    private var wasVisible = false
    private var closing = false
    private var applauseTask: Task<Void, Never>?
    private var lastClock = Date.distantPast

    init(defaults: UserDefaults = .standard, injected: RoomAPI? = nil) {
        self.defaults = defaults
        let stored = defaults.data(forKey: "room.config").flatMap {
            try? JSONDecoder().decode(RoomConfig.self, from: $0)
        }
        let resolved = stored?.valid == true ? stored : RoomConfig.bundled
        config = resolved
        paused = defaults.bool(forKey: "room.pause")
        restoring = defaults.bool(forKey: "room.joined") && (resolved != nil || injected != nil)
        api = injected ?? resolved.map { RoomAPI($0) }
    }

    func configure(_ value: RoomConfig) {
        guard !working, background == nil, room == nil, value.valid else {
            message = "请填写 https://项目编号.supabase.co 和 sb_publishable_ 开头的发布密钥。"
            return
        }
        defaults.set(try? JSONEncoder().encode(value), forKey: "room.config")
        config = value
        api = RoomAPI(value)
        invalidIdentity = false
        message = ""
        resetNetwork()
        refresh()
    }

    private func resetNetwork() {
        retry = .distantPast
        backoff = 2
        if disconnected { disconnected = false }
    }
    func refresh() {
        fetchedAt = .distantPast
        retry = .distantPast
        reportedAt = .distantPast
    }
    private func failed(_ error: Error) {
        if let issue = error as? RoomProblem {
            if issue.code == "not_member" {
                clearRoom()
            } else if issue.code == "unauthorized" {
                live.stop()
                invalidIdentity = true
                restoring = false
            } else if issue.code == "already_joined" {
                defaults.set(true, forKey: "room.joined")
                restoring = true
            }
            disconnected = false
            message = issue.localizedDescription
        } else if error is BellError {
            message = error.localizedDescription
        } else {
            disconnected = true
            if room == nil { message = "暂时无法连接自习室，请检查网络和联机配置。" }
        }
        retry = Date().addingTimeInterval(backoff)
        backoff = min(60, backoff * 2)
    }

    private func clearRoom() {
        live.stop()
        dirty = false
        snapshot = nil
        invite = nil
        restoring = false
        sent = nil
        paused = false
        cooldown = [:]
        applause = ""
        defaults.removeObject(forKey: "room.joined")
        defaults.removeObject(forKey: "room.pause")
        defaults.removeObject(forKey: "room.pendingHide")
    }

    private func apply(_ result: RoomSnapshot, api: RoomAPI) async {
        offset = result.serverTime.timeIntervalSinceNow
        fetchedAt = Date()
        restoring = false
        invalidIdentity = false
        if result.room == nil {
            clearRoom()
            return
        }
        if room?.id != result.room?.id {
            sent = nil
            fetchedAt = .distantPast
        }
        if !defaults.bool(forKey: "room.joined") { defaults.set(true, forKey: "room.joined") }
        snapshot = result
        invite = await api.savedInvite()
        if let room, let (cfg, token) = await api.realtimeCredentials() {
            live.connect(cfg, room: room.id, token: token) { [weak self] in self?.dirty = true }
        }
        let names = result.members.filter { result.cheers.contains($0.id) }.map(\.nickname)
        if !names.isEmpty {
            applauseTask?.cancel()
            applause =
                names.prefix(3).joined(separator: "、") + (names.count > 3 ? " 等 \(names.count) 位同学" : "") + " 为你加油！"
            applauseTask = Task { [weak self] in
                try? await Task.sleep(for: .seconds(7))
                if !Task.isCancelled { self?.applause = "" }
            }
        }
    }

    // The local clock never waits for networking. Snapshots and token refreshes are serialized.
    func pulse(_ model: ClockModel, visible: Bool) {
        guard let api, !closing, !invalidIdentity, room != nil || restoring else { return }
        let now = Date()
        if visible && !wasVisible { fetchedAt = .distantPast }
        wasVisible = visible
        if now < lastClock { refresh() }
        lastClock = now
        guard !working, background == nil, now >= retry else { return }
        let value = RoomPresence(model)
        let hide = defaults.bool(forKey: "room.pendingHide")
        let post = room != nil && !paused && (value.changed(from: sent) || now.timeIntervalSince(reportedAt) >= 15)
        let age = now.timeIntervalSince(fetchedAt)
        let fetch = age >= (visible && !live.ready ? 5 : 30) || (dirty && age >= 0.75)
        guard hide || post || fetch else { return }
        background = Task {
            defer { background = nil }
            do {
                if hide {
                    _ = try await api.request("presence", "DELETE")
                    defaults.removeObject(forKey: "room.pendingHide")
                }
                if !closing {
                    let sending = post && !paused
                    let payload: [String: RoomPresence] = sending ? ["beat": value] : [:]
                    dirty = false
                    if let result = try await api.request("sync", "POST", body: JSONEncoder().encode(payload)) {
                        if sending {
                            sent = value
                            reportedAt = Date()
                        }
                        if result.room == nil { message = "你已离开自习室，或班级已解散。" } else if disconnected { message = "" }
                        await apply(result, api: api)
                    }
                }
                resetNetwork()
            } catch { failed(error) }
        }
    }
    func settle() async { await background?.value }

    func setPaused(_ pause: Bool) {
        paused = pause
        defaults.set(pause, forKey: "room.pause")
        if pause { defaults.set(true, forKey: "room.pendingHide") }
        sent = nil
        refresh()
    }

    func perform(_ path: String, _ body: [String: String]) async {
        guard let api, !working, !closing else { return }
        working = true
        defer { working = false }
        await settle()
        message = ""
        if closing { return }
        let joining = path == "rooms" || path == "rooms/join"
        if joining { defaults.set(true, forKey: "room.joined") }
        do {
            if let result = try await api.request(path, "POST", body: JSONEncoder().encode(body)) {
                await apply(result, api: api)
                if joining { setPaused(false) }
            } else if path == "cheers", let id = body["target"] {
                cooldown[id] = Date().addingTimeInterval(60)
            }
            resetNetwork()
        } catch {
            if joining, !(error is RoomProblem), await api.hasSession() {
                restoring = true
                refresh()
            } else if joining {
                defaults.removeObject(forKey: "room.joined")
            }
            failed(error)
        }
    }

    func forgetIdentity() async {
        guard let api, invalidIdentity, !working else { return }
        do { try await api.forget() } catch {
            message = error.localizedDescription
            return
        }
        clearRoom()
        invalidIdentity = false
        message = ""
        resetNetwork()
    }

    var needsGoodbye: Bool { room != nil && (!paused || defaults.bool(forKey: "room.pendingHide")) }
    func goodbye() async {
        closing = true
        live.stop()
        await settle()
        if needsGoodbye, let api { _ = try? await api.request("presence", "DELETE") }
    }
}
