// Original, deterministic application identity. No third-party artwork.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 2 else { fatalError("Expected output PNG path") }
let colorSpace = CGColorSpaceCreateDeviceRGB()
guard let ctx = CGContext(data: nil, width: 1024, height: 1024, bitsPerComponent: 8,
                          bytesPerRow: 0, space: colorSpace,
                          bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else {
    fatalError("Cannot create RGB bitmap")
}
func color(_ hex: UInt32) -> CGColor {
    CGColor(red: CGFloat((hex >> 16) & 255) / 255,
            green: CGFloat((hex >> 8) & 255) / 255,
            blue: CGFloat(hex & 255) / 255, alpha: 1)
}
func rounded(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ radius: CGFloat, _ fill: UInt32) {
    ctx.setFillColor(color(fill))
    ctx.addPath(CGPath(roundedRect: CGRect(x: x, y: y, width: w, height: h),
                      cornerWidth: radius, cornerHeight: radius, transform: nil))
    ctx.fillPath()
}
ctx.setFillColor(color(0x173D42))
ctx.fill(CGRect(x:0,y:0,width:1024,height:1024))
rounded(214, 220, 550, 600, 88, 0x38696A)
rounded(280, 190, 530, 600, 76, 0xF4E8D4)
rounded(338, 600, 415, 85, 24, 0x295D60)
rounded(338, 478, 335, 31, 15, 0x859C96)
rounded(338, 410, 395, 31, 15, 0x859C96)
rounded(338, 342, 260, 31, 15, 0x859C96)
rounded(645, 225, 180, 180, 65, 0xC28B58)
ctx.setStrokeColor(color(0x173D42))
ctx.setLineWidth(18)
ctx.setLineCap(.round)
ctx.move(to: CGPoint(x: 690,y: 311))
ctx.addLine(to: CGPoint(x: 727,y: 274))
ctx.addLine(to: CGPoint(x: 781,y: 344))
ctx.strokePath()
guard let image = ctx.makeImage(),
      let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath:CommandLine.arguments[1]) as CFURL,
                                                  UTType.png.identifier as CFString,1,nil) else {
    fatalError("Cannot create PNG")
}
CGImageDestinationAddImage(dest,image,nil)
guard CGImageDestinationFinalize(dest) else { fatalError("Cannot save PNG") }
