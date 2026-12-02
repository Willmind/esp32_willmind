import CoreBluetooth
import Foundation

enum Turn: UInt8 {
    case ready, straight, left, right, arrived

    var title: String {
        switch self {
        case .ready: return "准备出发"
        case .straight: return "继续直行"
        case .left: return "向左转"
        case .right: return "向右转"
        case .arrived: return "已到达终点"
        }
    }

    var icon: String {
        switch self {
        case .ready: return "location.north"
        case .straight: return "arrow.up"
        case .left: return "arrow.turn.up.left"
        case .right: return "arrow.turn.up.right"
        case .arrived: return "flag.checkered"
        }
    }
}

struct Cue: Equatable {
    let turn: Turn
    let meters: UInt16
    let step: UInt8
    static let idle = Cue(turn: .ready, meters: 0, step: 0)
    static let route: [Cue] = [
        .init(turn: .straight, meters: 180, step: 1), .init(turn: .straight, meters: 80, step: 1),
        .init(turn: .left, meters: 60, step: 2), .init(turn: .left, meters: 20, step: 2),
        .init(turn: .right, meters: 100, step: 3), .init(turn: .right, meters: 30, step: 3),
        .init(turn: .arrived, meters: 0, step: 4)
    ]
    var packet: Data {
        Data([1, turn.rawValue, UInt8(truncatingIfNeeded: meters), UInt8(meters >> 8), step, step == 0 ? 0 : 4])
    }
}

final class DialLink: NSObject, ObservableObject, CBCentralManagerDelegate, CBPeripheralDelegate {
    static let service = CBUUID(string: "6D229152-45F3-4B2B-A23D-3CD7FE117C10")
    static let channel = CBUUID(string: "6D229152-45F3-4B2B-A23D-3CD7FE117C11")
    @Published private(set) var status = "正在检查蓝牙"
    @Published private(set) var ready = false
    @Published private(set) var index: Int?
    var cue: Cue { index.map { Cue.route[$0] } ?? .idle }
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

    private func select(_ next: Int?) {
        advance?.invalidate()
        index = next
        send()
    }
    private func send() {
        guard let device, let channel, pending == nil else { return }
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
