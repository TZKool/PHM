import Foundation

/// 与安卓端 Formatters 对齐的格式化工具。
enum Formatters {

    private static let posix = Locale(identifier: "en_US_POSIX")
    private static let zhCN = Locale(identifier: "zh_CN")

    static func weekday(ms: Int64) -> String {
        let f = DateFormatter()
        f.locale = zhCN
        f.dateFormat = "EEEE"
        return f.string(from: date(ms: ms))
    }

    static func fmt(_ pattern: String, ms: Int64) -> String {
        let f = DateFormatter()
        f.locale = posix
        f.dateFormat = pattern
        return f.string(from: date(ms: ms))
    }

    static func parseExifTime(_ raw: String) -> Int64? {
        let f = DateFormatter()
        f.locale = posix
        f.dateFormat = "yyyy:MM:dd HH:mm:ss"
        guard let d = f.date(from: raw) else { return nil }
        return Int64(d.timeIntervalSince1970 * 1000)
    }

    static func date(ms: Int64) -> Date {
        Date(timeIntervalSince1970: ms <= 0 ? Date().timeIntervalSince1970 : Double(ms) / 1000.0)
    }

    static func decimal(_ v: Double, digits: Int = 6) -> String {
        String(format: "%.\(digits)f", locale: posix, v)
    }

    /// 十进制度 -> 度分秒，例如 46°16'20.6"N
    static func dms(_ value: Double, isLat: Bool) -> String {
        let dir = isLat ? (value >= 0 ? "N" : "S") : (value >= 0 ? "E" : "W")
        let absV = Swift.abs(value)
        let d = Int(absV)
        let mFull = (absV - Double(d)) * 60
        let m = Int(mFull)
        let s = (mFull - Double(m)) * 60
        return String(format: "%d°%02d'%04.1f\"%@", locale: posix, d, m, s, dir)
    }

    static func coordPair(lat: Double, lng: Double, format: CoordFormat, withLabel: Bool = false, digits: Int = 6) -> String {
        let latS = format == .dms ? dms(lat, isLat: true) : decimal(lat, digits: digits) + (lat >= 0 ? "°N" : "°S")
        let lngS = format == .dms ? dms(lng, isLat: false) : decimal(lng, digits: digits) + (lng >= 0 ? "°E" : "°W")
        return withLabel ? "纬度 \(latS)   经度 \(lngS)" : "\(latS)  \(lngS)"
    }

    static func distance(_ meters: Int?) -> String {
        guard let m = meters else { return "" }
        return m < 1000 ? "\(m)m" : String(format: "%.1fkm", locale: posix, Double(m) / 1000.0)
    }
}
