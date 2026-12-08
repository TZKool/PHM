import SwiftUI
import UIKit
import PhotosUI
import UniformTypeIdentifiers

@main
struct GeoStampApp: App {
    var body: some Scene {
        WindowGroup {
            EditorRoute()
        }
    }
}

// MARK: - 调色板（与安卓端一致）

extension Color {
    static let gsInk = Color(red: 0.043, green: 0.055, blue: 0.075)
    static let gsSurface1 = Color(red: 0.078, green: 0.098, blue: 0.133)
    static let gsSurface2 = Color(red: 0.114, green: 0.141, blue: 0.188)
    static let gsAccent = Color(red: 1.0, green: 0.769, blue: 0)
    static let gsAccentBlue = Color(red: 0.302, green: 0.639, blue: 1.0)
    static let gsTextMain = Color(red: 0.949, green: 0.961, blue: 0.976)
    static let gsTextDim = Color(red: 0.604, green: 0.647, blue: 0.710)
}

// MARK: - 编辑页

struct EditorRoute: View {
    @StateObject private var vm = EditorViewModel()

    @State private var pickerItem: PhotosPickerItem?
    @State private var showSettings = false
    @State private var showNote = false
    @State private var showManual = false
    @State private var showShare = false
    @State private var showFileImporter = false
    @State private var showProviderPicker = false
    @State private var noteDraft = ""
    @State private var latDraft = ""
    @State private var lngDraft = ""

    var body: some View {
        VStack(spacing: 0) {
            topBar
            canvas
            PanelTabs(panel: Binding(get: { vm.panel }, set: { vm.panel = $0 }))
            panelBox
        }
        .background(Color.gsInk)
        .preferredColorScheme(.dark)
        .onChange(of: pickerItem) { item in
            guard let item = item else { return }
            pickerItem = nil
            Diagnostics.log("pick.photos", "拿到相册条目")
            Task {
                if let data = try? await item.loadTransferable(type: Data.self) {
                    vm.loadPhoto(data)
                } else {
                    vm.message = "照片读取失败，换一张试试"
                    Diagnostics.log("pick.photos.fail", "loadTransferable 返回空")
                }
            }
        }
        .fileImporter(
            isPresented: $showFileImporter,
            allowedContentTypes: [.image],
            allowsMultipleSelection: false
        ) { result in
            switch result {
            case .success(let urls):
                guard let url = urls.first else { return }
                Diagnostics.log("pick.file", url.lastPathComponent)
                let scoped = url.startAccessingSecurityScopedResource()
                defer { if scoped { url.stopAccessingSecurityScopedResource() } }
                if let data = try? Data(contentsOf: url) {
                    vm.loadPhoto(data)
                } else {
                    vm.message = "文件读取失败，换一张试试"
                    Diagnostics.log("pick.file.fail", "Data(contentsOf:) 为空")
                }
            case .failure(let error):
                vm.message = "文件选择失败：\(error.localizedDescription)"
                Diagnostics.log("pick.file.error", error.localizedDescription)
            }
        }
        .alert("编辑备注", isPresented: $showNote) {
            TextField("长按水印可编辑备注", text: $noteDraft)
            Button("确定") { vm.setNote(noteDraft) }
            Button("取消", role: .cancel) {}
        }
        .alert("手动输入坐标", isPresented: $showManual) {
            TextField("纬度，如 39.9087", text: $latDraft)
                .keyboardType(.decimalPad)
            TextField("经度，如 116.3975", text: $lngDraft)
                .keyboardType(.decimalPad)
            Button("解析") { applyManual() }
            Button("取消", role: .cancel) {}
        } message: {
            Text("没有 GPS 的照片可以手动填坐标，用当前选中的解析服务查询地址")
        }
        .confirmationDialog("选择解析服务", isPresented: $showProviderPicker, titleVisibility: .visible) {
            ForEach(Providers.all) { p in
                Button(p.name + (vm.settings.providerId == p.id ? "（使用中）" : "")) {
                    vm.selectProvider(p.id)
                }
            }
            Button("取消", role: .cancel) {}
        } message: {
            Text("只调用你选中的这一家，不做多源融合、不做自动回退。")
        }
        .sheet(isPresented: $showSettings) {
            SettingsSheet(vm: vm)
        }
        .sheet(isPresented: $showShare) {
            if let url = vm.lastExportURL {
                ActivityView(items: [url])
            }
        }
        .overlay(alignment: .bottom) {
            if let msg = vm.message {
                Text(msg)
                    .font(.system(size: 12))
                    .foregroundColor(Color.gsTextMain)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 9)
                    .background(Color.gsSurface1, in: Capsule())
                    .overlay(Capsule().strokeBorder(Color.gsSurface2))
                    .padding(.bottom, 14)
                    .onTapGesture { vm.dismissMessage() }
                    .transition(.opacity)
                    .task(id: msg) {
                        try? await Task.sleep(nanoseconds: 4_000_000_000)
                        vm.dismissMessage()
                    }
            }
        }
    }

    // MARK: 顶栏

    private var topBar: some View {
        HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text("经纬水印")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundColor(Color.gsTextMain)
                Text(vm.template?.name ?? "经纬水印")
                    .font(.system(size: 11))
                    .foregroundColor(Color.gsTextDim)
                    .lineLimit(1)
            }
            Spacer(minLength: 0)
            PhotosPicker(selection: $pickerItem, matching: .images) {
                Image(systemName: "photo.badge.plus")
                    .foregroundColor(Color.gsTextMain)
            }
            Button { showFileImporter = true } label: {
                Image(systemName: "folder")
                    .foregroundColor(Color.gsTextMain)
            }
            Button { showSettings = true } label: {
                Image(systemName: "gearshape")
                    .foregroundColor(Color.gsTextMain)
            }
            Button {
                if vm.lastExportURL != nil { showShare = true }
            } label: {
                Image(systemName: "square.and.arrow.up")
                    .foregroundColor(vm.lastExportURL != nil ? Color.gsTextMain : Color.gsTextDim)
            }
            .disabled(vm.lastExportURL == nil)
            Button {
                vm.export(share: false)
            } label: {
                if vm.exporting {
                    ProgressView().tint(Color(red: 0.125, green: 0.102, blue: 0))
                } else {
                    Text("导出")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundColor(Color(red: 0.125, green: 0.102, blue: 0))
                }
            }
            .padding(.horizontal, 13)
            .padding(.vertical, 7)
            .background(vm.canExport ? Color.gsAccent : Color.gsAccent.opacity(0.35))
            .cornerRadius(10)
            .disabled(!vm.canExport)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    // MARK: 画布

    private var canvas: some View {
        GeometryReader { geo in
            ZStack {
                if vm.loadingPhoto {
                    VStack(spacing: 12) {
                        ProgressView().tint(Color.gsAccent)
                        Text("正在读取照片…")
                            .font(.system(size: 13))
                            .foregroundColor(Color.gsTextDim)
                    }
                } else if let preview = vm.preview {
                    WatermarkCanvas(vm: vm, container: geo.size)
                } else {
                    EmptyState(
                        pickerItem: $pickerItem,
                        onPickFile: { showFileImporter = true },
                        onManual: { showManual = true }
                    )
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
            .frame(width: geo.size.width, height: geo.size.height)
        }
        .padding(.horizontal, 12)
        .frame(maxHeight: .infinity)
        .background(Color(red: 0.02, green: 0.027, blue: 0.039))
        .cornerRadius(18)
        .overlay(alignment: .top) {
            GeoBadge(state: vm.geoState, message: vm.geoMessage)
                .padding(.top, 10)
        }
        .overlay(alignment: .bottom) {
            if vm.preview != nil {
                Text("拖动调整位置 · 双指缩放 · 长按改备注")
                    .font(.system(size: 11))
                    .foregroundColor(Color.white.opacity(0.6))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Color.black.opacity(0.4), in: Capsule())
                    .padding(.bottom, 8)
            }
        }
        .padding(.top, 6)
    }

    // MARK: 面板

    private var panelBox: some View {
        Group {
            switch vm.panel {
            case .template: TemplatePanel(vm: vm)
            case .style: StylePanel(vm: vm)
            case .content: ContentPanel(vm: vm, onManual: { showManual = true }, onNote: {
                noteDraft = vm.style?.note ?? ""
                showNote = true
            }, onPickProvider: { showProviderPicker = true })
            }
        }
        .frame(height: 232)
        .background(Color.gsInk)
    }

    private func applyManual() {
        guard let lat = Double(latDraft), let lng = Double(lngDraft),
              abs(lat) <= 90, abs(lng) <= 180 else {
            vm.message = "坐标格式不对，请检查后重试"
            return
        }
        vm.manualLocation(lat: lat, lng: lng)
    }
}

// MARK: - 画布与手势

struct WatermarkCanvas: View {
    @ObservedObject var vm: EditorViewModel
    let container: CGSize

    @State private var lastDrag: CGSize = .zero
    @State private var lastMag: CGFloat = 1

    var body: some View {
        let imageSize = vm.preview?.size ?? .zero
        let fit = Self.aspectFitRect(imageSize, in: container)
        let overlayScale = imageSize.width > 0 ? fit.width / imageSize.width : 0
        return ZStack {
            if let preview = vm.preview {
                Image(uiImage: preview)
                    .resizable()
                    .scaledToFit()
            }
            if let template = vm.template, let style = vm.style,
               let data = vm.watermarkData(), imageSize.width > 0,
               fit.width > 0, fit.height > 0 {
                WatermarkLayer(template: template, style: style, data: data)
                    .frame(width: fit.width, height: fit.height)
                    .position(x: fit.midX, y: fit.midY)
                    .allowsHitTesting(false)
            }
            if vm.selected, let template = vm.template, let style = vm.style,
               let data = vm.watermarkData(), overlayScale > 0 {
                let p = WatermarkRenderer.placement(
                    template: template, style: style, data: data,
                    imageWidth: imageSize.width, imageHeight: imageSize.height
                )
                RoundedRectangle(cornerRadius: 8)
                    .strokeBorder(Color.gsAccent, style: StrokeStyle(lineWidth: 1, dash: [6, 4]))
                    .background(Color.gsAccent.opacity(0.05))
                    .frame(width: max(p.width * overlayScale, 24), height: max(p.height * overlayScale, 16))
                    .position(
                        x: fit.minX + (p.x + p.width / 2) * overlayScale,
                        y: fit.minY + (p.y + p.height / 2) * overlayScale
                    )
            }
        }
        .frame(width: container.width, height: container.height)
        .contentShape(Rectangle())
        .gesture(dragGesture(imageSize).simultaneously(with: pinchGesture))
        .onTapGesture { vm.selected.toggle() }
        .onLongPressGesture(minimumDuration: 0.5) { vm.selected = true }
    }

    private func dragGesture(_ imageSize: CGSize) -> some Gesture {
        DragGesture(minimumDistance: 1)
            .onChanged { v in
                guard imageSize.width > 0 else { return }
                let dx = (v.translation.width - lastDrag.width) / imageSize.width
                let dy = (v.translation.height - lastDrag.height) / imageSize.height
                vm.onTransform(dx: dx, dy: dy, zoom: 1)
                lastDrag = v.translation
            }
            .onEnded { _ in lastDrag = .zero }
    }

    private var pinchGesture: some Gesture {
        MagnificationGesture()
            .onChanged { v in
                if lastMag > 0 {
                    vm.onTransform(dx: 0, dy: 0, zoom: v / lastMag)
                }
                lastMag = v
            }
            .onEnded { _ in lastMag = 1 }
    }

    static func aspectFitRect(_ imageSize: CGSize, in container: CGSize) -> CGRect {
        guard imageSize.width > 0, imageSize.height > 0,
              container.width > 0, container.height > 0 else { return .zero }
        let s = min(container.width / imageSize.width, container.height / imageSize.height)
        let w = imageSize.width * s
        let h = imageSize.height * s
        return CGRect(x: (container.width - w) / 2, y: (container.height - h) / 2, width: w, height: h)
    }
}

/// 水印层：直接用 UIView 在 draw(_:) 里同步绘制。
///
/// 之前用「后台渲染成 UIImage + .task(id:) 更新状态」的写法，容器环境里 task 可能不触发，
/// 状态一直是 nil，画布上只剩一个空的选中框（缩略图却正常）。改成 UIView 同步绘制后，
/// 是否显示只取决于 bounds 与数据，没有异步状态可丢。
struct WatermarkLayer: UIViewRepresentable {
    let template: Template
    let style: WatermarkStyle
    let data: WatermarkData

    final class LayerView: UIView {
        var template: Template?
        var style: WatermarkStyle?
        var data: WatermarkData?
        private var lastLogged = ""

        override init(frame: CGRect) {
            super.init(frame: frame)
            isOpaque = false
            backgroundColor = .clear
            isUserInteractionEnabled = false
            contentMode = .redraw
        }

        required init?(coder: NSCoder) { fatalError("init(coder:) 未实现") }

        override func draw(_ rect: CGRect) {
            guard let ctx = UIGraphicsGetCurrentContext(),
                  let template = template, let style = style, let data = data,
                  bounds.width > 0, bounds.height > 0 else { return }
            let key = "\(template.id)-\(Int(bounds.width))x\(Int(bounds.height))"
            if lastLogged != key {
                lastLogged = key
                Diagnostics.log("overlay.draw", key)
            }
            let placement = WatermarkRenderer.placement(
                template: template, style: style, data: data,
                imageWidth: bounds.width, imageHeight: bounds.height
            )
            WatermarkRenderer.draw(context: ctx, template: template, data: data, style: style, placement: placement)
        }
    }

    func makeUIView(context: Context) -> LayerView {
        LayerView(frame: .zero)
    }

    func updateUIView(_ view: LayerView, context: Context) {
        view.template = template
        view.style = style
        view.data = data
        view.setNeedsDisplay()
        let key = "\(template.id)|\(Int(view.bounds.width))x\(Int(view.bounds.height))"
        if context.coordinator.lastKey != key {
            context.coordinator.lastKey = key
            Diagnostics.log("overlay.update", key)
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    final class Coordinator {
        var lastKey = ""
    }
}

// MARK: - 状态徽标 / 空状态 / 面板 Tab

struct GeoBadge: View {
    let state: GeoState
    let message: String

    var body: some View {
        HStack(spacing: 6) {
            if state == .loading {
                ProgressView().scaleEffect(0.6).frame(width: 14, height: 14)
            } else {
                Image(systemName: icon)
                    .font(.system(size: 11))
                    .foregroundColor(tint)
            }
            Text(message)
                .font(.system(size: 11))
                .foregroundColor(tint)
                .lineLimit(2)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background(Color.black.opacity(0.55), in: Capsule())
        .overlay(Capsule().strokeBorder(tint.opacity(0.35)))
        .padding(.horizontal, 16)
    }

    private var tint: Color {
        switch state {
        case .done: return Color.gsAccentBlue
        case .error: return Color(red: 1, green: 0.45, blue: 0.42)
        case .noGps: return Color.gsTextDim
        default: return Color.gsTextMain
        }
    }

    private var icon: String {
        switch state {
        case .done: return "checkmark.seal"
        case .error: return "exclamationmark.triangle"
        case .noGps: return "location.slash"
        default: return "location"
        }
    }
}

struct PanelTabs: View {
    @Binding var panel: EditorViewModel.Panel

    var body: some View {
        HStack(spacing: 8) {
            ForEach(EditorViewModel.Panel.allCases) { p in
                Button {
                    panel = p
                } label: {
                    Text(p.rawValue)
                        .font(.system(size: 13, weight: panel == p ? .semibold : .regular))
                        .foregroundColor(panel == p ? Color(red: 0.125, green: 0.102, blue: 0) : Color.gsTextDim)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .background(panel == p ? Color.gsAccent : Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
    }
}

struct EmptyState: View {
    @Binding var pickerItem: PhotosPickerItem?
    let onPickFile: () -> Void
    let onManual: () -> Void

    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "photo.badge.plus")
                .font(.system(size: 34))
                .foregroundColor(Color.gsAccent)
                .frame(width: 74, height: 74)
                .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 22))
            Text("导入照片，自动生成经纬度水印")
                .font(.system(size: 15, weight: .medium))
                .foregroundColor(Color.gsTextMain)
            Text("读取照片 EXIF 中的 GPS 与拍摄时间，\n多源逆地理解析后写入地址，全程本地处理。")
                .font(.system(size: 12))
                .foregroundColor(Color.gsTextDim)
                .multilineTextAlignment(.center)
            PhotosPicker(selection: $pickerItem, matching: .images) {
                HStack(spacing: 6) {
                    Image(systemName: "photo.on.rectangle")
                    Text("从相册选择")
                }
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(Color(red: 0.125, green: 0.102, blue: 0))
                .padding(.horizontal, 16)
                .padding(.vertical, 9)
                .background(Color.gsAccent, in: RoundedRectangle(cornerRadius: 12))
            }
            Button {
                onPickFile()
            } label: {
                HStack(spacing: 6) {
                    Image(systemName: "folder")
                    Text("从「文件」导入")
                }
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(Color.gsTextMain)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 11))
            }
            Button {
                onManual()
            } label: {
                Text("没有 GPS？手动输入坐标")
                    .font(.system(size: 12))
                    .foregroundColor(Color.gsAccentBlue)
            }
        }
        .padding(24)
    }
}

struct TemplatePanel: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            LazyHStack(spacing: 8) {
                ForEach(vm.templates, id: \.id) { t in
                    Button {
                        vm.selectTemplate(t.id)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Group {
                                if let img = vm.thumbs[t.id] {
                                    Image(uiImage: img)
                                        .resizable()
                                        .scaledToFill()
                                } else {
                                    Color.gsSurface2
                                }
                            }
                            .frame(width: 128, height: 76)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                            .overlay(
                                RoundedRectangle(cornerRadius: 10)
                                    .strokeBorder(vm.template?.id == t.id ? Color.gsAccent : Color.clear, lineWidth: 1.5)
                            )
                            Text(t.name)
                                .font(.system(size: 11))
                                .foregroundColor(vm.template?.id == t.id ? Color.gsAccent : Color.gsTextDim)
                                .lineLimit(1)
                        }
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
        }
    }
}

struct StylePanel: View {
    @ObservedObject var vm: EditorViewModel

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 14) {
                sliderRow("整体大小", value: Binding(
                    get: { Double(vm.style?.scale ?? 1) },
                    set: { newValue in vm.mutateStyle { $0.scale = Float(min(max(newValue, 0.45), 2.2)) } }
                ), in: 0.45...2.2)
                sliderRow("不透明度", value: Binding(
                    get: { Double(vm.style?.opacity ?? 1) },
                    set: { newValue in vm.mutateStyle { $0.opacity = Float(min(max(newValue, 0.2), 1)) } }
                ), in: 0.2...1)
                sliderRow("字号缩放", value: Binding(
                    get: { Double(vm.style?.fontScale ?? 1) },
                    set: { newValue in vm.mutateStyle { $0.fontScale = Float(min(max(newValue, 0.7), 1.6)) } }
                ), in: 0.7...1.6)
                Button {
                    vm.resetPosition()
                } label: {
                    Text("重置位置与大小")
                        .font(.system(size: 13))
                        .foregroundColor(Color.gsAccentBlue)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 9)
                        .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
        }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, in range: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 12)).foregroundColor(Color.gsTextDim)
                Spacer()
                Text(String(format: "%.2f", value.wrappedValue))
                    .font(.system(size: 11).monospacedDigit())
                    .foregroundColor(Color.gsTextMain)
            }
            Slider(value: value, in: range)
                .tint(Color.gsAccent)
        }
    }
}

struct ContentPanel: View {
    @ObservedObject var vm: EditorViewModel
    let onManual: () -> Void
    let onNote: () -> Void
    var onPickProvider: () -> Void = {}

    @State private var showContentList = true
    @State private var showFormat = true
    @State private var showManual = false
    @State private var showCustomLines = true
    @State private var customDraft = ""

    private var style: WatermarkStyle? { vm.style }

    private var selectedCount: Int {
        let hidden = style?.hiddenKeys ?? []
        return ContentItem.all.filter { !hidden.contains($0.id) }.count
    }

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 10) {
                contentSection
                customLinesSection
                coordSystemSection
                formatSection
                manualSection
                geoStatus
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)
            .padding(.bottom, 18)
        }
    }

    // MARK: 显示哪些信息

    private var contentSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("显示哪些信息", trailing: "已选 \(selectedCount) 项", expanded: $showContentList)
            if showContentList {
                ForEach(ContentItem.all) { item in
                    contentRow(item)
                }
                Button {
                    let allShown = selectedCount == ContentItem.all.count
                    vm.setAllContent(!allShown)
                } label: {
                    HStack(spacing: 8) {
                        Image(systemName: selectedCount == ContentItem.all.count
                              ? "checkmark.square.fill" : "square")
                            .font(.system(size: 16))
                            .foregroundColor(selectedCount == ContentItem.all.count ? Color.gsAccent : Color.gsTextDim)
                        Text(selectedCount == ContentItem.all.count ? "全不选" : "全选")
                            .font(.system(size: 13))
                            .foregroundColor(Color.gsTextMain)
                        Spacer()
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 10)
                    .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func contentRow(_ item: ContentItem) -> some View {
        let checked = !(style?.hiddenKeys.contains(item.id) ?? false)
        return Button {
            vm.toggleContent(item.id)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: checked ? "checkmark.square.fill" : "square")
                    .font(.system(size: 18))
                    .foregroundColor(checked ? Color.gsAccent : Color.gsTextDim)
                VStack(alignment: .leading, spacing: 2) {
                    Text(item.title)
                        .font(.system(size: 14, weight: .medium))
                        .foregroundColor(Color.gsTextMain)
                    Text(item.subtitle)
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundColor(Color.gsTextDim)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    // MARK: 自定义行

    private var customLinesSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("自定义行", trailing: "\(vm.style?.customLines.count ?? 0) 行", expanded: $showCustomLines)
            if showCustomLines {
                ForEach(Array((vm.style?.customLines ?? []).enumerated()), id: \.offset) { pair in
                    HStack(spacing: 8) {
                        Text(pair.element)
                            .font(.system(size: 13))
                            .foregroundColor(Color.gsTextMain)
                        Spacer(minLength: 0)
                        Button {
                            vm.removeCustomLine(at: pair.offset)
                        } label: {
                            Image(systemName: "minus.circle.fill")
                                .font(.system(size: 15))
                                .foregroundColor(Color.gsTextDim)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
                }
                HStack(spacing: 8) {
                    TextField("例如：项目名称 / 巡检人", text: $customDraft)
                        .font(.system(size: 13))
                        .foregroundColor(Color.gsTextMain)
                        .textFieldStyle(.roundedBorder)
                    Button("添加") {
                        vm.addCustomLine(customDraft)
                        customDraft = ""
                    }
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(Color.gsAccent)
                    .buttonStyle(.plain)
                }
            }
        }
    }

    // MARK: 坐标系

    private var coordSystemSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("坐标系", trailing: style?.coordSystem.rawValue ?? "WGS84", expanded: .constant(true))
            Picker("坐标系", selection: Binding(
                get: { style?.coordSystem ?? .wgs84 },
                set: { vm.setCoordSystem($0) }
            )) {
                ForEach(CoordSystem.allCases) { s in
                    Text(s.rawValue).tag(s)
                }
            }
            .pickerStyle(.segmented)
            Text((style?.coordSystem ?? .wgs84).note)
                .font(.system(size: 10))
                .foregroundColor(Color.gsTextDim)
            Text("只改变水印上显示的数字；导出照片的 EXIF 仍写 WGS84，避免二次换算误差。")
                .font(.system(size: 10))
                .foregroundColor(Color.gsTextDim)
        }
    }

    // MARK: 时间与格式

    private var formatSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("时间与格式", trailing: nil, expanded: $showFormat)
            if showFormat {
                HStack(spacing: 8) {
                    Text("坐标格式")
                        .font(.system(size: 12))
                        .foregroundColor(Color.gsTextDim)
                    Picker("坐标格式", selection: Binding(
                        get: { style?.coordFormat ?? .decimal },
                        set: { vm.setCoordFormat($0) }
                    )) {
                        Text("十进制度").tag(CoordFormat.decimal)
                        Text("度分秒").tag(CoordFormat.dms)
                    }
                    .pickerStyle(.segmented)
                }
                Toggle("时间显示到秒", isOn: Binding(
                    get: { style?.showSeconds ?? true },
                    set: { vm.setShowSeconds($0) }
                ))
                .font(.system(size: 13))
                .foregroundColor(Color.gsTextMain)
                .tint(Color.gsAccent)
                Stepper(value: Binding(
                    get: { style?.decimalDigits ?? 6 },
                    set: { vm.setDecimalDigits($0) }
                ), in: 1...8) {
                    HStack {
                        Text("经纬度小数位")
                            .font(.system(size: 13))
                            .foregroundColor(Color.gsTextMain)
                        Spacer()
                        Text("\(style?.decimalDigits ?? 6)")
                            .font(.system(size: 13, design: .monospaced))
                            .foregroundColor(Color.gsAccent)
                    }
                }
            }
        }
    }

    // MARK: 手动补充 / 覆盖

    private var manualSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            sectionHeader("手动补充 / 覆盖", trailing: nil, expanded: $showManual)
            if showManual {
                fieldRow("标题", text: Binding(
                    get: { vm.style?.title ?? "" },
                    set: { vm.setTitle($0) }
                ), placeholder: "现场记录")
                HStack(spacing: 8) {
                    fieldRow("备注", text: Binding(
                        get: { vm.style?.note ?? "" },
                        set: { vm.setNote($0) }
                    ), placeholder: "长按水印可编辑备注")
                    Button {
                        onNote()
                    } label: {
                        Image(systemName: "square.and.pencil")
                            .font(.system(size: 13))
                            .foregroundColor(Color.gsAccentBlue)
                    }
                    .buttonStyle(.borderless)
                }
                fieldRow("手动地址", text: Binding(
                    get: { vm.style?.overrides["address"] ?? "" },
                    set: { vm.setAddressOverride($0) }
                ), placeholder: "如：河南省南阳市新野县庙前")
                if !(vm.style?.overrides["address"] ?? "").isEmpty {
                    Text("已覆盖自动解析地址，留空即恢复。")
                        .font(.system(size: 10))
                        .foregroundColor(Color.gsTextDim)
                }
                HStack(spacing: 8) {
                    fieldRow("天气", text: Binding(
                        get: { vm.settings.weather },
                        set: { vm.setWeather($0, vm.settings.temperature) }
                    ), placeholder: "晴")
                    HStack(spacing: 6) {
                        Text("温度")
                            .font(.system(size: 12))
                            .foregroundColor(Color.gsTextDim)
                        TextField("11", text: Binding(
                            get: { vm.settings.temperature },
                            set: { vm.setWeather(vm.settings.weather, $0) }
                        ))
                        .font(.system(size: 13))
                        .foregroundColor(Color.gsTextMain)
                        .textFieldStyle(.roundedBorder)
                        .frame(width: 52)
                        Text("℃").font(.system(size: 12)).foregroundColor(Color.gsTextDim)
                    }
                }
                HStack(spacing: 6) {
                    Image(systemName: vm.settings.weatherIsAuto ? "wifi" : "pencil")
                        .font(.system(size: 10))
                        .foregroundColor(vm.settings.weatherIsAuto ? Color.gsAccentBlue : Color.gsTextDim)
                    Text(vm.settings.weatherIsAuto
                         ? "天气来自 Open-Meteo（按经纬度联网获取）"
                         : "天气为手填值；填过后不再被联网值覆盖")
                        .font(.system(size: 10))
                        .foregroundColor(Color.gsTextDim)
                    Spacer(minLength: 0)
                    Button("联网获取") {
                        vm.refreshWeatherManually()
                    }
                    .font(.system(size: 10, weight: .medium))
                    .foregroundColor(Color.gsAccentBlue)
                    .buttonStyle(.plain)
                }
                HStack(spacing: 8) {
                    actionButton("重新解析地址") {
                        Task { await vm.resolve(force: true) }
                    }
                    actionButton("手动输入坐标") { onManual() }
                }
                Button {
                    vm.clearOverrides()
                    onNote()
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: "arrow.counterclockwise")
                        Text("清空手动设置")
                    }
                    .font(.system(size: 12))
                    .foregroundColor(Color.gsAccentBlue)
                }
                .buttonStyle(.plain)
                .padding(.top, 2)
            }
        }
    }

    // MARK: 地址状态

    @ViewBuilder
    private var geoStatus: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(vm.geoMessage)
                .font(.system(size: 11))
                .foregroundColor(vm.geoState == .error ? Color(red: 1, green: 0.45, blue: 0.42) : Color.gsTextDim)
            if let merged = vm.report?.mergedAddress, !merged.isEmpty {
                Text(merged)
                    .font(.system(size: 12))
                    .foregroundColor(Color.gsTextMain)
            }
            if let source = vm.report?.sourceLabel, !source.isEmpty {
                Text("来源：\(source)")
                    .font(.system(size: 10))
                    .foregroundColor(Color.gsTextDim)
            }
            HStack(spacing: 6) {
                Text("解析服务：\(Providers.info(vm.settings.providerId)?.name ?? "未选择")")
                    .font(.system(size: 10))
                    .foregroundColor(Color.gsTextDim)
                Spacer(minLength: 0)
                Button {
                    onPickProvider()
                } label: {
                    Text("更换")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(Color.gsAccent)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.gsAccent.opacity(0.12), in: Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(10)
        .background(Color.gsSurface1, in: RoundedRectangle(cornerRadius: 10))
    }

    // MARK: 小组件

    private func sectionHeader(_ title: String, trailing: String?, expanded: Binding<Bool>) -> some View {
        Button {
            withAnimation(.easeInOut(duration: 0.18)) { expanded.wrappedValue.toggle() }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: expanded.wrappedValue ? "chevron.down" : "chevron.right")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(Color.gsTextDim)
                Text(title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(Color.gsTextMain)
                Spacer(minLength: 0)
                if let trailing = trailing {
                    Text(trailing)
                        .font(.system(size: 11))
                        .foregroundColor(Color.gsTextDim)
                }
            }
        }
        .buttonStyle(.plain)
        .padding(.top, 4)
    }

    private func actionButton(_ title: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 13))
                .foregroundColor(Color.gsTextMain)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 9)
                .background(Color.gsSurface2, in: RoundedRectangle(cornerRadius: 10))
        }
        .buttonStyle(.plain)
    }

    private func fieldRow(_ title: String, text: Binding<String>, placeholder: String) -> some View {
        HStack(spacing: 6) {
            Text(title)
                .font(.system(size: 12))
                .foregroundColor(Color.gsTextDim)
            TextField(placeholder, text: text)
                .font(.system(size: 13))
                .foregroundColor(Color.gsTextMain)
                .textFieldStyle(.roundedBorder)
                .autocorrectionDisabled()
        }
    }
}

struct SettingsSheet: View {
    @ObservedObject var vm: EditorViewModel
    @Environment(\.dismiss) private var dismiss
    @State private var showDiag = false

    var body: some View {
        NavigationView {
            List {
                Section(footer: Text("只调用你选中的这一家，不做多源融合、不做自动回退——地址准不准由你自己判断，这家不行就换一家。\n配额参考：高德 5000 次/日、腾讯 6000-10000 次/日、百度逆地理 300 次/日、天地图约 7000 次/日；OpenStreetMap 免 Key，限 1 次/秒。Key 只保存在本机。")) {
                    ForEach(Providers.all) { p in
                        VStack(alignment: .leading, spacing: 6) {
                            Button {
                                vm.selectProvider(p.id)
                            } label: {
                                HStack(spacing: 8) {
                                    Image(systemName: vm.settings.providerId == p.id
                                          ? "largecircle.fill.circle" : "circle")
                                        .font(.system(size: 15))
                                        .foregroundColor(vm.settings.providerId == p.id
                                                         ? Color.gsAccent : Color.gsTextDim)
                                    Text(p.name)
                                        .font(.system(size: 14, weight: .medium))
                                        .foregroundColor(Color.gsTextMain)
                                    Spacer()
                                    if vm.settings.providerId == p.id {
                                        Text("使用中")
                                            .font(.system(size: 10, weight: .semibold))
                                            .foregroundColor(Color.gsAccent)
                                    }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if p.requiresKey {
                                TextField("填入 \(p.name) 的 Key", text: Binding(
                                    get: { vm.settings.keys[p.id] ?? "" },
                                    set: { vm.saveKey(p.id, $0) }
                                ))
                                .font(.system(size: 12).monospaced())
                                .textFieldStyle(.roundedBorder)
                                .autocorrectionDisabled()
                                .textInputAutocapitalization(.never)
                            } else {
                                Text("无需 Key")
                                    .font(.system(size: 11))
                                    .foregroundColor(Color.gsTextDim)
                            }
                            Text("\(p.coordSys) · \(p.quota) · \(p.note)")
                                .font(.system(size: 10))
                                .foregroundColor(Color.gsTextDim)
                        }
                        .padding(.vertical, 3)
                    }
                }
                Section(footer: Text("开启后按照片经纬度联网获取当前天气（Open-Meteo，免 Key）。手填的天气优先，不会被自动值覆盖。")) {
                    Toggle("自动获取天气（联网）", isOn: Binding(
                        get: { vm.settings.autoWeather },
                        set: { vm.settings.setAutoWeather($0) }
                    ))
                    .tint(Color.gsAccent)
                }
                Section("手动天气（显示在水印中）") {
                    HStack {
                        Text("天气").font(.system(size: 13))
                        TextField("晴", text: Binding(
                            get: { vm.settings.weather },
                            set: { vm.setWeather($0, vm.settings.temperature) }
                        ))
                        .multilineTextAlignment(.trailing)
                    }
                    HStack {
                        Text("温度").font(.system(size: 13))
                        TextField("11", text: Binding(
                            get: { vm.settings.temperature },
                            set: { vm.setWeather(vm.settings.weather, $0) }
                        ))
                        .multilineTextAlignment(.trailing)
                        Text("℃").foregroundColor(Color.gsTextDim)
                    }
                }
                Section(footer: Text("没有 Key 的服务会直接提示「缺少 Key」，不会偷偷换别家。")) {
                    Button {
                        showDiag = true
                    } label: {
                        HStack {
                            Text("诊断日志")
                            Spacer()
                            Text("闪退排查用").font(.system(size: 12)).foregroundColor(.secondary)
                        }
                    }
                }
                Section {
                    Button(role: .destructive) {
                        dismiss()
                    } label: {
                        Text("完成")
                    }
                }
            }
            .navigationTitle("设置")
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showDiag) {
                DiagnosticSheet()
            }
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .preferredColorScheme(.dark)
    }
}

// MARK: - 系统分享

struct ActivityView: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

extension Notification.Name {
    static let geostampPickPhoto = Notification.Name("geostamp.pickPhoto")
}

// MARK: - 诊断面板

struct DiagnosticSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var shareURL: URL?

    var body: some View {
        NavigationView {
            VStack(spacing: 0) {
                ScrollView {
                    Text(text)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundColor(Color.gsTextMain)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                }
                HStack(spacing: 10) {
                    Button {
                        let url = FileManager.default.temporaryDirectory
                            .appendingPathComponent("geostamp-diagnose.txt")
                        try? text.write(to: url, atomically: true, encoding: .utf8)
                        shareURL = url
                    } label: {
                        Label("导出日志", systemImage: "square.and.arrow.up")
                    }
                    Spacer()
                }
                .padding(12)
                .background(Color.gsSurface1)
            }
            .navigationTitle("诊断日志")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("清空") {
                        Diagnostics.clear()
                        text = Diagnostics.tail()
                    }
                }
            }
            .sheet(item: Binding(
                get: { shareURL.map { ShareItem(url: $0) } },
                set: { if $0 == nil { shareURL = nil } }
            )) { item in
                ActivityView(items: [item.url])
            }
        }
        .onAppear {
            text = "设备内存：" + Diagnostics.memorySummary() + "\n\n" + Diagnostics.tail()
        }
        .preferredColorScheme(.dark)
    }
}

struct ShareItem: Identifiable {
    let url: URL
    var id: String { url.absoluteString }
}
