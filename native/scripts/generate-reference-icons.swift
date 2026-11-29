// Nine icon crops from the artwork supplied by the project owner.
import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

guard CommandLine.arguments.count == 3 else { fatalError("Usage: generate-reference-icons.swift SHEET_BASE64 ASSETS_DIRECTORY") }
let source = URL(fileURLWithPath: CommandLine.arguments[1])
let root = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let encoded = try String(contentsOf: source, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
let checksum = encoded.utf8.reduce(UInt32(2166136261)) { ($0 ^ UInt32($1)) &* 16777619 }
guard encoded.count == 9936, checksum == 1160992711,
      let bytes = Data(base64Encoded: encoded),
      let reader = CGImageSourceCreateWithData(bytes as CFData, nil),
      let sheet = CGImageSourceCreateImageAtIndex(reader, 0, nil),
      sheet.width == 576, sheet.height == 576 else { fatalError("Invalid reference artwork") }

func write(_ image: CGImage, to url: URL, size: Int) {
    guard let ctx = CGContext(data:nil,width:size,height:size,bitsPerComponent:8,bytesPerRow:0,
                              space:CGColorSpaceCreateDeviceRGB(),bitmapInfo:CGImageAlphaInfo.noneSkipLast.rawValue) else {
        fatalError("Cannot create RGB icon")
    }
    ctx.interpolationQuality = .high
    ctx.draw(image,in:CGRect(x:0,y:0,width:size,height:size))
    guard let rendered = ctx.makeImage(),
          let dest = CGImageDestinationCreateWithURL(url as CFURL,UTType.png.identifier as CFString,1,nil) else {
        fatalError("Cannot encode icon")
    }
    CGImageDestinationAddImage(dest,rendered,nil)
    guard CGImageDestinationFinalize(dest) else { fatalError("Cannot write icon") }
}
func manifest(_ file: String, icon: Bool) throws -> Data {
    var item: [String:String] = ["filename":file,"idiom":"universal"]
    if icon { item["platform"] = "ios"; item["size"] = "1024x1024" }
    return try JSONSerialization.data(withJSONObject:["images":[item],"info":["author":"xcode","version":1]],options:[.prettyPrinted,.sortedKeys])
}
for index in 0..<9 {
    let number = String(format:"%02d",index+1)
    let name = index == 0 ? "AppIcon" : "Icon"+number
    let rect = CGRect(x:(index % 3)*192,y:(index / 3)*192,width:192,height:192)
    guard let crop = sheet.cropping(to:rect) else { fatalError("Cannot crop icon") }
    let iconDir = root.appendingPathComponent(name+".appiconset",isDirectory:true)
    let previewDir = root.appendingPathComponent("IconPreview"+number+".imageset",isDirectory:true)
    try FileManager.default.createDirectory(at:iconDir,withIntermediateDirectories:true)
    try FileManager.default.createDirectory(at:previewDir,withIntermediateDirectories:true)
    write(crop,to:iconDir.appendingPathComponent("AppIcon.png"),size:1024)
    write(crop,to:previewDir.appendingPathComponent("Preview.png"),size:192)
    // Keep the tracked primary manifest unchanged.
    if index != 0 { try manifest("AppIcon.png",icon:true).write(to:iconDir.appendingPathComponent("Contents.json")) }
    try manifest("Preview.png",icon:false).write(to:previewDir.appendingPathComponent("Contents.json"))
}
