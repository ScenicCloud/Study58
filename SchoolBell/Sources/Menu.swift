import SwiftUI

struct MenuPanel: View {
    @ObservedObject var model: ClockModel
    var body: some View {
        VStack(spacing: 13) {
            HStack {
                TeacherMenu(model: model)
                Spacer()
                Button {
                    model.showMain(.settings)
                } label: {
                    Image(systemName: "gearshape")
                }.buttonStyle(.plain)
            }
            if model.current.kind != .tomato {
                Text(model.current.name).font(.headline).lineLimit(1)
            }
            if model.current.name == "自由时间" {
                Text(clockText(model.sec)).font(.system(size: 42, weight: .medium, design: .rounded))
                    .monospacedDigit()
            } else {
                Text(model.current.range).foregroundStyle(.secondary)
                Text(countdown(model.remaining)).font(.system(size: 42, weight: .medium, design: .rounded))
                    .monospacedDigit()
                ProgressView(
                    value: Double(max(0, model.sec - model.current.start)), total: Double(model.current.length)
                )
                .tint(model.focus ? Color.ink : Color.leaf)
            }
            AttendanceView(model: model, room: model.classroom, compact: true)
            UpdateBadge(updates: model.updates) { model.showMain(.settings) }
            RoomSummary(model:model, link:model.classroom, compact:true)
            if let task = model.data.task { Text(task.task.title).lineLimit(2) }
            if let next = model.next {
                Text("接下来  \(clockText(next.start))  \(next.name)").foregroundStyle(.secondary)
            }
            HStack {
                Text("今日 \(duration(model.record.total))")
                Spacer()
                Text("分心 \(model.record.interruptions) 次")
            }
            Divider()
            if let pass = model.pass {
                Text(
                    "放行中 · \(countdown(min(model.remaining,Int(ceil(pass.expires.timeIntervalSince(model.now))))))"
                ).foregroundStyle(.orange)
                Button("结束放行") {
                    model.data.pass = nil
                    model.save()
                }
            }
            if model.focus && !model.data.blocked.isEmpty {
                Menu("临时放行…") {
                    ForEach(model.data.blocked.keys.sorted(), id: \.self) { id in
                        Button(model.data.blocked[id]!) { model.requestPass(id) }
                    }
                }.disabled(model.pass != nil)
            }
            if model.data.pomodoro != nil {
                Button("结束自习") { model.stopPomodoro() }
            } else if model.canStart {
                Button("开始自习 · 25 分钟") { model.startPomodoro() }.actionStyle()
            }
            HStack {
                Button("主窗口") { model.showMain(.today) }
                Button("查看课表") { model.showMain(.schedule) }
                Spacer()
                Button("退出") { NSApp.terminate(nil) }
            }
        }.padding(18).frame(width: 312).fixedSize(horizontal: false, vertical: true)
    }
}

private struct SupervisionButton: ButtonStyle {
    let primary: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label.font(.system(size: 14, weight: .semibold))
            .frame(maxWidth: .infinity).frame(height: 42)
            .foregroundStyle(primary ? Color.white : .primary)
            .background(primary ? Color(red: 0.82, green: 0.30, blue: 0.055) : Color.primary.opacity(0.075),
                        in: RoundedRectangle(cornerRadius: 12))
            .contentShape(Rectangle())
            .opacity(configuration.isPressed ? 0.76 : 1)
    }
}

struct WarningPanel: View {
    @ObservedObject var model: ClockModel

    private func message(_ alert: BlockAlert) -> String {
        switch alert.phase {
        case .requested: return "放行期间暂停计时，下课后自动解除限制。"
        case .verifying: return "正在切回学习窗口，专注计时已暂停。"
        case .hidden: return "已隐藏应用，今天已专注 " + duration(model.record.total) + "。"
        case .shielding: return "专注计时已暂停，返回学习后继续。"
        }
    }

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 7) {
                Label(model.teacher.title, systemImage: "shield.lefthalf.filled")
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.white.opacity(0.17), in: Capsule())
                Text("不想学就滚出去")
                    .font(.system(size: 21, weight: .bold)).tracking(1)
                    .foregroundStyle(Color(red: 1, green: 0.92, blue: 0.77))
                Text(countdown(model.remaining))
                    .font(.system(size: 49, weight: .bold, design: .rounded)).monospacedDigit()
                Text(model.current.kind == .tomato ? "本次自习剩余时间" : model.current.name + " · 距下课")
                    .font(.system(size: 14, weight: .medium)).lineLimit(1).frame(maxWidth: 232, alignment: .leading)
            }
            .padding(.leading, 25).frame(maxWidth: .infinity, alignment: .leading).frame(height: 200)
            .foregroundStyle(.white)
            .background(StudyBackdrop(teacher: model.teacher, focus: true, supervision: true))
            .clipped()
            if let alert = model.warning {
                VStack(alignment: .leading, spacing: 7) {
                    Label {
                        Text(alert.name + (alert.phase == .requested ? " · 申请临时放行" : " · 专注期间受限"))
                            .font(.system(size: 17, weight: .semibold)).lineLimit(1)
                    } icon: { Image(systemName: "hand.raised.fill").foregroundStyle(.orange) }
                    Text(message(alert)).foregroundStyle(.secondary).font(.system(size: 14)).lineLimit(1)
                    HStack(spacing: 12) {
                        Button { model.resumeStudy() } label: {
                            Label("返回学习", systemImage: "arrow.uturn.backward")
                        }.buttonStyle(SupervisionButton(primary: true)).keyboardShortcut(.defaultAction)
                        if let until = alert.waitingUntil {
                            let seconds = max(0, Int(ceil(until.timeIntervalSince(model.now))))
                            Button(seconds > 0 ? "请等待 \(seconds) 秒" : model.remaining < 300 ? "放行至下课" : "放行 5 分钟") {
                                model.grant()
                            }.buttonStyle(SupervisionButton(primary: false))
                                .monospacedDigit().disabled(seconds > 0).opacity(seconds > 0 ? 0.58 : 1)
                        } else {
                            Button("临时放行 · 等待 30 秒") { model.startWait() }
                                .buttonStyle(SupervisionButton(primary: false))
                        }
                    }.padding(.top, 12)
                }.padding(.horizontal, 24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .center)
            } else if model.showAttendanceWarning {
                let expected = model.session
                VStack(alignment: .leading, spacing: 7) {
                    Label("已迟到 · 尚未签到", systemImage: "clock.badge.exclamationmark")
                        .font(.system(size: 17, weight: .semibold)).foregroundStyle(.orange)
                    Text("现在签到记为迟到，下课仍未签到记为旷课。")
                        .foregroundStyle(.secondary).font(.system(size: 14))
                    HStack(spacing: 12) {
                        Button("签到落座") { model.checkIn(expected) }
                            .buttonStyle(SupervisionButton(primary: true))
                        Button("稍后签到") { model.dismissAttendance(expected) }
                            .buttonStyle(SupervisionButton(primary: false)).keyboardShortcut(.cancelAction)
                    }.padding(.top, 12)
                }.padding(.horizontal, 24).frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .frame(width: 492, height: 360)
        .background(Color(nsColor: .windowBackgroundColor)).ignoresSafeArea()
    }
}
