import UIKit
import ImageIO
import UniformTypeIdentifiers

/// 导出：按原图分辨率重绘水印（不是把预览图放大），JPEG 95，并回写 EXIF 位置与时间。
/// 原图 EXIF 的 GPS 会随 meta 重新写入，方便二次核验；水印文字本身是烧录像素。
enum Exporter {

    static func export(originalData: Data, template: Template, data: WatermarkData, style: WatermarkStyle, meta: PhotoMeta) throws -> URL {
        Diagnostics.log("export.start", "bytes=\(originalData.count) \(Diagnostics.memorySummary())")
        guard let image = ExifService.fullImage(from: originalData) else {
            Diagnostics.log("export.fail", "原图解码失败")
            throw GeoError.message("原图解码失败")
        }
        Diagnostics.log("export.decoded", "\(Int(image.size.width))x\(Int(image.size.height))")
        let size = image.size
        let fmt = UIGraphicsImageRendererFormat()
        fmt.scale = 1
        fmt.opaque = true
        let composed = UIGraphicsImageRenderer(size: size, format: fmt).image { ctx in
            image.draw(in: CGRect(origin: .zero, size: size))
            let placement = WatermarkRenderer.placement(template: template, style: style, data: data, imageWidth: size.width, imageHeight: size.height)
            WatermarkRenderer.draw(context: ctx.cgContext, template: template, data: data, style: style, placement: placement)
        }
        guard let cg = composed.cgImage else { throw GeoError.message("位图转换失败") }

        let jpeg = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(jpeg as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw GeoError.message("JPEG 编码器创建失败")
        }

        // ImageIO 未导出该常量的 Swift 符号，用运行时键名字符串等价替代
        let lossyQualityKey = "kCGImageDestinationLossyQuality" as CFString
        var props: [CFString: Any] = [
            lossyQualityKey: 0.95,
        ]
        var tiff: [CFString: Any] = [kCGImagePropertyTIFFOrientation: 1]
        if let model = meta.model { tiff[kCGImagePropertyTIFFModel] = model }
        props[kCGImagePropertyTIFFDictionary] = tiff

        if let ms = meta.takenAtMs {
            let stamp = Formatters.fmt("yyyy-MM-dd HH:mm:ss", ms: ms)
            props[kCGImagePropertyExifDictionary] = [
                kCGImagePropertyExifDateTimeOriginal: stamp,
                kCGImagePropertyExifDateTimeDigitized: stamp,
            ]
        }

        if meta.hasGps {
            var gps: [CFString: Any] = [
                kCGImagePropertyGPSLatitude: Swift.abs(meta.lat),
                kCGImagePropertyGPSLatitudeRef: meta.lat >= 0 ? "N" : "S",
                kCGImagePropertyGPSLongitude: Swift.abs(meta.lng),
                kCGImagePropertyGPSLongitudeRef: meta.lng >= 0 ? "E" : "W",
            ]
            if let alt = meta.altitude {
                gps[kCGImagePropertyGPSAltitude] = Swift.abs(alt)
                gps[kCGImagePropertyGPSAltitudeRef] = alt >= 0 ? 0 : 1
            }
            props[kCGImagePropertyGPSDictionary] = gps
        }

        CGImageDestinationAddImage(dest, cg, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else {
            throw GeoError.message("JPEG 写入失败")
        }

        let name = "GeoStamp_" + Formatters.fmt("yyyyMMdd_HHmmss", ms: Int64(Date().timeIntervalSince1970 * 1000)) + ".jpg"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            try (jpeg as Data).write(to: url, options: .atomic)
        } catch {
            throw GeoError.message("文件写入失败：\(error.localizedDescription)")
        }
        return url
    }
}
