import Foundation
import CryptoKit

public enum ConnectionError: Error { case invalidCredential, invalidResponse, unavailable, unsupported }
public struct AuthorizedPage: Identifiable, Equatable {
    public let id: UUID
    public let title: String
}
public struct PageSearch {
    public let pages: [AuthorizedPage]
    public let nextCursor: String?
}

/// Fixed official HTTPS endpoint. No OAuth client secret in a distributed app.
/// The caller supplies a separately authorized connection token.
public final class NotionConnection {
    public typealias Transport = (URLRequest) async throws -> (Data, URLResponse)
    private let token: String
    private let transport: Transport

    public static func validToken(_ token: String) -> Bool {
        (1...4096).contains(token.utf8.count) &&
        token.utf8.allSatisfy { (33...126).contains($0) }
    }
    public init(token: String, transport: Transport? = nil) throws {
        guard Self.validToken(token) else { throw ConnectionError.invalidCredential }
        self.token = token
        self.transport = transport ?? { request in
            let config = URLSessionConfiguration.ephemeral
            config.httpCookieStorage = nil
            config.urlCache = nil
            config.timeoutIntervalForRequest = 20
            config.timeoutIntervalForResource = 30
            let session = URLSession(configuration:config, delegate:NoRedirect(), delegateQueue:nil)
            defer { session.finishTasksAndInvalidate() }
            return try await session.data(for:request)
        }
    }

    private func post(_ endpoint: String, _ body: [String:Any]) async throws -> [String:Any] {
        guard ["search","pages"].contains(endpoint),
              let url = URL(string:"https://api.notion.com/v1/"+endpoint) else { throw ConnectionError.unsupported }
        var request = URLRequest(url:url)
        request.httpMethod = "POST"
        request.setValue("Bearer "+token, forHTTPHeaderField:"Authorization")
        request.setValue("2026-03-11",forHTTPHeaderField:"Notion-Version")
        request.setValue("application/json",forHTTPHeaderField:"Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject:body)
        let data: Data
        let response: URLResponse
        do {
            (data,response) = try await transport(request)
        } catch is CancellationError {
            throw CancellationError()
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw ConnectionError.unavailable
        }
        guard let http = response as? HTTPURLResponse, http.url == url, (200...299).contains(http.statusCode),
              data.count <= 2_097_152, let result = try JSONSerialization.jsonObject(with:data) as? [String:Any] else {
            throw ConnectionError.invalidResponse
        }
        return result
    }

    public func search(query: String, cursor: String? = nil) async throws -> PageSearch {
        guard query.unicodeScalars.count <= 200, !query.contains("\0"),
              cursor.map({ !$0.isEmpty && $0.utf8.count <= 200 }) ?? true else { throw ConnectionError.invalidResponse }
        var body: [String:Any] = ["page_size":25,"filter":["property":"object","value":"page"]]
        if !query.isEmpty { body["query"] = query }
        if let cursor { body["start_cursor"] = cursor }
        let result = try await post("search",body)
        guard let rows = result["results"] as? [[String:Any]], rows.count <= 25,
              let hasMore = result["has_more"] as? Bool else { throw ConnectionError.invalidResponse }
        let next = hasMore ? result["next_cursor"] as? String : nil
        if hasMore {
            guard let next, next != cursor, !next.isEmpty, next.utf8.count <= 200 else { throw ConnectionError.invalidResponse }
        }
        var pages: [AuthorizedPage] = []
        for row in rows {
            guard row["object"] as? String == "page", row["in_trash"] as? Bool != true,
                  row["archived"] as? Bool != true, row["is_archived"] as? Bool != true,
                  let id = UUID(uuidString:row["id"] as? String ?? "") else { continue }
            let props = row["properties"] as? [String:[String:Any]] ?? [:]
            let title = props.values.first { $0["type"] as? String == "title" }?["title"] as? [[String:Any]] ?? []
            let name = title.compactMap { $0["plain_text"] as? String }.joined()
            pages.append(AuthorizedPage(id:id,title:name.isEmpty ? "Untitled" : String(name.prefix(500))))
        }
        return PageSearch(pages:pages,nextCursor:next)
    }

    /// Preview is immutable and contains only selected title/source/identifier.
    public struct Draft {
        public let parent: AuthorizedPage
        public let records: [LocalRecord]
        public let digest: String
        public init(parent: AuthorizedPage, records: [LocalRecord]) throws {
            guard (1...25).contains(records.count) else { throw CatalogError.invalidImport }
            self.parent = parent
            self.records = records.sorted { lhs, rhs in
                lhs.source == rhs.source ? lhs.externalID < rhs.externalID : lhs.source < rhs.source
            }
            let data = try LocalExport.render(self.records,format:.json)
            digest = SHA256.hash(data:Data(parent.id.uuidString.utf8)+data).map { String(format:"%02x",$0) }.joined()
        }
    }

    public func send(_ draft: Draft) async throws -> UUID {
        let children: [[String:Any]] = draft.records.map { record in
            ["object":"block","type":"paragraph","paragraph":["rich_text":[["type":"text","text":["content":record.title+"\n"+record.source+" / "+record.externalID]]]]]
        }
        let body: [String:Any] = ["parent":["type":"page_id","page_id":draft.parent.id.uuidString],
          "properties":["title":["type":"title","title":[["type":"text","text":["content":"JavConnect "+draft.digest]]]]],
          "children":children]
        let result = try await post("pages",body)
        guard result["object"] as? String == "page",let id = UUID(uuidString:result["id"] as? String ?? "") else {
            throw ConnectionError.invalidResponse
        }
        return id
    }
}

private final class NoRedirect: NSObject, URLSessionTaskDelegate {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}
