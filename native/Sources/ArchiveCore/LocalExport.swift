import Foundation

public enum ExportFormat: String, CaseIterable, Identifiable {
    case md, json, csv, pdf
    public var id: String { rawValue }
}

public enum LocalExport {
    public static func render(_ records: [LocalRecord], format: ExportFormat) throws -> Data {
        guard (1...100).contains(records.count), Set(records.map(\.id)).count == records.count else {
            throw CatalogError.invalidImport
        }
        switch format {
        case .pdf:
            return try CatalogPDF.render(records)
        case .json:
            let rows = records.map { ["source":$0.source, "external_id":$0.externalID, "title":$0.title] }
            return try JSONSerialization.data(withJSONObject:["schema_version":1,"records":rows], options:[.prettyPrinted,.sortedKeys])
        case .md:
            let body = records.map { "## " + markdown($0.title) + "\n\n- source: " + markdown($0.source) + "\n- external_id: " + markdown($0.externalID) + "\n" }.joined(separator:"\n")
            return Data(("# Catalog export\n\n"+body).utf8)
        case .csv:
            let body = records.map { [$0.title,$0.source,$0.externalID].map(csv).joined(separator:",") }.joined(separator:"\r\n")
            return Data(("\u{FEFF}title,source,external_id\r\n"+body+"\r\n").utf8)
        }
    }
    private static func markdown(_ text: String) -> String {
        text.unicodeScalars.map { scalar in
            if scalar == " " || scalar == "\n" || scalar == "\r" { return " " }
            if CharacterSet.alphanumerics.contains(scalar) { return String(scalar) }
            return "&#\(scalar.value);"
        }.joined()
    }
    private static func csv(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in:.whitespacesAndNewlines)
        let dangerous = trimmed.first.map { "=+-@".contains($0) } ?? false
        let prefix = dangerous || text.hasPrefix("\t") || text.hasPrefix("\r") || text.hasPrefix("\n") ? "'" : ""
        return "\"" + (prefix+text).replacingOccurrences(of:"\"",with:"\"\"") + "\""
    }
}
