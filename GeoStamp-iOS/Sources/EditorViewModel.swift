import UIKit
import Combine
import Photos

/// 编辑页状态中枢，职责与安卓端 EditorViewModel 一致。
@MainActor
final class EditorViewModel: ObservableObject {

    enum Panel: String, CaseIterable, Identifiable {
        case template = "模板"
        case style = "样式"
        case content = "内容"
        var id: String { rawValue }
    }

    @Published var templates: [Template] = []
    @Published var template: Template?
    @Published var style: WatermarkStyle?
    @Published var preview: UIImage?
    @Published var meta: PhotoMeta?
    @Published var report: GeoReport?
    @Published var geoState: GeoState = .idle
    @Published var geoMessage: String = "导入照片后自动解析地址"
    @Published var loadingPhoto = false
    @Published var exporting = false
    @Published var message: String?
    @Published var lastExportURL: URL?
    @Published var panel: Panel = .template
    @Published var selected = true
    @Published var thumbs: [String: UIImage] = [:]

    let settings = SettingsStore.shared

    private let resolver: GeoResolver
    private let repo = TemplateRepository()
    private var originalData: Data?

    init() {
        resolver = GeoResolver(settings: settings)
        templates = repo.load()
        let snapshot = settings.snapshot()
        let initial = templates.first { $0.id == snapshot.lastTemplateId }
            ?? templates.first { $0.id == "coords_panel" }
            ?? templates.first
        template = initial
        style = initial.map { WatermarkStyle(templateId: $0.id) }
        rebuildThumbs()
    }

    var ready: Bool { template != nil && style != nil && meta != nil }
    var canExport: Bool { ready && originalData != nil && !exporting }
    var hasKeys: Bool { !settings.keys.isEmpty }

    func watermarkData() -> WatermarkData? {
        guard let meta = meta, let style = style else { return nil }
        return WatermarkData(
            meta: meta, place: report?.best, report: report, style: style,
            weather: settings.weather, temperature: settings.temperature
        )
    }

    // MARK: 照片

    func loadPhoto(_ data: Data) {
        loadingPhoto = true
        message = nil
        lastExportURL = nil
        Diagnostics.log("import.start", "bytes=\(data.count) \(Diagnostics.memorySummary())")
        Task {
            let preview = await Task.detached(priority: .userInitiated) {
                ExifService.previewImage(from: data, maxSize: 1080)
            }.value
            let meta = await Task.detached(priority: .userInitiated) {
                ExifService.readMeta(from: data)
            }.value
            Diagnostics.log(
                "import.decoded",
                "preview=\(preview.map { "\(Int($0.size.width))x\(Int($0.size.height))" } ?? "nil") gps=\(meta.hasGps)"
            )
            if let preview = preview {
                originalData = data
                self.preview = preview
                self.meta = meta
                rebuildThumbs()
                if meta.hasGps {
                    geoState = .loading
                    geoMessage = "正在根据 GPS 解析地址…"
                    await resolve(force: true)
                    await refreshWeather()
                } else {
                    geoState = .noGps
                    geoMessage = "这张照片没有 GPS 信息"
                    report = nil
                }
                Diagnostics.log("import.done", Diagnostics.memorySummary())
            } else {
                message = "这张照片读取失败，换一张试试"
                Diagnostics.log("import.fail", "预览解码为空")
            }
            loadingPhoto = false
        }
    }

    // MARK: 模板与样式

    func selectTemplate(_ id: String) {
        guard let t = templates.first(where: { $0.id == id }) else { return }
        template = t
        var s = style ?? WatermarkStyle(templateId: id)
        s.templateId = id
        s.scale = 1; s.offsetX = 0; s.offsetY = 0
        style = s
        selected = true
        settings.setLastTemplate(id)
    }

    func mutateStyle(_ block: (inout WatermarkStyle) -> Void) {
        guard var s = style else { return }
        block(&s)
        style = s
    }

    func onTransform(dx: CGFloat, dy: CGFloat, zoom: CGFloat) {
        mutateStyle { s in
            s.scale = min(max(s.scale * Float(zoom), 0.45), 2.2)
            s.offsetX = min(max(s.offsetX + Float(dx), -0.45), 0.45)
            s.offsetY = min(max(s.offsetY + Float(dy), -0.45), 0.45)
        }
    }

    func resetPosition() {
        mutateStyle { s in s.offsetX = 0; s.offsetY = 0; s.scale = 1 }
    }

    func setNote(_ v: String) { mutateStyle { $0.note = v } }
    func setTitle(_ v: String) { mutateStyle { $0.title = v } }
    func setCoordFormat(_ f: CoordFormat) { mutateStyle { $0.coordFormat = f } }
    func setCoordSystem(_ s: CoordSystem) {
        guard style?.coordSystem != s else { return }
        mutateStyle { st in
            st.coordSystem = s
            // 模板没有坐标元素时，勾选「坐标系」让坐标行出现在水印里，切换才有可见反馈
            let hasCoordElement = (template?.elements.contains { el in
                guard let f = el.field else { return false }
                return ContentItem.fieldOwner[f] == "coordSys" || f == "coords" || f == "latValue" || f == "lngValue"
            }) ?? false
            if !hasCoordElement {
                st.hiddenKeys.remove("coordSys")
                st.hiddenKeys.remove("latitude")
                st.hiddenKeys.remove("longitude")
            }
        }
        rebuildThumbs()
        if meta?.hasGps == true {
            // 坐标基准变了，用新基准的坐标值再解析一次（地址一般不变，但显示值会变）
            geoState = .loading
            geoMessage = "已切换到 \(s.rawValue)，正在重新解析…"
            Task { await resolve(force: true) }
        } else {
            geoMessage = "已切换到 \(s.rawValue)，水印坐标将按该基准换算"
        }
    }
    func setDecimalDigits(_ n: Int) {
        mutateStyle { $0.decimalDigits = min(max(n, 1), 8) }
        rebuildThumbs()
    }

    /// 自定义行增删
    func addCustomLine(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        mutateStyle { $0.customLines.append(t) }
        rebuildThumbs()
    }

    func removeCustomLine(at index: Int) {
        mutateStyle { s in
            guard s.customLines.indices.contains(index) else { return }
            s.customLines.remove(at: index)
        }
        rebuildThumbs()
    }

    /// 勾选/取消某个内容项：未勾选的项在模板里对应字段一律不输出。
    func toggleContent(_ key: String) {
        mutateStyle { s in
            if s.hiddenKeys.contains(key) { s.hiddenKeys.remove(key) } else { s.hiddenKeys.insert(key) }
        }
        rebuildThumbs()
    }

    func setAllContent(_ on: Bool) {
        mutateStyle { s in
            s.hiddenKeys = on ? [] : Set(ContentItem.all.map(\.id))
        }
        rebuildThumbs()
    }

    func setAddressOverride(_ v: String) {
        mutateStyle { s in
            if v.trimmingCharacters(in: .whitespaces).isEmpty {
                s.overrides.removeValue(forKey: "address")
            } else {
                s.overrides["address"] = v
            }
        }
    }

    /// 清空手动覆盖（地址 / 标题 / 备注 / 手动坐标），回到自动解析结果。
    func clearOverrides() {
        mutateStyle { s in
            s.overrides.removeAll()
            s.title = ""
            s.note = ""
        }
    }
    func setShowSeconds(_ v: Bool) { mutateStyle { $0.showSeconds = v } }
    func setOpacity(_ v: Float) { mutateStyle { $0.opacity = min(max(v, 0.2), 1) } }
    func setFontScale(_ v: Float) { mutateStyle { $0.fontScale = min(max(v, 0.7), 1.6) } }

    // MARK: 逆地理

    func resolve(force: Bool = true) async {
        guard let meta = meta else { return }
        if !meta.hasGps {
            geoState = .noGps
            geoMessage = "这张照片没有 GPS 信息，可手动输入坐标"
            return
        }
        geoState = .loading
        let name = Providers.info(settings.providerId)?.name ?? "地图服务"
        geoMessage = "正在通过 \(name) 解析地址…"
        let r = await resolver.resolve(lat: meta.lat, lng: meta.lng, force: force)
        report = r
        if r.hasResult {
            geoState = .done
            geoMessage = "\(r.precisionLabel) · \(r.sourceLabel)"
        } else {
            geoState = .error
            geoMessage = r.sourceLabel
        }
    }

    func manualLocation(lat: Double, lng: Double) {
        var m = meta ?? PhotoMeta()
        m.latitude = lat
        m.longitude = lng
        m.hasGps = true
        m.gpsFromNeighbor = false
        meta = m
        geoState = .loading
        geoMessage = "正在解析手动输入的坐标…"
        Task {
            await resolve(force: true)
            await refreshWeather()
        }
    }

    /// 用户点「联网获取」：无视手填优先级，强制用联网值覆盖。
    func refreshWeatherManually() {
        guard let meta = meta, meta.hasGps else {
            message = "照片没有 GPS，无法联网获取天气"
            return
        }
        settings.allowAutoWeatherOverride()
        Task {
            await refreshWeather(forceOverride: true)
            message = settings.weather.isEmpty ? "天气获取失败" : "天气已更新：\(settings.weather) \(settings.temperature)℃"
        }
    }

    /// 按经纬度联网取天气；有手填值时不动，失败静默保留原值。
    private func refreshWeather(forceOverride: Bool = false) async {
        guard settings.autoWeather else { return }
        guard let meta = meta, meta.hasGps else { return }
        guard forceOverride || settings.weather.isEmpty || settings.weatherIsAuto else { return }
        guard let report = await WeatherService.fetch(lat: meta.lat, lng: meta.lng) else {
            // 联网失败：保留手填值，但明确告诉用户，而不是静默
            message = "天气获取失败（网络或服务不可用），可在「内容」里手动填写"
            Diagnostics.log("weather.fail", "fetch nil")
            return
        }
        settings.applyAutoWeather(report.condition, temperature: report.temperature)
        objectWillChange.send()
        rebuildThumbs()
        Diagnostics.log("weather.auto", "\(report.condition) \(Int(report.temperature))℃")
    }

    // MARK: 设置

    func saveKey(_ providerId: String, _ value: String) {
        settings.setKey(providerId, value)
    }

    /// 手动切换解析服务：立即用选中的那一家重新解析，不做自动回退。
    func selectProvider(_ id: String) {
        guard settings.providerId != id else { return }
        settings.setProvider(id)
        if meta?.hasGps == true {
            Task { await resolve(force: true) }
        } else {
            geoMessage = "已切换到 \(Providers.info(id)?.name ?? id)"
        }
    }

    func setWeather(_ w: String, _ t: String) {
        settings.setWeather(w, temperature: t)
    }

    // MARK: 导出

    func export(share: Bool) {
        guard let style = style, let template = template,
              let data = originalData, let meta = meta,
              let wd = watermarkData(), !exporting else { return }
        exporting = true
        message = nil
        Task {
            defer { exporting = false }
            do {
                let url = try await Task.detached(priority: .userInitiated) {
                    try Exporter.export(originalData: data, template: template, data: wd, style: style, meta: meta)
                }.value
                try await PhotoSaver.saveToPhotos(url: url)
                lastExportURL = url
                message = share ? "已保存到相册，可分享" : "已保存到相册"
            } catch {
                message = "导出失败：\(error.localizedDescription)"
            }
        }
    }

    func dismissMessage() {
        message = nil
        lastExportURL = nil
    }

    // MARK: 缩略图

    private var thumbBase: UIImage?

    func rebuildThumbs() {
        guard let preview = preview else { return }
        let base = Self.scaled(preview, maxPixel: 300)
        thumbBase = base
        let list = templates
        let meta = self.meta ?? PhotoMeta()
        let report = self.report
        let style = self.style ?? WatermarkStyle(templateId: "")
        let weather = settings.weather
        let temperature = settings.temperature
        Diagnostics.log("thumbs.start", "templates=\(list.count) base=\(Int(base.size.width))px")
        Task.detached(priority: .userInitiated) { [weak self] in
            var out: [String: UIImage] = [:]
            for t in list {
                // 每张缩略图单独释放临时缓冲，避免 8 张同时驻留拉高峰值
                let img = autoreleasepool {
                    Self.renderThumb(
                        template: t, base: base, meta: meta, report: report,
                        style: style, weather: weather, temperature: temperature
                    )
                }
                if let img = img {
                    out[t.id] = img
                }
            }
            let result = out
            await MainActor.run { self?.thumbs = result }
            Diagnostics.log("thumbs.done", "rendered=\(result.count)")
        }
    }

    nonisolated private static func scaled(_ image: UIImage, maxPixel: CGFloat) -> UIImage {
        let longSide = max(image.size.width, image.size.height)
        guard longSide > maxPixel else { return image }
        let scale = maxPixel / longSide
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        return UIGraphicsImageRenderer(size: size, format: fmt).image { _ in
            image.draw(in: CGRect(origin: .zero, size: size))
        }
    }

    nonisolated private static func renderThumb(
        template: Template, base: UIImage?,
        meta: PhotoMeta, report: GeoReport?, style baseStyle: WatermarkStyle,
        weather: String, temperature: String
    ) -> UIImage? {
        guard let base = base else { return nil }
        let size = base.size
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = false
        // 缩略图沿用当前样式与内容勾选，只替换模板本身
        var style = baseStyle
        style.templateId = template.id
        let data = WatermarkData(
            meta: meta, place: report?.best, report: report, style: style,
            weather: weather, temperature: temperature
        )
        return UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            base.draw(in: CGRect(origin: .zero, size: size))
            let placement = WatermarkRenderer.placement(
                template: template, style: style, data: data,
                imageWidth: size.width, imageHeight: size.height
            )
            WatermarkRenderer.draw(context: ctx.cgContext, template: template, data: data, style: style, placement: placement)
        }
    }
}

/// 保存到系统相册（addOnly 权限即可）。
enum PhotoSaver {
    static func saveToPhotos(url: URL) async throws {
        let status = await withCheckedContinuation { c in
            PHPhotoLibrary.requestAuthorization(for: .addOnly) { s in c.resume(returning: s) }
        }
        guard status == .authorized || status == .limited else {
            throw GeoError.message("没有相册写入权限，可在系统设置中开启")
        }
        try await withCheckedThrowingContinuation { (c: CheckedContinuation<Void, Error>) in
            PHPhotoLibrary.shared().performChanges {
                let req = PHAssetCreationRequest.forAsset()
                req.addResource(with: .photo, fileURL: url, options: nil)
            } completionHandler: { ok, err in
                if let err = err { c.resume(throwing: err) } else if ok { c.resume() } else {
                    c.resume(throwing: GeoError.message("相册保存失败"))
                }
            }
        }
    }
}

extension EditorViewModel {
    /// 测试用：同步套用一张照片（只走本地解码与 EXIF，不触网）。
    func applyPhotoForTesting(data: Data) {
        guard let preview = ExifService.previewImage(from: data, maxSize: 1080) else { return }
        self.preview = preview
        self.meta = ExifService.readMeta(from: data)
        rebuildThumbs()
    }
}
