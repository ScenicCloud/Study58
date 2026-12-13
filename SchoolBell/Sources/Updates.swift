import AppKit
import CryptoKit
import SwiftUI

struct MacRelease: Sendable {
    static let repo = "https://github.com/ScenicCloud/Study58"
    static let endpoint = URL(string: "https://api.github.com/repos/ScenicCloud/Study58/releases/latest")!
    static let current =
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0.0.0"
    let version: String
    let size: Int
    let digest: String
    var page: URL { URL(string: Self.repo + "/releases/tag/v" + version)! }
    var url: URL { URL(string: Self.repo + "/releases/download/v\(version)/Study58-\(version)-macOS-arm64.zip")! }

    private struct Release: Decodable {
        struct Asset: Decodable {
            let name, state: String
            let size: Int
            let digest: String?
        }
        let tag_name: String
        let draft, prerelease: Bool
        let assets: [Asset]
    }

    static func parse(_ data: Data, current: String) throws -> Self? {
        let r = try JSONDecoder().decode(Release.self, from: data)
        guard !r.draft, !r.prerelease else { return nil }
        func parts(_ value: String) throws -> [Int] {
            let n = value.split(separator: ".").compactMap { Int($0) }
            guard n.count == 3, n.allSatisfy({ (0...99999).contains($0) }),
                n.map(String.init).joined(separator: ".") == value
            else {
                throw BellError("正式版标签需要使用 v主版本.次版本.修订号")
            }
            return n
        }
        let version = String(r.tag_name.dropFirst())
        guard r.tag_name.hasPrefix("v") else { throw BellError("版本标签格式不正确") }
        guard try parts(current).lexicographicallyPrecedes(parts(version)) else { return nil }
        guard
            let asset = r.assets.first(where: {
                $0.name == "Study58-\(version)-macOS-arm64.zip" && $0.state == "uploaded"
            })
        else { throw BellError("新版本暂缺 Apple Silicon 更新包。") }
        guard (1...134_217_728).contains(asset.size), let hash = asset.digest, hash.hasPrefix("sha256:"),
            hash.count == 71, hash.dropFirst(7).allSatisfy({ $0.isHexDigit })
        else { throw BellError("无法验证此版本的更新包，请查看发布页。") }
        return Self(version: version, size: asset.size, digest: String(hash.dropFirst(7)).lowercased())
    }

    static func request(_ url: URL, timeout: Double) -> URLRequest {
        var req = URLRequest(url: url, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: timeout)
        req.setValue("Study58/\(current)", forHTTPHeaderField: "User-Agent")
        return req
    }
    static func check(current: String = current) async throws -> Self? {
        let (data, response) = try await URLSession.shared.data(for: request(endpoint, timeout: 20))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw BellError("暂时无法检查更新，请稍后重试。") }
        return try parse(data, current: current)
    }
    func download() async throws -> URL {
        let (file, response) = try await URLSession.shared.download(for: Self.request(url, timeout: 180))
        guard (response as? HTTPURLResponse)?.statusCode == 200 else { throw BellError("下载失败，请稍后重试。") }
        return file
    }
    private func run(_ path: String, _ args: [String]) throws {
        let tool = Process()
        tool.executableURL = URL(fileURLWithPath: path)
        tool.arguments = args
        try tool.run()
        tool.waitUntilExit()
        guard tool.terminationStatus == 0 else { throw BellError("无法解压或验证应用，当前版本已保留。") }
    }
    func stage(_ archive: URL, beside target: URL) throws -> URL {
        let contents = try Data(contentsOf: archive, options: .mappedIfSafe)
        guard contents.count == size,
            SHA256.hash(data: contents).map({ String(format: "%02x", $0) }).joined() == digest
        else { throw BellError("更新包 SHA-256 校验失败，已取消安装。") }
        let fm = FileManager.default
        let folder = try fm.url(
            for: .itemReplacementDirectory, in: .userDomainMask, appropriateFor: target, create: true
        ).resolvingSymlinksInPath()
        do {
            try run("/usr/bin/ditto", ["-x", "-k", archive.path, folder.path])
            let app = folder.appendingPathComponent("58做题家.app")
            guard let paths = fm.enumerator(at: folder, includingPropertiesForKeys: [.isSymbolicLinkKey]) else {
                throw BellError("无法检查解压内容。")
            }
            for case let child as URL in paths {
                if try child.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink == true {
                    throw BellError("应用包含意外的符号链接。")
                }
            }
            let executable = app.appendingPathComponent("Contents/MacOS/SchoolBell")
            guard app.resolvingSymlinksInPath().standardizedFileURL.path == app.standardizedFileURL.path,
                fm.isExecutableFile(atPath: executable.path),
                let plist = NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist")),
                plist["CFBundleIdentifier"] as? String == "local.studycoach.schoolbell",
                plist["CFBundleExecutable"] as? String == "SchoolBell",
                plist["CFBundleShortVersionString"] as? String == version
            else { throw BellError("应用标识或版本与发布标签不一致。") }
            try run("/usr/bin/codesign", ["--verify", "--deep", "--strict", app.path])
            return app
        } catch {
            try? fm.removeItem(at: folder)
            throw error
        }
    }

    // Swap two complete bundles on the same filesystem, with the old one kept for rollback.
    static func swap(_ staged: URL, _ installed: URL) throws {
        guard renamex_np(staged.path, installed.path, UInt32(RENAME_SWAP)) == 0 else {
            throw BellError("无法替换应用。请把它移到可写的「应用程序」目录，或从发布页手动更新。")
        }
    }

    static func install(_ staged: URL, over target: URL) throws {
        let helper = Process()
        helper.executableURL = URL(fileURLWithPath: "/bin/sh")
        // All file paths are separate arguments, never shell source.
        helper.arguments = [
            "-c",
            """
            while kill -0 "$1" 2>/dev/null; do sleep 0.2; done
            if /usr/bin/open "$2"; then
              /bin/rm -rf "$3"
              /bin/rmdir "$(dirname "$3")" 2>/dev/null || :
            else
              /usr/bin/open -R "$3"
            fi
            """, "Study58", String(ProcessInfo.processInfo.processIdentifier), target.path, staged.path,
        ]
        try swap(staged, target)
        do { try helper.run() } catch {
            try swap(staged, target)
            throw error
        }
    }
}

@MainActor final class SoftwareUpdates: ObservableObject {
    @Published var release: MacRelease?
    @Published var status = "更新来自 GitHub 正式发布页"
    @Published var checking = false
    @Published var downloading = false
    @Published var automatic = UserDefaults.standard.object(forKey: "automaticUpdates") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(automatic, forKey: "automaticUpdates")
            if automatic { next = .distantPast }
        }
    }
    private var next = Date.distantPast
    private var job: Task<Void, Never>?
    func poll() { if automatic && Date() >= next { check() } }
    func check() {
        guard !checking && !downloading else { return }
        checking = true
        next = Date().addingTimeInterval(86400)
        status = "正在检查更新…"
        Task {
            defer { checking = false }
            do {
                release = try await MacRelease.check()
                status =
                    release.map { "发现新版本 " + $0.version } ?? "已是最新版本 · "
                    + Date().formatted(date: .abbreviated, time: .shortened)
            } catch {
                next = Date().addingTimeInterval(3600)
                status = (error as? BellError)?.errorDescription ?? "检查失败，请稍后重试或查看 GitHub 发布页。"
            }
        }
    }
    func cancel() { job?.cancel() }
    func install() {
        guard !checking && !downloading, let release else { return }
        downloading = true
        status = "正在下载 \(release.version)…"
        let target = Bundle.main.bundleURL
        job = Task {
            defer {
                downloading = false
                job = nil
            }
            do {
                let file = try await release.download()
                defer { try? FileManager.default.removeItem(at: file) }
                try Task.checkCancellation()
                status = "正在校验和准备安装…"
                let app = try await Task.detached { try release.stage(file, beside: target) }.value
                if Task.isCancelled {
                    try? FileManager.default.removeItem(at: app.deletingLastPathComponent())
                    throw CancellationError()
                }
                try MacRelease.install(app, over: target)
                NSApp.terminate(nil)
            } catch {
                status =
                    Task.isCancelled ? "下载已取消" : ((error as? BellError)?.errorDescription ?? "更新未完成，请重试或前往发布页下载。")
            }
        }
    }
}

struct UpdatesCard: View {
    @ObservedObject var updates: SoftwareUpdates
    @State private var confirm = false
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("软件更新  ·  \(MacRelease.current)  /  Apple Silicon").font(.title3.bold())
            Toggle("启动时及每 24 小时自动检查", isOn: $updates.automatic).toggleStyle(.switch)
            Text(updates.status).foregroundStyle(.secondary)
            HStack {
                if updates.downloading {
                    ProgressView().controlSize(.small)
                    Button("取消下载") { updates.cancel() }
                } else {
                    if updates.release != nil {
                        Button("下载并重启") { confirm = true }.actionStyle().disabled(updates.checking)
                    }
                    Button("检查更新") { updates.check() }.disabled(updates.checking)
                }
                Link(
                    "版本说明",
                    destination: updates.release?.page ?? URL(string: MacRelease.repo + "/releases/latest")!)
            }
        }.frame(maxWidth: .infinity, alignment: .leading).card()
            .alert("下载并重启 58做题家？", isPresented: $confirm) {
                Button("取消", role: .cancel) {}
                Button("下载并重启") { updates.install() }
            } message: {
                Text("校验通过后会退出并重新打开，学习记录和设置会保留。")
            }
    }
}
struct UpdateBadge: View {
    @ObservedObject var updates: SoftwareUpdates
    let show: () -> Void
    var body: some View {
        if let release = updates.release {
            Button("新版 " + release.version, action: show).buttonStyle(.borderedProminent)
        }
    }
}
