import XCTest
@testable import LetraTagKit

/// A printer that takes packets and, after the last packet of each copy, sends the replies scripted for it.
@MainActor
private final class FakePrinter: PrintTransport {
    let notifications = NotificationQueue()
    var packetsPerCopy: Int
    /// Replies per copy, in order. A copy with no entry gets no reply.
    var replies: [[Data]]
    var sent: [Data] = []
    var failOnPacket: Int?

    init(packetsPerCopy: Int, replies: [[Data]]) {
        self.packetsPerCopy = packetsPerCopy
        self.replies = replies
    }

    func send(_ packet: Data) async throws {
        if sent.count == failOnPacket { throw PrintError.disconnected }
        sent.append(packet)
        if sent.count % packetsPerCopy == 0 {
            let copy = sent.count / packetsPerCopy - 1
            if copy < replies.count { replies[copy].forEach(notifications.deliver) }
        }
    }
}

private func reply(_ code: UInt8) -> Data { Data([0x1B, 0x52, code]) }
private let job = [Data([0xFF, 0xF0]), Data([0x00, 0x01]), Data([0x01, 0x02])]

@MainActor
final class PrintSequenceTests: XCTestCase {
    func testOneCopyPrints() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(1), reply(0)]])
        let r = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 1)
        XCTAssertEqual(r, PrinterResult(code: 0))
        XCTAssertEqual(printer.sent, job)
    }

    /// Each copy is sent once and waits for its own result: the job is never sent twice per copy.
    func testEachCopyIsSentOnceAfterThePreviousResult() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(1), reply(0)], [reply(1), reply(0)]])
        var progress: [Int] = []
        _ = try await PrintSequence.run(job, copies: 2, over: printer, resultTimeout: 1) { copy, sent in
            if sent == 0 { progress.append(copy) }
        }
        XCTAssertEqual(printer.sent, job + job)
        XCTAssertEqual(progress, [1, 2])
    }

    func testPrinterErrorStopsTheJob() async {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(7)], [reply(0)]])
        do {
            _ = try await PrintSequence.run(job, copies: 2, over: printer, resultTimeout: 1)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? PrintError, .printer(PrinterResult(code: 7)))   // No cassette
        }
        XCTAssertEqual(printer.sent.count, 3, "the second copy isn't sent")
    }

    func testNoReplyTimesOut() async {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [])
        let start = Date()
        do {
            _ = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 0.2)
            XCTFail("expected a timeout")
        } catch {
            XCTAssertEqual(error as? PrintError, .timeout("the printer's status"))
        }
        XCTAssertLessThan(Date().timeIntervalSince(start), 2)
    }

    /// Only "received" arrives, then nothing: the copy counts as printed once the wait for the final result ends.
    func testProgressWithoutFinalResultCountsAsPrinted() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(1)]])
        let r = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 0.2)
        XCTAssertEqual(r, PrinterResult(code: 1))
    }

    /// A LetraTag 200B sends one "Printed" (0) per copy, as its final result. Seen on hardware, December 2026.
    func testPrintedIsFinalWithoutWaiting() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(0)]])
        let start = Date()
        let r = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 5)
        XCTAssertEqual(r.code, 0)
        XCTAssertLessThan(Date().timeIntervalSince(start), 1, "no wait for a second reply after Printed")
    }

    func testBatteryLowFinalResultIsSuccess() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(1), reply(3)]])
        let r = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 1)
        XCTAssertEqual(r.code, 3)
    }

    /// A late reply from the previous copy mustn't be read as this copy's result.
    func testStaleRepliesAreDiscardedBeforeEachCopy() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(1), reply(0), reply(0)], [reply(1), reply(7)]])
        do {
            _ = try await PrintSequence.run(job, copies: 2, over: printer, resultTimeout: 1)
            XCTFail("copy 2 should fail with its own result")
        } catch {
            XCTAssertEqual(error as? PrintError, .printer(PrinterResult(code: 7)))
        }
    }

    func testSendFailureStopsTheJob() async {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[reply(0)]])
        printer.failOnPacket = 1
        do {
            _ = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 1)
            XCTFail("expected an error")
        } catch {
            XCTAssertEqual(error as? PrintError, .disconnected)
        }
    }

    func testUnrecognizedReplyIsLoggedAndCountsAsPrinted() async throws {
        let printer = FakePrinter(packetsPerCopy: 3, replies: [[Data([0xAA])]])
        var lines: [String] = []
        let r = try await PrintSequence.run(job, copies: 1, over: printer, resultTimeout: 1, log: { lines.append($0) })
        XCTAssertEqual(r.code, 0)
        XCTAssertTrue(lines.contains("Unrecognized notification: AA"))
    }

    // MARK: NotificationQueue

    func testWaitEndsWithTheNextNotification() async {
        let q = NotificationQueue()
        Task { @MainActor in q.deliver(reply(0)) }
        let d = await q.next(timeout: 5)
        XCTAssertEqual(d, reply(0))
    }

    func testCancelWaitEndsWithNil() async {
        let q = NotificationQueue()
        Task { @MainActor in q.cancelWait() }
        let d = await q.next(timeout: 5)
        XCTAssertNil(d)
    }

    /// An earlier wait's timeout firing during a later wait mustn't end the later one.
    func testOldTimeoutDoesNotEndANewerWait() async throws {
        let q = NotificationQueue()
        Task { @MainActor in q.deliver(reply(1)) }
        _ = await q.next(timeout: 0.3)            // its timeout task is still pending
        Task { @MainActor in
            try? await Task.sleep(for: .seconds(0.5))
            q.deliver(reply(0))
        }
        let d = await q.next(timeout: 2)          // would get nil at 0.3 s if the old timeout leaked
        XCTAssertEqual(d, reply(0))
    }
}
