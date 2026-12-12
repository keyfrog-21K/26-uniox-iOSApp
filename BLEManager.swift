import CoreBluetooth
import Foundation
import UserNotifications

struct BusStatus {
    var alarm = false
    var source: String?
    var temperature: Double?
    var suspicion: Int?

    // 규격 문자열을 상태값으로 변환합니다.
    static func parse(_ text: String) -> BusStatus? {
        let fields = text.split(separator: "|").map(String.init)
        guard let first = fields.first else { return nil }
        var status = BusStatus()
        if first.hasPrefix("ALARM:") {
            status.alarm = true
            status.source = String(first.dropFirst("ALARM:".count))
        } else if first != "OK" {
            return nil
        }
        for field in fields.dropFirst() {
            if field.hasPrefix("T:"), let value = Double(field.dropFirst(2)) {
                status.temperature = value
            } else if field.hasPrefix("S:"), let value = Int(field.dropFirst(2)) {
                status.suspicion = value
            }
        }
        return status
    }
}

@MainActor
final class BLEManager: NSObject, ObservableObject {
    private let serviceID = CBUUID(string: "4fafc201-1fb5-459e-8fcc-c5c9c331914b")
    private let txID = CBUUID(string: "beb5483e-36e1-4688-b7f5-ea07361b26a8")
    private let rxID = CBUUID(string: "6e400002-b5a3-f393-e0a9-e50e24dcca9e")

    @Published private(set) var status = BusStatus()
    @Published private(set) var connectionText = "주변 버스를 찾는 중"
    @Published private(set) var connected = false

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var commandCharacteristic: CBCharacteristic?
    private var previousAlarm = false

    override init() {
        super.init()
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
        central = CBCentralManager(delegate: self, queue: .main)
    }

    func send(_ command: String) {
        guard let peripheral, let characteristic = commandCharacteristic else { return }
        peripheral.writeValue(Data(command.utf8), for: characteristic, type: .withResponse)
    }

    private func scan() {
        guard central.state == .poweredOn, !connected else { return }
        connectionText = "주변 버스를 찾는 중"
        central.scanForPeripherals(withServices: [serviceID])
    }
}

extension BLEManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        switch central.state {
        case .poweredOn: scan()
        case .poweredOff: connectionText = "Bluetooth가 꺼져 있습니다"
        case .unauthorized: connectionText = "Bluetooth 권한이 필요합니다"
        case .unsupported: connectionText = "Bluetooth를 지원하지 않습니다"
        default: connectionText = "Bluetooth 상태 확인 중"
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        self.peripheral = peripheral
        connectionText = "\(peripheral.name ?? "UNIOX-BUS") 연결 중"
        central.stopScan()
        peripheral.delegate = self
        central.connect(peripheral)
    }

    func centralManager(_ central: CBCentralManager, didConnect peripheral: CBPeripheral) {
        connected = true
        connectionText = "버스 연결됨"
        peripheral.discoverServices([serviceID])
    }

    func centralManager(_ central: CBCentralManager, didFailToConnect peripheral: CBPeripheral, error: Error?) {
        connected = false
        connectionText = "연결 실패 · 다시 검색 중"
        self.peripheral = nil
        scan()
    }

    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral peripheral: CBPeripheral, error: Error?) {
        connected = false
        commandCharacteristic = nil
        connectionText = "연결 끊김 · 다시 검색 중"
        self.peripheral = nil
        scan()
    }
}

extension BLEManager: CBPeripheralDelegate {
    func peripheral(_ peripheral: CBPeripheral, didDiscoverServices error: Error?) {
        guard error == nil, let service = peripheral.services?.first(where: { $0.uuid == serviceID }) else { return }
        peripheral.discoverCharacteristics([txID, rxID], for: service)
    }

    func peripheral(_ peripheral: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        guard error == nil else { return }
        for characteristic in service.characteristics ?? [] {
            if characteristic.uuid == txID {
                peripheral.setNotifyValue(true, for: characteristic)
                peripheral.readValue(for: characteristic)
            }
            if characteristic.uuid == rxID { commandCharacteristic = characteristic }
        }
    }

    func peripheral(_ peripheral: CBPeripheral, didUpdateValueFor characteristic: CBCharacteristic, error: Error?) {
        guard error == nil, characteristic.uuid == txID,
              let data = characteristic.value,
              let text = String(data: data, encoding: .utf8),
              let parsed = BusStatus.parse(text) else { return }
        status = parsed
        if parsed.alarm && !previousAlarm { notifyAlarm(source: parsed.source) }
        previousAlarm = parsed.alarm
    }

    // 새 경보를 로컬 알림으로 표시합니다.
    private func notifyAlarm(source: String?) {
        let content = UNMutableNotificationContent()
        content.title = "UNIOX 차량 경보"
        content.body = "차량에서 경보가 발생했습니다. 종류: \(source ?? "미상")"
        content.sound = .default
        let request = UNNotificationRequest(identifier: UUID().uuidString, content: content, trigger: nil)
        UNUserNotificationCenter.current().add(request)
    }
}
