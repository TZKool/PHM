package com.geostamp.watermark.geo

import android.util.LruCache
import com.geostamp.watermark.data.SettingsStore
import com.geostamp.watermark.model.GeoPlace
import com.geostamp.watermark.model.GeoReport
import kotlinx.coroutines.async
import kotlinx.coroutines.coroutineScope
import kotlinx.coroutines.withTimeoutOrNull
import okhttp3.OkHttpClient
import java.util.concurrent.TimeUnit

/**
 * 多源逆地理解析调度：
 * 1. 按用户启用的服务并发请求（各 4.5s 超时，失败互不影响）；
 * 2. 按"门牌 > POI > 街道 > 乡镇 > 区县"的粒度评分择优；
 * 3. 用其它源的字段补齐缺失部分，距离最近的 POI 会作为地址后缀；
 * 4. 结果按坐标（5 位小数，约 1m）缓存，避免重复消耗配额。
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
        val enabled = snapshot.enabled
        val overseas = Coordinate.outOfChina(lat, lng)

        val tasks = enabled.mapNotNull { id ->
            val info = Providers.info(id) ?: return@mapNotNull null
            if (overseas && !info.appliesAbroad) return@mapNotNull null
            val geocoder = buildGeocoder(id, client) ?: return@mapNotNull null
            geocoder to (snapshot.keys[id] ?: "")
        }

        if (tasks.isEmpty()) {
            return GeoReport(precisionLabel = "未启用解析服务", sourceLabel = "请在设置中启用至少一个服务")
        }

        val results = coroutineScope {
            tasks.map { (geocoder, apiKey) ->
                async {
                    val started = System.currentTimeMillis()
                    val place = withTimeoutOrNull(4500) {
                        runCatching { geocoder.reverse(lat, lng, apiKey) }.getOrNull()
                    }
                    place?.copy(latencyMs = System.currentTimeMillis() - started)
                }
            }.mapNotNull { it.await() }
        }

        if (results.isEmpty()) {
            return GeoReport(
                precisionLabel = "解析失败",
                sourceLabel = if (snapshot.keys.values.all { it.isBlank() }) "缺少地图 Key，可在设置中填入后重试" else "网络或配额异常，可重试",
            )
        }

        val sorted = results.sortedByDescending { it.score() }
        val best = sorted.first()
        val mergedAddress = mergeAddress(sorted)
        val precision = when {
            sorted.any { !it.number.isNullOrBlank() } -> "精确到门牌号"
            sorted.any { !it.poi.isNullOrBlank() } -> "精确到 POI/楼栋"
            sorted.any { !it.street.isNullOrBlank() } -> "精确到街道"
            sorted.any { !it.township.isNullOrBlank() } -> "精确到乡镇"
            else -> "精确到区县"
        }
        val distanceText = best.distance?.let { " · ${it}m" } ?: ""
        val report = GeoReport(
            best = best,
            alternatives = sorted,
            mergedAddress = mergedAddress,
            precisionLabel = precision,
            sourceLabel = "${best.providerName}$distanceText · 对比 ${sorted.size} 源",
        )
        cache.put(key, report)
        return report
    }

    private fun mergeAddress(sorted: List<GeoPlace>): String {
        val best = sorted.first()
        val base = best.address?.takeIf { it.isNotBlank() }
            ?: buildString {
                listOfNotNull(best.city, best.district, best.township, best.street).forEach { append(it) }
            }
        val poi = sorted.mapNotNull { it.poi }.firstOrNull { it.isNotBlank() }
        val hasNumber = sorted.any { !it.number.isNullOrBlank() }
        return when {
            base.isBlank() && poi != null -> poi
            poi.isNullOrBlank() || base.contains(poi) -> base
            hasNumber -> base
            // 无门牌号时，把最近 POI 作为"到楼栋"的补强，例如 "大庆市红岗区…… · 第五采油厂"
            else -> "$base · $poi"
        }
    }
}

fun defaultHttpClient(): OkHttpClient = OkHttpClient.Builder()
    .connectTimeout(3, TimeUnit.SECONDS)
    .readTimeout(4, TimeUnit.SECONDS)
    .callTimeout(5, TimeUnit.SECONDS)
    .retryOnConnectionFailure(true)
    .build()