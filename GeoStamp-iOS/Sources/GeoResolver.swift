import Foundation

/// 多源逆地理解析调度，与安卓端 GeoResolver 行为一致：
/// 1. 按用户启用的服务并发请求（URLSession 4.5s 请求超时，失败互不影响）；
/// 2. 按「门牌 > POI > 街道 > 乡镇 > 区县」的粒度评分择优；
/// 3. 用其它源的字段补齐缺失部分，最近 POI 会作为地址后缀；
/// 4. 结果按坐标（5 位小数，约 1m）缓存，避免重复消耗配额。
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
        let overseas = CoordinateConverter.outOfChina(lat: lat, lng: lng)

        let tasks: [(ReverseGeocoder, String)] = snapshot.enabled.compactMap { id in
            guard let info = Providers.info(id) else { return nil }
            if overseas && !info.appliesAbroad { return nil }
            guard let geocoder = buildGeocoder(id) else { return nil }
            return (geocoder, snapshot.keys[id] ?? "")
        }

        if tasks.isEmpty {
            return GeoReport(precisionLabel: "未启用解析服务", sourceLabel: "请在设置中启用至少一个服务")
        }

        var results: [GeoPlace] = []
        await withTaskGroup(of: GeoPlace?.self) { group in
            for (geocoder, apiKey) in tasks {
                group.addTask {
                    let started = Date()
                    do {
                        var place = try await geocoder.reverse(lat: lat, lng: lng, key: apiKey)
                        place.latencyMs = Int(Date().timeIntervalSince(started) * 1000)
                        return place
                    } catch {
                        return nil
                    }
                }
            }
            for await place in group {
                if let p = place { results.append(p) }
            }
        }

        if results.isEmpty {
            let noKeys = snapshot.keys.values.allSatisfy { $0.isEmpty }
            return GeoReport(
                precisionLabel: "解析失败",
                sourceLabel: noKeys ? "缺少地图 Key，可在设置中填入后重试" : "网络或配额异常，可重试"
            )
        }

        let sorted = results.sorted { $0.score() > $1.score() }
        let best = sorted[0]
        let merged = Self.mergeAddress(sorted)
        let precision: String
        if sorted.contains(where: { !($0.number ?? "").isEmpty }) {
            precision = "精确到门牌号"
        } else if sorted.contains(where: { !($0.poi ?? "").isEmpty }) {
            precision = "精确到 POI/楼栋"
        } else if sorted.contains(where: { !($0.street ?? "").isEmpty }) {
            precision = "精确到街道"
        } else if sorted.contains(where: { !($0.township ?? "").isEmpty }) {
            precision = "精确到乡镇"
        } else {
            precision = "精确到区县"
        }
        let distanceText = best.distance.map { " · \($0)m" } ?? ""
        let report = GeoReport(
            best: best,
            alternatives: sorted,
            mergedAddress: merged,
            precisionLabel: precision,
            sourceLabel: "\(best.providerName)\(distanceText) · 对比 \(sorted.count) 源"
        )
        cache[key] = report
        cacheOrder.append(key)
        if cacheOrder.count > 128 {
            let evict = cacheOrder.removeFirst()
            cache.removeValue(forKey: evict)
        }
        return report
    }

    static func mergeAddress(_ sorted: [GeoPlace]) -> String {
        guard let best = sorted.first else { return "" }
        let base = (best.address ?? "").isEmpty
            ? [best.city, best.district, best.township, best.street].compactMap { $0 }.joined()
            : best.address ?? ""
        let poi = sorted.compactMap { p -> String? in
            guard let v = p.poi, !v.isEmpty else { return nil }
            return v
        }.first
        let hasNumber = sorted.contains { !($0.number ?? "").isEmpty }
        if base.isEmpty, let poi = poi { return poi }
        if let poi = poi, !base.contains(poi), !hasNumber {
            return "\(base) · \(poi)"
        }
        return base
    }
}
