import CoreGraphics
import Foundation
import ImageIO

// Draw the app's five-bar interface mark at the two iPhone icon sizes.
for scale in [2, 3] {
    let n = 60 * scale
    let ctx = CGContext(data: nil, width: n, height: n, bitsPerComponent: 8, bytesPerRow: n * 4,
                        space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)!
    ctx.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
    ctx.setFillColor(red: 0.075, green: 0.075, blue: 0.08, alpha: 1)
    ctx.fill(CGRect(x: 0, y: 0, width: 60, height: 60))
    ctx.setStrokeColor(red: 1, green: 0.40, blue: 0.22, alpha: 1)
    ctx.setLineWidth(6)
    ctx.setLineCap(.round)
    let heights: [CGFloat] = [9, 23, 40, 20, 10]
    for (i, h) in heights.enumerated() {
        let x = 12 + CGFloat(i) * 9
        ctx.move(to: CGPoint(x: x - h * 0.09, y: 30 - h / 2))
        ctx.addLine(to: CGPoint(x: x + h * 0.09, y: 30 + h / 2))
    }
    ctx.strokePath()
    let file = URL(fileURLWithPath: CommandLine.arguments[1]).appendingPathComponent("AppIcon60x60@\(scale)x.png")
    let dest = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)!
    CGImageDestinationAddImage(dest, ctx.makeImage()!, nil)
    precondition(CGImageDestinationFinalize(dest))
}