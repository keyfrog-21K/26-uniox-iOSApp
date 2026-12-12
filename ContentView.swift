import SwiftUI

struct ContentView: View {
    @EnvironmentObject private var ble: BLEManager

    var body: some View {
        VStack(spacing: 24) {
            HStack(spacing: 10) {
                Circle().fill(ble.connected ? .green : .orange).frame(width: 10, height: 10)
                Text(ble.connectionText).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer()
            Image(systemName: ble.status.alarm ? "exclamationmark.triangle.fill" : "bus.fill")
                .font(.system(size: 76)).foregroundStyle(ble.status.alarm ? .red : .blue)
            Text(ble.status.alarm ? "차량 경보" : "정상 운행")
                .font(.largeTitle.bold())
                .foregroundStyle(ble.status.alarm ? .red : .primary)
            if let source = ble.status.source { Text("경보 종류: \(source)").font(.headline) }
            HStack(spacing: 36) {
                metric("온도", ble.status.temperature.map { String(format: "%.1f°C", $0) } ?? "--")
                metric("의심도", ble.status.suspicion.map { "\($0)%" } ?? "--")
            }
            Spacer()
            Button("경보 해제") { ble.send("CLEAR") }
                .buttonStyle(.borderedProminent).tint(.red).disabled(!ble.connected)
            Button("테스트 경보") { ble.send("TEST") }
                .buttonStyle(.bordered).disabled(!ble.connected)
        }
        .padding(28)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func metric(_ title: String, _ value: String) -> some View {
        VStack(spacing: 6) {
            Text(title).font(.subheadline).foregroundStyle(.secondary)
            Text(value).font(.title2.bold())
        }
    }
}
