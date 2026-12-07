package com.geostamp.watermark.geo

import kotlinx.serialization.json.Json
import kotlinx.serialization.json.double
import kotlinx.serialization.json.int
import kotlinx.serialization.json.jsonObject
import kotlinx.serialization.json.jsonPrimitive
import okhttp3.OkHttpClient
import okhttp3.Request
import java.util.concurrent.TimeUnit

/**
 * 联网天气：Open-Meteo 免费接口（无需 Key），按照片经纬度取当前天气与温度。
 * 只在用户开启「自动获取天气」且有 GPS 时调用；失败静默保留原值。
 */
object WeatherService {

    data class Report(val condition: String, val temperature: Double)

    private val client = OkHttpClient.Builder()
        .connectTimeout(6, TimeUnit.SECONDS)
        .readTimeout(8, TimeUnit.SECONDS)
        .build()

    private val json = Json { ignoreUnknownKeys = true; isLenient = true }

    fun fetch(lat: Double, lng: Double): Report? {
        if (lat == 0.0 && lng == 0.0) return null
        val url = "https://api.open-meteo.com/v1/forecast" +
            "?latitude=${String.format(java.util.Locale.US, "%.5f", lat)}" +
            "&longitude=${String.format(java.util.Locale.US, "%.5f", lng)}" +
            "&current=temperature_2m,weather_code&timezone=auto"
        return runCatching {
            client.newCall(Request.Builder().url(url).build()).execute().use { resp ->
                if (!resp.isSuccessful) return null
                val body = resp.body?.string() ?: return null
                val current = json.parseToJsonElement(body).jsonObject["current"]?.jsonObject ?: return null
                val code = current["weather_code"]?.jsonPrimitive?.int ?: return null
                val temp = current["temperature_2m"]?.jsonPrimitive?.double ?: return null
                Report(condition(code), temp)
            }
        }.getOrNull()
    }

    /** WMO 天气代码转中文。 */
    fun condition(code: Int): String = when (code) {
        0 -> "晴"
        1 -> "晴间多云"
        2 -> "多云"
        3 -> "阴"
        45, 48 -> "雾"
        51, 53, 55 -> "毛毛雨"
        56, 57 -> "冻雨"
        61 -> "小雨"
        63 -> "中雨"
        65 -> "大雨"
        66, 67 -> "冻雨"
        71 -> "小雪"
        73 -> "中雪"
        75 -> "大雪"
        77 -> "雪粒"
        80, 81 -> "阵雨"
        82 -> "暴雨"
        85 -> "阵雪"
        86 -> "强阵雪"
        95 -> "雷阵雨"
        96, 99 -> "雷雨冰雹"
        else -> ""
    }
}