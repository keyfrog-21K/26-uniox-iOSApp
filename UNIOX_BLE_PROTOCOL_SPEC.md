# UNIOX BLE 통신 규격 명세서 (실전 앱 연동용)

> **목적**: 오프라인 환경에서 버스 내 ESP32-S3(Peripheral / GATT Server)와 운전자 스마트폰 앱(Central / GATT Client) 간 경보 알림, 상태 수신, 원격 해제를 수행하기 위한 표준 BLE 프로토콜입니다.

---

## 1. BLE 기본 연결 정보
- **디바이스 이름 (Advertising Name)**: `UNIOX-BUS`
- **Service UUID**: `4fafc201-1fb5-459e-8fcc-c5c9c331914b`
- **전송 주기**: 상태 변경 시 즉시 Notify + 연결 유지 중 `500ms` 주기 상태 동기화

### Characteristics
| 역할 | UUID | 속성 (Properties) | 설명 |
| :--- | :--- | :--- | :--- |
| **TX (ESP32 ➔ 앱)** | `beb5483e-36e1-4688-b7f5-ea07361b26a8` | `READ`, `NOTIFY` | 버스 상태, 온도, 의심도, 경보 여부 전송 |
| **RX (앱 ➔ ESP32)** | `6e400002-b5a3-f393-e0a9-e50e24dcca9e` | `WRITE` | 원격 경보 해제, 테스트 경보 등 제어 명령 전송 |

---

## 2. 패킷 포맷 (UTF-8 문자열, 20~48 bytes)

### A. TX: ESP32-S3 ➔ 스마트폰 앱 (`NOTIFY`)
구분자 `|`를 사용하는 경량 키-값 문자열 형식입니다. (기본 BLE MTU 23 bytes 이상에서 안정적으로 동작)

- **정상 대기 상태**:
  ```text
  OK|T:26.5|S:0
  ```
- **경보 발동 상태**:
  ```text
  ALARM:AI|T:32.1|S:100
  ```
  - `ALARM:<SOURCE>`: `AI` (TinyML 지속 감지) 또는 `TEST` (테스트 경보)
  - `T:<TEMP>`: 차내 온도 (°C, 소수점 1자리)
  - `S:<SUSPICION>`: 현재 의심도 (`0` ~ `100`%)

### B. RX: 스마트폰 앱 ➔ ESP32-S3 (`WRITE`)
| 명령 문자열 | 동작 |
| :--- | :--- |
| `CLEAR` | 경보 해제 (부저 OFF + 출입문 서보 닫힘 `180°` + 의심도 초기화) |
| `TEST` | 원격 테스트 경보 발동 (출입문 열림 `25°` + 경적 반복) |

---

## 3. iOS / Android 앱 구현 가이드
1. **백그라운드 알림**:
   - iOS: `Info.plist`에 `UIBackgroundModes` (`bluetooth-central`) 활성화 후 `CoreBluetooth`로 `BLE_SERVICE_UUID` 스캔/연결 유지.
   - `NOTIFY`로 `ALARM:` 접두사 수신 시 `UNUserNotificationCenter`로 즉시 로컬 푸시 알림 및 경고음 출력.
2. **연결 거리 및 RSSI**:
   - 앱에서 `peripheral.readRSSI()`를 주기적으로 호출해 버스와의 거리/신호 감도(dBm)를 표시할 수 있습니다.
