import AppKit

// Only use WindowServer geometry. No screenshots, event taps or Accessibility access.
struct WindowRegions {
  static func subtract(_ cover: CGRect, from source: CGRect) -> [CGRect] {
    let cut = source.intersection(cover)
    guard !cut.isEmpty else { return [source] }
    return [
      CGRect(x: source.minX, y: source.minY, width: source.width, height: cut.minY - source.minY),
      CGRect(x: source.minX, y: cut.maxY, width: source.width, height: source.maxY - cut.maxY),
      CGRect(x: source.minX, y: cut.minY, width: cut.minX - source.minX, height: cut.height),
      CGRect(x: cut.maxX, y: cut.minY, width: source.maxX - cut.maxX, height: cut.height),
    ].filter { !$0.isEmpty }
  }

  static func exposed(pid: pid_t, excluding masks: Set<Int>) -> [CGRect]? {
    guard let top = NSScreen.screens.first?.frame.maxY,
      let rows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID)
        as? [[String: Any]]
    else { return nil }
    var covers = [CGRect]()
    var regions = [CGRect]()
    // Front to back. Do not put a shield over the student's notes or other foreground windows.
    for row in rows {
      guard let owner = row[kCGWindowOwnerPID as String] as? Int32,
        let number = row[kCGWindowNumber as String] as? Int, !masks.contains(number),
        let layer = row[kCGWindowLayer as String] as? Int, layer >= 0,
        let bounds = row[kCGWindowBounds as String] as? NSDictionary,
        let rect = CGRect(dictionaryRepresentation: bounds), rect.width > 1, rect.height > 1,
        (row[kCGWindowAlpha as String] as? Double ?? 1) > 0.01
      else { continue }
      let frame = CGRect(x: rect.minX, y: top - rect.maxY, width: rect.width, height: rect.height)
      if owner == pid {
        var parts = NSScreen.screens.map { $0.frame.intersection(frame) }.filter { !$0.isEmpty }
        for cover in covers where cover.intersects(frame) {
          parts = parts.flatMap { subtract(cover, from: $0) }
          if parts.isEmpty { break }
        }
        regions += parts
      }
      if layer < NSWindow.Level.statusBar.rawValue { covers.append(frame) }
    }
    return regions
  }
}

private final class Frost: NSVisualEffectView {
  var onPress: () -> Void = {}
  override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
  override func hitTest(_ point: NSPoint) -> NSView? { self }
  override func mouseDown(with event: NSEvent) { onPress() }
  override func rightMouseDown(with event: NSEvent) { onPress() }
  override func otherMouseDown(with event: NSEvent) { onPress() }
  override func scrollWheel(with event: NSEvent) {}
}

@MainActor final class Interception {
  private let model: ClockModel
  private var target: NSRunningApplication?
  private var masks = [NSPanel]()
  private var lastHide = -Double.infinity
  private var lastSwitch = -Double.infinity
  private var lastVerified = -Double.infinity
  private var busy = false
  private var returning = false
  private var generation = 0
  var hide: (NSRunningApplication) -> Void = { _ = $0.hide() }
  private var uptime: TimeInterval { ProcessInfo.processInfo.systemUptime }
  var maskCount: Int { masks.count }

  init(_ model: ClockModel) { self.model = model }

  func clear() {
    generation += 1
    target = nil
    lastHide = -.infinity
    lastSwitch = -.infinity
    returning = false
    cover([])
  }

  func resume() {
    guard model.warning != nil else { return }
    model.showMain(.today)
    guard let target, isFront(target) else {
      model.cancelWarning()
      return
    }
    // Activation is asynchronous. Never drop the mask over a still-active target.
    returning = true
    lastSwitch = uptime
    verifySoon()
  }

  private func verifySoon() {
    let token = generation
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.14) { [weak self] in
      guard let self, generation == token else { return }
      check()
    }
  }

  private func isFront(_ app: NSRunningApplication) -> Bool {
    NSWorkspace.shared.frontmostApplication?.processIdentifier == app.processIdentifier
  }

  func check() {
    guard !busy else { return }
    busy = true
    defer { busy = false }
    if let alert = model.warning, !model.shouldBlock(alert.bundle) { model.cancelWarning() }
    guard model.focus, !model.suspended else { return }
    let front = NSWorkspace.shared.frontmostApplication
    if let app = front, let id = app.bundleIdentifier, model.shouldBlock(id),
      !app.isTerminated, app.activationPolicy != .prohibited,
      target?.processIdentifier != app.processIdentifier || model.warning?.phase == .hidden
    {
      begin(app, id: id)
      return
    }
    guard let app = target, let id = app.bundleIdentifier, model.warning?.bundle == id else { return }
    if app.isTerminated || (returning && !isFront(app)) {
      model.cancelWarning()
      return
    }
    // Also recheck visible windows when the target keeps reporting a stale hidden flag.
    if model.warning?.phase == .hidden && app.isHidden && uptime - lastVerified < 1 { return }
    lastVerified = uptime

    let active = isFront(app)
    let frames = WindowRegions.exposed(pid: app.processIdentifier, excluding: Set(masks.map(\.windowNumber)))
    if app.isHidden && !active && frames?.isEmpty == true {
      model.setPhase(.hidden)
      cover([])
      return
    }
    if uptime - lastHide >= 0.45 {
      lastHide = uptime
      hide(app)
    }
    if active && uptime - lastSwitch >= 0.45 { switchBack() }
    // Never cover an entire display on a failed geometry query. Retain the last
    // known protection while the target is active and retry on the next pulse.
    if let frames { cover(frames) } else if !active { cover([]) }
    model.setPhase(.shielding)
  }

  private func begin(_ app: NSRunningApplication, id: String) {
    model.beginInterception(id)
    target = app
    lastVerified = -.infinity
    generation += 1
    returning = false
    lastHide = uptime
    hide(app)
    switchBack()
    verifySoon()
  }

  private func switchBack() {
    lastSwitch = uptime
    model.showMain(.today)
    model.showBlock()
  }

  private func cover(_ regions: [CGRect]) {
    while masks.count > regions.count { masks.removeLast().orderOut(nil) }
    for (index, rect) in regions.enumerated() {
      if index == masks.count {
        let mask = NSPanel(
          contentRect: rect, styleMask: [.borderless, .nonactivatingPanel],
          backing: .buffered, defer: false)
        mask.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 2)
        mask.isOpaque = false
        mask.backgroundColor = .clear
        mask.hasShadow = false
        mask.hidesOnDeactivate = false
        mask.isMovable = false
        mask.ignoresMouseEvents = false
        mask.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary, .ignoresCycle]
        let frost = Frost(frame: NSRect(origin: .zero, size: rect.size))
        frost.material = .hudWindow
        frost.blendingMode = .behindWindow
        frost.state = .active
        frost.wantsLayer = true
        frost.layer?.backgroundColor = NSColor.systemOrange.withAlphaComponent(0.19).cgColor
        frost.onPress = { [weak self] in self?.switchBack() }
        mask.contentView = frost
        masks.append(mask)
      }
      let mask = masks[index]
      if mask.frame != rect { mask.setFrame(rect, display: true) }
      if !mask.isVisible || !mask.isOnActiveSpace { mask.orderFrontRegardless() }
    }
  }
}
