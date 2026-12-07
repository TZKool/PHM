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
            // GPS 时间：GPSDateStamp ("2024:09:11") + GPSTimeStamp ([h, m, s])，均为 UTC。
            if let stamp = gps[kCGImagePropertyGPSDateStamp] as? String,
               let timeArr = gps[kCGImagePropertyGPSTimeStamp] as? [NSNumber], timeArr.count >= 3 {
                let parts = stamp.split(separator: ":").compactMap { Int($0) }
                if parts.count == 3 {
                    var comps = DateComponents()
                    comps.year = parts[0]; comps.month = parts[1]; comps.day = parts[2]
                    comps.hour = timeArr[0].intValue
                    comps.minute = timeArr[1].intValue
                    comps.second = Int(timeArr[2].doubleValue)
                    comps.timeZone = TimeZone(identifier: "UTC")
                    if let d = Calendar(identifier: .gregorian).date(from: comps) {
                        meta.gpsTimeMs = Int64(d.timeIntervalSince1970 * 1000)
                    }
                }
            }
        }

        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            let raw = (exif[kCGImagePropertyExifDateTimeOriginal] as? String)
                ?? (exif[kCGImagePropertyExifDateTimeDigitized] as? String)
            meta.takenAtMs = raw.flatMap { Formatters.parseExifTime($0) }

            meta.aperture = numericText(exif[kCGImagePropertyExifFNumber])
            meta.shutter = numericText(exif[kCGImagePropertyExifExposureTime])
            if let iso = exif[kCGImagePropertyExifISOSpeedRatings] as? [NSNumber], let first = iso.first {
                meta.iso = first.stringValue
            } else {
                meta.iso = numericText(exif[kCGImagePropertyExifISOSpeedRatings])
            }
            meta.focal = numericText(exif[kCGImagePropertyExifFocalLength])
        }

        if let tiff = props[kCGImagePropertyTIFFDictionary] as? [CFString: Any] {
            meta.model = (tiff[kCGImagePropertyTIFFModel] as? String)?.trimmingCharacters(in: .whitespaces)
            meta.brand = (tiff[kCGImagePropertyTIFFMake] as? String)?.trimmingCharacters(in: .whitespaces)
            meta.software = (tiff[kCGImagePropertyTIFFSoftware] as? String)?.trimmingCharacters(in: .whitespaces)
        }
        if let exif = props[kCGImagePropertyExifDictionary] as? [CFString: Any] {
            meta.lens = (exif[kCGImagePropertyExifLensModel] as? String)?.trimmingCharacters(in: .whitespaces)
        }
        return meta
    }

    /// EXIF 数值既可能是 NSNumber（2.8）也可能是分数串（"1/120"）。
    private static func numericText(_ raw: Any?) -> String? {
        if let n = raw as? NSNumber {
            let d = n.doubleValue
            guard d.isFinite, d > 0 else { return nil }
            return d == d.rounded() ? String(Int(d)) : String(format: "%.1f", d)
        }
        let s = (raw as? String)?.trimmingCharacters(in: .whitespaces)
        guard let s = s, !s.isEmpty else { return nil }
        if let v = parseRational(s) {
            return v == v.rounded() ? String(Int(v)) : String(format: "%.1f", v)
        }
        return s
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

    /// 解码用于导出的图（已按 EXIF 方向摆正）。
    /// 长边超过 `limit` 时按比例降采样：48MP 原图直接全解码要 190MB 位图 + 190MB 画布，
    /// 在手机上很容易被系统杀掉，4096 长边（约 16MP）印刷与屏幕查看都足够。
    static func fullImage(from data: Data, limit: CGFloat = 4096) -> UIImage? {
        decode(data: data, maxPixel: nil, limit: limit)
    }

    /// 解码降采样预览图（长边不小于 maxSize、最多 2 倍，兼顾清晰度与内存）。
    static func previewImage(from data: Data, maxSize: CGFloat = 1080) -> UIImage? {
        decode(data: data, maxPixel: maxSize)
    }

    private static func decode(data: Data, maxPixel: CGFloat?, limit: CGFloat? = nil) -> UIImage? {
        autoreleasepool {
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else {
                Diagnostics.log("decode", "CGImageSource 创建失败 bytes=\(data.count)")
                return nil
            }

            var longSide = 0.0
            var pixelCount = 0.0
            if let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
               let w = (props[kCGImagePropertyPixelWidth] as? NSNumber)?.doubleValue,
               let h = (props[kCGImagePropertyPixelHeight] as? NSNumber)?.doubleValue {
                longSide = max(w, h)
                pixelCount = w * h
            }

            var opts: [CFString: Any] = [
                kCGImageSourceCreateThumbnailWithTransform: true,
                kCGImageSourceShouldCacheImmediately: true,
            ]

            if let maxPixel = maxPixel {
                // 大图（30MP 以上，iPhone 48MP 常见）先压目标长边，峰值内存更低。
                var target = maxPixel
                if pixelCount > 30_000_000 { target = min(target, 900) }
                // ImageIO 会自己按 2 的幂做子采样；直接把目标长边交给它，
                // 不要再乘 sample——那样 48MP 会被解码成 4300px（约 56MB），在容器环境里容易被系统杀掉。
                opts[kCGImageSourceThumbnailMaxPixelSize] = target
                opts[kCGImageSourceCreateThumbnailFromImageAlways] = true
                Diagnostics.log("decode.preview", "src=\(Int(longSide))px target=\(Int(target))px \(Diagnostics.memorySummary())")
            } else if let limit = limit, longSide > limit {
                opts[kCGImageSourceThumbnailMaxPixelSize] = limit
                opts[kCGImageSourceCreateThumbnailFromImageAlways] = true
                Diagnostics.log("decode.capped", "src=\(Int(longSide))px limit=\(Int(limit))px \(Diagnostics.memorySummary())")
            } else {
                opts[kCGImageSourceCreateThumbnailFromImageAlways] = true
                Diagnostics.log("decode.full", "src=\(Int(longSide))px \(Diagnostics.memorySummary())")
            }

            guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else {
                Diagnostics.log("decode", "缩略图解码失败")
                return nil
            }
            return UIImage(cgImage: cg, scale: 1, orientation: .up)
        }
    }
}

import UIKit
