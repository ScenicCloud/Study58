import Foundation
import Security

struct RoomConfig: Codable, Equatable {
    var url: String
    var key: String
    var valid: Bool {
        url.range(of: #"^https://[a-z0-9-]+\.supabase\.co$"#, options: .regularExpression) != nil
            && key.range(of: #"^sb_publishable_[A-Za-z0-9_-]{12,}$"#, options: .regularExpression) != nil
    }
    static var bundled: RoomConfig? {
        guard let path = Bundle.main.url(forResource: "RoomConfig", withExtension: "json"),
            let data = try? Data(contentsOf: path),
            let config = try? JSONDecoder().decode(Self.self, from: data), config.valid
        else { return nil }
        return config
    }
}

struct RoomPresence: Encodable, Equatable {
    let status: String
    let localDate: String
    let todayFocusSeconds: Int
    let endsAt: String?

    @MainActor init(_ model: ClockModel) {
        let away = model.trackingPaused || model.awaitingSeat
        let kind = model.current.kind
        status = away ? "away" : model.focus ? "studying" : "resting"
        localDate = model.day
        todayFocusSeconds = model.record.total
        let timed =
            model.focus || kind == .rest || kind == .pause || (kind == .free && model.current.name == "课间休息")
        let end = floor(model.now.timeIntervalSince1970) + Double(model.remaining)
        endsAt = !away && timed ? ISO8601DateFormatter().string(from: Date(timeIntervalSince1970: end)) : nil
    }
    func changed(from last: Self?) -> Bool {
        last?.status != status || last?.localDate != localDate || last?.endsAt != endsAt
    }
}

struct StudyRoom: Codable {
    let id, name, ownerId: String
}
struct RoomMember: Codable, Identifiable {
    let id, nickname: String
    let seat: Int
    let status: String
    let endsAt, seenAt: Date?
    let todayFocusSeconds: Int?
    init(from decoder: Decoder) throws {
        if var compact = try? decoder.unkeyedContainer() {
            id = try compact.decode(String.self)
            nickname = try compact.decode(String.self)
            seat = try compact.decode(Int.self)
            status = try compact.decode(String.self)
            endsAt = try compact.decodeIfPresent(Double.self).map(Date.init(timeIntervalSince1970:))
            todayFocusSeconds = try compact.decodeIfPresent(Int.self)
            seenAt = try compact.decodeIfPresent(Double.self).map(Date.init(timeIntervalSince1970:))
        } else {
            let row = try decoder.container(keyedBy: CodingKeys.self)
            id = try row.decode(String.self, forKey: .id)
            nickname = try row.decode(String.self, forKey: .nickname)
            seat = try row.decode(Int.self, forKey: .seat)
            status = try row.decode(String.self, forKey: .status)
            endsAt = try row.decodeIfPresent(Date.self, forKey: .endsAt)
            todayFocusSeconds = try row.decodeIfPresent(Int.self, forKey: .todayFocusSeconds)
            seenAt = try row.decodeIfPresent(Date.self, forKey: .seenAt)
        }
    }
    func state(_ now: Date) -> String {
        guard let seenAt, now.timeIntervalSince(seenAt) < 45 else { return "offline" }
        if let endsAt, endsAt <= now { return "away" }
        return status
    }
}
struct RoomSnapshot: Codable {
    let me: String
    let serverTime: Date
    let room: StudyRoom?
    let members: [RoomMember]
    let cheers: [String]
    let inviteCode: String?
}
struct RoomProblem: LocalizedError {
    let code: String
    var errorDescription: String? {
        [
            "invalid_name": "昵称限 1–16 字，班级名称限 1–24 字。", "invalid_code": "邀请码无效或已重置。",
            "full": "这个班已经坐满了。", "already_joined": "你已经在一个班级中，正在刷新。",
            "not_member": "你已不在这个自习室。", "forbidden": "仅房主可以执行此操作。",
            "transfer_first": "请先转让房主，或解散班级。", "slow_down": "操作太快，请稍后再试。",
            "invalid_target": "同学已离开，请刷新后再试。", "conflict": "座位有变化，请重试。",
            "unauthorized": "身份已失效，请重新连接。", "auth": "登录失败，请检查项目地址、发布密钥和匿名登录设置。",
            "missing": "未找到联机服务，请检查项目和函数部署。", "invalid_presence": "同步失败，请检查系统时间。",
        ][code] ?? "联机服务暂时不可用，请稍后再试。"
    }
}

struct RoomTokens: Codable {
    var access, refresh: String
    var expires: Date
    var invitation: String?
    var roomID: String?
}

protocol RoomVault {
    func read() throws -> RoomTokens?
    func write(_ value: RoomTokens?) throws
}

struct KeychainVault: RoomVault {
    let account: String
    private var query: [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "local.studycoach.schoolbell.room",
            kSecAttrAccount as String: account,
        ]
    }
    func read() throws -> RoomTokens? {
        var q = query
        q[kSecReturnData as String] = true
        var item: CFTypeRef?
        let result = SecItemCopyMatching(q as CFDictionary, &item)
        if result == errSecItemNotFound { return nil }
        guard result == errSecSuccess, let data = item as? Data else { throw BellError("无法读取联机凭证，请解锁钥匙串。") }
        return try JSONDecoder().decode(RoomTokens.self, from: data)
    }
    func write(_ value: RoomTokens?) throws {
        var q = query
        guard let value else {
            let status = SecItemDelete(q as CFDictionary)
            guard status == errSecSuccess || status == errSecItemNotFound else { throw BellError("无法移除联机凭证。") }
            return
        }
        let data = try JSONEncoder().encode(value)
        var status = SecItemUpdate(q as CFDictionary, [kSecValueData as String: data] as CFDictionary)
        if status == errSecItemNotFound {
            q[kSecValueData as String] = data
            q[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
            status = SecItemAdd(q as CFDictionary, nil)
        }
        guard status == errSecSuccess else { throw BellError("无法保存联机凭证，请检查钥匙串权限。") }
    }
}

private final class RoomRedirectGuard: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
        newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void
    ) {
        completionHandler(nil)
    }
}

// Only one request is issued by the room controller at a time, including refresh-token rotation.
actor RoomAPI {
    private let config: RoomConfig
    private let vault: RoomVault
    private var tokens: RoomTokens?
    private let session: URLSession
    init(_ config: RoomConfig, vault: RoomVault? = nil) {
        self.config = config
        self.vault = vault ?? KeychainVault(account: config.url)
        let options = URLSessionConfiguration.ephemeral
        options.timeoutIntervalForRequest = 9
        options.timeoutIntervalForResource = 12
        options.urlCache = nil
        options.httpShouldSetCookies = false
        session = URLSession(configuration: options, delegate: RoomRedirectGuard(), delegateQueue: nil)
    }
    private func send(_ path: String, _ method: String, _ payload: Data?, _ access: String?) async throws -> (
        Int, Data
    ) {
        guard let url = URL(string: config.url + path) else { throw RoomProblem(code: "auth") }
        var req = URLRequest(url: url)
        req.httpMethod = method
        req.httpBody = payload
        req.setValue(config.key, forHTTPHeaderField: "apikey")
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        if let access { req.setValue("Bearer " + access, forHTTPHeaderField: "Authorization") }
        let (data, response) = try await session.data(for: req)
        return ((response as? HTTPURLResponse)?.statusCode ?? 0, data)
    }
    private struct Login: Decodable {
        let access_token, refresh_token: String
        let expires_in: Int
    }
    private func login(_ force: Bool = false, allowSignup: Bool = false) async throws -> String {
        if tokens == nil { tokens = try vault.read() }
        if !force, let tokens, tokens.expires.timeIntervalSinceNow > 90 { return tokens.access }
        let previous = tokens
        guard previous != nil || allowSignup else { throw RoomProblem(code: "unauthorized") }
        let path = previous == nil ? "signup" : "token?grant_type=refresh_token"
        let body = previous.map { ["refresh_token": $0.refresh] } ?? [:]
        let (status, data) = try await send("/auth/v1/" + path, "POST", JSONEncoder().encode(body), nil)
        guard status < 300 else {
            if status == 429 { throw RoomProblem(code: "slow_down") }
            if status >= 500 { throw URLError(.badServerResponse) }
            throw RoomProblem(code: previous == nil || status == 401 ? "auth" : "unauthorized")
        }
        let auth = try JSONDecoder().decode(Login.self, from: data)
        let fresh = RoomTokens(
            access: auth.access_token, refresh: auth.refresh_token,
            expires: Date().addingTimeInterval(Double(auth.expires_in)), invitation: previous?.invitation,
            roomID: previous?.roomID)
        try vault.write(fresh)
        tokens = fresh
        return fresh.access
    }
    func forget() throws {
        try vault.write(nil)
        tokens = nil
    }
    func realtimeCredentials() -> (RoomConfig, String)? {
        guard config.valid, let tokens else { return nil }
        return (config, tokens.access)
    }
    func hasSession() -> Bool { tokens != nil }
    func savedInvite() -> String? { tokens?.invitation }

    func request(_ path: String, _ method: String, body: Data? = nil) async throws -> RoomSnapshot? {
        let token = try await login(allowSignup: path == "rooms" || path == "rooms/join")
        let url = path == "sync" ? "/rest/v1/rpc/study58_sync" : "/functions/v1/study-room/v1/" + path
        var (status, data) = try await send(url, method, body, token)
        if status == 401 { (status, data) = try await send(url, method, body, login(true)) }
        guard (200...299).contains(status) else {
            if status >= 500 { throw URLError(.badServerResponse) }
            let problem = try? JSONDecoder().decode([String: String].self, from: data)
            throw RoomProblem(code: problem?["error"] ?? (status == 404 ? "missing" : "auth"))
        }
        if path == "presence" || path == "cheers" { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { d in
            let text = try d.singleValueContainer().decode(String.self)
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
            if let date = iso.date(from: text) ?? ISO8601DateFormatter().date(from: text) { return date }
            throw BellError("服务端时间格式错误。")
        }
        let response = try decoder.decode(RoomSnapshot.self, from: data)
        if var t = tokens {
            let current = response.room
            let invite =
                current?.ownerId == response.me
                ? response.inviteCode ?? (t.roomID == current?.id ? t.invitation : nil) : nil
            if invite != t.invitation || current?.id != t.roomID {
                t.invitation = invite
                t.roomID = current?.id
                try vault.write(t)
                tokens = t
            }
        }
        return response
    }
}
