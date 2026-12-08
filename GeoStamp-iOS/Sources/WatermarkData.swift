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
        let v = displayCoords.lat
        if style.coordFormat == .dms { return Formatters.dms(v, isLat: true) }
        return Formatters.decimal(v, digits: style.decimalDigits) + (v >= 0 ? "°N" : "°S")
    }

    private func lngText() -> String {
        let v = displayCoords.lng
        if style.coordFormat == .dms { return Formatters.dms(v, isLat: false) }
        return Formatters.decimal(v, digits: style.decimalDigits) + (v >= 0 ? "°E" : "°W")
    }

    /// 按当前坐标系换算后的显示经纬度。只影响显示，不影响地址解析与 EXIF 回写。
    private var displayCoords: (lat: Double, lng: Double) {
        switch style.coordSystem {
        case .wgs84:
            return (meta.lat, meta.lng)
        case .gcj02:
            let g = CoordinateConverter.wgs84ToGcj02(lat: meta.lat, lng: meta.lng)
            return (g.0, g.1)
        case .bd09:
            let g = CoordinateConverter.wgs84ToGcj02(lat: meta.lat, lng: meta.lng)
            let b = CoordinateConverter.gcj02ToBd09(lat: g.0, lng: g.1)
            return (b.0, b.1)
        }
    }

    /// 字段是否被内容勾选。模板里没归属项的字段（label 等）始终可见。
    func isVisible(_ field: String?) -> Bool {
        guard let field = field, !field.isEmpty else { return true }
        guard let key = ContentItem.fieldOwner[field] else { return true }
        if field == "coords" {
            return !style.hiddenKeys.contains("latitude") && !style.hiddenKeys.contains("longitude")
        }
        return !style.hiddenKeys.contains(key)
    }

    private var addressText: String {
        if let m = style.overrides["address"], !m.isEmpty { return m }
        if let m = report?.mergedAddress, !m.isEmpty { return m }
        if let a = place?.address, !a.isEmpty { return a }
        return place?.poi ?? ""
    }

    func resolve(_ field: String?) -> String {
        guard let field = field, !field.isEmpty else { return "" }
        // 未勾选的内容项一律不输出：模板里对应元素会因为空字符串被跳过。
        if !isVisible(field) { return "" }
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
            let d = displayCoords
            let base = Formatters.coordPair(lat: d.lat, lng: d.lng, format: style.coordFormat, withLabel: true, digits: style.decimalDigits)
            // 勾选「坐标系」时在坐标行尾标出当前基准，不必额外占一行。
            return isVisible("coordSys") ? "\(base)  ·  \(style.coordSystem.rawValue)" : base
        case "coordSys":
            return style.coordSystem.rawValue
        case "altitude":
            if let a = meta.altitude { return "海拔 \(Formatters.decimal(a, digits: 1))m" }
            return ""
        case "accuracy":
            if let a = meta.accuracyMeters { return "定位精度 ±\(Int(a))m" }
            return ""
        case "device":
            let parts = [meta.brand, meta.model].compactMap { $0 }.filter { !$0.isEmpty }
            return parts.joined(separator: " ")
        case "brand":
            return meta.brand ?? ""
        case "lens":
            return meta.lens ?? ""
        case "aperture":
            guard let v = meta.aperture, !v.isEmpty else { return "" }
            return "光圈 f/\(v)"
        case "shutter":
            guard let v = meta.shutter, !v.isEmpty else { return "" }
            return "快门 \(v)"
        case "iso":
            guard let v = meta.iso, !v.isEmpty else { return "" }
            return "ISO \(v)"
        case "focal":
            guard let v = meta.focal, !v.isEmpty else { return "" }
            return "焦距 \(v)mm"
        case "gpsTime":
            guard let t = meta.gpsTimeMs else { return "" }
            return "GPS \(Formatters.fmt("yyyy-MM-dd HH:mm:ss", ms: t))"
        case "size":
            guard meta.width > 0, meta.height > 0 else { return "" }
            return "\(meta.width)×\(meta.height)"
        case "software":
            return meta.software ?? ""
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
