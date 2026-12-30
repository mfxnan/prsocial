import Foundation
import UIKit

@MainActor
final class BotManager: ObservableObject {
    static let maxConcurrent = 3
    static let appVersion = "1.0"
    private static let botsKey = "misiku_ios_bots_v1"

    @Published var bots: [BotProfile] = []
    @Published var selectedId: String?
    @Published var logs: [String: [String]] = [:]
    @Published var stats: [String: BotStats] = [:]
    @Published var states: [String: BotRunState] = [:]

    private var tasks: [String: Task<Void, Never>] = [:]
    private var cancelledIds = Set<String>()
    private var pendingQueue: [String] = []

    init() {
        loadBots()
        if selectedId == nil {
            selectedId = bots.first?.id
        }
    }

    var selectedBot: BotProfile? {
        guard let id = selectedId else { return bots.first }
        return bots.first(where: { $0.id == id }) ?? bots.first
    }

    var runningCount: Int {
        states.values.filter { $0 == .running || $0 == .preparing }.count
    }

    var totalDoneCount: Int {
        stats.values.reduce(0) { $0 + $1.done }
    }

    func state(for id: String) -> BotRunState {
        states[id] ?? .stopped
    }

    func stats(for id: String) -> BotStats {
        stats[id] ?? BotStats()
    }

    func logText(for id: String) -> String {
        guard let lines = logs[id], !lines.isEmpty else {
            return "(belum ada log untuk bot ini)"
        }
        return lines.joined(separator: "\n")
    }

    func addBot(name: String) {
        let bot = BotProfile.makeNew(name: name)
        bots.append(bot)
        selectedId = bot.id
        saveBots()
    }

    func updateBot(_ updated: BotProfile) {
        guard let idx = bots.firstIndex(where: { $0.id == updated.id }) else { return }
        bots[idx] = updated
        saveBots()
    }

    func deleteBot(_ bot: BotProfile) {
        stopBot(id: bot.id)
        bots.removeAll { $0.id == bot.id }
        logs.removeValue(forKey: bot.id)
        stats.removeValue(forKey: bot.id)
        states.removeValue(forKey: bot.id)
        if selectedId == bot.id {
            selectedId = bots.first?.id
        }
        saveBots()
    }

    func clearLog(for id: String) {
        logs.removeValue(forKey: id)
        stats[id] = BotStats()
    }

    func startBot(_ bot: BotProfile) {
        let id = bot.id
        let current = state(for: id)
        if current.isActive { return }

        cancelledIds.remove(id)
        if runningCount >= Self.maxConcurrent {
            if !pendingQueue.contains(id) {
                pendingQueue.append(id)
            }
            states[id] = .queued
            appendLog(botId: id, line: "[info] antre (maks \(Self.maxConcurrent) bot jalan bersamaan)")
            return
        }

        launchBot(bot)
    }

    func stopBot(id: String) {
        pendingQueue.removeAll { $0 == id }
        if state(for: id) == .queued {
            states[id] = .stopped
            return
        }
        cancelledIds.insert(id)
        states[id] = .stopping
        tasks[id]?.cancel()
    }

    private func launchBot(_ bot: BotProfile) {
        let id = bot.id
        states[id] = .running
        updateIdleTimer()

        let task = Task { [weak self] in
            await BotEngine.run(
                bot: bot,
                isCancelled: { [weak self] in
                    guard let self = self else { return true }
                    return Task.isCancelled || self.cancelledIds.contains(id)
                },
                logFn: { [weak self] line in
                    Task { @MainActor [weak self] in
                        self?.appendLog(botId: id, line: line)
                    }
                }
            )
            await MainActor.run { [weak self] in
                guard let self = self else { return }
                self.tasks.removeValue(forKey: id)
                self.cancelledIds.remove(id)
                self.states[id] = .stopped
                self.startNextPending()
                self.updateIdleTimer()
            }
        }
        tasks[id] = task
    }

    private func startNextPending() {
        while runningCount < Self.maxConcurrent, !pendingQueue.isEmpty {
            let nextId = pendingQueue.removeFirst()
            if let bot = bots.first(where: { $0.id == nextId }), !state(for: nextId).isActive || state(for: nextId) == .queued {
                launchBot(bot)
            }
        }
    }

    func appendLog(botId: String, line: String) {
        var arr = logs[botId] ?? []
        arr.append(line)
        if arr.count > 500 {
            arr.removeFirst(arr.count - 500)
        }
        logs[botId] = arr

        var s = stats[botId] ?? BotStats()
        if line.hasPrefix("[done]") && line.contains("selesai (") { s.done += 1 }
        else if line.hasPrefix("[feedback]") { s.feedback += 1 }
        else if line.hasPrefix("[fail]") { s.failed += 1 }
        else if line.hasPrefix("[skip]") { s.skipped += 1 }
        stats[botId] = s
    }

    private func updateIdleTimer() {
        let anyActive = states.values.contains { $0 == .running || $0 == .preparing }
        UIApplication.shared.isIdleTimerDisabled = anyActive
    }

    private func loadBots() {
        guard let data = UserDefaults.standard.data(forKey: Self.botsKey),
              let decoded = try? JSONDecoder().decode([BotProfile].self, from: data) else {
            return
        }
        bots = decoded
    }

    private func saveBots() {
        if let data = try? JSONEncoder().encode(bots) {
            UserDefaults.standard.set(data, forKey: Self.botsKey)
        }
    }
}
