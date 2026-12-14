import SwiftUI

struct ReportView: View {
    @ObservedObject var model: ClockModel
    @State private var selection: Date?
    let calendar = Calendar.current
    var date: Date { selection ?? model.now }
    var record: DayRecord { model.data.history[dateKey(date)] ?? DayRecord() }
    var month: Date { calendar.dateInterval(of: .month, for: date)!.start }
    var week: [Date] { (-6...0).map { calendar.date(byAdding: .day, value: $0, to: date)! } }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack {
                Label(dateKey(date), systemImage: "calendar").font(.headline)
                if selection != nil { Button("回到今天") { selection = nil } }
                Spacer()
                Text("连续达标 \(model.data.streak(date)) 天 · 目标 80%").foregroundStyle(.secondary)
            }
            HStack {
                Stat(icon: "stopwatch.fill", title: "实际专注", value: duration(record.total), color: .ink)
                Stat(icon: "scope", title: "计划学习", value: duration(record.planned), color: .leaf)
                Stat(
                    icon: "chart.pie.fill", title: "计划完成率",
                    value: record.planned == 0 ? "—" : "\(record.percent)%", color: .purple)
                Stat(icon: "checkmark.circle.fill", title: "完整上课", value: "\(record.completed) 节", color: .orange)
            }.card()
            if let entries = record.attendance, !entries.isEmpty {
                VStack(alignment: .leading, spacing: 12) {
                    Label("课堂签到  ·  \(entries.count) 节", systemImage: "checkmark.seal.fill")
                        .font(.headline).foregroundStyle(Color.leaf)
                    ForEach(entries.values.sorted { $0.scheduled < $1.scheduled }) { item in
                        HStack {
                            Text(clockText(item.scheduled)).foregroundStyle(.secondary).monospacedDigit()
                            Text(item.title).lineLimit(1)
                            Spacer()
                            if let seat = item.seat { Text("\(seat) 号座").foregroundStyle(.secondary) }
                            Text(item.time + "  " + item.status).monospacedDigit()
                                .foregroundStyle(item.arrival == nil ? Color.red : item.onTime ? Color.leaf : .orange)
                        }
                    }
                }.card()
            }
            HStack(alignment: .top, spacing: 16) {
                VStack(alignment: .leading, spacing: 16) {
                    Text("近七天专注时长").font(.headline)
                    let totals = week.map { model.data.history[dateKey($0)]?.total ?? 0 }
                    let maximum = Double(max(totals.max() ?? 0, 60))
                    HStack(alignment: .bottom, spacing: 6) {
                        ForEach(week.indices, id: \.self) { i in
                            VStack(spacing: 6) {
                                Text("\(totals[i]/60)").font(.caption2).foregroundStyle(.secondary)
                                RoundedRectangle(cornerRadius: 5).fill(
                                    i == 6 ? Color.ink : Color.ink.opacity(0.38)
                                )
                                .frame(width: 20, height: max(3, 105 * Double(totals[i]) / maximum))
                                Text("周" + weekdays[weekday(week[i]) - 1]).font(.caption)
                            }.frame(maxWidth: .infinity)
                        }
                    }
                    Text("单位为分钟，包含手动开启的自习。").font(.caption).foregroundStyle(.secondary)
                    Divider()
                    Text("分心排行").font(.headline)
                    Text("尝试 \(record.interruptions) 次   ·   放行 \(record.passes) 次").foregroundStyle(.secondary)
                    ForEach(
                        record.attempts.keys.sorted(by: { record.attempts[$0]! > record.attempts[$1]! }),
                        id: \.self
                    ) { name in
                        HStack {
                            Text(name)
                            Spacer()
                            Text("\(record.attempts[name]!) 次").foregroundStyle(.orange)
                        }
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).card()
                VStack(spacing: 15) {
                    HStack {
                        Button {
                            selection = calendar.date(byAdding: .month, value: -1, to: month)
                        } label: {
                            Image(systemName: "chevron.left")
                        }
                        Spacer()
                        Text(String(dateKey(month).prefix(7))).font(.headline)
                        Spacer()
                        Button {
                            selection = calendar.date(byAdding: .month, value: 1, to: month)
                        } label: {
                            Image(systemName: "chevron.right")
                        }
                        .disabled(calendar.isDate(month, equalTo: model.now, toGranularity: .month))
                    }
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 7), spacing: 10) {
                        ForEach(weekdays, id: \.self) { day in Text(day).foregroundStyle(.secondary) }
                        ForEach(0..<(weekday(month) - 1), id: \.self) { _ in Color.clear.frame(height: 28) }
                        ForEach(1..<(calendar.range(of: .day, in: .month, for: month)!.upperBound), id: \.self) {
                            n in
                            let d = calendar.date(byAdding: .day, value: n - 1, to: month)!
                            let r = model.data.history[dateKey(d)]
                            let selected = calendar.isDate(d, inSameDayAs: date)
                            Button {
                                selection = d
                            } label: {
                                Text("\(n)").frame(width: 30, height: 30)
                                    .background(
                                        r?.achieved == true
                                            ? Color.leaf.opacity(0.28)
                                            : (r?.total ?? 0) > 0 ? Color.ink.opacity(0.15) : Color.clear,
                                        in: Circle()
                                    )
                                    .overlay(Circle().stroke(selected ? Color.ink : .clear, lineWidth: 1.5))
                            }.buttonStyle(.plain).disabled(d > model.now)
                        }
                    }
                    HStack {
                        Label("达标", systemImage: "circle.fill").foregroundStyle(Color.leaf)
                        Label("有学习记录", systemImage: "circle.fill").foregroundStyle(Color.ink)
                    }.font(.caption)
                }.frame(maxWidth: .infinity).card()
            }
        }
    }
}
