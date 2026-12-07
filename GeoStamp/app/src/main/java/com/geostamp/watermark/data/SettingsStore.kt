package com.geostamp.watermark.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.booleanPreferencesKey
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.core.stringSetPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import com.geostamp.watermark.geo.Providers
import kotlinx.coroutines.flow.Flow
import kotlinx.coroutines.flow.first
import kotlinx.coroutines.flow.map

private val Context.dataStore: DataStore<Preferences> by preferencesDataStore(name = "geostamp_settings")

data class SettingsSnapshot(
    val keys: Map<String, String> = emptyMap(),
    /** 当前选中的逆地理服务（单选，不做自动融合）。 */
    val selectedProvider: String = Providers.AMAP,
    val lastTemplateId: String? = null,
    val weather: String = "",
    val temperature: String = "",
    /** 是否按经纬度联网获取天气。 */
    val autoWeather: Boolean = true,
    /** 当前天气是否来自自动获取（手填值优先）。 */
    val weatherIsAuto: Boolean = false,
)

/**
 * 本地设置：地图 Key、启用的服务、上次使用的模板、手动天气。
 * Key 只保存在应用私有存储（DataStore），导出照片与日志都不会包含它。
 */
class SettingsStore(private val context: Context) {

    private val providerKey = stringPreferencesKey("selected_provider")
    private val legacyEnabledKey = stringSetPreferencesKey("enabled_providers")
    private val lastTemplateKey = stringPreferencesKey("last_template")
    private val weatherKey = stringPreferencesKey("weather")
    private val temperatureKey = stringPreferencesKey("temperature")
    private val autoWeatherKey = booleanPreferencesKey("auto_weather")
    private val weatherAutoKey = booleanPreferencesKey("weather_is_auto")

    private fun keyOf(id: String) = stringPreferencesKey("api_key_$id")

    val snapshotFlow: Flow<SettingsSnapshot> = context.dataStore.data.map { prefs ->
        val keys = Providers.ALL.mapNotNull { info ->
            prefs[keyOf(info.id)]?.takeIf { it.isNotBlank() }?.let { info.id to it }
        }.toMap()
        SettingsSnapshot(
            keys = keys,
            selectedProvider = prefs[providerKey]?.takeIf { Providers.info(it) != null }
                // 旧版本存的是「启用列表」，迁移成单选：取第一个仍然存在的服务
                ?: prefs[legacyEnabledKey]?.firstOrNull { Providers.info(it) != null }
                ?: Providers.AMAP,
            lastTemplateId = prefs[lastTemplateKey],
            weather = prefs[weatherKey].orEmpty(),
            temperature = prefs[temperatureKey].orEmpty(),
            autoWeather = prefs[autoWeatherKey] ?: true,
            weatherIsAuto = prefs[weatherAutoKey] ?: false,
        )
    }

    suspend fun snapshot(): SettingsSnapshot = snapshotFlow.first()

    suspend fun setKey(providerId: String, value: String) {
        context.dataStore.edit { prefs ->
            if (value.isBlank()) prefs.remove(keyOf(providerId)) else prefs[keyOf(providerId)] = value.trim()
        }
    }

    suspend fun setProvider(id: String) {
        if (Providers.info(id) == null) return
        context.dataStore.edit { prefs -> prefs[providerKey] = id }
    }

    suspend fun setLastTemplate(templateId: String) {
        context.dataStore.edit { prefs -> prefs[lastTemplateKey] = templateId }
    }

    /** 手动填写：写入后不再被自动天气覆盖。 */
    suspend fun setWeather(weather: String, temperature: String) {
        context.dataStore.edit { prefs ->
            prefs[weatherKey] = weather
            prefs[temperatureKey] = temperature
            prefs[weatherAutoKey] = false
        }
    }

    suspend fun setAutoWeather(on: Boolean) {
        context.dataStore.edit { prefs -> prefs[autoWeatherKey] = on }
    }

    /** 自动天气写入：仅当当前没有手填值时覆盖。 */
    suspend fun applyAutoWeather(condition: String, temperature: String) {
        val current = snapshot()
        if (current.weather.isNotBlank() && !current.weatherIsAuto) return
        context.dataStore.edit { prefs ->
            prefs[weatherKey] = condition
            prefs[temperatureKey] = temperature
            prefs[weatherAutoKey] = true
        }
    }
}