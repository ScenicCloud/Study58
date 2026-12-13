import Foundation

// Only an invalidation signal travels on this channel. A fresh RPC checks membership for every read.
@MainActor final class RoomRealtime {
    private var socket: URLSessionWebSocketTask?
    private var listener: Task<Void, Never>?
    private var ticker: Task<Void, Never>?
    private var lastReply = Date()
    private var nextAttempt = Date.distantPast
    private(set) var ready = false
    private var key = ""
    private let session = URLSession(configuration: .ephemeral)

    func stop() {
        ready = false
        listener?.cancel()
        ticker?.cancel()
        socket?.cancel(with: .goingAway, reason: nil)
        socket = nil
        key = ""
    }

    func connect(_ config: RoomConfig, room: String, token: String, changed: @escaping @MainActor () -> Void) {
        guard config.valid, !token.isEmpty, Date() >= nextAttempt,
            let url = URL(
                string: "wss://" + config.url.dropFirst(8) + "/realtime/v1/websocket?apikey=" + config.key
                    + "&vsn=1.0.0")
        else { return }
        if key == room + token && socket != nil { return }
        stop()
        key = room + token
        let ws = session.webSocketTask(with: url)
        socket = ws
        lastReply = Date()
        ws.resume()
        listener = Task { [weak self] in
            let topic = "realtime:study58:" + room
            do {
                let cfg: [String: Any] = [
                    "private": true, "broadcast": ["ack": false, "self": false],
                    "presence": ["key": "", "enabled": false], "postgres_changes": [],
                ]
                let join: [String: Any] = [
                    "event": "phx_join", "topic": topic, "ref": "1", "join_ref": "1",
                    "payload": ["config": cfg, "access_token": token],
                ]
                let data = try JSONSerialization.data(withJSONObject: join)
                try await ws.send(.string(String(decoding: data, as: UTF8.self)))
                while !Task.isCancelled {
                    let received = try await ws.receive()
                    guard let self, self.socket === ws else { return }
                    guard case .string(let raw) = received,
                        let frame = try JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any],
                        let event = frame["event"] as? String
                    else { continue }
                    let payload = frame["payload"] as? [String: Any]
                    if event == "phx_error" || event == "phx_close" || payload?["status"] as? String == "error" {
                        break
                    }
                    if event == "phx_reply" && payload?["status"] as? String == "ok" {
                        self.lastReply = Date()
                        if frame["topic"] as? String == topic && !self.ready {
                            self.ready = true
                            changed()
                        }
                    } else if event == "broadcast" && frame["topic"] as? String == topic {
                        changed()
                    }
                }
            } catch { /* The next sync retries. Periodic reads continue until then. */  }
            self?.retry(ws)
        }
        ticker = Task { [weak self] in
            var seq = 1
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(20))
                    guard let self, self.socket === ws else { return }
                    if Date().timeIntervalSince(self.lastReply) > 36 { break }
                    seq += 1
                    try await ws.send(
                        .string(#"{"topic":"phoenix","event":"heartbeat","payload":{},"ref":"\#(seq)"}"#))
                } catch { break }
            }
            self?.retry(ws)
        }
    }
    private func retry(_ ws: URLSessionWebSocketTask) {
        guard socket === ws else { return }
        stop()
        nextAttempt = Date().addingTimeInterval(15)
    }
}
