import PhotosUI
import SwiftUI
import UniformTypeIdentifiers

final class Printer: ObservableObject {
  @Published var state = ["state", "", "", "", "", "5", "0"]
  @Published var status = ""
  @Published var busy = false
  @Published var found = [String: String]()
  var live: Bool { state[6] == "1" }
  var bound: Bool { !state[1].isEmpty }
  var command: (String) -> Void = { _ in }
  var send: (Data) -> Void = { _ in }
  var quit: () -> Void = {}
  func receive(_ e: [String]) {
    switch e[0] {
    case "state": state = e
    case "stage": status = e[1]
    case "found": found[e[1]] = e[2]
    case "done":
      status = e[1]
      busy = false
      found.removeAll()
    default: break
    }
  }
}

private let green = Color(red: 0, green: 0.404, blue: 0.337)
private let sub = Color(red: 0.35, green: 0.44, blue: 0.42)
private let pale = Color(red: 0.93, green: 0.96, blue: 0.95)
private let borders = ["裁切虚线", "细实线", "粗实线", "双线框", "点线框", "圆角框", "四角定位", "无边框"]
private let alignments = ["靠左", "居中", "靠右"]
private let levels = ["轻", "适中", "浓"]
private let titles = ["文档打印", "照片打印", "打印模板"]
private let hints = ["本地 PDF、Word 文档", "相册照片、截图和图片", "自定义文本、分格打印"]

extension View {
  fileprivate func panel() -> some View {
    frame(maxWidth: .infinity).padding(16).background(
      Color.white, in: RoundedRectangle(cornerRadius: 20))
  }
  fileprivate func chip(_ active: Bool = false) -> some View {
    font(.subheadline.bold()).padding(.horizontal, 11).frame(minHeight: 42)
      .foregroundColor(active ? .white : green).background(
        active ? green : pale, in: RoundedRectangle(cornerRadius: 12))
  }
}
private func select(_ title: String, _ items: [String], _ value: Binding<Int>, offset: Int = 0)
  -> some View
{
  HStack {
    Text(title)
    Spacer()
    Menu {
      ForEach(items.indices, id: \.self) { i in
        Button(items[i]) { value.wrappedValue = i - offset }
      }
    } label: {
      Text(items[value.wrappedValue + offset] + " ▾").chip()
    }
  }
}
private struct Numeric: View {
  let title: String
  @Binding var value: Int
  let range: ClosedRange<Int>
  @State private var edit = ""
  @FocusState private var focused: Bool
  init(_ title: String, _ value: Binding<Int>, _ range: ClosedRange<Int>) {
    self.title = title
    _value = value
    self.range = range
  }
  var step: Bool { title == "每行枚数" || title == "行数" || title.hasPrefix("当前页") }
  var body: some View {
    HStack {
      Text(title).font(.subheadline)
      Spacer()
      if step { Button("−") { value = max(range.lowerBound, value - 1) }.chip() }
      TextField(title, text: $edit).keyboardType(.numberPad).focused($focused)
        .multilineTextAlignment(.center).frame(width: step ? 55 : 80, height: 40).foregroundColor(
          green
        ).background(pale, in: RoundedRectangle(cornerRadius: 11))
        .onAppear { edit = String(value) }
        .onChange(of: value) { edit = String($0) }
        .onChange(of: edit) { if let n = Int($0), range.contains(n), n != value { value = n } }
        .onChange(of: focused) { if !$0 { edit = String(value) } }
      if step { Button("+") { value = min(range.upperBound, value + 1) }.chip() }
    }
  }
}
private struct Manager: View {
  @ObservedObject var p: Printer
  @State private var alias = ""
  @State private var forget = false
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      if p.bound {
        Text("蓝牙名称  " + p.state[2])
        Text("设备标识  " + p.state[1]).font(.caption).textSelection(.enabled)
        if let time = Double(p.state[4]) {
          Text("上次连接  " + Date(timeIntervalSince1970: time).formatted())
        }
        HStack {
          TextField("设备别名", text: $alias).textFieldStyle(.roundedBorder)
          Button("保存名称") { p.command("alias:" + alias.trimmingCharacters(in: .whitespaces)) }.chip()
        }.onAppear { alias = p.state[3] }
        HStack {
          Text("空闲断开")
          Spacer()
          Menu(p.state[5] + " 分钟") {
            ForEach(["1", "5", "15", "30"], id: \.self) { n in
              Button(n + " 分钟") { p.command("idle:" + n) }
            }
          }.chip()
        }
      }
      if p.busy {
        Button("取消连接") { p.command("cancel") }.chip()
      } else {
        Button(p.live ? "测试连接" : p.bound ? "连接打印机" : "扫描附近设备") { p.send(Data()) }.chip(true)
        if p.live { Button("断开连接") { p.command("disconnect") }.chip() }
        if p.bound {
          Button("解除绑定") { forget = true }.chip().alert("确认解除绑定？", isPresented: $forget) {
            Button("解除", role: .destructive) { p.command("forget") }
            Button("取消", role: .cancel) {}
          }
        }
      }
      ForEach(p.found.keys.sorted(), id: \.self) { id in
        Button((p.found[id] ?? "") + "  " + String(id.suffix(8)) + " ›") {
          p.found.removeAll()
          p.command("pick:" + id)
        }.chip()
      }
    }.panel()
  }
}

private struct Home: View {
  @ObservedObject var p: Printer
  let connect: () -> Void
  let open: (Int) -> Void
  var body: some View {
    VStack(alignment: .leading, spacing: 14) {
      Button(action: connect) {
        HStack(spacing: 0) {
          VStack(alignment: .leading, spacing: 9) {
            Text("蓝牙打印机").font(.subheadline)
            Text(!p.bound ? "添加打印机" : p.state[3].isEmpty ? p.state[2] : p.state[3])
              .font(.system(size: 30, weight: .bold)).minimumScaleFactor(0.65).lineLimit(2)
            Text(p.live ? "已连接 · 查看详情 ›" : p.bound ? "未连接 · 点击重连 ›" : "点击扫描附近设备 ›").font(.caption)
          }.frame(maxWidth: .infinity, alignment: .leading).padding(.leading, 18)
          Image("machine").resizable().scaledToFit().frame(maxWidth: 180)
        }.frame(height: 170).foregroundColor(Color(red: 0.05, green: 0.31, blue: 0.26))
          .background(
            LinearGradient(
              colors: [
                Color(red: 0.79, green: 0.93, blue: 0.89),
                Color(red: 0.89, green: 0.98, blue: 0.85),
                Color(red: 0.66, green: 0.87, blue: 0.79),
              ], startPoint: .topLeading, endPoint: .bottomTrailing),
            in: RoundedRectangle(cornerRadius: 24))
      }
      Text("选择打印类型").font(.headline).padding(.top, 12)
      VStack(spacing: 0) {
        ForEach(titles.indices, id: \.self) { i in
          if i > 0 { Divider() }
          Button {
            open(i)
          } label: {
            HStack(spacing: 16) {
              Image(["docs", "photos", "templates"][i]).resizable().frame(width: 54, height: 54)
              VStack(alignment: .leading, spacing: 4) {
                Text(titles[i]).font(.headline)
                Text(hints[i]).font(.subheadline).foregroundColor(sub)
              }
              Spacer()
              Image(systemName: "chevron.right").foregroundColor(sub)
            }.padding(.vertical, 21).contentShape(Rectangle())
          }
        }
      }.padding(.horizontal, 18).background(.white, in: RoundedRectangle(cornerRadius: 22))
      Button("退出", action: p.quit).frame(maxWidth: .infinity, minHeight: 44).foregroundColor(sub)
      Text("PocketPrint  ·  v0.3.0").font(.caption).foregroundColor(sub).frame(maxWidth: .infinity)
    }
  }
}

private struct GridEditor: View {
  @Binding var d: Draft
  @State private var multi = false
  @State private var selected: Set<Int> = [0]
  @State private var fill = ""
  var rows: Int { d.cells.count / d.cols }
  func resize(_ cols: Int, _ rows: Int) {
    var next = d
    next.cols = cols
    let count = cols * rows
    next.cells =
      Array(d.cells.prefix(count))
      + Array(repeating: Cell(border: d.border), count: max(0, count - d.cells.count))
    selected = selected.filter { $0 < count }
    if selected.isEmpty { selected = [0] }
    d = next
  }
  func field<T>(_ path: WritableKeyPath<Cell, T>) -> Binding<T> {
    Binding(
      get: { d.cells[selected.min() ?? 0][keyPath: path] },
      set: { value in
        var next = d
        for i in selected { next.cells[i][keyPath: path] = value }
        d = next
      })
  }
  func load(_ values: [String]) {
    var next = d
    for i in next.cells.indices { next.cells[i].text = i < values.count ? values[i] : "" }
    d = next
  }
  var tools: some View {
    VStack(spacing: 10) {
      HStack {
        Text("分格打印").bold()
        Spacer()
        Text("\(d.cols) × \(rows)").foregroundColor(sub).font(.caption)
      }
      Numeric("每行枚数", Binding(get: { d.cols }, set: { resize($0, rows) }), 1...min(8, 1000 / rows))
      Numeric("行数", Binding(get: { rows }, set: { resize(d.cols, $0) }), 1...(1000 / d.cols))
      Toggle("打印边框", isOn: $d.borders)
      select(
        "边框风格", borders,
        Binding(
          get: { d.border },
          set: { v in
            var next = d
            next.border = v
            next.borders = v != 7
            for i in next.cells.indices { next.cells[i].border = v }
            d = next
          }))
      HStack {
        Button("多选") {
          multi.toggle()
          if !multi { selected = [selected.min() ?? 0] }
        }.chip(multi)
        Button("全选") {
          multi = true
          selected = Set(d.cells.indices)
        }.chip()
        Button("取消") { selected = [] }.chip()
      }
      HStack {
        Button("示例") { load(sample) }.chip()
        Button("螺丝套装") { load(kit) }.chip()
        Button("清空") { load([]) }.chip()
      }
      ScrollView {
        LazyVGrid(
          columns: Array(repeating: GridItem(.flexible(minimum: 1), spacing: 4), count: d.cols),
          spacing: 4
        ) {
          ForEach(d.cells.indices, id: \.self) { i in
            Button {
              if !multi {
                selected = [i]
              } else if selected.contains(i) {
                selected.remove(i)
              } else {
                selected.insert(i)
              }
            } label: {
              Text(d.cells[i].text.isEmpty ? String(i + 1) : d.cells[i].text).lineLimit(1).font(
                .caption
              )
              .frame(maxWidth: .infinity, minHeight: 44).foregroundColor(
                selected.contains(i) ? .white : green
              )
              .background(
                selected.contains(i) ? green : pale, in: RoundedRectangle(cornerRadius: 7))
            }
          }
        }
      }.frame(height: min(260, CGFloat(rows * 48)))
    }.panel()
  }
  var body: some View {
    tools
    if let index = selected.min(), d.cells.indices.contains(index) {
      VStack(spacing: 10) {
        Text(multi ? "已选 \(selected.count) 格" : "第 \(index+1) 格").bold()
        TextField(
          "标签文字",
          text: Binding(
            get: { multi ? fill : field(\.text).wrappedValue },
            set: { s in
              if multi {
                fill = String(s.prefix(32))
              } else {
                field(\.text).wrappedValue = String(s.prefix(32))
              }
            })
        ).textFieldStyle(.roundedBorder)
        if multi { Button("批量填入选中格") { field(\.text).wrappedValue = fill }.chip() }
        Numeric("字号 px", field(\.size), 8...100)
        Numeric("字符间距 px", field(\.gap), 0...16)
        select("对齐", alignments, field(\.align))
        select("浓度", levels, field(\.density), offset: 1)
        select(
          "笔画", ["粗体", "细体"],
          Binding(
            get: { field(\.bold).wrappedValue ? 0 : 1 },
            set: { field(\.bold).wrappedValue = $0 == 0 }))
        select("边框", borders, field(\.border))
        select(
          "排列", ["横排", "竖排"],
          Binding(
            get: { field(\.vertical).wrappedValue ? 1 : 0 },
            set: { field(\.vertical).wrappedValue = $0 == 1 }))
        select("旋转", ["0°", "90°", "180°", "270°"], field(\.rotation))
      }.panel()
    }
  }
}

private struct Photos: UIViewControllerRepresentable {
  let result: (NSItemProvider?) -> Void
  func makeCoordinator() -> Delegate { Delegate(result) }
  final class Delegate: NSObject, PHPickerViewControllerDelegate {
    let result: (NSItemProvider?) -> Void
    init(_ result: @escaping (NSItemProvider?) -> Void) { self.result = result }
    func picker(_ picker: PHPickerViewController, didFinishPicking results: [PHPickerResult]) {
      result(results.first?.itemProvider)
    }
  }
  func makeUIViewController(context: Context) -> PHPickerViewController {
    var config = PHPickerConfiguration()
    config.filter = .images
    let picker = PHPickerViewController(configuration: config)
    picker.delegate = context.coordinator
    return picker
  }
  func updateUIViewController(_ controller: PHPickerViewController, context: Context) {}
}

private final class Editor: ObservableObject {
  @Published var draft = Draft() { didSet { refresh() } }
  @Published var source: Source? { didSet { refresh() } }
  @Published var preview: Preview?
  @Published var problem = ""
  @Published var loading = false
  private var revision = 0
  private let queue = DispatchQueue(label: "PocketLabel.render", qos: .userInitiated)
  private var pending: DispatchWorkItem?
  func change(_ mode: Mode) {
    source = nil
    draft.page = 1
    draft.dots = mode == .photo
    draft.mode = mode
  }
  func refresh() {
    revision += 1
    let id = revision
    let d = draft
    let src = source
    preview = nil
    problem = ""
    pending?.cancel()
    let work = DispatchWorkItem { [weak self] in
      let result = Result { try render(d, source: src) }
      DispatchQueue.main.async {
        guard let self = self, self.revision == id else { return }
        switch result {
        case .success(let page): self.preview = page
        case .failure(PrintError.empty): self.problem = d.mode == .grid ? "请填写标签或选择可打印的边框" : ""
        case .failure(PrintError.length): self.problem = "超出 4096 点，请减少行数或字号"
        case .failure: self.problem = "无法生成预览，请检查文件"
        }
      }
    }
    pending = work
    queue.asyncAfter(deadline: .now() + 0.1, execute: work)
  }
  func load(_ read: @escaping () throws -> Source) {
    loading = true
    draft.page = 1
    source = nil
    queue.async {
      let result = Result { try read() }
      DispatchQueue.main.async {
        self.loading = false
        switch result {
        case .success(let file): self.source = file
        case .failure: self.problem = "文件不可读，请检查格式和大小（图片、DOCX 限 25 MB）"
        }
      }
    }
  }
}

struct PrintScreen: View {
  @ObservedObject var printer: Printer
  @StateObject private var editor = Editor()
  @State private var category = -1
  @State private var manager = false
  @State private var picker = false
  @State private var photos = false
  @State private var confirm = false
  private var d: Draft { editor.draft }
  private var types: [UTType] {
    switch d.mode {
    case .pdf: return [.pdf]
    case .word: return [UTType(filenameExtension: "docx") ?? .data]
    default: return [.image]
    }
  }
  private func manage(_ scan: Bool) {
    guard !printer.busy, !editor.loading else { return }
    manager = true
    if scan && !printer.live { printer.send(Data()) }
  }
  private var header: some View {
    HStack {
      if category < 0 && !manager {
        Image("brand").resizable().frame(width: 35, height: 35)
        Text("口袋打印").font(.system(size: 23, weight: .bold))
      } else {
        Button {
          if manager {
            if printer.busy { printer.command("cancel") }
            manager = false
          } else if !printer.busy && !editor.loading {
            category = -1
            editor.change(.text)
          }
        } label: {
          Image(systemName: "chevron.left")
          Text(manager ? "设备管理" : titles[category]).font(.headline)
        }
      }
      Spacer()
      if !manager {
        Button(printer.live ? "● 已连接" : "● 设备管理") { manage(false) }
          .font(.subheadline.bold()).padding(12).background(pale, in: Capsule()).foregroundColor(
            printer.live ? green : sub)
      }
    }.frame(minHeight: 60)
  }
  private var filePanel: some View {
    VStack(spacing: 12) {
      if d.mode == .text {
        HStack {
          Text("打印内容").bold()
          Spacer()
          Text("\(d.text.count) / 3000").font(.caption)
        }
        TextEditor(
          text: Binding(
            get: { d.text },
            set: {
              editor.draft.text = String($0.prefix(3000))
              editor.draft.page = 1
            })
        )
        .frame(height: 91).padding(4).overlay(
          RoundedRectangle(cornerRadius: 10).stroke(pale, lineWidth: 2)
        )
        .overlay(alignment: .topLeading) {
          if d.text.isEmpty {
            Text("输入或粘贴文字，自动按纸宽换行").foregroundColor(sub).padding(10).allowsHitTesting(false)
          }
        }
        select("对齐方式", alignments, $editor.draft.align)
      } else {
        if let name = editor.source?.name { Text(name) }
        HStack {
          if d.mode == .photo { Button("系统相册") { photos = true }.chip() }
          Button("选择文件") { picker = true }.chip()
        }
        Text(
          d.mode == .word
            ? "DOCX 正文和表格文字按纸宽重排。保留原版式请转 PDF。"
            : d.mode == .pdf ? "按原版式缩至纸宽，每次仅打印当前页。" : "等比例缩放，支持系统可解码的图片。"
        ).font(.caption).foregroundColor(sub)
        if editor.loading { ProgressView() }
      }
      if d.mode == .text || d.mode == .word {
        Numeric(
          "正文字号",
          Binding(
            get: { d.size },
            set: {
              editor.draft.size = $0
              editor.draft.page = 1
            }), 16...48)
      } else {
        select(
          "图像模式", ["照片网点", "黑白文字"],
          Binding(get: { d.dots ? 0 : 1 }, set: { editor.draft.dots = $0 == 0 }))
      }
    }.panel()
  }
  @ViewBuilder private var controls: some View {
    VStack(spacing: 12) {
      Numeric("顶部留白 mm", $editor.draft.top, 0...20)
      Numeric("底部送纸 mm", $editor.draft.bottom, 0...20)
      if d.mode != .grid {
        select("浓度", levels, $editor.draft.density, offset: 1)
        Text("软件调节深浅，打印头加热功率保持不变。").font(.caption).foregroundColor(sub).frame(
          maxWidth: .infinity, alignment: .leading)
      }
    }.panel()
    if !editor.problem.isEmpty { Text(editor.problem).foregroundColor(sub) }
    if let page = editor.preview {
      if page.pages > 1 { Numeric("当前页 / \(page.pages)", $editor.draft.page, 1...page.pages) }
      HStack {
        Text("打印预览").bold()
        Spacer()
        Text(
          String(format: "第 %d 页 · 预计走纸 %.1f mm", d.page, page.image.size.height / 8)
            + (page.shrunk > 0 ? " · \(page.shrunk) 格自动缩小" : "")
        )
        .font(.caption).foregroundColor(sub)
      }
      GeometryReader { geo in
        ScrollView {
          Image(uiImage: page.image).resizable().interpolation(.none).scaledToFit().frame(
            width: geo.size.width)
        }.id(d.page)
      }.frame(height: min(246, page.image.size.height * 0.88))
        .padding(12).background(
          Color(red: 0.87, green: 0.91, blue: 0.89), in: RoundedRectangle(cornerRadius: 12))
    }
    Button {
      if printer.bound { confirm = true } else { manage(true) }
    } label: {
      Text(printer.busy ? "打印中…" : "连接并打印").bold().frame(maxWidth: .infinity, minHeight: 50)
        .foregroundColor(.white).background(green, in: RoundedRectangle(cornerRadius: 14))
    }.disabled(editor.preview == nil || printer.busy).opacity(editor.preview == nil ? 0.45 : 1)
    if !printer.status.isEmpty { Text(printer.status).foregroundColor(green) }
  }
  private var edit: some View {
    VStack(spacing: 14) {
      if category != 1 {
        HStack {
          ForEach(category == 0 ? [Mode.pdf, .word] : [Mode.text, .grid], id: \.self) { mode in
            Button {
              if mode != d.mode { editor.change(mode) }
            } label: {
              Text(mode.rawValue).font(.subheadline.bold()).frame(
                maxWidth: .infinity, minHeight: 40
              )
              .background(
                mode == d.mode ? Color.white : Color.clear, in: RoundedRectangle(cornerRadius: 11)
              )
              .foregroundColor(mode == d.mode ? green : sub)
            }
          }
        }.padding(4).background(
          Color(red: 0.89, green: 0.92, blue: 0.91), in: RoundedRectangle(cornerRadius: 14))
      }
      if d.mode == .grid { GridEditor(d: $editor.draft) } else { filePanel }
      controls
    }.disabled(editor.loading || printer.busy)
  }
  var body: some View {
    ScrollView {
      VStack(spacing: 14) {
        header
        if !printer.status.isEmpty { Text(printer.status).foregroundColor(green) }
        if manager {
          Manager(p: printer)
        } else if category < 0 {
          Home(
            p: printer, connect: { manage(true) },
            open: { i in
              category = i
              editor.change([Mode.pdf, .photo, .text][i])
            })
        } else {
          edit
        }
      }.padding(.horizontal, 19).padding(.vertical, 10).frame(maxWidth: 580)
    }.id(manager ? -2 : category)
      .background(Color(red: 0.96, green: 0.97, blue: 0.97).ignoresSafeArea())
      .foregroundColor(Color(red: 0.08, green: 0.19, blue: 0.18)).tint(green)
      .preferredColorScheme(.light).buttonStyle(.plain)
      .toolbar {
        ToolbarItemGroup(placement: .keyboard) {
          Spacer()
          Button("完成") {
            UIApplication.shared.sendAction(
              #selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
          }
        }
      }
      .alert("确认打印当前页？", isPresented: $confirm) {
        Button("取消", role: .cancel) {}
        Button("确认打印") { if let page = editor.preview { printer.send(page.bytes) } }
      } message: {
        Text("请确保打印机已开机并保持应用在前台。")
      }
      .fileImporter(isPresented: $picker, allowedContentTypes: types) { result in
        if case .success(let url) = result {
          let mode = d.mode
          editor.load { try Source.load(url, mode: mode) }
        }
      }
      .sheet(isPresented: $photos) {
        Photos { provider in
          photos = false
          guard let provider = provider else { return }
          editor.loading = true
          provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
            DispatchQueue.main.async {
              editor.load {
                guard let data = data else { throw PrintError.file }
                return try Source.photo(data, name: "相册照片")
              }
            }
          }
        }
      }
  }
}
