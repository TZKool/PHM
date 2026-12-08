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
    /// 开启后按照片经纬度联网获取天气；手填值仍然优先。
    @Published var autoWeather: Bool
    /// 当前天气是否由自动获取写入（用于界面标注「自动」）。
    @Published var weatherIsAuto: Bool

    private let defaults: UserDefaults
    private let keysKey = "geostamp.keys"
    private let providerKey = "geostamp.provider"
    private let legacyEnabledKey = "geostamp.enabled"
    private let lastTemplateKey = "geostamp.lastTemplate"
    private let weatherKey = "geostamp.weather"
    private let temperatureKey = "geostamp.temperature"
    private let autoWeatherKey = "geostamp.autoWeather"
    private let weatherAutoKey = "geostamp.weatherIsAuto"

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
        autoWeather = defaults.object(forKey: autoWeatherKey) as? Bool ?? true
        weatherIsAuto = defaults.object(forKey: weatherAutoKey) as? Bool ?? false
    }

    struct Snapshot {
        var keys: [String: String]
        var providerId: String
        var lastTemplateId: String?
        var weather: String
        var temperature: String
    }

    func snapshot() -> Snapshot {
        Snapshot(
            keys: keys, providerId: providerId, lastTemplateId: lastTemplateId,
            weather: weather, temperature: temperature
        )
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

    /// 手动填写：写入后不再被自动天气覆盖。
    func setWeather(_ w: String, temperature t: String) {
        weather = w
        temperature = t
        weatherIsAuto = false
        defaults.set(w, forKey: weatherKey)
        defaults.set(t, forKey: temperatureKey)
        defaults.set(false, forKey: weatherAutoKey)
    }

    func setAutoWeather(_ on: Bool) {
        autoWeather = on
        defaults.set(on, forKey: autoWeatherKey)
    }

    /// 自动天气写入：只有当前没有手填值时才覆盖，避免把用户输入冲掉。
    /// 用户主动要求联网刷新时，允许覆盖手填值。
    func allowAutoWeatherOverride() {
        weatherIsAuto = true
    }

    func applyAutoWeather(_ condition: String, temperature t: Double) {
        guard weather.isEmpty || weatherIsAuto else { return }
        let tempText = String(Int(t.rounded()))
        weather = condition
        temperature = tempText
        weatherIsAuto = true
        defaults.set(condition, forKey: weatherKey)
        defaults.set(tempText, forKey: temperatureKey)
        defaults.set(true, forKey: weatherAutoKey)
    }
}