import Foundation

/// 逆地理解析调度（单选）。
///
/// 只调用用户在设置里选中的那一个服务，不做多源并发、不做评分融合、不做自动回退：
/// 选了哪家就用哪家，结果好与不好都由用户自己判断和切换。
/// 结果按坐标（5 位小数，约 1m）缓存，避免重复消耗配额。
final class GeoResolver {

    private var cache: [String: GeoReport] = [:]
    private var cacheOrder: [String] = []
    private let settings: SettingsStore

    init(settings: SettingsStore) {
        self.settings = settings
    }

    func resolve(lat: Double, lng: Double, force: Bool) async -> GeoReport {
        if lat == 0 && lng == 0 {
            return GeoReport(precisionLabel: "照片没有 GPS 信息")
        }
        let key = String(format: "%.5f,%.5f", locale: Locale(identifier: "en_US_POSIX"), lat, lng)
        if !force, let hit = cache[key] { return hit }

        let snapshot = settings.snapshot()
        let id = snapshot.providerId
        guard let info = Providers.info(id) else {
            return GeoReport(precisionLabel: "未选择解析服务", sourceLabel: "请在设置中选择一个地图服务")
        }
        if CoordinateConverter.outOfChina(lat: lat, lng: lng) && !info.appliesAbroad {
            return GeoReport(precisionLabel: "境外坐标", sourceLabel: "\(info.name) 不覆盖境外，可在设置中改用 OpenStreetMap")
        }
        guard let geocoder = buildGeocoder(id) else {
            return GeoReport(precisionLabel: "服务不可用", sourceLabel: "\(info.name) 暂不可用")
        }
        let apiKey = snapshot.keys[id] ?? ""
        if apiKey.isEmpty && info.requiresKey {
            return GeoReport(precisionLabel: "缺少地图 Key", sourceLabel: "\(info.name) 需要 Key，可在设置中填入后重试")
        }

        let started = Date()
        do {
            var place = try await geocoder.reverse(lat: lat, lng: lng, key: apiKey)
            place.latencyMs = Int(Date().timeIntervalSince(started) * 1000)
            let report = Self.makeReport(place)
            cache[key] = report
            cacheOrder.append(key)
            if cacheOrder.count > 128 {
                let evict = cacheOrder.removeFirst()
                cache.removeValue(forKey: evict)
            }
            return report
        } catch {
            let reason = (error as? GeoError)?.errorDescription ?? "请求失败"
            return GeoReport(precisionLabel: "解析失败", sourceLabel: "\(info.name)：\(reason)")
        }
    }

    /// 单源结果直接成报告；地址里没有 POI 时，把 POI 作为后缀补上。
    static func makeReport(_ place: GeoPlace) -> GeoReport {
        let precision: String
        if !(place.number ?? "").isEmpty {
            precision = "精确到门牌号"
        } else if !(place.poi ?? "").isEmpty {
            precision = "精确到 POI/楼栋"
        } else if !(place.street ?? "").isEmpty {
            precision = "精确到街道"
        } else if !(place.township ?? "").isEmpty {
            precision = "精确到乡镇"
        } else {
            precision = "精确到区县"
        }

        var base = place.address ?? ""
        if base.isEmpty {
            base = [place.city, place.district, place.township, place.street]
                .compactMap { $0 }
                .filter { !$0.isEmpty }
                .joined()
        }
        let poi = place.poi ?? ""
        let merged: String
        if base.isEmpty {
            merged = poi
        } else if !poi.isEmpty && !base.contains(poi) && (place.number ?? "").isEmpty {
            merged = "\(base) · \(poi)"
        } else {
            merged = base
        }

        let distanceText = place.distance.map { " · \($0)m" } ?? ""
        return GeoReport(
            best: place,
            alternatives: [place],
            mergedAddress: merged,
            precisionLabel: precision,
            sourceLabel: "\(place.providerName)\(distanceText)"
        )
    }
}