import XCTest
import UIKit
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers
@testable import GeoStamp

/// 导入链路回归测试：重点防「大图解码把内存打爆」这类只在真机上才暴露的问题。
final class ImportPipelineTests: XCTestCase {

    func testLargePhotoIsDownsampledAndKeepsExif() throws {
        let data = try Fixture.jpeg(width: 6000, height: 4500, lat: 39.9087, lng: 116.3975)

        let meta = ExifService.readMeta(from: data)
        XCTAssertTrue(meta.hasGps, "GPS 未解析出来")
        let lat = try XCTUnwrap(meta.latitude)
        let lng = try XCTUnwrap(meta.longitude)
        XCTAssertEqual(lat, 39.9087, accuracy: 0.0001)
        XCTAssertEqual(lng, 116.3975, accuracy: 0.0001)

        let preview = try XCTUnwrap(ExifService.previewImage(from: data, maxSize: 1080), "预览解码失败")
        let longSide = max(preview.size.width, preview.size.height)
        // ImageIO 按 2 的幂子采样，长边应落在 [1080, 2160)；
        // 之前错乘 sample 会得到 4320，内存直接翻 4 倍。
        XCTAssertLessThanOrEqual(longSide, 2160, "预览长边过大：\(longSide)")
        XCTAssertGreaterThanOrEqual(longSide, 1000, "预览长边过小：\(longSide)")
    }

    func testExportCapsResolutionAndWritesGps() throws {
        let data = try Fixture.jpeg(width: 6000, height: 4500, lat: 31.2304, lng: 121.4737)
        let meta = ExifService.readMeta(from: data)
        let templates = TemplateRepository().load()
        let template = try XCTUnwrap(templates.first { $0.id == "coords_panel" })
        let style = WatermarkStyle(templateId: template.id)
        let watermark = WatermarkData(meta: meta, place: nil, report: nil, style: style)

        let url = try Exporter.export(
            originalData: data, template: template, data: watermark, style: style, meta: meta
        )
        let out = try Data(contentsOf: url)
        XCTAssertGreaterThan(out.count, 10_000, "导出文件过小")

        let props = ImageIOReader.properties(of: out)
        let w = (props?["PixelWidth"] as? Int) ?? 0
        let h = (props?["PixelHeight"] as? Int) ?? 0
        XCTAssertLessThanOrEqual(max(w, h), 4096, "导出长边未受限：\(w)x\(h)")
        XCTAssertGreaterThan(max(w, h), 2000, "导出分辨率过低：\(w)x\(h)")

        // ImageIO 的 GPS 属性键值是 "{GPS}"，不是字面量 "GPS"
        let gpsKey = kCGImagePropertyGPSDictionary as String
        let gps = props?[gpsKey] as? [String: Any]
        XCTAssertNotNil(gps, "导出的 EXIF 丢了 GPS（键 \(gpsKey)）")
        if let gps = gps {
            let lat = (gps[kCGImagePropertyGPSLatitude as String] as? NSNumber)?.doubleValue
            XCTAssertEqual(lat ?? 0, 31.2304, accuracy: 0.001)
        }
    }

    /// 文字必须真的画到像素上：只判断「图不为空」会漏掉静默丢字。
    /// 勾选/取消内容项必须真的改变画面；自定义行必须真的画出来。
    func testContentToggleChangesPixelsAndCustomLinesRender() throws {
        let data = try Fixture.jpeg(width: 1200, height: 1600, lat: 39.9087, lng: 116.3975)
        let meta = ExifService.readMeta(from: data)
        let template = try XCTUnwrap(TemplateRepository().load().first { $0.id == "coords_panel" })

        var allOn = WatermarkStyle(templateId: template.id)
        var allOff = allOn
        allOff.hiddenKeys = Set(ContentItem.all.map(\.id))

        let on = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template,
            data: WatermarkData(meta: meta, place: nil, report: nil, style: allOn),
            style: allOn, imageSize: CGSize(width: 1080, height: 1440)
        ))
        let off = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template,
            data: WatermarkData(meta: meta, place: nil, report: nil, style: allOff),
            style: allOff, imageSize: CGSize(width: 1080, height: 1440)
        ))
        let diff = PixelBuffer(on).differingPixels(from: PixelBuffer(off))
        XCTAssertGreaterThan(diff, 3000, "全选与全不选画面几乎一样（差异 \(diff) 像素），勾选没有生效")

        // 自定义行
        allOn.customLines = ["巡检人：张三", "项目：滨江路改造"]
        let withCustom = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template,
            data: WatermarkData(meta: meta, place: nil, report: nil, style: allOn),
            style: allOn, imageSize: CGSize(width: 1080, height: 1440)
        ))
        XCTAssertGreaterThan(
            PixelBuffer(withCustom).differingPixels(from: PixelBuffer(on)), 800,
            "自定义行没有画出来"
        )
    }

    func testTextIsActuallyRasterized() throws {
        let data = try Fixture.jpeg(width: 1200, height: 1600, lat: 39.9087, lng: 116.3975)
        let meta = ExifService.readMeta(from: data)
        let template = try XCTUnwrap(TemplateRepository().load().first { $0.id == "classic_bottom" })
        let style = WatermarkStyle(templateId: template.id)
        let wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)

        var bare = template
        bare.elements = []

        let full = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template, data: wm, style: style, imageSize: CGSize(width: 1080, height: 1440)
        ))
        let empty = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: bare, data: wm, style: style, imageSize: CGSize(width: 1080, height: 1440)
        ))

        let a = PixelBuffer(full)
        let b = PixelBuffer(empty)
        let diff = a.differingPixels(from: b)
        XCTAssertGreaterThan(diff, 3000, "水印文字没有画出来（与纯背景差异只有 \(diff) 像素）")

        // 换一个拍摄时间，文字区域必须随之变化
        var other = meta
        other.takenAtMs = (meta.takenAtMs ?? 0) + 3600_000
        let wm2 = WatermarkData(meta: other, place: nil, report: nil, style: style)
        let shifted = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template, data: wm2, style: style, imageSize: CGSize(width: 1080, height: 1440)
        ))
        XCTAssertGreaterThan(PixelBuffer(shifted).differingPixels(from: a), 500, "时间变化没有反映到水印上")
    }

    /// 水印尺寸要随照片尺寸等比自适应。
    func testWatermarkScalesWithImageSize() throws {
        let template = try XCTUnwrap(TemplateRepository().load().first { $0.id == "classic_bottom" })
        let style = WatermarkStyle(templateId: template.id)

        let small = WatermarkRenderer.placement(
            template: template, style: style, imageWidth: 1000, imageHeight: 1333
        )
        let large = WatermarkRenderer.placement(
            template: template, style: style, imageWidth: 2000, imageHeight: 2666
        )
        XCTAssertEqual(large.width / small.width, 2.0, accuracy: 0.01, "水印宽度未随图片等比放大")
        XCTAssertEqual(large.height / small.height, 2.0, accuracy: 0.01, "水印高度未随图片等比放大")

        // 越界兜底：极端窄图下水印不能超出画面
        let narrow = WatermarkRenderer.placement(
            template: template, style: style, imageWidth: 400, imageHeight: 2400
        )
        XCTAssertLessThanOrEqual(narrow.width + narrow.x, 400.5, "水印越出画面右侧")
    }

    /// 把 8 套模板叠在示例照片上导出 PNG，CI 收集成 artifact 供人工检查排版。
    func testRenderSamplesForVisualCheck() throws {
        let data = try Fixture.jpeg(width: 3024, height: 4032, lat: 39.9087, lng: 116.3975)
        let meta = ExifService.readMeta(from: data)
        let photo = try XCTUnwrap(ExifService.previewImage(from: data, maxSize: 1080))

        let place = GeoPlace(
            providerId: "amap", providerName: "高德地图",
            address: "北京市海淀区中关村大街27号", poi: "中关村广场",
            province: "北京市", city: "北京市", district: "海淀区",
            township: "中关村街道", street: "中关村大街", number: "27号",
            level: "门牌号", distance: 18
        )
        let report = GeoReport(
            best: place, alternatives: [], mergedAddress: place.address,
            precisionLabel: "精确到门牌号 · 18m", sourceLabel: "高德 + 腾讯 5 源比对"
        )

        // 测试跑在模拟器 App 沙盒里，写 Documents 再由 CI 从设备容器拷出
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? URL(fileURLWithPath: NSTemporaryDirectory())
        let outDir = docs.appendingPathComponent("render-samples", isDirectory: true)
        try? FileManager.default.createDirectory(at: outDir, withIntermediateDirectories: true)

        let size = photo.size
        for t in TemplateRepository().load() {
            let style = WatermarkStyle(templateId: t.id)
            let wm = WatermarkData(meta: meta, place: place, report: report, style: style,
                                   weather: "晴", temperature: "11")
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 1
            fmt.opaque = true
            let composed = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
                photo.draw(in: CGRect(origin: .zero, size: size))
                let p = WatermarkRenderer.placement(
                    template: t, style: style, imageWidth: size.width, imageHeight: size.height
                )
                WatermarkRenderer.draw(context: ctx.cgContext, template: t, data: wm, style: style, placement: p)
            }
            if let png = composed.pngData() {
                try png.write(to: outDir.appendingPathComponent("\(t.id).png"))
            } else {
                XCTFail("模板 \(t.id) 导出失败")
            }
        }
    }

    /// 画布上的水印层必须真的画出来（防止「只有选中框、没有水印」）。
    @MainActor
    func testCanvasLayerDrawsWatermark() throws {
        let data = try Fixture.jpeg(width: 3024, height: 4032, lat: 31.2304, lng: 121.4737)
        let vm = EditorViewModel()
        vm.applyPhotoForTesting(data: data)
        let preview = try XCTUnwrap(vm.preview)
        let template = try XCTUnwrap(vm.template)
        let style = try XCTUnwrap(vm.style)
        let watermark = try XCTUnwrap(vm.watermarkData())

        let size = CGSize(width: 390, height: 520)
        let fit = WatermarkCanvas.aspectFitRect(preview.size, in: size)

        func render(_ opacity: Float) -> UIImage {
            var st = style
            st.opacity = opacity
            let view = WatermarkLayer.LayerView(frame: CGRect(origin: .zero, size: fit.size))
            view.template = template
            view.style = st
            view.data = watermark
            let fmt = UIGraphicsImageRendererFormat()
            fmt.scale = 2
            fmt.opaque = false
            return UIGraphicsImageRenderer(size: fit.size, format: fmt).image { ctx in
                view.layer.render(in: ctx.cgContext)
            }
        }

        let shown = render(1)
        let hidden = render(0)
        let diff = PixelBuffer(shown).differingPixels(from: PixelBuffer(hidden))
        XCTAssertGreaterThan(diff, 1500, "画布水印层没有绘制内容（差异仅 \(diff) 像素）")
    }

    /// 所有模板统一停在左下角，且比例不能大到占满画面（曾经 0.86~0.94 太夸张）。
    func testAllTemplatesAnchorBottomLeftAndCompact() throws {
        let templates = TemplateRepository().load()
        XCTAssertEqual(templates.count, 8)
        for t in templates {
            XCTAssertEqual(t.anchor, .bottomLeft, "\(t.id) 不在左下角")
            XCTAssertLessThanOrEqual(t.widthRatio, 0.72, "\(t.id) 宽度比例过大：\(t.widthRatio)")
            XCTAssertGreaterThanOrEqual(t.widthRatio, 0.4, "\(t.id) 宽度比例过小：\(t.widthRatio)")
        }
    }

    /// 解析服务是手动单选：选了哪家就只有那一家，不做融合与回退。
    func testResolverUsesOnlySelectedProvider() throws {
        let suite = UserDefaults(suiteName: "geostamp.test.\(UUID().uuidString)")!
        let settings = SettingsStore(defaults: suite)

        XCTAssertEqual(settings.providerId, SettingsStore.defaultProvider)

        settings.setProvider(Providers.tencent)
        XCTAssertEqual(settings.providerId, Providers.tencent)
        XCTAssertEqual(settings.snapshot().providerId, Providers.tencent)

        // 未配置 Key 时必须给出明确提示，而不是静默换一家或返回空
        let resolver = GeoResolver(settings: settings)
        let report = try awaitResult { await resolver.resolve(lat: 39.9087, lng: 116.3975, force: true) }
        XCTAssertNil(report.best)
        XCTAssertTrue(report.precisionLabel.contains("缺少") || report.precisionLabel.contains("Key"),
                      "未填 Key 的提示不够明确：\(report.precisionLabel) / \(report.sourceLabel)")
        XCTAssertTrue(report.sourceLabel.contains("腾讯"), "提示里应指明是哪一家：\(report.sourceLabel)")
    }

    /// 单源结果拼地址：有 POI 且没有门牌号时补后缀。
    func testSingleSourceReportMerging() {
        var place = GeoPlace(providerId: Providers.amap, providerName: "高德地图")
        place.address = "北京市房山区熙悦龙湖天街"
        place.poi = "熙悦龙湖天街"
        let report = GeoResolver.makeReport(place)
        XCTAssertEqual(report.best?.providerName, "高德地图")
        XCTAssertEqual(report.alternatives.count, 1, "单源不应产生多份候选")
        XCTAssertEqual(report.mergedAddress, "北京市房山区熙悦龙湖天街")
        XCTAssertFalse(report.sourceLabel.contains("对比"), "不应再出现多源对比字样")
    }

    private func awaitResult<T>(_ body: @escaping () async -> T) throws -> T {
        let exp = expectation(description: "async")
        var value: T?
        Task {
            value = await body()
            exp.fulfill()
        }
        wait(for: [exp], timeout: 15)
        return try XCTUnwrap(value)
    }

    /// 内容勾选与坐标系：未勾选的项必须输出空串（模板元素随之跳过），坐标系要真的换算。
    func testContentSelectionAndCoordSystem() throws {
        let data = try Fixture.jpeg(width: 1200, height: 1600, lat: 39.9087, lng: 116.3975)
        let meta = ExifService.readMeta(from: data)
        var style = WatermarkStyle(templateId: "classic_bottom")

        // 全勾选时经纬度、地址都能出内容
        var wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        XCTAssertFalse(wm.resolve("lat").isEmpty, "纬度应有值")
        XCTAssertFalse(wm.resolve("lng").isEmpty, "经度应有值")

        // 取消「地址」：地址字段一律为空
        style.hiddenKeys = ["address"]
        wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        XCTAssertEqual(wm.resolve("address"), "", "未勾选地址时不应输出")
        XCTAssertFalse(wm.resolve("date").isEmpty, "其它项不受影响")

        // 取消「经度」：coords（经纬合体）也应隐藏
        style.hiddenKeys = ["longitude"]
        wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        XCTAssertEqual(wm.resolve("lngValue"), "")
        XCTAssertEqual(wm.resolve("coords"), "", "经纬度任一关闭时合体坐标应隐藏")
        XCTAssertFalse(wm.resolve("latValue").isEmpty)

        // 坐标系：WGS84 与 GCJ-02 / BD-09 的显示值必须不同
        style.hiddenKeys = []
        style.decimalDigits = 6
        wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        let wgs = wm.resolve("coords")
        style.coordSystem = .gcj02
        let gcj = WatermarkData(meta: meta, place: nil, report: nil, style: style).resolve("coords")
        style.coordSystem = .bd09
        let bd = WatermarkData(meta: meta, place: nil, report: nil, style: style).resolve("coords")
        XCTAssertNotEqual(wgs, gcj, "GCJ-02 应与 WGS84 不同")
        XCTAssertNotEqual(gcj, bd, "BD-09 应与 GCJ-02 不同")
        print("coords wgs=\(wgs) gcj=\(gcj) bd=\(bd)")

        // 坐标系字段本身输出所选名称
        XCTAssertEqual(WatermarkData(meta: meta, place: nil, report: nil, style: style).resolve("coordSys"), "BD-09")

        // 小数位设置生效
        style.coordSystem = .wgs84
        style.decimalDigits = 3
        let three = WatermarkData(meta: meta, place: nil, report: nil, style: style).resolve("lat")
        XCTAssertTrue(three.contains("39.909"), "3 位小数：\(three)")
    }

    /// 勾选模板没有引用的内容项时，必须追加成额外行并真的画出来。
    func testExtraContentLinesAreAppended() throws {
        let data = try Fixture.jpeg(width: 1200, height: 1600, lat: 39.9087, lng: 116.3975)
        var meta = ExifService.readMeta(from: data)
        meta.model = "iPhone 15 Pro Max"
        meta.brand = "Apple"
        meta.iso = "100"
        let template = try XCTUnwrap(TemplateRepository().load().first { $0.id == "card_top" })

        // card_top 模板只用到 timeShort/date/address 等，不含设备型号
        var style = WatermarkStyle(templateId: "card_top")
        var wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        let lines = WatermarkRenderer.extraLines(template: template, data: wm)
        XCTAssertTrue(lines.contains { $0.text.contains("iPhone") }, "设备型号应作为额外行出现：\(lines.map(\.text))")

        // 取消勾选后不再追加
        style.hiddenKeys = ["device"]
        wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        XCTAssertFalse(WatermarkRenderer.extraLines(template: template, data: wm).contains { $0.text.contains("iPhone") })

        // 额外行会改变盒高
        style.hiddenKeys = []
        wm = WatermarkData(meta: meta, place: nil, report: nil, style: style)
        let withLines = WatermarkRenderer.placement(template: template, style: style, data: wm, imageWidth: 1200, imageHeight: 1600)
        let none = WatermarkRenderer.placement(template: template, style: style, imageWidth: 1200, imageHeight: 1600, extraDesignHeight: 0)
        XCTAssertGreaterThan(withLines.height, none.height, "有额外行时盒高应增加")

        // 像素上确实多了内容
        let a = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template, data: wm, style: style, imageSize: CGSize(width: 600, height: 800)))
        style.hiddenKeys = ["device", "brand", "iso"]
        let b = try XCTUnwrap(WatermarkRenderer.renderWatermarkOnly(
            template: template, data: WatermarkData(meta: meta, place: nil, report: nil, style: style),
            style: style, imageSize: CGSize(width: 600, height: 800)))
        XCTAssertGreaterThan(PixelBuffer(a).paintedPixels(), 0)
        XCTAssertGreaterThan(PixelBuffer(a).paintedPixels(), PixelBuffer(b).paintedPixels(), "勾选更多内容后，绘制区域应更大")
    }

    /// 天气代码映射（纯函数，不联网）。
    func testWeatherCodesMapToChinese() {
        XCTAssertEqual(WeatherService.condition(code: 0), "晴")
        XCTAssertEqual(WeatherService.condition(code: 3), "阴")
        XCTAssertEqual(WeatherService.condition(code: 61), "小雨")
        XCTAssertEqual(WeatherService.condition(code: 95), "雷阵雨")
        XCTAssertFalse(WeatherService.condition(code: 2).isEmpty)
    }

    func testTemplatesAllRender() throws {
        let data = try Fixture.jpeg(width: 1200, height: 1600, lat: 22.5431, lng: 114.0579)
        let meta = ExifService.readMeta(from: data)
        let preview = try XCTUnwrap(ExifService.previewImage(from: data, maxSize: 1080))
        let templates = TemplateRepository().load()
        XCTAssertEqual(templates.count, 8)

        for t in templates {
            let style = WatermarkStyle(templateId: t.id)
            let watermark = WatermarkData(meta: meta, place: nil, report: nil, style: style)
            let layer = WatermarkRenderer.renderWatermarkOnly(
                template: t, data: watermark, style: style, imageSize: preview.size
            )
            XCTAssertNotNil(layer, "模板 \(t.id) 渲染失败")
        }
    }
}

// MARK: - 像素比较

struct PixelBuffer {
    private let width: Int
    private let height: Int
    private let bytes: [UInt8]

    init(_ image: UIImage) {
        let w = max(Int(image.size.width), 1)
        let h = max(Int(image.size.height), 1)
        var buffer = [UInt8](repeating: 0, count: w * h * 4)
        if let cg = image.cgImage {
            buffer.withUnsafeMutableBytes { ptr in
                guard let ctx = CGContext(
                    data: ptr.baseAddress, width: w, height: h,
                    bitsPerComponent: 8, bytesPerRow: w * 4,
                    space: CGColorSpaceCreateDeviceRGB(),
                    bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
                ) else { return }
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
            }
        }
        width = w
        height = h
        bytes = buffer
    }

    /// 两图差异像素数（单通道差 > 8 才计入）。
    /// 不透明像素数（用于比较两次渲染画了多少东西）。
    func paintedPixels() -> Int {
        var count = 0
        var i = 0
        while i + 3 < bytes.count {
            if bytes[i + 3] > 8 { count += 1 }
            i += 4
        }
        return count
    }

    func differingPixels(from other: PixelBuffer) -> Int {
        guard width == other.width, height == other.height else { return Int.max }
        var count = 0
        var i = 0
        while i < bytes.count {
            let d = abs(Int(bytes[i]) - Int(other.bytes[i]))
                + abs(Int(bytes[i + 1]) - Int(other.bytes[i + 1]))
                + abs(Int(bytes[i + 2]) - Int(other.bytes[i + 2]))
            if d > 24 { count += 1 }
            i += 4
        }
        return count
    }
}

// MARK: - 测试夹具

enum ImageIOReader {
    static func properties(of data: Data) -> [String: Any]? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any]
        else { return nil }
        return props
    }
}

enum Fixture {

    /// 生成一张带 GPS EXIF 的测试 JPEG。
    static func jpeg(width: Int, height: Int, lat: Double, lng: Double) throws -> Data {
        let space = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: width, height: height, bitsPerComponent: 8,
            bytesPerRow: 0, space: space,
            bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue
        ) else {
            throw GeoError.message("测试图片创建失败")
        }
        // 画一点渐变，避免全黑图被编码器极端压缩
        let colors = [
            CGColor(srgbRed: 0.2, green: 0.35, blue: 0.6, alpha: 1),
            CGColor(srgbRed: 0.8, green: 0.6, blue: 0.3, alpha: 1),
        ] as CFArray
        if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: nil) {
            ctx.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: width, y: height),
                options: []
            )
        }
        guard let image = ctx.makeImage() else {
            throw GeoError.message("测试图片渲染失败")
        }

        let out = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            out as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil
        ) else {
            throw GeoError.message("测试 JPEG 编码器创建失败")
        }
        let props: [CFString: Any] = [
            "kCGImageDestinationLossyQuality" as CFString: 0.8,
            kCGImagePropertyGPSDictionary: [
                kCGImagePropertyGPSLatitude: abs(lat),
                kCGImagePropertyGPSLatitudeRef: lat >= 0 ? "N" : "S",
                kCGImagePropertyGPSLongitude: abs(lng),
                kCGImagePropertyGPSLongitudeRef: lng >= 0 ? "E" : "W",
            ] as [CFString: Any],
            kCGImagePropertyExifDictionary: [
                kCGImagePropertyExifDateTimeOriginal: "2026:12:07 09:13:24",
            ] as [CFString: Any],
            kCGImagePropertyTIFFDictionary: [
                kCGImagePropertyTIFFModel: "iPhone 15 Pro Max",
            ] as [CFString: Any],
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw GeoError.message("测试 JPEG 写出失败")
        }
        return out as Data
    }
}