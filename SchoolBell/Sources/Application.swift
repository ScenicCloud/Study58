import AppKit
import EventKit
import SwiftUI
import UserNotifications

@main @MainActor final class BellApp: NSObject, NSApplicationDelegate, UNUserNotificationCenterDelegate {
    private var model: ClockModel!
    private var guardrail: Interception!
    private var mainWindow: NSWindow!
    private var panel: NSPanel!
    private var item: NSStatusItem!
    private let popover = NSPopover()
    private var timer: Timer?
    private var activity: NSObjectProtocol?
    private var reasons = Set<String>()
    private var observers: [NSObjectProtocol] = []

    static func main() {
        let app = NSApplication.shared
        let delegate = BellApp()
        app.delegate = delegate
        app.setActivationPolicy(.regular)
        withExtendedLifetime(delegate) { app.run() }
    }

    func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let folder = try FileManager.default.url(
                for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true
            )
            // Keep the previous data directory so existing history and settings survive the rename.
            .appendingPathComponent("自律校钟", isDirectory: true)
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            model = try ClockModel(store: Store(path: folder.appendingPathComponent("clock.sqlite").path))
        } catch {
            NSAlert(error: error).runModal()
            NSApp.terminate(nil)
            return
        }
        guardrail = Interception(model)
        makeWindows()
        makeMenu()
        model.showMain = { [weak self] page in self?.open(page) }
        model.showBlock = { [weak self] in
            guard let self, model.warning != nil else { return }
            popover.performClose(nil)
            if !panel.isVisible || !panel.isOnActiveSpace { panel.center() }
            panel.makeKeyAndOrderFront(nil)
            panel.orderFrontRegardless()
            NSApp.activate(ignoringOtherApps: true)
        }
        model.resumeStudy = { [weak self] in self?.guardrail.resume() }
        model.dismissBlock = { [weak self] in
            self?.guardrail.clear()
            self?.panel.orderOut(nil)
        }
        model.signal = { [weak self] title, body, bell in self?.signal(title, body, bell) }
        model.updateNotice = { [weak self] in self?.configureNotifications() }
        UNUserNotificationCenter.current().delegate = self
        if model.data.notifications { configureNotifications() }
        observeEvents()
        model.calendarSync.refresh(model, prompt: true)
        // Keep boundary timers running with the window closed, but allow normal system sleep.
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "课表计时与应用限制")
        open(.today)
        pulse()
        let timer = Timer(
            timeInterval: 0.5, target: self, selector: #selector(pulse), userInfo: nil, repeats: true)
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func makeWindows() {
        let window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 1050, height: 770),
            styleMask: [.titled, .closable, .resizable, .miniaturizable, .fullSizeContentView], backing: .buffered,
            defer: false)
        window.title = "58做题家"
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(
            rootView: RootView(model: model).environment(\.locale, Locale(identifier: "zh_CN")))
        window.contentMinSize = NSSize(width: 930, height: 685)
        let visible = NSScreen.main?.visibleFrame.size ?? NSSize(width: 1050, height: 770)
        window.setContentSize(NSSize(width: min(1050, visible.width), height: min(770, visible.height)))
        window.center()
        window.setFrameAutosaveName("BellHome")
        mainWindow = window
        panel = NSPanel(
            contentRect: NSRect(x: 0, y: 0, width: 492, height: 360), styleMask: [.titled, .fullSizeContentView, .nonactivatingPanel],
            backing: .buffered, defer: false)
        panel.titlebarAppearsTransparent = true
        panel.titleVisibility = .hidden
        panel.isReleasedWhenClosed = false
        panel.hidesOnDeactivate = false
        panel.level = NSWindow.Level(rawValue: NSWindow.Level.statusBar.rawValue - 1)
        panel.isMovable = false
        panel.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        panel.contentView = NSHostingView(rootView: WarningPanel(model: model))
        popover.contentViewController = NSHostingController(rootView: MenuPanel(model: model))
        popover.behavior = .transient
        item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.button?.target = self
        item.button?.action = #selector(togglePanel)
        item.button?.font = .monospacedDigitSystemFont(ofSize: 12, weight: .medium)
        item.button?.imagePosition = .imageLeading
    }

    private func makeMenu() {
        let menu = NSMenu()
        let file = NSMenu()
        file.addItem(withTitle: "显示58做题家", action: #selector(showWindow), keyEquivalent: "1").target = self
        file.addItem(withTitle: "隐藏58做题家", action: #selector(NSApplication.hide(_:)), keyEquivalent: "h")
        file.addItem(withTitle: "关闭窗口", action: #selector(NSWindow.performClose(_:)), keyEquivalent: "w")
        file.addItem(.separator())
        file.addItem(withTitle: "退出58做题家", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        menu.addItem(withTitle: "58做题家", action: nil, keyEquivalent: "").submenu = file
        let edit = NSMenu(title: "编辑")
        for (title, key, action) in [
            ("撤销", "z", "undo:"), ("剪切", "x", "cut:"), ("复制", "c", "copy:"), ("粘贴", "v", "paste:"),
            ("全选", "a", "selectAll:"),
        ] {
            edit.addItem(withTitle: title, action: NSSelectorFromString(action), keyEquivalent: key)
        }
        menu.addItem(withTitle: "编辑", action: nil, keyEquivalent: "").submenu = edit
        NSApp.mainMenu = menu
    }

    @objc private func showWindow() { open(model.page) }
    private func open(_ page: Page) {
        popover.performClose(nil)
        model.page = page
        if NSApp.isHidden { NSApp.unhide(nil) }
        if mainWindow.isMiniaturized { mainWindow.deminiaturize(nil) }
        mainWindow.makeKeyAndOrderFront(nil)
        if model.warning != nil { mainWindow.orderFrontRegardless() }
        NSApp.activate(ignoringOtherApps: true)
    }

    @objc private func togglePanel() {
        if popover.isShown {
            popover.performClose(nil)
        } else if let button = item.button {
            popover.show(relativeTo: button.bounds, of: button, preferredEdge: .minY)
        }
    }

    private func observeEvents() {
        let workspace = NSWorkspace.shared.notificationCenter
        let distributed = DistributedNotificationCenter.default()
        for name in [
            Notification.Name.EKEventStoreChanged, NSApplication.didBecomeActiveNotification,
            NSNotification.Name.NSSystemTimeZoneDidChange,
        ] {
            observers.append(
                NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let model = self?.model, model.data.calendarEnabled != false else { return }
                        model.calendarSync.refresh(model, debounce: true)
                    }
                })
        }
        func observe(_ center: NotificationCenter, _ name: Notification.Name, _ reason: String, _ inactive: Bool) {
            observers.append(
                center.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        guard let self else { return }
                        if inactive { self.reasons.insert(reason) } else { self.reasons.remove(reason) }
                        self.model.setSuspended(!self.reasons.isEmpty, at: Date())
                        if self.reasons.isEmpty { self.model.calendarSync.refresh(self.model, debounce: true) }
                        self.pulse()
                    }
                })
        }
        observe(workspace, NSWorkspace.willSleepNotification, "sleep", true)
        observe(workspace, NSWorkspace.didWakeNotification, "sleep", false)
        observe(workspace, NSWorkspace.screensDidSleepNotification, "screen", true)
        observe(workspace, NSWorkspace.screensDidWakeNotification, "screen", false)
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification, "session", true)
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification, "session", false)
        observe(distributed, Notification.Name("com.apple.screenIsLocked"), "lock", true)
        observe(distributed, Notification.Name("com.apple.screenIsUnlocked"), "lock", false)
        observers.append(
            workspace.addObserver(
                forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main
            ) { [weak self] _ in
                MainActor.assumeIsolated { self?.pulse() }
            })
    }

    @objc private func pulse() {
        let now = Date()
        if Int(now.timeIntervalSince1970) != Int(model.now.timeIntervalSince1970) {
            model.tick(now)
            model.calendarSync.check(model)
        }
        guardrail.check()
        // A block always owns the panel while interception is active.
        if model.showAttendanceWarning {
            if !panel.isVisible {
                popover.performClose(nil)
                panel.center()
                panel.orderFrontRegardless()
            }
        } else if model.warning == nil && panel.isVisible {
            panel.orderOut(nil)
        }
        if !model.suspended { model.updates.poll() }
        model.classroom.pulse(model, visible: model.page == .room && mainWindow.isVisible && !mainWindow.isMiniaturized && !NSApp.isHidden)
        let title = " " + model.statusTitle
        if item.button?.title != title {
            item.button?.title = title
            item.button?.image = NSImage(
                systemSymbolName: model.current.kind.symbol, accessibilityDescription: "58做题家")
        }
    }

    private func configureNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert]) { [weak self] ok, _ in
            Task { @MainActor in
                self?.model.noticeStatus = ok ? "已允许通知" : "请在系统设置 → 通知 → 58做题家中允许通知"
            }
        }
    }

    private func signal(_ title: String, _ body: String, _ bell: Bool) {
        if bell && model.data.sound { NSSound(named: model.focus ? "Glass" : "Tink")?.play() }
        guard model.data.notifications else { return }
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        content.userInfo = ["report": title == "今日学习报告" || title == "熄灯"]
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        ) { _ in }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
        withCompletionHandler handler: @escaping () -> Void
    ) {
        let report = response.notification.request.content.userInfo["report"] as? Bool == true
        Task { @MainActor in
            self.open(report ? .report : .today)
            handler()
        }
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
        withCompletionHandler handler: @escaping (UNNotificationPresentationOptions) -> Void
    ) {
        handler([.banner, .list])
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if model != nil { showWindow() }
        return true
    }
    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let model, model.classroom.needsGoodbye else { return .terminateNow }
        var completed = false
        func finish() {
            guard !completed else { return }
            completed = true
            sender.reply(toApplicationShouldTerminate: true)
        }
        Task { await model.classroom.goodbye(); finish() }
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) { finish() }
        return .terminateLater
    }

    func applicationWillTerminate(_ notification: Notification) {
        timer?.invalidate()
        guardrail?.clear()
        if let activity { ProcessInfo.processInfo.endActivity(activity) }
        model?.save()
    }
}
