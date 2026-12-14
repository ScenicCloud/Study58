import SwiftUI

struct AttendanceView: View {
    @ObservedObject var model: ClockModel
    @ObservedObject var room: RoomController
    var compact = false

    private var seat: String {
        guard let n = room.members.first(where: { $0.id == room.myID })?.seat else { return "" }
        return "\(n) 号座 · "
    }

    var body: some View {
        if model.scheduledClass {
            let session = model.session
            let tint: Color = model.overdue || model.arrival?.onTime == false ? .orange : model.awaitingSeat ? .linkBlue : .leaf
            HStack(spacing: 12) {
                if !compact {
                    Image(systemName: model.awaitingSeat ? "chair.fill" : "checkmark.circle.fill")
                        .font(.system(size: 18, weight: .semibold))
                        .frame(width: 38, height: 38)
                        .background(tint.opacity(0.11), in: Circle())
                        .foregroundStyle(tint)
                }
                VStack(alignment: .leading, spacing: 4) {
                    Text(compact ? (model.awaitingSeat ? "待签到" : "已落座") : seat + model.current.name)
                        .font(.headline).lineLimit(1)
                    if let entry = model.arrival {
                        Text(entry.time + " · " + entry.status)
                            .monospacedDigit().foregroundStyle(tint)
                    } else {
                        Text(model.overdue ? (compact ? "已迟到" : "已迟到，下课前未签到将记为旷课。")
                             : "签到剩余 " + countdown(model.deadline - model.sec))
                            .foregroundStyle(.secondary).font(.callout)
                    }
                }
                Spacer(minLength: 2)
                if model.awaitingSeat {
                    Button("签到落座") { model.checkIn(session) }
                        .actionStyle().disabled(model.suspended)
                } else {
                    Image(systemName: "checkmark.seal.fill").font(.title2).foregroundStyle(tint)
                }
            }
            .padding(compact ? 10 : 14)
            .background(tint.opacity(0.07), in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).stroke(tint.opacity(0.17), lineWidth: 1))
        }
    }
}
