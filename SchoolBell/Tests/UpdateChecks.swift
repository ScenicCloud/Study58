import CryptoKit
import Foundation

@main struct UpdateChecks {
    static func main() async throws {
        func sample(_ version: String, draft: Bool = false, pre: Bool = false, suffix: String = "macOS-arm64.zip")
            throws -> MacRelease?
        {
            let json: [String: Any] = [
                "tag_name": "v" + version, "draft": draft, "prerelease": pre,
                "assets": [
                    [
                        "name": "Study58-\(version)-\(suffix)", "state": "uploaded", "size": 3,
                        "digest": "sha256:" + String(repeating: "a", count: 64),
                    ]
                ],
            ]
            return try MacRelease.parse(JSONSerialization.data(withJSONObject: json), current: "2.4.0")
        }
        let newer = try sample("2.10.1")!
        precondition(newer.url.lastPathComponent == "Study58-2.10.1-macOS-arm64.zip")
        for r in try [sample("2.4.0"), sample("2.3.0"), sample("2.5.0", draft: true), sample("3.0.0", pre: true)] {
            precondition(r == nil)
        }
        precondition((try? sample("2.6.0-beta.2")) == nil)
        precondition((try? sample("2.6.0", suffix: "Windows-x64-Portable.zip")) == nil)
        let fm = FileManager.default
        let work = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try fm.createDirectory(at: work, withIntermediateDirectories: true)
        defer { try? fm.removeItem(at: work) }
        let target = work.appendingPathComponent("58做题家.app")
        try fm.createDirectory(at: target, withIntermediateDirectories: true)
        let bogus = work.appendingPathComponent("bad.zip")
        try Data("abc".utf8).write(to: bogus)
        do {
            _ = try newer.stage(bogus, beside: target)
            preconditionFailure("wrong hash accepted")
        } catch let error as BellError { precondition(error.localizedDescription.contains("SHA-256")) }
        print("PASS version ordering, draft, prerelease, target and SHA-256")
        if CommandLine.arguments.contains("--live") {
            guard let r = try await MacRelease.check(current: "0.0.0") else { throw BellError("no live release") }
            let download = try await r.download()
            defer { try? fm.removeItem(at: download) }
            let bytes = try Data(contentsOf: download)
            let hash = SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined()
            precondition(hash == r.digest && bytes.count == r.size)
            print("PASS download and verify", r.version)
        }
        if let index = CommandLine.arguments.firstIndex(of: "--archive") {
            let archive = URL(fileURLWithPath: CommandLine.arguments[index + 1])
            let bytes = try Data(contentsOf: archive)
            let r = MacRelease(
                version: CommandLine.arguments[index + 2], size: bytes.count,
                digest: SHA256.hash(data: bytes).map { String(format: "%02x", $0) }.joined())
            let staged = try r.stage(archive, beside: target)
            defer { try? fm.removeItem(at: staged.deletingLastPathComponent()) }
            try MacRelease.swap(staged, target)
            precondition(
                fm.isExecutableFile(atPath: target.appendingPathComponent("Contents/MacOS/SchoolBell").path))
            try MacRelease.swap(staged, target)
            print("PASS extraction, signature, bundle, version and reversible swap")
        }
    }
}
