import Foundation

final class IGClient {
    static let igWWW = "https://www.instagram.com"
    static let defaultDocIdFollow = "26508036048874888"

    private static var docIdCache: [String: String] = [:]
    private static var bundleCache: [String] = []
    private static let cacheLock = NSLock()

    private let http: BotHTTPClient
    private let logFn: (String) -> Void
    private let rawCookie: String
    private var csrf: String
    private var uidSelf: String
    private var igAppId = "1217981644879628"
    private var asbdId = "359341"
    private var wwwClaim = ""
    private var dpr = "2.3687500953674316"
    private var gqlReqSeq = 0

    private let mobileUA: String
    private let secChUA: String
    private let secChUAFull: String
    private let secChUAModel: String
    private let secChUAPlatformVer: String

    init(cookies: [String: String], http: BotHTTPClient, logFn: @escaping (String) -> Void) {
        self.http = http
        self.logFn = logFn
        self.rawCookie = cookies.map { "\($0.key)=\($0.value)" }.joined(separator: "; ")
        self.csrf = cookies["csrftoken"] ?? ""
        self.uidSelf = cookies["ds_user_id"] ?? ""

        let identities: [(String, String, String, String)] = [
            ("Mozilla/5.0 (Linux; Android 13; SM-G991B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/131.0.0.0 Mobile Safari/537.36", "SM-G991B", "131", "13.0.0"),
            ("Mozilla/5.0 (Linux; Android 12; Redmi Note 10) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/133.0.0.0 Mobile Safari/537.36", "Redmi Note 10", "133", "12.0.0"),
            ("Mozilla/5.0 (Linux; Android 15; SM-S918B) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/139.0.0.0 Mobile Safari/537.36", "SM-S918B", "139", "15.0.0"),
            ("Mozilla/5.0 (Linux; Android 11; SM-G973F) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/137.0.0.0 Mobile Safari/537.36", "SM-G973F", "137", "11.0.0"),
            ("Mozilla/5.0 (Linux; Android 14; Pixel 6) AppleWebKit/537.36 (KHTML, like Gecko) Chrome/135.0.0.0 Mobile Safari/537.36", "Pixel 6", "135", "14.0.0")
        ]
        let pick = identities.randomElement()!
        self.mobileUA = pick.0
        self.secChUAModel = "\"\(pick.1)\""
        self.secChUA = "\"Chromium\";v=\"\(pick.2)\", \"Google Chrome\";v=\"\(pick.2)\", \"Not_A Brand\";v=\"24\""
        self.secChUAFull = "\"Chromium\";v=\"\(pick.2).0.0.0\", \"Google Chrome\";v=\"\(pick.2).0.0.0\", \"Not_A Brand\";v=\"24.0.0.0\""
        self.secChUAPlatformVer = "\"\(pick.3)\""
    }

    private func mobileHTMLHeaders() -> [String: String] {
        [
            "sec-ch-ua": secChUA,
            "sec-ch-ua-mobile": "?1",
            "sec-ch-ua-platform": "\"Android\"",
            "sec-ch-ua-platform-version": secChUAPlatformVer,
            "sec-ch-ua-model": secChUAModel,
            "sec-ch-ua-full-version-list": secChUAFull,
            "sec-ch-prefers-color-scheme": "dark",
            "upgrade-insecure-requests": "1",
            "user-agent": mobileUA,
            "accept": "text/html,application/xhtml+xml,application/xml;q=0.9,image/avif,image/webp,image/apng,*/*;q=0.8",
            "sec-fetch-site": "same-origin",
            "sec-fetch-mode": "navigate",
            "sec-fetch-user": "?1",
            "sec-fetch-dest": "document",
            "accept-language": "id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7",
            "cookie": rawCookie,
            "dpr": dpr
        ]
    }

    private func mobileAPIHeaders(referer: String = "", csrfTok: String = "", lsdTok: String = "", friendlyName: String = "") -> [String: String] {
        var h: [String: String] = [
            "sec-ch-ua-full-version-list": secChUAFull,
            "sec-ch-ua-platform": "\"Android\"",
            "x-csrftoken": csrfTok.isEmpty ? csrf : csrfTok,
            "sec-ch-ua": secChUA,
            "x-ig-max-touch-points": "5",
            "sec-ch-ua-mobile": "?1",
            "x-ig-app-id": igAppId,
            "sec-ch-ua-model": secChUAModel,
            "x-asbd-id": asbdId,
            "sec-ch-prefers-color-scheme": "dark",
            "user-agent": mobileUA,
            "content-type": "application/x-www-form-urlencoded",
            "sec-ch-ua-platform-version": secChUAPlatformVer,
            "accept": "*/*",
            "origin": Self.igWWW,
            "sec-fetch-site": "same-origin",
            "sec-fetch-mode": "cors",
            "sec-fetch-dest": "empty",
            "accept-language": "id-ID,id;q=0.9,en-US;q=0.8,en;q=0.7",
            "cookie": rawCookie
        ]
        if !referer.isEmpty { h["referer"] = referer }
        if !lsdTok.isEmpty { h["x-fb-lsd"] = lsdTok }
        if !wwwClaim.isEmpty { h["x-ig-www-claim"] = wwwClaim }
        if !friendlyName.isEmpty { h["x-fb-friendly-name"] = friendlyName }
        return h
    }

    private func restHeaders(referer: String, tok: [String: String]) -> [String: String] {
        [
            "User-Agent": "Instagram 361.0.0.46.88 Android (33/13; 420dpi; 1080x2400; samsung; SM-G991B; o1s; exynos2100; id_ID; 673256705)",
            "X-Instagram-AJAX": "1",
            "X-CSRFToken": (tok["csrf"]?.isEmpty == false) ? tok["csrf"]! : csrf,
            "X-IG-App-ID": igAppId,
            "X-ASBD-ID": asbdId,
            "X-FB-LSD": tok["lsd"] ?? "",
            "Content-Type": "application/x-www-form-urlencoded",
            "Referer": referer,
            "Origin": Self.igWWW,
            "cookie": rawCookie
        ]
    }

    private func rx(_ pattern: String, _ text: String) -> String {
        guard let re = try? NSRegularExpression(pattern: pattern),
              let m = re.firstMatch(in: text, range: NSRange(text.startIndex..., in: text)),
              m.numberOfRanges > 1,
              let r = Range(m.range(at: 1), in: text) else {
            return ""
        }
        return String(text[r])
    }

    private func extractPageTokens(_ html: String) -> [String: String] {
        var tok: [String: String] = [:]
        let av = rx(#""actorID":"(\d+)""#, html)
        tok["av"] = av.isEmpty ? (uidSelf.isEmpty ? "0" : uidSelf) : av
        tok["__hs"] = rx(#""haste_session":"([^"]+)""#, html)
        let ccg = rx(#""connectionClass":"([^"]+)""#, html)
        tok["__ccg"] = ccg.isEmpty ? "EXCELLENT" : ccg
        tok["__rev"] = rx(#""(?:rev|client_revision)":(\d+)"#, html)
        tok["__hsi"] = rx(#""hsi":"(\d+)""#, html)
        let comet = rx(#"__comet_req=(\d+)"#, html)
        tok["__comet_req"] = comet.isEmpty ? "7" : comet

        var dtsg = rx(#""DTSGInitData",\[\],\{"token":"([^"]+)""#, html)
        if dtsg.isEmpty { dtsg = rx(#""DTSGInitialData"[^}]*?"token":"([^"]+)""#, html) }
        if dtsg.isEmpty { dtsg = rx(#"name="fb_dtsg"\s+value="([^"]+)""#, html) }
        tok["fb_dtsg"] = dtsg

        var jaz = rx(#"jazoest=(\d+)"#, html)
        if jaz.isEmpty { jaz = rx(#"name="jazoest"\s+value="(\d+)""#, html) }
        tok["jazoest"] = jaz

        var lsd = rx(#""LSD",\[\],\{"token":"([^"]+)""#, html)
        if lsd.isEmpty { lsd = rx(#""LSD"[^}]*?"token":"([^"]+)""#, html) }
        if lsd.isEmpty { lsd = rx(#"name="lsd"\s+value="([^"]+)""#, html) }
        tok["lsd"] = lsd

        tok["__spin_r"] = rx(#""__spin_r":(\d+)"#, html)
        let spinB = rx(#""__spin_b":"([^"]+)""#, html)
        tok["__spin_b"] = spinB.isEmpty ? "trunk" : spinB
        tok["__spin_t"] = rx(#""__spin_t":(\d+)"#, html)

        let d = rx(#""dpr"\s*:\s*([0-9.]+)"#, html)
        if !d.isEmpty { dpr = d }
        tok["dpr"] = dpr.isEmpty ? "3" : dpr

        let c = rx(#""csrf_token":"([^"]+)""#, html)
        if !c.isEmpty { csrf = c }
        tok["csrf"] = csrf

        let appId = rx(#""(?:X-IG-App-ID|appId|igAppId)"\s*:\s*"(\d{10,20})""#, html)
        if !appId.isEmpty { igAppId = appId }
        let asbd = rx(#""(?:X-ASBD-ID|asbd_id|asbdId)"\s*:\s*"(\d{4,10})""#, html)
        if !asbd.isEmpty { asbdId = asbd }
        let claim = rx(#""(?:x-ig-www-claim|claim)"\s*:\s*"(hmac\.[^"]+)""#, html)
        if !claim.isEmpty { wwwClaim = claim }

        if let a = tok["av"], !a.isEmpty, a != "0" {
            uidSelf = a
        }
        return tok.filter { !$0.value.isEmpty }
    }

    private func buildGQLPayload(tok: [String: String], crn: String, friendlyName: String, variables: [String: Any], docId: String) -> [String: String] {
        gqlReqSeq += 1
        let reqB36 = String(gqlReqSeq, radix: 36)
        let varsData = (try? JSONSerialization.data(withJSONObject: variables)) ?? Data()
        let varsStr = String(data: varsData, encoding: .utf8) ?? "{}"

        let raw: [String: String] = [
            "av": tok["av"] ?? (uidSelf.isEmpty ? "0" : uidSelf),
            "__d": "www",
            "__user": "0",
            "__a": "1",
            "__req": reqB36.isEmpty ? "1" : reqB36,
            "__hs": tok["__hs"] ?? "",
            "dpr": tok["dpr"] ?? "3",
            "__ccg": tok["__ccg"] ?? "EXCELLENT",
            "__rev": tok["__rev"] ?? "",
            "__comet_req": tok["__comet_req"] ?? "7",
            "fb_dtsg": tok["fb_dtsg"] ?? "",
            "jazoest": tok["jazoest"] ?? "",
            "lsd": tok["lsd"] ?? "",
            "__spin_r": tok["__spin_r"] ?? "",
            "__spin_b": tok["__spin_b"] ?? "trunk",
            "__spin_t": tok["__spin_t"] ?? "",
            "__crn": crn,
            "fb_api_caller_class": "RelayModern",
            "fb_api_req_friendly_name": friendlyName,
            "variables": varsStr,
            "server_timestamps": "true",
            "doc_id": docId
        ]
        return raw.filter { !$0.value.isEmpty }
    }

    private func stripForPrefix(_ text: String) -> String {
        text.hasPrefix("for (;;);") ? String(text.dropFirst("for (;;);".count)) : text
    }

    private func isFeedbackText(_ text: String) -> Bool {
        let low = text.lowercased()
        return ["feedback_required", "\"spam\":true", "try again later", "we limit how often", "action_blocked", "action blocked"]
            .contains { low.contains($0) }
    }

    private func fetchJSBundles() async -> [String] {
        Self.cacheLock.lock()
        let existing = Self.bundleCache
        Self.cacheLock.unlock()
        if !existing.isEmpty { return existing }

        do {
            let r = try await http.request(method: "GET", urlString: Self.igWWW + "/instagram/", headers: mobileHTMLHeaders())
            let pattern = #"https://static\.cdninstagram\.com/rsrc\.php/[^"'\s\\]+\.js[^"'\s\\]*"#
            if let re = try? NSRegularExpression(pattern: pattern) {
                let txt = r.text
                let matches = re.matches(in: txt, range: NSRange(txt.startIndex..., in: txt))
                var seen = Set<String>()
                var list: [String] = []
                for m in matches {
                    if let range = Range(m.range, in: txt) {
                        let u = String(txt[range])
                        if seen.insert(u).inserted { list.append(u) }
                    }
                }
                Self.cacheLock.lock()
                Self.bundleCache = list
                Self.cacheLock.unlock()
                logFn("[info] js bundles: \(list.count)")
                return list
            }
        } catch {
            logFn("[info] js bundle err: \(error.localizedDescription)")
        }
        return []
    }

    private func resolveDocId(friendlyName: String, fallback: String = "") async -> String {
        Self.cacheLock.lock()
        if let cached = Self.docIdCache[friendlyName] {
            Self.cacheLock.unlock()
            return cached
        }
        Self.cacheLock.unlock()

        let escaped = NSRegularExpression.escapedPattern(for: friendlyName)
        let pattern = #"__d\(""# + escaped + #"_instagramRelayOperation",\[\],\(function\([^)]*\)\{\w+\.exports="(\d+)"\}\)"#
        let bundles = await fetchJSBundles()
        for url in bundles {
            do {
                let r = try await http.request(method: "GET", urlString: url)
                if r.statusCode != 200 { continue }
                let doc = rx(pattern, r.text)
                if !doc.isEmpty {
                    Self.cacheLock.lock()
                    Self.docIdCache[friendlyName] = doc
                    Self.cacheLock.unlock()
                    logFn("[info] doc_id \(friendlyName) -> \(doc)")
                    return doc
                }
            } catch {
                continue
            }
        }
        if !fallback.isEmpty {
            Self.cacheLock.lock()
            Self.docIdCache[friendlyName] = fallback
            Self.cacheLock.unlock()
            logFn("[info] doc_id \(friendlyName) -> fallback \(fallback)")
            return fallback
        }
        return ""
    }

    func verifySession() async -> Bool {
        do {
            let r = try await http.request(method: "GET", urlString: Self.igWWW + "/", headers: mobileHTMLHeaders())
            if r.statusCode != 200 { return false }
            let html = r.text
            if html.contains("not-logged-in") { return false }
            let actor = rx(#""actorID":"(\d+)""#, html)
            let tok = extractPageTokens(html)
            return !actor.isEmpty && !(tok["csrf"] ?? "").isEmpty
        } catch {
            return false
        }
    }

    func follow(username rawUser: String) async -> (Bool, String) {
        let username = rawUser.trimmingCharacters(in: .whitespacesAndNewlines)
            .trimmingCharacters(in: CharacterSet(charactersIn: "@/"))
        guard !username.isEmpty else { return (false, "Username target kosong") }

        let profURL = "\(Self.igWWW)/\(username)/"
        logFn("[info] profile @\(username)")
        guard let profResp = try? await http.request(method: "GET", urlString: profURL, headers: mobileHTMLHeaders()),
              profResp.statusCode == 200 else {
            return (false, "Gagal ambil profil @\(username)")
        }

        let rawHtml = profResp.text
        var tok = extractPageTokens(rawHtml)
        let html = rawHtml.replacingOccurrences(of: "\\\"", with: "\"")

        var targetId = rx(#""target_id":"(\d+)""#, html)
        if targetId.isEmpty { targetId = rx(#""profilePage_(\d+)""#, html) }
        if targetId.isEmpty { targetId = rx(#""userID":"(\d+)""#, html) }
        if targetId.isEmpty { targetId = rx(#""user_id":"(\d+)""#, html) }
        if targetId.isEmpty { targetId = rx(#""pk":"?(\d{5,})"#, html) }
        if targetId.isEmpty { targetId = rx(#""fbid":"?(\d{5,})"#, html) }
        if targetId.isEmpty { targetId = rx(#""owner":\{"id":"(\d+)""#, html) }
        if targetId.isEmpty {
            let esc = NSRegularExpression.escapedPattern(for: username)
            targetId = rx(#""id":"(\d{5,})","username":""# + esc + #"""#, html)
        }

        if (tok["fb_dtsg"] ?? "").isEmpty {
            if let homeResp = try? await http.request(method: "GET", urlString: Self.igWWW + "/", headers: mobileHTMLHeaders()) {
                let homeTok = extractPageTokens(homeResp.text.replacingOccurrences(of: "\\\"", with: "\""))
                for (k, v) in homeTok where tok[k] == nil {
                    tok[k] = v
                }
            }
        }

        if targetId.isEmpty || (tok["fb_dtsg"] ?? "").isEmpty {
            if html.contains("not-logged-in") { return (false, "Cookie IG expired") }
            if html.contains("checkpoint") || html.contains("challenge") {
                return (false, "Akun IG kena checkpoint/challenge")
            }
            return (false, "Gagal ekstrak token profil @\(username)")
        }

        try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 1.0...3.0) * 1_000_000_000))
        let friendly = "usePolarisFollowMutation"
        let docId = await resolveDocId(friendlyName: friendly, fallback: Self.defaultDocIdFollow)
        guard !docId.isEmpty else { return (false, "doc_id follow nggak dapat") }

        let variables: [String: Any] = [
            "target_user_id": targetId,
            "container_module": "profile",
            "nav_chain": "PolarisProfilePostsTabRoot:profilePage:1:via_cold_start"
        ]
        let payload = buildGQLPayload(tok: tok, crn: "comet.igweb.PolarisProfilePostsTabRoute", friendlyName: friendly, variables: variables, docId: docId)
        let headers = mobileAPIHeaders(referer: profURL, csrfTok: tok["csrf"] ?? "", lsdTok: tok["lsd"] ?? "", friendlyName: friendly)

        do {
            let r = try await http.request(method: "POST", urlString: Self.igWWW + "/api/graphql", headers: headers, formBody: payload)
            let text = stripForPrefix(r.text)
            if isFeedbackText(text) { return (false, "FeedbackRequired") }
            if r.statusCode == 429 { return (false, "IG rate limit follow @\(username)") }
            logFn("[info] follow @\(username): HTTP \(r.statusCode)")
            if text.range(of: #""following"\s*:\s*true"#, options: .regularExpression) != nil {
                return (true, "Follow @\(username) sukses")
            }
            if text.range(of: #""outgoing_request"\s*:\s*true"#, options: .regularExpression) != nil {
                return (true, "Follow @\(username) (requested) sukses")
            }
            if text.lowercased().contains("already") {
                return (true, "Udah follow @\(username)")
            }
            return (false, "Gagal follow @\(username) HTTP \(r.statusCode)")
        } catch {
            return (false, "follow err: \(error.localizedDescription)")
        }
    }

    private func mediaIdAndTokens(_ url: String) async -> (String, [String: String], String) {
        logFn("[info] media \(url)")
        guard let r = try? await http.request(method: "GET", urlString: url, headers: mobileHTMLHeaders()),
              r.statusCode == 200 else {
            return ("", [:], "Gagal ambil media \(url)")
        }
        let rawHtml = r.text
        let tok = extractPageTokens(rawHtml)
        let html = rawHtml.replacingOccurrences(of: "\\\"", with: "\"")
        var mediaId = rx(#""media_id":"(\d+)""#, html)
        if mediaId.isEmpty { mediaId = rx(#""id":"(\d{10,})""#, html) }
        if mediaId.isEmpty { mediaId = rx(#"instagram://media\?id=(\d+)"#, html) }
        if mediaId.isEmpty || (tok["fb_dtsg"] ?? "").isEmpty {
            return ("", tok, "Gagal ekstrak media_id/token \(url)")
        }
        try? await Task.sleep(nanoseconds: UInt64(Double.random(in: 1.0...3.0) * 1_000_000_000))
        return (mediaId, tok, "")
    }

    func like(url: String) async -> (Bool, String) {
        guard !url.isEmpty else { return (false, "URL kosong") }
        let (mediaId, tok, err) = await mediaIdAndTokens(url)
        if !err.isEmpty { return (false, err) }

        do {
            let r = try await http.request(method: "POST", urlString: "\(Self.igWWW)/api/v1/media/\(mediaId)/like/", headers: restHeaders(referer: url, tok: tok))
            let text = r.text
            logFn("[info] like REST HTTP \(r.statusCode): \(String(text.prefix(160)))")
            if isFeedbackText(text) { return (false, "FeedbackRequired") }
            if text.range(of: #""status"\s*:\s*"ok""#, options: .regularExpression) != nil || text.contains("media_like") {
                return (true, "Like REST sukses")
            }
        } catch {
            logFn("[info] like err: \(error.localizedDescription)")
        }

        let candidates = [
            "PolarisAPILikePostMutation",
            "usePolarisLikeMediaMutation",
            "PolarisLikeMediaMutation",
            "usePolarisAPILikePostMutation",
            "PolarisPostLikeMutation"
        ]
        var friendly = ""
        var docId = ""
        for cand in candidates {
            let d = await resolveDocId(friendlyName: cand)
            if !d.isEmpty {
                friendly = cand
                docId = d
                break
            }
        }
        guard !docId.isEmpty else { return (false, "Gagal like") }

        let variables: [String: Any] = ["input": ["media_id": mediaId]]
        let payload = buildGQLPayload(tok: tok, crn: "comet.igweb.PolarisPostPageRoute", friendlyName: friendly, variables: variables, docId: docId)
        let headers = mobileAPIHeaders(referer: url, csrfTok: tok["csrf"] ?? "", lsdTok: tok["lsd"] ?? "", friendlyName: friendly)
        do {
            let r = try await http.request(method: "POST", urlString: Self.igWWW + "/api/graphql", headers: headers, formBody: payload)
            let text = stripForPrefix(r.text)
            if isFeedbackText(text) { return (false, "FeedbackRequired") }
            let low = text.lowercased()
            if low.contains("already") || text.contains("\"has_liked\":true") {
                return (true, "Udah like")
            }
            if text.contains("xdt_like_media") {
                return (true, "Like sukses")
            }
            return (false, "Gagal like")
        } catch {
            return (false, "like err: \(error.localizedDescription)")
        }
    }

    func comment(url: String, text commentText: String) async -> (Bool, String) {
        guard !url.isEmpty, !commentText.isEmpty else { return (false, "URL/teks kosong") }
        let (mediaId, tok, err) = await mediaIdAndTokens(url)
        if !err.isEmpty { return (false, err) }

        for friendly in ["PolarisCommentCreateMutation", "usePolarisCreateCommentMutation", "PolarisCreateCommentMutation"] {
            let docId = await resolveDocId(friendlyName: friendly)
            if docId.isEmpty { continue }
            let variables: [String: Any] = ["input": ["media_id": mediaId, "comment_text": commentText]]
            let payload = buildGQLPayload(tok: tok, crn: "comet.igweb.PolarisPostPageRoute", friendlyName: friendly, variables: variables, docId: docId)
            let headers = mobileAPIHeaders(referer: url, csrfTok: tok["csrf"] ?? "", lsdTok: tok["lsd"] ?? "", friendlyName: friendly)
            if let r = try? await http.request(method: "POST", urlString: Self.igWWW + "/api/graphql", headers: headers, formBody: payload) {
                let body = stripForPrefix(r.text)
                if isFeedbackText(body) { return (false, "FeedbackRequired") }
                if body.contains("\"comment") && body.contains("\"pk\"") {
                    return (true, "Comment sukses")
                }
            }
        }

        if let r = try? await http.request(
            method: "POST",
            urlString: "\(Self.igWWW)/api/v1/web/comments/\(mediaId)/add/",
            headers: restHeaders(referer: url, tok: tok),
            formBody: ["comment_text": commentText]
        ) {
            let body = r.text
            if isFeedbackText(body) { return (false, "FeedbackRequired") }
            if body.range(of: #""status"\s*:\s*"ok""#, options: .regularExpression) != nil {
                return (true, "Comment REST sukses")
            }
        }
        return (false, "Gagal comment")
    }
}
