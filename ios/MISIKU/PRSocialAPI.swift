import Foundation

final class PRSocialAPI {
    static let base = "https://pr.social"
    private let http: BotHTTPClient
    private let cookieHeader: String

    init(token: String, door: String, http: BotHTTPClient) {
        self.http = http
        self.cookieHeader = "token=\(token); door=\(door)"
    }

    private func headers() -> [String: String] {
        [
            "User-Agent": "Mozilla/5.0 (Linux; Android 10; K) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/158.0.0.0 Mobile Safari/537.36",
            "Accept": "application/json, text/plain, */*",
            "Accept-Language": "en-US,en;q=0.9",
            "Referer": Self.base + "/cabinet",
            "Origin": Self.base,
            "X-Requested-With": "XMLHttpRequest",
            "Cookie": cookieHeader
        ]
    }

    func fetchAllTasks(platform: String = "instagram", maxPages: Int = 10) async -> [[String: Any]] {
        var rowsAll: [[String: Any]] = []
        var seenIds = Set<String>()

        for page in 1...max(1, maxPages) {
            let url = "\(Self.base)/api/cabinet/tasks/list?p=\(page)&net=\(platform)&sort=reward"
            guard let r = try? await http.request(method: "GET", urlString: url, headers: headers()),
                  r.statusCode == 200,
                  let json = try? JSONSerialization.jsonObject(with: r.bodyData) else {
                break
            }

            var rows: [[String: Any]] = []
            var pages: Int?
            if let arr = json as? [[String: Any]] {
                rows = arr
            } else if let dict = json as? [String: Any] {
                if let listDict = dict["list"] as? [String: Any] {
                    rows = (listDict["rows"] as? [[String: Any]]) ?? []
                    pages = listDict["pages"] as? Int
                } else if let listArr = dict["list"] as? [[String: Any]] {
                    rows = listArr
                } else {
                    rows = (dict["rows"] as? [[String: Any]])
                        ?? (dict["tasks"] as? [[String: Any]])
                        ?? (dict["items"] as? [[String: Any]])
                        ?? (dict["data"] as? [[String: Any]])
                        ?? []
                }
                if pages == nil {
                    pages = dict["pages"] as? Int
                }
            }

            if rows.isEmpty { break }
            for row in rows {
                let tid = "\(row["id"] ?? "")"
                if !tid.isEmpty && !seenIds.contains(tid) {
                    seenIds.insert(tid)
                    rowsAll.append(row)
                }
            }
            if let p = pages, page >= p { break }
            try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 0.3...0.8) * 1_000_000_000))
        }

        rowsAll.sort { a, b in
            let ra = Double("\(a["reward"] ?? 0)") ?? 0
            let rb = Double("\(b["reward"] ?? 0)") ?? 0
            return ra > rb
        }
        return rowsAll
    }

    func taskStart(tid: String) async throws -> HTTPResponseData {
        try await http.request(method: "POST", urlString: "\(Self.base)/api/tasks/\(tid)/start", headers: headers())
    }

    func taskCheck(tid: String) async throws -> HTTPResponseData {
        try await http.request(method: "POST", urlString: "\(Self.base)/api/tasks/\(tid)/api-check", headers: headers())
    }

    func taskCancel(tid: String) async throws -> HTTPResponseData {
        try await http.request(method: "POST", urlString: "\(Self.base)/api/tasks/\(tid)/cancel", headers: headers())
    }
}
