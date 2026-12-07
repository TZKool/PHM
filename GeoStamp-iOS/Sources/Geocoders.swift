import Foundation

/// 统一的逆地理接口；实现类自行完成坐标系换算与 JSON 解析。
protocol ReverseGeocoder {
    var info: ProviderInfo { get }
    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace
}

enum GeoError: Error, LocalizedError {
    case http(Int)
    case message(String)

    var errorDescription: String? {
        switch self {
        case .http(let code): return "HTTP \(code)"
        case .message(let m): return m
        }
    }
}

/// 所有 provider 共用的 HTTP 客户端：超时与安卓端一致。
enum GeoHttp {
    static let session: URLSession = {
        let c = URLSessionConfiguration.default
        c.timeoutIntervalForRequest = 4.5
        c.timeoutIntervalForResource = 5.0
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    static func get(_ url: URL, headers: [String: String] = [:]) async throws -> String {
        var req = URLRequest(url: url)
        req.httpMethod = "GET"
        headers.forEach { req.setValue($1, forHTTPHeaderField: $0) }
        let (data, resp) = try await session.data(for: req)
        if let http = resp as? HTTPURLResponse, !(200...299).contains(http.statusCode) {
            throw GeoError.http(http.statusCode)
        }
        return String(data: data, encoding: .utf8) ?? ""
    }
}

/// JSONSerialization 的路径取值工具，等价于安卓端的 str/obj/num。
private func sub(_ root: [String: Any], _ path: [String]) -> [String: Any]? {
    var cur: [String: Any] = root
    for (i, key) in path.enumerated() {
        if i == path.count - 1 {
            return cur[key] as? [String: Any]
        }
        guard let next = cur[key] as? [String: Any] else { return nil }
        cur = next
    }
    return nil
}
private func leaf(_ root: [String: Any], _ path: [String]) -> Any? {
    var cur: [String: Any] = root
    for key in path.dropLast() {
        guard let next = cur[key] as? [String: Any] else { return nil }
        cur = next
    }
    return cur[path.last!]
}
private func strPath(_ root: [String: Any], _ path: String...) -> String? {
    guard let raw = leaf(root, path) else { return nil }
    if let s = raw as? String { return s.isEmpty ? nil : s }
    if let n = raw as? NSNumber { return n.stringValue }
    return nil
}
private func intPath(_ root: [String: Any], _ path: String...) -> Int? {
    guard let raw = leaf(root, path) else { return nil }
    return (raw as? NSNumber)?.intValue
}
private func arrPath(_ root: [String: Any], _ path: String...) -> [[String: Any]]? {
    guard let raw = leaf(root, path) else { return nil }
    return raw as? [[String: Any]]
}

private func fail(_ message: String) -> Error { GeoError.message(message) }

private func level(for number: String?, poi: String?, street: String?, township: String? = nil) -> String {
    if let n = number, !n.isEmpty { return "门牌号" }
    if let p = poi, !p.isEmpty { return "兴趣点" }
    if let s = street, !s.isEmpty { return "街道" }
    if let t = township, !t.isEmpty { return "乡镇" }
    return "区县"
}

// MARK: - 高德

struct AmapGeocoder: ReverseGeocoder {
    let info = Providers.info(Providers.amap)!

    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace {
        if key.isEmpty { throw fail("未配置高德 Key") }
        let (gLat, gLng) = CoordinateConverter.wgs84ToGcj02(lat: lat, lng: lng)
        let urlStr = "https://restapi.amap.com/v3/geocode/regeo?key=\(key)&location=\(gLng),\(gLat)&extensions=all&radius=1000&roadlevel=0&output=JSON"
        guard let url = URL(string: urlStr) else { throw fail("URL 无效") }
        let root = try parse(await GeoHttp.get(url))
        if strPath(root, "status") != "1" { throw fail(strPath(root, "info") ?? "高德返回异常") }
        guard let regeo = sub(root, ["regeocode"]) else { throw fail("高德结果为空") }
        let comp = sub(regeo, ["addressComponent"])
        let pois = arrPath(regeo, "pois") ?? []
        let nearest = pois.compactMap { p -> (String, Int?)? in
            guard let name = strPath(p, "name") else { return nil }
            return (name, intPath(p, "distance"))
        }.min { ($0.1 ?? Int.max) < ($1.1 ?? Int.max) }
        let aoi = arrPath(regeo, "aois")?.first
        let number = comp.flatMap { strPath($0, "streetNumber", "number") }
        let street = comp.flatMap { strPath($0, "street") ?? strPath($0, "streetNumber", "street") }
        let township = comp.flatMap { strPath($0, "township") }
        let poiName = nearest?.0 ?? aoi.flatMap { strPath($0, "name") }
        let address = strPath(regeo, "formatted_address") ?? ""
        return GeoPlace(
            providerId: info.id, providerName: info.name,
            address: address, poi: poiName,
            province: comp.flatMap { strPath($0, "province") },
            city: comp.flatMap { strPath($0, "city") }.flatMap { $0.isEmpty ? nil : $0 },
            district: comp.flatMap { strPath($0, "district") },
            township: township, street: street, number: number,
            level: level(for: number, poi: poiName, street: street, township: township),
            distance: nearest?.1, coordSys: info.coordSys
        )
    }
}

// MARK: - 腾讯

struct TencentGeocoder: ReverseGeocoder {
    let info = Providers.info(Providers.tencent)!

    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace {
        if key.isEmpty { throw fail("未配置腾讯 Key") }
        let (gLat, gLng) = CoordinateConverter.wgs84ToGcj02(lat: lat, lng: lng)
        let urlStr = "https://apis.map.qq.com/ws/geocoder/v1/?location=\(gLat),\(gLng)&key=\(key)&get_poi=1&poi_options=radius=1000;page_size=5"
        guard let url = URL(string: urlStr) else { throw fail("URL 无效") }
        let root = try parse(await GeoHttp.get(url))
        if intPath(root, "status") != 0 { throw fail(strPath(root, "message") ?? "腾讯返回异常") }
        guard let result = sub(root, ["result"]) else { throw fail("腾讯结果为空") }
        let comp = sub(result, ["address_component"])
        let ad = sub(result, ["ad_info"])
        let firstPoi = arrPath(result, "pois")?.first
        let recommend = sub(result, ["formatted_addresses"]).flatMap { strPath($0, "recommend") }
        let address = recommend ?? strPath(result, "address") ?? ""
        let number = comp.flatMap { strPath($0, "street_number") }
        let street = comp.flatMap { strPath($0, "street") }
        let poiName = firstPoi.flatMap { strPath($0, "title") }
        let poiDistance = firstPoi.flatMap { intPath($0, "_distance") }
        return GeoPlace(
            providerId: info.id, providerName: info.name,
            address: address, poi: poiName,
            province: ad.flatMap { strPath($0, "province") } ?? comp.flatMap { strPath($0, "province") },
            city: ad.flatMap { strPath($0, "city") } ?? comp.flatMap { strPath($0, "city") },
            district: ad.flatMap { strPath($0, "district") } ?? comp.flatMap { strPath($0, "district") },
            township: comp.flatMap { strPath($0, "town") ?? strPath($0, "township") },
            street: street, number: number,
            level: level(for: number, poi: poiName, street: street),
            distance: poiDistance, coordSys: info.coordSys
        )
    }
}

// MARK: - 百度

struct BaiduGeocoder: ReverseGeocoder {
    let info = Providers.info(Providers.baidu)!

    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace {
        if key.isEmpty { throw fail("未配置百度 AK") }
        let urlStr = "https://api.map.baidu.com/reverse_geocoding/v3/?ak=\(key)&output=json&coordtype=wgs84ll&location=\(lat),\(lng)&extensions_poi=1&radius=1000&ret_coordtype=bd09ll"
        guard let url = URL(string: urlStr) else { throw fail("URL 无效") }
        let root = try parse(await GeoHttp.get(url))
        if intPath(root, "status") != 0 { throw fail(strPath(root, "message") ?? "百度返回异常") }
        guard let result = sub(root, ["result"]) else { throw fail("百度结果为空") }
        let comp = sub(result, ["addressComponent"])
        let poi = arrPath(result, "pois")?.first
        let number = comp.flatMap { strPath($0, "street_number") }
        let street = comp.flatMap { strPath($0, "street") }
        let poiName = poi.flatMap { strPath($0, "name") }
        let poiDistance = poi.flatMap { intPath($0, "distance") }
        return GeoPlace(
            providerId: info.id, providerName: info.name,
            address: strPath(result, "formatted_address"), poi: poiName,
            province: comp.flatMap { strPath($0, "province") },
            city: comp.flatMap { strPath($0, "city") },
            district: comp.flatMap { strPath($0, "district") },
            township: comp.flatMap { strPath($0, "town") },
            street: street, number: number,
            level: level(for: number, poi: poiName, street: street),
            distance: poiDistance, coordSys: info.coordSys
        )
    }
}

// MARK: - 天地图

struct TiandituGeocoder: ReverseGeocoder {
    let info = Providers.info(Providers.tianditu)!

    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace {
        if key.isEmpty { throw fail("未配置天地图 TK") }
        let post = "{\"lon\":\(lng),\"lat\":\(lat),\"ver\":1}"
        var comps = URLComponents(string: "https://api.tianditu.gov.cn/geocoder")!
        comps.queryItems = [
            URLQueryItem(name: "postStr", value: post),
            URLQueryItem(name: "type", value: "geocode"),
            URLQueryItem(name: "tk", value: key),
        ]
        let root = try parse(await GeoHttp.get(comps.url!))
        if strPath(root, "status") != "0" { throw fail(strPath(root, "msg") ?? "天地图返回异常") }
        guard let result = sub(root, ["result"]) else { throw fail("天地图结果为空") }
        guard let address = strPath(result, "formatted_address") else { throw fail("天地图无地址") }
        let comp = sub(result, ["addressComponent"])
        let number = comp.flatMap { strPath($0, "street_number") ?? strPath($0, "number") }
        let street = comp.flatMap { strPath($0, "street") }
        let levelRaw = strPath(result, "level") ?? ""
        let lv: String
        if levelRaw.contains("门牌") || number != nil {
            lv = "门牌号"
        } else if levelRaw.contains("兴趣点") || levelRaw.contains("POI") {
            lv = "兴趣点"
        } else if street != nil {
            lv = "街道"
        } else {
            lv = levelRaw.isEmpty ? "区县" : levelRaw
        }
        return GeoPlace(
            providerId: info.id, providerName: info.name,
            address: address,
            poi: strPath(result, "keyWord"),
            province: comp.flatMap { strPath($0, "province") },
            city: comp.flatMap { strPath($0, "city") },
            district: comp.flatMap { strPath($0, "county") },
            township: comp.flatMap { strPath($0, "town") },
            street: street, number: number,
            level: lv, coordSys: info.coordSys
        )
    }
}

// MARK: - OSM Nominatim

struct OsmGeocoder: ReverseGeocoder {
    let info = Providers.info(Providers.osm)!

    func reverse(lat: Double, lng: Double, key: String) async throws -> GeoPlace {
        let urlStr = "https://nominatim.openstreetmap.org/reverse?format=jsonv2&lat=\(lat)&lon=\(lng)&accept-language=zh-CN&addressdetails=1&zoom=18"
        guard let url = URL(string: urlStr) else { throw fail("URL 无效") }
        let root = try parse(await GeoHttp.get(url, headers: ["User-Agent": "GeoStamp/1.0 (photo watermark app)"]))
        guard let address = strPath(root, "display_name") else { throw fail("OSM 无结果") }
        let comp = sub(root, ["address"])
        let road = comp.flatMap { strPath($0, "road") }
        let house = comp.flatMap { strPath($0, "house_number") }
        let poiName = comp.flatMap { strPath($0, "amenity") ?? strPath($0, "building") ?? strPath($0, "tourism") }
        let lv = level(for: house, poi: poiName, street: road)
        return GeoPlace(
            providerId: info.id, providerName: info.name,
            address: address, poi: poiName,
            province: comp.flatMap { strPath($0, "state") },
            city: comp.flatMap { strPath($0, "city") ?? strPath($0, "town") },
            district: comp.flatMap { strPath($0, "suburb") ?? strPath($0, "county") },
            township: comp.flatMap { strPath($0, "village") },
            street: road, number: house,
            level: lv, coordSys: info.coordSys
        )
    }
}

// MARK: - 工具

private func parse(_ text: String) throws -> [String: Any] {
    guard let data = text.data(using: .utf8) else { throw fail("响应编码异常") }
    let any = try JSONSerialization.jsonObject(with: data)
    guard let obj = any as? [String: Any] else { throw fail("响应不是 JSON 对象") }
    return obj
}

func buildGeocoder(_ id: String) -> ReverseGeocoder? {
    switch id {
    case Providers.amap: return AmapGeocoder()
    case Providers.tencent: return TencentGeocoder()
    case Providers.baidu: return BaiduGeocoder()
    case Providers.tianditu: return TiandituGeocoder()
    case Providers.osm: return OsmGeocoder()
    default: return nil
    }
}
