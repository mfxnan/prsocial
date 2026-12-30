import Foundation

enum BotEngine {
    static func extractIGTarget(from row: Any) -> (act: String, username: String, url: String) {
        var foundUsers: [String] = []
        var foundUrls: [String] = []
        var foundActs: [String] = []

        func walk(_ node: Any) {
            if let dict = node as? [String: Any] {
                for (k, v) in dict {
                    let kl = k.lowercased()
                    if let vs = v as? String {
                        let s = vs.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !s.isEmpty {
                            if ["target_username", "username", "target", "login", "handle", "screen_name"].contains(kl) {
                                foundUsers.append(s.trimmingCharacters(in: CharacterSet(charactersIn: "@")))
                            } else if ["type", "action", "task_type", "kind"].contains(kl) {
                                foundActs.append(s.lowercased())
                            } else if s.contains("instagram.com/") {
                                foundUrls.append(s)
                            }
                        }
                    }
                    walk(v)
                }
            } else if let arr = node as? [Any] {
                for item in arr { walk(item) }
            }
        }

        walk(row)
        var act = foundActs.first ?? "follow"
        if act.contains("like") { act = "like" }
        else if act.contains("comment") { act = "comment" }
        else if act.contains("follow") || act.contains("sub") { act = "follow" }

        var url = foundUrls.first ?? ""
        var username = foundUsers.first ?? ""
        if !url.isEmpty && username.isEmpty,
           let re = try? NSRegularExpression(pattern: #"instagram\.com/([A-Za-z0-9._]+)"#),
           let m = re.firstMatch(in: url, range: NSRange(url.startIndex..., in: url)),
           let r = Range(m.range(at: 1), in: url) {
            let candidate = String(url[r])
            if !["p", "reel", "reels", "tv", "explore", "stories"].contains(candidate.lowercased()) {
                username = candidate
            }
        }
        if !username.isEmpty && url.isEmpty {
            url = "\(IGClient.igWWW)/\(username)/"
        }
        return (act, username, url)
    }

    static func extractCommentText(row: Any, startData: Any?) -> String {
        var found = ""
        func walk(_ node: Any?) {
            guard found.isEmpty, let node = node else { return }
            if let dict = node as? [String: Any] {
                for (k, v) in dict {
                    if let s = v as? String {
                        let st = s.trimmingCharacters(in: .whitespacesAndNewlines)
                        if !st.isEmpty && ["comment_text", "comment", "comment_body", "text"].contains(k.lowercased()) {
                            found = st
                            return
                        }
                    }
                    walk(v)
                }
            } else if let arr = node as? [Any] {
                for item in arr { walk(item) }
            }
        }
        walk(startData)
        if found.isEmpty { walk(row) }
        return found
    }

    static func classifyStartFailure(statusCode: Int, text: String) -> (kind: String, reason: String) {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var reason = ""

        func findReason(_ node: Any) -> String {
            if let dict = node as? [String: Any] {
                for k in ["message", "error", "detail", "reason"] {
                    if let v = dict[k] as? String, !v.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        return v.trimmingCharacters(in: .whitespacesAndNewlines)
                    }
                }
                for v in dict.values {
                    let got = findReason(v)
                    if !got.isEmpty { return got }
                }
            } else if let arr = node as? [Any] {
                for item in arr {
                    let got = findReason(item)
                    if !got.isEmpty { return got }
                }
            }
            return ""
        }

        if let data = raw.data(using: .utf8),
           let json = try? JSONSerialization.jsonObject(with: data) {
            reason = findReason(json)
        }
        if reason.isEmpty {
            reason = raw.replacingOccurrences(of: #"<[^>]+>"#, with: " ", options: .regularExpression)
                .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
                .trimmingCharacters(in: .whitespacesAndNewlines)
        }

        let low = (reason.isEmpty ? raw : reason).lowercased()
        if low.contains("please wait") || (low.contains("wait") && low.contains("before")) {
            return ("wait", reason.isEmpty ? "please wait" : reason)
        }
        if low.contains("being checked") || low.contains("try again in a few minutes") {
            return ("wait", reason.isEmpty ? "being checked" : reason)
        }
        if statusCode == 404 || low.contains("not found") || low.contains("inactive") {
            return ("places", reason.isEmpty ? "task tidak ditemukan" : reason)
        }
        if statusCode == 429 {
            return ("limit", reason.isEmpty ? "rate limit (HTTP 429)" : reason)
        }
        if ["places are taken", "places taken", "no places", "all places", "fully booked", "tempat penuh"].contains(where: { low.contains($0) }) {
            return ("places", reason.isEmpty ? "tanpa keterangan" : reason)
        }
        if ["already", "sudah dikerjakan"].contains(where: { low.contains($0) }) {
            return ("already", reason.isEmpty ? "tanpa keterangan" : reason)
        }
        if ["limit reached", "limit pr.social", "rate limit", "too many", "slow down"].contains(where: { low.contains($0) }) {
            return ("limit", reason.isEmpty ? "tanpa keterangan" : reason)
        }
        if ["akun dibatasi", "not allowed", "banned", "blocked", "suspended", "restriction", "restricted"].contains(where: { low.contains($0) }) {
            return ("restricted", reason.isEmpty ? "tanpa keterangan" : reason)
        }
        if statusCode == 401 || statusCode == 403 || ["unauthorized", "invalid token", "login required", "session expired", "sesi tidak valid"].contains(where: { low.contains($0) }) {
            return ("auth", reason.isEmpty ? "tanpa keterangan" : reason)
        }
        return ("fail", reason.isEmpty ? "tanpa keterangan" : reason)
    }

    static func run(bot: BotProfile, isCancelled: @escaping () -> Bool, logFn: @escaping (String) -> Void) async {
        let pr = CookieProxyParser.parseCookies(bot.prCookie)
        let ig = CookieProxyParser.parseCookies(bot.igCookie)

        guard let token = pr["token"], !token.isEmpty,
              let door = pr["door"], !door.isEmpty else {
            logFn("[fail] cookie platform belum lengkap (butuh token + door)")
            return
        }
        guard let sessionId = ig["sessionid"], !sessionId.isEmpty,
              let dsUserId = ig["ds_user_id"], !dsUserId.isEmpty else {
            logFn("[fail] cookie Instagram belum lengkap (butuh sessionid + ds_user_id)")
            return
        }

        let proxyCfg: ProxyConfig?
        do {
            proxyCfg = try CookieProxyParser.parseProxy(bot.proxy)
        } catch {
            logFn("[fail] proxy tidak valid: \(error.localizedDescription)")
            return
        }

        let http = BotHTTPClient(proxy: proxyCfg)
        defer { http.invalidate() }

        if let p = proxyCfg {
            logFn("[info] proxy: \(p.masked)")
        } else {
            logFn("[info] proxy: tanpa proxy (langsung)")
        }

        let api = PRSocialAPI(token: token, door: door, http: http)
        let client = IGClient(cookies: ig, http: http, logFn: logFn)
        let label = "bot\(bot.id)"

        let verified = await client.verifySession()
        if !verified {
            logFn("[info] [\(label)] IG di-skip (verify=False)")
            logFn("[done] nggak ada akun IG valid — berhenti")
            return
        }
        logFn("[info] [\(label)] IG siap (verify=True) proxy=\(proxyCfg?.masked ?? "langsung")")

        var processed = Set<String>()
        var consecutiveSkips = 0
        var doneCount = 0
        var restUntil: TimeInterval = 0
        var idleUntil: TimeInterval = 0
        var nextStartNotBefore: TimeInterval = 0
        let postTaskDelay: TimeInterval = 5.0

        var likeOnly = (bot.taskMode == .like)
        let followOnly = (bot.taskMode == .follow)

        func sleepInterruptible(_ seconds: TimeInterval) async {
            let end = Date().timeIntervalSince1970 + max(0, seconds)
            while !isCancelled() {
                let rem = end - Date().timeIntervalSince1970
                if rem <= 0 { break }
                try? await Task.sleep(nanoseconds: UInt64(min(0.5, rem) * 1_000_000_000))
            }
        }

        while !isCancelled() {
            if bot.dailyTarget > 0 && doneCount >= bot.dailyTarget {
                logFn("[done] target harian \(bot.dailyTarget) tercapai — berhenti")
                break
            }

            let now = Date().timeIntervalSince1970
            if now < restUntil {
                await sleepInterruptible(min(5.0, restUntil - now))
                continue
            }
            if now < idleUntil {
                await sleepInterruptible(min(5.0, idleUntil - now))
                continue
            }

            let tasks = await api.fetchAllTasks(platform: "instagram", maxPages: 10)
            let fresh = tasks.filter { row in
                let tid = "\(row["id"] ?? "")"
                return !tid.isEmpty && !processed.contains(tid)
            }
            logFn("[fetch] \(tasks.count) task · \(fresh.count) baru")

            if likeOnly && !fresh.contains(where: { extractIGTarget(from: $0).act == "like" }) {
                logFn("[idle] menunggu tugas like — tunggu 60s")
                idleUntil = Date().timeIntervalSince1970 + 60
                continue
            }
            if fresh.isEmpty {
                logFn("[idle] stok kosong — tunggu 15s")
                idleUntil = Date().timeIntervalSince1970 + 15
                continue
            }

            var stopAll = false
            for row in fresh {
                if isCancelled() || stopAll { break }
                if bot.dailyTarget > 0 && doneCount >= bot.dailyTarget { break }

                let tid = "\(row["id"] ?? "")"
                var (act, username, url) = extractIGTarget(from: row)
                let reward = "\(row["reward"] ?? "-")"

                if let rowData = try? JSONSerialization.data(withJSONObject: row),
                   let rowText = String(data: rowData, encoding: .utf8)?.lowercased() {
                    let ssKeys = ["screenshot", "screen shot", "tangkapan layar", "bukti foto", "upload foto", "upload photo", "photo proof", "proof photo", "ss bukti"]
                    if ssKeys.contains(where: { rowText.contains($0) }) {
                        logFn("[skip] #\(tid) butuh tangkapan layar — dilewati")
                        processed.insert(tid)
                        continue
                    }
                }

                if likeOnly && act == "follow" {
                    processed.insert(tid)
                    continue
                }
                if followOnly && act != "follow" {
                    processed.insert(tid)
                    continue
                }

                let remDelay = nextStartNotBefore - Date().timeIntervalSince1970
                if remDelay > 0 {
                    logFn("[cooldown] jeda antar-task \(Int(remDelay.rounded()))s")
                    await sleepInterruptible(remDelay)
                    if isCancelled() { break }
                }

                if restUntil > 0 && Date().timeIntervalSince1970 < restUntil {
                    let waitS = restUntil - Date().timeIntervalSince1970
                    logFn("[cooldown] \(Int(waitS.rounded()))s istirahat berkala \(Int(bot.restMinutes.rounded())) menit")
                    await sleepInterruptible(waitS)
                    if isCancelled() { break }
                    restUntil = 0
                }

                var startResp: HTTPResponseData?
                var startFailedErr = false
                for waitTry in 0..<11 {
                    do {
                        let r = try await api.taskStart(tid: tid)
                        startResp = r
                        if r.statusCode == 200 { break }
                        let (kind, reason) = classifyStartFailure(statusCode: r.statusCode, text: r.text)
                        if kind != "wait" || waitTry >= 10 { break }

                        var waitS: TimeInterval = reason.lowercased().contains("minute") ? 180.0 : 10.0
                        if let re = try? NSRegularExpression(pattern: #"wait\s+(\d+(?:\.\d+)?)\s*s"#, options: .caseInsensitive),
                           let m = re.firstMatch(in: reason, range: NSRange(reason.startIndex..., in: reason)),
                           let range = Range(m.range(at: 1), in: reason),
                           let parsed = Double(reason[range]) {
                            waitS = parsed
                        }
                        waitS = min(max(waitS, 1.0), 300.0) + 1.0
                        logFn("[cooldown] \(Int(waitS.rounded()))s server #\(tid): \(reason) — lalu coba lagi")
                        await sleepInterruptible(waitS)
                        if isCancelled() { break }
                    } catch {
                        logFn("[fail] #\(tid) HTTP ?: \(error.localizedDescription)")
                        processed.insert(tid)
                        startFailedErr = true
                        break
                    }
                }
                if startFailedErr || isCancelled() { continue }
                guard let r = startResp else { continue }

                if r.statusCode != 200 {
                    let (kind, reason) = classifyStartFailure(statusCode: r.statusCode, text: r.text)
                    if kind == "places" {
                        consecutiveSkips += 1
                        logFn("[skip] #\(tid) \(reason) (HTTP \(r.statusCode))")
                        processed.insert(tid)
                        if consecutiveSkips >= 8 {
                            logFn("[fetch] 8 skip beruntun — ambil daftar segar")
                            consecutiveSkips = 0
                            break
                        }
                        continue
                    }
                    if ["already", "limit", "restricted", "auth"].contains(kind) {
                        logFn("[done] \(reason) (HTTP \(r.statusCode)) — berhenti")
                        processed.insert(tid)
                        stopAll = true
                        break
                    }
                    logFn("[fail] #\(tid) HTTP \(r.statusCode): \(reason)")
                    processed.insert(tid)
                    continue
                }

                consecutiveSkips = 0
                let startData = (try? JSONSerialization.jsonObject(with: r.bodyData))
                if username.isEmpty && url.isEmpty {
                    (act, username, url) = extractIGTarget(from: startData ?? row)
                }
                logFn("[task] #\(tid) \(act) @\(username) reward=\(reward) url=\(url)")

                let delay: Double
                if bot.taskDelay > 0 {
                    delay = Double.random(in: (bot.taskDelay * 0.85)...(bot.taskDelay * 1.15))
                } else {
                    delay = Double.random(in: 12.0...18.0)
                }
                logFn("[cooldown] \(Int(delay.rounded()))s jeda aman sebelum \(act)")
                await sleepInterruptible(delay)
                if isCancelled() { break }

                var ok = false
                var msg = ""
                if act == "follow" {
                    (ok, msg) = await client.follow(username: username)
                } else if act == "like" {
                    (ok, msg) = await client.like(url: url)
                } else if act == "comment" {
                    let ctext = extractCommentText(row: row, startData: startData)
                    if ctext.isEmpty {
                        (ok, msg) = (false, "comment_text kosong")
                    } else {
                        (ok, msg) = await client.comment(url: url, text: ctext)
                    }
                } else {
                    (ok, msg) = (false, "act tidak dikenal: \(act)")
                }

                if msg == "FeedbackRequired" {
                    logFn("[feedback] #\(tid) [\(label)] \(act) feedback — cancel")
                    _ = try? await api.taskCancel(tid: tid)
                    processed.insert(tid)
                    if act == "follow" && !likeOnly {
                        likeOnly = true
                        logFn("[info] feedback follow — pindah ke tugas like saja, follow dilewati")
                        continue
                    }
                    logFn("[done] feedback IG — sesi berhenti demi keamanan akun")
                    stopAll = true
                    break
                }

                if !ok && msg.lowercased().contains("expired") {
                    logFn("[done] \(msg) — sesi berhenti, login ulang dulu")
                    _ = try? await api.taskCancel(tid: tid)
                    stopAll = true
                    break
                }

                if !ok {
                    logFn("[fail] #\(tid) [\(label)] \(act) \(msg)")
                    _ = try? await api.taskCancel(tid: tid)
                    processed.insert(tid)
                    continue
                }

                logFn("[task] #\(tid) [\(label)] \(msg)")

                // Poll task_check
                let deadline = Date().timeIntervalSince1970 + 180.0
                var finalResult = ""
                var firstCheck = true
                while Date().timeIntervalSince1970 < deadline && !isCancelled() {
                    if firstCheck {
                        firstCheck = false
                    } else {
                        await sleepInterruptible(5.0)
                        if isCancelled() { break }
                    }
                    var data: [String: Any] = [:]
                    if let rc = try? await api.taskCheck(tid: tid),
                       rc.statusCode == 200,
                       let obj = try? JSONSerialization.jsonObject(with: rc.bodyData) as? [String: Any] {
                        data = obj
                    }
                    let eligible = (data["eligible"] as? Bool) ?? false
                    let status = "\(data["status"] ?? data["state"] ?? "?")".lowercased()
                    logFn("[check] eligible=\(eligible) status=\(status)")
                    if eligible || ["success", "completed", "done", "approved", "verified"].contains(status) {
                        finalResult = "ok"
                        break
                    }
                    if ["failed", "rejected", "cancelled", "unverified"].contains(status) {
                        finalResult = "fail"
                        break
                    }
                }

                if finalResult == "ok" {
                    doneCount += 1
                    nextStartNotBefore = Date().timeIntervalSince1970 + postTaskDelay
                    logFn("[done] #\(tid) selesai (\(doneCount) task)")
                    if bot.restEvery > 0 && doneCount % bot.restEvery == 0 {
                        logFn("[rest] istirahat \(Int(bot.restMinutes.rounded()))m setelah \(doneCount) task")
                        restUntil = Date().timeIntervalSince1970 + bot.restMinutes * 60.0
                    }
                } else {
                    logFn("[fail] #\(tid) check tidak eligible — task sudah dicoba — tunggu 10s")
                    idleUntil = Date().timeIntervalSince1970 + 10.0
                }
                processed.insert(tid)
            }

            if stopAll { break }
        }

        logFn("[done] berhenti (selesai \(doneCount) task)")
    }
}
