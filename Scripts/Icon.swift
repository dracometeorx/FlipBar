import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let out = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)
let space = CGColorSpaceCreateDeviceRGB()
for points in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let size = points * scale
    let ctx = CGContext(
      data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0, space: space,
      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    ctx.scaleBy(x: CGFloat(size) / 1024, y: CGFloat(size) / 1024)
    let bg = CGPath(
      roundedRect: CGRect(x: 88, y: 88, width: 848, height: 848), cornerWidth: 195,
      cornerHeight: 195, transform: nil)
    ctx.addPath(bg)
    ctx.clip()
    let stops = [
      CGColor(red: 0.09, green: 0.15, blue: 0.36, alpha: 1),
      CGColor(red: 0.06, green: 0.38, blue: 0.62, alpha: 1),
      CGColor(red: 0.0, green: 0.72, blue: 0.74, alpha: 1),
    ]
    let g = CGGradient(colorsSpace: space, colors: stops as CFArray, locations: [0, 0.62, 1])!
    ctx.drawLinearGradient(
      g, start: CGPoint(x: 305, y: 65), end: CGPoint(x: 713, y: 960),
      options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    ctx.setStrokeColor(CGColor(gray: 1, alpha: 1))
    ctx.setLineWidth(68)
    ctx.move(to: CGPoint(x: 340, y: 736))
    ctx.addLine(to: CGPoint(x: 512, y: 622))
    ctx.addLine(to: CGPoint(x: 684, y: 736))
    ctx.strokePath()
    for col in 0..<3 {
      for row in 0..<2 {
        let tile = CGRect(x: 287 + col * 166, y: 233 + row * 164, width: 118, height: 118)
        ctx.setFillColor(
          row == 0 && col == 2
            ? CGColor(red: 0.38, green: 1, blue: 0.87, alpha: 1)
            : CGColor(gray: 1, alpha: row == 0 ? 0.82 : 1))
        ctx.addPath(CGPath(roundedRect: tile, cornerWidth: 31, cornerHeight: 31, transform: nil))
        ctx.fillPath()
      }
    }
    let name = "icon_\(points)x\(points)" + (scale == 2 ? "@2x" : "") + ".png"
    let dst = CGImageDestinationCreateWithURL(
      out.appendingPathComponent(name) as CFURL, UTType.png.identifier as CFString, 1, nil)!
    CGImageDestinationAddImage(dst, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dst))
  }
}
// Encode the PNG representations directly to avoid needing an Xcode asset catalog.
func chunk(_ tag: String, _ data: Data) -> Data {
  var size = UInt32(data.count + 8).bigEndian
  return Data(tag.utf8) + withUnsafeBytes(of: &size) { Data($0) } + data
}
var icons = Data()
for (index, type) in [
  "icp4", "ic11", "icp5", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10",
].enumerated() {
  let p = [16, 32, 128, 256, 512][index / 2]
  let file = "icon_\(p)x\(p)" + (index % 2 == 1 ? "@2x" : "") + ".png"
  icons += chunk(type, try Data(contentsOf: out.appendingPathComponent(file)))
}
try chunk("icns", icons).write(to: URL(fileURLWithPath: "Resources/FlipBar.icns"))
