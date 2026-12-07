import Foundation
import CoreGraphics
import ImageIO
import UniformTypeIdentifiers

/// 读取照片 EXIF（GPS、拍摄时间、机型、镜头、定位精度）与按需解码。
/// EXIF 的 GPS 坐标系是 WGS84；调用逆地理前必须按服务要求转换（见 CoordinateConverter）。
enum ExifService {

    static func readMeta(from data: Data) -> PhotoMeta {
        var meta = PhotoMeta()
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return meta }
        guard let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else { return meta }

        meta.width = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.intValue ?? 0
        meta.height = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.intValue ?? 0

        if let gps = props[kCGImagePropertyGPSDictionary] as? [CFString: Any] {
            let lat = (gps[kCGImagePropertyGPSLatitude] as? NSNumber)?.doubleValue
                ?? Double((gps[kCGImagePropertyGPSLatitude] as? String) ?? "nan") ?? .nan
            let latRef = (gps[kCGImagePropertyGPSLatitudeRef] as? String) ?? "N"
            let lng = (gps[kCGImagePropertyGPSLongitude] as? NSNumber)?.doubleValue
                ?? Double((gps[kCGImagePropertyGPSLongitude] as? String) ?? "nan") ?? .nan
            let lngRef = (gps[kCGImagePropertyGPSLongitudeRef] as? String) ?? "E"
            if !lat.isNaN && !lng.isNaN {
                meta.latitude = latRef.uppercased() == "S" ? -lat : lat
                meta.longitude = lngRef.uppercased() == "W" ? -lng : lng
                meta.hasGps = true
            }
            if let alt = (gps[kCGImagePropertyGPSAltitude] as? NSNumber)?.doubleValue {
                let altRef = (gps[kCGImagePropertyGPSAltitudeRef] as? NSNumber)?.intValue ?? 0
                meta.altitude = altRef == 1 ? -alt : alt
            }
            if let errRaw = gps[kCGImagePropertyGPSHPositioningError] {
                let err = errRaw as? String ?? (errRaw as? NSNumber)?.stringValue
                if let err = err, let v = parseRational(err) {
                    let f = Float(v)
                    meta.accuracyMeters = (0...9999).contains(f) ? f : nil
                }
            }
        }

        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            let raw = (exif[kCGImagePropertyExifDateTimeOriginal] as? String)
                ?? (exif[kCGImagePropertyExifDateTimeDigitized] as? String)
            meta.takenAtMs = raw.flatMap { Formatters.parseExifTime($0) }
        }

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            meta.model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespaces)
        }
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            meta.lens = (exif[kCGImagePropertyExifLensModel] as? String)?.trimmingCharacters(in: .whitespaces)
        }
        return meta
    }

    private static func parseRational(_ raw: String) -> Double? {
        if raw.contains("/") {
            let parts = raw.split(separator: "/")
            if parts.count == 2, let n = Double(parts[0]), let d = Double(parts[1]), d != 0 {
                return n / d
            }
            return nil
        }
        return Double(raw)
    }

    /// 解码全尺寸图（已按 EXIF 方向摆正）。
    static func fullImage(from data: Data) -> UIImage? {
        decode(data: data, maxPixel: nil)
    }

    /// 解码降采样预览图（长边不小于 maxSize、最多 2 倍，兼顾清晰度与内存）。
    static func previewImage(from data: Data, maxSize: CGFloat = 1080) -> UIImage? {
        decode(data: data, maxPixel: maxSize)
    }

    private static func decode(data: Data, maxPixel: CGFloat?) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceShouldCacheImmediately: true,
        ]
        let opts: [CFString: Any]
        if let maxPixel = maxPixel {
            // 先取一个不超过 2 倍上限的 2 的幂尺寸，避免大图整张解码
            var sample: CGFloat = 1
            if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
               let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
               let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue {
                let longSide = max(w, h)
                while longSide / (sample * 2) >= maxPixel { sample *= 2 }
            }
            opts = options.merging([kCGImageSourceThumbnailMaxPixelSize: maxPixel * sample]) { _, new in new }
        } else {
            opts = options
        }
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg, scale: 1, orientation: .up)
    }
}

import UIKit
