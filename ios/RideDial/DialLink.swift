import CoreBluetooth
import Foundation

final class DialLink: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let service = CBUUID(string: "6D229152-45F3-4B2B-A23D-3CD7FE117C10")
    static let channel = CBUUID(string: "6D229152-45F3-4B2B-A23D-3CD7FE117C11")
    @Published private(set) var status = "正在检查蓝牙"
    @Published private(set) var ready = false
    @Published private(set) var index: Int?
    @Published private(set) var cue = Cue.idle
    private var liveFixTime: Date?
    var playing: Bool { index != nil && cue.turn != .arrived }

    private var central: CBCentralManager!
    private var device: CBPeripheral?
    private var channel: CBCharacteristic?
    private var connectionTimeout: Timer?
    private var pending: Cue?
    private var advance: Timer?
    #if DEBUG
    private var playOnConnect = ProcessInfo.processInfo.arguments.contains("--demo-on-connect")
    #endif

    override init() {
        super.init()
        central = CBCentralManager(delegate: self, queue: .main)
    }
    func start() { guard ready else { return }; select(0) }
    func stop() { select(nil) }

    func updateWalk(_ turn: Turn, meters: Double = 0, fixTime: Date? = nil) {
        advance?.invalidate()
        index = nil
        liveFixTime = fixTime
        cue = Cue(turn: turn, meters: UInt16(clamping: Int(meters.rounded())), step: 0, live: true)
        send()
    }

    private func select(_ next: Int?) {
        advance?.invalidate()
        index = next
        liveFixTime = nil
        cue = next.map { Cue.route[$0] } ?? .idle
        send()
    }
    private func send() {
        guard let device, let channel, pending == nil else { return }
        if let liveFixTime, Date().timeIntervalSince(liveFixTime) >= 10 {
            cue = Cue(turn: .locating, meters: 0, step: 0, live: true)
            self.liveFixTime = nil
        }
        pending = cue
        device.writeValue(cue.packet, for: channel, type: .withResponse)
    }
    private func resetLink() {
        connectionTimeout?.invalidate()
        advance?.invalidate()
        pending = nil
        channel = nil
        device = nil
        ready = false
    }
    private func scan() {
        guard central.state == .poweredOn, device == nil else { return }
        status = "正在寻找圆屏"
        central.scanForPeripherals(withServices: [Self.service])
    }
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        resetLink()
        switch central.state {
        case .poweredOn: scan()
        case .poweredOff: status = "请开启 iPhone 蓝牙"
        case .unauthorized: status = "请在设置中允许蓝牙"
        case .unsupported: status = "当前设备不支持 BLE"
        default: status = "正在检查蓝牙"
        }
    }
    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard device == nil else { return }
        central.stopScan()
        device = peripheral
        status = "正在连接圆屏"
        central.connect(peripheral)
        // Core Bluetooth can keep an unavailable peripheral pending indefinitely.
        connectionTimeout = Timer.scheduledTimer(withTimeInterval: 12, repeats: false) { [weak self] _ in
            guard let self, self.device === peripheral, !self.ready else { return }
            self.central.cancelPeripheralConnection(peripheral)
        }
    }
    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        guard peripheral === device else { return }
        peripheral.delegate = self
        peripheral.discoverServices([Self.service])
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        guard peripheral === device else { return }
        resetLink()
        scan()
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        guard peripheral === device else { return }
        resetLink()
        scan()
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard peripheral === device else { return }
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == Self.service }) else {
            central.cancelPeripheralConnection(peripheral); return
        }
        peripheral.discoverCharacteristics([Self.channel], for: service)
    }
    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard peripheral === device else { return }
        guard error == nil, let endpoint = service.characteristics?.first(where: {
            $0.uuid == Self.channel && $0.properties.contains(.write)
        }) else { central.cancelPeripheralConnection(peripheral); return }
        connectionTimeout?.invalidate()
        channel = endpoint
        ready = true
        status = "已连接圆屏"
        #if DEBUG
        if playOnConnect { playOnConnect = false; start(); return }
        #endif
        send()
    }
    func peripheral(_ peripheral: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard peripheral === device, characteristic === channel else { return }
        let acknowledged = pending
        pending = nil
        guard error == nil else { central.cancelPeripheralConnection(peripheral); return }
        guard acknowledged == cue else { send(); return }
        guard let index, playing else { return }
        advance?.invalidate()
        advance = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
            self?.select(index + 1)
        }
    }
}
