import Foundation

enum TaskMode: String, Codable, CaseIterable, Identifiable {
    case both = "both"
    case follow = "follow"
    case like = "like"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .both: return "Follow + Like"
        case .follow: return "Follow saja"
        case .like: return "Like saja"
        }
    }
}

struct BotProfile: Codable, Identifiable, Equatable {
    var id: String
    var name: String
    var prCookie: String
    var igCookie: String
    var proxy: String
    var dailyTarget: Int
    var taskDelay: Double
    var restEvery: Int
    var restMinutes: Double
    var taskMode: TaskMode

    static func makeNew(name: String) -> BotProfile {
        let shortId = String(Int(Date().timeIntervalSince1970 * 1000) % 100_000_000)
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        return BotProfile(
            id: shortId,
            name: trimmed.isEmpty ? "Bot \(shortId)" : trimmed,
            prCookie: "",
            igCookie: "",
            proxy: "",
            dailyTarget: 0,
            taskDelay: 0,
            restEvery: 5,
            restMinutes: 10,
            taskMode: .both
        )
    }
}

struct BotStats: Equatable {
    var done: Int = 0
    var feedback: Int = 0
    var failed: Int = 0
    var skipped: Int = 0
}

enum BotRunState: Equatable {
    case stopped
    case preparing
    case queued
    case running
    case stopping

    var label: String {
        switch self {
        case .stopped: return "berhenti"
        case .preparing: return "menyiapkan…"
        case .queued: return "antre (maks 3 bot)"
        case .running: return "berjalan"
        case .stopping: return "menghentikan…"
        }
    }

    var isActive: Bool {
        switch self {
        case .preparing, .queued, .running, .stopping:
            return true
        case .stopped:
            return false
        }
    }
}

struct ProxyConfig {
    let scheme: String
    let host: String
    let port: Int
    let username: String?
    let password: String?

    var masked: String {
        "\(scheme)://\(host):\(port)"
    }
}

enum CookieProxyParser {
    static func parseCookies(_ raw: String) -> [String: String] {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return [:] }

        if (trimmed.hasPrefix("{") || trimmed.hasPrefix("[")),
           let data = trimmed.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) {
            return cookiesFromJSON(json)
        }

        var out: [String: String] = [:]
        let parts = trimmed.components(separatedBy: CharacterSet(charactersIn: ";\n"))
        for part in parts {
            let p = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let eq = p.firstIndex(of: "=") else { continue }
            let k = String(p[..<eq]).trimmingCharacters(in: .whitespaces)
            let v = String(p[p.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            if !k.isEmpty {
                out[k] = v
            }
        }
        return out
    }

    private static func cookiesFromJSON(_ any: Any) -> [String: String] {
        var out: [String: String] = [:]
        if let dict = any as? [String: Any] {
            if let inner = dict["cookies"] {
                return cookiesFromJSON(inner)
            }
            for (k, v) in dict {
                if let s = v as? String {
                    out[k] = s
                } else if let n = v as? NSNumber {
                    out[k] = n.stringValue
                }
            }
            return out
        }
        if let arr = any as? [[String: Any]] {
            for item in arr {
                if let name = item["name"] as? String, !name.isEmpty {
                    let val = (item["value"] as? String) ?? ""
                    out[name] = val
                }
            }
        }
        return out
    }

    static func parseProxy(_ raw: String) throws -> ProxyConfig? {
        let line = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty else { return nil }

        var scheme = "http"
        var rest = line
        if let range = line.range(of: "://") {
            scheme = String(line[..<range.lowerBound]).lowercased()
            rest = String(line[range.upperBound...])
        }
        guard ["http", "https", "socks5", "socks5h", "socks4"].contains(scheme) else {
            throw NSError(domain: "Proxy", code: 1, userInfo: [
                NSLocalizedDescriptionKey: "skema proxy harus http/https/socks5/socks5h/socks4"
            ])
        }

        // user:pass@host:port
        if rest.contains("@"),
           let atIdx = rest.lastIndex(of: "@") {
            let auth = String(rest[..<atIdx])
            let hp = String(rest[rest.index(after: atIdx)...])
            let hpParts = hp.split(separator: ":", maxSplits: 1).map(String.init)
            guard hpParts.count == 2, let port = Int(hpParts[1]), !hpParts[0].isEmpty else {
                throw NSError(domain: "Proxy", code: 2, userInfo: [
                    NSLocalizedDescriptionKey: "proxy harus format skema://[user:pass@]host:port"
                ])
            }
            let authParts = auth.split(separator: ":", maxSplits: 1).map(String.init)
            let user = authParts.first
            let pass = authParts.count > 1 ? authParts[1] : nil
            return ProxyConfig(scheme: scheme, host: hpParts[0], port: port, username: user, password: pass)
        }

        let parts = rest.split(separator: ":").map(String.init)
        if parts.count == 2, let port = Int(parts[1]), !parts[0].isEmpty {
            return ProxyConfig(scheme: scheme, host: parts[0], port: port, username: nil, password: nil)
        }
        if parts.count >= 4, let port = Int(parts[1]), !parts[0].isEmpty, !parts[2].isEmpty {
            let pass = parts.dropFirst(3).joined(separator: ":")
            return ProxyConfig(scheme: scheme, host: parts[0], port: port, username: parts[2], password: pass)
        }
        throw NSError(domain: "Proxy", code: 3, userInfo: [
            NSLocalizedDescriptionKey: "format proxy tidak dikenal"
        ])
    }
}
