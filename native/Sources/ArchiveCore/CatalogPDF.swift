import Foundation
import CoreGraphics
import CoreText

/// Plain text PDF, one page or more per record; no links, scripts or private fields.
enum CatalogPDF {
    static func render(_ records: [LocalRecord]) throws -> Data {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else {
            throw CatalogError.storageUnavailable
        }
        var media = CGRect(x: 0, y: 0, width: 595, height: 842)
        guard let context = CGContext(consumer: consumer, mediaBox: &media, nil) else {
            throw CatalogError.storageUnavailable
        }
        let font = CTFontCreateWithName("Helvetica" as CFString, 13, nil)
        let attrs = [NSAttributedString.Key(kCTFontAttributeName as String): font]
        let bounds = CGRect(x: 48, y: 48, width: 499, height: 746)
        let path = CGPath(rect: bounds, transform: nil)
        for record in records {
            let text = NSAttributedString(string: "\(record.title)\n\nSource: \(record.source)\nID: \(record.externalID)", attributes: attrs)
            let setter = CTFramesetterCreateWithAttributedString(text as CFAttributedString)
            var location = 0
            var pages = 0
            while location < text.length {
                let frame = CTFramesetterCreateFrame(setter, CFRange(location: location, length: 0), path, nil)
                let visible = CTFrameGetVisibleStringRange(frame)
                guard visible.length > 0, pages < 32 else {
                    context.closePDF()
                    throw CatalogError.storageUnavailable
                }
                context.beginPDFPage(nil)
                context.textMatrix = .identity
                CTFrameDraw(frame, context)
                context.endPDFPage()
                location += visible.length
                pages += 1
            }
        }
        context.closePDF()
        return data as Data
    }
}
