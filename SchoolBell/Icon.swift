import AppKit

// School emblem from the official WeChat badge on the Qingdao government school profile.
// https://www.qingdao.gov.cn/ywdt/zwzl/ggqsydwgk/jy_208048/ptzxx/sdsqddwsbzx/xxgk/jbjj/202309/W020251215599806793698.jpg
let emblem = NSImage(contentsOfFile: "Qingdao58.png")!
emblem.size = NSSize(width: 470, height: 470)

func icon(_ side: Int) -> Data {
    let bitmap = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let context = NSGraphicsContext(bitmapImageRep: bitmap)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = context
    let c = context.cgContext
    c.scaleBy(x: CGFloat(side) / 1024, y: CGFloat(side) / 1024)
    let tile = NSBezierPath(roundedRect: NSRect(x: 85, y: 85, width: 854, height: 854), xRadius: 195, yRadius: 195)
    NSColor.white.setFill()
    tile.fill()
    let destination = NSRect(x: 108, y: 108, width: 808, height: 808)
    NSBezierPath(ovalIn: destination).addClip()
    context.imageInterpolation = .high
    emblem.draw(
        in: destination, from: NSRect(x: 12, y: 12, width: 448, height: 448), operation: .sourceOver, fraction: 1)
    NSGraphicsContext.restoreGraphicsState()
    return bitmap.representation(using: .png, properties: [:])!
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
for n in [16, 32, 128, 256, 512] {
    for scale in 1...2 {
        let file = "icon_\(n)x\(n)" + (scale == 2 ? "@2x" : "") + ".png"
        try icon(n * scale).write(to: folder.appendingPathComponent(file))
    }
}
