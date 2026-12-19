// 在 macOS CI 上生成 1024x1024 应用图标（深蓝底 + 金色「墨」字）
// 用法: swift Tools/generate-icon.swift <输出路径>
import AppKit

let output = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "MoDu/Assets.xcassets/AppIcon.appiconset/icon-1024.png"
let size = NSSize(width: 1024, height: 1024)
let image = NSImage(size: size)
image.lockFocus()

let gradient = NSGradient(colors: [
    NSColor(calibratedRed: 0.02, green: 0.10, blue: 0.28, alpha: 1),
    NSColor(calibratedRed: 0.05, green: 0.23, blue: 0.48, alpha: 1)
])!
gradient.draw(in: NSRect(origin: .zero, size: size), angle: -60)

let text = "墨" as NSString
let attributes: [NSAttributedString.Key: Any] = [
    .font: NSFont(name: "STSongti-SC-Bold", size: 560) ?? NSFont.boldSystemFont(ofSize: 560),
    .foregroundColor: NSColor(calibratedRed: 0.85, green: 0.68, blue: 0.32, alpha: 1)
]
let textSize = text.size(withAttributes: attributes)
text.draw(at: NSPoint(x: (size.width - textSize.width) / 2,
                      y: (size.height - textSize.height) / 2),
          withAttributes: attributes)
image.unlockFocus()

guard let tiff = image.tiffRepresentation,
      let bitmap = NSBitmapImageRep(data: tiff),
      let png = bitmap.representation(using: .png, properties: [:]) else {
    fatalError("icon render failed")
}
try png.write(to: URL(fileURLWithPath: output))
print("icon written to \(output)")
