import Foundation
import os

struct QuotaRequest: Sendable {
    let target: QuotaTarget
    var reuse = false
    var brief = false
}

/// Keep at most two hot stdio readers for the short 5/15/30-second cadence.
/// A checkout takes ownership. The lock protects membership only, never I/O.
final class CodexPool: Sendable {
    typealias Factory = @Sendable (QuotaTarget) throws -> CodexChannel
    private struct Slot: Sendable {
        let channel: CodexChannel
        let generation: UUID
    }
    private let parked = OSAllocatedUnfairLock(initialState: [QuotaTarget: Slot]())
    private let create: Factory
    private let timeout: Double

    init(timeout: Double = 40, create: @escaping Factory = { try CodexPool.open($0) }) {
        self.create = create
        self.timeout = timeout
    }

    private static func open(_ target: QuotaTarget) throws -> CodexChannel {
        let binary = try QuotaClient.executable(for: .codex)
        if let id = target.profileID {
            guard let home = try CodexHomes().location(id) else { throw QuotaFailure.signIn }
            return try CodexChannel(binary, arguments: CodexHomes.arguments, home: home)
        }
        return try CodexChannel(binary, arguments: ["app-server", "--listen", "stdio://"], home: nil)
    }

    func read(_ request: QuotaRequest, cancelled: @Sendable () -> Bool) throws -> QuotaSnapshot {
        guard !cancelled() else { throw QuotaFailure.cancelled }
        let target = request.target
        let previous = parked.withLock { $0.removeValue(forKey: target) }
        let channel: CodexChannel
        if let previous, previous.channel.reusable {
            channel = previous.channel
        } else {
            previous?.channel.close()
            channel = try create(target)
            do { try channel.initialize(cancelled: cancelled) }
            catch { channel.close(); throw error }
        }
        var returned = false
        defer { if !returned { channel.close() } }
        let result = try channel.limits(brief: request.brief, cancelled: cancelled)
        let snapshot = try QuotaDecoder.codex(result, now: Date())
        guard request.reuse && channel.reusable else { return snapshot }
        let generation = UUID()
        returned = parked.withLock { table in
            guard table.count < 2, table[target] == nil, !cancelled() else { return false }
            table[target] = Slot(channel: channel, generation: generation)
            return true
        }
        if returned {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) { [weak self] in
                let expired = self?.parked.withLock { table -> Slot? in
                    guard table[target]?.generation == generation else { return nil }
                    return table.removeValue(forKey: target)
                }
                expired?.channel.close()
            }
        }
        return snapshot
    }

    func discard(except active: Set<QuotaTarget> = []) {
        let retired = parked.withLock { table in
            table.keys.filter { !active.contains($0) }.compactMap { table.removeValue(forKey: $0) }
        }
        guard !retired.isEmpty else { return }
        DispatchQueue.global(qos: .utility).async { retired.forEach { $0.channel.close() } }
    }

    deinit { discard() }
}
