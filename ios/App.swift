import UIKit
import UniformTypeIdentifiers
import WebKit
import CoreBluetooth

@main
class App: UIResponder, UIApplicationDelegate {
    func application(_ application: UIApplication,
                     configurationForConnecting session: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        let config = UISceneConfiguration(name: "PocketLabel", sessionRole: session.role)
        config.delegateClass = LabelScene.self
        return config
    }
}

final class LabelScene: UIResponder, UIWindowSceneDelegate, WKScriptMessageHandler, CBCentralManagerDelegate, CBPeripheralDelegate {
    var window: UIWindow?
    private var pdfDocument: CGPDFDocument?
    private var pdfID = 0
    private let pdfQueue = DispatchQueue(label: "PocketLabel.PDF")
    let web = WKWebView()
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

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession,
               options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        let vc = UIViewController()
        vc.view.backgroundColor = .white
        vc.view.addSubview(web)
        web.translatesAutoresizingMaskIntoConstraints = false
        let guide = vc.view.safeAreaLayoutGuide
        NSLayoutConstraint.activate([web.topAnchor.constraint(equalTo: guide.topAnchor),
            web.bottomAnchor.constraint(equalTo: guide.bottomAnchor),
            web.leadingAnchor.constraint(equalTo: guide.leadingAnchor),
            web.trailingAnchor.constraint(equalTo: guide.trailingAnchor)])
        web.configuration.userContentController.add(self, name: "printJob")
        web.configuration.userContentController.add(self, name: "pdf")
        web.configuration.userContentController.add(self, name: "quit")
        if let url = Bundle.main.url(forResource: "index", withExtension: "html", subdirectory: "web") {
            web.loadFileURL(url, allowingReadAccessTo: url.deletingLastPathComponent())
        } else {
            web.loadHTMLString("<h1>口袋打印 · 未找到界面资源，请重新导入完整安装包。</h1>", baseURL: nil)
        }
        let win = UIWindow(windowScene: windowScene)
        win.rootViewController = vc
        win.makeKeyAndVisible()
        window = win
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        web.configuration.userContentController.removeScriptMessageHandler(forName: "printJob")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "pdf")
        web.configuration.userContentController.removeScriptMessageHandler(forName: "quit")
        pdfID += 1
        pdfDocument = nil
        if job != nil { finish("已断开") }
    }

    // LiveContainer runs guest apps in its own process; this URL switches back to its app list.
    private func returnToLiveContainer(from vc: UIViewController) {
        let schemes = ["livecontainer", "livecontainer2", "livecontainer3"]
        func attempt(_ index: Int) {
            guard index < schemes.count else {
                let alert = UIAlertController(title: "无法返回 LiveContainer", message: "请从系统多任务切换，或在 LiveContainer 中重新打开。", preferredStyle: .alert)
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

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if message.name == "quit" {
            guard message.frameInfo.isMainFrame, web.url?.isFileURL == true,
                  let vc = window?.rootViewController else { return }
            if job != nil {
                let busyAlert = UIAlertController(title: "正在打印", message: "请等待当前打印完成后再退出。", preferredStyle: .alert)
                busyAlert.addAction(UIAlertAction(title: "知道了", style: .default))
                vc.present(busyAlert, animated: true)
                return
            }
            let alert = UIAlertController(title: "退出口袋打印？", message: "当前草稿不会保存，将返回 LiveContainer。", preferredStyle: .alert)
            alert.addAction(UIAlertAction(title: "取消", style: .cancel))
            alert.addAction(UIAlertAction(title: "退出", style: .destructive) { [weak self] _ in
                guard let self = self, self.job == nil else { return }
                self.pdfID += 1
                self.pdfDocument = nil
                self.central = nil
                self.returnToLiveContainer(from: vc)
            })
            vc.present(alert, animated: true)
            return
        }
        if message.name == "pdf" {
            if message.frameInfo.isMainFrame, web.url?.isFileURL == true, job == nil,
               let args = message.body as? [Int], args.count == 2 {
                pdfRequest(args[0], args[1])
            }
            return
        }
        guard message.frameInfo.isMainFrame, web.url?.isFileURL == true, job == nil,
              let text = message.body as? String, text.count < 270000,
              let data = (text == "probe" ? Data() : Data(base64Encoded: text)) else { return }
        job = data
        pos = 0
        stage("正在初始化蓝牙", "蓝牙初始化超时，请检查 LC 的蓝牙权限")
        if let c = central { centralManagerDidUpdateState(c) }
        else { central = CBCentralManager(delegate: self, queue: nil) }
    }

    func jsQuote(_ text: String) -> String {
        text.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "'", with: "\\'")
            .replacingOccurrences(of: "\n", with: "\\n")
            .replacingOccurrences(of: "\r", with: "\\r")
    }

    func stage(_ message: String, _ timeout: String) {
        NSLog("PocketLabelBLE %@", message)
        web.evaluateJavaScript("report('\(jsQuote(message))',false)")
        deadline(15, timeout)
    }

    func deadline(_ interval: Double = 15, _ message: String = "连接超时，请检查打印机与出纸情况") {
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: false) { [weak self] _ in
            self?.finish(message)
        }
    }

    func finish(_ message: String) {
        timer?.invalidate()
        NSLog("PocketLabelBLE %@", message)
        central?.stopScan()
        if let d = device { central?.cancelPeripheralConnection(d) }
        device = nil
        job = nil
        tx = nil
        web.evaluateJavaScript("report('\(jsQuote(message))',true)")
    }

    func centralManagerDidUpdateState(_ central: CBCentralManager) {
        guard job != nil else { return }
        switch central.state {
        case .poweredOn:
            guard device == nil else { return }
            let connected = central.retrieveConnectedPeripherals(withServices: [service])
            if connected.count > 1 { finish("有多台蓝牙打印机已连接，请只保留一台"); return }
            if let p = connected.first {
                connect(p, via: "系统已连接", name: p.name)
            } else {
                stage("正在扫描蓝牙打印机", "未发现支持打印服务的蓝牙打印机，请确认打印机已开启，并先在官方 App 断开")
                central.scanForPeripherals(withServices: [service], options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
            }
        case .unknown, .resetting: break
        default: finish("请开启蓝牙并授权")
        }
    }

    func centralManager(_ central: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        guard job != nil, device == nil else { return }
        connect(p, via: "蓝牙扫描", name: advertisementData[CBAdvertisementDataLocalNameKey] as? String ?? p.name)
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
        if let name = p.name, !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            peerName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        stage("已连接 · 正在查找打印服务", "已连接，查询打印服务超时")
        p.discoverServices([service])
    }
    func centralManager(_ central: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        if device === p { finish("连接失败") }
    }
    func centralManager(_ central: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        if device === p { finish("连接中断，请检查出纸") }
    }
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        guard device === p else { return }
        guard let s = p.services?.first(where: {$0.uuid == service}) else { finish("未发现打印服务"); return }
        stage("正在检查可写打印接口", "已找到打印服务，查询可写接口超时")
        p.discoverCharacteristics(nil, for: s)
    }
    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        guard device === p else { return }
        let chars = s.characteristics ?? []
        tx = chars.first(where: {$0.uuid == output && $0.properties.contains(.write)})
            ?? chars.first(where: {$0.properties.contains(.write)})
        if tx == nil { finish("未发现可写打印接口"); return }
        if job?.isEmpty == true {
            finish("测试通过 · \(peerName) · \(source) · 可写，未发打印数据，已释放本次连接")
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
            deadline(settleDelay(data.count), "数据已发送，请检查出纸")
            return
        }
        deadline(15, "等待写入确认超时，请先检查出纸")
        let end = min(pos + min(100,p.maximumWriteValueLength(for: .withResponse)),data.count)
        p.writeValue(data.subdata(in: pos..<end), for: c, type: .withResponse)
        pos = end
    }
    func peripheral(_ p: CBPeripheral, didWriteValueFor characteristic: CBCharacteristic, error: Error?) {
        guard device === p else { return }
        if error != nil { finish("写入失败，请检查出纸"); return }
        DispatchQueue.main.asyncAfter(deadline: .now()+0.02) { self.send(p) }
    }
}

extension LabelScene: UIDocumentPickerDelegate {
    private func pdfRequest(_ page: Int, _ id: Int) {
        pdfID = id
        if page <= 0 {
            pdfDocument = nil
            guard page == 0 else { return }
            let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.pdf], asCopy: true)
            picker.delegate = self
            window?.rootViewController?.present(picker, animated: true)
        } else if let doc = pdfDocument {
            renderPDF(doc, page, id)
        } else { pdfReply(id, 0) }
    }

    func documentPickerWasCancelled(_ controller: UIDocumentPickerViewController) {
        pdfReply(pdfID, nil)
    }

    func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
        guard let url = urls.first else { pdfReply(pdfID, nil); return }
        let id = pdfID
        pdfQueue.async {
            guard let doc = CGPDFDocument(url as CFURL), doc.isUnlocked, doc.numberOfPages > 0 else {
                DispatchQueue.main.async { self.pdfReply(id, 0) }
                return
            }
            DispatchQueue.main.async {
                guard id == self.pdfID else { return }
                self.pdfDocument = doc
                self.renderPDF(doc, 1, id)
            }
        }
    }

    private func pdfReply(_ id: Int, _ pages: Int?, _ payload: String = "") {
        guard id == pdfID else { return }
        let count = pages.map(String.init) ?? "null"
        web.evaluateJavaScript("pdfResult(\(id),\(count),'\(payload)')")
    }

    private func renderPDF(_ doc: CGPDFDocument, _ index: Int, _ id: Int) {
        pdfQueue.async {
            guard index > 0, index <= doc.numberOfPages, let page = doc.page(at: index) else {
                DispatchQueue.main.async { self.pdfReply(id, 0) }
                return
            }
            let size = page.getBoxRect(.cropBox).size
            let rotated = page.rotationAngle % 180 != 0
            let ratio = rotated ? size.width / size.height : size.height / size.width
            guard ratio > 0, ratio.isFinite else {
                DispatchQueue.main.async { self.pdfReply(id, 0) }
                return
            }
            let height = min(3600, max(1, (384 * ratio).rounded()))
            let rect = CGRect(x: 0, y: 0, width: 384, height: height)
            let format = UIGraphicsImageRendererFormat()
            format.scale = 1
            format.opaque = true
            let png = UIGraphicsImageRenderer(size: rect.size, format: format).pngData { renderer in
                let cg = renderer.cgContext
                cg.setFillColor(UIColor.white.cgColor)
                cg.fill(rect)
                cg.translateBy(x: 0, y: height)
                cg.scaleBy(x: 1, y: -1)
                cg.concatenate(page.getDrawingTransform(.cropBox, rect: rect, rotate: 0, preserveAspectRatio: true))
                cg.drawPDFPage(page)
            }
            let count = doc.numberOfPages
            let payload = png.base64EncodedString()
            DispatchQueue.main.async { self.pdfReply(id, count, payload) }
        }
    }
}
