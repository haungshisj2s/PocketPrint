import CoreBluetooth
import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
class App: UIResponder, UIApplicationDelegate {
  func application(
    _ application: UIApplication,
    configurationForConnecting session: UISceneSession,
    options: UIScene.ConnectionOptions
  ) -> UISceneConfiguration {
    let config = UISceneConfiguration(name: "PocketLabel", sessionRole: session.role)
    config.delegateClass = LabelScene.self
    return config
  }
}

final class LabelScene: UIResponder, UIWindowSceneDelegate, CBCentralManagerDelegate,
  CBPeripheralDelegate
{
  var window: UIWindow?
  let printer = Printer()
  var central: CBCentralManager?
  var device: CBPeripheral?
  var job: Data?
  var tx: CBCharacteristic?
  var source = ""
  var peerName = "蓝牙打印机"
  var pos = 0
  var timer: Timer?
  let service = CBUUID(string: "FF00")
  let output = CBUUID(string: "FF02")

  func scene(
    _ scene: UIScene, willConnectTo session: UISceneSession,
    options connectionOptions: UIScene.ConnectionOptions
  ) {
    guard let windowScene = scene as? UIWindowScene else { return }
    printer.command = { [weak self] in self?.command($0) }
    printer.send = { [weak self] in self?.begin($0) }
    printer.quit = { [weak self] in self?.quit() }
    snapshot()
    let vc = UIHostingController(rootView: PrintScreen(printer: printer))
    let win = UIWindow(windowScene: windowScene)
    win.rootViewController = vc
    win.makeKeyAndVisible()
    window = win
  }

  func sceneDidBecomeActive(_ scene: UIScene) {
    if job == nil { snapshot() }
  }

  func sceneDidDisconnect(_ scene: UIScene) {
    finish("已断开")
  }

  // LiveContainer runs guest apps in its own process; this URL switches back to its app list.
  private func returnToLiveContainer(from vc: UIViewController) {
    let schemes = ["livecontainer", "livecontainer2", "livecontainer3"]
    func attempt(_ index: Int) {
      guard index < schemes.count else {
        let alert = UIAlertController(
          title: "无法返回 LiveContainer", message: "请从系统多任务切换，或在 LiveContainer 中重新打开。",
          preferredStyle: .alert)
        alert.addAction(UIAlertAction(title: "知道了", style: .default))
        vc.present(alert, animated: true)
        return
      }
      guard let url = URL(string: "\(schemes[index])://livecontainer-launch?bundle-name=ui") else {
        attempt(index + 1)
        return
      }
      UIApplication.shared.open(url, options: [:]) { success in
        guard !success else { return }
        DispatchQueue.main.async { attempt(index + 1) }
      }
    }
    attempt(0)
  }

  func quit() {
    guard let vc = window?.rootViewController else { return }
    if job != nil {
      let busyAlert = UIAlertController(
        title: "正在打印", message: "请等待当前打印完成后再退出。", preferredStyle: .alert)
      busyAlert.addAction(UIAlertAction(title: "知道了", style: .default))
      vc.present(busyAlert, animated: true)
      return
    }
    let alert = UIAlertController(
      title: "退出口袋打印？", message: "当前草稿不会保存，将返回 LiveContainer。", preferredStyle: .alert)
    alert.addAction(UIAlertAction(title: "取消", style: .cancel))
    alert.addAction(
      UIAlertAction(title: "退出", style: .destructive) { [weak self] _ in
        guard let self = self, self.job == nil else { return }
        self.finish("已断开")
        self.central = nil
        self.returnToLiveContainer(from: vc)
      })
    vc.present(alert, animated: true)
  }
  func begin(_ data: Data) {
    guard job == nil else { return }
    printer.busy = true
    job = data
    pos = 0
    if let p = device, p.state == .connected, tx != nil {
      timer?.invalidate()
      ready(p)
      return
    }
    if saved.isEmpty && !data.isEmpty {
      finish("请先添加打印机")
      return
    }
    found.removeAll()
    device = nil
    tx = nil
    stage("正在初始化蓝牙", "蓝牙初始化超时，请检查 LC 的蓝牙权限")
    if let c = central {
      centralManagerDidUpdateState(c)
    } else {
      central = CBCentralManager(delegate: self, queue: nil)
    }
  }

  func stage(_ message: String, _ timeout: String) {
    event(["stage", message])
    deadline(15, timeout)
  }

  func deadline(_ interval: Double = 15, _ message: String = "连接超时，请检查打印机与出纸情况") {
    timer?.invalidate()
    timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
      self?.finish(message)
    }
  }

  private let prefs = UserDefaults.standard
  private var saved: String { prefs.string(forKey: "pp.id") ?? "" }
  private var found = [String: CBPeripheral]()
  private var quick = false
  private var idle: Int { prefs.object(forKey: "pp.idle") as? Int ?? 5 }

  private func event(_ values: [String]) {
    printer.receive(values)
  }
  private func snapshot() {
    let live = device?.state == .connected && tx != nil
    event([
      "state", saved, prefs.string(forKey: "pp.model") ?? "",
      prefs.string(forKey: "pp.alias") ?? "",
      prefs.string(forKey: "pp.time") ?? "", String(idle), live ? "1" : "0",
    ])
  }
  private func command(_ cmd: String) {
    if cmd == "state" {
      snapshot()
      return
    }
    if cmd == "cancel", job?.isEmpty == true {
      finish("已取消")
      return
    }
    if cmd.hasPrefix("pick:"), job?.isEmpty == true, device == nil,
      let p = found[String(cmd.dropFirst(5))]
    {
      connect(p, via: "手动选择", name: p.name)
      return
    }
    guard job == nil else { return }
    if cmd == "forget" {
      for k in ["id", "model", "alias", "time"] { prefs.removeObject(forKey: "pp." + k) }
      finish("已解除绑定")
      return
    }
    if cmd == "disconnect" {
      finish("已断开")
      return
    }
    if cmd.hasPrefix("alias:") {
      prefs.set(String(cmd.dropFirst(6).prefix(32)), forKey: "pp.alias")
    }
    if cmd.hasPrefix("idle:"), let value = Int(cmd.dropFirst(5)), [1, 5, 15, 30].contains(value) {
      prefs.set(value, forKey: "pp.idle")
      if tx != nil { deadline(Double(idle * 60), "空闲已断开") }
    }
    snapshot()
  }
  func finish(_ message: String, keep: Bool = false) {
    timer?.invalidate()
    quick = false
    if central?.state == .poweredOn { central?.stopScan() }
    found.removeAll()
    if !keep {
      if let d = device, central?.state == .poweredOn { central?.cancelPeripheralConnection(d) }
      device = nil
      tx = nil
    } else {
      deadline(Double(idle * 60), "空闲已断开")
    }
    job = nil
    snapshot()
    event(["done", message])
  }
  func centralManagerDidUpdateState(_ c: CBCentralManager) {
    if c.state != .poweredOn && device != nil {
      finish("蓝牙连接已断开")
      return
    }
    guard job != nil else { return }
    switch c.state {
    case .poweredOn:
      guard device == nil else { return }
      let devices = c.retrieveConnectedPeripherals(withServices: [service, CBUUID(string: "AF30")])
      if let id = UUID(uuidString: saved) {
        if let p = devices.first(where: { $0.identifier == id })
          ?? c.retrievePeripherals(withIdentifiers: [id]).first
        {
          connect(p, via: "快速重连", name: p.name)
          quick = true
          timer?.invalidate()
          timer = Timer.scheduledTimer(withTimeInterval: 5, repeats: false) { [weak self] _ in
            self?.fallback()
          }
          return
        }
      }
      for p in devices { candidate(p, p.name) }
      if device == nil { scan(false) }
    case .unknown, .resetting: break
    default: finish("请开启蓝牙并授权")
    }
  }
  private func fallback() {
    guard quick, job != nil else { return }
    quick = false
    if let p = device { central?.cancelPeripheralConnection(p) }
    device = nil
    scan(false)
  }
  private func scan(_ broad: Bool) {
    guard let c = central, device == nil, job != nil else { return }
    c.stopScan()
    stage(saved.isEmpty ? "请选择附近的打印机" : "正在查找已绑定的打印机", "未找到打印机，请检查电源或解除其他连接")
    c.scanForPeripherals(withServices: broad ? nil : [service, CBUUID(string: "AF30")])
    if !broad {
      timer?.invalidate()
      timer = Timer.scheduledTimer(withTimeInterval: 3, repeats: false) { [weak self] _ in
        self?.scan(true)
      }
    }
  }
  private func candidate(_ p: CBPeripheral, _ name: String?) {
    let key = p.identifier.uuidString
    if !saved.isEmpty {
      if key == saved && device == nil { connect(p, via: "重新发现", name: name) }
    } else if found[key] == nil {
      found[key] = p
      event(["found", key, name ?? "蓝牙打印机"])
    }
  }
  func centralManager(
    _ c: CBCentralManager, didDiscover p: CBPeripheral,
    advertisementData ad: [String: Any], rssi RSSI: NSNumber
  ) {
    guard job != nil, device == nil else { return }
    let name = ad[CBAdvertisementDataLocalNameKey] as? String ?? p.name
    let services = ad[CBAdvertisementDataServiceUUIDsKey] as? [CBUUID] ?? []
    if p.identifier.uuidString == saved || name?.uppercased().contains("XFPT") == true
      || services.contains(service) || services.contains(CBUUID(string: "AF30"))
    {
      candidate(p, name)
    }
  }

  func connect(_ p: CBPeripheral, via route: String, name: String?) {
    source = route
    let cleaned = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
    peerName = cleaned.isEmpty ? "蓝牙打印机" : cleaned
    central?.stopScan()
    device = p
    p.delegate = self
    stage("\(route) · 正在连接 \(peerName)", "已发现 \(peerName)，建立连接超时")
    central?.connect(p)
  }

  func centralManager(_ central: CBCentralManager, didConnect p: CBPeripheral) {
    guard device === p else { return }
    quick = false
    if let name = p.name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
      peerName = name.trimmingCharacters(in: .whitespacesAndNewlines)
    }
    stage("已连接 · 正在查找打印服务", "已连接，查询打印服务超时")
    p.discoverServices([service])
  }
  func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?)
  {
    if device === p { if quick { fallback() } else { finish("连接失败") } }
  }
  func centralManager(
    _ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?
  ) {
    if device === p { finish(job == nil ? "打印机已断开" : "连接中断，请检查出纸") }
  }
  func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
    guard device === p else { return }
    guard let s = p.services?.first(where: { $0.uuid == service }) else {
      finish("未发现打印服务")
      return
    }
    stage("正在检查可写打印接口", "已找到打印服务，查询可写接口超时")
    p.discoverCharacteristics(nil, for: s)
  }
  func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
    guard device === p else { return }
    let chars = s.characteristics ?? []
    tx = chars.first(where: { $0.uuid == output && $0.properties.contains(.write) })
    guard tx != nil else {
      finish("未发现可写 FF02 接口")
      return
    }
    prefs.set(p.identifier.uuidString, forKey: "pp.id")
    prefs.set(peerName, forKey: "pp.model")
    prefs.set(String(Int(Date().timeIntervalSince1970)), forKey: "pp.time")
    snapshot()
    ready(p)
  }
  private func ready(_ p: CBPeripheral) {
    if job?.isEmpty == true {
      finish("连接成功 · " + peerName, keep: true)
      return
    }
    stage("正在发送打印数据", "写入超时，请先检查出纸")
    send(p)
  }
  // Wait for the printer to rasterize the last block before releasing BLE.
  func settleDelay(_ bytes: Int) -> Double {
    let block = 240 * 48
    let blocks = max(1, (bytes + block - 1) / block)
    return Double(min(15, max(5, blocks * 3)))
  }
  func send(_ p: CBPeripheral) {
    guard device === p, let data = job, let c = tx else { return }
    if pos == data.count {
      timer?.invalidate()
      timer = Timer.scheduledTimer(withTimeInterval: settleDelay(data.count), repeats: false) {
        [weak self] _ in
        self?.finish("数据已发送，请检查出纸", keep: true)
      }
      return
    }
    deadline(15, "等待写入确认超时，请先检查出纸")
    let end = min(pos + min(100, p.maximumWriteValueLength(for: .withResponse)), data.count)
    p.writeValue(data.subdata(in: pos..<end), for: c, type: .withResponse)
    pos = end
  }
  func peripheral(
    _ p: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?
  ) {
    guard device === p else { return }
    if error != nil {
      finish("写入失败，请检查出纸")
      return
    }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.02) { self.send(p) }
  }
}
