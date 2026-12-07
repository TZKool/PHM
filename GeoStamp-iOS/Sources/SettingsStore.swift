import Foundation

/// 本地设置：地图 Key、启用的服务、上次使用的模板、手动天气。
/// Key 只保存在应用私有 UserDefaults，导出照片与日志都不会包含它。
final class SettingsStore: ObservableObject {

    static let shared = SettingsStore()

    @Published var keys: [String: String]
    @Published var enabled: [String]
    @Published var lastTemplateId: String?
    @Published var weather: String
    @Published var temperature: String

    private let defaults: UserDefaults
    private let keysKey = "geostamp.keys"
    private let enabledKey = "geostamp.enabled"
    private let lastTemplateKey = "geostamp.lastTemplate"
    private let weatherKey = "geostamp.weather"
    private let temperatureKey = "geostamp.temperature"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keys = (defaults.dictionary(forKey: keysKey) as? [String: String]) ?? [:]
        let stored = defaults.stringArray(forKey: enabledKey)
        enabled = (stored?.isEmpty == false) ? stored! : Providers.all.map { $0.id }
        lastTemplateId = defaults.string(forKey: lastTemplateKey)
        weather = defaults.string(forKey: weatherKey) ?? ""
        temperature = defaults.string(forKey: temperatureKey) ?? ""
    }

    struct Snapshot {
        var keys: [String: String]
        var enabled: [String]
        var lastTemplateId: String?
        var weather: String
        var temperature: String
    }

    func snapshot() -> Snapshot {
        Snapshot(keys: keys, enabled: enabled, lastTemplateId: lastTemplateId, weather: weather, temperature: temperature)
    }

    func setKey(_ providerId: String, _ value: String) {
        let trimmed = value.trimmingCharacters(in: .whitespaces)
        if trimmed.isEmpty {
            keys.removeValue(forKey: providerId)
        } else {
            keys[providerId] = trimmed
        }
        defaults.set(keys, forKey: keysKey)
    }

    func setEnabled(_ ids: [String]) {
        enabled = ids
        defaults.set(ids, forKey: enabledKey)
    }

    func setLastTemplate(_ id: String) {
        lastTemplateId = id
        defaults.set(id, forKey: lastTemplateKey)
    }

    func setWeather(_ w: String, temperature t: String) {
        weather = w
        temperature = t
        defaults.set(w, forKey: weatherKey)
        defaults.set(t, forKey: temperatureKey)
    }
}
