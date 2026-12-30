import Foundation

struct HTTPResponseData {
    let statusCode: Int
    let bodyData: Data
    var text: String {
        String(data: bodyData, encoding: .utf8) ?? String(data: bodyData, encoding: .isoLatin1) ?? ""
    }
}

final class BotHTTPClient: NSObject, URLSessionTaskDelegate {
    private let proxy: ProxyConfig?
    private lazy var session: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 30
        cfg.timeoutIntervalForResource = 60
        cfg.httpCookieAcceptPolicy = .never
        cfg.httpShouldSetCookies = false
        cfg.requestCachePolicy = .reloadIgnoringLocalCacheData

        if let p = proxy {
            var dict: [AnyHashable: Any] = [:]
            if p.scheme.hasPrefix("socks") {
                dict["SOCKSEnable"] = 1
                dict["SOCKSProxy"] = p.host
                dict["SOCKSPort"] = p.port
            } else {
                dict["HTTPEnable"] = 1
                dict["HTTPProxy"] = p.host
                dict["HTTPPort"] = p.port
                dict["HTTPSEnable"] = 1
                dict["HTTPSProxy"] = p.host
                dict["HTTPSPort"] = p.port
            }
            if let u = p.username, let pw = p.password {
                dict["HTTPProxyUsername"] = u
                dict["HTTPProxyPassword"] = pw
                dict["SOCKSUser"] = u
                dict["SOCKSPassword"] = pw
            }
            cfg.connectionProxyDictionary = dict
        }
        return URLSession(configuration: cfg, delegate: self, delegateQueue: nil)
    }()

    init(proxy: ProxyConfig?) {
        self.proxy = proxy
        super.init()
    }

    func invalidate() {
        session.invalidateAndCancel()
    }

    func urlSession(
        _ session: URLSession,
        task: URLSessionTask,
        didReceive challenge: URLAuthenticationChallenge,
        completionHandler: @escaping (URLSession.AuthChallengeDisposition, URLCredential?) -> Void
    ) {
        if challenge.protectionSpace.isProxy(),
           let u = proxy?.username,
           let pw = proxy?.password {
            completionHandler(.useCredential, URLCredential(user: u, password: pw, persistence: .forSession))
            return
        }
        completionHandler(.performDefaultHandling, nil)
    }

    func request(
        method: String,
        urlString: String,
        headers: [String: String] = [:],
        formBody: [String: String]? = nil
    ) async throws -> HTTPResponseData {
        guard let url = URL(string: urlString) else {
            throw NSError(domain: "HTTP", code: -1, userInfo: [NSLocalizedDescriptionKey: "URL tidak valid: \(urlString)"])
        }
        var req = URLRequest(url: url, timeoutInterval: 30)
        req.httpMethod = method
        for (k, v) in headers {
            req.setValue(v, forHTTPHeaderField: k)
        }
        if let form = formBody {
            var comps = URLComponents()
            comps.queryItems = form.map { URLQueryItem(name: $0.key, value: $0.value) }
            let encoded = comps.percentEncodedQuery ?? ""
            req.httpBody = encoded.data(using: .utf8)
            if req.value(forHTTPHeaderField: "Content-Type") == nil && req.value(forHTTPHeaderField: "content-type") == nil {
                req.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
            }
        }
        let (data, resp) = try await session.data(for: req)
        let code = (resp as? HTTPURLResponse)?.statusCode ?? 0
        return HTTPResponseData(statusCode: code, bodyData: data)
    }
}
