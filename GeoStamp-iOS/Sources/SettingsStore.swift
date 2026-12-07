import Foundation

/// 本地设置：地图 Key、选中的解析服务、上次使用的模板、手动天气。
/// Key 只保存在应用私有 UserDefaults，导出照片与日志都不会包含它。
final class SettingsStore: ObservableObject {

    static let shared = SettingsStore()

    @Published var keys: [String: String]
    /// 当前选中的逆地理服务（单选，不做自动融合）。
    @Published var providerId: String
    @Published var lastTemplateId: String?
    @Published var weather: String
    @Published var temperature: String

    private let defaults: UserDefaults
    private let keysKey = "geostamp.keys"
    private let providerKey = "geostamp.provider"
    private let legacyEnabledKey = "geostamp.enabled"
    private let lastTemplateKey = "geostamp.lastTemplate"
    private let weatherKey = "geostamp.weather"
    private let temperatureKey = "geostamp.temperature"

    static let defaultProvider = "amap"

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        keys = (defaults.dictionary(forKey: keysKey) as? [String: String]) ?? [:]

        // 旧版本存的是「启用列表」，迁移成单选：优先取列表里第一个仍然存在的服务。
        var initial = defaults.string(forKey: providerKey)
        if initial == nil,
           let legacy = defaults.stringArray(forKey: legacyEnabledKey),
           let first = legacy.first(where: { Providers.info($0) != nil }) {
            initial = first
            defaults.set(first, forKey: providerKey)
        }
        if Providers.info(initial ?? "") == nil { initial = Self.defaultProvider }
        providerId = initial ?? Self.defaultProvider

        lastTemplateId = defaults.string(forKey: lastTemplateKey)
        weather = defaults.string(forKey: weatherKey) ?? ""
        temperature = defaults.string(forKey: temperatureKey) ?? ""
    }

    struct Snapshot {
        var keys: [String: String]
        var providerId: String
        var lastTemplateId: String?
        var weather: String
        var temperature: String
    }

    func snapshot() -> Snapshot {
        Snapshot(keys: keys, providerId: providerId, lastTemplateId: lastTemplateId, weather: weather, temperature: temperature)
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

    func setProvider(_ id: String) {
        guard Providers.info(id) != nil else { return }
        providerId = id
        defaults.set(id, forKey: providerKey)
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