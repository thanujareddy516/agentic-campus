import CoreBluetooth
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)

    if let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BleLab") {
      BleLab.register(with: registrar)
    }
  }
}

final class BleLab: NSObject, FlutterPlugin, CBPeripheralManagerDelegate, CBCentralManagerDelegate,
  CBPeripheralDelegate
{
  static let phoneSvc = CBUUID(string: "A71C5E00-0000-4000-8000-00805F9B34FB")
  static let tokenChar = CBUUID(string: "A71C5E01-0000-4000-8000-00805F9B34FB")
  static let teacherSvc = CBUUID(string: "A71C5E10-0000-4000-8000-00805F9B34FB")
  static let checkinChar = CBUUID(string: "A71C5E11-0000-4000-8000-00805F9B34FB")

  private let channel: FlutterMethodChannel
  private var pm: CBPeripheralManager?
  private var cm: CBCentralManager?
  private var hostedSvc: CBUUID?  // GATT service currently added to pm
  private var wantedSvc = BleLab.phoneSvc  // phoneSvc for a student, teacherSvc for a teacher
  private var advUuids: [CBUUID] = []
  private var readValue = Data()
  private var checkInPayload = Data()
  private var teacher: CBPeripheral?
  private var checkInStarted = Date()
  private var rollScan = false  // central is scanning for student roll beacons instead of the teacher
  private var centralActionRequested = false
  private var pendingReadyResult: FlutterResult?
  private var lastReported: [String: Date] = [:]

  init(channel: FlutterMethodChannel) { self.channel = channel }

  static func register(with registrar: FlutterPluginRegistrar) {
    let ch = FlutterMethodChannel(name: "ble_lab", binaryMessenger: registrar.messenger())
    registrar.addMethodCallDelegate(BleLab(channel: ch), channel: ch)
  }

  private var appState: String {
    switch UIApplication.shared.applicationState {
    case .active: return "fg"
    case .inactive: return "inactive"
    default: return "bg"
    }
  }

  private func log(_ s: String) {
    let f = DateFormatter()
    f.dateFormat = "HH:mm:ss"
    let line = "\(f.string(from: Date())) [ios \(appState)] \(s)"
    NSLog("BLELAB %@", line)  // also visible with `idevicesyslog | grep BLELAB`
    channel.invokeMethod("log", arguments: line)
  }

  private func hex(_ d: Data) -> String { d.map { String(format: "%02x", $0) }.joined() }

  private func resolveBluetoothReady() {
    guard let pendingReadyResult, let cm else { return }
    switch cm.state {
    case .poweredOn:
      self.pendingReadyResult = nil
      pendingReadyResult(true)
    case .poweredOff, .unauthorized, .unsupported:
      self.pendingReadyResult = nil
      pendingReadyResult(false)
    case .unknown, .resetting:
      break
    @unknown default:
      self.pendingReadyResult = nil
      pendingReadyResult(false)
    }
  }

  func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    let a = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "ensureBluetoothReady":
      guard pendingReadyResult == nil else {
        result(FlutterError(code: "busy", message: "Bluetooth request already in progress", details: nil))
        return
      }
      pendingReadyResult = result
      if cm == nil {
        cm = CBCentralManager(
          delegate: self, queue: nil,
          options: [CBCentralManagerOptionShowPowerAlertKey: false])
      }
      resolveBluetoothReady()
    case "startPeripheral":
      advUuids = []
      if let s = a["tokenUuid"] as? String { advUuids.append(CBUUID(string: s)) }  // first -> main packet
      if a["fixedSvc"] as? Bool ?? true { advUuids.append(Self.phoneSvc) }
      readValue = (a["readValue"] as? FlutterStandardTypedData)?.data ?? Data()
      wantedSvc = Self.phoneSvc
      if pm == nil { pm = CBPeripheralManager(delegate: self, queue: nil) } else { setUpServer() }
      result(nil)
    case "stopCheckIn":
      centralActionRequested = false
      cm?.stopScan()
      if let t = teacher { cm?.cancelPeripheralConnection(t) }
      result(nil)
    case "startTeacherServer":
      advUuids = [Self.teacherSvc]
      wantedSvc = Self.teacherSvc
      if pm == nil { pm = CBPeripheralManager(delegate: self, queue: nil) } else { setUpServer() }
      result(nil)
    case "checkInToTeacher":
      checkInPayload = (a["payload"] as? FlutterStandardTypedData)?.data ?? Data()
      checkInStarted = Date()
      centralActionRequested = true
      rollScan = false
      if cm == nil { cm = CBCentralManager(delegate: self, queue: nil) } else { scanForTeacher() }
      result(nil)
    case "startRollScan":
      centralActionRequested = true
      rollScan = true
      lastReported = [:]
      if cm == nil { cm = CBCentralManager(delegate: self, queue: nil) } else { startRollScan() }
      result(nil)
    case "stop":
      centralActionRequested = false
      rollScan = false
      pm?.stopAdvertising()
      cm?.stopScan()
      if let t = teacher { cm?.cancelPeripheralConnection(t) }
      log("stopped")
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  // MARK: peripheral (phone advertises; scanner may connect and read)

  func peripheralManagerDidUpdateState(_ p: CBPeripheralManager) {
    log("peripheral state=\(p.state.rawValue) (5=on)")
    if p.state == .poweredOn { setUpServer() }
  }

  /// Host the wanted GATT service (student read char or teacher write char), then advertise.
  private func setUpServer() {
    guard let p = pm, p.state == .poweredOn else { return }
    if hostedSvc == wantedSvc { return startAdvertising() }
    p.removeAllServices()
    hostedSvc = nil
    let ch =
      wantedSvc == Self.teacherSvc
      ? CBMutableCharacteristic(
        type: Self.checkinChar, properties: [.write], value: nil, permissions: [.writeable])
      : CBMutableCharacteristic(
        type: Self.tokenChar, properties: [.read], value: nil, permissions: [.readable])
    let svc = CBMutableService(type: wantedSvc, primary: true)
    svc.characteristics = [ch]
    p.add(svc)
  }

  func peripheralManager(_ p: CBPeripheralManager, didAdd service: CBService, error: Error?) {
    if let error { return log("GATT add failed: \(error.localizedDescription)") }
    hostedSvc = service.uuid
    log("GATT service added \(service.uuid.uuidString.prefix(8))")
    startAdvertising()
  }

  private func startAdvertising() {
    guard let p = pm, p.state == .poweredOn, hostedSvc == wantedSvc else { return }
    p.stopAdvertising()
    p.startAdvertising([CBAdvertisementDataServiceUUIDsKey: advUuids])
    log("advertise uuids=\(advUuids.map(\.uuidString))")
  }

  func peripheralManagerDidStartAdvertising(_ p: CBPeripheralManager, error: Error?) {
    if let error { log("advertise failed: \(error.localizedDescription)") }
  }

  func peripheralManager(_ p: CBPeripheralManager, didReceiveRead req: CBATTRequest) {
    guard req.offset <= readValue.count else { return p.respond(to: req, withResult: .invalidOffset) }
    req.value = readValue.subdata(in: req.offset..<readValue.count)
    p.respond(to: req, withResult: .success)
    log("GATT READ by \(req.central.identifier.uuidString.prefix(8)) -> \(hex(readValue))")
  }

  // Teacher: a student wrote its check-in (0x20 | roll) to checkinChar.
  func peripheralManager(_ p: CBPeripheralManager, didReceiveWrite requests: [CBATTRequest]) {
    guard let first = requests.first else { return }
    for r in requests {
      guard r.characteristic.uuid == Self.checkinChar, r.offset == 0, let v = r.value else {
        return p.respond(to: first, withResult: .requestNotSupported)
      }
      log("CHECK-IN from \(r.central.identifier.uuidString.prefix(8)) \(hex(v))")
      channel.invokeMethod(
        "checkIn",
        arguments: [
          "payload": FlutterStandardTypedData(bytes: v), "from": r.central.identifier.uuidString,
        ])
    }
    p.respond(to: first, withResult: .success)  // one response covers the whole batch
  }

  // MARK: central (phone finds the teacher server and writes the check-in)

  func centralManagerDidUpdateState(_ c: CBCentralManager) {
    log("central state=\(c.state.rawValue) (5=on)")
    resolveBluetoothReady()
    if c.state == .poweredOn && centralActionRequested {
      rollScan ? startRollScan() : scanForTeacher()
    }
  }

  // shortcut: nil service filter only works in the foreground (iOS has no prefix match);
  // a background teacher would need the exact roster UUIDs passed to scanForPeripherals.
  private func startRollScan() {
    guard let c = cm, c.state == .poweredOn else { return }
    c.stopScan()
    c.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
    log("scanning for roll beacons a71c5e20-*")
  }

  private func scanForTeacher() {
    guard let c = cm, c.state == .poweredOn else { return }
    c.scanForPeripherals(withServices: [Self.teacherSvc])  // must name the UUID to work in background
    log("scanning for teacher \(Self.teacherSvc.uuidString)")
  }

  func centralManager(
    _ c: CBCentralManager, didDiscover p: CBPeripheral, advertisementData: [String: Any],
    rssi: NSNumber
  ) {
    if rollScan {
      let now = Date()
      for u in advertisementData[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? [] {
        let s = u.uuidString.lowercased()
        guard s.hasPrefix("a71c5e20") else { continue }
        // adverts arrive many times a second; report each roll at most every 2 s (same as Android)
        if let t = lastReported[s], now.timeIntervalSince(t) < 2 { continue }
        lastReported[s] = now
        channel.invokeMethod("rollSeen", arguments: ["uuid": s, "rssi": rssi.intValue, "addr": p.identifier.uuidString])
      }
      return
    }
    log(String(format: "found teacher rssi=%@ after %.1fs", rssi, Date().timeIntervalSince(checkInStarted)))
    c.stopScan()
    teacher = p
    c.connect(p)
  }

  func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
    log("connected")
    p.delegate = self
    p.discoverServices([Self.teacherSvc])
  }

  func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
    log("connect failed: \(error?.localizedDescription ?? "?")")
    teacher = nil
  }

  func centralManager(
    _ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?
  ) {
    log("disconnected")
    teacher = nil
  }

  func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
    guard let s = p.services?.first(where: { $0.uuid == Self.teacherSvc }) else {
      return log("teacher service missing: \(error?.localizedDescription ?? "")")
    }
    p.discoverCharacteristics([Self.checkinChar], for: s)
  }

  func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    guard let ch = s.characteristics?.first(where: { $0.uuid == Self.checkinChar }) else {
      return log("check-in characteristic missing")
    }
    p.writeValue(checkInPayload, for: ch, type: .withResponse)
  }

  func peripheral(_ p: CBPeripheral, didWriteValueFor ch: CBCharacteristic, error: Error?) {
    let took = Date().timeIntervalSince(checkInStarted)
    log(error == nil
      ? String(format: "CHECK-IN written %@ total %.1fs", hex(checkInPayload), took)
      : "write failed: \(error!.localizedDescription)")
    cm?.cancelPeripheralConnection(p)
  }
}
