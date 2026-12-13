import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct ScheduleView: View {
    @ObservedObject var model: ClockModel
    @State var tab = 0
    var items: [Period] {
        switch tab {
        case 1: return model.data.schedule.standard
        case 2: return model.data.schedule.courses
        default: return model.data.schedule.today(model.now)
        }
    }

    func add(_ kind: Kind) {
        let start = min(model.sec / 60 * 60, 23 * 3600)
        let p = Period(
            name: kind == .leave ? "临时请假" : "", start: start, end: start + 2700, kind: kind,
            days: [weekday(model.now)])
        model.edit = EditRequest(period: p, single: tab == 0, existing: false, date: model.now)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Picker("", selection: $tab) {
                    Text("仅今天").tag(0)
                    Text("作息模板").tag(1)
                    Text("大学课程").tag(2)
                }.labelsHidden().pickerStyle(.segmented).frame(width: 320)
                Spacer()
                if tab == 0 { Button("临时请假") { add(.leave) }.controlSize(.large) }
                Button(tab == 2 ? "添加大学课" : "添加时段") { add(tab == 2 ? .course : .study) }.actionStyle()
            }
            if tab == 2 {
                CoursePanel(model: model, sync: model.calendarSync)
                Text("手动添加的每周课程").font(.headline)
            }
            Text(
                [
                    "今天的修改次日失效。临时请假优先，其次是日历课程、手填大学课和作息模板。", "点击节次可修改时间、名称和每周执行日。空档自动安排休息。",
                    "手填课程每周重复。日历课程按实际日期执行，在「仅今天」中调整不会改动日历。",
                ][
                    tab]
            ).foregroundStyle(.secondary)
            if items.isEmpty && tab != 2 { Text(tab == 0 ? "今天没有排课，可临时添加时段或手动开始自习。" : "还没有课程，点击右上角添加。").card() }
            if tab == 0 && !items.isEmpty {
                DisclosureGroup("实际执行顺序 · \(duration(model.record.planned)) 专注") {
                    ForEach(model.timeline.filter { $0.kind != .free }, id: \.start) { p in
                        HStack {
                            Text(p.range).monospacedDigit()
                            Text(p.name)
                            Spacer()
                        }.padding(.vertical, 3)
                    }
                }.card(14)
            }
            if !items.isEmpty {
                VStack(spacing: 0) {
                    ForEach(items) { p in
                        HStack(spacing: 14) {
                            Image(systemName: p.kind.symbol).foregroundStyle(p.kind.focus ? Color.ink : Color.leaf)
                                .frame(width: 20)
                            Text(p.range).monospacedDigit().frame(width: 108, alignment: .leading)
                            Text(p.name).font(.headline).lineLimit(1)
                            Spacer()
                            if tab == 0 {
                                if model.data.schedule.exceptions[model.day]?.contains(where: { $0.id == p.id })
                                    == true
                                {
                                    Button("撤销修改") { model.apply(p, single: true, remove: true) }.buttonStyle(
                                        .link)
                                } else if p.kind == .course {
                                    Text(p.fromCalendar ? "日历课程" : "大学课").foregroundStyle(.secondary)
                                }
                            } else {
                                Text(p.days.sorted().map { weekdays[$0 - 1] }.joined(separator: " "))
                                    .foregroundStyle(.secondary)
                            }
                            Button("编辑") {
                                model.edit = EditRequest(
                                    period: p, single: tab == 0, existing: true, date: model.now)
                            }
                            Toggle(
                                "",
                                isOn: Binding(get: { p.enabled }, set: { _ in model.flip(p, single: tab == 0) })
                            ).labelsHidden().toggleStyle(.switch).controlSize(.small)
                        }.padding(.vertical, 12).opacity(p.enabled ? 1 : 0.62)
                        if p.id != items.last?.id { Divider() }
                    }
                }.card(14)
            }
        }
    }
}

struct Editor: View {
    @ObservedObject var model: ClockModel
    let request: EditRequest
    @State var item: Period
    @Environment(\.dismiss) var dismiss
    init(model: ClockModel, request: EditRequest) {
        self.model = model
        self.request = request
        _item = State(initialValue: request.period)
    }

    func time(_ path: WritableKeyPath<Period, Int>) -> Binding<Date> {
        Binding(
            get: {
                Calendar.current.startOfDay(for: request.date).addingTimeInterval(Double(item[keyPath: path]))
            },
            set: { date in
                item[keyPath: path] = secondsToday(date) / 60 * 60
            })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(request.single ? "调整今天的安排" : "编辑每周安排").font(.title2.bold())
            TextField("名称", text: $item.name).textFieldStyle(.roundedBorder).controlSize(.large)
            HStack {
                DatePicker("开始", selection: time(\.start), displayedComponents: .hourAndMinute)
                Spacer()
                DatePicker("结束", selection: time(\.end), displayedComponents: .hourAndMinute)
            }
            if [.study, .rest].contains(item.kind) {
                Picker("类型", selection: $item.kind) {
                    Text("专注学习").tag(Kind.study)
                    Text("自由活动").tag(Kind.rest)
                }.pickerStyle(.segmented)
            }
            if !request.single {
                HStack {
                    ForEach(1...7, id: \.self) { d in
                        Button(weekdays[d - 1]) {
                            if item.days.contains(d) { item.days.remove(d) } else { item.days.insert(d) }
                        }.buttonStyle(.borderedProminent).tint(
                            item.days.contains(d) ? Color.ink : Color.gray.opacity(0.5))
                    }
                }
            }
            Toggle("启用此时段", isOn: $item.enabled)
            let issue = model.data.schedule.validation(item, date: model.now, single: request.single)
            if let issue { Text(issue).foregroundStyle(.orange) }
            HStack {
                if request.existing && !request.single && (item.kind == .course || !item.id.hasPrefix("school-")) {
                    Button("删除", role: .destructive) {
                        model.apply(item, single: false, remove: true)
                        dismiss()
                    }
                }
                Spacer()
                Button("取消") { dismiss() }.keyboardShortcut(.cancelAction)
                Button("保存") {
                    model.apply(item, single: request.single)
                    dismiss()
                }.keyboardShortcut(.defaultAction).disabled(issue != nil)
            }
        }.padding(26).frame(width: 420)
    }
}

struct AppsView: View {
    @ObservedObject var model: ClockModel
    @State var known = installedApps()
    @State var query = ""
    var items: [AppChoice] {
        var all = known
        for (id, name) in model.data.blocked where !all.contains(where: { $0.id == id }) {
            all.append(AppChoice(id: id, name: name))
        }
        return all.filter { query.isEmpty || $0.name.localizedCaseInsensitiveContains(query) }.sorted {
            let a = model.data.blocked[$0.id] != nil
            let b = model.data.blocked[$1.id] != nil
            return a == b ? $0.name.localizedStandardCompare($1.name) == .orderedAscending : a
        }
    }

    func pick() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            guard let id = Bundle(url: url)?.bundleIdentifier, id != Bundle.main.bundleIdentifier else { continue }
            let name = url.deletingPathExtension().lastPathComponent
            if !known.contains(where: { $0.id == id }) { known.append(AppChoice(id: id, name: name)) }
            model.data.blocked[id] = name
        }
        model.save()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("专注时自动隐藏受限应用。若窗口仍可见，将切回学习并遮挡窗口。等待 30 秒后可放行 5 分钟。")
                .foregroundStyle(.secondary)
            HStack {
                TextField("搜索应用", text: $query).textFieldStyle(.roundedBorder).controlSize(.large)
                Button("添加应用…") { pick() }.actionStyle()
            }
            LazyVStack(spacing: 0) {
                ForEach(items) { app in
                    HStack(spacing: 12) {
                        if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: app.id) {
                            Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(
                                width: 30, height: 30)
                        }
                        Text(app.name)
                        Spacer()
                        if model.pass?.bundle == app.id {
                            Text("临时放行中").foregroundStyle(.orange)
                        } else if model.data.blocked[app.id] != nil {
                            Text("专注时限制").font(.caption).foregroundStyle(.secondary)
                        }
                        Toggle(
                            "限制",
                            isOn: Binding(
                                get: { model.data.blocked[app.id] != nil },
                                set: { enabled in
                                    model.data.blocked[app.id] = enabled ? app.name : nil
                                    if !enabled && model.pass?.bundle == app.id { model.data.pass = nil }
                                    if !enabled && model.warning?.bundle == app.id { model.cancelWarning() }
                                    model.save()
                                })
                        ).toggleStyle(.switch).labelsHidden().controlSize(.small)
                    }.padding(.vertical, 7)
                    Divider()
                }
                if items.isEmpty { Text("未找到应用").padding() }
            }.card(16)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var model: ClockModel
    @State var port = ""
    func setting(_ path: WritableKeyPath<BellData, Bool>) -> Binding<Bool> {
        Binding(
            get: { model.data[keyPath: path] },
            set: { value in
                model.data[keyPath: path] = value
                model.save()
                if path == \.notifications && value { model.updateNotice() }
                if path == \.linked {
                    if value {
                        model.refreshTasks()
                    } else {
                        model.tasks = []
                        model.syncMessage = ""
                    }
                }
            })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            UpdatesCard(updates: model.updates)
            VStack(alignment: .leading, spacing: 16) {
                Text("运行与提醒").font(.title3.bold())
                Toggle(
                    "登录 Mac 后自动启动",
                    isOn: Binding(
                        get: { model.loginStatus == .enabled || model.loginStatus == .requiresApproval },
                        set: { enabled in
                            do {
                                if enabled {
                                    try SMAppService.mainApp.register()
                                } else {
                                    try SMAppService.mainApp.unregister()
                                }
                            } catch { model.error = "登录项更新失败 · \(error.localizedDescription)" }
                            model.loginStatus = SMAppService.mainApp.status
                        }))
                if model.loginStatus == .requiresApproval {
                    Button("在系统设置中允许登录项") { SMAppService.openSystemSettingsLoginItems() }
                }
                Divider()
                Toggle("上课铃和下课铃", isOn: setting(\.sound))
                Toggle("系统通知与课前一分钟提醒", isOn: setting(\.notifications))
                Text(model.noticeStatus).font(.caption).foregroundStyle(.secondary)
                Button("检查通知权限") { model.updateNotice() }
            }.toggleStyle(.switch).card()
            VStack(alignment: .leading, spacing: 14) {
                Toggle("关联「晋升之路」", isOn: setting(\.linked)).toggleStyle(.switch)
                Text("读取本机服务的今日任务，下课确认完成后同步打卡。").foregroundStyle(.secondary)
                HStack {
                    Text("127.0.0.1")
                    TextField("8765", text: $port).frame(width: 80).textFieldStyle(.roundedBorder)
                    Button("保存端口") {
                        if let n = Int(port), (1...65535).contains(n) {
                            model.data.port = n
                            model.tasks = []
                            model.save()
                            model.refreshTasks()
                        } else {
                            model.error = "端口应为 1 至 65535 的整数"
                        }
                    }
                    Text(model.syncMessage).foregroundStyle(.secondary)
                }
            }.frame(maxWidth: .infinity, alignment: .leading).card()
            Text("记录保存在本机。关闭窗口后继续运行，从菜单栏退出应用会停止计时与限制。").foregroundStyle(.secondary)
            Button("退出58做题家") { NSApp.terminate(nil) }
        }.onAppear {
            port = String(model.data.port)
            model.loginStatus = SMAppService.mainApp.status
        }
    }
}
