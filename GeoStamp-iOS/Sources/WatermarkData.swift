import Foundation
import CommonCrypto

/// 水印渲染时的数据源：把 EXIF、逆地理结果、用户编辑合并成模板可绑定的字段表。
/// 字段名与安卓端 WatermarkData.resolve 完全一致，模板 JSON 可以两端通用。
struct WatermarkData {
    let meta: PhotoMeta
    let place: GeoPlace?
    let report: GeoReport?
    let style: WatermarkStyle
    var weather: String = ""
    var temperature: String = ""

    private var takenAtMs: Int64 { meta.takenAtMs ?? nowMs() }

    /// 六位防伪码：由拍摄信息派生，用于水印一致性校验（非密码学签名）。
    var verifyCode: String {
        let seed = "\(meta.lat)\(meta.lng)\(takenAtMs)\(meta.model ?? "")\(style.templateId)"
        let digest = Self.sha1(seed)
        let alphabet = Array("23456789ABCDEFGHJKLMNPQRSTUVWXYZ")
        var out = ""
        for byte in digest.prefix(6) {
            out.append(alphabet[Int(byte) % alphabet.count])
        }
        return out
    }

    private static func sha1(_ s: String) -> [UInt8] {
        let bytes = Array(s.utf8)
        var digest = [UInt8](repeating: 0, count: Int(CC_SHA1_DIGEST_LENGTH))
        let length = CC_LONG(bytes.count)
        bytes.withUnsafeBufferPointer { buf in
            _ = CC_SHA1(buf.baseAddress, length, &digest)
        }
        return digest
    }

    private func nowMs() -> Int64 {
        Int64(Date().timeIntervalSince1970 * 1000)
    }

    private func latText() -> String {
        style.coordFormat == .dms
            ? Formatters.dms(meta.lat, isLat: true)
            : Formatters.decimal(meta.lat) + "°N"
    }

    private func lngText() -> String {
        style.coordFormat == .dms
            ? Formatters.dms(meta.lng, isLat: false)
            : Formatters.decimal(meta.lng) + "°E"
    }

    private var addressText: String {
        if let m = report?.mergedAddress, !m.isEmpty { return m }
        if let a = place?.address, !a.isEmpty { return a }
        return place?.poi ?? ""
    }

    func resolve(_ field: String?) -> String {
        guard let field = field, !field.isEmpty else { return "" }
        if let o = style.overrides[field] { return o }
        switch field {
        case "time":
            return Formatters.fmt(style.showSeconds ? "HH:mm:ss" : "HH:mm", ms: takenAtMs)
        case "timeShort":
            return Formatters.fmt("HH:mm", ms: takenAtMs)
        case "date":
            return Formatters.fmt("yyyy-MM-dd", ms: takenAtMs)
        case "dateCN":
            return Formatters.fmt("yyyy年M月d日", ms: takenAtMs)
        case "dateDot":
            return Formatters.fmt("yyyy.MM.dd", ms: takenAtMs)
        case "weekday":
            return Formatters.weekday(ms: takenAtMs)
        case "weekdayWeather":
            var parts = [Formatters.weekday(ms: takenAtMs)]
            if !weather.isEmpty { parts.append(weather) }
            if !temperature.isEmpty { parts.append(temperature + "℃") }
            return parts.joined(separator: "  ")
        case "weather":
            var parts: [String] = []
            if !weather.isEmpty { parts.append(weather) }
            if !temperature.isEmpty { parts.append(temperature + "℃") }
            return parts.isEmpty ? "—" : parts.joined(separator: " ")
        case "address":
            return addressText
        case "addressShort":
            let v = place?.poi ?? place?.street ?? place?.township ?? place?.district ?? ""
            return v.isEmpty ? addressText : v
        case "addressLabel":
            return "地址"
        case "timeLabel":
            return "时间"
        case "latValue":
            return "纬度  \(latText())"
        case "lngValue":
            return "经度  \(lngText())"
        case "lat":
            return latText()
        case "lng":
            return lngText()
        case "coords":
            return Formatters.coordPair(lat: meta.lat, lng: meta.lng, format: style.coordFormat, withLabel: true)
        case "altitude":
            if let a = meta.altitude { return "海拔 \(Formatters.decimal(a, digits: 1))m" }
            return ""
        case "accuracy":
            if let a = meta.accuracyMeters { return "定位精度 ±\(Int(a))m" }
            return ""
        case "device":
            return meta.model ?? ""
        case "datetime":
            return Formatters.fmt("yyyy-MM-dd HH:mm:ss", ms: takenAtMs)
        case "verify":
            return "防伪码 \(verifyCode)"
        case "title":
            return style.title.isEmpty ? "现场记录" : style.title
        case "note":
            return style.note.isEmpty ? "长按水印可编辑备注" : style.note
        case "source":
            return report?.sourceLabel ?? ""
        case "custom":
            return ""
        default:
            return style.overrides[field] ?? ""
        }
    }
}
