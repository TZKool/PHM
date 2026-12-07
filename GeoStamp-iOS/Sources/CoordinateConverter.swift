import Foundation

/// WGS84 / GCJ-02 / BD-09 坐标转换，公式与安卓端 Coordinate.kt 完全一致。
/// EXIF 里的 GPS 一定是 WGS84；高德、腾讯要求 GCJ-02，百度要求 BD-09，
/// 不转换直接请求会得到偏移 300~700 米的地址。
enum CoordinateConverter {

    private static let a = 6378245.0
    private static let ee = 0.00669342162296594323

    static func outOfChina(lat: Double, lng: Double) -> Bool {
        lng < 72.004 || lng > 137.8347 || lat < 0.8293 || lat > 55.8271
    }

    static func wgs84ToGcj02(lat: Double, lng: Double) -> (Double, Double) {
        if outOfChina(lat: lat, lng: lng) { return (lat, lng) }
        var dLat = transformLat(x: lng - 105.0, y: lat - 35.0)
        var dLng = transformLng(x: lng - 105.0, y: lat - 35.0)
        let radLat = lat / 180.0 * .pi
        var magic = sin(radLat)
        magic = 1 - ee * magic * magic
        let sqrtMagic = sqrt(magic)
        dLat = (dLat * 180.0) / ((a * (1 - ee)) / (magic * sqrtMagic) * .pi)
        dLng = (dLng * 180.0) / (a / sqrtMagic * cos(radLat) * .pi)
        return (lat + dLat, lng + dLng)
    }

    static func gcj02ToWgs84(lat: Double, lng: Double) -> (Double, Double) {
        let (gLat, gLng) = wgs84ToGcj02(lat: lat, lng: lng)
        return (lat * 2 - gLat, lng * 2 - gLng)
    }

    static func gcj02ToBd09(lat: Double, lng: Double) -> (Double, Double) {
        let z = sqrt(lng * lng + lat * lat) + 0.00002 * sin(lat * .pi * 3000.0 / 180.0)
        let theta = atan2(lat, lng) + 0.000003 * cos(lng * .pi * 3000.0 / 180.0)
        return (z * sin(theta) + 0.006, z * cos(theta) + 0.0065)
    }

    static func bd09ToGcj02(lat: Double, lng: Double) -> (Double, Double) {
        let x = lng - 0.0065
        let y = lat - 0.006
        let z = sqrt(x * x + y * y) - 0.00002 * sin(y * .pi * 3000.0 / 180.0)
        let theta = atan2(y, x) - 0.000003 * cos(x * .pi * 3000.0 / 180.0)
        return (z * sin(theta), z * cos(theta))
    }

    private static func transformLat(x: Double, y: Double) -> Double {
        var ret = -100.0 + 2.0 * x + 3.0 * y + 0.2 * y * y + 0.1 * x * y + 0.2 * sqrt(Swift.abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(y * .pi) + 40.0 * sin(y / 3.0 * .pi)) * 2.0 / 3.0
        ret += (160.0 * sin(y / 12.0 * .pi) + 320.0 * sin(y * .pi / 30.0)) * 2.0 / 3.0
        return ret
    }

    private static func transformLng(x: Double, y: Double) -> Double {
        var ret = 300.0 + x + 2.0 * y + 0.1 * x * x + 0.1 * x * y + 0.1 * sqrt(Swift.abs(x))
        ret += (20.0 * sin(6.0 * x * .pi) + 20.0 * sin(2.0 * x * .pi)) * 2.0 / 3.0
        ret += (20.0 * sin(x * .pi) + 40.0 * sin(x / 3.0 * .pi)) * 2.0 / 3.0
        ret += (150.0 * sin(x / 12.0 * .pi) + 300.0 * sin(x / 30.0 * .pi)) * 2.0 / 3.0
        return ret
    }
}
