package com.geostamp.watermark.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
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
    val enabled: List<String> = Providers.ALL.map { it.id },
    val lastTemplateId: String? = null,
    val weather: String = "",
    val temperature: String = "",
)

/**
 * 本地设置：地图 Key、启用的服务、上次使用的模板、手动天气。
 * Key 只保存在应用私有存储（DataStore），导出照片与日志都不会包含它。
 */
class SettingsStore(private val context: Context) {

    private val enabledKey = stringSetPreferencesKey("enabled_providers")
    private val lastTemplateKey = stringPreferencesKey("last_template")
    private val weatherKey = stringPreferencesKey("weather")
    private val temperatureKey = stringPreferencesKey("temperature")

    private fun keyOf(id: String) = stringPreferencesKey("api_key_$id")

    val snapshotFlow: Flow<SettingsSnapshot> = context.dataStore.data.map { prefs ->
        val keys = Providers.ALL.mapNotNull { info ->
            prefs[keyOf(info.id)]?.takeIf { it.isNotBlank() }?.let { info.id to it }
        }.toMap()
        SettingsSnapshot(
            keys = keys,
            enabled = prefs[enabledKey]?.toList()?.takeIf { it.isNotEmpty() }
                ?: Providers.ALL.map { it.id },
            lastTemplateId = prefs[lastTemplateKey],
            weather = prefs[weatherKey].orEmpty(),
            temperature = prefs[temperatureKey].orEmpty(),
        )
    }

    suspend fun snapshot(): SettingsSnapshot = snapshotFlow.first()

    suspend fun setKey(providerId: String, value: String) {
        context.dataStore.edit { prefs ->
            if (value.isBlank()) prefs.remove(keyOf(providerId)) else prefs[keyOf(providerId)] = value.trim()
        }
    }

    suspend fun setEnabled(ids: Set<String>) {
        context.dataStore.edit { prefs -> prefs[enabledKey] = ids }
    }

    suspend fun setLastTemplate(templateId: String) {
        context.dataStore.edit { prefs -> prefs[lastTemplateKey] = templateId }
    }

    suspend fun setWeather(weather: String, temperature: String) {
        context.dataStore.edit { prefs ->
            prefs[weatherKey] = weather
            prefs[temperatureKey] = temperature
        }
    }
}