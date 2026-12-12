import Foundation

public enum PrintError: LocalizedError, Equatable {
    case notConnected, disconnected, timeout(String), writeFailed(String), printer(PrinterResult), packetTooLarge(Int, Int)

    public var errorDescription: String? {
        switch self {
        case .notConnected: "No printer connected."
        case .disconnected: "The printer disconnected."
        case .timeout(let what): "Timed out waiting for \(what)."
        case .writeFailed(let m): "Bluetooth write failed: \(m)"
        case .printer(let r): r.description
        case .packetTooLarge(let n, let max):
            "Packet of \(n) bytes exceeds the \(max)-byte limit for write-without-response. Set Write Mode to “With response” in Settings."
        }
    }
}

/// How a print job reaches the printer: Bluetooth in the app, a fake in tests.
@MainActor
public protocol PrintTransport: AnyObject {
    /// Sends one packet, returning once the transport has taken it (or the printer acknowledged it).
    func send(_ packet: Data) async throws
    /// Notifications from the printer, in the order they arrived.
    var notifications: NotificationQueue { get }
}

/// Notifications from the printer, waiting to be read. A wait gives up after a timeout.
@MainActor
public final class NotificationQueue {
    private var pending: [Data] = []
    private var waiter: CheckedContinuation<Data?, Never>?
    /// Identifies the current wait, so a timeout from an earlier one can't end it.
    private var token = 0

    public init() {}

    public func deliver(_ data: Data) {
        if let w = waiter {
            waiter = nil
            w.resume(returning: data)
        } else {
            pending.append(data)
        }
    }

    /// Forgets notifications that arrived before now, such as replies to an earlier copy.
    public func removeAll() { pending.removeAll() }

    /// Ends a wait in progress with nil, for example when the printer disconnects.
    public func cancelWait() {
        waiter?.resume(returning: nil)
        waiter = nil
    }

    /// The next notification, or nil if none arrives within `timeout` seconds.
    public func next(timeout: Double) async -> Data? {
        if !pending.isEmpty { return pending.removeFirst() }
        token += 1
        let mine = token
        return await withCheckedContinuation { cont in
            waiter = cont
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard let self, self.token == mine, let w = self.waiter else { return }
                self.waiter = nil
                w.resume(returning: nil)
            }
        }
    }
}

/// Sends a print job copy by copy, waiting for the printer's result after each.
@MainActor
public enum PrintSequence {
    /// Prints `copies` copies of `packets` and returns the result of the last.
    /// - Parameters:
    ///   - onProgress: the copy being printed (from 1) and how much of it has been sent (0...1).
    public static func run(_ packets: [Data], copies: Int, over transport: PrintTransport, resultTimeout: Double,
                           verbose: Bool = false, log: (String) -> Void = { _ in },
                           onProgress: (_ copy: Int, _ sent: Double) -> Void = { _, _ in }) async throws -> PrinterResult {
        let copies = max(1, copies)
        var last = PrinterResult(code: 0)
        for copy in 1...copies {
            onProgress(copy, 0)
            transport.notifications.removeAll()
            for (i, packet) in packets.enumerated() {
                if verbose { log("→ #\(i) \(packet.count) bytes: \(packet.prefix(12).hexString)…") }
                try await transport.send(packet)
                onProgress(copy, Double(i + 1) / Double(packets.count))
            }
            last = try await awaitResult(transport.notifications, timeout: resultTimeout, log: log)
            log("Copy \(copy)/\(copies): \(last.description)")
            guard last.isSuccess else { throw PrintError.printer(last) }
        }
        return last
    }

    /// The printer may send "Printing" (1) first, then the final result.
    static func awaitResult(_ queue: NotificationQueue, timeout: Double, log: (String) -> Void) async throws -> PrinterResult {
        guard let first = await queue.next(timeout: timeout) else {
            throw PrintError.timeout("the printer's status")
        }
        guard let r1 = PrinterResult(notification: first) else {
            log("Unrecognized notification: \(first.hexString)")
            return PrinterResult(code: 0)
        }
        guard r1.isProgress else { return r1 }
        if let second = await queue.next(timeout: timeout), let r2 = PrinterResult(notification: second) {
            return r2
        }
        return r1
    }
}
