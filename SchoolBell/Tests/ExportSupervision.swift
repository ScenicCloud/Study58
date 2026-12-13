import SwiftUI

// Share the exact SwiftUI backdrop with WPF. Both clients draw their text and controls live.
@main @MainActor struct ExportSupervision {
    static func main() throws {
        _ = NSApplication.shared
        let directory = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        for teacher in [StudyTeacher.li, .liu, .gao, .jiang] {
            let content = StudyBackdrop(teacher: teacher, focus: true, supervision: true)
                .frame(width: 492, height: 200)
            let renderer = ImageRenderer(content: content)
            renderer.scale = 2
            guard let result = renderer.cgImage,
                let png = NSBitmapImageRep(cgImage: result).representation(using: .png, properties: [:])
            else { throw BellError("无法导出监督面板") }
            let name = teacher == .jiang ? "Landscape" : teacher.rawValue
            try png.write(to: directory.appendingPathComponent(name + ".png"))
        }
    }
}
