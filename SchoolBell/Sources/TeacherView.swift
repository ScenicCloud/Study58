import SwiftUI

// Anchors are fractions of the original photo, measured from the top left.
private struct Portrait {
    let image: NSImage
    let head: CGPoint
    let heightRatio: CGFloat
    let position: CGFloat
    let fade: ClosedRange<CGFloat>

    private init?(
        _ file: String, head: CGPoint, scale: CGFloat, position: CGFloat,
        fade: ClosedRange<CGFloat>
    ) {
        guard let url = Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Portraits"),
            let source = NSImage(contentsOf: url)
        else { return nil }
        image = source
        self.head = head
        heightRatio = scale
        self.position = position
        self.fade = fade
    }

    static let images: [StudyTeacher: Portrait] = [
        StudyTeacher.li: Portrait(
            "李宁.jpg", head: CGPoint(x: 0.28, y: 0.134), scale: 2.24, position: 0.68, fade: 0...0.14),
        .liu: Portrait("刘加宝.png", head: CGPoint(x: 0.493, y: 0.112), scale: 1.77, position: 0.744, fade: 0...0.35),
        .gao: Portrait(
            "高登营.jpeg", head: CGPoint(x: 0.36, y: 0.28), scale: 1.61, position: 0.754, fade: 0.195...0.28),
    ].compactMapValues { $0 }
}

// The window, sign and lettering in this 1800 × 1200 photo surround the sitter.
// Trace the visible upper body in source coordinates so it scales with the card.
private struct GaoSilhouette: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: 355, y: 1120))
        path.addLine(to: CGPoint(x: 361, y: 781))
        path.addCurve(
            to: CGPoint(x: 554, y: 670), control1: CGPoint(x: 386, y: 730), control2: CGPoint(x: 508, y: 668))
        path.addLine(to: CGPoint(x: 575, y: 650))
        path.addLine(to: CGPoint(x: 560, y: 622))
        path.addCurve(
            to: CGPoint(x: 521, y: 537), control1: CGPoint(x: 530, y: 631), control2: CGPoint(x: 486, y: 530))
        path.addCurve(
            to: CGPoint(x: 553, y: 365), control1: CGPoint(x: 501, y: 476), control2: CGPoint(x: 475, y: 443))
        path.addCurve(
            to: CGPoint(x: 774, y: 473), control1: CGPoint(x: 631, y: 317), control2: CGPoint(x: 756, y: 341))
        path.addCurve(
            to: CGPoint(x: 788, y: 507), control1: CGPoint(x: 795, y: 487), control2: CGPoint(x: 794, y: 491))
        path.addCurve(
            to: CGPoint(x: 788, y: 671), control1: CGPoint(x: 817, y: 562), control2: CGPoint(x: 804, y: 612))
        path.addCurve(
            to: CGPoint(x: 970, y: 781), control1: CGPoint(x: 888, y: 711), control2: CGPoint(x: 942, y: 720))
        path.addCurve(
            to: CGPoint(x: 1092, y: 1145), control1: CGPoint(x: 1024, y: 839), control2: CGPoint(x: 1096, y: 1060))
        path.closeSubpath()
        return path.applying(CGAffineTransform(scaleX: rect.width / 1800, y: rect.height / 1200))
    }
}

struct StudyBackdrop: View {
    let teacher: StudyTeacher
    let focus: Bool
    var supervision = false

    var body: some View {
        if let portrait = Portrait.images[teacher] {
            GeometryReader { proxy in
                let size = proxy.size
                let aspect = portrait.image.size.width / portrait.image.size.height
                let height = size.height * portrait.heightRatio
                let width = height * aspect
                let x = max(size.width * portrait.position, size.width - width * (0.96 - portrait.head.x))
                let originX = x - width * portrait.head.x
                let originY = size.height * 0.09 - height * portrait.head.y
                let leading = supervision ? Color(red: 0.49, green: 0.16, blue: 0.045) :
                    focus ? Color(red: 0.09, green: 0.18, blue: 0.42) : Color(red: 0.02, green: 0.25, blue: 0.25)
                let trailing = supervision ? Color(red: 1, green: 0.56, blue: 0.19) :
                    focus ? Color(red: 0.22, green: 0.41, blue: 0.70) : Color(red: 0.11, green: 0.47, blue: 0.44)
                ZStack(alignment: .topLeading) {
                    LinearGradient(colors: [leading, trailing], startPoint: .leading, endPoint: .trailing)
                    if teacher == .gao {
                        RadialGradient(
                            colors: [.white.opacity(0.32), .clear], center: UnitPoint(x: x / size.width, y: 0.62),
                            startRadius: 0, endRadius: size.height * 1.2)
                    }
                    Image(nsImage: portrait.image)
                        .resizable().interpolation(.high)
                        .frame(width: width, height: height)
                        .mask {
                            LinearGradient(
                                stops: [
                                    .init(color: .clear, location: portrait.fade.lowerBound),
                                    .init(color: .black, location: portrait.fade.upperBound),
                                    .init(color: .black, location: 0.84),
                                    .init(color: .clear, location: 1),
                                ], startPoint: .leading, endPoint: .trailing
                            )
                            .mask {
                                if teacher == .gao {
                                    GaoSilhouette().blur(radius: 0.85)
                                } else {
                                    Rectangle()
                                }
                            }
                        }
                        .opacity(0.96)
                        .offset(x: originX, y: originY)
                    LinearGradient(
                        colors: [.clear, leading.opacity(0.30)], startPoint: .center, endPoint: .bottom)
                }
                .frame(width: size.width, height: size.height, alignment: .topLeading)
                .clipped()
            }.accessibilityHidden(true)
        } else {
            Landscape(focus: focus, supervision: supervision)
        }
    }
}

struct TeacherMenu: View {
    @ObservedObject var model: ClockModel
    var body: some View {
        Menu {
            Picker("选择看自习的老师", selection: Binding(get: { model.teacher }, set: model.selectTeacher)) {
                ForEach(StudyTeacher.allCases, id: \.self) { teacher in
                    Text(teacher.rawValue).tag(teacher)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HStack(spacing: 7) {
                Text(model.teacher.title).font(.system(size: 17, weight: .semibold))
                Image(systemName: "chevron.down").font(.system(size: 11, weight: .bold))
            }
            .padding(.vertical, 6).padding(.horizontal, 11)
            .background(.primary.opacity(0.12), in: Capsule())
            .contentShape(Capsule())
        }
        .menuStyle(.borderlessButton).menuIndicator(.hidden).fixedSize()
        .help("选择看自习的老师")
    }
}
