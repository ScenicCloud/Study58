import SwiftUI

@main @MainActor struct InterceptionChecks {
  static func main() async throws {
    let app = NSApplication.shared
    app.setActivationPolicy(.regular)
    let base = Calendar.current.date(from: DateComponents(year: 2026, month: 12, day: 14, hour: 8))!
    let clock = try ClockModel(store: Store(path: ":memory:"), date: base)
    precondition(clock.checkIn(clock.session, at: base))
    let id = "com.bytedance.douyin.desktop"
    let service = Interception(clock)
    var closed = 0
    clock.dismissBlock = {
      service.clear()
      closed += 1
    }
    let bounds = CGRect(x: -320, y: 20, width: 400, height: 300)
    let cover = CGRect(x: -150, y: 40, width: 210, height: 120)
    let pieces = WindowRegions.subtract(cover, from: bounds)
    precondition(pieces.count == 4 && pieces.allSatisfy { $0.intersection(cover).isEmpty })
    precondition(pieces.reduce(CGFloat.zero) { $0 + $1.width * $1.height } == 400 * 300 - 210 * 120)
    precondition(WindowRegions.subtract(bounds, from: bounds).isEmpty)
    clock.beginInterception(id)
    clock.startWait()
    for i in 1...30 {
      clock.beginInterception(id)
      clock.setPhase(.shielding)
      clock.tick(base.addingTimeInterval(Double(i)))
      if i == 29 {
        clock.grant()
        precondition(clock.pass == nil)
      }
    }
    precondition(clock.record.total == 0 && clock.record.interruptions == 1 && clock.remaining == 2670)
    precondition(RoomPresence(clock).status == "away" && RoomPresence(clock).endsAt == nil)
    // Use a test-only ID for the grant so no real entertainment app is activated.
    let fake = "local.study58.guard.fixture"
    clock.data.blocked[fake] = "测试应用"
    clock.beginInterception(fake)
    clock.startWait()
    for i in 31...60 { clock.tick(base.addingTimeInterval(Double(i))) }
    clock.grant()
    precondition(clock.warning == nil && clock.pass?.bundle == fake && closed == 2 && clock.shouldBlock(id))
    for i in 61...360 { clock.tick(base.addingTimeInterval(Double(i))) }
    precondition(clock.pass == nil && clock.record.total == 0 && clock.shouldBlock(fake))
    clock.beginInterception(id)
    clock.setPhase(.hidden)
    clock.tick(base.addingTimeInterval(361))
    precondition(clock.record.total == 1 && RoomPresence(clock).status == "studying")
    clock.setPhase(.shielding)
    clock.setSuspended(true, at: base.addingTimeInterval(362))
    precondition(clock.warning == nil && clock.record.total == 1)
    clock.setSuspended(false, at: base.addingTimeInterval(363))
    clock.beginInterception(id)
    clock.tick(base.addingTimeInterval(2700))
    precondition(clock.warning == nil && !clock.focus && !clock.trackingPaused)
    print("PASS retry deduplication, masks, failed timing, room presence, pass, lock and class boundary")

    if let folder = ProcessInfo.processInfo.environment["PANEL_IMAGES"] {
      let demo = try ClockModel(store: Store(path: ":memory:"), date: base.addingTimeInterval(762))
      demo.beginInterception(id)
      let rect = NSRect(x: 0, y: 0, width: 492, height: 360)
      for teacher in StudyTeacher.allCases {
        demo.selectTeacher(teacher)
        demo.setPhase(teacher == .liu ? .shielding : .hidden)
        let host = NSHostingView(rootView: WarningPanel(model: demo))
        let window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        window.appearance = NSAppearance(named: teacher == .gao ? .darkAqua : .aqua)
        window.contentView = host
        host.frame = rect
        host.layoutSubtreeIfNeeded()
        try await Task.sleep(for: .milliseconds(100))
        host.layoutSubtreeIfNeeded()
        let rep = host.bitmapImageRepForCachingDisplay(in: rect)!
        host.cacheDisplay(in: rect, to: rep)
        let image = rep.representation(using: .png, properties: [:])!
        try image.write(to: URL(fileURLWithPath: folder).appendingPathComponent(teacher.rawValue + ".png"))
      }
    }
    guard let fixture = ProcessInfo.processInfo.environment["GUARD_FIXTURE"] else { return }
    let url = URL(fileURLWithPath: fixture)
    precondition(Bundle(url: url)?.bundleIdentifier == fake)
    let target = try await NSWorkspace.shared.openApplication(at: url, configuration: .init())
    defer { target.terminate() }
    func wait(line: Int = #line, _ condition: () -> Bool) async throws {
      for _ in 0..<60 {
        if condition() { return }
        try await Task.sleep(for: .milliseconds(50))
      }
      throw BellError("Timed out at line \(line) for test window")
    }
    try await wait {
      guard NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier else {
        target.activate()
        return false
      }
      return WindowRegions.exposed(pid: target.processIdentifier, excluding: [])?.isEmpty == false
    }
    clock.tick(base.addingTimeInterval(3300))
    var attempts = 0
    var switches = 0
    let original = service.hide
    service.hide = { _ in attempts += 1 }  // Model an application ignoring every request.
    clock.showMain = { _ in switches += 1 }
    service.check()
    try await Task.sleep(for: .milliseconds(230))
    precondition(service.maskCount > 0 && clock.warning?.phase == .shielding)
    let masks = NSApp.windows.filter { $0.isVisible && $0.contentView is NSVisualEffectView }
    precondition(masks.count == service.maskCount && masks.allSatisfy { !$0.ignoresMouseEvents })
    precondition(WindowRegions.exposed(pid: target.processIdentifier, excluding: [])?.isEmpty == true)
    try await Task.sleep(for: .milliseconds(370))
    service.check()
    precondition(attempts >= 2 && switches >= 2 && clock.trackingPaused)
    print("PASS real test window protected, repeated hide and activation requests")
    let home = NSWindow(
      contentRect: NSRect(x: 10, y: 10, width: 160, height: 100), styleMask: .titled, backing: .buffered,
      defer: false)
    clock.showMain = { _ in
      home.makeKeyAndOrderFront(nil)
      app.activate(ignoringOtherApps: true)
    }
    service.resume()
    try await wait {
      service.check()
      return NSWorkspace.shared.frontmostApplication?.processIdentifier == ProcessInfo.processInfo.processIdentifier
    }
    service.check()
    precondition(service.maskCount == 0 && clock.warning == nil)
    service.hide = original
    try await Task.sleep(for: .milliseconds(300))
    try await wait {
      if NSWorkspace.shared.frontmostApplication?.processIdentifier == target.processIdentifier {return true}
      target.activate()
      return false
    }
    service.check()
    try await wait {
      service.check()
      return target.isHidden && NSWorkspace.shared.frontmostApplication?.processIdentifier != target.processIdentifier
    }
    service.check()
    try await wait {
      service.check()
      return service.maskCount == 0 && clock.warning?.phase == .hidden
    }
    print("PASS return to study, mask removal, real NSRunningApplication.hide and verification")
  }
}
