import Foundation
import SQLite3

struct BellError: LocalizedError {
    var errorDescription: String?
    init(_ message: String) { errorDescription = message }
}

final class Store {
    private var db: OpaquePointer?
    init(path: String) throws {
        guard sqlite3_open(path, &db) == SQLITE_OK else { throw failure }
        sqlite3_busy_timeout(db, 1000)
        guard
            sqlite3_exec(
                db, "CREATE TABLE IF NOT EXISTS state(id INTEGER PRIMARY KEY, value BLOB NOT NULL)", nil, nil, nil)
                == SQLITE_OK
        else { throw failure }
    }
    deinit { sqlite3_close(db) }

    private var failure: BellError { BellError(String(cString: sqlite3_errmsg(db))) }

    func read() throws -> BellData? {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "SELECT value FROM state WHERE id=1", -1, &stmt, nil) == SQLITE_OK else {
            throw failure
        }
        defer { sqlite3_finalize(stmt) }
        switch sqlite3_step(stmt) {
        case SQLITE_DONE: return nil
        case SQLITE_ROW:
            guard let bytes = sqlite3_column_blob(stmt, 0) else { throw failure }
            let data = Data(bytes: bytes, count: Int(sqlite3_column_bytes(stmt, 0)))
            return try JSONDecoder().decode(BellData.self, from: data)
        default: throw failure
        }
    }

    func save(_ value: BellData) throws {
        let data = try JSONEncoder().encode(value)
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "INSERT OR REPLACE INTO state VALUES (1, ?)", -1, &stmt, nil) == SQLITE_OK
        else { throw failure }
        defer { sqlite3_finalize(stmt) }
        try data.withUnsafeBytes { bytes in
            guard sqlite3_bind_blob(stmt, 1, bytes.baseAddress, Int32(bytes.count), nil) == SQLITE_OK,
                sqlite3_step(stmt) == SQLITE_DONE
            else { throw failure }
        }
    }
}

struct Coach {
    let port: Int
    struct Listing: Decodable {
        let date: String
        let tasks: [StudyTask]
    }
    struct Response: Decodable { let result: String }

    private func send(_ payload: [String: Any]? = nil) async throws -> Data {
        guard (1...65535).contains(port), let url = URL(string: "http://127.0.0.1:\(port)/api") else {
            throw BellError("端口无效")
        }
        var request = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 4)
        if let payload {
            request.httpMethod = "POST"
            request.setValue("application/json", forHTTPHeaderField: "Content-Type")
            request.httpBody = try JSONSerialization.data(withJSONObject: payload)
        }
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
            throw BellError("任务已变更，请刷新「晋升之路」")
        }
        return data
    }

    func list() async throws -> Listing {
        try JSONDecoder().decode(Listing.self, from: await send())
    }

    func check(_ assignment: Assignment) async throws {
        let reply = try await send([
            "op": "toggle", "id": assignment.task.id, "done": true, "date": assignment.day,
        ])
        _ = try JSONDecoder().decode(Response.self, from: reply)
    }
}
