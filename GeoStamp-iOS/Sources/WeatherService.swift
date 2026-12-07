import Foundation

/// 联网天气：用 Open-Meteo 的免费接口（无需 Key），按照片经纬度取当前天气与温度。
/// 只在用户开启「自动获取天气」且照片有 GPS 时调用；失败就保留手填值，不打扰用户。
enum WeatherService {

    struct Report {
        let condition: String
        let temperature: Double
    }

    static func fetch(lat: Double, lng: Double) async -> Report? {
        guard lat.isFinite, lng.isFinite, !(lat == 0 && lng == 0) else { return nil }
        var comps = URLComponents(string: "https://api.open-meteo.com/v1/forecast")
        comps?.queryItems = [
            URLQueryItem(name: "latitude", value: String(format: "%.5f", lat)),
            URLQueryItem(name: "longitude", value: String(format: "%.5f", lng)),
            URLQueryItem(name: "current", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        guard let url = comps?.url else { return nil }
        var request = URLRequest(url: url)
        request.timeoutInterval = 8

        do {
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, http.statusCode == 200 else { return nil }
            guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let current = root["current"] as? [String: Any],
                  let code = (current["weather_code"] as? NSNumber)?.intValue,
                  let temp = (current["temperature_2m"] as? NSNumber)?.doubleValue else { return nil }
            return Report(condition: condition(code: code), temperature: temp)
        } catch {
            return nil
        }
    }

    /// WMO 天气代码转中文，与常见天气 App 的说法对齐。
    static func condition(code: Int) -> String {
        switch code {
        case 0: return "晴"
        case 1: return "晴间多云"
        case 2: return "多云"
        case 3: return "阴"
        case 45, 48: return "雾"
        case 51, 53, 55: return "毛毛雨"
        case 56, 57: return "冻雨"
        case 61: return "小雨"
        case 63: return "中雨"
        case 65: return "大雨"
        case 66, 67: return "冻雨"
        case 71: return "小雪"
        case 73: return "中雪"
        case 75: return "大雪"
        case 77: return "雪粒"
        case 80, 81: return "阵雨"
        case 82: return "暴雨"
        case 85: return "阵雪"
        case 86: return "强阵雪"
        case 95: return "雷阵雨"
        case 96, 99: return "雷雨冰雹"
        default: return ""
        }
    }
}