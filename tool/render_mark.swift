// Run from the project root on macOS with swift tool/render_mark.swift.
// The same geometry supplies the Home Screen icon, launch screen and Flutter header.
import AppKit
import Foundation

let assets = URL(fileURLWithPath: "ios/Runner/Assets.xcassets", isDirectory: true)
let srgb = CGColorSpace(name: CGColorSpace.sRGB)!
func color(_ rgb: Int) -> CGColor {
    CGColor(colorSpace: srgb, components: [
        CGFloat(rgb >> 16) / 255, CGFloat((rgb >> 8) & 255) / 255, CGFloat(rgb & 255) / 255, 1
    ])!
}

func drawMark(size: Int, output: URL) throws {
    let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8,
                        bytesPerRow: 0, space: srgb, bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let ink = 0x080f11
    let emerald = 0x4be5ad
    let cyan = 0x61e5ff
    ctx.setFillColor(color(ink))
    ctx.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
    ctx.translateBy(x: 0, y: 1024)
    ctx.scaleBy(x: 1, y: -1)
    func box(_ x: Int, _ y: Int, _ width: Int, _ height: Int, _ r: Int, _ hue: Int) {
        let rect = CGRect(x:x,y:y,width:width,height:height)
        ctx.addPath(CGPath(roundedRect:rect, cornerWidth:CGFloat(r),cornerHeight:CGFloat(r),transform:nil))
        ctx.setFillColor(color(hue))
        ctx.fillPath()
    }
    // A woolly terminal, with a bright prompt across its face.
    for side in [-1, 1] {
        ctx.saveGState()
        ctx.translateBy(x: 512, y: 0)
        ctx.scaleBy(x: CGFloat(side), y: 1)
        ctx.translateBy(x: 303, y: 498)
        ctx.rotate(by: -0.52)
        box(-118, -72, 256, 154, 77, emerald)
        box(0, -17, 92, 50, 25, ink)
        ctx.restoreGState()
    }
    box(222,237,580,632,210,emerald)
    box(266,156,492,334,165,emerald)
    box(369,111,286,267,130,emerald)
    box(194,265,636,275,133,emerald)
    box(285,321,454,479,157,ink)
    box(375,217,274,180,84,emerald)
    box(260,285,163,83,41,emerald)
    box(601,285,163,83,41,emerald)
    ctx.setStrokeColor(color(emerald))
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setLineWidth(45)
    ctx.move(to:CGPoint(x:395,y:480))
    ctx.addLine(to:CGPoint(x:467,y:541))
    ctx.addLine(to:CGPoint(x:395,y:602))
    ctx.strokePath()
    box(538,567,120,44,22,cyan)
    box(464,691,96,39,19,emerald)
    let rep = NSBitmapImageRep(cgImage: ctx.makeImage()!)
    try rep.representation(using: .png, properties: [:])!.write(to: output, options: .atomic)
}

for (folder, base) in [("AppIcon.appiconset", 0.0), ("LaunchImage.imageset", 128.0)] {
    let dir = assets.appendingPathComponent(folder)
    let data = try Data(contentsOf: dir.appendingPathComponent("Contents.json"))
    let catalog = try JSONSerialization.jsonObject(with: data) as! [String: Any]
    for entry in catalog["images"] as! [[String: String]] {
        guard let name = entry["filename"], let scale = entry["scale"]?.first?.wholeNumberValue else { continue }
        let points = entry["size"].flatMap { Double($0.components(separatedBy: "x")[0]) } ?? base
        let size = Int((points * Double(scale)).rounded())
        precondition(size > 0 && size <= 1024 && !name.contains("/"))
        try drawMark(size: size, output: dir.appendingPathComponent(name))
    }
}
try FileManager.default.createDirectory(atPath: "assets", withIntermediateDirectories: true)
try drawMark(size: 256, output: URL(fileURLWithPath: "assets/mark.png"))
