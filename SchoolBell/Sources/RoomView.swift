import SwiftUI

private func stateColor(_ status: String) -> Color {
    switch status {
    case "studying": return .linkBlue
    case "resting": return .leaf
    case "away": return .orange
    default: return .secondary
    }
}

struct ApplauseBanner: View {
    @ObservedObject var link: RoomController
    var body: some View {
        if !link.applause.isEmpty {
            HStack {
                Image(systemName: "hands.clap.fill").foregroundStyle(.orange)
                    .symbolEffect(.bounce, value: link.applause)
                Text(link.applause).lineLimit(1)
                Spacer()
                Button("收起") { link.applause = "" }.buttonStyle(.link)
            }.padding(10).background(Color.orange.opacity(0.10), in: RoundedRectangle(cornerRadius: 12))
                .padding(.horizontal, 28).padding(.bottom, 10)
        }
    }
}

struct RoomSummary: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var link: RoomController
    let compact: Bool
    var body: some View {
        if let room = link.room {
            Button {
                model.showMain(.room)
            } label: {
                HStack(spacing: 10) {
                    if !compact {
                        Label(room.name, systemImage: "person.3.fill").font(.headline).lineLimit(1)
                        HStack(spacing: -5) {
                            ForEach(link.members.filter { $0.id != link.myID }.prefix(4)) { m in
                                Text(String(m.nickname.prefix(1))).font(.caption.bold())
                                    .foregroundStyle(.white).frame(width: 26, height: 26)
                                    .background(stateColor(m.state(link.serverNow)), in: Circle())
                                    .overlay(Circle().stroke(.background, lineWidth: 1.5))
                            }
                        }
                        Spacer()
                    }
                    if compact { Image(systemName: "person.3.fill").foregroundStyle(Color.linkBlue) }
                    Text(link.disconnected ? "正在重连自习室" : "\(link.studying) 位同学正在学习")
                        .lineLimit(1).foregroundStyle(.secondary)
                    if compact { Spacer() }
                    if !compact { Text("进入自习室").foregroundStyle(Color.linkBlue) }
                    Image(systemName: "chevron.right").foregroundStyle(Color.linkBlue).font(.caption)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
                .padding(compact ? 0 : 14)
                .background(.background.opacity(compact ? 0 : 1), in: RoundedRectangle(cornerRadius: 16))
        }
    }
}

struct RoomView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var link: RoomController
    @State private var joining = false
    @State private var nickname = ""
    @State private var input = ""
    @State private var agreed = false
    @State private var configOpen = false
    @State private var url = ""
    @State private var key = ""
    @State private var editing = false
    @State private var newName = ""
    @State private var confirm: String?
    @State private var target: RoomMember?
    @State private var copied = false

    private var totalOnline: Int { link.members.filter { $0.state(link.serverNow) != "offline" }.count }
    private func count(_ status: String) -> Int { link.members.filter { $0.state(link.serverNow) == status }.count }
    private func act(_ path: String, _ args: [String: String]) {
        Task { await link.perform(path, args) }
    }
    private func manage(_ action: String, _ member: RoomMember? = nil) {
        target = member
        confirm = action
    }
    private var question: String {
        let who = target.map { "\($0.seat) 号座的\($0.nickname)" } ?? ""
        switch confirm {
        case "rotate": return "重置邀请码？旧码将立即失效。"
        case "disband": return "解散班级？所有成员将离开，座位无法恢复。"
        case "remove": return "移除 \(who) 并重置邀请码？"
        case "transfer": return "将房主权限转让给 \(who)？旧邀请码将失效。"
        case "forget": return "清除失效的本机身份？原座位和房主权限无法找回。"
        default: return "退出自习室？你的座位将释放。"
        }
    }
    private func execute(_ action: String) {
        if action == "leave" {
            act("rooms/leave", [:])
        } else if action == "forget" {
            Task { await link.forgetIdentity() }
        } else {
            var args = ["action": action]
            if let target { args["target"] = target.id }
            act("rooms/manage", args)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if link.disconnected || !link.message.isEmpty || link.invalidIdentity {
                HStack {
                    Label(
                        link.disconnected && link.room != nil ? "连接已断开，正在重连" : link.message,
                        systemImage: "exclamationmark.circle"
                    ).foregroundStyle(.orange)
                    Spacer()
                    if link.invalidIdentity {
                        Button("重设身份") { manage("forget") }
                    } else if link.disconnected && (link.room != nil || link.restoring) {
                        Button("立即重试") { link.refresh() }
                    } else {
                        Button("关闭") { link.message = "" }
                    }
                }.card(14)
            }
            if let room = link.room {
                toolbar(room)
                AttendanceView(model: model, room: link)
                board
                seats
            } else {
                board
                if link.restoring {
                    HStack {
                        ProgressView().controlSize(.small)
                        Text("正在找回你的座位…")
                        Spacer()
                    }.card()
                } else {
                    entry
                }
                configuration
            }
        }
        .onAppear {
            url = link.config?.url ?? ""
            key = link.config?.key ?? ""
            configOpen = link.config == nil
            link.refresh()
        }
        .onChange(of: link.room?.id) { _, _ in
            input = ""
            agreed = false
            copied = false
            editing = false
        }
        .onChange(of: link.invite) { _, _ in copied = false }
        .alert(
            question, isPresented: Binding(get: { confirm != nil }, set: { if !$0 { confirm = nil } }),
            presenting: confirm
        ) { operation in
            Button("取消", role: .cancel) {}
            Button("确认", role: .destructive) { execute(operation) }
        }
    }
    private var board: some View {
        HStack {
            VStack(alignment: .leading, spacing: 14) {
                TeacherMenu(model: model).tint(.white)
                if link.room != nil {
                    HStack(spacing: 22) {
                        metric(totalOnline, "在线")
                        metric(count("studying"), "学习中")
                        metric(count("resting"), "休息中")
                        metric(count("away"), "暂离")
                    }
                } else {
                    Text("和同学一起，坐下来学习。").font(.system(size: 22, weight: .semibold))
                    Text("各自按课表计时，随时看看谁也在自习。").foregroundStyle(.white.opacity(0.84))
                }
            }
            Spacer()
        }.padding(.horizontal, 26).frame(height: 154)
            .foregroundStyle(.white).environment(\.colorScheme, .dark)
            .background(StudyBackdrop(teacher: model.teacher, focus: false))
            .clipShape(RoundedRectangle(cornerRadius: 18))
    }
    private func metric(_ n: Int, _ title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text("\(n)").font(.system(size: 27, weight: .semibold, design: .rounded)).monospacedDigit()
            Text(title).foregroundStyle(.white.opacity(0.85))
        }.frame(minWidth: 48, alignment: .leading)
    }

    private var entry: some View {
        VStack(alignment: .leading, spacing: 15) {
            Picker("入室", selection: $joining) {
                Text("创建自习室").tag(false)
                Text("加入自习室").tag(true)
            }.labelsHidden().pickerStyle(.segmented).frame(width: 280)
                .onChange(of: joining) { _, _ in
                    input = ""
                    agreed = false
                }
            HStack(spacing: 20) {
                field("我的昵称", "同学们看到的名字", $nickname)
                field(joining ? "邀请码" : "班级名称", joining ? "输入 8 位邀请码" : "例如 高三一班", $input)
            }
            Toggle("我同意向本班同学共享昵称、学习状态、剩余时间和今日专注时长。", isOn: $agreed)
            Text("不共享课程名、学习任务或应用记录。身份保存在本机，换设备需重新加入。")
                .font(.callout).foregroundStyle(.secondary)
            HStack {
                Button(joining ? "加入自习室" : "创建自习室") {
                    let value = input.trimmingCharacters(in: .whitespacesAndNewlines)
                    act(joining ? "rooms/join" : "rooms", ["nickname": nickname, joining ? "code" : "name": value])
                }.actionStyle().disabled(
                    !agreed || link.working || link.invalidIdentity || link.config == nil || nickname.isEmpty
                        || input.isEmpty)
                if link.working { ProgressView().controlSize(.small) }
                if link.config == nil { Text("请先在下方连接班级服务。").foregroundStyle(.secondary) }
            }
        }.card()
    }

    private func field(_ title: String, _ hint: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 7) {
            Text(title).font(.headline)
            TextField(hint, text: text).textFieldStyle(.roundedBorder).controlSize(.large)
        }
    }
    private var configuration: some View {
        DisclosureGroup(isExpanded: $configOpen) {
            VStack(alignment: .leading, spacing: 11) {
                Text("同学们使用同一套服务。请向班级部署者获取以下两项公开配置。").foregroundStyle(.secondary)
                HStack {
                    field("项目地址", "https://项目编号.supabase.co", $url)
                    field("发布密钥", "sb_publishable_…", $key)
                }
                Button("保存联机配置") {
                    let host = url.trimmingCharacters(
                        in: .whitespacesAndNewlines.union(CharacterSet(charactersIn: "/")))
                    let cfg = RoomConfig(url: host, key: key.trimmingCharacters(in: .whitespacesAndNewlines))
                    link.configure(cfg)
                    if link.config == cfg { configOpen = false }
                }.disabled(link.working)
            }.padding(.top, 10)
        } label: {
            Label(link.config == nil ? "联机配置 · 尚未设置" : "联机配置 · 已设置", systemImage: "network").font(.headline)
        }.card(16)
    }

    private func toolbar(_ room: StudyRoom) -> some View {
        VStack(spacing: 10) {
            HStack(spacing: 12) {
                Text(room.name).font(.title2.bold()).lineLimit(1)
                Text("\(link.members.count) / 50").font(.callout).foregroundStyle(.secondary)
                Spacer()
                if link.owner {
                    if let code = link.invite {
                        Button(copied ? "已复制 \(code)" : "邀请同学 · \(code)") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(code, forType: .string)
                            copied = true
                        }.monospacedDigit().help("复制邀请码")
                    } else {
                        Button("生成邀请码") { manage("rotate") }
                    }
                    Menu {
                        Button("修改班级名称") {
                            newName = room.name
                            editing = true
                        }
                        Button("重置邀请码") { manage("rotate") }
                        Divider()
                        Button("解散班级", role: .destructive) { manage("disband") }
                    } label: {
                        Image(systemName: "gearshape")
                    }.fixedSize().disabled(link.working)
                } else {
                    Button("退出自习室") { manage("leave") }.disabled(link.working)
                }
            }
            if editing && link.owner {
                HStack {
                    TextField("新班级名称", text: $newName).textFieldStyle(.roundedBorder)
                    Button("取消") { editing = false }
                    Button("保存") {
                        act("rooms/manage", ["action": "rename", "name": newName])
                        editing = false
                    }
                    .disabled(newName.isEmpty || link.working)
                }
            }
            HStack {
                Circle().fill(link.disconnected ? Color.orange : link.paused ? Color.secondary : Color.leaf).frame(
                    width: 8, height: 8)
                Text(link.disconnected ? "连接中断" : link.paused ? "已暂停共享 · 对同学显示离线" : link.receivingPush ? "实时连接 · 正在共享学习状态" : "定时同步 · 正在共享学习状态")
                    .foregroundStyle(.secondary)
                Spacer()
                if link.working { ProgressView().controlSize(.small) }
                Button(link.paused ? "恢复共享" : "暂停共享") { link.setPaused(!link.paused) }.buttonStyle(.link)
            }
        }
    }
    private var seats: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: 205, maximum: 320), spacing: 14)], spacing: 14) {
            ForEach(1..<(1 + (link.members.last?.seat ?? 0)), id: \.self) { seat in
                if let m = link.members.first(where: { $0.seat == seat }) {
                    RoomSeat(
                        member: m, link: link, now: link.serverNow, cheer: { act("cheers", ["target": m.id]) },
                        manage: { action in manage(action, m) })
                } else {
                    Text(String(format: "%02d 号空座", seat)).foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 145)
                        .background(Color.secondary.opacity(0.05), in: RoundedRectangle(cornerRadius: 17))
                }
            }
        }
    }
}

private struct RoomSeat: View {
    let member: RoomMember
    @ObservedObject var link: RoomController
    let now: Date
    let cheer: () -> Void
    let manage: (String) -> Void
    var mine: Bool { member.id == link.myID }
    var state: String { mine && link.paused ? "offline" : member.state(now) }
    var tint: Color { stateColor(state) }
    var title: String { ["studying": "学习中", "resting": "休息中", "away": "暂离", "offline": "离线"][state] ?? "离线" }
    var waiting: Bool { (link.cooldown[member.id] ?? .distantPast) > Date() }
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Text(String(member.nickname.prefix(1))).font(.headline)
                    .frame(width: 32, height: 32).foregroundStyle(tint).background(tint.opacity(0.12), in: Circle())
                VStack(alignment: .leading, spacing: 3) {
                    Text(member.nickname + (mine ? "（我）" : "")).font(.headline).lineLimit(1).truncationMode(.middle)
                    Text(String(format: "%02d 号座位", member.seat) + (member.id == link.room?.ownerId ? " · 房主" : ""))
                        .font(.caption).foregroundStyle(.secondary)
                }
                Spacer(minLength: 0)
                if !mine && link.owner {
                    Menu {
                        Button("转让房主") { manage("transfer") }
                        Button("移出班级", role: .destructive) { manage("remove") }
                    } label: {
                        Image(systemName: "ellipsis")
                    }.fixedSize().disabled(link.working)
                }
            }
            HStack {
                Circle().fill(tint).frame(width: 7, height: 7)
                Text(title).font(.callout).foregroundStyle(tint)
                Spacer(minLength: 2)
                if let end = member.endsAt, state == "studying" || state == "resting" {
                    Text(countdown(Int(ceil(end.timeIntervalSince(now)))))
                        .font(.system(size: 23, weight: .medium, design: .rounded)).monospacedDigit()
                        .minimumScaleFactor(0.68)
                } else {
                    Text("—").foregroundStyle(.secondary)
                }
            }.frame(height: 30)
            Divider()
            HStack(spacing: 4) {
                Text(state == "offline" ? "今日 —" : "今日 " + duration(member.todayFocusSeconds ?? 0))
                    .foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength: 0)
                if !mine && state != "offline" {
                    Button(action: cheer) { Label(waiting ? "已送" : "加油", systemImage: "hands.clap.fill") }
                        .buttonStyle(.link).disabled(link.working || waiting || link.disconnected || link.paused)
                }
            }.font(.callout).frame(height: 20)
        }.card(16).overlay(
            RoundedRectangle(cornerRadius: 17).stroke(Color.linkBlue.opacity(mine ? 0.7 : 0), lineWidth: 1.5))
    }
}
