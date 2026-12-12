import CoreBluetooth
import Foundation
import LetraTagKit

enum PrintError: LocalizedError {
    case notConnected, disconnected, timeout(String), writeFailed(String), printer(PrinterResult), packetTooLarge(Int, Int)

    var errorDescription: String? {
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

struct LogLine: Identifiable {
    let id = UUID()
    let date = Date()
    let text: String
}

@MainActor
final class PrinterManager: NSObject, ObservableObject {
    enum State: Equatable {
        case bluetoothOff, unauthorized, idle, scanning, connecting, connected, printing(copy: Int, of: Int)
    }

    struct Discovered: Identifiable, Equatable {
        let id: UUID
        var name: String
        var rssi: Int
        var manufacturerData: Data?
    }

    @Published private(set) var state: State = .idle
    @Published private(set) var discovered: [Discovered] = []
    @Published private(set) var connectedName: String?
    @Published private(set) var log: [LogLine] = []
    @Published private(set) var progress: Double = 0

    private var central: CBCentralManager!
    private var peripherals: [UUID: CBPeripheral] = [:]
    private var peripheral: CBPeripheral?
    private var writeChar: CBCharacteristic?
    private var notifyChar: CBCharacteristic?

    private var writeWaiter: CheckedContinuation<Void, Error>?
    private var readyWaiter: CheckedContinuation<Void, Never>?
    private var notifyWaiter: CheckedContinuation<Data?, Never>?
    private var notifyToken = 0
    private var writeToken = 0
    private var pendingNotifications: [Data] = []

    private let lastPrinterKey = "lastPrinterIdentifier"
    /// Set the first time any printer connects and never cleared, unlike `lastPrinterKey`, which Disconnect clears.
    private let everConnectedKey = "hasEverConnectedPrinter"

    /// A remembered last printer also counts, for people who connected before this setting existed.
    @Published private(set) var hasEverConnected = UserDefaults.standard.bool(forKey: "hasEverConnectedPrinter")
        || UserDefaults.standard.string(forKey: "lastPrinterIdentifier") != nil

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }

    var isConnected: Bool {
        switch state { case .connected, .printing: true; default: false }
    }

    /// The printer to offer in the "Connect to…?" bar: only for someone who has never connected one,
    /// and only when exactly one is nearby, so the app never guesses between printers.
    var suggestedFirstPrinter: Discovered? {
        guard !hasEverConnected, !isConnected, state != .connecting, discovered.count == 1 else { return nil }
        return discovered.first
    }

    var isPrinting: Bool {
        if case .printing = state { return true }
        return false
    }

    func appendLog(_ s: String) {
        log.append(LogLine(text: s))
        if log.count > 500 { log.removeFirst(log.count - 500) }
        Self.writeToFile(s)
    }

    /// Mirror of the in-app log at ~/Library/Logs/TapeLabel.log, for troubleshooting.
    static let logURL = FileManager.default.urls(for: .libraryDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Logs/TapeLabel.log")

    private static func writeToFile(_ s: String) {
        let line = "\(ISO8601DateFormatter().string(from: Date())) \(s)\n"
        if let h = try? FileHandle(forWritingTo: logURL) {
            h.seekToEndOfFile()
            h.write(Data(line.utf8))
            try? h.close()
        } else {
            try? Data(line.utf8).write(to: logURL)
        }
    }

    // MARK: - Scanning & connecting

    func startScan() {
        guard central.state == .poweredOn else { return }
        discovered.removeAll()
        if !isConnected { state = .scanning }
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: false])
        appendLog("Scanning…")
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(20))
            self?.stopScan()
        }
    }

    func stopScan() {
        guard central.isScanning else { return }
        central.stopScan()
        if state == .scanning { state = .idle }
    }

    func connect(_ id: UUID) {
        guard let p = peripherals[id] ?? central.retrievePeripherals(withIdentifiers: [id]).first else { return }
        stopScan()
        if let current = peripheral, current.identifier != id { central.cancelPeripheralConnection(current) }
        peripheral = p
        peripherals[id] = p
        p.delegate = self
        state = .connecting
        appendLog("Connecting to \(p.name ?? id.uuidString)…")
        central.connect(p)
    }

    func disconnect() {
        UserDefaults.standard.removeObject(forKey: lastPrinterKey)
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        peripheral = nil
        resetConnection()
        state = .idle
    }

    private func resetConnection() {
        writeChar = nil
        notifyChar = nil
        connectedName = nil
        writeWaiter?.resume(throwing: PrintError.disconnected); writeWaiter = nil
        readyWaiter?.resume(); readyWaiter = nil
        notifyWaiter?.resume(returning: nil); notifyWaiter = nil
    }

    private static func looksLikeLetraTag(name: String?, services: [CBUUID]) -> Bool {
        if services.contains(where: { $0.uuidString.uppercased().hasPrefix(LetraTag.servicePrefix) }) { return true }
        guard let n = name?.lowercased() else { return false }
        return LetraTag.namePrefixes.contains { n.hasPrefix($0) }
    }

    // MARK: - Printing

    /// Print `copies` copies; returns the final status of the last copy.
    func print(_ bitmap: LabelBitmap, copies: Int) async throws -> PrinterResult {
        guard let p = peripheral, let w = writeChar, isConnected else { throw PrintError.notConnected }
        let opts = Prefs.encoding
        let mode = Prefs.writeType(for: w)
        let packetMax = p.maximumWriteValueLength(for: .withoutResponse)   // = ATT MTU − 3
        // index byte + body + trailing 12 34 must fit one packet.
        let chunkSize = Prefs.fitChunksToPacket || mode == .withoutResponse ? min(LetraTag.chunkSize, packetMax - 3) : LetraTag.chunkSize
        let packets = JobBuilder.packets(for: bitmap, options: opts, chunkSize: chunkSize)
        appendLog("Job: \(bitmap.width) columns, \(copies) copies, \(packets.count) writes/copy (chunk \(chunkSize), packet max \(packetMax)), \(packets.reduce(0) { $0 + $1.count }) bytes, write \(mode == .withResponse ? "with" : "without") response")
        if Prefs.verboseLog { appendLog("Header: \(packets[0].hexString)") }

        defer { state = peripheral?.state == .connected ? .connected : .idle; progress = 0 }
        var last = PrinterResult(code: 0)
        for copy in 1...max(1, copies) {
            state = .printing(copy: copy, of: copies)
            pendingNotifications.removeAll()
            for (i, packet) in packets.enumerated() {
                if Prefs.verboseLog { appendLog("→ #\(i) \(packet.count) bytes: \(packet.prefix(12).hexString)…") }
                try await write(packet, to: w, on: p, type: mode)
                progress = Double(i + 1) / Double(packets.count)
            }
            last = try await awaitResult()
            appendLog("Copy \(copy)/\(copies): \(last.description)")
            guard last.isSuccess else { throw PrintError.printer(last) }
        }
        return last
    }

    private func write(_ data: Data, to c: CBCharacteristic, on p: CBPeripheral, type: CBCharacteristicWriteType) async throws {
        if type == .withoutResponse {
            let max = p.maximumWriteValueLength(for: .withoutResponse)
            guard data.count <= max else { throw PrintError.packetTooLarge(data.count, max) }
            while !p.canSendWriteWithoutResponse {
                await withCheckedContinuation { readyWaiter = $0 }
                guard isConnected else { throw PrintError.disconnected }
            }
            p.writeValue(data, for: c, type: .withoutResponse)
            return
        }
        writeToken += 1
        let token = writeToken
        try await withCheckedThrowingContinuation { (cont: CheckedContinuation<Void, Error>) in
            writeWaiter = cont
            p.writeValue(data, for: c, type: .withResponse)
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(10))
                guard let self, self.writeToken == token, let w = self.writeWaiter else { return }
                self.writeWaiter = nil
                w.resume(throwing: PrintError.timeout("a write acknowledgement"))
            }
        }
    }

    /// The printer may send a "received" (0/1) status first, then the final result.
    private func awaitResult() async throws -> PrinterResult {
        let timeout = Prefs.resultTimeout
        guard let first = await nextNotification(timeout: timeout) else {
            throw PrintError.timeout("the printer's status")
        }
        guard let r1 = PrinterResult(notification: first) else {
            appendLog("Unrecognized notification: \(first.hexString)")
            return PrinterResult(code: 0)
        }
        guard r1.isProgress else { return r1 }
        if let second = await nextNotification(timeout: timeout), let r2 = PrinterResult(notification: second) {
            return r2
        }
        return r1
    }

    private func nextNotification(timeout: Double) async -> Data? {
        if !pendingNotifications.isEmpty { return pendingNotifications.removeFirst() }
        notifyToken += 1
        let token = notifyToken
        return await withCheckedContinuation { cont in
            notifyWaiter = cont
            Task { [weak self] in
                try? await Task.sleep(for: .seconds(timeout))
                guard let self, self.notifyToken == token, let w = self.notifyWaiter else { return }
                self.notifyWaiter = nil
                w.resume(returning: nil)
            }
        }
    }
}

// MARK: - CBCentralManagerDelegate

extension PrinterManager: CBCentralManagerDelegate {
    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        MainActor.assumeIsolated {
            switch central.state {
            case .poweredOn:
                state = .idle
                if let s = UserDefaults.standard.string(forKey: lastPrinterKey), let id = UUID(uuidString: s),
                   let p = central.retrievePeripherals(withIdentifiers: [id]).first {
                    peripherals[id] = p
                    connect(id)
                } else {
                    startScan()
                }
            case .unauthorized:
                state = .unauthorized
                appendLog("Bluetooth permission denied. Allow it in System Settings › Privacy & Security › Bluetooth.")
            default:
                state = .bluetoothOff
                resetConnection()
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                                    advertisementData: [String: Any], rssi RSSI: NSNumber) {
        MainActor.assumeIsolated {
            let name = (advertisementData[CBAdvertisementDataLocalNameKey] as? String) ?? peripheral.name
            let services = advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
            guard Self.looksLikeLetraTag(name: name, services: services) else { return }
            peripherals[peripheral.identifier] = peripheral
            let mfr = advertisementData[CBAdvertisementDataManufacturerDataKey] as? Data
            let entry = Discovered(id: peripheral.identifier, name: name ?? "LetraTag", rssi: RSSI.intValue, manufacturerData: mfr)
            if let i = discovered.firstIndex(where: { $0.id == entry.id }) {
                discovered[i] = entry
            } else {
                discovered.append(entry)
                appendLog("Found \(entry.name) (RSSI \(entry.rssi))\(mfr.map { ", mfr data \($0.hexString)" } ?? "")")
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            appendLog("Connected; discovering services…")
            peripheral.discoverServices(nil)
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            appendLog("Connection failed: \(error?.localizedDescription ?? "unknown error")")
            self.peripheral = nil
            state = .idle
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        MainActor.assumeIsolated {
            appendLog("Disconnected\(error.map { ": \($0.localizedDescription)" } ?? "")")
            resetConnection()
            state = .idle
            // Reconnect automatically when the printer comes back (pending connects never time out).
            if self.peripheral?.identifier == peripheral.identifier,
               UserDefaults.standard.string(forKey: lastPrinterKey) != nil {
                state = .connecting
                central.connect(peripheral)
            }
        }
    }
}

// MARK: - CBPeripheralDelegate

extension PrinterManager: CBPeripheralDelegate {
    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        MainActor.assumeIsolated {
            guard let svc = peripheral.services?.first(where: { $0.uuid.uuidString.uppercased().hasPrefix(LetraTag.servicePrefix) }) else {
                appendLog("This device has no LetraTag print service. Services: \(peripheral.services?.map(\.uuid.uuidString) ?? [])")
                central.cancelPeripheralConnection(peripheral)
                return
            }
            peripheral.discoverCharacteristics(nil, for: svc)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        MainActor.assumeIsolated {
            let chars = service.characteristics ?? []
            for c in chars { appendLog("Characteristic \(c.uuid.uuidString) props=\(c.properties.rawValue)") }
            writeChar = chars.first { $0.uuid.uuidString.uppercased().hasPrefix(LetraTag.printRequestPrefix) }
            notifyChar = chars.first { $0.uuid.uuidString.uppercased().hasPrefix(LetraTag.printReplyPrefix) }
            guard writeChar != nil, let n = notifyChar else {
                appendLog("Print characteristics not found.")
                return
            }
            peripheral.setNotifyValue(true, for: n)
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateNotificationStateFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            if let error { appendLog("Couldn't enable notifications: \(error.localizedDescription)") }
            connectedName = peripheral.name ?? "LetraTag"
            UserDefaults.standard.set(peripheral.identifier.uuidString, forKey: lastPrinterKey)
            UserDefaults.standard.set(true, forKey: everConnectedKey)
            hasEverConnected = true
            state = .connected
            appendLog("Ready: \(connectedName!) (max write \(peripheral.maximumWriteValueLength(for: .withResponse))/\(peripheral.maximumWriteValueLength(for: .withoutResponse)) bytes)")
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            guard let w = writeWaiter else { return }
            writeWaiter = nil
            if let error { w.resume(throwing: PrintError.writeFailed(error.localizedDescription)) } else { w.resume() }
        }
    }

    nonisolated func peripheralIsReady(toSendWriteWithoutResponse peripheral: CBPeripheral) {
        MainActor.assumeIsolated {
            readyWaiter?.resume()
            readyWaiter = nil
        }
    }

    nonisolated func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        MainActor.assumeIsolated {
            guard let data = characteristic.value else { return }
            appendLog("← \(data.hexString)")
            if let w = notifyWaiter {
                notifyWaiter = nil
                w.resume(returning: data)
            } else {
                pendingNotifications.append(data)
            }
        }
    }
}
