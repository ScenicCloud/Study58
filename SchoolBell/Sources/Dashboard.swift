import SwiftUI

extension Color {
    static let ink = Color(red: 0.19, green: 0.36, blue: 0.89)
    static let linkBlue = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.48, green: 0.69, blue: 1, alpha: 1)
                : NSColor(srgbRed: 0.12, green: 0.28, blue: 0.77, alpha: 1)
        })
    static let leaf = Color(
        nsColor: NSColor(name: nil) { appearance in
            appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                ? NSColor(srgbRed: 0.24, green: 0.81, blue: 0.63, alpha: 1)
                : NSColor(srgbRed: 0.01, green: 0.45, blue: 0.36, alpha: 1)
        })
}

struct HeroAction: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .padding(.horizontal, 16).padding(.vertical, 9)
            .foregroundStyle(Color(red: 0.07, green: 0.20, blue: 0.29))
            .background(Color.white.opacity(configuration.isPressed ? 0.72 : 0.96), in: Capsule())
    }
}

extension View {
    func card(_ inset: CGFloat = 20) -> some View {
        self.padding(inset).background(.background, in: RoundedRectangle(cornerRadius: 17))
            .overlay(RoundedRectangle(cornerRadius: 17).stroke(.primary.opacity(0.07), lineWidth: 1))
    }
    func actionStyle() -> some View {
        self.buttonStyle(.borderedProminent).controlSize(.large)
    }
}

struct Landscape: View {
    var focus: Bool
    var supervision = false
    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            func point(_ x: CGFloat, _ y: CGFloat) -> CGPoint { .init(x: x * w, y: y * h) }
            let center = point(0.797, 0.365)
            for radius: CGFloat in [105, 79, 55, 34] {
                let circle = Path(
                    ellipseIn: CGRect(
                        x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2))
                if radius == 34 {
                    context.fill(
                        circle,
                        with: .linearGradient(
                            Gradient(colors: [.white, Color(red: 1, green: 0.89, blue: 0.64)]),
                            startPoint: point(0.8, 0.23), endPoint: point(0.8, 0.52)))
                } else {
                    context.fill(circle, with: .color(.white.opacity(0.052)))
                    context.stroke(circle, with: .color(.white.opacity(0.17)), lineWidth: 0.6)
                }
            }
            func ridge(_ points: [(CGFloat, CGFloat)], _ color: Color) {
                var path = Path()
                path.move(to: point(0, 1))
                for (x, y) in points { path.addLine(to: point(x, y)) }
                path.addLine(to: point(1, 1))
                path.closeSubpath()
                context.fill(path, with: .color(color))
            }
            ridge(
                [
                    (0.33, 1), (0.51, 0.56), (0.545, 0.62), (0.65, 0.34), (0.68, 0.435), (0.7, 0.42), (0.8, 0.65),
                    (0.91, 0.31), (0.94, 0.37), (1, 0.2),
                ], .white.opacity(0.23))
            ridge(
                [
                    (0.4, 1), (0.52, 0.77), (0.56, 0.71), (0.62, 0.77), (0.75, 0.52), (0.79, 0.62), (0.87, 0.45),
                    (0.96, 0.69), (1, 0.61),
                ], .white.opacity(0.24))
            let dark = supervision ? Color(red: 0.62, green: 0.20, blue: 0.06) :
                focus ? Color(red: 0.075, green: 0.17, blue: 0.56) : Color(red: 0.01, green: 0.27, blue: 0.29)
            ridge(
                [(0.44, 1), (0.58, 0.83), (0.65, 0.68), (0.77, 0.83), (0.85, 0.66), (0.9, 0.71), (1, 0.49)],
                dark.opacity(0.41))
            ridge(
                [(0.55, 1), (0.64, 0.88), (0.71, 0.92), (0.78, 0.84), (0.85, 0.8), (1, 0.6)], dark.opacity(0.72))
            for i in 0..<63 {
                let x = 0.78 + CGFloat(i) * 0.0036
                let base = point(x, x < 0.85 ? 0.85 - (x - 0.78) * 0.57 : 0.81 - (x - 0.85) * 1.33)
                let height = CGFloat(5 + (i * 37) % 23) * (x - 0.72) * 5
                var tree = Path()
                tree.move(to: base)
                tree.addLine(to: CGPoint(x: base.x + height * 0.18, y: base.y))
                tree.addLine(to: CGPoint(x: base.x, y: base.y - height))
                tree.addLine(to: CGPoint(x: base.x - height * 0.18, y: base.y))
                tree.closeSubpath()
                context.fill(tree, with: .color(dark.opacity(0.78)))
            }
            for (x, y) in [(0.57, 0.29), (0.60, 0.21), (0.63, 0.25)] {
                let p = point(x, y)
                var bird = Path()
                bird.move(to: CGPoint(x: p.x - 7, y: p.y - 3))
                bird.addQuadCurve(to: p, control: CGPoint(x: p.x - 2, y: p.y - 3))
                bird.addQuadCurve(to: CGPoint(x: p.x + 7, y: p.y - 4), control: CGPoint(x: p.x + 2, y: p.y - 4))
                context.stroke(bird, with: .color(.white.opacity(0.85)), lineWidth: 1.5)
            }
        }
        .background(
            LinearGradient(
                colors: supervision
                    ? [Color(red: 0.49, green: 0.16, blue: 0.045), Color(red: 0.85, green: 0.34, blue: 0.09), .orange]
                    : focus
                    ? [Color(red: 0.12, green: 0.22, blue: 0.67), .ink, Color(red: 0.38, green: 0.72, blue: 1)]
                    : [
                        Color(red: 0, green: 0.32, blue: 0.31), Color(red: 0.015, green: 0.52, blue: 0.47),
                        Color(red: 0.36, green: 0.8, blue: 0.65),
                    ], startPoint: .leading, endPoint: .trailing)
        )
        .accessibilityHidden(true)
    }
}

struct RootView: View {
    @ObservedObject var model: ClockModel
    @Environment(\.colorScheme) var scheme
    var body: some View {
        HStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 10) {
                    Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 42, height: 42)
                    Text("58做题家").font(.system(size: 19, weight: .bold))
                }.padding(.bottom, 28)
                ForEach(Page.allCases, id: \.self) { page in
                    let active = model.page == page
                    Button {
                        model.page = page
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: page.icon).frame(width: 20)
                            Text(page.rawValue)
                            Spacer()
                        }.font(.system(size: 14, weight: active ? .semibold : .medium))
                            .foregroundStyle(active ? Color.linkBlue : Color.primary.opacity(0.76))
                            .padding(.horizontal, 13).frame(height: 42)
                            .background(
                                active ? Color.ink.opacity(0.115) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 10)
                            )
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain)
                }
                Spacer()
                Divider()
                UpdateBadge(updates: model.updates) { model.showMain(.settings) }
                Label(model.trackingPaused ? "计时已暂停" : model.awaitingSeat ? "待签到" : "监督运行中", systemImage: "circle.fill")
                    .font(.callout).foregroundStyle(model.trackingPaused ? Color.orange : Color.leaf).padding(.top, 10)
                Text("关闭窗口后驻留菜单栏").font(.caption).foregroundStyle(.secondary)
            }.padding(.horizontal, 17).padding(.vertical, 24).frame(width: 185)
            Divider()
            VStack(spacing: 0) {
                HStack {
                    Text(model.page.rawValue).font(.system(size: 25, weight: .bold))
                    Spacer()
                    Text(
                        model.now.formatted(
                            .dateTime.locale(Locale(identifier: "zh_CN")).month().day().weekday(.wide))
                    )
                    .foregroundStyle(.secondary)
                    if model.page == .today {
                        Button {
                            model.page = .schedule
                        } label: {
                            Label("调整课表", systemImage: "slider.horizontal.3")
                        }
                        .controlSize(.large).padding(.leading, 10)
                    }
                }.padding(.horizontal, 28).padding(.vertical, 20)
                ApplauseBanner(link:model.classroom)
                if !model.error.isEmpty {
                    HStack {
                        Text(model.error).foregroundStyle(.orange)
                        Spacer()
                        Button("关闭") { model.error = "" }
                    }.padding(.horizontal, 28).padding(.bottom, 12)
                }
                ScrollView {
                    Group {
                        switch model.page {
                        case .today: TodayView(model: model)
                        case .room: RoomView(model:model, link:model.classroom)
                        case .schedule: ScheduleView(model: model)
                        case .apps: AppsView(model: model)
                        case .report: ReportView(model: model)
                        case .settings: SettingsView(model: model)
                        }
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(.horizontal, 28).padding(.bottom, 28)
                }.id(model.page)
            }
            .background(scheme == .dark ? Color(white: 0.105) : Color(red: 0.96, green: 0.97, blue: 0.985))
        }
        .tint(.linkBlue)
        .frame(minWidth: 930, minHeight: 660)
        .sheet(item: $model.edit) { request in Editor(model: model, request: request) }
    }
}

struct TodayView: View {
    @ObservedObject var model: ClockModel
    var isFree: Bool { model.current.name == "自由时间" }
    var plan: [Period] {
        model.timeline.filter { $0.kind.focus && $0.end > model.sec }
    }
    var body: some View {
        VStack(spacing: 18) {
            VStack(alignment: .leading, spacing: 9) {
                HStack(spacing: 12) {
                    TeacherMenu(model: model).tint(.white)
                    if model.current.kind != .tomato {
                        Text(model.current.name).font(.system(size: 14, weight: .medium))
                            .lineLimit(1).foregroundStyle(.white.opacity(0.9))
                    }
                }
                Text(isFree ? clockText(model.sec) : countdown(model.remaining))
                    .font(.system(size: 62, weight: .medium, design: .rounded)).monospacedDigit()
                if !isFree {
                    ProgressView(
                        value: Double(model.sec - model.current.start), total: Double(model.current.length)
                    )
                    .tint(.white).frame(width: 260)
                }
                Text(
                    model.next.map { "接下来   \(clockText($0.start))  \($0.name)" }
                        ?? (model.record.planned == 0 ? "今天没有排课，可自由安排学习" : "今天的课表已结束")
                )
                .font(.system(size: 14)).foregroundStyle(.white.opacity(0.94)).lineLimit(1)
                HStack(spacing: 12) {
                    if model.data.pomodoro != nil {
                        Button("结束自习") { model.stopPomodoro() }
                    } else if model.focus {
                        Button("跳过本节") { model.skipCurrent() }
                    } else {
                        Button {
                            model.startPomodoro()
                        } label: {
                            Label("开始自习  ·  25 分钟", systemImage: "play.fill")
                        }
                        .disabled(!model.canStart)
                        .opacity(model.canStart ? 1 : 0.5)
                        if !model.canStart { Text("可用时间不足 30 分钟").font(.caption) }
                    }
                    if model.pass != nil {
                        Button("提前结束放行") {
                            model.data.pass = nil
                            model.save()
                        }
                    }
                }.buttonStyle(HeroAction()).padding(.top, 5)
            }
            .frame(maxWidth: 380, alignment: .leading)
            .padding(.horizontal, 28).padding(.vertical, 23).frame(maxWidth: .infinity, alignment: .leading)
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
            .background(StudyBackdrop(teacher: model.teacher, focus: model.focus))
            .clipShape(RoundedRectangle(cornerRadius: 19))
            AttendanceView(model: model, room: model.classroom)
            RoomSummary(model:model, link:model.classroom, compact:false)
            if let pending = model.data.pending.first, model.data.linked {
                HStack {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("这项任务完成了吗？").font(.headline)
                        Text(pending.task.title).foregroundStyle(.secondary).lineLimit(2)
                    }
                    Spacer()
                    Button("未完成") { model.finish(pending, done: false) }
                    Button("完成并打卡") { model.finish(pending, done: true) }.actionStyle()
                }.disabled(model.working).card(16)
            }
            HStack(spacing: 18) {
                Stat(icon: "stopwatch.fill", title: "今日专注", value: duration(model.record.total), color: .linkBlue)
                Divider()
                Stat(icon: "scope", title: "计划时长", value: duration(model.record.planned), color: .leaf)
                Divider()
                Stat(
                    icon: "checkmark.circle.fill", title: "完整上课", value: "\(model.record.completed) 节",
                    color: .purple)
                Divider()
                Stat(
                    icon: "hand.raised.fill", title: "分心次数", value: "\(model.record.interruptions) 次",
                    color: .orange)
            }.frame(height: 54).card(17)
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    HStack {
                        Label("学习安排", systemImage: "calendar").font(.title3.bold())
                        Spacer()
                        Button("查看课表") { model.page = .schedule }.buttonStyle(.link)
                    }
                    if plan.isEmpty {
                        if let upcoming = (1...7).compactMap({
                            Calendar.current.date(byAdding: .day, value: $0, to: model.now)
                        }).first(where: { d in model.data.schedule.timeline(d).contains { $0.kind.focus } }) {
                            Text("下一个学习日 · 周\(weekdays[weekday(upcoming)-1])").foregroundStyle(.secondary)
                            rows(Array(model.data.schedule.timeline(upcoming).filter { $0.kind.focus }.prefix(3)))
                        } else {
                            Text("还没有安排课程").foregroundStyle(.secondary)
                        }
                    } else {
                        rows(Array(plan.prefix(4)))
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).card()
                VStack(alignment: .leading, spacing: 15) {
                    Label("本节任务", systemImage: "checklist").font(.title3.bold())
                    TaskSelector(model: model)
                    Divider()
                    Button {
                        model.page = .apps
                    } label: {
                        HStack {
                            Image(systemName: "shield.lefthalf.filled").foregroundStyle(.secondary)
                            Text(model.warning?.paused == true ? "正在拦截 · 已暂停计时" : model.pass != nil ? "临时放行中 · 已暂停计时" : "专注时限制 \(model.data.blocked.count) 个应用")
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                    }.buttonStyle(.plain)
                }.frame(maxWidth: .infinity, alignment: .leading).card()
            }
        }
    }

    func rows(_ list: [Period]) -> some View {
        ForEach(list, id: \.start) { p in
            HStack {
                Circle().fill(p.kind == .course ? Color.purple : Color.ink).frame(width: 7, height: 7)
                Text(p.name).lineLimit(1)
                Spacer()
                Text(p.range).monospacedDigit().foregroundStyle(.secondary)
            }
        }
    }
}

struct TaskSelector: View {
    @ObservedObject var model: ClockModel
    var body: some View {
        if !model.data.linked {
            Text("关联「晋升之路」，从今日待办里选择本节要完成的任务。").foregroundStyle(.secondary).fixedSize(
                horizontal: false, vertical: true)
            Button("关联晋升之路") {
                model.data.linked = true
                model.save()
                model.refreshTasks()
            }
        } else {
            HStack {
                Text(model.syncMessage).font(.callout).foregroundStyle(.secondary)
                Spacer()
                Button {
                    model.refreshTasks()
                } label: {
                    Image(systemName: "arrow.clockwise")
                }.disabled(model.working)
            }
            Menu {
                Button("取消关联任务") {
                    model.data.task = nil
                    model.save()
                }
                ForEach(model.tasks) { task in
                    Button(task.title) {
                        model.data.task = Assignment(id: model.session, day: model.day, task: task)
                        model.save()
                    }
                }
            } label: {
                Text(model.data.task?.task.title ?? (model.focus ? "选择今日任务" : "专注开始后可选任务")).lineLimit(1)
            }
            .disabled(!model.focus)
            if let task = model.data.task { Text(task.task.title).lineLimit(3) }
        }
    }
}

struct Stat: View {
    let icon: String
    let title: String
    let value: String
    let color: Color
    var body: some View {
        HStack(spacing: 10) {
            Image(systemName: icon).font(.system(size: 16)).foregroundStyle(color).frame(width: 34, height: 34)
                .background(color.opacity(0.1), in: Circle())
            VStack(alignment: .leading, spacing: 4) {
                Text(title).foregroundStyle(.secondary).font(.callout)
                Text(value).font(.system(size: 18, weight: .semibold, design: .rounded)).lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            Spacer(minLength: 0)
        }.frame(maxWidth: .infinity)
    }
}
