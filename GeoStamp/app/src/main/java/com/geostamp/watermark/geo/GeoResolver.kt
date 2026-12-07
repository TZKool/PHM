package com.geostamp.watermark.geo

import android.util.LruCache
import com.geostamp.watermark.data.SettingsStore
import com.geostamp.watermark.model.GeoPlace
import com.geostamp.watermark.model.GeoReport
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * 逆地理解析调度（单选）。
 *
 * 只调用用户在设置里选中的那一个服务，不做多源并发、不做评分融合、不做自动回退：
 * 选了哪家就用哪家，地址准不准由用户自己判断和切换。
 * 结果按坐标（5 位小数，约 1m）缓存，避免重复消耗配额。
 */
class GeoResolver(
    private val settings: SettingsStore,
    private val client: OkHttpClient,
) {
    private val cache = LruCache<String, GeoReport>(128)

    suspend fun resolve(lat: Double, lng: Double, force: Boolean = false): GeoReport {
        if (lat == 0.0 && lng == 0.0) return GeoReport(precisionLabel = "照片没有 GPS 信息")
        val key = String.format(java.util.Locale.US, "%.5f,%.5f", lat, lng)
        if (!force) cache.get(key)?.let { return it }

        val snapshot = settings.snapshot()
        val id = snapshot.selectedProvider
        val info = Providers.info(id)
            ?: return GeoReport(precisionLabel = "未选择解析服务", sourceLabel = "请在设置中选择一个地图服务")
        if (Coordinate.outOfChina(lat, lng) && !info.appliesAbroad) {
            return GeoReport(precisionLabel = "境外坐标", sourceLabel = "${info.name} 不覆盖境外，可在设置中改用 OpenStreetMap")
        }
        val geocoder = buildGeocoder(id, client)
            ?: return GeoReport(precisionLabel = "服务不可用", sourceLabel = "${info.name} 暂不可用")
        val apiKey = snapshot.keys[id].orEmpty()
        if (apiKey.isBlank() && info.requiresKey) {
            return GeoReport(precisionLabel = "缺少地图 Key", sourceLabel = "${info.name} 需要 Key，可在设置中填入后重试")
        }

        val started = System.currentTimeMillis()
        val place = withTimeoutOrNull(6000) {
            runCatching { geocoder.reverse(lat, lng, apiKey) }.getOrNull()
        }?.copy(latencyMs = System.currentTimeMillis() - started)
            ?: return GeoReport(precisionLabel = "解析失败", sourceLabel = "${info.name}：网络或配额异常，可重试")

        val report = makeReport(place)
        cache.put(key, report)
        return report
    }

    private fun makeReport(place: GeoPlace): GeoReport {
        val best = place
        val precision = when {
            !best.number.isNullOrBlank() -> "精确到门牌号"
            !best.poi.isNullOrBlank() -> "精确到 POI/楼栋"
            !best.street.isNullOrBlank() -> "精确到街道"
            !best.township.isNullOrBlank() -> "精确到乡镇"
            else -> "精确到区县"
        }
        val base = best.address?.takeIf { it.isNotBlank() }
            ?: listOfNotNull(best.city, best.district, best.township, best.street)
                .filter { it.isNotBlank() }.joinToString("")
        val poi = best.poi.orEmpty()
        val merged = when {
            base.isEmpty() -> poi
            poi.isNotEmpty() && !base.contains(poi) && best.number.isNullOrBlank() -> "$base · $poi"
            else -> base
        }
        val distanceText = best.distance?.let { " · ${it}m" } ?: ""
        return GeoReport(
            best = best,
            alternatives = listOf(best),
            mergedAddress = merged,
            precisionLabel = precision,
            sourceLabel = "${best.providerName}$distanceText",
        )
    }

}

fun defaultHttpClient(): OkHttpClient = OkHttpClient.Builder()
    .connectTimeout(3, TimeUnit.SECONDS)
    .readTimeout(4, TimeUnit.SECONDS)
    .callTimeout(5, TimeUnit.SECONDS)
    .retryOnConnectionFailure(true)
    .build()